"""Draws preview.png: a mock-up of how Loot Pop's pop-ups look in game
(same sizes and colours as LootPop.lua, at 2x). Run: python3 tests/preview.py"""

import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

S = 2
W, H, SP = 270 * S, 48 * S, 5 * S
BG = (14, 15, 19)
SHINE = tuple(int(c + (255 - c) * 0.035) for c in BG)
TOASTS = [  # newest at the bottom, like the addon's default
    ("Arcanite Reaper", "Looted", (163, 53, 238), 1, "axe", True),
    ("Shadowfang", "Looted", (0, 112, 221), 1, "sword", False),
    ("Linen Cloth", "Looted", (255, 255, 255), 6, "cloth", False),
    ("MONEY", "Money", (255, 209, 0), 0, "coin", False),
    ("Stormwind", "+275 reputation", (89, 204, 255), 0, "rep", False),
]
FONTS = "/usr/share/fonts/truetype/dejavu/"
bold = ImageFont.truetype(FONTS + "DejaVuSans-Bold.ttf", 13 * S)
reg = ImageFont.truetype(FONTS + "DejaVuSans.ttf", 10 * S)
num = ImageFont.truetype(FONTS + "DejaVuSans-Bold.ttf", 11 * S)
pad = 40 * S
size = (W + 2 * pad, len(TOASTS) * (H + SP) + 2 * pad)

img = Image.new("RGB", size)
d = ImageDraw.Draw(img)
for y in range(size[1]):
    t = y / size[1]
    d.line([(0, y), (size[0], y)], fill=(int(38 + 20 * t), int(52 + 18 * t), int(40 + 10 * t)))
glow = Image.new("RGBA", size, (0, 0, 0, 0))
gd = ImageDraw.Draw(glow)
for i, t in enumerate(TOASTS):
    if t[5]:
        y1 = size[1] - pad - i * (H + SP)
        gd.rectangle([pad - 6 * S, y1 - H - 6 * S, pad + W + 6 * S, y1 + 6 * S], fill=t[2] + (120,))
img = Image.alpha_composite(img.convert("RGBA"), glow.filter(ImageFilter.GaussianBlur(6 * S))).convert("RGB")
dr = ImageDraw.Draw(img)


def icon(kind, box):
    x0, y0, x1, y1 = box
    base = {"axe": (70, 40, 90), "sword": (40, 60, 90), "cloth": (120, 110, 95),
            "coin": (110, 85, 20), "rep": (30, 70, 100)}[kind]
    dr.rectangle(box, fill=base)
    cx, cy = (x0 + x1) // 2, (y0 + y1) // 2
    if kind == "axe":
        dr.line([(x0 + 8 * S, y1 - 8 * S), (x1 - 10 * S, y0 + 10 * S)], fill=(200, 190, 170), width=3 * S)
        dr.pieslice([cx - 2 * S, y0 + 4 * S, x1 - 3 * S, cy + 6 * S], 200, 40, fill=(220, 220, 235))
    elif kind == "sword":
        dr.line([(x0 + 8 * S, y1 - 8 * S), (x1 - 7 * S, y0 + 7 * S)], fill=(170, 200, 230), width=4 * S)
        dr.line([(x0 + 7 * S, y1 - 15 * S), (x0 + 15 * S, y1 - 7 * S)], fill=(200, 170, 80), width=3 * S)
    elif kind == "cloth":
        for i in range(3):
            dr.rectangle([x0 + 6 * S, y0 + 8 * S + i * 8 * S, x1 - 6 * S, y0 + 13 * S + i * 8 * S], fill=(235, 225, 205))
    elif kind == "coin":
        dr.ellipse([cx - 11 * S, cy - 11 * S, cx + 11 * S, cy + 11 * S], fill=(255, 205, 60), outline=(170, 120, 20), width=2 * S)
    else:
        dr.polygon([(cx, y0 + 6 * S), (x1 - 7 * S, cy), (cx, y1 - 6 * S), (x0 + 7 * S, cy)], fill=(90, 170, 255))


for i, (title, sub, col, count, kind, _) in enumerate(TOASTS):
    y1 = size[1] - pad - i * (H + SP)
    y0, x0, x1 = y1 - H, pad, pad + W
    dr.rectangle([x0, y0, x1, y1], fill=BG)
    dr.rectangle([x0 + 1, y0 + 1, x1 - 1, (y0 + y1) // 2], fill=SHINE)
    dr.rectangle([x0, y0, x1, y1], outline=col, width=S)
    dr.rectangle([x0 + S, y0 + S, x0 + 3 * S, y1 - S], fill=col)
    ib = (x0 + 10 * S, y0 + 6 * S, x0 + 46 * S, y0 + 42 * S)
    dr.rectangle([ib[0] - S, ib[1] - S, ib[2] + S, ib[3] + S], fill=col)
    icon(kind, ib)
    if count > 1:
        tw = dr.textlength(str(count), font=num)
        pos = (ib[2] - tw - 2 * S, ib[3] - 14 * S)
        dr.text(pos, str(count), font=num, fill=(255, 255, 255), stroke_width=S, stroke_fill=(0, 0, 0))
    tx = ib[2] + 9 * S
    if title == "MONEY":
        x = tx
        for txt, c in (("1g", (255, 209, 0)), ("2s", (199, 199, 207)), ("5c", (237, 165, 95))):
            dr.text((x, y0 + 7 * S), txt, font=bold, fill=c)
            x += dr.textlength(txt + " ", font=bold)
    else:
        dr.text((tx, y0 + 7 * S), title, font=bold, fill=col)
    dr.text((tx, y0 + 27 * S), sub, font=reg, fill=(158, 168, 184))

out = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "preview.png")
img.save(out)
print(out, img.size)
