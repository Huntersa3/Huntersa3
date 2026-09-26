#!/usr/bin/env python3
"""Export the exact primitive asset manifest to self-contained glTF 2.0 GLBs.

No Blender or third-party 3D dependency. Coordinates stay in Roblox studs,
Y-up. The GLB files are interchange exports; the Roblox place uses the native
parts directly and therefore requires no asset-upload IDs.
"""
from __future__ import annotations

import argparse
import copy
import hashlib
import json
import math
import struct
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[1]


def rotation_xyz(degrees):
    x, y, z = np.radians(degrees)
    rx = np.array([[1, 0, 0], [0, math.cos(x), -math.sin(x)], [0, math.sin(x), math.cos(x)]])
    ry = np.array([[math.cos(y), 0, math.sin(y)], [0, 1, 0], [-math.sin(y), 0, math.cos(y)]])
    rz = np.array([[math.cos(z), -math.sin(z), 0], [math.sin(z), math.cos(z), 0], [0, 0, 1]])
    return rx @ ry @ rz


def _flat_faces(points, faces):
    points = np.array(points, dtype=float)
    center = np.mean(points, axis=0)
    vertices, normals, triangles = [], [], []
    for face in faces:
        polygon = points[list(face)]
        normal = np.cross(polygon[1] - polygon[0], polygon[2] - polygon[0])
        if np.dot(normal, np.mean(polygon, axis=0) - center) < 0:
            polygon = polygon[::-1]
            normal = -normal
        normal /= np.linalg.norm(normal)
        base = len(vertices)
        vertices.extend(polygon)
        normals.extend([normal] * len(polygon))
        for j in range(1, len(polygon) - 1):
            triangles.append([base, base + j, base + j + 1])
    return np.array(vertices), np.array(normals), np.array(triangles)


def _sphere(segments=16, rings=10):
    # Separate poles avoid zero-area triangles found in rectangular UV grids.
    vertices = [[0, .5, 0]]
    for j in range(1, rings):
        theta = math.pi * j / rings
        for i in range(segments):
            phi = 2 * math.pi * i / segments
            vertices.append([.5 * math.sin(theta) * math.cos(phi), .5 * math.cos(theta), .5 * math.sin(theta) * math.sin(phi)])
    bottom = len(vertices)
    vertices.append([0, -.5, 0])
    triangles = []
    for i in range(segments):
        ni = (i + 1) % segments
        triangles.append([0, 1 + ni, 1 + i])
        for j in range(rings - 2):
            a, b = 1 + j * segments + i, 1 + j * segments + ni
            c, d = a + segments, b + segments
            triangles.extend([[a, b, c], [b, d, c]])
        a = 1 + (rings - 2) * segments + i
        b = 1 + (rings - 2) * segments + ni
        triangles.append([a, b, bottom])
    v = np.array(vertices)
    return v, v * 2, np.array(triangles)


def _cylinder(segments=16):
    # Roblox Cylinder uses its local X axis for length, unlike many exporters.
    vertices, normals, triangles = [], [], []
    for x in [-.5, .5]:
        for i in range(segments):
            theta = 2 * math.pi * i / segments
            vertices.append([x, .5 * math.cos(theta), .5 * math.sin(theta)])
            normals.append([0, math.cos(theta), math.sin(theta)])
    for i in range(segments):
        ni = (i + 1) % segments
        triangles.extend([[i, ni, segments + i], [ni, segments + ni, segments + i]])
    for x, sign in [(-.5, -1), (.5, 1)]:
        base = len(vertices)
        vertices.append([x, 0, 0])
        normals.append([sign, 0, 0])
        for i in range(segments):
            theta = 2 * math.pi * i / segments
            vertices.append([x, .5 * math.cos(theta), .5 * math.sin(theta)])
            normals.append([sign, 0, 0])
        for i in range(segments):
            a, b = base + 1 + i, base + 1 + (i + 1) % segments
            triangles.append([base, a, b] if sign == 1 else [base, b, a])
    return np.array(vertices), np.array(normals), np.array(triangles)


_CACHE = {}


def primitive(shape):
    if shape not in _CACHE:
        if shape == "sphere":
            mesh = _sphere()
        elif shape == "cylinder":
            mesh = _cylinder()
        elif shape == "wedge":
            mesh = _flat_faces(
                [[-.5, -.5, -.5], [.5, -.5, -.5], [-.5, -.5, .5], [.5, -.5, .5], [-.5, .5, .5], [.5, .5, .5]],
                [[0, 1, 3, 2], [2, 3, 5, 4], [0, 4, 5, 1], [0, 2, 4], [1, 5, 3]],
            )
        elif shape == "box":
            mesh = _flat_faces(
                [[-.5, -.5, -.5], [.5, -.5, -.5], [.5, .5, -.5], [-.5, .5, -.5], [-.5, -.5, .5], [.5, -.5, .5], [.5, .5, .5], [-.5, .5, .5]],
                [[0, 1, 2, 3], [4, 7, 6, 5], [0, 4, 5, 1], [3, 2, 6, 7], [0, 3, 7, 4], [1, 5, 6, 2]],
            )
        else:
            raise ValueError(f"Unsupported shape: {shape}")
        _CACHE[shape] = mesh
    return _CACHE[shape]


def part_mesh(part):
    vertices, normals, triangles = primitive(part["shape"])
    size = np.array(part["size"], dtype=float)
    if len(size) != 3 or np.any(size <= 0) or not np.isfinite(size).all():
        raise ValueError(f"Invalid size in {part.get('name')}")
    rotation = rotation_xyz(part.get("rotation", [0, 0, 0]))
    position = np.array(part.get("position", [0, 0, 0]), dtype=float)
    vertices = (vertices * size) @ rotation.T + position
    # Inverse transpose preserves ellipsoid normals under non-uniform scale.
    normals = (normals / size) @ rotation.T
    normals /= np.linalg.norm(normals, axis=1, keepdims=True)
    if not np.isfinite(vertices).all() or not np.isfinite(normals).all():
        raise ValueError(f"Non-finite geometry in {part.get('name')}")
    return vertices, normals, triangles


def validate_model(model):
    if not model.get("id") or not model.get("parts"):
        raise ValueError("Every model needs an id and at least one part")
    n_vertices = n_triangles = 0
    bounds = []
    for part in model["parts"]:
        v, n, t = part_mesh(part)
        areas = np.linalg.norm(np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]), axis=1) / 2
        if np.any(areas <= 1e-12):
            raise ValueError(f"Zero-area triangle in {model['id']}/{part['name']}")
        color = np.array(part.get("color", [255, 255, 255]), dtype=float)
        if color.shape != (3,) or not np.isfinite(color).all() or np.any(color < 0) or np.any(color > 255):
            raise ValueError("Invalid material color")
        transparency = part.get("transparency", 0)
        if not isinstance(transparency, (float, int)) or not 0 <= transparency <= 1:
            raise ValueError("Invalid transparency")
        n_vertices += len(v)
        n_triangles += len(t)
        bounds.extend([v.min(axis=0), v.max(axis=0)])
    bound = np.array(bounds)
    return {"id": model["id"], "name": model["name"], "category": model["category"], "parts": len(model["parts"]), "vertices": n_vertices, "triangles": n_triangles, "bounds": [bound.min(axis=0).round(6).tolist(), bound.max(axis=0).round(6).tolist()]}


def write_glb(model, path, source="assets3d/models.json"):
    blob = bytearray()
    gltf = {
        "asset": {"version": "2.0", "generator": "ASPI FOLIE primitive exporter 1.0", "extras": {"units": "1 unit = 1 Roblox stud", "source": source}},
        "scene": 0, "scenes": [{"name": model["name"], "nodes": []}],
        "nodes": [], "meshes": [], "materials": [], "accessors": [], "bufferViews": [], "buffers": [],
    }
    material_indices = {}

    def accessor(array, component_type, type_name, target):
        while len(blob) % 4:
            blob.append(0)
        array = np.ascontiguousarray(array)
        view_index = len(gltf["bufferViews"])
        gltf["bufferViews"].append({"buffer": 0, "byteOffset": len(blob), "byteLength": array.nbytes, "target": target})
        blob.extend(array.tobytes())
        item = {"bufferView": view_index, "componentType": component_type, "count": len(array), "type": type_name}
        if type_name == "VEC3":
            item["min"] = array.min(axis=0).tolist()
            item["max"] = array.max(axis=0).tolist()
        result = len(gltf["accessors"])
        gltf["accessors"].append(item)
        return result

    for part in model["parts"]:
        v, n, t = part_mesh(part)
        positions = accessor(v.astype("<f4"), 5126, "VEC3", 34962)
        normals = accessor(n.astype("<f4"), 5126, "VEC3", 34962)
        indices = accessor(t.reshape(-1).astype("<u4"), 5125, "SCALAR", 34963)
        # glTF material factors are linear; the authored palette is sRGB.
        srgb = [max(0, min(255, float(c))) / 255 for c in part["color"]]
        rgba = [(c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4) for c in srgb] + [1 - float(part.get("transparency", 0))]
        material_name = part.get("material", "SmoothPlastic")
        key = (tuple(rgba), material_name)
        if key not in material_indices:
            material_indices[key] = len(gltf["materials"])
            material = {"name": f"{material_name}_{len(material_indices)}", "pbrMetallicRoughness": {"baseColorFactor": rgba, "metallicFactor": .6 if material_name == "Metal" else 0, "roughnessFactor": .34 if material_name == "Metal" else .7}}
            if rgba[3] < 1:
                material["alphaMode"] = "BLEND"
                material["doubleSided"] = True
            if material_name == "Neon":
                material["emissiveFactor"] = [c * .4 for c in rgba[:3]]
            gltf["materials"].append(material)
        mesh_index = len(gltf["meshes"])
        gltf["meshes"].append({"name": part["name"], "primitives": [{"attributes": {"POSITION": positions, "NORMAL": normals}, "indices": indices, "material": material_indices[key]}]})
        node_index = len(gltf["nodes"])
        gltf["nodes"].append({"name": part["name"], "mesh": mesh_index})
        gltf["scenes"][0]["nodes"].append(node_index)
    gltf["buffers"].append({"byteLength": len(blob)})
    json_blob = json.dumps(gltf, separators=(",", ":"), ensure_ascii=False).encode("utf-8")
    json_blob += b" " * (-len(json_blob) % 4)
    blob.extend(b"\0" * (-len(blob) % 4))
    length = 12 + 8 + len(json_blob) + 8 + len(blob)
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("wb") as handle:
        handle.write(struct.pack("<4sII", b"glTF", 2, length))
        handle.write(struct.pack("<II", len(json_blob), 0x4E4F534A))
        handle.write(json_blob)
        handle.write(struct.pack("<II", len(blob), 0x004E4942))
        handle.write(blob)


def verify_glb(path):
    data = path.read_bytes()
    magic, version, length = struct.unpack_from("<4sII", data)
    assert magic == b"glTF" and version == 2 and length == len(data), path
    json_len, json_type = struct.unpack_from("<II", data, 12)
    assert json_type == 0x4E4F534A and json_len % 4 == 0
    doc = json.loads(data[20:20 + json_len])
    binary_len, binary_type = struct.unpack_from("<II", data, 20 + json_len)
    assert binary_type == 0x004E4942 and binary_len % 4 == 0
    binary = data[28 + json_len:]
    assert len(binary) == binary_len
    for view in doc["bufferViews"]:
        assert view["byteOffset"] % 4 == 0
        assert view["byteOffset"] + view["byteLength"] <= len(binary)
    arrays = []
    for acc in doc["accessors"]:
        view = doc["bufferViews"][acc["bufferView"]]
        dims = 3 if acc["type"] == "VEC3" else 1
        assert view["byteLength"] == acc["count"] * dims * 4
        dtype = "<f4" if acc["componentType"] == 5126 else "<u4"
        values = np.frombuffer(binary, dtype=dtype, count=acc["count"] * dims, offset=view["byteOffset"])
        assert np.isfinite(values).all()
        values = values.reshape(-1, dims)
        arrays.append(values)
        if "min" in acc:
            assert np.allclose(values.min(axis=0), acc["min"])
            assert np.allclose(values.max(axis=0), acc["max"])
    for mesh in doc["meshes"]:
        for primitive_ in mesh["primitives"]:
            vertices = arrays[primitive_["attributes"]["POSITION"]]
            normals = arrays[primitive_["attributes"]["NORMAL"]]
            indices = arrays[primitive_["indices"]].reshape(-1, 3)
            assert len(vertices) == len(normals)
            assert indices.max() < len(vertices)
            assert np.allclose(np.linalg.norm(normals, axis=1), 1, atol=1e-5)
            triangles = vertices[indices]
            area2 = np.linalg.norm(np.cross(triangles[:, 1] - triangles[:, 0], triangles[:, 2] - triangles[:, 0]), axis=1)
            assert np.all(area2 > 1e-12), f"Degenerate exported triangles in {path}"
            assert primitive_["material"] < len(doc["materials"])
    for node in doc["nodes"]:
        assert node["mesh"] < len(doc["meshes"])
    assert all(index < len(doc["nodes"]) for index in doc["scenes"][0]["nodes"])
    return doc


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--manifest", type=Path, default=ROOT / "assets3d/models.json")
    parser.add_argument("--output", type=Path, default=ROOT / "art/glb")
    args = parser.parse_args()
    manifest = json.loads(args.manifest.read_text())
    models = manifest["models"]
    seen, report = set(), []
    for model in models:
        assert model["id"] not in seen, "Duplicate model ID"
        seen.add(model["id"])
        metrics = validate_model(model)
        path = args.output / model["category"] / f"{model['id']}.glb"
        write_glb(model, path)
        verify_glb(path)
        metrics["file"] = str(path.relative_to(ROOT))
        metrics["bytes"] = path.stat().st_size
        report.append(metrics)
    totals = {"models": len(report), "parts": sum(m["parts"] for m in report), "vertices": sum(m["vertices"] for m in report), "triangles": sum(m["triangles"] for m in report), "bytes": sum(m["bytes"] for m in report)}
    result = {"generator": "tools/export_models.py", "units": "1 unit = 1 Roblox stud", "source": "assets3d/models.json", "source_sha256": hashlib.sha256(args.manifest.read_bytes()).hexdigest(), "verification": "GLB 2.0 header/chunks, buffer bounds, accessor counts, finite coordinates, unit normals, index bounds, positive exported triangle areas", "totals": totals, "models": report}
    args.output.parent.mkdir(parents=True, exist_ok=True)
    (args.output.parent / "asset_report.json").write_text(json.dumps(result, indent=2, ensure_ascii=False) + "\n")
    # One convenient, deliberately normalized gallery for external inspection.
    gallery = {"id": "ASPI_FOLIE_catalogue_3D", "name": "ASPI FOLIE - Catalogue 3D", "category": "Gallery", "parts": []}
    for index, (model, metrics) in enumerate(zip(models, report)):
        low, high = [np.array(bound) for bound in metrics["bounds"]]
        factor = 5.5 / max(high - low)
        center = (high + low) / 2
        origin = np.array([(index % 10) * 8., 0, (index // 10) * 8.])
        for part in model["parts"]:
            p = copy.deepcopy(part)
            p["name"] = model["id"] + "/" + p["name"]
            p["size"] = (np.array(p["size"]) * factor).tolist()
            p["position"] = ((np.array(p.get("position", [0, 0, 0])) - np.array([center[0], low[1], center[2]])) * factor + origin).tolist()
            gallery["parts"].append(p)
    gallery_path = args.output.parent / "ASPI_FOLIE_catalogue_3D.glb"
    write_glb(gallery, gallery_path)
    verify_glb(gallery_path)
    (args.output.parent / "LIRE_MOI_3D.md").write_text(f'''# ASPI FOLIE — éléments 3D

Ce dossier contient **{totals['models']} modèles originaux**, construits avec
**{totals['parts']} pièces**. Les exports individuels totalisent
**{totals['triangles']:,} triangles** (tous les modèles cumulés, pas une scène de jeu).

- `glb/Objects/` : les 60 objets de collection, identifiants identiques au catalogue.
- `glb/VacuumBodies/` : les châssis d'aspirateurs.
- `glb/Modules/` : les buses et réservoirs.
- `glb/Decor/` : les décors de la salle et du marchand.
- `ASPI_FOLIE_catalogue_3D.glb` : galerie unique, espacée en grille et normalisée
  pour inspection. Utiliser les GLB individuels pour conserver l'échelle originale.
- `ASPI_FOLIE_*.png` : planches rendues depuis la géométrie fournie.
- `previews/` : aperçu PNG transparent de chaque modèle.
- `asset_report.json` : dimensions, nombre de pièces, sommets et triangles par ID.

Les modèles sont déjà intégrés au fichier Roblox sous forme de pièces natives.
Il n'est pas nécessaire d'importer ou de téléverser ces GLB pour jouer.
Les GLB permettent de les ouvrir ou de les modifier dans un logiciel 3D externe.

## Conventions

`assets3d/models.json` est la source commune du jeu, des exports et des aperçus.
Les solides sont des boîtes, ellipsoïdes, cylindres et prismes triangulaires.
Aucune texture ni référence à un asset externe n'est nécessaire.
Les matériaux Roblox sont adaptés aux matériaux PBR glTF : leur rendu final
varie avec le logiciel et son éclairage. Les couleurs sont converties de sRGB
vers les facteurs linéaires attendus par glTF.

Unité des GLB individuels : **1 unité = 1 stud Roblox**, axe Y vertical.
Le cylindre est orienté sur son axe local X. Les rotations utilisent Rx × Ry × Rz.
Les transformations sont appliquées aux positions et normales des sommets.
Les aperçus d'atelier utilisent un éclairage directionnel et des ombres simulées ;
ils représentent les modèles livrés, pas une capture de Roblox Studio.

## Régénérer

Depuis le dossier du projet, avec Python 3, NumPy et Pillow :

```bash
python3 tools/generate_models.py
python3 tools/export_models.py
python3 tools/render_models.py
```

L'export vérifie les en-têtes GLB 2.0, les bornes des buffers et des accessors,
les coordonnées finies, les ID uniques et les surfaces des triangles.
Une inspection dans Roblox Studio reste nécessaire pour vérifier l'éclairage,
les silhouettes en jeu et la lisibilité sur téléphone.
'''.replace(f"{totals['triangles']:,}", f"{totals['triangles']:,}".replace(",", " ")))
    print(json.dumps(totals))


if __name__ == "__main__":
    main()
