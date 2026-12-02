#!/usr/bin/env python3
"""Mean luminance (0..1) of the strip of the wallpaper that sits behind the menu bar.
iShell's bar uses it to pick dark or light text, like macOS (Menu Bar: On Lighter / On Darker Background)."""
import os, subprocess, sys, tempfile
from PIL import Image

src = sys.argv[1] if len(sys.argv) > 1 else ""
W, H, STRIP = 1920, 1080, 36
try:
    if src.startswith("builtin:") or not os.path.exists(src):
        print(0.3); sys.exit(0)
    path = src
    tmp = None
    if src.lower().endswith((".mp4", ".mkv", ".mov", ".webm")):
        tmp = tempfile.mktemp(suffix=".png")
        subprocess.run(["ffmpeg", "-v", "quiet", "-y", "-ss", "1", "-i", src, "-frames:v", "1", tmp], check=True)
        path = tmp
    im = Image.open(path).convert("RGB")
    # cover the screen, then look at the top strip
    s = max(W / im.width, H / im.height)
    im = im.resize((max(W, round(im.width * s)), max(H, round(im.height * s))))
    x0 = (im.width - W) // 2
    strip = im.crop((x0, 0, x0 + W, STRIP)).resize((64, 2))
    d = strip.tobytes()
    n = len(d) // 3
    luma = sum(0.2126 * d[i] + 0.7152 * d[i + 1] + 0.0722 * d[i + 2] for i in range(0, len(d), 3)) / n / 255
    print(round(luma, 3))
    if tmp: os.unlink(tmp)
except Exception:
    print(0.3)
