#!/usr/bin/env python3
"""Give the authored models the punchy 'Roblox simulator' look.

Popular Roblox simulators read on a phone because their props are chunky and
their colours are saturated and bright. This pass boosts saturation and value of
every authored part colour (HSV space), keeps whites/greys clean, and records a
`style` marker so it is idempotent. Geometry is untouched; tools/build_place.py
then embeds the recoloured parts into the place.
"""
from __future__ import annotations

import colorsys
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MANIFEST = ROOT / "assets3d/models.json"
STYLE = "roblox-pop-v2"


def pop(rgb):
    r, g, b = [c / 255 for c in rgb]
    h, s, v = colorsys.rgb_to_hsv(r, g, b)
    if s < 0.10:
        # Neutral: keep it neutral but a touch brighter (cleaner whites).
        v = min(1.0, v * 1.06 + 0.02)
    else:
        s = min(1.0, s * 1.28 + 0.04)
        v = min(1.0, v * 1.08 + 0.03)
    r, g, b = colorsys.hsv_to_rgb(h, s, v)
    return [int(round(r * 255)), int(round(g * 255)), int(round(b * 255))]


def main():
    data = json.loads(MANIFEST.read_text())
    if data.get("style") == STYLE:
        print("Models already stylized")
        return
    parts = 0
    for model in data["models"]:
        for part in model["parts"]:
            part["color"] = pop(part["color"])
            parts += 1
    data["style"] = STYLE
    MANIFEST.write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n")
    print(json.dumps({"stylized_parts": parts, "style": STYLE}))


if __name__ == "__main__":
    main()
