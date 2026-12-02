#!/usr/bin/env python3
"""Helpers for iShell's Preview (all real files, no simulation).

  preview-tools.py info FILE                         JSON with the Inspector's fields (PDF: pdfinfo; image: PIL)
  preview-tools.py export FILE DEST FORMAT [PAGE] [ROTATION]
        FORMAT = pdf | png | jpeg | tiff | webp | bmp | gif ; PAGE is 1-based (PDF page -> image); ROTATION in degrees clockwise.
        Writes to a temporary file in DEST's folder and renames, so a failed export never leaves a half file.
"""
import json, os, subprocess, sys, tempfile, shutil, time

IMG = {".png", ".jpg", ".jpeg", ".webp", ".bmp", ".gif", ".tif", ".tiff", ".avif", ".heic", ".svg"}


def kind_of(path):
    e = os.path.splitext(path)[1].lower()
    return "pdf" if e == ".pdf" else ("image" if e in IMG else "other")


def human_size(cm):
    return f"{cm:.2f}".rstrip("0").rstrip(".")


def info(path):
    st = os.stat(path)
    out = {"file": os.path.basename(path), "kind": kind_of(path), "bytes": st.st_size, "mtime": int(st.st_mtime)}
    if out["kind"] == "pdf":
        out["type"] = "PDF document"
        r = subprocess.run(["pdfinfo", "-isodates", path], capture_output=True, text=True)
        d = {}
        for line in r.stdout.splitlines():
            if ":" in line:
                k, v = line.split(":", 1)
                d[k.strip()] = v.strip()
        out["version"] = d.get("PDF version", "")
        out["pages"] = int(d.get("Pages", "0") or 0)
        ps = d.get("Page size", "")           # "595.276 x 841.89 pts (A4)"
        try:
            w, h = [float(x) for x in ps.split("pts")[0].replace("x", " ").split()]
            out["pageSize"] = f"{human_size(w / 72 * 2.54)} × {human_size(h / 72 * 2.54)} cm"
        except Exception:
            out["pageSize"] = ps
        out["title"] = d.get("Title", "")
        out["author"] = d.get("Author", "")
        out["subject"] = d.get("Subject", "")
        out["producer"] = d.get("Producer", "")
        out["creator"] = d.get("Creator", "")
        out["created"] = d.get("CreationDate", "")
        out["modified"] = d.get("ModDate", "")
        out["encrypted"] = d.get("Encrypted", "no").startswith("yes")
    elif out["kind"] == "image":
        try:
            from PIL import Image
            with Image.open(path) as im:
                out["type"] = (im.format or "Image") + " image"
                out["width"], out["height"] = im.width, im.height
                out["pageSize"] = f"{im.width} × {im.height} px"
                out["colorSpace"] = im.mode
                dpi = im.info.get("dpi")
                if dpi:
                    out["dpi"] = f"{round(dpi[0])} × {round(dpi[1])}"
                ex = im.getexif()
                out["make"] = str(ex.get(271, "")).strip()
                out["model"] = str(ex.get(272, "")).strip()
                out["created"] = str(ex.get(306, "")).strip()
        except Exception as e:
            out["type"] = "Image"
            out["error"] = str(e)
    return out


def export(src, dest, fmt, page=1, rotation=0):
    fmt = fmt.lower()
    kind = kind_of(src)
    folder = os.path.dirname(dest) or "."
    if not os.path.isdir(folder):
        raise OSError("The destination folder does not exist")
    fd, tmp = tempfile.mkstemp(prefix=".preview-export-", dir=folder)
    os.close(fd)
    try:
        if kind == "pdf" and fmt == "pdf":
            if rotation % 360 == 0:
                shutil.copyfile(src, tmp)
            else:                                   # rotation is baked into every page with qpdf (+90 = clockwise)
                r = subprocess.run(["qpdf", f"--rotate=+{rotation % 360}", src, tmp], capture_output=True, text=True)
                if r.returncode not in (0, 3):       # 3 = finished with warnings
                    raise OSError(r.stderr.strip() or "qpdf could not rotate the document")
        elif kind == "pdf":
            # one page to an image: render at 200 dpi with pdftoppm, then convert with PIL for the wanted format
            with tempfile.TemporaryDirectory() as td:
                base = os.path.join(td, "p")
                r = subprocess.run(["pdftoppm", "-r", "200", "-f", str(page), "-l", str(page), "-png", "-singlefile", src, base], capture_output=True, text=True)
                if r.returncode != 0 or not os.path.exists(base + ".png"):
                    raise OSError(r.stderr.strip() or "Could not render the page")
                from PIL import Image
                with Image.open(base + ".png") as im:
                    save_image(im, tmp, fmt, rotation)
        else:
            from PIL import Image
            with Image.open(src) as im:
                save_image(im, tmp, fmt, rotation)
        os.replace(tmp, dest)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def save_image(im, path, fmt, rotation):
    if rotation % 360:
        im = im.rotate(-rotation, expand=True)       # PIL rotates counter-clockwise
    f = {"jpg": "jpeg", "tif": "tiff"}.get(fmt, fmt)
    if f in ("jpeg", "pdf", "bmp") and im.mode in ("RGBA", "LA", "P"):
        bg = im.convert("RGBA")
        from PIL import Image
        flat = Image.new("RGB", bg.size, "white")
        flat.paste(bg, mask=bg.split()[3])
        im = flat
    kw = {"quality": 92} if f in ("jpeg", "webp") else ({"resolution": 144.0} if f == "pdf" else {})
    im.save(path, format=f.upper(), **kw)


def main(a):
    try:
        if a[0] == "info":
            print(json.dumps(info(a[1])))
        elif a[0] == "export":
            export(a[1], a[2], a[3], int(a[4]) if len(a) > 4 else 1, int(a[5]) if len(a) > 5 else 0)
            print(json.dumps({"ok": True, "path": a[2]}))
        else:
            print(__doc__); return 2
        return 0
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e) or e.__class__.__name__}))
        return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
