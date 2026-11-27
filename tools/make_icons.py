# Draws CloudeMap_FlowUp's icon (CloudeMap's icon split with an original half) and its pin.
import sys, math
from PIL import Image, ImageDraw, ImageFilter
cm_icon, out_dir = sys.argv[1], sys.argv[2]
S = 512
CYAN, DCYAN, NAVY, GOLD, WHITE = (40, 200, 235, 255), (10, 120, 160, 255), (14, 18, 38, 255), (255, 205, 60, 255), (255, 255, 255, 255)

def chevron(d, cx, cy, w, h, t, fill):
    d.line([(cx - w, cy + h), (cx, cy), (cx + w, cy + h)], fill=fill, width=t, joint="curve")

# --- icon: CloudeMap's art top-left, ours bottom-right of the diagonal
base = Image.open(cm_icon).convert("RGBA").resize((S, S), Image.LANCZOS)
half = Image.new("RGBA", (S, S), NAVY)
d = ImageDraw.Draw(half)
# soft glow behind the target
glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
ImageDraw.Draw(glow).ellipse([250, 250, 470, 470], fill=(40, 200, 235, 90))
half.alpha_composite(glow.filter(ImageFilter.GaussianBlur(30)))
d = ImageDraw.Draw(half)
# dashed way from the lower left up to the target
def bez(t, a, b, c):
    return ((1-t)**2*a[0] + 2*(1-t)*t*b[0] + t*t*c[0], (1-t)**2*a[1] + 2*(1-t)*t*b[1] + t*t*c[1])
pts = [bez(i / 60, (120, 505), (250, 505), (300, 420)) for i in range(61)]
for k in range(0, len(pts) - 5, 10):
    d.line(pts[k:k + 6], fill=CYAN, width=18, joint="curve")
# the target: an area disc with its ring, and a dot
d.ellipse([280, 280, 450, 450], fill=(40, 200, 235, 70), outline=CYAN, width=14)
d.ellipse([343, 343, 387, 387], fill=WHITE)
# two chevrons pointing up (levelling up)
chevron(d, 420, 150, 46, 40, 20, GOLD)
chevron(d, 420, 205, 46, 40, 20, GOLD)
mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(mask).polygon([(S, 40), (S, S), (40, S)], fill=255)
icon = base.copy()
icon.paste(half, (0, 0), mask)
ImageDraw.Draw(icon).line([(S, 40), (40, S)], fill=(200, 160, 60, 255), width=10)
icon.resize((128, 128), Image.LANCZOS).save(out_dir + "/Icon.tga")
icon.resize((256, 256), Image.LANCZOS).save("/home/claude/gfx/icon_preview.png")

# --- pin: a dark disc with a cyan ring and a gold chevron
P = Image.new("RGBA", (S, S), (0, 0, 0, 0))
d = ImageDraw.Draw(P)
d.ellipse([20, 20, S - 20, S - 20], fill=(0, 0, 0, 170))
d.ellipse([36, 36, S - 36, S - 36], fill=NAVY, outline=CYAN, width=44)
chevron(d, S // 2, 200, 100, 90, 48, GOLD)
chevron(d, S // 2, 300, 100, 90, 48, GOLD)
P.resize((64, 64), Image.LANCZOS).save(out_dir + "/Pin.tga")
P.resize((128, 128), Image.LANCZOS).save("/home/claude/gfx/pin_preview.png")
