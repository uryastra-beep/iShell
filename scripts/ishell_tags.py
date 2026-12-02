"""Finder tags (the colour dots). A file's tags are kept in its extended attribute user.xdg.tags (the freedesktop way, so Dolphin and
others see them and they travel with copies and moves) and, always, in an index at ~/.config/ishell/tags.json (path -> [names]).
The index is the fallback for file systems without user xattrs (the encrypted vault, vfat...) and what makes a tag's view quick.
Tag names are the colour names: Red, Orange, Yellow, Green, Blue, Purple, Gray."""
import json, os

XA = "user.xdg.tags"
REG = os.path.expanduser("~/.config/ishell/tags.json")


def _load():
    try:
        with open(REG, encoding="utf-8") as f:
            d = json.load(f)
        return d if isinstance(d, dict) else {}
    except (OSError, ValueError):
        return {}


def _save(d):
    os.makedirs(os.path.dirname(REG), exist_ok=True)
    tmp = REG + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(d, f, ensure_ascii=False, indent=1)
    os.replace(tmp, REG)


def _xget(p):
    try:
        return [t for t in os.getxattr(p, XA, follow_symlinks=False).decode("utf-8", "replace").split(",") if t]
    except OSError:
        return None


def _xset(p, names):
    try:
        if names:
            os.setxattr(p, XA, ",".join(names).encode("utf-8"), follow_symlinks=False)
        else:
            try:
                os.removexattr(p, XA, follow_symlinks=False)
            except OSError:
                pass
        return True
    except OSError:
        return False


def get(p, reg=None):
    x = _xget(p)
    if x is not None:
        return x
    return list((reg if reg is not None else _load()).get(p, []))


def set_all(paths, fn):
    """fn(old names) -> new names, applied to every path."""
    reg = _load()
    for p in paths:
        old = get(p, reg)
        new = []
        for n in fn(old):
            if n not in new:
                new.append(n)
        _xset(p, new)
        if new:
            reg[p] = new
        else:
            reg.pop(p, None)
    _save(reg)


def toggle(paths, name, on):
    set_all(paths, lambda old: (old + [name]) if on else [n for n in old if n != name])


def clear(paths):
    set_all(paths, lambda old: [])


def with_tag(name):
    reg = _load()
    out = []
    for p in list(reg):
        if os.path.lexists(p) and name in get(p, reg):
            out.append(p)
    return out


def carry(src, dst, move):
    """A file or folder was copied or moved in Finder: its tags (and its children's) follow. The xattr already travels with the file on
    file systems that have it; this keeps the index in step."""
    reg = _load()
    base = src.rstrip("/")
    changed = False
    for k in list(reg):
        if k == base or k.startswith(base + "/"):
            reg[dst.rstrip("/") + k[len(base):]] = list(reg[k])
            changed = True
            if move:
                del reg[k]
    if not changed:
        x = _xget(dst)
        if x:
            reg[dst] = x
            changed = True
    if changed:
        _save(reg)
