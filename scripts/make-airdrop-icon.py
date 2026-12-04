#!/usr/bin/env python3
"""Draws the Airdrop app icon (navy squircle + periwinkle AirDrop mark + sparkles, same look as the radar disc).
   python3 scripts/make-airdrop-icon.py  ->  assets/airdrop.png (256) and ~/.local/share/icons/airdrop.png"""
import math, os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageChops
S = 4096 // 4   # work at 1024, output 256
W = 1024
def squircle(n=5.0):
    m = Image.new("L", (W * 2, W * 2), 0); px = m.load(); c = W
    # supersample x2 for a clean edge
    d = ImageDraw.Draw(m); pts = []
    for i in range(720):
        t = i / 720 * 2 * math.pi; ct, st = math.cos(t), math.sin(t)
        x = c + c * math.copysign(abs(ct) ** (2 / n), ct); y = c + c * math.copysign(abs(st) ** (2 / n), st); pts.append((x, y))
    d.polygon(pts, fill=255); return m.resize((W, W), Image.LANCZOS)
mask = squircle()
# background: vertical navy gradient
bg = Image.new("RGBA", (W, W)); bd = ImageDraw.Draw(bg)
for y in range(W):
    t = y / (W - 1); r = int(0x3a + (0x1f - 0x3a) * t); g = int(0x40 + (0x20 - 0x40) * t); b = int(0x5c + (0x2e - 0x5c) * t)
    bd.line([(0, y), (W, y)], fill=(r, g, b, 255))
# soft glow behind the mark
glow = Image.new("RGBA", (W, W), (0, 0, 0, 0)); gd = ImageDraw.Draw(glow)
gd.ellipse([W * 0.12, W * 0.18, W * 0.88, W * 0.94], fill=(110, 122, 214, 120)); glow = glow.filter(ImageFilter.GaussianBlur(120))
bg = Image.alpha_composite(bg, glow)
# mark (viewBox 12 20 96 96 -> centred, ~56 % of the icon)
mk = Image.new("RGBA", (W, W), (0, 0, 0, 0)); md = ImageDraw.Draw(mk)
k = W * 0.60 / 96; ox = (W - 96 * k) / 2 - 12 * k; oy = (W - 96 * k) / 2 - 20 * k + W * 0.01
def P(x, y): return (ox + x * k, oy + y * k)
col = (150, 160, 232, 255)
cx, cy = 60, 74
for rad in (18, 30, 42):
    w = 8 * k
    ro = rad + 4   # PIL draws the stroke inwards from the bbox
    bbox = [P(cx - ro, cy - ro)[0], P(cx - ro, cy - ro)[1], P(cx + ro, cy + ro)[0], P(cx + ro, cy + ro)[1]]
    md.arc(bbox, start=135, end=45, fill=col, width=int(w))
    for ang in (135, 45):
        a = math.radians(ang); ex, ey = P(cx + rad * math.cos(a), cy + rad * math.sin(a))
        md.ellipse([ex - w / 2, ey - w / 2, ex + w / 2, ey + w / 2], fill=col)
dx, dy = P(cx, cy); r = 8.5 * k
md.ellipse([dx - r, dy - r, dx + r, dy + r], fill=col)
# sparkles
def spark(img, x, y, size, c):
    d = ImageDraw.Draw(img); h = size / 2; q = size * 0.12; pts = []
    for i in range(0, 400):
        t = i / 400 * 2 * math.pi; ct, st = math.cos(t), math.sin(t)
        e = 2.6; pts.append((x + h * math.copysign(abs(ct) ** e, ct), y + h * math.copysign(abs(st) ** e, st)))
    d.polygon(pts, fill=c)
spark(mk, W * 0.74, W * 0.25, W * 0.095, (240, 243, 255, 255))
spark(mk, W * 0.64, W * 0.17, W * 0.05, (190, 198, 255, 230))
spark(mk, W * 0.26, W * 0.80, W * 0.045, (190, 198, 255, 200))
img = Image.alpha_composite(bg, mk)
# top rim light
rim = Image.new("RGBA", (W, W), (0, 0, 0, 0)); rd = ImageDraw.Draw(rim)
inner = ImageChops.subtract(mask, mask.filter(ImageFilter.MinFilter(9)))
rim_grad = Image.new("L", (W, W)); rg = ImageDraw.Draw(rim_grad)
for y in range(W): rg.line([(0, y), (W, y)], fill=int(max(0, 1 - y / (W * 0.55)) * 150))
rim.putalpha(ImageChops.multiply(inner, rim_grad)); rim.paste((200, 208, 255, 255), mask=rim.getchannel("A"))
img = Image.alpha_composite(img, rim)
img.putalpha(mask)
out = img.resize((256, 256), Image.LANCZOS)
here = os.path.dirname(os.path.abspath(__file__))
for dest in (os.path.join(here, "..", "assets", "airdrop.png"), os.path.expanduser("~/.local/share/icons/airdrop.png")):
    out.save(dest); print("wrote", os.path.normpath(dest))
