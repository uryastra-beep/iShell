#!/usr/bin/env python3
"""Tiny fake localsend-airdrop daemon for offscreen screenshots: python3 tests/airdrop_mock.py /tmp/x.sock [n_devices]"""
import json, os, socketserver, sys, http.server
SOCK = sys.argv[1]; N = int(sys.argv[2]) if len(sys.argv) > 2 else 5
ALL = [("Alfonso Lipshutz", "iPhone", "mobile"), ("Mira Korsgaard", "iPhone", "mobile"), ("Helin Kıl", "iPhone", "mobile"),
       ("Neslihan Emir", "MacBook Pro", "desktop"), ("Ulaş Kavuncuoğlu", "iPhone", "mobile"), ("Santi", "Galaxy S23", "mobile"), ("Nice Lemon", "", "web")]
devs = [dict(fp="fp%s%d" % (os.environ.get("FPX", ""), i), alias=a, model=m, type=t, online=True, blocked=(i == 6), priority=(i == 0), ip="192.168.1.%d" % (20 + i), seen=0) for i, (a, m, t) in enumerate(ALL[:N])]
STATE = dict(devices=devs, transfers=[], receive_from="everyone", settings={}, self=dict(alias="Ury", port=53317, dest="/home/x", fp="selffp"), allow=[], retention_days=30)
import time
T0 = time.time()
class H(http.server.BaseHTTPRequestHandler):
    def _send(self, o):
        b = json.dumps(o).encode(); self.send_response(200); self.send_header("content-type", "application/json"); self.send_header("content-length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        if os.environ.get("FLAP"):   # first device leaves between 3 s and 6 s
            STATE["devices"][0]["online"] = not (3 < time.time() - T0 < 6)
        sp = float(os.environ.get("INSPEED", "0"))
        if sp:   # fake incoming transfer from device 1 starting 2 s after boot
            el = max(0, time.time() - T0 - 2); total = 20e6; d = min(total, el * sp)
            STATE["transfers"] = [dict(id="tin", dir="in", fp="fp1", alias="Mira Korsgaard", state="receiving" if d < total else "done", done=d, total=total,
                                       end=0 if d < total else time.time(), files=[dict(name="informe.pdf", size=1), dict(name="foto.png", size=1)])] if el > 0 else []
        self._send({"files": []} if "files" in self.path else STATE)
    def do_POST(self):
        self.rfile.read(int(self.headers.get("content-length", 0) or 0)); self._send({})
    def log_message(self, *a): pass
class S(socketserver.UnixStreamServer):
    def get_request(self):
        r, _ = super().get_request(); return r, ("local", 0)
if os.path.exists(SOCK): os.unlink(SOCK)
S(SOCK, H).serve_forever()
