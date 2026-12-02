#!/usr/bin/env python3
"""File operations engine for iShell's Finder.

Every command prints JSON lines on stdout so the QML side can stream progress and show errors:
  {"ev":"start","count":N,"bytes":B}          {"ev":"progress","done":B,"name":"..."}
  {"ev":"error","path":"...","msg":"..."}      {"ev":"done","ok":N,"failed":M,"created":[...]}
Read-only commands print one JSON document and exit.

  finder-ops.py conflicts DEST SRC...           names in SRC that already exist in DEST
  finder-ops.py copy|move POLICY DEST SRC...    POLICY = keepboth | replace | skip
  finder-ops.py trash SRC...                    freedesktop trash (gio trash)
  finder-ops.py trash-list                      items currently in the trash
  finder-ops.py restore NAME...                 put trashed items (by name in Trash/files) back
  finder-ops.py empty-trash
  finder-ops.py delete SRC...                   permanent
  finder-ops.py rename SRC NEWNAME
  finder-ops.py mkdir DIR [NAME]                'untitled folder', 'untitled folder 2' ...
  finder-ops.py duplicate SRC...                'name copy', 'name copy 2' ...
  finder-ops.py alias SRC...                    symlink 'name alias'
  finder-ops.py info PATH
  finder-ops.py search ROOT QUERY [LIMIT]
  finder-ops.py open-with PATH                  apps registered for the file's type
  finder-ops.py recents [LIMIT]                 recently used files (GTK recently-used.xbel), as items
  finder-ops.py search-items ROOT QUERY [LIMIT] recursive name search, as items
  finder-ops.py volumes                         mounted removable volumes under /run/media and /media
  finder-ops.py compress DIR SRC...             zip the items into DIR ('name.zip' or 'Archive.zip')
  finder-ops.py rotate PATH left|right          rotate an image in place (PIL)
"""
import json, os, shutil, stat, subprocess, sys, time, urllib.parse, mimetypes, configparser, glob

CHUNK = 1024 * 1024


sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ishell_tags as tags


def emit(**kw):
    sys.stdout.write(json.dumps(kw, ensure_ascii=False) + "\n")
    sys.stdout.flush()


def data_home():
    return os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")


def trash_dirs():
    t = os.path.join(data_home(), "Trash")
    return os.path.join(t, "files"), os.path.join(t, "info")


def human_error(e):
    if isinstance(e, PermissionError):
        return "Permission denied"
    if isinstance(e, FileNotFoundError):
        return "The item no longer exists"
    if isinstance(e, OSError):
        import errno
        if e.errno == errno.ENOSPC:
            return "The destination disk is full"
        if e.errno == errno.EROFS:
            return "The destination is read-only"
        if e.errno == errno.ENAMETOOLONG:
            return "The name is too long"
        if e.errno == errno.EXDEV:
            return "Cannot move across disks"
        return e.strerror or str(e)
    return str(e)


def split_name(name):
    """('archive', '.tar.gz') style split that keeps hidden files whole."""
    if name.startswith(".") and name.count(".") == 1:
        return name, ""
    for dbl in (".tar.gz", ".tar.bz2", ".tar.xz", ".tar.zst"):
        if name.lower().endswith(dbl):
            return name[: -len(dbl)], name[-len(dbl):]
    base, ext = os.path.splitext(name)
    return base, ext


def unique_copy_name(directory, name, suffix=" copy"):
    base, ext = split_name(name)
    cand = f"{base}{suffix}{ext}"
    i = 2
    while os.path.lexists(os.path.join(directory, cand)):
        cand = f"{base}{suffix} {i}{ext}"
        i += 1
    return cand


def tree_size(p):
    try:
        st = os.lstat(p)
    except OSError:
        return 0
    if not stat.S_ISDIR(st.st_mode):
        return st.st_size
    total = 0
    for root, dirs, files in os.walk(p, onerror=lambda e: None):
        for f in files:
            try:
                total += os.lstat(os.path.join(root, f)).st_size
            except OSError:
                pass
    return total


class Progress:
    def __init__(self, total):
        self.total, self.done, self.last = total, 0, 0.0

    def add(self, n, name):
        self.done += n
        now = time.monotonic()
        if now - self.last > 0.1:
            self.last = now
            emit(ev="progress", done=self.done, name=name)


def copy_file(src, dst, prog, name):
    with open(src, "rb") as fi, open(dst, "wb") as fo:
        while True:
            buf = fi.read(CHUNK)
            if not buf:
                break
            fo.write(buf)
            prog.add(len(buf), name)
    shutil.copystat(src, dst, follow_symlinks=False)


def copy_tree(src, dst, prog, name):
    if os.path.islink(src):
        os.symlink(os.readlink(src), dst)
        return
    if os.path.isdir(src):
        os.makedirs(dst, exist_ok=False)
        for child in sorted(os.listdir(src)):
            copy_tree(os.path.join(src, child), os.path.join(dst, child), prog, name)
        shutil.copystat(src, dst, follow_symlinks=False)
    else:
        copy_file(src, dst, prog, name)


def remove_any(p):
    if os.path.isdir(p) and not os.path.islink(p):
        shutil.rmtree(p)
    else:
        os.unlink(p)


def is_inside(child, parent):
    c, p = os.path.realpath(child), os.path.realpath(parent)
    return c == p or c.startswith(p.rstrip("/") + "/")


def cmd_conflicts(dest, srcs):
    names = []
    for s in srcs:
        n = os.path.basename(s.rstrip("/"))
        if os.path.lexists(os.path.join(dest, n)):
            same = os.path.realpath(os.path.dirname(s.rstrip("/"))) == os.path.realpath(dest)
            names.append({"name": n, "same": same})
    print(json.dumps(names))


def cmd_transfer(op, policy, dest, srcs):
    if not os.path.isdir(dest):
        emit(ev="error", path=dest, msg="The destination folder does not exist")
        emit(ev="done", ok=0, failed=len(srcs), created=[])
        return 1
    total = sum(tree_size(s) for s in srcs)
    emit(ev="start", count=len(srcs), bytes=total)
    prog, ok, failed, created = Progress(total), 0, 0, []
    for s in srcs:
        s = s.rstrip("/") or "/"
        name = os.path.basename(s)
        try:
            if not os.path.lexists(s):
                raise FileNotFoundError(s)
            if os.path.isdir(s) and not os.path.islink(s) and is_inside(dest, s):
                raise OSError("You can't put a folder into itself")
            target = os.path.join(dest, name)
            same_dir = os.path.realpath(os.path.dirname(s)) == os.path.realpath(dest)
            if os.path.lexists(target):
                if op == "move" and same_dir:
                    ok += 1
                    continue
                if policy == "skip":
                    continue
                if policy == "keepboth" or same_dir:
                    target = os.path.join(dest, unique_copy_name(dest, name))
                elif policy == "replace":
                    remove_any(target)
                else:
                    raise FileExistsError(name)
            if op == "move":
                try:
                    os.rename(s, target)
                    tags.carry(s, target, True)
                    prog.add(tree_size(target), name)
                except OSError as e:
                    import errno
                    if e.errno != errno.EXDEV:
                        raise
                    copy_tree(s, target, prog, name)
                    tags.carry(s, target, True)
                    remove_any(s)
            else:
                copy_tree(s, target, prog, name)
                tags.carry(s, target, False)
            created.append(target)
            ok += 1
        except Exception as e:
            failed += 1
            emit(ev="error", path=s, msg=human_error(e) if not isinstance(e, FileExistsError) else f"“{name}” already exists")
    emit(ev="progress", done=total, name="")
    emit(ev="done", ok=ok, failed=failed, created=created)
    return 0 if failed == 0 else 1


def cmd_trash(srcs):
    ok, failed = 0, 0
    emit(ev="start", count=len(srcs), bytes=0)
    for s in srcs:
        r = subprocess.run(["gio", "trash", "--", s], capture_output=True, text=True)
        if r.returncode == 0:
            ok += 1
        else:
            failed += 1
            msg = (r.stderr or "").strip().split(": ", 1)[-1] or "Could not move to the Trash"
            emit(ev="error", path=s, msg=msg)
    emit(ev="done", ok=ok, failed=failed, created=[])
    return 0 if not failed else 1


def read_trashinfo(info_path):
    cp = configparser.RawConfigParser(strict=False, interpolation=None)
    cp.optionxform = str
    cp.read(info_path, encoding="utf-8")
    sec = cp["Trash Info"]
    return urllib.parse.unquote(sec.get("Path", "")), sec.get("DeletionDate", "")


def cmd_trash_list():
    files, info = trash_dirs()
    out = []
    try:
        names = sorted(os.listdir(files), key=str.lower)
    except OSError:
        names = []
    for n in names:
        p = os.path.join(files, n)
        orig, date = "", ""
        try:
            orig, date = read_trashinfo(os.path.join(info, n + ".trashinfo"))
        except Exception:
            pass
        try:
            st = os.lstat(p)
        except OSError:
            continue
        isdir = stat.S_ISDIR(st.st_mode)
        try:
            ts = int(time.mktime(time.strptime(date, "%Y-%m-%dT%H:%M:%S"))) if date else int(st.st_mtime)
        except ValueError:
            ts = int(st.st_mtime)
        out.append({"name": n, "path": p, "orig": orig, "kind": "dir" if isdir else "file",
                    "size": -1 if isdir else st.st_size, "mtime": ts})
    print(json.dumps(out))


def cmd_restore(names):
    files, info = trash_dirs()
    ok, failed, created = 0, 0, []
    emit(ev="start", count=len(names), bytes=0)
    for n in names:
        try:
            src = os.path.join(files, n)
            ip = os.path.join(info, n + ".trashinfo")
            orig, _ = read_trashinfo(ip)
            if not orig:
                raise OSError("The original location is unknown")
            d = os.path.dirname(orig)
            os.makedirs(d, exist_ok=True)
            target = orig
            if os.path.lexists(target):
                target = os.path.join(d, unique_copy_name(d, os.path.basename(orig)))
            shutil.move(src, target)
            try:
                os.unlink(ip)
            except OSError:
                pass
            created.append(target)
            ok += 1
        except Exception as e:
            failed += 1
            emit(ev="error", path=n, msg=human_error(e))
    emit(ev="done", ok=ok, failed=failed, created=created)
    return 0 if not failed else 1


def cmd_empty_trash():
    files, info = trash_dirs()
    ok, failed = 0, 0
    names = []
    try:
        names = os.listdir(files)
    except OSError:
        pass
    emit(ev="start", count=len(names), bytes=0)
    for n in names:
        try:
            remove_any(os.path.join(files, n))
            ip = os.path.join(info, n + ".trashinfo")
            if os.path.exists(ip):
                os.unlink(ip)
            ok += 1
        except Exception as e:
            failed += 1
            emit(ev="error", path=n, msg=human_error(e))
    emit(ev="done", ok=ok, failed=failed, created=[])
    return 0 if not failed else 1


def cmd_delete(srcs):
    ok, failed = 0, 0
    emit(ev="start", count=len(srcs), bytes=0)
    for s in srcs:
        try:
            remove_any(s)
            ok += 1
        except Exception as e:
            failed += 1
            emit(ev="error", path=s, msg=human_error(e))
    emit(ev="done", ok=ok, failed=failed, created=[])
    return 0 if not failed else 1


def cmd_rename(src, new):
    new = new.strip()
    try:
        if new == "" or "/" in new or new in (".", ".."):
            raise OSError("That name is not allowed")
        if len(new.encode()) > 255:
            raise OSError("The name is too long")
        target = os.path.join(os.path.dirname(src), new)
        if target == src:
            emit(ev="done", ok=1, failed=0, created=[src])
            return 0
        if os.path.lexists(target):
            raise FileExistsError(new)
        os.rename(src, target)
        tags.carry(src, target, True)
        emit(ev="done", ok=1, failed=0, created=[target])
        return 0
    except FileExistsError:
        emit(ev="error", path=src, msg=f"The name “{new}” is already taken. Please choose a different name.")
    except Exception as e:
        emit(ev="error", path=src, msg=human_error(e))
    emit(ev="done", ok=0, failed=1, created=[])
    return 1


def cmd_mkdir(d, name="untitled folder"):
    try:
        n, i = name, 2
        while os.path.lexists(os.path.join(d, n)):
            n = f"{name} {i}"
            i += 1
        os.mkdir(os.path.join(d, n))
        emit(ev="done", ok=1, failed=0, created=[os.path.join(d, n)])
        return 0
    except Exception as e:
        emit(ev="error", path=d, msg=human_error(e))
        emit(ev="done", ok=0, failed=1, created=[])
        return 1


def cmd_duplicate(srcs):
    total = sum(tree_size(s) for s in srcs)
    emit(ev="start", count=len(srcs), bytes=total)
    prog, ok, failed, created = Progress(total), 0, 0, []
    for s in srcs:
        s = s.rstrip("/")
        d = os.path.dirname(s)
        try:
            t = os.path.join(d, unique_copy_name(d, os.path.basename(s)))
            copy_tree(s, t, prog, os.path.basename(s))
            created.append(t)
            ok += 1
        except Exception as e:
            failed += 1
            emit(ev="error", path=s, msg=human_error(e))
    emit(ev="done", ok=ok, failed=failed, created=created)
    return 0 if not failed else 1


def cmd_alias(srcs):
    ok, failed, created = 0, 0, []
    for s in srcs:
        s = s.rstrip("/")
        d = os.path.dirname(s)
        try:
            t = os.path.join(d, unique_copy_name(d, os.path.basename(s), " alias"))
            os.symlink(s, t)
            created.append(t)
            ok += 1
        except Exception as e:
            failed += 1
            emit(ev="error", path=s, msg=human_error(e))
    emit(ev="done", ok=ok, failed=failed, created=created)
    return 0 if not failed else 1


def birth_time(p):
    try:
        r = subprocess.run(["stat", "-c", "%W", "--", p], capture_output=True, text=True, timeout=3)
        v = int(r.stdout.strip() or 0)
        return v if v > 0 else 0
    except Exception:
        return 0


def image_dim(p):
    if os.path.splitext(p)[1].lower() not in IMG:
        return ""
    try:
        from PIL import Image
        with Image.open(p) as im:
            return f"{im.width}\u00d7{im.height}"
    except Exception:
        return ""


def cmd_info(p):
    st = os.lstat(p)
    import pwd, grp
    try:
        owner = pwd.getpwuid(st.st_uid).pw_name
    except KeyError:
        owner = str(st.st_uid)
    try:
        group = grp.getgrgid(st.st_gid).gr_name
    except KeyError:
        group = str(st.st_gid)
    isdir = stat.S_ISDIR(st.st_mode)
    print(json.dumps({
        "path": p, "name": os.path.basename(p), "kind": "dir" if isdir else ("link" if stat.S_ISLNK(st.st_mode) else "file"),
        "bytes": tree_size(p) if isdir else st.st_size, "mtime": int(st.st_mtime), "atime": int(st.st_atime),
        "born": birth_time(p), "perms": stat.filemode(st.st_mode), "mode": stat.S_IMODE(st.st_mode),
        "owner": owner, "group": group, "mime": mimetypes.guess_type(p)[0] or "",
        "target": os.readlink(p) if stat.S_ISLNK(st.st_mode) else "", "writable": os.access(p, os.W_OK), "dim": image_dim(p)}))


def cmd_search(root, query, limit=300):
    q = query.lower()
    out = []
    for r, dirs, files in os.walk(root, onerror=lambda e: None):
        dirs[:] = [d for d in dirs if not d.startswith(".")]
        for n in dirs + files:
            if q in n.lower():
                out.append(os.path.join(r, n))
                if len(out) >= limit:
                    print(json.dumps(out))
                    return
    print(json.dumps(out))


def cmd_open_with(p):
    mime = mimetypes.guess_type(p)[0] or ""
    if os.path.isdir(p):
        mime = "inode/directory"
    try:
        r = subprocess.run(["gio", "info", "-a", "standard::content-type", p], capture_output=True, text=True, timeout=5)
        for l in r.stdout.splitlines():
            if "standard::content-type" in l:
                mime = l.split(":", 2)[-1].strip()
    except Exception:
        pass
    apps = []
    try:
        r = subprocess.run(["gio", "mime", mime], capture_output=True, text=True, timeout=5)
        ids = [l.strip() for l in r.stdout.splitlines() if l.strip().endswith(".desktop")]
    except Exception:
        ids = []
    seen = set()
    for i in ids:
        for base in (os.path.join(data_home(), "applications"), "/usr/share/applications", "/usr/local/share/applications"):
            f = os.path.join(base, i)
            if os.path.exists(f) and i not in seen:
                cp = configparser.RawConfigParser(strict=False, interpolation=None)
                cp.read(f, encoding="utf-8")
                try:
                    e = cp["Desktop Entry"]
                    if e.get("NoDisplay", "false") == "true":
                        continue
                    apps.append({"id": i, "name": e.get("Name", i), "icon": e.get("Icon", "")})
                    seen.add(i)
                except KeyError:
                    pass
                break
    print(json.dumps({"mime": mime, "apps": apps}))


KIND = {".pdf": "PDF Document", ".txt": "Plain Text", ".md": "Markdown Text", ".rtf": "Rich Text Document", ".html": "HTML text",
        ".jpg": "JPEG image", ".jpeg": "JPEG image", ".png": "PNG image", ".gif": "GIF image", ".webp": "WebP image", ".svg": "SVG image",
        ".bmp": "BMP image", ".heic": "HEIC image", ".tiff": "TIFF image", ".zip": "ZIP archive", ".tar": "Tar archive", ".gz": "GZip archive",
        ".mp4": "MPEG-4 movie", ".mov": "QuickTime movie", ".mkv": "Matroska movie", ".mp3": "MP3 audio", ".wav": "WAV audio", ".flac": "FLAC audio",
        ".py": "Python script", ".js": "JavaScript", ".qml": "QML source", ".json": "JSON", ".sh": "Shell script", ".desktop": "Application"}
IMG = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp", ".svg", ".tif", ".tiff", ".avif", ".heic"}


def _xdg_special():
    """The folders Finder gives their own glyph (Desktop, Documents, Downloads, Movies, Music, Pictures, Public)."""
    names = {"DESKTOP": "desktop", "DOCUMENTS": "documents", "DOWNLOAD": "downloads", "VIDEOS": "movies", "MUSIC": "music",
             "PICTURES": "pictures", "PUBLICSHARE": "public"}
    out = {}
    try:
        txt = open(os.path.expanduser("~/.config/user-dirs.dirs"), encoding="utf-8").read()
        for line in txt.splitlines():
            line = line.strip()
            if line.startswith("XDG_") and "_DIR=" in line:
                k, v = line[4:].split("_DIR=", 1)
                if k in names:
                    out[os.path.realpath(os.path.expandvars(v.strip().strip('"').replace("$HOME", os.path.expanduser("~"))))] = names[k]
    except OSError:
        pass
    return out


THUMB_DIR = os.path.expanduser("~/.cache/ishell/thumbs")


def cmd_thumbs(paths):
    """First-page thumbnails for PDFs and a frame for videos, cached by path+mtime. Prints {path: png}."""
    import hashlib
    os.makedirs(THUMB_DIR, exist_ok=True)
    out = {}
    for p in paths[:30]:
        try:
            st = os.stat(p)
        except OSError:
            continue
        key = hashlib.sha1(f"{p}|{st.st_mtime_ns}|{st.st_size}".encode()).hexdigest()
        png = os.path.join(THUMB_DIR, key + ".png")
        if os.path.exists(png):
            out[p] = png
            continue
        ext = os.path.splitext(p)[1].lower()
        try:
            if ext == ".pdf":
                base = os.path.join(THUMB_DIR, key)
                subprocess.run(["pdftoppm", "-f", "1", "-l", "1", "-png", "-singlefile", "-scale-to", "360", p, base], check=True, timeout=10,
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            elif ext in (".mp4", ".m4v", ".mov", ".mkv", ".webm", ".avi"):
                subprocess.run(["ffmpegthumbnailer", "-i", p, "-o", png, "-s", "360", "-q", "6"], check=True, timeout=10,
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            else:
                continue
            if os.path.exists(png):
                out[p] = png
        except Exception:
            continue
    print(json.dumps(out))
    return 0


def make_item(p, hidden_ok=True):
    n = os.path.basename(p)
    it = {"name": n, "path": p, "kind": "file", "label": n, "icon": "", "size": -1, "mtime": 0, "ktext": "Document", "hidden": n.startswith("."), "where": os.path.dirname(p), "tags": tags.get(p), "special": ""}
    try:
        st = os.stat(p)
        it["mtime"] = int(st.st_mtime)
        it["size"] = -1 if os.path.isdir(p) else st.st_size
    except OSError:
        return None
    ext = os.path.splitext(n)[1].lower()
    if os.path.isdir(p):
        it["kind"], it["ktext"] = "dir", "Folder"
        it["special"] = _xdg_special().get(os.path.realpath(p), "")
    elif ext in IMG:
        it["kind"], it["ktext"] = "image", KIND.get(ext, ext[1:].upper() + " image")
    elif ext in KIND:
        it["ktext"] = KIND[ext]
    else:
        m = mimetypes.guess_type(n)[0] or ""
        it["ktext"] = {"text": "Plain Text", "video": "Movie", "audio": "Audio"}.get(m.split("/")[0], "Document")
    return it


def cmd_recents(limit=60):
    f = os.path.expanduser("~/.local/share/recently-used.xbel")
    out, seen = [], set()
    try:
        import xml.etree.ElementTree as ET
        root = ET.parse(f).getroot()
        rows = []
        for b in root.iter("bookmark"):
            href = b.get("href", "")
            if not href.startswith("file://"):
                continue
            rows.append((b.get("modified", ""), urllib.parse.unquote(href[7:])))
        rows.sort(reverse=True)
        for _, p in rows:
            if p in seen or not os.path.exists(p):
                continue
            seen.add(p)
            it = make_item(p)
            if it:
                out.append(it)
            if len(out) >= limit:
                break
    except Exception:
        pass
    print(json.dumps(out))


def cmd_search_items(root, query, limit=300):
    q = query.lower()
    out = []
    for r, dirs, files in os.walk(root, onerror=lambda e: None):
        dirs[:] = [d for d in dirs if not d.startswith(".")]
        for n in dirs + files:
            if q in n.lower() and not n.startswith("."):
                it = make_item(os.path.join(r, n))
                if it:
                    out.append(it)
                if len(out) >= limit:
                    print(json.dumps(out))
                    return
    print(json.dumps(out))


def cmd_volumes():
    out = []
    user = os.environ.get("USER", "")
    for base in (f"/run/media/{user}", f"/media/{user}", "/media"):
        try:
            for n in sorted(os.listdir(base)):
                p = os.path.join(base, n)
                if os.path.ismount(p):
                    out.append({"name": n, "path": p})
        except OSError:
            pass
    print(json.dumps(out))


def cmd_extract(d, srcs):
    """Uncompress archives (zip, tar, tar.gz/bz2/xz) next to themselves into a folder named after the archive; never writes outside it."""
    import tarfile, zipfile
    emit(ev="start", count=len(srcs), bytes=sum(os.path.getsize(x) for x in srcs if os.path.exists(x)))
    ok, failed, created = 0, 0, []
    for a in srcs:
        base = os.path.basename(a)
        stem = base
        for suf in (".tar.gz", ".tar.bz2", ".tar.xz", ".tgz", ".tbz2", ".txz", ".tar", ".zip"):
            if base.lower().endswith(suf):
                stem = base[: -len(suf)]
                break
        dest = os.path.join(os.path.dirname(a), stem or "Archive")
        n = 2
        while os.path.lexists(dest):
            dest = os.path.join(os.path.dirname(a), f"{stem} {n}")
            n += 1
        try:
            os.makedirs(dest)
            real = os.path.realpath(dest)
            if zipfile.is_zipfile(a):
                with zipfile.ZipFile(a) as z:
                    for m in z.infolist():
                        t = os.path.realpath(os.path.join(dest, m.filename))
                        if not (t == real or t.startswith(real + os.sep)):
                            raise OSError("The archive contains an unsafe path")
                    z.extractall(dest)
            elif tarfile.is_tarfile(a):
                with tarfile.open(a) as t:
                    t.extractall(dest, filter="data")
            else:
                raise OSError("This archive format is not supported")
            created.append(dest)
            ok += 1
        except Exception as e:
            failed += 1
            shutil.rmtree(dest, ignore_errors=True)
            emit(ev="error", path=a, msg=human_error(e))
    emit(ev="done", ok=ok, failed=failed, created=created)
    return 0 if failed == 0 else 1


def cmd_compress(d, srcs):
    import zipfile
    base = os.path.basename(srcs[0].rstrip("/")) if len(srcs) == 1 else "Archive"
    name, i = base + ".zip", 2
    while os.path.lexists(os.path.join(d, name)):
        name = f"{base} {i}.zip"
        i += 1
    out = os.path.join(d, name)
    total = sum(tree_size(x) for x in srcs)
    emit(ev="start", count=len(srcs), bytes=total)
    prog = Progress(total)
    try:
        with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
            for s in srcs:
                s = s.rstrip("/")
                parent = os.path.dirname(s)
                if os.path.isdir(s):
                    z.write(s, os.path.relpath(s, parent))
                    for r, dirs, files in os.walk(s):
                        for n in dirs + files:
                            fp = os.path.join(r, n)
                            z.write(fp, os.path.relpath(fp, parent))
                            prog.add(0 if os.path.isdir(fp) else os.path.getsize(fp), n)
                else:
                    z.write(s, os.path.basename(s))
                    prog.add(os.path.getsize(s), os.path.basename(s))
        emit(ev="done", ok=len(srcs), failed=0, created=[out])
        return 0
    except Exception as e:
        try:
            os.unlink(out)
        except OSError:
            pass
        emit(ev="error", path=d, msg=human_error(e))
        emit(ev="done", ok=0, failed=len(srcs), created=[])
        return 1


def cmd_rotate(path, direction):
    try:
        from PIL import Image
        with Image.open(path) as im:
            fmt = im.format
            r = im.rotate(90 if direction == "left" else -90, expand=True)
            tmp = path + ".rotating"
            r.save(tmp, format=fmt)
        os.replace(tmp, path)
        emit(ev="done", ok=1, failed=0, created=[path])
        return 0
    except Exception as e:
        emit(ev="error", path=path, msg=human_error(e))
        emit(ev="done", ok=0, failed=1, created=[])
        return 1


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    c, a = argv[1], argv[2:]
    if c == "conflicts":
        return cmd_conflicts(a[0], a[1:]) or 0
    if c in ("copy", "move"):
        return cmd_transfer(c, a[0], a[1], a[2:])
    if c == "trash":
        return cmd_trash(a)
    if c == "trash-list":
        return cmd_trash_list() or 0
    if c == "restore":
        return cmd_restore(a)
    if c == "empty-trash":
        return cmd_empty_trash()
    if c == "delete":
        return cmd_delete(a)
    if c == "rename":
        return cmd_rename(a[0], a[1])
    if c == "mkdir":
        return cmd_mkdir(a[0], *(a[1:2]))
    if c == "duplicate":
        return cmd_duplicate(a)
    if c == "alias":
        return cmd_alias(a)
    if c == "info":
        return cmd_info(a[0]) or 0
    if c == "search":
        return cmd_search(a[0], a[1], int(a[2]) if len(a) > 2 else 300) or 0
    if c == "open-with":
        return cmd_open_with(a[0]) or 0
    if c == "recents":
        return cmd_recents(int(a[0]) if a else 60) or 0
    if c == "search-items":
        return cmd_search_items(a[0], a[1], int(a[2]) if len(a) > 2 else 300) or 0
    if c == "volumes":
        return cmd_volumes() or 0
    if c == "compress":
        return cmd_compress(a[0], a[1:])
    if c == "rotate":
        return cmd_rotate(a[0], a[1])
    if c == "thumbs":
        return cmd_thumbs(a)
    if c == "extract":
        return cmd_extract(a[0], a[1:])
    if c == "tag":                      # tag NAME on|off PATH...
        tags.toggle(a[2:], a[0], a[1] == "on")
        return 0
    if c == "untag-all":
        tags.clear(a)
        return 0
    if c == "tag-items":                # every file carrying the tag, as items
        out = [it for it in (make_item(p) for p in tags.with_tag(a[0])) if it]
        print(json.dumps(out))
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
