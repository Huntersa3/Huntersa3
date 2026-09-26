#!/usr/bin/env python3
"""Render the authored asset geometry using a small orthographic CPU renderer.

These are previews of the same manifest as the native Roblox parts and GLBs,
not concept images. Directional lighting is an art review approximation;
Roblox Studio controls the final lighting, reflections and Neon effects.
"""
from __future__ import annotations

import argparse
import json
import math
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

from export_models import ROOT, part_mesh

FONT_ROOT = Path(__file__).resolve().parent / "fonts"
NAVY = (23, 33, 66)
MUTED = (93, 105, 132)
PURPLE = (111, 70, 230)
RARITY = [(113, 134, 158), (53, 172, 143), (67, 145, 225), (155, 82, 213), (230, 162, 39), (226, 79, 150)]


def font(size, bold=False):
    return ImageFont.truetype(str(FONT_ROOT / ("DejaVuSans-Bold.ttf" if bold else "DejaVuSans.ttf")), size)


def render_model(model, width=420, height=330, supersample=1.5, eye_override=None, padding=.78, projection_out=None):
    w, h = int(width * supersample), int(height * supersample)
    # Backpack fronts face +Z so that they face away from the equipped avatar.
    show_backpack_front = model["category"] == "VacuumBodies" or (model["category"] == "Modules" and int(model["id"].split("_")[-1]) >= 7)
    eye = np.array(eye_override if eye_override is not None else [6., 4.3, 7. if show_backpack_front else -7.], dtype=float)
    eye /= np.linalg.norm(eye)
    right = np.cross(np.array([0., 1., 0.]), eye)
    right /= np.linalg.norm(right)
    up = np.cross(eye, right)
    basis = np.stack([right, up, eye])
    meshes, points = [], []
    for part in model["parts"]:
        v, n, t = part_mesh(part)
        projected = v @ basis.T
        meshes.append((part, v, n, t, projected))
        points.append(projected)
    point = np.concatenate(points)
    low, high = point.min(axis=0), point.max(axis=0)
    span = np.maximum(high - low, .001)
    scale = min(w * padding / span[0], h * padding / span[1])
    center = (low + high) / 2
    # Reserve visual air under the object for a quiet grounding shadow.
    ox, oy = w / 2 - center[0] * scale, h * .46 + center[1] * scale
    if projection_out is not None:
        projection_out.update({"basis": basis, "scale": scale / supersample, "ox": ox / supersample, "oy": oy / supersample})
    bg = np.zeros((h, w, 4), dtype=float)
    zbuf = np.full((h, w), -np.inf)
    light = np.array([-3., 7., -5.])
    light /= np.linalg.norm(light)
    triangles = []
    for part, v, n, t, projected in meshes:
        screen = projected.copy()
        screen[:, 0] = projected[:, 0] * scale + ox
        screen[:, 1] = -projected[:, 1] * scale + oy
        alpha = 1 - float(part.get("transparency", 0))
        rgb = np.array(part["color"], dtype=float)
        material = part.get("material", "SmoothPlastic")
        for tri in t:
            flat = np.cross(v[tri[1]] - v[tri[0]], v[tri[2]] - v[tri[0]])
            if alpha >= .999 and np.dot(flat, eye) <= 0:
                continue
            illumination = .47 + .50 * np.maximum(0, n[tri] @ light)
            illumination += .08 * np.maximum(0, n[tri, 1])
            if material == "Neon":
                illumination = .9 + .1 * np.maximum(0, n[tri] @ light)
            colors = np.clip(rgb[None, :] * illumination[:, None], 0, 255)
            if material == "Metal":
                halfway = light + eye
                halfway /= np.linalg.norm(halfway)
                specular = np.maximum(0, n[tri] @ halfway) ** 22
                colors = np.clip(colors + specular[:, None] * 55, 0, 255)
            triangles.append((screen[tri], colors, alpha))
    # Opaque fragments first; transparent surfaces are sorted back-to-front.
    triangles.sort(key=lambda entry: (entry[2] < .999, float(entry[0][:, 2].mean())))
    for screen, colors, alpha in triangles:
        if alpha <= .001:
            continue
        x0 = max(0, math.floor(screen[:, 0].min()))
        x1 = min(w - 1, math.ceil(screen[:, 0].max()))
        y0 = max(0, math.floor(screen[:, 1].min()))
        y1 = min(h - 1, math.ceil(screen[:, 1].max()))
        if x1 < x0 or y1 < y0:
            continue
        a, b, c = screen
        denominator = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(denominator) < 1e-8:
            continue
        yy, xx = np.mgrid[y0:y1 + 1, x0:x1 + 1]
        xx, yy = xx + .5, yy + .5
        wa = ((b[1] - c[1]) * (xx - c[0]) + (c[0] - b[0]) * (yy - c[1])) / denominator
        wb = ((c[1] - a[1]) * (xx - c[0]) + (a[0] - c[0]) * (yy - c[1])) / denominator
        wc = 1 - wa - wb
        depth = wa * a[2] + wb * b[2] + wc * c[2]
        current_depth = zbuf[y0:y1 + 1, x0:x1 + 1]
        mask = (wa >= -1e-6) & (wb >= -1e-6) & (wc >= -1e-6) & (depth >= current_depth - 1e-7)
        if not mask.any():
            continue
        color = wa[..., None] * colors[0] + wb[..., None] * colors[1] + wc[..., None] * colors[2]
        target = bg[y0:y1 + 1, x0:x1 + 1]
        old_alpha = target[..., 3] / 255
        new_alpha = alpha + old_alpha * (1 - alpha)
        composite = (color * alpha + target[..., :3] * old_alpha[..., None] * (1 - alpha)) / np.maximum(new_alpha[..., None], 1e-8)
        target[mask, :3] = composite[mask]
        target[mask, 3] = new_alpha[mask] * 255
        if alpha >= .999:
            current_depth[mask] = depth[mask]
    object_image = Image.fromarray(np.uint8(np.clip(bg, 0, 255)), "RGBA")
    shadow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow)
    shadow_width = min(w * .63, span[0] * scale * .8)
    shadow_y = min(h * .89, -low[1] * scale + oy + 4 * supersample)
    sd.ellipse([w / 2 - shadow_width / 2, shadow_y - h * .035, w / 2 + shadow_width / 2, shadow_y + h * .035], fill=(34, 36, 71, 32))
    shadow = shadow.filter(ImageFilter.GaussianBlur(8 * supersample))
    result = Image.alpha_composite(shadow, object_image)
    return result.resize((width, height), Image.Resampling.LANCZOS)


def fit_label(draw, label, max_width, start_size=21, bold=True):
    for size in range(start_size, 11, -1):
        f = font(size, bold)
        if draw.textlength(label, font=f) <= max_width:
            return f
    return font(12, bold)


def rarity_color(model):
    id_ = model["id"]
    if id_.startswith("OBJ_"):
        tier = id_.split("_")[1][0]
        return RARITY[{"C": 0, "U": 1, "R": 2, "E": 3, "L": 4, "M": 5}.get(tier, 0)]
    return PURPLE


def make_sheet(models, previews, path, title, subtitle, columns=6, cell_w=350, cell_h=306):
    rows = math.ceil(len(models) / columns)
    margin, header, gap, footer = 36, 136, 14, 54
    width = margin * 2 + columns * cell_w + (columns - 1) * gap
    height = header + rows * cell_h + (rows - 1) * gap + footer
    sheet = Image.new("RGB", (width, height), (244, 245, 250))
    draw = ImageDraw.Draw(sheet)
    draw.text((margin, 22), "ASPI FOLIE / ATELIER 3D", fill=PURPLE, font=font(16, True))
    draw.text((margin, 49), title, fill=NAVY, font=font(34, True))
    draw.text((margin, 98), subtitle, fill=MUTED, font=font(16))
    for index, model in enumerate(models):
        x = margin + (index % columns) * (cell_w + gap)
        y = header + (index // columns) * (cell_h + gap)
        draw.rounded_rectangle([x, y, x + cell_w, y + cell_h], radius=18, fill=(255, 255, 255), outline=(227, 230, 241), width=1)
        strip = rarity_color(model)
        draw.rounded_rectangle([x + 14, y + 14, x + 67, y + 19], radius=2, fill=strip)
        im = previews[model["id"]].copy()
        im.thumbnail((cell_w - 16, cell_h - 72), Image.Resampling.LANCZOS)
        sheet.paste(im, (x + (cell_w - im.width) // 2, y + 12), im)
        name_font = fit_label(draw, model["name"], cell_w - 34, 20)
        draw.text((x + 17, y + cell_h - 55), model["name"], fill=NAVY, font=name_font)
        draw.text((x + 17, y + cell_h - 27), model["id"], fill=MUTED, font=font(13))
    draw.text((margin, height - 31), "Géométrie réelle du jeu • Rendu d'atelier • Éclairage final dans Roblox Studio", fill=MUTED, font=font(13))
    path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path)


def make_hero(models, previews, path):
    by_id = {model["id"]: model for model in models}
    # A designed spread across rarity families, rather than the first six IDs.
    preferred = ["OBJ_C01", "OBJ_U01", "OBJ_R01", "OBJ_E01", "OBJ_L01", "OBJ_M01"]
    chosen = [by_id[item] for item in preferred if item in by_id]
    make_sheet(chosen, previews, path, "Des trouvailles qui ont une silhouette.", "Six objets du catalogue • Modèles fournis en natif Roblox et en GLB", columns=3, cell_w=540, cell_h=440)


def make_brand_visuals(models, output):
    """Compose brand artwork from real rendered assets, with no fake gameplay UI."""
    by_id = {model["id"]: model for model in models}
    width, height = 1920, 1080
    yy, xx = np.mgrid[0:height, 0:width]
    t = np.clip((xx / width * .45 + yy / height * .55), 0, 1)
    low = np.array([33, 24, 75.])
    high = np.array([99, 60, 166.])
    rgb = low[None, None, :] * (1 - t[..., None]) + high[None, None, :] * t[..., None]
    image = Image.fromarray(np.uint8(rgb), "RGB").convert("RGBA")
    d = ImageDraw.Draw(image)
    d.ellipse((1030, 165, 1790, 925), fill=(35, 180, 172, 255))
    d.ellipse((1060, 195, 1760, 895), outline=(83, 211, 195, 255), width=4)
    # Fixed seed and simple graphic accents keep builds deterministic.
    rng = np.random.default_rng(7103)
    for _ in range(42):
        x, y = int(rng.integers(45, 1875)), int(rng.integers(35, 1010))
        radius = int(rng.integers(2, 6))
        d.ellipse((x-radius,y-radius,x+radius,y+radius),fill=(147,122,199,150))
    d.rounded_rectangle((90, 98, 515, 145), radius=23, fill=(249, 203, 78, 255))
    d.text((115, 108), "LE GRAND BAZAR T'ATTEND", font=font(23, True), fill=(40, 29, 71))
    for label, y in [("ASPI", 190), ("FOLIE", 358)]:
        d.text((97, y + 11), label, font=font(162, True), fill=(15, 14, 45), stroke_width=4, stroke_fill=(15,14,45))
        d.text((88, y), label, font=font(162, True), fill=(255, 247, 224), stroke_width=2, stroke_fill=(255,247,224))
    d.text((102, 584), "ASPIRE. VENDS. ÉVOLUE.", fill=(113, 236, 218), font=font(37, True))
    d.text((103, 651), "Un petit aspi. Un immense bazar.", fill=(236, 228, 255), font=font(29))
    d.text((103, 693), "Des trouvailles à collectionner.", fill=(236, 228, 255), font=font(29))

    def paste_model(id_, x, y, w, h, angle=0):
        if id_ not in by_id:
            return
        rendered = render_model(by_id[id_], w, h, 1.5)
        if angle:
            rendered = rendered.rotate(angle, resample=Image.Resampling.BICUBIC, expand=True)
        image.alpha_composite(rendered, (x, y))

    paste_model("ASP_07", 1070, 225, 670, 690, -7)
    paste_model("OBJ_C04", 864, 168, 280, 250, 13)
    paste_model("OBJ_U01", 1570, 105, 280, 250, -12)
    paste_model("OBJ_R08", 1650, 545, 240, 270, -11)
    paste_model("OBJ_C01", 811, 659, 270, 290, 8)
    paste_model("OBJ_L01", 1287, 802, 270, 242, -7)
    d = ImageDraw.Draw(image)
    d.text((102, 990), "VISUEL DE MARQUE · MODÈLES 3D DU JEU", fill=(192, 181, 218), font=font(18, True))
    image.convert("RGB").save(output / "ASPI_FOLIE_miniature_1920x1080.png")

    icon = Image.new("RGBA", (512,512), (62,38,122,255))
    draw = ImageDraw.Draw(icon)
    draw.ellipse((16,50,496,530),fill=(44,197,182,255))
    draw.ellipse((39,73,473,507),outline=(112,238,216,255),width=4)
    if "ASP_07" in by_id:
        im = render_model(by_id["ASP_07"],350,355,2)
        icon.alpha_composite(im,(78,107))
    if "OBJ_C01" in by_id:
        im=render_model(by_id["OBJ_C01"],135,130,2)
        icon.alpha_composite(im,(-5,302))
    if "OBJ_R08" in by_id:
        im=render_model(by_id["OBJ_R08"],122,153,2)
        icon.alpha_composite(im,(388,245))
    draw=ImageDraw.Draw(icon)
    draw.text((256,20), "ASPI", anchor="mt", font=font(92,True), fill=(255,245,218),stroke_width=6,stroke_fill=(33,24,75))
    draw.text((256,404), "FOLIE", anchor="mt", font=font(77,True), fill=(255,245,218),stroke_width=6,stroke_fill=(33,24,75))
    icon.convert("RGB").save(output / "ASPI_FOLIE_icone_512.png")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, default=ROOT / "assets3d/models.json")
    parser.add_argument("--output", type=Path, default=ROOT / "art/previews")
    args = parser.parse_args()
    models = json.loads(args.manifest.read_text())["models"]
    args.output.mkdir(parents=True, exist_ok=True)
    previews = {}
    for index, model in enumerate(models):
        im = render_model(model, width=520, height=400, supersample=1.5)
        im.save(args.output / f"{model['id']}.png")
        previews[model["id"]] = im
        if (index + 1) % 10 == 0:
            print(f"Rendered {index + 1}/{len(models)}", flush=True)
    objects = [model for model in models if model["category"] == "Objects"]
    equipment = [model for model in models if model["category"] in ("VacuumBodies", "Modules")]
    decor = [model for model in models if model["category"] == "Decor"]
    out = args.output.parent
    make_sheet(objects, previews, out / "ASPI_FOLIE_60_objets.png", "La collection complète", "62 trouvailles • Six familles de rareté • Identifiants identiques au catalogue du jeu")
    make_sheet(equipment, previews, out / "ASPI_FOLIE_equipement.png", "L'atelier des aspirateurs", "Châssis, buses et réservoirs • Pièces 3D distinctes • Assemblage natif dans le jeu", columns=5, cell_w=380, cell_h=340)
    make_sheet(decor, previews, out / "ASPI_FOLIE_decor.png", "Les repères de la salle", "Décors fonctionnels et éléments d'identité • Géométrie native réutilisable", columns=4, cell_w=430, cell_h=360)
    make_hero(models, previews, out / "ASPI_FOLIE_apercu_3D.png")
    make_brand_visuals(models, out)
    print(json.dumps({"previews": len(previews), "sheets": 4, "brand_visuals": 2, "output": str(out)}))


if __name__ == "__main__":
    main()
