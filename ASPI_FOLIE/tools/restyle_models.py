#!/usr/bin/env python3
"""ASPI FOLIE v4 art pass: a more grown-up look for the native models.

* Removes the cartoon faces (eyes, eye shines, smiles, cheeks) that the v3
  collectibles carried; objects are objects again, not mascots.
* Deepens pastel colours towards richer, more saturated jewel tones and cools
  the near-whites so parts stop reading as toy plastic.
* Promotes materials: gold/brass/steel tones become Metal, crystal blues and
  glass shines become Glass, neon accents are kept but slightly darkened.
The pass records a `style` marker in the manifest and is idempotent.
Run after generate_models.py + stylize_models.py, before build_place.py.
"""
from __future__ import annotations

import colorsys
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "assets3d/models.json"
STYLE = "aspi-premium-v4"
FACE_PART = re.compile(r"^F(EyeWhite|Eye|Shine|Smile|Cheek)-?\d*$")
KEEP_FACE = {"DEC_MADO", "OBJ_M11"}  # the shopkeeper and the gold bust are characters


def premium(rgb, material):
    r, g, b = [c / 255 for c in rgb]
    h, s, v = colorsys.rgb_to_hsv(r, g, b)
    if s < 0.12:
        # Neutrals: keep whites clean but slightly cooler and darken light greys.
        v = min(1.0, v * 0.97)
    else:
        # Richer chroma, a touch less brightness: jewel tones instead of candy.
        s = min(1.0, s * 1.12 + 0.03)
        v = min(1.0, v * 0.93 + 0.01)
    if material == "Neon":
        v = min(1.0, v * 0.95)
    r, g, b = colorsys.hsv_to_rgb(h, s, v)
    return [int(round(r * 255)), int(round(g * 255)), int(round(b * 255))]


def promote_material(rgb, material, name):
    if material != "SmoothPlastic":
        return material
    r, g, b = [c / 255 for c in rgb]
    h, s, v = colorsys.rgb_to_hsv(r, g, b)
    hue = h * 360
    lower = name.lower()
    if 38 <= hue <= 56 and s > 0.55 and v > 0.7:
        return "Metal"  # gold and brass
    if s < 0.16 and 0.45 < v < 0.9 and any(key in lower for key in ("metal", "steel", "bolt", "nut", "gear", "shaft", "cap", "rim", "hub", "wheel", "frame", "blade", "spoon", "fork", "knife", "key", "coin", "ring", "band")):
        return "Metal"
    if any(key in lower for key in ("gem", "crystal", "glass", "lens", "jewel", "prism", "diamond", "ice")):
        return "Glass"
    return material


def main():
    data = json.loads(MANIFEST.read_text())
    if data.get("style") == STYLE:
        print("Models already restyled")
        return
    removed, recoloured, promoted = 0, 0, 0
    for model in data["models"]:
        keep_faces = model["id"] in KEEP_FACE or model["category"] != "Objects"
        parts = []
        for part in model["parts"]:
            if not keep_faces and FACE_PART.match(part["name"]):
                removed += 1
                continue
            material = promote_material(part["color"], part.get("material", "SmoothPlastic"), part["name"])
            if material != part.get("material", "SmoothPlastic"):
                promoted += 1
                part["material"] = material
            part["color"] = premium(part["color"], part.get("material", "SmoothPlastic"))
            recoloured += 1
            parts.append(part)
        assert parts, model["id"]
        model["parts"] = parts
    data["style"] = STYLE
    MANIFEST.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n")
    print(json.dumps({"removed_face_parts": removed, "recoloured_parts": recoloured, "promoted_materials": promoted, "style": STYLE}))


if __name__ == "__main__":
    main()
