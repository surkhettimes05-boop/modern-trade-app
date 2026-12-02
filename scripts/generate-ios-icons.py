#!/usr/bin/env python3
"""Export the approved PASALHO website icon at every iOS AppIcon size."""

import json
from decimal import Decimal
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets/branding/pasalho-icon.png"
ICON_SET = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
MANIFEST = ICON_SET / "Contents.json"


def main() -> None:
    entries = json.loads(MANIFEST.read_text(encoding="utf-8"))["images"]
    with Image.open(SOURCE) as source:
        if source.width != source.height:
            raise ValueError("PASALHO source icon must be square")
        rgba = source.convert("RGBA")
        background = Image.new("RGBA", rgba.size, (255, 249, 230, 255))
        icon = Image.alpha_composite(background, rgba).convert("RGB")
        exported: dict[str, int] = {}
        for entry in entries:
            filename = entry["filename"]
            points = Decimal(entry["size"].split("x")[0])
            scale = int(entry["scale"].removesuffix("x"))
            pixels = int(points * scale)
            if filename in exported:
                if exported[filename] != pixels:
                    raise ValueError(f"Conflicting size for {filename}")
                continue
            destination = ICON_SET / filename
            icon.resize((pixels, pixels), Image.Resampling.LANCZOS).save(
                destination, format="PNG", optimize=True
            )
            with Image.open(destination) as result:
                if result.size != (pixels, pixels) or result.mode != "RGB":
                    raise ValueError(f"Invalid icon export: {filename}")
            exported[filename] = pixels
    print(f"Exported {len(exported)} opaque PASALHO iOS app icons")


if __name__ == "__main__":
    main()
