#!/usr/bin/env python3
"""Offline preview of the house built by World.lua (art/room_geometry.json).

A small perspective CPU rasterizer over the exported native parts. Materials
are approximated by flat colours, Neon glows, Glass is translucent. Roblox
Studio owns the real lighting, textures, shadows and post effects.
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

from export_models import ROOT, primitive

MATERIAL_TINT = {
    "WoodPlanks": 0.92, "Wood": 0.9, "Brick": 0.88, "Concrete": 0.95, "Slate": 0.9, "Marble": 1.04,
    "Metal": 1.0, "DiamondPlate": 0.95, "CorrodedMetal": 0.85, "Fabric": 0.93, "Carpet": 0.9, "Plaster": 1.0,
    "CeramicTiles": 1.03, "Leather": 0.92, "Glass": 1.1, "Neon": 1.0, "ForceField": 1.0, "SmoothPlastic": 1.0,
}


def cornerwedge():
    pts = [[-.5, -.5, -.5], [.5, -.5, -.5], [.5, -.5, .5], [-.5, -.5, .5], [.5, .5, -.5]]
    faces = [[0, 1, 2, 3], [0, 4, 1], [1, 4, 2], [2, 4, 3], [3, 4, 0]]
    points = np.array(pts, dtype=float)
    vertices, normals, triangles = [], [], []
    center = points.mean(axis=0)
    for face in faces:
        polygon = points[list(face)]
        normal = np.cross(polygon[1] - polygon[0], polygon[2] - polygon[0])
        if np.dot(normal, polygon.mean(axis=0) - center) < 0:
            polygon = polygon[::-1]
            normal = -normal
        normal = normal / np.linalg.norm(normal)
        base = len(vertices)
        vertices.extend(polygon)
        normals.extend([normal] * len(polygon))
        for j in range(1, len(polygon) - 1):
            triangles.append([base, base + j, base + j + 1])
    return np.array(vertices), np.array(normals), np.array(triangles)


def mesh_for(part, chunk=8.0):
    """Mesh of a part. Large boxes are split into chunks so that near-plane
    rejection of single triangles never removes a whole floor or wall."""
    shape = part["shape"]
    if shape == "cornerwedge":
        vertices, normals, triangles = cornerwedge()
    else:
        vertices, normals, triangles = primitive(shape)
    size = np.array(part["size"], dtype=float)
    rotation = np.array(part["matrix"], dtype=float).reshape(3, 3)
    position = np.array(part["position"], dtype=float)
    if shape == "box" and size.max() > chunk:
        counts = np.maximum(1, np.ceil(size / chunk)).astype(int)
        sub = size / counts
        all_v, all_n, all_t = [], [], []
        base = 0
        for i in range(counts[0]):
            for j in range(counts[1]):
                for k in range(counts[2]):
                    local = (np.array([i, j, k]) + 0.5) * sub - size / 2
                    v = (vertices * sub) @ rotation.T + rotation @ local + position
                    all_v.append(v)
                    all_n.append((normals / sub) @ rotation.T)
                    all_t.append(triangles + base)
                    base += len(vertices)
        v = np.concatenate(all_v)
        n = np.concatenate(all_n)
        n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
        return v, n, np.concatenate(all_t)
    v = (vertices * size) @ rotation.T + position
    n = (normals / size) @ rotation.T
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    return v, n, triangles


def lowest_corner(part):
    size = np.array(part["size"], dtype=float) / 2
    rotation = np.array(part["matrix"], dtype=float).reshape(3, 3)
    position = np.array(part["position"], dtype=float)
    corners = np.array([[sx, sy, sz] for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)], dtype=float) * size
    return float(((corners @ rotation.T) + position)[:, 1].min())


def render(parts, eye, target, width, height, fov=62, cull_above=None, light_dir=(-0.35, 0.85, 0.4), background=(180, 205, 235), spawn_points=None):
    eye = np.array(eye, dtype=float)
    target = np.array(target, dtype=float)
    forward = target - eye
    forward /= np.linalg.norm(forward)
    right = np.cross(forward, np.array([0.0, 1.0, 0.0]))
    right /= np.linalg.norm(right)
    up = np.cross(right, forward)
    focal = (height / 2) / math.tan(math.radians(fov) / 2)
    light = np.array(light_dir, dtype=float)
    light /= np.linalg.norm(light)
    image = np.zeros((height, width, 3), dtype=float)
    image[:, :] = background
    zbuf = np.full((height, width), np.inf)
    triangles = []
    for part in parts:
        if cull_above is not None and lowest_corner(part) > cull_above:
            continue
        alpha = 1.0 - float(part.get("transparency", 0))
        if alpha <= 0.02:
            continue
        material = part.get("material", "SmoothPlastic")
        if material == "ForceField":
            alpha = 0.25
        v, n, t = mesh_for(part)
        rel = v - eye
        cam = np.stack([rel @ right, rel @ up, rel @ forward], axis=1)
        if np.all(cam[:, 2] < 0.3):
            continue
        rgb = np.array(part["color"], dtype=float) * MATERIAL_TINT.get(material, 1.0)
        for tri in t:
            pts = cam[tri]
            if np.any(pts[:, 2] < 0.3):
                continue
            normal = np.cross(v[tri[1]] - v[tri[0]], v[tri[2]] - v[tri[0]])
            if alpha >= 0.99 and np.dot(normal, v[tri[0]] - eye) > 0:
                continue
            if material == "Neon":
                shade_values = np.full(3, 1.0)
            else:
                shade_values = 0.45 + 0.55 * np.maximum(0, n[tri] @ light)
                shade_values += 0.08 * np.maximum(0, n[tri][:, 1])
            colors = np.clip(rgb[None, :] * shade_values[:, None], 0, 255)
            sx = pts[:, 0] / pts[:, 2] * focal + width / 2
            sy = -pts[:, 1] / pts[:, 2] * focal + height / 2
            screen = np.stack([sx, sy, pts[:, 2]], axis=1)
            triangles.append((screen, colors, alpha, material == "Neon"))
    triangles.sort(key=lambda entry: (entry[2] < 0.99, -float(entry[0][:, 2].mean()) if entry[2] < 0.99 else 0.0))
    for screen, colors, alpha, neon in triangles:
        x0 = max(0, math.floor(screen[:, 0].min()))
        x1 = min(width - 1, math.ceil(screen[:, 0].max()))
        y0 = max(0, math.floor(screen[:, 1].min()))
        y1 = min(height - 1, math.ceil(screen[:, 1].max()))
        if x1 < x0 or y1 < y0 or (x1 - x0) * (y1 - y0) > width * height * 4:
            continue
        a, b, c = screen
        denominator = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(denominator) < 1e-9:
            continue
        yy, xx = np.mgrid[y0:y1 + 1, x0:x1 + 1]
        xx, yy = xx + 0.5, yy + 0.5
        wa = ((b[1] - c[1]) * (xx - c[0]) + (c[0] - b[0]) * (yy - c[1])) / denominator
        wb = ((c[1] - a[1]) * (xx - c[0]) + (a[0] - c[0]) * (yy - c[1])) / denominator
        wc = 1 - wa - wb
        inside = (wa >= -1e-6) & (wb >= -1e-6) & (wc >= -1e-6)
        if not inside.any():
            continue
        inv_z = wa / a[2] + wb / b[2] + wc / c[2]
        depth = 1.0 / np.maximum(inv_z, 1e-9)
        current = zbuf[y0:y1 + 1, x0:x1 + 1]
        mask = inside & (depth < current)
        if not mask.any():
            continue
        color = wa[..., None] * colors[0] + wb[..., None] * colors[1] + wc[..., None] * colors[2]
        target_pixels = image[y0:y1 + 1, x0:x1 + 1]
        if neon:
            color = np.clip(color * 1.15 + 30, 0, 255)
        blended = color * alpha + target_pixels * (1 - alpha)
        target_pixels[mask] = blended[mask]
        if alpha >= 0.99:
            current[mask] = depth[mask]
    # Distance haze for depth cues.
    haze = np.clip((zbuf - 40) / 260, 0, 1)
    haze[np.isinf(zbuf)] = 0
    image = image * (1 - haze[..., None] * 0.35) + np.array(background, dtype=float) * (haze[..., None] * 0.35)
    result = Image.fromarray(np.uint8(np.clip(image, 0, 255)), "RGB")
    if spawn_points:
        draw = ImageDraw.Draw(result)
        for point in spawn_points:
            rel = np.array(point[:3], dtype=float) - eye
            cam = np.array([rel @ right, rel @ up, rel @ forward])
            if cam[2] > 0.5:
                sx = cam[0] / cam[2] * focal + width / 2
                sy = -cam[1] / cam[2] * focal + height / 2
                draw.ellipse([sx - 2, sy - 2, sx + 2, sy + 2], fill=(255, 40, 40))
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--geometry", type=Path, default=ROOT / "art/room_geometry.json")
    parser.add_argument("--output", type=Path, default=ROOT / "art")
    parser.add_argument("--views", default="all")
    parser.add_argument("--scale", type=float, default=1.0)
    args = parser.parse_args()
    data = json.loads(args.geometry.read_text())
    parts = data["parts"]
    views = {
        "vue_aerienne": dict(eye=(0, 150, 120), target=(0, 0, -10), width=1400, height=900, fov=58, cull_above=12.5, spawn=True),
        "cuisine": dict(eye=(-32, 9, 44), target=(-66, 3, 14), width=1100, height=700, fov=70),
        "salle_de_jeux": dict(eye=(22, 9, 46), target=(-10, 3, 8), width=1100, height=700, fov=70),
        "atelier": dict(eye=(32, 9, 46), target=(72, 3, 14), width=1100, height=700, fov=70),
        "salon": dict(eye=(-31, 9, -4), target=(-66, 3, -44), width=1100, height=700, fov=70),
        "musee": dict(eye=(0, 9, -3), target=(0, 3, -48), width=1100, height=700, fov=70),
        "observatoire": dict(eye=(30, 9, -4), target=(68, 3, -40), width=1100, height=700, fov=70),
        "chambre_forte": dict(eye=(0, 8, -54), target=(0, 3, -100), width=1100, height=700, fov=70),
        "hall_des_champions": dict(eye=(0, 8, 52), target=(0, 5, 92), width=1100, height=700, fov=72),
    }
    wanted = list(views) if args.views == "all" else args.views.split(",")
    for name in wanted:
        view = views[name]
        image = render(parts, view["eye"], view["target"], int(view["width"] * args.scale), int(view["height"] * args.scale), view.get("fov", 65), view.get("cull_above"), spawn_points=data["spawnPoints"] if view.get("spawn") else None)
        path = args.output / f"ASPI_FOLIE_maison_{name}.png"
        image.save(path)
        print("rendered", path.name, flush=True)


if __name__ == "__main__":
    main()
