#!/usr/bin/env python3
"""Generate FramedGemini app icon PNGs and Contents.json."""

from PIL import Image, ImageDraw
import json
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT_DIR = os.path.join(ROOT, "FramedGemini", "Assets.xcassets", "AppIcon.appiconset")

def make_base(size=1024):
    img = Image.new("RGBA", (size, size), (12, 14, 20, 255))
    draw = ImageDraw.Draw(img)

    for radius in range(420, 0, -8):
        alpha = int(40 * (1 - radius / 420))
        draw.ellipse(
            (size / 2 - radius, size / 2 - radius, size / 2 + radius, size / 2 + radius),
            fill=(255, 189, 71, alpha),
        )

    draw.rounded_rectangle((230, 230, 794, 794), radius=96, outline=(255, 189, 71, 230), width=26)

    bracket = 110
    width = 20
    for x, y, sx, sy in ((230, 230, 1, 1), (794, 230, -1, 1), (794, 794, -1, -1), (230, 794, 1, -1)):
        draw.line((x, y, x + sx * bracket, y), fill=(51, 230, 140, 255), width=width)
        draw.line((x, y, x, y + sy * bracket), fill=(51, 230, 140, 255), width=width)

    draw.line([(390, 520), (485, 620), (650, 400)], fill=(255, 255, 255, 245), width=44, joint="curve")
    for point in ((390, 520), (650, 400)):
        draw.ellipse((point[0] - 22, point[1] - 22, point[0] + 22, point[1] + 22), fill=(255, 255, 255, 245))

    return img

def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    base = make_base()
    specs = [
        (20, 2, "iphone"),
        (20, 3, "iphone"),
        (29, 2, "iphone"),
        (29, 3, "iphone"),
        (40, 2, "iphone"),
        (40, 3, "iphone"),
        (60, 2, "iphone"),
        (60, 3, "iphone"),
        (76, 2, "ipad"),
        (83.5, 2, "ipad"),
        (1024, 1, "ios-marketing"),
    ]

    images = []
    for points, scale, idiom in specs:
        pixels = int(round(points * scale))
        filename = f"AppIcon-{pixels}.png"
        base.resize((pixels, pixels), Image.LANCZOS).save(os.path.join(OUT_DIR, filename))
        images.append({"idiom": idiom, "size": f"{points}x{points}", "scale": f"{scale}x", "filename": filename})

    with open(os.path.join(OUT_DIR, "Contents.json"), "w") as file:
        json.dump({"images": images, "info": {"author": "xcode", "version": 1}}, file, indent=2)

    print(f"Generated {len(images)} app icon files in {OUT_DIR}")

if __name__ == "__main__":
    main()
