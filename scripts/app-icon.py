#!/usr/bin/env python3
"""Draws the SwiftUI app's icon and writes every file made from it.

    pip install shapely pillow
    python3 scripts/app-icon.py

The mark is a black weight plate with an orange middle and a bite out of its right side, so the plate reads as a C
and the middle as a second, smaller one. This script is its source: change the numbers here, never the files below.

- Compound/SupportingFiles/AppIcon.icon      the released app: white ground, dark gray in dark
- Compound/SupportingFiles/AppIcon-dev.icon  the Development and Mock schemes: orange ground, white middle
- the PNGs the share cards show, and the widget extension's own icon
- Assets.xcassets/LaunchMark.imageset        the plate before the bite, for the launch screen
"""

import json
import math
import struct
from pathlib import Path

from PIL import Image, ImageDraw
from shapely.geometry import LineString, Point, Polygon

ROOT = Path(__file__).resolve().parent.parent
FILES = ROOT / "Compound/SupportingFiles"
ASSETS = FILES / "Assets.xcassets"
WIDGET = ROOT / "WorkoutSessionActivity/Assets.xcassets"

SIZE = 1024
CENTER = (506, 512)
PLATE, MIDDLE, HOLE = 344, 176, 110  # radii
GRIP_RADIUS, GRIP_WIDTH = 260, 64  # the two hand holes: a line this far out, this wide
GRIPS = ((74, 122), (210, 258))  # degrees, clockwise from three o'clock
# The bite: one jaw, as arcs from tooth to tooth (radius, then where the arc ends).
BITE_START = (727.4, 218.6)
TEETH = (
    (54.1, (644.6, 268.4)),
    (65.0, (582.3, 366.2)),
    (71.7, (577.8, 494.1)),
    (71.7, (641.8, 604.9)),
    (65.0, (742.8, 662.0)),
    (54.1, (839.2, 667.1)),
)
BITE_OUTSIDE = ((1246.9, 590.3), (1123.5, 95.0))
SEAM = 4  # the plate runs this far under the middle, so that no light shows between them

BLACK, WHITE = (0, 0, 0), (255, 255, 255)
DARK = (28, 28, 30)
# Apple's system orange, in light and in dark. An icon cannot use the dynamic color.
ORANGE, ORANGE_DARK = (255, 141, 40), (255, 146, 48)


def disc(radius):
    return Point(CENTER).buffer(radius, quad_segs=90)


def grip(start, end):
    steps = [math.radians(start + (end - start) * i / 60) for i in range(61)]
    line = [(CENTER[0] + GRIP_RADIUS * math.cos(a), CENTER[1] + GRIP_RADIUS * math.sin(a)) for a in steps]
    return LineString(line).buffer(GRIP_WIDTH / 2, quad_segs=32)


def arc(start, end, radius):
    """The short way round, counterclockwise on screen (SVG's `A r r 0 0 0`)."""
    (x1, y1), (x2, y2) = start, end
    chord = math.dist(start, end)
    radius = max(radius, chord / 2)
    rise = math.sqrt(radius**2 - (chord / 2) ** 2)
    cx = (x1 + x2) / 2 + rise * (y2 - y1) / chord
    cy = (y1 + y2) / 2 - rise * (x2 - x1) / chord
    first = math.atan2(y1 - cy, x1 - cx)
    turn = (math.atan2(y2 - cy, x2 - cx) - first) % (2 * math.pi) - 2 * math.pi
    return [(cx + radius * math.cos(first + turn * i / 40), cy + radius * math.sin(first + turn * i / 40)) for i in range(1, 41)]


def bite():
    points = [BITE_START]
    for radius, end in TEETH:
        points += arc(points[-1], end, radius)
    return Polygon(points + list(BITE_OUTSIDE))


def shapes(taken=None):
    taken = bite() if taken is None else taken
    plate = disc(PLATE) - disc(MIDDLE - SEAM) - taken
    for ends in GRIPS:
        plate -= grip(*ends)
    return plate, disc(MIDDLE) - disc(HOLE) - taken


def parts(shape):
    return list(shape.geoms) if hasattr(shape, "geoms") else [shape]


def svg(shape, color):
    rings = [r for p in parts(shape.simplify(0.02)) for r in (p.exterior, *p.interiors)]
    path = "".join("M" + "L".join(f"{x:.2f} {y:.2f}" for x, y in list(r.coords)[:-1]) + "Z" for r in rings)
    fill = "#%02x%02x%02x" % color
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{SIZE}" height="{SIZE}" viewBox="0 0 {SIZE} {SIZE}">'
        f'<path fill="{fill}" fill-rule="evenodd" d="{path}"/></svg>\n'
    )


def png(path, size, ground, plate_color, middle_color):
    big = 4096
    image = Image.new("RGB", (big, big), ground)
    for shape, color in zip(shapes(), (plate_color, middle_color)):
        mask = Image.new("L", (big, big), 0)
        draw = ImageDraw.Draw(mask)
        for part in parts(shape):
            draw.polygon([(x * 4, y * 4) for x, y in part.exterior.coords], fill=255)
            for hole in part.interiors:
                draw.polygon([(x * 4, y * 4) for x, y in hole.coords], fill=0)
        image.paste(color, mask=mask)
    image.resize((size, size), Image.LANCZOS).save(path, optimize=True)


def display_p3(color):
    """An sRGB color's own numbers in Display P3."""
    linear = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in (v / 255 for v in color)]
    rows = ((0.8224620, 0.1775380, 0), (0.0331942, 0.9668058, 0), (0.0170826, 0.0723974, 0.9105199))
    mixed = [sum(a * b for a, b in zip(row, linear)) for row in rows]
    return tuple(round(255 * (12.92 * c if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055)) for c in mixed)


def display_p3_profile():
    """A small ICC profile: Display P3's primaries, as seen in ICC's own D50 light, with sRGB's curve."""

    def fixed(*values):
        return b"".join(struct.pack(">i", round(v * 65536)) for v in values)

    def words(text):
        return b"mluc" + struct.pack(">4xII4sII", 1, 12, b"enUS", 2 * len(text), 28) + text.encode("utf-16-be")

    curve = b"para" + struct.pack(">4xHH", 3, 0) + fixed(2.4, 1 / 1.055, 0.055 / 1.055, 1 / 12.92, 0.04045)
    tags = {
        b"desc": words("Display P3"),
        b"cprt": words("Public domain"),
        b"wtpt": b"XYZ \0\0\0\0" + fixed(0.96420, 1, 0.82491),
        b"chad": b"sf32\0\0\0\0"
        + fixed(1.04788, 0.02292, -0.05020, 0.02959, 0.99048, -0.01706, -0.00923, 0.01508, 0.75168),
        b"rXYZ": b"XYZ \0\0\0\0" + fixed(0.51512, 0.24120, -0.00105),
        b"gXYZ": b"XYZ \0\0\0\0" + fixed(0.29198, 0.69225, 0.04189),
        b"bXYZ": b"XYZ \0\0\0\0" + fixed(0.15710, 0.06657, 0.78407),
        b"rTRC": curve,
        b"gTRC": curve,
        b"bTRC": curve,
    }
    table, body, start = b"", b"", 128 + 4 + 12 * len(tags)
    for name, data in tags.items():
        table += name + struct.pack(">II", start + len(body), len(data))
        body += data + bytes(-len(data) % 4)
    header = struct.pack(">I4xI4s4s4s", start + len(body), 0x04000000, b"mntr", b"RGB ", b"XYZ ")
    header += struct.pack(">6H", 2026, 12, 30, 0, 0, 0) + b"acsp" + bytes(28) + fixed(0.96420, 1, 0.82491)
    return header + bytes(128 - len(header)) + struct.pack(">I", len(tags)) + table + body


def launch_mark():
    """The whole plate, cut to its own edge and clear around it. LaunchOpening draws the same one over it.

    iOS shows a launch picture's numbers as they are, with no color matching, and every screen the app runs on is a
    Display P3 one. So the orange is written in Display P3's numbers, or it would be stronger there than in the app.
    """
    folder = ASSETS / "LaunchMark.imageset"
    folder.mkdir(exist_ok=True)
    whole = shapes(Polygon())
    profile = display_p3_profile()
    images = []
    # Large enough for the widest screen of its kind: the plate is 0.37 of the narrow side.
    for idiom, scale, pixels in (("iphone", 2, 326), ("iphone", 3, 489), ("ipad", 2, 768)):
        for look, (_, *colors) in (("light", LIGHT), ("dark", NIGHT)):
            colors = [display_p3(color) for color in colors]
            unit = pixels * 8 / (2 * PLATE)
            big = Image.new("RGBA", (pixels * 8, pixels * 8), (*colors[0], 0))
            for shape, color in zip(whole, colors):
                mask = Image.new("L", big.size, 0)
                draw = ImageDraw.Draw(mask)
                for part in parts(shape):
                    for ring, fill in ((part.exterior, 255), *((hole, 0) for hole in part.interiors)):
                        points = [((x - CENTER[0] + PLATE) * unit, (y - CENTER[1] + PLATE) * unit) for x, y in ring.coords]
                        draw.polygon(points, fill=fill)
                big.paste((*color, 255), mask=mask)
            name = f"LaunchMark-{idiom}-{look}@{scale}x.png"
            big.resize((pixels, pixels), Image.LANCZOS).save(folder / name, optimize=True, icc_profile=profile)
            image = {"filename": name, "idiom": idiom, "scale": f"{scale}x"}
            if look == "dark":
                image["appearances"] = [{"appearance": "luminosity", "value": "dark"}]
            images.append(image)
    document = {"images": images, "info": {"author": "xcode", "version": 1}}
    (folder / "Contents.json").write_text(json.dumps(document, indent=2) + "\n")


def solid(color):
    return {"solid": "srgb:" + ",".join(f"{c / 255:.5f}" for c in color) + ",1.00000"}


def gray(level):
    return {"solid": f"extended-gray:{level:.5f},1.00000"}


# The light color is the entry with no appearance. A "fill" beside the list makes Xcode ignore the list.
def layer(name, light, dark, tinted):
    return {
        "fill-specializations": [
            {"value": solid(light)},
            {"appearance": "dark", "value": solid(dark)},
            {"appearance": "tinted", "value": gray(tinted)},
        ],
        "glass": False,
        "image-name": f"{name}.svg",
        "name": name,
    }


def bundle(name, ground, plate_colors, middle_colors):
    """An Icon Composer document. Its first layer is the front one."""
    folder = FILES / f"{name}.icon"
    (folder / "Assets").mkdir(parents=True, exist_ok=True)
    plate, middle = shapes()
    (folder / "Assets/Plate.svg").write_text(svg(plate, plate_colors[0]))
    (folder / "Assets/Middle.svg").write_text(svg(middle, middle_colors[0]))
    document = {
        "fill-specializations": [{"value": solid(ground[0])}, {"appearance": "dark", "value": solid(ground[1])}],
        "groups": [
            {
                "layers": [layer("Middle", *middle_colors, 0.6), layer("Plate", *plate_colors, 1)],
                "name": "Bitten plate",
                "shadow": {"kind": "none", "opacity": 0},
                "specular": False,
                "translucency": {"enabled": False, "value": 0},
            }
        ],
        "supported-platforms": {"squares": "shared"},
    }
    (folder / "icon.json").write_text(json.dumps(document, indent=2) + "\n")


LIGHT = (WHITE, BLACK, ORANGE)
NIGHT = (DARK, WHITE, ORANGE_DARK)


def main():
    bundle("AppIcon", (WHITE, DARK), (BLACK, WHITE), (ORANGE, ORANGE_DARK))
    bundle("AppIcon-dev", (ORANGE, ORANGE_DARK), (BLACK, BLACK), (WHITE, WHITE))
    png(ASSETS / "AppIconInternalDefaultAsset.imageset/CompoundDefault.png", SIZE, *LIGHT)
    png(ASSETS / "AppIconInternalDarkAsset.imageset/CompoundDark.png", SIZE, *NIGHT)
    png(WIDGET / "AppIcon.appiconset/CompoundDefault.png", SIZE, *LIGHT)
    png(WIDGET / "AppIcon.appiconset/CompoundDark.png", SIZE, *NIGHT)
    launch_mark()
    for name, colors in (("Default", LIGHT), ("Dark", NIGHT)):
        folder = WIDGET / f"AppIconInternal{'' if name == 'Default' else 'Dark'}.imageset"
        for scale, suffix in enumerate(("", " 1", " 2"), 1):
            png(folder / f"Compound{name}{suffix}.png", 20 * scale, *colors)


if __name__ == "__main__":
    main()
