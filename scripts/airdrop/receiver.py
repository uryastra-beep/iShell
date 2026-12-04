#!/usr/bin/env python3
"""Airdrop daemon: LocalSend (protocol v2) receiver + sender + local control API.

- Receives like AirDrop: auto-accept, saves to the Airdrop folder, notifies the iShell Dynamic Island when it is running.
- Block / priority per device. Priority devices are served first when several senders wait.
- Sends files to LocalSend devices (iPhone, Android, other PCs).
- Local control API for the Airdrop app on a Unix socket ($XDG_RUNTIME_DIR/airdrop.sock, mode 0600).
- Stdlib only. Do not run together with the LocalSend GUI (both want port 53317).

Test overrides (env): LS_STATE LS_DEST LS_PORT LS_SOCK LS_ALIAS LS_TEST=1 (no multicast / cleanup)
                      LS_DEV_API=<port> (extra TCP API on 127.0.0.1 with CORS, dev only)
"""
import base64
import hashlib
import http.client
import json
import mimetypes
import os
import re
import shutil
import socket
import socketserver
import ssl
import struct
import subprocess
import sys
import threading
import time
import urllib.request
import uuid
import zipfile
import tempfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

HOME = os.path.expanduser("~")
STATE = os.environ.get("LS_STATE", f"{HOME}/.local/share/localsend-airdrop")
PREFS = f"{HOME}/.local/share/org.localsend.localsend_app/shared_preferences.json"
CERT, KEY = f"{STATE}/cert.pem", f"{STATE}/key.pem"
CONF_PATH, HIST_PATH = f"{STATE}/config.json", f"{STATE}/history.json"
ICON = os.environ.get("LS_ICON") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "airdrop.png")
THUMBS = os.environ.get("LS_THUMBS", f"{HOME}/.cache/airdrop-thumbs")
RUNTIME = os.environ.get("XDG_RUNTIME_DIR", "/tmp")
EVENTS = f"{RUNTIME}/ishell-island.events"
SOCK = os.environ.get("LS_SOCK", f"{RUNTIME}/airdrop.sock")
PORT = int(os.environ.get("LS_PORT", 53317))
SHORTCUT_PORT = int(os.environ.get("LS_SHORTCUT_PORT", 53320))
TEST = bool(os.environ.get("LS_TEST"))
GROUP = "224.0.0.167"
MIN_FREE = 1 << 30
QUEUE_WAIT = 120          # seconds a sender may wait for its turn before getting 409
SESSION_IDLE = 90         # a silent session frees its slot after this
ONLINE_FOR = 180          # a device counts as nearby if seen within this many seconds
SKIP_IFACE = re.compile(r"^(lo|wg|tailscale|tun|tap|docker|veth|br-|virbr|vmnet|zt)")
KINDS = {
    "image": {"png", "jpg", "jpeg", "webp", "gif", "bmp", "heic", "heif", "avif", "tif", "tiff", "svg"},
    "video": {"mp4", "mov", "mkv", "webm", "avi", "m4v"},
    "audio": {"mp3", "m4a", "wav", "flac", "ogg", "opus", "aac"},
    "pdf": {"pdf"},
    "doc": {"doc", "docx", "odt", "txt", "md", "rtf", "pptx", "xlsx", "csv", "ods", "key", "pages", "numbers"},
    "archive": {"zip", "rar", "7z", "tar", "gz", "xz", "bz2", "zst", "iso"},
    "code": {"py", "js", "ts", "qml", "rs", "c", "cpp", "h", "sh", "lua", "json", "html", "css", "java", "go"},
}


def log(*a):
    print(*a, flush=True)


def kind_of(name):
    ext = name.rsplit(".", 1)[-1].lower() if "." in name else ""
    for k, exts in KINDS.items():
        if ext in exts:
            return k
    return "other"


# ------------------------------------------------------------------ config
_cfg_lock = threading.RLock()
CFG = {}


def save_cfg():
    with _cfg_lock:
        os.makedirs(STATE, exist_ok=True)
        tmp = CONF_PATH + ".tmp"
        with open(tmp, "w") as f:
            json.dump(CFG, f, indent=1)
        os.replace(tmp, CONF_PATH)


def load_identity():
    os.makedirs(STATE, exist_ok=True)
    prefs = {}
    try:
        prefs = json.load(open(PREFS))
    except Exception:
        pass
    saved = {}
    try:
        saved = json.load(open(CONF_PATH))
    except Exception:
        pass
    CFG.update({"alias": "CachyOS", "dest": f"{HOME}/Airdrop", "retention_days": 30, "receive": "everyone",
                "blocked": [], "priority": [], "known": {}, "shortcut_token": "",
                "receive_from": "everyone", "allowed": [], "manual_accept": False})
    seed = {}
    if prefs.get("flutter.ls_alias"):
        seed["alias"] = prefs["flutter.ls_alias"]
    if prefs.get("flutter.ls_destination"):
        seed["dest"] = prefs["flutter.ls_destination"]
    if not os.environ.get("LS_STATE"):
        CFG.update(seed)
    CFG.update(saved)
    if "receive_from" not in saved and saved.get("receive") == "off":
        CFG["receive_from"] = "none"  # migrate the old on/off switch
    if os.environ.get("LS_ALIAS"):
        CFG["alias"] = os.environ["LS_ALIAS"]
    if os.environ.get("LS_DEST"):
        CFG["dest"] = os.environ["LS_DEST"]
    if os.environ.get("LS_RETENTION_DAYS"):
        CFG["retention_days"] = int(os.environ["LS_RETENTION_DAYS"])
    if not (os.path.exists(CERT) and os.path.exists(KEY)):
        try:
            if os.environ.get("LS_STATE"):
                raise KeyError  # test instances get their own identity
            ctx = json.loads(prefs["flutter.ls_security_context"])
            for path, pem in ((CERT, ctx["certificate"]), (KEY, ctx["privateKey"])):
                fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
                with os.fdopen(fd, "w") as f:
                    f.write(pem)
        except Exception:
            subprocess.run(["openssl", "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-days", "36500",
                            "-subj", "/CN=LocalSend User", "-keyout", KEY, "-out", CERT],
                           check=True, capture_output=True)
            os.chmod(KEY, 0o600)
    if not CFG.get("shortcut_token"):
        CFG["shortcut_token"] = uuid.uuid4().hex
    der = ssl.PEM_cert_to_DER_cert(open(CERT).read())
    CFG["fp"] = hashlib.sha256(der).hexdigest().upper()
    os.makedirs(CFG["dest"], exist_ok=True)
    save_cfg()


load_identity()


def dest():
    return CFG["dest"]


def info(announce=None):
    d = {"alias": CFG["alias"], "version": "2.1", "deviceModel": os.environ.get("LS_MODEL", "CachyOS Linux"), "deviceType": os.environ.get("LS_TYPE", "desktop"),
         "fingerprint": CFG["fp"], "port": PORT, "protocol": "https", "download": False}
    if announce is not None:
        d["announce"] = announce
    return d


# ------------------------------------------------------------------ history
_hist_lock = threading.Lock()


def hist_load():
    try:
        return json.load(open(HIST_PATH))
    except Exception:
        return []


def hist_write(h):
    tmp = HIST_PATH + ".tmp"
    with open(tmp, "w") as f:
        json.dump(h, f)
    os.replace(tmp, HIST_PATH)


def hist_add(rec):
    with _hist_lock:
        h = hist_load()
        h.append(rec)
        hist_write(h[-2000:])


def hist_remap(old_to_new):
    with _hist_lock:
        h = hist_load()
        for r in h:
            if r["path"] in old_to_new:
                r["path"] = old_to_new[r["path"]]
        hist_write(h)


# -------------------------------------------------------------------- island
_ev_lock = threading.Lock()


def island(title, detail, path=""):
    """Normal notification card in the Dynamic Island (transparent blue AirDrop symbol)."""
    if TEST or not os.path.exists(EVENTS):   # no Dynamic Island running: nothing to tell
        return
    ev = {"layout": "notif", "kind": "notif", "app": "", "title": title, "detail": detail,
          "icon": ICON, "duration": 5000, "openPath": path or dest() + "/x"}
    try:
        with _ev_lock, open(EVENTS, "a") as f:
            f.write(json.dumps(ev, ensure_ascii=False) + "\n")
    except Exception as e:
        log("island write failed:", e)


_prog_last = {}


def island_progress(t, sid, force=False):
    """'Recibiendo…' card with a progress bar; throttled, replaced in place by the island."""
    if not CFG.get("show_progress", True):
        return
    now = time.time()
    if not force and now - _prog_last.get(sid, 0) < 0.12:
        return
    _prog_last[sid] = now
    total = t.get("total") or 0
    island_event({"layout": "notif", "kind": "airdrop-progress", "id": sid, "app": "", "title": "AirDrop",
                  "detail": "Recibiendo…", "icon": ICON, "duration": 4000,
                  "progress": min(1.0, t["done"] / total) if total else 0.0})


def island_progress_end(sid):
    _prog_last.pop(sid, None)
    island_event({"layout": "notif", "kind": "airdrop-resolve", "id": sid, "duration": 10})


MANUAL_WAIT = int(os.environ.get("LS_MANUAL_WAIT", 30))   # seconds the user has to answer a request
DECISIONS = {}


def may_send(fp):
    """Who is allowed to send: everyone / favorites (starred) / custom list / nobody. Blocked always loses."""
    if not CFG.get("enabled", True):
        return False
    if fp and fp in CFG["blocked"]:
        return False
    mode = CFG["receive_from"]
    if mode == "none":
        return False
    if mode == "everyone":
        return True
    if not fp:
        return False
    return fp in CFG["priority"] if mode == "favorites" else fp in CFG["allowed"]


PORTAL_EVENTS = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "airdrop-portal.events")
PORTAL_DELAY = 1.0          # seconds the arrival animation needs before the island card appears
_portal_cache = {"t": 0.0, "on": False}


def portal_on():
    """Is the airdrop-portal animation service running? (cached a few seconds)"""
    if TEST:
        return False
    now = time.time()
    if now - _portal_cache["t"] > 5:
        try:
            r = subprocess.run(["systemctl", "--user", "is-active", "--quiet", "airdrop-portal"], timeout=2)
            _portal_cache["on"] = r.returncode == 0
        except Exception:
            _portal_cache["on"] = False
        _portal_cache["t"] = now
    return _portal_cache["on"]


def portal_event(ev):
    try:
        with _ev_lock, open(PORTAL_EVENTS, "a") as f:
            f.write(json.dumps(ev, ensure_ascii=False) + "\n")
    except Exception as e:
        log("portal write failed:", e)


def island_event(ev):
    if TEST or not os.path.exists(EVENTS):   # no Dynamic Island running: nothing to tell
        return
    if ev.get("kind") in ("airdrop-request", "airdrop-progress", "airdrop-resolve"):
        portal_event(ev)
    try:
        with _ev_lock, open(EVENTS, "a") as f:
            f.write(json.dumps(ev, ensure_ascii=False) + "\n")
    except Exception as e:
        log("island write failed:", e)


def arrival(paths, final_ev):
    """Play the arrival animation, then show the island card. Without the portal service: card at once."""
    if portal_on() and paths:
        portal_event({"kind": "airdrop-arrive", "path": paths[0], "count": len(paths), "name": os.path.basename(paths[0])})
        t = threading.Timer(PORTAL_DELAY, island_event, args=(final_ev,))
        t.daemon = True
        t.start()
    else:
        island_event(final_ev)


def ask_user(t, alias, files):
    """Manual accept: show Aceptar / Rechazar in the island (and in the app) and wait for the answer."""
    d = {"ev": threading.Event(), "accept": None}
    DECISIONS[t["id"]] = d
    t_set(t, state="pending")
    what = files[0]["name"] if len(files) == 1 else plural(len(files), "archivo", "archivos")
    island_event({"layout": "notif", "kind": "airdrop-request", "id": t["id"], "app": "", "title": "AirDrop",
                  "detail": f"{alias} quiere enviarte {what}", "icon": ICON, "duration": MANUAL_WAIT * 1000})
    d["ev"].wait(MANUAL_WAIT)
    DECISIONS.pop(t["id"], None)
    island_event({"layout": "notif", "kind": "airdrop-resolve", "id": t["id"], "duration": 10})
    return bool(d["accept"])


def plural(n, one, many):
    return f"{n} {one if n == 1 else many}"


def wayland_env():
    env = dict(os.environ)
    if "WAYLAND_DISPLAY" not in env:
        socks = sorted(p for p in os.listdir(RUNTIME) if re.fullmatch(r"wayland-\d+", p)) if os.path.isdir(RUNTIME) else []
        if socks:
            env["WAYLAND_DISPLAY"] = socks[0]
    return env


def copy_text(text):
    try:
        subprocess.run(["wl-copy", "--", text], env=wayland_env(), timeout=5)
    except Exception as e:
        log("wl-copy failed:", e)


# --------------------------------------------------------------------- peers
PEERS = {}   # fingerprint -> dict
P_LOCK = threading.Lock()


def peer_seen(msg, ip):
    """Record a device from an announce / register / manual probe."""
    fp = msg.get("fingerprint")
    if not fp or fp == CFG["fp"]:
        return
    now = time.time()
    rec = {"fp": fp, "alias": msg.get("alias") or ip, "model": msg.get("deviceModel") or "",
           "type": msg.get("deviceType") or "", "ip": ip, "port": int(msg.get("port") or 53317),
           "protocol": msg.get("protocol") or "https", "seen": now}
    with P_LOCK:
        PEERS[fp] = rec
    k = CFG["known"].get(fp)
    keep = {x: rec[x] for x in ("alias", "model", "type", "ip", "port", "protocol")}
    if k is None or any(k.get(x) != keep[x] for x in keep) or now - k.get("seen", 0) > 600:
        keep["seen"] = now
        with _cfg_lock:
            CFG["known"][fp] = keep
            save_cfg()


def peer_by_fp(fp):
    with P_LOCK:
        p = PEERS.get(fp)
    if p:
        return dict(p)
    k = CFG["known"].get(fp)
    return dict(k, fp=fp) if k else None


# ------------------------------------------------------- transfers + queue
TRANSFERS = {}
T_LOCK = threading.Lock()


def t_new(direction, alias, fp, files):
    tid = uuid.uuid4().hex[:10]
    rec = {"id": tid, "dir": direction, "alias": alias, "fp": fp, "state": "queued",
           "files": [{"name": f["name"], "size": f["size"]} for f in files],
           "total": sum(f["size"] for f in files), "done": 0, "error": "", "ts": time.time(), "end": 0}
    with T_LOCK:
        TRANSFERS[tid] = rec
        old = sorted(TRANSFERS.values(), key=lambda r: r["ts"])
        for r in old[:-40]:
            TRANSFERS.pop(r["id"], None)
    return rec


def t_set(rec, **kw):
    rec.update(kw)
    if kw.get("state") in ("done", "declined", "error", "canceled", "busy"):
        rec["end"] = time.time()


class Gate:
    """One incoming session at a time; priority devices go first, FIFO inside each class."""

    def __init__(self):
        self.cv = threading.Condition()
        self.active = None      # {"sid","fp","last"}
        self.waiting = []       # {"prio","t"}

    def acquire(self, fp, prio, timeout):
        me = {"prio": prio, "t": time.time()}
        end = time.time() + timeout
        with self.cv:
            self.waiting.append(me)
            while True:
                a = self.active
                if a and (a["fp"] == fp or time.time() - a["last"] > SESSION_IDLE):
                    self.active = a = None       # same sender retrying, or a stalled session
                if a is None:
                    head = min(self.waiting, key=lambda w: (not w["prio"], w["t"]))
                    if head is me:
                        self.waiting.remove(me)
                        self.active = {"sid": None, "fp": fp, "last": time.time()}
                        return True
                left = end - time.time()
                if left <= 0:
                    self.waiting.remove(me)
                    self.cv.notify_all()
                    return False
                self.cv.wait(min(left, 2))

    def bind(self, sid):
        with self.cv:
            if self.active:
                self.active["sid"] = sid

    def touch(self, sid):
        with self.cv:
            if self.active and self.active["sid"] == sid:
                self.active["last"] = time.time()

    def release(self, sid=None):
        with self.cv:
            if self.active and (sid is None or self.active["sid"] == sid):
                self.active = None
                self.cv.notify_all()


GATE = Gate()
SESSIONS = {}
S_LOCK = threading.Lock()


def safe_rel(name):
    parts = [p for p in re.split(r"[\\/]+", name or "") if p not in ("", ".", "..")]
    parts = [re.sub(r"[\x00-\x1f]", "_", p)[:200] for p in parts]
    return os.path.join(*parts) if parts else "file"


def unique_path(rel, base=None):
    path = os.path.join(base or dest(), rel)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if not os.path.exists(path):
        return path
    stem, ext = os.path.splitext(path)
    i = 1
    while os.path.exists(f"{stem} ({i}){ext}"):
        i += 1
    return f"{stem} ({i}){ext}"


def finish_session(sid):
    with S_LOCK:
        s = SESSIONS.pop(sid, None)
    GATE.release(sid)
    if not s:
        island_progress_end(sid)
        return
    got = s["saved"]
    t_set(s["t"], state="done", done=s["t"]["total"])
    if not got:
        island_progress_end(sid)
        return
    what = os.path.basename(got[0]) if len(got) == 1 else plural(len(got), "archivo", "archivos")
    _prog_last.pop(sid, None)
    arrival(got, {"layout": "notif", "kind": "notif", "app": "", "title": "AirDrop", "detail": f"{s['alias']} te envió {what}",
                  "icon": ICON, "duration": 5000, "openPath": got[0], "replaceId": sid})
    log(f"done {len(got)} file(s) from {s['alias']}")


# ---------------------------------------------------------------------- HTTP
API = re.compile(r"^/api/localsend/v[23]/([a-z-]+)$")


class LSHandler(BaseHTTPRequestHandler):
    """LocalSend protocol endpoints (HTTPS, port 53317)."""
    protocol_version = "HTTP/1.1"
    timeout = 130

    def log_message(self, fmt, *args):
        pass

    def reply(self, code, obj=None):
        body = json.dumps(obj).encode() if obj is not None else b""
        self.send_response(code)
        if obj is not None:
            self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        if code >= 400:
            self.send_header("Connection", "close")
            self.close_connection = True
        self.end_headers()
        self.wfile.write(body)

    def read_json(self):
        n = int(self.headers.get("Content-Length") or 0)
        return json.loads(self.rfile.read(n) or b"{}")

    def body_chunks(self):
        if "chunked" in (self.headers.get("Transfer-Encoding") or "").lower():
            while True:
                size = int(self.rfile.readline().split(b";")[0].strip() or b"0", 16)
                if size == 0:
                    while self.rfile.readline().strip():
                        pass
                    return
                left = size
                while left > 0:
                    data = self.rfile.read(min(1 << 20, left))
                    if not data:
                        raise ConnectionError("short chunk")
                    left -= len(data)
                    yield data
                self.rfile.readline()
        elif self.headers.get("Content-Length") is not None:
            left = int(self.headers["Content-Length"])
            while left > 0:
                data = self.rfile.read(min(1 << 20, left))
                if not data:
                    raise ConnectionError("short body")
                left -= len(data)
                yield data
        else:
            self.close_connection = True
            while True:
                data = self.rfile.read(1 << 20)
                if not data:
                    return
                yield data

    def route(self):
        u = urlparse(self.path)
        m = API.match(u.path)
        return (m.group(1) if m else None), parse_qs(u.query)

    def do_GET(self):
        ep, _ = self.route()
        if ep == "info":
            if not CFG.get("enabled", True):
                return self.reply(404, {"message": "off"})
            return self.reply(200, info())
        self.reply(404, {"message": "not found"})

    def do_POST(self):
        ep, q = self.route()
        try:
            if not CFG.get("enabled", True):
                return self.reply(404, {"message": "off"})
            if ep == "register":
                peer_seen(self.read_json(), self.client_address[0])
                return self.reply(200, info())
            if ep == "prepare-upload":
                return self.prepare()
            if ep == "upload":
                return self.upload(q)
            if ep == "cancel":
                return self.cancel(q)
        except Exception as e:
            log("handler error:", repr(e))
            try:
                self.reply(500, {"message": "error"})
            except Exception:
                pass
            return
        self.reply(404, {"message": "not found"})

    def prepare(self):
        req = self.read_json()
        files = req.get("files") or {}
        pinfo = req.get("info") or {}
        fp = pinfo.get("fingerprint") or ""
        alias = pinfo.get("alias") or self.client_address[0]
        if fp:
            peer_seen(dict(pinfo, port=pinfo.get("port") or 53317), self.client_address[0])
        if not files:
            return self.reply(400, {"message": "no files"})
        if not may_send(fp):
            why = "blocked" if fp and fp in CFG["blocked"] else f"receive_from={CFG['receive_from']}"
            log(f"rejected {alias} ({why})")
            return self.reply(403, {"message": "rejected"})
        metas = [{"name": safe_rel(f.get("fileName")), "size": int(f.get("size") or 0)} for f in files.values()]
        total = sum(m["size"] for m in metas)
        if shutil.disk_usage(dest()).free - total < MIN_FREE:
            return self.reply(507, {"message": "insufficient storage"})
        t = t_new("in", alias, fp, metas)
        if CFG["manual_accept"] and not ask_user(t, alias, metas):
            t_set(t, state="declined")
            log(f"declined by user: {alias}")
            return self.reply(403, {"message": "rejected"})
        t_set(t, state="queued")
        # a single text message: copy it to the clipboard, nothing to upload
        if len(files) == 1:
            f = next(iter(files.values()))
            if str(f.get("fileType", "")).startswith("text/") and f.get("preview"):
                copy_text(f["preview"])
                island("AirDrop", f"{alias} te envió un texto · copiado")
                t_set(t, state="done")
                log("text message from", alias)
                return self.reply(204)
        if not GATE.acquire(fp, fp in CFG["priority"], QUEUE_WAIT):
            t_set(t, state="busy")
            return self.reply(409, {"message": "busy"})
        sid = str(uuid.uuid4())
        GATE.bind(sid)
        tokens, fmeta = {}, {}
        for (fid, f), m in zip(files.items(), metas):
            tokens[fid] = str(uuid.uuid4())
            fmeta[fid] = {"name": m["name"], "size": m["size"], "token": tokens[fid]}
        with S_LOCK:
            now = time.time()
            for k in [k for k, v in SESSIONS.items() if now - v["ts"] > 3600]:
                SESSIONS.pop(k, None)
            SESSIONS[sid] = {"alias": alias, "fp": fp, "files": fmeta, "saved": [], "ts": now, "t": t}
        t_set(t, state="receiving")
        log(f"accepting {len(files)} file(s) from {alias}")
        self.reply(200, {"sessionId": sid, "files": tokens})

    def upload(self, q):
        sid, fid, tok = (q.get(k, [""])[0] for k in ("sessionId", "fileId", "token"))
        with S_LOCK:
            s = SESSIONS.get(sid)
            f = s["files"].get(fid) if s else None
        if not f or f["token"] != tok:
            return self.reply(403, {"message": "invalid session"})
        target = unique_path(f["name"])
        part = target + ".part"
        written = 0
        try:
            with open(part, "wb") as out:
                for chunk in self.body_chunks():
                    out.write(chunk)
                    written += len(chunk)
                    s["t"]["done"] += len(chunk)
                    GATE.touch(sid)
                    island_progress(s["t"], sid)
            if f["size"] and written != f["size"]:
                raise ConnectionError(f"size mismatch {written}/{f['size']}")
            os.replace(part, target)
        except Exception:
            try:
                os.remove(part)
            except OSError:
                pass
            t_set(s["t"], state="error", error="Transferencia interrumpida")
            island_progress_end(sid)
            GATE.release(sid)
            raise
        hist_add({"path": target, "name": os.path.basename(target), "size": written, "alias": s["alias"],
                  "fp": s["fp"], "ts": time.time()})
        with S_LOCK:
            s["saved"].append(target)
            s["files"].pop(fid, None)
            left = len(s["files"])
        self.reply(200)
        if left == 0:
            finish_session(sid)

    def cancel(self, q):
        sid = q.get("sessionId", [""])[0]
        with S_LOCK:
            s = SESSIONS.pop(sid, None)
        if s:
            t_set(s["t"], state="canceled")
        island_progress_end(sid)
        GATE.release(sid)
        self.reply(200)


class LSServer(ThreadingHTTPServer):
    daemon_threads = True
    allow_reuse_address = True
    request_queue_size = 32


# ------------------------------------------------- iPhone Shortcut receiver
_burst = {"paths": [], "alias": "", "timer": None}
_burst_lock = threading.Lock()


def burst_add(path, alias):
    """A Shortcut uploads one file per request: group them into a single island notification."""
    with _burst_lock:
        _burst["paths"].append(path)
        _burst["alias"] = alias
        if _burst["timer"]:
            _burst["timer"].cancel()
        t = threading.Timer(2.5, burst_fire)
        t.daemon = True
        _burst["timer"] = t
        t.start()


def burst_fire():
    with _burst_lock:
        got, alias = _burst["paths"], _burst["alias"]
        _burst["paths"], _burst["timer"] = [], None
    if not got:
        return
    what = os.path.basename(got[0]) if len(got) == 1 else plural(len(got), "archivo", "archivos")
    arrival(got, {"layout": "notif", "kind": "notif", "app": "", "title": "AirDrop", "detail": f"{alias} te envió {what}",
                  "icon": ICON, "duration": 5000, "openPath": got[0]})
    log(f"shortcut: {len(got)} file(s) from {alias}")


EXT = {"image/jpeg": ".jpg", "image/png": ".png", "image/heic": ".heic", "image/gif": ".gif", "video/quicktime": ".mov",
       "video/mp4": ".mp4", "application/pdf": ".pdf", "text/plain": ".txt", "audio/mpeg": ".mp3", "application/zip": ".zip"}


OUTBOX = os.environ.get("LS_OUTBOX", os.path.expanduser("~/Airdrop-iPhone"))


def outbox_list():
    """Files waiting for the iPhone (top level of the outbox folder; 'Enviados' holds what was already pulled)."""
    try:
        names = sorted(n for n in os.listdir(OUTBOX) if not n.startswith(".") and os.path.isfile(os.path.join(OUTBOX, n)))
    except OSError:
        return []
    return [{"name": n, "path": os.path.join(OUTBOX, n), "size": os.path.getsize(os.path.join(OUTBOX, n))} for n in names]


def r_outbox_add(b):
    os.makedirs(OUTBOX, exist_ok=True)
    n = 0
    for p in b.get("paths", []):
        if os.path.isfile(p) and os.path.dirname(os.path.abspath(p)) != os.path.abspath(OUTBOX):
            shutil.copy2(p, unique_in(OUTBOX, os.path.basename(p)))
            n += 1
    return {"added": n, "pending": len(outbox_list())}


def unique_in(folder, name):
    base, ext = os.path.splitext(name)
    out, i = os.path.join(folder, name), 1
    while os.path.exists(out):
        out = os.path.join(folder, f"{base} ({i}){ext}")
        i += 1
    return out


class ShortcutHandler(BaseHTTPRequestHandler):
    """POST /u/<token> with the raw file as body and an X-Filename header (iOS Shortcuts: Get Contents of URL)."""
    protocol_version = "HTTP/1.1"
    timeout = 300
    body_chunks = LSHandler.body_chunks

    def log_message(self, fmt, *args):
        pass

    def reply(self, code, obj):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        if code >= 400:
            self.send_header("Connection", "close")
            self.close_connection = True
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        path = urlparse(self.path).path
        base = f"/u/{CFG['shortcut_token']}"
        if path == base:
            return self.reply(200, {"ok": True, "app": "airdrop"})
        if path == base + "/list":
            return self.reply(200, {"files": [{"name": f["name"], "size": f["size"]} for f in outbox_list()]})
        if path == base + "/get":
            return self.pull()
        self.reply(404, {"error": "not found"})

    def pull(self):
        """PC -> iPhone: everything waiting in the outbox as one zip (Shortcuts: Get Contents of URL > Expand Archive)."""
        if not CFG.get("enabled", True):
            return self.reply(403, {"error": "AirDrop apagado"})
        files = outbox_list()
        if not files:
            return self.reply(404, {"error": "Nada pendiente"})
        tmp = tempfile.NamedTemporaryFile(prefix="ad-pull-", suffix=".zip", delete=False)
        try:
            with zipfile.ZipFile(tmp, "w", zipfile.ZIP_STORED) as z:
                for f in files:
                    z.write(f["path"], f["name"])
            tmp.close()
            size = os.path.getsize(tmp.name)
            self.send_response(200)
            self.send_header("Content-Type", "application/zip")
            self.send_header("Content-Disposition", 'attachment; filename="AirDrop.zip"')
            self.send_header("Content-Length", str(size))
            self.send_header("Connection", "close")
            self.close_connection = True
            self.end_headers()
            with open(tmp.name, "rb") as fh:
                shutil.copyfileobj(fh, self.wfile, 1 << 20)
            self.wfile.flush()
        finally:
            try:
                os.remove(tmp.name)
            except OSError:
                pass
        sent = os.path.join(OUTBOX, "Enviados")
        os.makedirs(sent, exist_ok=True)
        for f in files:
            try:
                shutil.move(f["path"], unique_in(sent, f["name"]))
            except OSError:
                pass
        what = files[0]["name"] if len(files) == 1 else plural(len(files), "archivo", "archivos")
        island("AirDrop", f"Enviado al iPhone: {what}", sent)
        log(f"pull: {len(files)} file(s) to iPhone")

    def do_POST(self):
        u = urlparse(self.path)
        log(f"shortcut POST from {self.client_address[0]} len={self.headers.get('Content-Length')} "
            f"type={self.headers.get('Content-Type')} te={self.headers.get('Transfer-Encoding')} path_ok={u.path == '/u/' + CFG['shortcut_token']}")
        if u.path != f"/u/{CFG['shortcut_token']}":
            return self.reply(404, {"error": "not found"})
        if CFG["receive_from"] == "none" or not CFG.get("enabled", True):
            return self.reply(403, {"error": "receiving off"})
        from urllib.parse import unquote
        name = unquote(self.headers.get("X-Filename") or parse_qs(u.query).get("name", [""])[0] or "")
        if not name:
            ext = EXT.get((self.headers.get("Content-Type") or "").split(";")[0].strip(), "")
            name = "Atajo-" + time.strftime("%Y%m%d-%H%M%S") + ext
        alias = unquote(self.headers.get("X-Device") or "iPhone")[:40]
        need = int(self.headers.get("Content-Length") or 0)
        if shutil.disk_usage(dest()).free - need < MIN_FREE:
            return self.reply(507, {"error": "insufficient storage"})
        target = unique_path(safe_rel(name))
        part = target + ".part"
        try:
            with open(part, "wb") as out:
                for chunk in self.body_chunks():
                    out.write(chunk)
            if os.path.getsize(part) == 0:
                raise ConnectionError("empty body")
            os.replace(part, target)
        except Exception as e:
            try:
                os.remove(part)
            except OSError:
                pass
            log("shortcut upload failed:", repr(e))
            return self.reply(400, {"error": "upload failed"})
        hist_add({"path": target, "name": os.path.basename(target), "size": os.path.getsize(target), "alias": alias,
                  "fp": "shortcut", "ts": time.time()})
        burst_add(target, alias)
        self.reply(200, {"ok": True, "name": os.path.basename(target)})


def shortcut_info():
    ips = [ip for _, ip in lan_ifaces()]
    return {"token": CFG["shortcut_token"], "port": SHORTCUT_PORT, "ips": ips,
            "url": f"http://{ips[0] if ips else '192.168.x.x'}:{SHORTCUT_PORT}/u/{CFG['shortcut_token']}"}


# ----------------------------------------------------------------- discovery
def lan_ifaces():
    try:
        out = subprocess.run(["ip", "-j", "-4", "addr"], capture_output=True, text=True, timeout=5).stdout
        res = []
        for i in json.loads(out):
            if SKIP_IFACE.match(i["ifname"]) or "UP" not in i.get("flags", []):
                continue
            for a in i.get("addr_info", []):
                res.append((i["ifname"], a["local"]))
        return res
    except Exception:
        return []


def insecure_ctx():
    """Client context: peers use self-signed certs (checked by fingerprint), and LocalSend devices ask the
    sender for its own certificate (mutual TLS), so we present ours."""
    ctx = ssl.create_default_context()
    ctx.check_hostname = False
    ctx.verify_mode = ssl.CERT_NONE
    ctx.load_cert_chain(CERT, KEY)
    return ctx


def register_back(ip, msg):
    proto = msg.get("protocol", "https")
    url = f"{proto}://{ip}:{msg.get('port', PORT)}/api/localsend/v2/register"
    req = urllib.request.Request(url, data=json.dumps(info()).encode(), headers={"Content-Type": "application/json"})
    try:
        urllib.request.urlopen(req, timeout=4, context=insecure_ctx()).read()
    except Exception:
        try:
            s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            s.sendto(json.dumps(info(False)).encode(), (ip, int(msg.get("port", PORT))))
            s.close()
        except Exception as e:
            log("register back failed:", e)


def announce_all():
    if not CFG.get("enabled", True):
        return
    payload = json.dumps(info(True)).encode()
    for _, ip in lan_ifaces():
        try:
            s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            s.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_IF, socket.inet_aton(ip))
            s.setsockopt(socket.IPPROTO_IP, socket.IP_MULTICAST_TTL, 1)
            s.sendto(payload, (GROUP, PORT))
            s.close()
        except OSError:
            pass


def probe(ip, port=53317, proto="https"):
    """Ask a host for its LocalSend info; record it as a device."""
    try:
        url = f"{proto}://{ip}:{port}/api/localsend/v2/info"
        data = json.loads(urllib.request.urlopen(url, timeout=1.2, context=insecure_ctx()).read())
        if data.get("fingerprint") and data["fingerprint"] != CFG["fp"]:
            data["port"] = port
            data["protocol"] = proto
            peer_seen(data, ip)
            return True
    except Exception:
        pass
    return False


def scan_lan():
    """Probe every host in the local /24s (phones only announce while their app is open)."""
    ips = []
    for _, ip in lan_ifaces():
        base = ip.rsplit(".", 1)[0]
        ips += [f"{base}.{i}" for i in range(1, 255) if f"{base}.{i}" != ip]

    def work(chunk):
        for ip in chunk:
            probe(ip)

    ths = [threading.Thread(target=work, args=(ips[i::48],)) for i in range(48)]
    for t in ths:
        t.start()
    for t in ths:
        t.join()


def discovery():
    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    try:
        sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEPORT, 1)
    except (AttributeError, OSError):
        pass
    sock.bind(("", PORT))
    sock.settimeout(1.0)
    joined, last_scan, last_announce = set(), 0.0, 0.0
    while True:
        now = time.time()
        if now - last_scan > 20:
            last_scan = now
            current = set(lan_ifaces())
            for _, ip in current - joined:
                try:
                    sock.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP,
                                    struct.pack("4s4s", socket.inet_aton(GROUP), socket.inet_aton(ip)))
                except OSError:
                    pass
            if current != joined:
                last_announce = 0
            joined = current
        if now - last_announce > 90:
            last_announce = now
            announce_all()
        try:
            data, addr = sock.recvfrom(65535)
        except socket.timeout:
            continue
        except OSError:
            time.sleep(1)
            continue
        try:
            msg = json.loads(data)
        except ValueError:
            continue
        if msg.get("fingerprint") == CFG["fp"]:
            continue
        peer_seen(msg, addr[0])
        if (msg.get("announce") or msg.get("announcement")) and CFG.get("enabled", True):
            threading.Thread(target=register_back, args=(addr[0], msg), daemon=True).start()


# ------------------------------------------------------------------ sending
def send_job(rec, peer, paths):
    try:
        ctx = insecure_ctx()
        proto = peer.get("protocol", "https")
        Conn = http.client.HTTPSConnection if proto == "https" else http.client.HTTPConnection
        kw = {"context": ctx} if proto == "https" else {}

        def new_conn(timeout):
            c = Conn(peer["ip"], peer["port"], timeout=timeout, **kw)
            c.connect()
            if proto == "https" and peer.get("fp"):
                seen = hashlib.sha256(c.sock.getpeercert(True)).hexdigest().upper()
                if seen != peer["fp"].upper():
                    raise ConnectionError("El certificado del dispositivo no coincide")
            return c

        files = {}
        for p in paths:
            fid = uuid.uuid4().hex[:12]
            files[fid] = {"id": fid, "fileName": os.path.basename(p), "size": os.path.getsize(p),
                          "fileType": mimetypes.guess_type(p)[0] or "application/octet-stream"}
        t_set(rec, state="waiting")
        c = new_conn(900)  # the other side may wait for a human to accept
        c.request("POST", "/api/localsend/v2/prepare-upload",
                  json.dumps({"info": info(), "files": files}), {"Content-Type": "application/json"})
        r = c.getresponse()
        body = r.read()
        c.close()
        if rec.get("cancel"):
            t_set(rec, state="canceled")
            return
        if r.status == 204:
            t_set(rec, state="done", done=rec["total"])
            return
        if r.status == 403:
            t_set(rec, state="declined")
            return
        if r.status == 409:
            t_set(rec, state="busy")
            return
        if r.status != 200:
            raise ConnectionError(f"El dispositivo respondió {r.status}")
        resp = json.loads(body)
        sid, tokens = resp["sessionId"], resp["files"]
        t_set(rec, state="sending")
        for p, (fid, f) in zip(paths, files.items()):
            if fid not in tokens:
                continue
            c = new_conn(120)
            c.putrequest("POST", f"/api/localsend/v2/upload?sessionId={sid}&fileId={fid}&token={tokens[fid]}")
            c.putheader("Content-Type", f["fileType"])
            c.putheader("Content-Length", str(f["size"]))
            c.endheaders()
            with open(p, "rb") as fh:
                while True:
                    if rec.get("cancel"):
                        c.close()
                        c2 = new_conn(10)
                        c2.request("POST", f"/api/localsend/v2/cancel?sessionId={sid}")
                        c2.getresponse().read()
                        t_set(rec, state="canceled")
                        return
                    chunk = fh.read(1 << 18)
                    if not chunk:
                        break
                    c.send(chunk)
                    rec["done"] += len(chunk)
            r = c.getresponse()
            r.read()
            c.close()
            if r.status != 200:
                raise ConnectionError(f"Fallo al enviar {f['fileName']} ({r.status})")
        t_set(rec, state="done", done=rec["total"])
        log(f"sent {len(paths)} file(s) to {peer.get('alias')}")
    except Exception as e:
        log("send failed:", repr(e))
        t_set(rec, state="error", error=str(e)[:140])


# ------------------------------------------------------------ files / views
def device_view(p, now):
    fp = p["fp"]
    return {"fp": fp, "alias": p.get("alias"), "model": p.get("model", ""), "type": p.get("type", ""),
            "ip": p.get("ip"), "port": p.get("port"), "seen": p.get("seen", 0),
            "online": fp in PEERS and now - PEERS[fp]["seen"] < ONLINE_FOR,
            "priority": fp in CFG["priority"], "blocked": fp in CFG["blocked"]}


def devices():
    now = time.time()
    fps = set(CFG["known"]) | set(PEERS) | set(CFG["blocked"]) | set(CFG["priority"])
    out = []
    for fp in fps:
        p = peer_by_fp(fp)
        if p:
            out.append(device_view(p, now))
        else:
            out.append({"fp": fp, "alias": "Dispositivo desconocido", "model": "", "type": "", "ip": "", "port": 0,
                        "seen": 0, "online": False, "priority": fp in CFG["priority"], "blocked": fp in CFG["blocked"]})
    out.sort(key=lambda d: (not d["priority"], not d["online"], -(d["seen"] or 0)))
    return out


def list_files():
    hist = {r["path"]: r for r in hist_load()}
    base = dest()
    keep_days = CFG["retention_days"]
    now = time.time()
    out = []
    for root, dirs, files in os.walk(base):
        dirs[:] = [d for d in dirs if not d.startswith(".")]
        for name in files:
            if name.startswith(".") or name.endswith(".part"):
                continue
            p = os.path.join(root, name)
            try:
                st = os.stat(p)
            except OSError:
                continue
            h = hist.get(p, {})
            out.append({"path": p, "name": name, "rel": os.path.relpath(p, base), "size": st.st_size, "ts": st.st_mtime,
                        "kind": kind_of(name), "alias": h.get("alias", ""), "fp": h.get("fp", ""),
                        "days_left": None if not keep_days else max(0, int(keep_days - (now - st.st_mtime) / 86400))})
    out.sort(key=lambda f: -f["ts"])
    return out


def inside_dest(path):
    return os.path.realpath(path).startswith(os.path.realpath(dest()) + os.sep)


def thumb_for(path):
    if not inside_dest(path):
        return None
    path = os.path.realpath(path)
    k = kind_of(path)
    if k not in ("image", "video"):
        return None
    st = os.stat(path)
    key = hashlib.sha1(f"{path}{st.st_mtime_ns}{st.st_size}".encode()).hexdigest()
    os.makedirs(THUMBS, exist_ok=True)
    out = f"{THUMBS}/{key}.jpg"
    if not os.path.exists(out):
        if k == "image":
            cmd = ["magick", f"{path}[0]", "-auto-orient", "-thumbnail", "256x256^", "-gravity", "center",
                   "-extent", "256x256", "-quality", "82", out]
        else:
            cmd = ["ffmpeg", "-y", "-loglevel", "error", "-ss", "1", "-i", path, "-frames:v", "1",
                   "-vf", "scale=256:256:force_original_aspect_ratio=increase,crop=256:256", out]
        try:
            subprocess.run(cmd, timeout=20, capture_output=True)
        except Exception:
            return None
        if not os.path.exists(out):
            return None
    return out


def open_cmd(path, reveal=False):
    target = os.path.dirname(path) if reveal else path
    exe = shutil.which("ski") if reveal else None
    cmd = [exe, target] if exe else ["xdg-open", target]
    subprocess.Popen(cmd, env=wayland_env(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                     start_new_session=True)


def state():
    now = time.time()
    with T_LOCK:
        tr = [dict(r) for r in sorted(TRANSFERS.values(), key=lambda r: -r["ts"])[:20]]
    with _cfg_lock:
        s = {"self": {"alias": CFG["alias"], "fp": CFG["fp"], "dest": dest(), "port": PORT},
             "receive_from": CFG["receive_from"], "allowed": list(CFG["allowed"]),
             "manual_accept": CFG["manual_accept"], "show_progress": CFG.get("show_progress", True), "enabled": CFG.get("enabled", True), "retention_days": CFG["retention_days"]}
    s["devices"] = devices()
    s["transfers"] = tr
    s["now"] = now
    return s


# ------------------------------------------------------------- control API
class CtlHandler(BaseHTTPRequestHandler):
    """JSON API for the Airdrop app (Unix socket; optional dev TCP with CORS)."""
    protocol_version = "HTTP/1.0"
    cors = False

    def log_message(self, fmt, *args):
        pass

    def send_json(self, code, obj):
        body = json.dumps(obj).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        if self.cors:
            self.send_header("Access-Control-Allow-Origin", "*")
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self):
        self.send_response(204)
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Headers", "content-type")
        self.send_header("Access-Control-Allow-Methods", "GET,POST,OPTIONS")
        self.end_headers()

    def body(self):
        n = int(self.headers.get("Content-Length") or 0)
        return json.loads(self.rfile.read(n) or b"{}") if n else {}

    def do_GET(self):
        u = urlparse(self.path)
        q = parse_qs(u.query)
        try:
            if u.path == "/api/state":
                return self.send_json(200, state())
            if u.path == "/api/shortcut":
                return self.send_json(200, shortcut_info())
            if u.path == "/api/files":
                return self.send_json(200, {"files": list_files()})
            if u.path == "/api/outbox":
                return self.send_json(200, {"dir": OUTBOX, "files": outbox_list()})
            if u.path == "/api/thumb":
                p = thumb_for(q.get("path", [""])[0])
                if not p:
                    return self.send_json(404, {"error": "no thumb"})
                data = base64.b64encode(open(p, "rb").read()).decode()
                return self.send_json(200, {"data": "data:image/jpeg;base64," + data})
        except Exception as e:
            log("ctl error:", repr(e))
            return self.send_json(500, {"error": str(e)})
        self.send_json(404, {"error": "not found"})

    def do_POST(self):
        u = urlparse(self.path)
        try:
            b = self.body()
            fn = ROUTES.get(u.path)
            if not fn:
                return self.send_json(404, {"error": "not found"})
            return self.send_json(200, fn(b) or {"ok": True})
        except ValueError as e:
            return self.send_json(400, {"error": str(e)})
        except Exception as e:
            log("ctl error:", repr(e))
            return self.send_json(500, {"error": str(e)})


class DevCtl(CtlHandler):
    cors = True


class UnixCtl(socketserver.ThreadingMixIn, socketserver.UnixStreamServer):
    daemon_threads = True

    def get_request(self):
        req, _ = super().get_request()
        return req, ("unix", 0)


def r_send(b):
    paths = [p for p in b.get("paths", []) if os.path.isfile(p)]
    if not paths:
        raise ValueError("No hay archivos para enviar")
    fp = b.get("fp", "")
    peer = peer_by_fp(fp)
    if not peer or not peer.get("ip"):
        raise ValueError("Dispositivo no encontrado")
    metas = [{"name": os.path.basename(p), "size": os.path.getsize(p)} for p in paths]
    rec = t_new("out", peer.get("alias", ""), fp, metas)
    threading.Thread(target=send_job, args=(rec, peer, paths), daemon=True).start()
    return {"id": rec["id"]}


def r_cancel(b):
    with T_LOCK:
        rec = TRANSFERS.get(b.get("id"))
    if rec:
        rec["cancel"] = True
        if rec["dir"] == "in":
            with S_LOCK:
                for sid, s in list(SESSIONS.items()):
                    if s["t"] is rec:
                        SESSIONS.pop(sid, None)
                        GATE.release(sid)
            t_set(rec, state="canceled")
    return {}


def r_device(b):
    fp, act = b.get("fp"), b.get("action")
    if not fp:
        raise ValueError("fp requerido")
    with _cfg_lock:
        if act == "priority" and fp not in CFG["priority"]:
            CFG["priority"].append(fp)
            if fp in CFG["blocked"]:
                CFG["blocked"].remove(fp)
        elif act == "unpriority" and fp in CFG["priority"]:
            CFG["priority"].remove(fp)
        elif act == "block" and fp not in CFG["blocked"]:
            CFG["blocked"].append(fp)
            if fp in CFG["priority"]:
                CFG["priority"].remove(fp)
        elif act == "unblock" and fp in CFG["blocked"]:
            CFG["blocked"].remove(fp)
        elif act == "allow" and fp not in CFG["allowed"]:
            CFG["allowed"].append(fp)
        elif act == "disallow" and fp in CFG["allowed"]:
            CFG["allowed"].remove(fp)
        elif act == "forget":
            CFG["known"].pop(fp, None)
            for key in ("priority", "blocked", "allowed"):
                if fp in CFG[key]:
                    CFG[key].remove(fp)
            with P_LOCK:
                PEERS.pop(fp, None)
        save_cfg()
    return {}


def r_add(b):
    ip = (b.get("ip") or "").strip()
    port = int(b.get("port") or 53317)
    if not re.fullmatch(r"\d{1,3}(\.\d{1,3}){3}", ip):
        raise ValueError("Dirección IP no válida")
    if not (probe(ip, port) or probe(ip, port, "http")):
        raise ValueError("No encontré un dispositivo LocalSend en esa dirección")
    return {}


def r_scan(b):
    threading.Thread(target=lambda: (announce_all(), scan_lan()), daemon=True).start()
    return {}


def r_settings(b):
    with _cfg_lock:
        if "alias" in b:
            a = str(b["alias"]).strip()[:40]
            if a:
                CFG["alias"] = a
        if b.get("receive_from") in ("everyone", "favorites", "custom", "none"):
            CFG["receive_from"] = b["receive_from"]
        if "manual_accept" in b:
            CFG["manual_accept"] = bool(b["manual_accept"])
        if "enabled" in b:
            CFG["enabled"] = bool(b["enabled"])
        if "show_progress" in b:
            CFG["show_progress"] = bool(b["show_progress"])
        if "retention_days" in b:
            CFG["retention_days"] = max(0, int(b["retention_days"]))
        save_cfg()
    if ("alias" in b or "enabled" in b) and not TEST:
        threading.Thread(target=announce_all, daemon=True).start()
    return {}


def r_shortcut_rotate(b):
    with _cfg_lock:
        CFG["shortcut_token"] = uuid.uuid4().hex
        save_cfg()
    return shortcut_info()


def r_decision(b):
    d = DECISIONS.get(b.get("id"))
    if not d:
        raise ValueError("Esa solicitud ya no está activa")
    d["accept"] = bool(b.get("accept"))
    d["ev"].set()
    return {}


def r_files(b):
    act, paths = b.get("action"), [p for p in b.get("paths", []) if inside_dest(p)]
    if not paths:
        raise ValueError("Sin archivos")
    if act == "open":
        open_cmd(paths[0])
    elif act == "reveal":
        open_cmd(paths[0], reveal=True)
    elif act == "copy":
        from urllib.parse import quote
        uris = "".join("file://" + quote(os.path.realpath(p)) + "\r\n" for p in paths)
        subprocess.run(["wl-copy", "--type", "text/uri-list"], input=uris.encode(), env=wayland_env(), timeout=5)
    elif act == "trash":
        for p in paths:
            subprocess.run(["gio", "trash", "--", p], capture_output=True, timeout=30)
    elif act == "move":
        target = b.get("dest") or ""
        if not os.path.isdir(target):
            raise ValueError("Carpeta de destino no válida")
        mapping = {}
        for p in paths:
            new = unique_path(os.path.basename(p), target)
            shutil.move(p, new)
            mapping[p] = new
        hist_remap(mapping)
    else:
        raise ValueError("Acción desconocida")
    return {}


ROUTES = {"/api/send": r_send, "/api/cancel": r_cancel, "/api/device": r_device, "/api/device/add": r_add,
          "/api/scan": r_scan, "/api/decision": r_decision, "/api/shortcut/rotate": r_shortcut_rotate, "/api/settings": r_settings, "/api/files/action": r_files,
          "/api/outbox/add": r_outbox_add}


# ------------------------------------------------------------------ cleanup
ACTIVE_STATES = ("queued", "pending", "waiting", "receiving", "sending")


def liveness_loop():
    """A phone that is switched off (or whose LocalSend is closed) sends no goodbye, so "seen < ONLINE_FOR" kept it nearby for
    up to 3 minutes. Probe the devices that count as nearby every 8 s; two misses in a row (and no transfer with it) = gone."""
    fails = {}
    while True:
        time.sleep(8)
        now = time.time()
        with P_LOCK:
            peers = list(PEERS.items())
        busy = {t.get("fp") for t in list(TRANSFERS.values()) if t.get("state") in ACTIVE_STATES}
        for fp, p in peers:
            if now - p.get("seen", 0) >= ONLINE_FOR or fp in busy:
                fails.pop(fp, None)
                continue
            if probe(p["ip"], p.get("port") or 53317, p.get("protocol") or "https"):
                fails.pop(fp, None)
                continue
            fails[fp] = fails.get(fp, 0) + 1
            if fails[fp] >= 2:
                fails.pop(fp, None)
                with P_LOCK:
                    if fp in PEERS and PEERS[fp] is p:
                        PEERS[fp]["seen"] = 0
                log("device gone:", p.get("alias"), p.get("ip"))


def cleanup_loop():
    """Trash files older than retention_days. Files moved out of the folder are untouched."""
    while True:
        days = CFG["retention_days"]
        if days:
            cutoff = time.time() - days * 86400
            base = dest()
            for root, dirs, files in os.walk(base, topdown=False):
                dirs[:] = [d for d in dirs if not d.startswith(".")]
                for name in files:
                    p = os.path.join(root, name)
                    if name.startswith(".") or "/." in p[len(base):]:
                        continue
                    try:
                        if os.path.getmtime(p) < cutoff:
                            subprocess.run(["gio", "trash", "--", p], capture_output=True, timeout=30)
                            log("trashed old file:", p)
                    except OSError:
                        pass
                if root != base and not os.path.basename(root).startswith("."):
                    try:
                        os.rmdir(root)
                    except OSError:
                        pass
        time.sleep(3600)


def serve_ctl():
    try:
        os.unlink(SOCK)
    except FileNotFoundError:
        pass
    old = os.umask(0o077)
    srv = UnixCtl(SOCK, CtlHandler)
    os.umask(old)
    os.chmod(SOCK, 0o600)
    threading.Thread(target=srv.serve_forever, daemon=True).start()
    dev = os.environ.get("LS_DEV_API")
    if dev:
        d = ThreadingHTTPServer(("127.0.0.1", int(dev)), DevCtl)
        d.daemon_threads = True
        threading.Thread(target=d.serve_forever, daemon=True).start()


def main():
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    ctx.load_cert_chain(CERT, KEY)
    srv = LSServer(("0.0.0.0", PORT), LSHandler)
    srv.socket = ctx.wrap_socket(srv.socket, server_side=True, do_handshake_on_connect=False)
    serve_ctl()
    sc = ThreadingHTTPServer(("0.0.0.0", SHORTCUT_PORT), ShortcutHandler)
    sc.daemon_threads = True
    threading.Thread(target=sc.serve_forever, daemon=True).start()
    if not TEST:
        threading.Thread(target=discovery, daemon=True).start()
        threading.Thread(target=cleanup_loop, daemon=True).start()
        threading.Thread(target=liveness_loop, daemon=True).start()
    log(f"Airdrop daemon '{CFG['alias']}' on :{PORT} -> {dest()} (fp {CFG['fp'][:12]}), api {SOCK}")
    srv.serve_forever()


if __name__ == "__main__":
    sys.exit(main())
