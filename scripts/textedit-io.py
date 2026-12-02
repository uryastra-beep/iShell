#!/usr/bin/env python3
"""File I/O for iShell's TextEdit: real RTF / HTML / plain text, atomic saves (temp file in the same folder + rename).

  textedit-io.py read PATH                   -> {"ok":true,"kind":"rtf|html|text","content":"..."}  (RTF is returned as HTML for the editor)
  textedit-io.py write PATH KIND < content   KIND = rtf | html | text   (rtf: content is the editor's HTML)
The RTF reader/writer covers what the editor can produce: font, size, bold, italic, underline, strikethrough, colour, alignment,
paragraphs, line breaks, tabs, Unicode. Anything else in a foreign RTF (images, tables) is skipped, not invented.
"""
import json, os, re, sys, tempfile, html as htmlmod
from html.parser import HTMLParser

# ----------------------------------------------------------------------------------------------------- HTML -> RTF
def rtf_escape(s):
    out = []
    for ch in s:
        o = ord(ch)
        if ch in "\\{}":
            out.append("\\" + ch)
        elif ch == "\t":
            out.append("\\tab ")
        elif ch == "\n":
            out.append("\\line ")
        elif o < 128:
            out.append(ch)
        else:
            if o > 0xFFFF:
                o -= 0x10000
                hi, lo = 0xD800 + (o >> 10), 0xDC00 + (o & 0x3FF)
                for u in (hi, lo):
                    out.append("\\u%d?" % (u - 65536 if u > 32767 else u))
            else:
                out.append("\\u%d?" % (o - 65536 if o > 32767 else o))
    return "".join(out)


def parse_style(s):
    d = {}
    for part in (s or "").split(";"):
        if ":" in part:
            k, v = part.split(":", 1)
            d[k.strip().lower()] = v.strip().strip("'\"")
    return d


def color_rgb(v):
    v = (v or "").strip()
    m = re.match(r"#([0-9a-fA-F]{6})$", v)
    if m:
        h = m.group(1)
        return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)
    m = re.match(r"rgba?\((\d+),\s*(\d+),\s*(\d+)", v)
    if m:
        return int(m.group(1)), int(m.group(2)), int(m.group(3))
    names = {"black": (0, 0, 0), "white": (255, 255, 255), "red": (255, 0, 0), "green": (0, 128, 0), "blue": (0, 0, 255)}
    return names.get(v.lower())


class H2R(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.fonts, self.colors, self.body = [], [], []
        self.stack = [{}]
        self.in_style = False
        self.first_p = True
        self.list_stack = []
        self.in_body = False
        self.open_p = False
        self.defaults = {}

    def font_idx(self, name):
        if name not in self.fonts:
            self.fonts.append(name)
        return self.fonts.index(name)

    def color_idx(self, rgb):
        if rgb not in self.colors:
            self.colors.append(rgb)
        return self.colors.index(rgb) + 1

    def eff(self):
        d = dict(self.defaults)
        for s in self.stack:
            d.update(s)
        return d

    def style_to_state(self, st):
        out = {}
        if "font-family" in st:
            out["font"] = st["font-family"].split(",")[0].strip().strip("'\"")
        if "font-size" in st:
            m = re.match(r"([\d.]+)(pt|px)?", st["font-size"])
            if m:
                v = float(m.group(1))
                out["size"] = v * (0.75 if m.group(2) == "px" else 1)
        if "font-weight" in st:
            w = st["font-weight"]
            out["bold"] = (w in ("bold", "bolder")) or (w.isdigit() and int(w) >= 600)
        if "font-style" in st:
            out["italic"] = st["font-style"] in ("italic", "oblique")
        if "text-decoration" in st:
            td = st["text-decoration"]
            out["ul"] = "underline" in td
            out["strike"] = "line-through" in td
        if "color" in st:
            c = color_rgb(st["color"])
            if c:
                out["color"] = c
        return out

    def run_prefix(self, e):
        f = []
        if e.get("font"):
            f.append("\\f%d" % self.font_idx(e["font"]))
        f.append("\\fs%d" % round((e.get("size") or 12) * 2))
        f.append("\\b" if e.get("bold") else "\\b0")
        f.append("\\i" if e.get("italic") else "\\i0")
        f.append("\\ul" if e.get("ul") else "\\ulnone")
        f.append("\\strike" if e.get("strike") else "\\strike0")
        f.append("\\cf%d" % (self.color_idx(e["color"]) if e.get("color") else 0))
        return "".join(f) + " "

    def handle_starttag(self, tag, attrs):
        a = dict(attrs)
        if tag == "style":
            self.in_style = True
            return
        if tag == "body":
            self.in_body = True
            self.defaults = self.style_to_state(parse_style(a.get("style")))
            return
        if not self.in_body:
            return
        st = self.style_to_state(parse_style(a.get("style")))
        if tag in ("b", "strong"):
            st["bold"] = True
        elif tag in ("i", "em"):
            st["italic"] = True
        elif tag == "u":
            st["ul"] = True
        elif tag in ("s", "strike", "del"):
            st["strike"] = True
        self.stack.append(st)
        if tag in ("ul", "ol"):
            self.list_stack.append([tag, 0])
        if tag in ("p", "li", "div", "h1", "h2", "h3", "h4", "h5", "h6"):
            al = (a.get("align") or parse_style(a.get("style")).get("text-align", "")).lower()
            if tag in ("li",):
                self.body.append("\\pard\\li360\\fi-360" + {"center": "\\qc", "right": "\\qr", "justify": "\\qj"}.get(al, "\\ql") + " ")
                if self.list_stack and self.list_stack[-1][0] == "ol":
                    self.list_stack[-1][1] += 1
                    self.body.append(self.run_prefix(self.eff()) + "%d.\\tab " % self.list_stack[-1][1])
                else:
                    self.body.append(self.run_prefix(self.eff()) + "\\u8226?\\tab ")
            else:
                self.body.append("\\pard" + {"center": "\\qc", "right": "\\qr", "justify": "\\qj"}.get(al, "\\ql") + " ")
            self.open_p = True
        if tag == "br":
            self.body.append("\\line ")

    def handle_endtag(self, tag):
        if tag == "style":
            self.in_style = False
            return
        if not self.in_body:
            return
        if tag in ("ul", "ol") and self.list_stack:
            self.list_stack.pop()
        if tag in ("p", "li", "div", "h1", "h2", "h3", "h4", "h5", "h6"):
            self.body.append("\\par\n")
            self.open_p = False
        if len(self.stack) > 1 and tag not in ("br", "html", "head", "meta", "body"):
            self.stack.pop()

    def handle_data(self, data):
        if self.in_style or not self.in_body:
            return
        if not data.strip("\n") and not self.open_p:
            return
        data = data.replace("\r", "")
        if not self.open_p:
            data = data.strip("\n ")
            if not data:
                return
        self.body.append("{" + self.run_prefix(self.eff()) + rtf_escape(data.replace("\n", " ") if not self.open_p else data.replace("\n", " ")) + "}")

    def result(self):
        if not self.fonts:
            self.fonts.append("Helvetica")
        ft = "".join("{\\f%d\\fnil\\fcharset0 %s;}" % (i, f) for i, f in enumerate(self.fonts))
        ct = "".join("\\red%d\\green%d\\blue%d;" % c for c in self.colors)
        return "{\\rtf1\\ansi\\ansicpg1252\\cocoartf2761\\deff0{\\fonttbl%s}{\\colortbl;%s}\\pard\\ql %s}" % (ft, ct, "".join(self.body))


def html_to_rtf(h):
    p = H2R()
    p.feed(h)
    return p.result()

# ----------------------------------------------------------------------------------------------------- RTF -> HTML
SKIP = {"fonttbl", "colortbl", "stylesheet", "info", "pict", "header", "footer", "listtable", "listoverridetable", "generator", "rsidtbl", "latentstyles", "themedata", "colorschememapping", "datastore", "xmlnstbl", "expandedcolortbl", "fldinst"}


def rtf_to_html(src):
    i, n = 0, len(src)
    fonts, colors = {}, [None]
    st = {"b": False, "i": False, "u": False, "s": False, "fs": 24, "f": None, "cf": 0, "al": "left"}
    stack, uc_skip = [], 1
    paras, runs = [], []          # runs: list of (state copy, text) for current paragraph
    cur = []
    skip_depth = None
    group_dest = None
    font_group, color_cur = None, [None, None, None]
    pending_skip = 0

    def flush_par():
        nonlocal cur
        paras.append((st["al"], cur))
        cur = []

    def add(text):
        if skip_depth is not None or not text:
            return
        cur.append((dict(st), text))

    while i < n:
        ch = src[i]
        if pending_skip and ch != "\\" and ch not in "{}":
            take = min(pending_skip, 1)
            i += take
            pending_skip -= take
            continue
        if ch == "{":
            stack.append((dict(st), skip_depth, group_dest))
            i += 1
            if src.startswith("\\*", i):
                if skip_depth is None:
                    skip_depth = len(stack)
            continue
        if ch == "}":
            if stack:
                st, sd, gd = stack.pop()
                if skip_depth is not None and len(stack) < skip_depth:
                    skip_depth = None
                if gd == "fonttbl":
                    pass
                group_dest = gd
            i += 1
            continue
        if ch == "\\":
            m = re.compile(r"\\([a-zA-Z]+)(-?\d+)? ?").match(src, i)
            if m:
                w, arg = m.group(1), m.group(2)
                a = int(arg) if arg is not None else None
                i = m.end()
                if w in SKIP and skip_depth is None:
                    skip_depth = len(stack)
                    if w == "fonttbl":
                        group_dest = "fonttbl"
                    if w == "colortbl":
                        group_dest = "colortbl"
                    continue
                if skip_depth is not None:
                    # still need the colour table
                    continue
                if w == "par":
                    flush_par()
                elif w in ("line",):
                    add("\n")
                elif w == "tab":
                    add("\t")
                elif w == "b":
                    st["b"] = a != 0
                elif w == "i":
                    st["i"] = a != 0
                elif w == "ul":
                    st["u"] = a != 0
                elif w == "ulnone":
                    st["u"] = False
                elif w in ("strike", "striked"):
                    st["s"] = a != 0
                elif w == "fs" and a:
                    st["fs"] = a
                elif w == "f" and a is not None:
                    st["f"] = a
                elif w == "cf" and a is not None:
                    st["cf"] = a
                elif w == "qc":
                    st["al"] = "center"
                elif w == "qr":
                    st["al"] = "right"
                elif w == "qj":
                    st["al"] = "justify"
                elif w == "ql":
                    st["al"] = "left"
                elif w == "pard":
                    st["al"] = "left"
                elif w == "uc" and a is not None:
                    uc_skip = a
                elif w == "u" and a is not None:
                    add(chr(a + 65536 if a < 0 else a))
                    pending_skip = uc_skip
                elif w == "emdash":
                    add("\u2014")
                elif w == "endash":
                    add("\u2013")
                elif w == "bullet":
                    add("\u2022")
                elif w in ("lquote", "rquote"):
                    add("\u2018" if w == "lquote" else "\u2019")
                elif w in ("ldblquote", "rdblquote"):
                    add("\u201c" if w == "ldblquote" else "\u201d")
                continue
            if src.startswith("\\'", i):
                try:
                    add(bytes([int(src[i + 2:i + 4], 16)]).decode("cp1252", "replace"))
                except ValueError:
                    pass
                i += 4
                continue
            if i + 1 < n and src[i + 1] in "\\{}":
                add(src[i + 1]); i += 2; continue
            i += 2
            continue
        if ch in "\r\n":
            i += 1
            continue
        # plain text
        j = i
        while j < n and src[j] not in "\\{}\r\n":
            j += 1
        text = src[i:j]
        if skip_depth is None and group_dest not in ("fonttbl", "colortbl"):
            add(text)
        elif group_dest == "fonttbl":
            pass
        i = j
    if cur:
        flush_par()
    # second pass for tables (fonts / colours): scan the raw text, simple and tolerant
    ft = re.search(r"\{\\fonttbl(.*?)\}\s*(?:\{\\colortbl|\\)", src, re.S)
    for m in re.finditer(r"\\f(\d+)[^;{}]*?\s([^;{}\\]+);", ft.group(1) if ft else ""):
        fonts[int(m.group(1))] = m.group(2).strip()
    ct = re.search(r"\{\\colortbl\s*;?(.*?)\}", src, re.S)
    if ct:
        for m in re.finditer(r"\\red(\d+)\\green(\d+)\\blue(\d+);", ct.group(1)):
            colors.append((int(m.group(1)), int(m.group(2)), int(m.group(3))))
    out = ["<html><head><meta charset=\"utf-8\"></head><body>"]
    for al, runs in paras:
        out.append('<p align="%s" style="white-space:pre-wrap; margin:0">' % al)
        merged = []
        for s, t in runs:
            if merged and merged[-1][0] == s:
                merged[-1] = (s, merged[-1][1] + t)
            else:
                merged.append((s, t))
        runs = merged
        for s, t in runs:
            css = []
            if s["f"] in fonts:
                css.append("font-family:'%s'" % fonts[s["f"]])
            css.append("font-size:%gpt" % (s["fs"] / 2))
            if s["b"]:
                css.append("font-weight:700")
            if s["i"]:
                css.append("font-style:italic")
            td = " ".join(x for x, on in (("underline", s["u"]), ("line-through", s["s"])) if on)
            if td:
                css.append("text-decoration:" + td)
            if s["cf"] and s["cf"] < len(colors) and colors[s["cf"]]:
                css.append("color:#%02x%02x%02x" % colors[s["cf"]])
            out.append('<span style="%s">%s</span>' % ("; ".join(css), htmlmod.escape(t).replace("\n", "<br/>")))
        if not runs:
            out.append("<br/>")
        out.append("</p>")
    out.append("</body></html>")
    return "".join(out)

# ----------------------------------------------------------------------------------------------------- files
def read_text(path):
    with open(path, "rb") as source:
        raw = source.read()
    for enc in ("utf-8-sig", "utf-16") if raw[:2] in (b"\xff\xfe", b"\xfe\xff") else ("utf-8-sig",):
        try:
            return raw.decode(enc)
        except UnicodeDecodeError:
            pass
    return raw.decode("latin-1")


def do_read(path):
    if os.path.isdir(path):
        raise OSError("\u201c%s\u201d is a folder (RTFD packages are not supported)" % os.path.basename(path))
    ext = os.path.splitext(path)[1].lower()
    txt = read_text(path)
    if ext == ".rtf" or txt.lstrip().startswith("{\\rtf"):
        return {"kind": "rtf", "content": rtf_to_html(txt)}
    if ext in (".html", ".htm"):
        return {"kind": "html", "content": txt}
    return {"kind": "text", "content": txt}


def atomic_write(path, data):
    d = os.path.dirname(path) or "."
    if not os.path.isdir(d):
        raise OSError("The folder does not exist")
    mode = None
    try:
        mode = os.stat(path).st_mode & 0o7777
    except OSError:
        pass
    fd, tmp = tempfile.mkstemp(prefix=".textedit-", dir=d)
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(tmp, mode if mode is not None else 0o644)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def main(a):
    try:
        if a[0] == "read":
            r = do_read(a[1]); r["ok"] = True
            print(json.dumps(r))
        elif a[0] == "write":
            body = sys.stdin.buffer.read().decode("utf-8")
            kind = a[2]
            data = html_to_rtf(body).encode("ascii") if kind == "rtf" else body.encode("utf-8")
            atomic_write(a[1], data)
            print(json.dumps({"ok": True}))
        else:
            print(__doc__); return 2
        return 0
    except PermissionError:
        print(json.dumps({"ok": False, "error": "You don\u2019t have permission to access this file."})); return 1
    except Exception as e:
        print(json.dumps({"ok": False, "error": str(e) or e.__class__.__name__})); return 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
