# Draws CloudeMap_FlowUp's pins the way FlowUp draws its own map pins: FlowUp's circle (dark) and
# ring (accent) with its step glyph or step icon in the middle. FlowUp's Media textures used here
# are GPL-3.0-or-later (only logo.tga and ban_*.tga are not); the glyphs use FlowUp's bundled
# Liberation Sans Bold (OFL-1.1). Usage: python3 -I make_pins.py <FlowUp folder> <out Gfx folder>
import sys
from PIL import Image, ImageDraw, ImageFont, ImageChops
fu, out = sys.argv[1], sys.argv[2]
S = 128
DARK = (0.06, 0.07, 0.12, 0.92)            # MapPin.lua: bg colour, alpha 0.92
ACCENT = (0, 0.69, 0.81)                   # its default accent: the ring
ICON = 0.62                                # icon size against the pin
GLYPH = {  # UI.lua GLYPH: type letter -> glyph, colour (A/T use the theme's icon colour, gold)
    "C": ("o", (0.75, 0.85, 0.8)), "A": ("!", (1, 0.82, 0)), "T": ("?", (1, 0.82, 0)),
    "K": ("^", (0.55, 0.85, 0.7)), "V": (">", (0.9, 0.9, 0.9)), "S": ("$", (0.6, 0.75, 0.85)),
    "N": ("i", (0.6, 0.6, 0.6)), "D": ("D", (0.75, 0.62, 1)),
}
STEP = {  # UI.lua ICON_O: step kind -> its icon, tinted
    "kill": (1, 0.44, 0.38), "loot": (0.92, 0.76, 0.42), "group": (1, 0.82, 0), "fork": (0, 0.69, 0.81),
}

def tint(im, rgb, a=1.0):
    im = im.convert("RGBA")
    r, g, b, al = im.split()
    f = lambda ch, k: ch.point(lambda v: int(v * k))
    return Image.merge("RGBA", (f(r, rgb[0]), f(g, rgb[1]), f(b, rgb[2]), f(al, a)))

def base():
    p = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    p.alpha_composite(tint(Image.open(fu + "/Media/circle.tga").resize((S, S), Image.LANCZOS), DARK[:3], DARK[3]))
    p.alpha_composite(tint(Image.open(fu + "/Media/ring.tga").resize((S, S), Image.LANCZOS), ACCENT))
    return p

font = ImageFont.truetype(fu + "/Fonts/LiberationSans-Bold.ttf", int(S * 0.5))
for key, (ch, rgb) in GLYPH.items():
    p = base()
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    col = tuple(int(c * 255) for c in rgb) + (255,)
    # outline like the game's font shadow, then the glyph, centred on its ink
    l, t, r, b = d.textbbox((0, 0), ch, font=font)
    x, y = (S - (r - l)) / 2 - l, (S - (b - t)) / 2 - t
    d.text((x, y), ch, font=font, fill=col, stroke_width=3, stroke_fill=(0, 0, 0, 200))
    p.alpha_composite(layer)
    p.save(f"{out}/Pin_{key}.tga")
for key, rgb in STEP.items():
    p = base()
    n = int(S * ICON)
    icon = tint(Image.open(f"{fu}/Media/step_{key}.tga").resize((n, n), Image.LANCZOS), rgb)
    p.alpha_composite(icon, ((S - n) // 2, (S - n) // 2))
    p.save(f"{out}/Pin_{key}.tga")
# a preview strip
names = list(GLYPH) + list(STEP)
strip = Image.new("RGBA", (S * len(names), S), (90, 120, 60, 255))
for i, k in enumerate(names):
    strip.alpha_composite(Image.open(f"{out}/Pin_{k}.tga").convert("RGBA"), (S * i, 0))
strip.resize((48 * len(names), 48), Image.LANCZOS).save("/home/claude/gfx/pins_preview.png")
