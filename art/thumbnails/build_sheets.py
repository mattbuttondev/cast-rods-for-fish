"""Builds creature thumbnail sheets (4x4 tiles of 256px, transparent, dark outline) from Studio
captures of two creatures on a magenta key backdrop (left half / right half of each capture).

Usage: python build_sheets.py <capture dir> <out dir>
Edit PAIRS / SHEETS when adding creatures. Writes <Sheet>.png and <Sheet>_Variant.png (the grey
version that mutations tint) plus one PNG per tile in out/tiles for checking.
"""
import sys
from pathlib import Path
from PIL import Image, ImageFilter, ImageChops

TILE = 256
FILL = 0.86
OUTLINE = (26, 22, 34)

PAIRS = [
    ("1796730454543-rxu1z3", "HornedPuffin", "SkogLynx"),
    ("1796730469725-5gcdf8", "RuneRaven", "Ratatoskr"),
    ("1796730473245-ky1pnm", "ThunderGoat", "GoldenBoar"),
    ("1796730477489-squs0q", "YggdrasilStag", None),
    ("1796730490470-noxshn", "BilgeRat", "PlunderPelican"),
    ("1796730503120-xz9ubc", "CutlassLobster", "BuccaneerLionfish"),
    ("1796730507303-n788r7", "SeaDog", "DoubloonSunfish"),
    ("1796730520707-a6veto", None, "PowderKong"),
    ("1796730531886-7knfkx", "Tanuki", None),
    ("1796730535987-he10s8", "SnowMonkey", "Kitsune"),
    ("1796730549567-wxt373", "SacredCrane", "Baku"),
    ("1796730575203-ho0cne", "Komainu", "Byakko"),
    # stage bosses (the Orochi shot's right half is a spare Byakko, not used)
    ("1796732396963-xkia0t", "Fenrir", "Megalodon"),
    ("1796732404020-18gqkl", "Orochi", None),
]

SHEETS = {
    "ThemedSheet1": [
        "HornedPuffin", "SkogLynx", "RuneRaven", "Ratatoskr",
        "ThunderGoat", "GoldenBoar", "YggdrasilStag", "Fenrir",
        "BilgeRat", "PlunderPelican", "CutlassLobster", "BuccaneerLionfish",
        "SeaDog", "DoubloonSunfish", "Megalodon", "PowderKong",
    ],
    "ThemedSheet2": [
        "Tanuki", "SnowMonkey", "Kitsune", "SacredCrane",
        "Baku", "Komainu", "Byakko", "Orochi",
    ],
}


def cut(img: Image.Image) -> Image.Image:
    """RGBA cut-out of the non-key pixels, cropped to the creature."""
    img = img.convert("RGB")
    w, h = img.size
    key = img.getpixel((2, 2))
    px = img.load()
    alpha = Image.new("L", (w, h), 0)
    ap = alpha.load()
    for y in range(h):
        for x in range(w):
            r, g, b = px[x, y]
            d = ((r - key[0]) ** 2 + (g - key[1]) ** 2 + (b - key[2]) ** 2) ** 0.5
            # magenta-ish pixels (r and b both well above g) are key spill
            spill = min(r, b) - g
            if d > 110 and not (spill > 120 and d < 170):
                ap[x, y] = 255
    # drop specks, shave one pixel of fringe
    alpha = alpha.filter(ImageFilter.MedianFilter(3)).filter(ImageFilter.MinFilter(3))
    bbox = alpha.getbbox()
    out = img.convert("RGBA")
    out.putalpha(alpha)
    out = out.crop(bbox)
    # despill: pull magenta tint out of the remaining edge pixels
    o = out.load()
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = o[x, y]
            if a:
                m = min(r, b) - g
                if m > 30:
                    o[x, y] = (r - m // 2, g, b - m // 2, a)
            else:
                o[x, y] = OUTLINE + (0,)
    return out


def tile(cutout: Image.Image) -> Image.Image:
    inner = int(TILE * FILL) - 6
    s = inner / max(cutout.width, cutout.height)
    body = cutout.resize((max(1, round(cutout.width * s)), max(1, round(cutout.height * s))), Image.LANCZOS)
    t = Image.new("RGBA", (TILE, TILE), OUTLINE + (0,))
    ox, oy = (TILE - body.width) // 2, (TILE - body.height) // 2
    # outline: the alpha grown by 2px, filled dark, under the creature
    a = Image.new("L", (TILE, TILE), 0)
    a.paste(body.getchannel("A"), (ox, oy))
    grown = a.point(lambda v: 255 if v > 40 else 0).filter(ImageFilter.MaxFilter(5))
    outline = Image.new("RGBA", (TILE, TILE), OUTLINE + (255,))
    outline.putalpha(grown)
    t.alpha_composite(outline)
    layer = Image.new("RGBA", (TILE, TILE), (0, 0, 0, 0))
    layer.paste(body, (ox, oy))
    t.alpha_composite(layer)
    return t


def variant(t: Image.Image) -> Image.Image:
    """Grey version for mutation tints: lifted luminance, outline kept dark."""
    r, g, b, a = t.split()
    lum = Image.merge("RGB", (r, g, b)).convert("L").point(lambda v: int(255 * (v / 255) ** 0.55))
    return Image.merge("RGBA", (lum, lum, lum, a))


def main():
    src, dst = Path(sys.argv[1]), Path(sys.argv[2])
    (dst / "tiles").mkdir(parents=True, exist_ok=True)
    tiles = {}
    for blob, left, right in PAIRS:
        img = Image.open(src / f"mcp-Roblox_Studio-blob-{blob}.jpg")
        w, h = img.size
        for name, box in ((left, (0, 0, w // 2, h)), (right, (w // 2, 0, w, h))):
            if name is None:
                continue
            t = tile(cut(img.crop(box)))
            tiles[name] = t
            t.save(dst / "tiles" / f"{name}.png")
    for sheet, names in SHEETS.items():
        main_img = Image.new("RGBA", (TILE * 4, TILE * 4), (0, 0, 0, 0))
        var_img = Image.new("RGBA", (TILE * 4, TILE * 4), (0, 0, 0, 0))
        for i, name in enumerate(names):
            pos = ((i % 4) * TILE, (i // 4) * TILE)
            main_img.paste(tiles[name], pos)
            var_img.paste(variant(tiles[name]), pos)
        main_img.save(dst / f"{sheet}.png")
        var_img.save(dst / f"{sheet}_Variant.png")
        print("wrote", sheet)


if __name__ == "__main__":
    main()
