#!/usr/bin/env python3
"""Freeform board store helper (stdlib only).
  freeform-store.py list DIR      -> JSON list of board metadata (+ a light thumbnail summary), newest first
  freeform-store.py purge FILE... -> permanently delete board files (only *.json inside a Freeform folder)
  freeform-store.py imginfo FILE  -> {"w":..,"h":..} for an image (PNG/JPEG/GIF/WebP/BMP header read), {} if unknown
"""
import sys, os, json, struct

def thumb(items):
    out = []
    for it in items[:60]:
        t = it.get("t")
        if t == "stroke":
            out.append({"t": "s", "x": it["px"], "y": it["py"], "w": it["pw"], "h": it["ph"], "c": it.get("stk", "#000"), "k": it.get("kind", "")})
        elif t == "line":
            out.append({"t": "l", "x": it["px"], "y": it["py"], "x2": it.get("ex", it["px"]), "y2": it.get("ey", it["py"]), "c": it.get("stk", "#000")})
        else:
            out.append({"t": "r", "x": it["px"], "y": it["py"], "w": it["pw"], "h": it["ph"], "c": it.get("fill", "#fff"), "k": it.get("kind", ""), "tt": t})
    return out

def cmd_list(d):
    res = []
    if os.path.isdir(d):
        for n in os.listdir(d):
            if not n.endswith(".json") or n.startswith("."): continue
            p = os.path.join(d, n)
            try:
                j = json.load(open(p, encoding="utf-8"))
                if not isinstance(j, dict) or "items" not in j: continue
            except Exception:
                continue
            res.append({"id": j.get("id", n[:-5]), "path": p, "name": j.get("name", n[:-5]), "folder": j.get("folder", ""),
                        "created": j.get("created", 0), "modified": j.get("modified", os.path.getmtime(p) * 1000),
                        "fav": bool(j.get("fav")), "deleted": bool(j.get("deleted")), "n": len(j["items"]), "thumb": thumb(j["items"])})
    res.sort(key=lambda b: -b["modified"])
    print(json.dumps(res))

def cmd_purge(files):
    n = 0
    for f in files:
        if f.endswith(".json") and os.path.basename(os.path.dirname(f)) == "Freeform" and os.path.isfile(f):
            os.remove(f); n += 1
    print(json.dumps({"removed": n}))

def cmd_imginfo(f):
    try:
        b = open(f, "rb").read(65536)
        if b[:8] == b"\x89PNG\r\n\x1a\n": w, h = struct.unpack(">II", b[16:24])
        elif b[:6] in (b"GIF87a", b"GIF89a"): w, h = struct.unpack("<HH", b[6:10])
        elif b[:2] == b"BM": w, h = struct.unpack("<ii", b[18:26]); h = abs(h)
        elif b[:4] == b"RIFF" and b[8:12] == b"WEBP":
            if b[12:16] == b"VP8X": w = 1 + int.from_bytes(b[24:27], "little"); h = 1 + int.from_bytes(b[27:30], "little")
            elif b[12:16] == b"VP8 ": w, h = struct.unpack("<HH", b[26:30]); w &= 0x3fff; h &= 0x3fff
            elif b[12:16] == b"VP8L":
                v = int.from_bytes(b[21:25], "little"); w = (v & 0x3fff) + 1; h = ((v >> 14) & 0x3fff) + 1
            else: raise ValueError
        elif b[:2] == b"\xff\xd8":
            i = 2
            while i < len(b):
                if b[i] != 0xFF: i += 1; continue
                m = b[i + 1]
                if m in (0xC0, 0xC1, 0xC2, 0xC3, 0xC5, 0xC6, 0xC7, 0xC9, 0xCA, 0xCB):
                    h, w = struct.unpack(">HH", b[i + 5:i + 9]); break
                i += 2 + struct.unpack(">H", b[i + 2:i + 4])[0]
            else: raise ValueError
        else: raise ValueError
        print(json.dumps({"w": w, "h": h}))
    except Exception:
        print("{}")

if __name__ == "__main__":
    a = sys.argv[1:]
    if a and a[0] == "list": cmd_list(a[1])
    elif a and a[0] == "purge": cmd_purge(a[1:])
    elif a and a[0] == "imginfo": cmd_imginfo(a[1])
    else: print("usage: freeform-store.py list DIR | purge FILE... | imginfo FILE", file=sys.stderr); sys.exit(2)
