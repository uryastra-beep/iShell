#!/usr/bin/env python3
"""srp-setting.py <section> <key> <json-value>

Sets one value in ~/.config/ishell/desktop.json, where the macOS Dock ("macDock") and the
Dynamic Island ("island") read their options. Same lock and atomic replace as the Dock's control.py,
so it never fights with a drag-reorder or with Serpantinum writing the file."""
import fcntl, json, os, sys, tempfile
from pathlib import Path

path = Path.home() / ".config/ishell/desktop.json"
section, key, value = sys.argv[1], sys.argv[2], json.loads(sys.argv[3])
with (path.parent / ".mac-dock.lock").open("a") as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    data = json.loads(path.read_text())
    cfg = dict(data.get(section, {}))
    cfg[key] = value
    data[section] = cfg
    fd, name = tempfile.mkstemp(prefix=".ishell-", dir=path.parent)
    try:
        with os.fdopen(fd, "w") as f:
            json.dump(data, f, indent=2)
            f.write("\n")
        os.chmod(name, path.stat().st_mode & 0o777)
        os.replace(name, path)
    finally:
        if os.path.exists(name):
            os.unlink(name)
