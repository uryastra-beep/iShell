#!/usr/bin/env python3
"""Prints, as JSON, the installed apps that can open a PNG: [{name, icon, path}] (used by the screenshot editor's share sheet); optional argument: the mime type (default image/png)."""
import glob, json, os, re, sys
mime = sys.argv[1] if len(sys.argv) > 1 else "image/png"
dirs = [os.path.expanduser("~/.local/share/applications"), "/usr/share/applications"]
seen, out = set(), []
for d in dirs:
    for f in sorted(glob.glob(d + "/*.desktop")):
        base = os.path.basename(f)
        if base in seen: continue
        seen.add(base)
        try: t = open(f, errors="ignore").read().split("[Desktop Action")[0]
        except OSError: continue
        if mime not in t or re.search(r"^(NoDisplay|Hidden)=true", t, re.M): continue
        name = re.search(r"^Name=(.+)$", t, re.M); icon = re.search(r"^Icon=(.+)$", t, re.M)
        if not name or "ishell-photos" in base: continue
        out.append({"name": name.group(1).strip(), "icon": icon.group(1).strip() if icon else "", "path": f})
print(json.dumps(out))
