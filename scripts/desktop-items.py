#!/usr/bin/env python3
"""Lists the Desktop folder as JSON for iShell's desktop icons (name, path, kind, label, icon)."""
import json, mimetypes, os, subprocess, sys, configparser, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ishell_tags as tags

def desktop_dir():
    if len(sys.argv) > 1:
        return sys.argv[1]
    try:
        return subprocess.check_output(["xdg-user-dir", "DESKTOP"], text=True).strip()
    except Exception:
        return os.path.expanduser("~/Desktop")

IMG = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".svg"}
out = []
REG = tags._load()
SPECIAL = {}
try:
    import importlib.util as _u
    _sp = _u.spec_from_file_location("fops", os.path.join(os.path.dirname(os.path.abspath(__file__)), "finder-ops.py"))
    _m = _u.module_from_spec(_sp); _sp.loader.exec_module(_m); SPECIAL = _m._xdg_special()
except Exception:
    SPECIAL = {}
d = desktop_dir()
try:
    names = sorted(os.listdir(d), key=str.lower)
except OSError:
    names = []
for n in names:
    hidden = n.startswith(".")
    if hidden and not (len(sys.argv) > 2 and sys.argv[2] == "1"):
        continue
    p = os.path.join(d, n)
    item = {"name": n, "path": p, "kind": "file", "label": n, "icon": "", "size": -1, "mtime": 0, "ktext": "", "hidden": hidden, "tags": tags.get(p, REG), "special": ""}
    try:
        st = os.stat(p)
        item["mtime"] = int(st.st_mtime)
        item["size"] = -1 if os.path.isdir(p) else st.st_size
    except OSError:
        pass
    ext = os.path.splitext(n)[1].lower()
    if os.path.isdir(p):
        item["kind"] = "dir"
        item["ktext"] = "Folder"
        item["special"] = SPECIAL.get(os.path.realpath(p), "")
    elif ext == ".desktop":
        cp = configparser.RawConfigParser(strict=False, interpolation=None)
        try:
            cp.read(p, encoding="utf-8")
            e = cp["Desktop Entry"]
            item["kind"] = "app"
            item["label"] = e.get("Name", n[:-8])
            item["ktext"] = "Application"
            item["icon"] = e.get("Icon", "")
        except Exception:
            item["kind"] = "app"
            item["label"] = n[:-8]
    elif ext in IMG:
        item["kind"] = "image"
        item["ktext"] = ext[1:].upper() + " image"
    else:
        m = mimetypes.guess_type(n)[0] or ""
        item["ktext"] = {"text": "Text", "video": "Movie", "audio": "Audio", "application": "Document"}.get(m.split("/")[0], "Document") if m else "Document"
    out.append(item)
json.dump(out, sys.stdout)
