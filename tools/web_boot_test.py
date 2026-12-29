#!/usr/bin/env python3
"""Boots the exported web build in headless Firefox and saves frames from a bot-played match.

    python3 tools/web_boot_test.py [OUT_DIR] [RECIPE]      (after exporting to build/web)

Serves build/web on localhost, opens it with `--autotest` (a bot plays, no input needed) in a
throwaway Firefox profile, and prints the browser console plus the frame rate. Frames are saved as
OUT_DIR/web_<seconds>.png. With RECIPE it opens the page as a player would with `?sandbox=RECIPE`, without any
arguments, and also expects the game to report that recipe. Exit code 1 if the engine did not start or printed an error.
"""
import base64, functools, http.server, os, shutil, subprocess, sys, tempfile, threading, time

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../build/web")
OUT = sys.argv[1] if len(sys.argv) > 1 else tempfile.mkdtemp(prefix="webtest-")
RECIPE = sys.argv[2] if len(sys.argv) > 2 else ""
PAGE = "/index.html?sandbox=" + RECIPE if RECIPE else "/auto.html"
PORT, SNAPS, HOLD = 8765, (20, 35), 42
LOG = []
WRAP = b"""<!doctype html><body style="margin:0;background:#000">
<iframe id=f src="@PAGE@" style="border:0;width:1280px;height:720px"></iframe><script>
const f=document.getElementById('f'),log=m=>fetch('/log',{method:'POST',body:String(m)});
setInterval(()=>{try{const w=f.contentWindow;if(w.__h)return;w.__h=1;
 w.addEventListener('error',e=>log('ERR '+e.message));w.addEventListener('unhandledrejection',e=>log('REJ '+e.reason));
 for(const k of['error','warn','log']){const o=w.console[k];w.console[k]=(...a)=>{log(k+' '+a.join(' '));o.apply(w.console,a)}}}catch(e){}},5);
let fr=0,t0=0;const count=()=>{fr++;f.contentWindow.requestAnimationFrame(count)};
setTimeout(()=>{fr=0;t0=performance.now();count()},12000);
const snap=(n,tries)=>f.contentWindow.requestAnimationFrame(()=>{const c=f.contentWindow.document.querySelector('canvas');
 const d=c.toDataURL('image/png');if(d.length<20000&&tries>0)return snap(n,tries-1);fetch('/snap/'+n,{method:'POST',body:d})});
for(const t of [%s])setTimeout(()=>{log('fps '+(fr*1000/(performance.now()-t0)).toFixed(1));snap(t,30)},t*1000);
</script><img src="/slow.png" width=1 height=1></body>""" % ",".join(map(str, SNAPS)).encode()
WRAP = WRAP.replace(b"@PAGE@", PAGE.encode())


class Handler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def _send(self, body, kind="text/html"):
        self.send_response(200)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"])).decode(errors="replace")
        if self.path.startswith("/snap/") and "," in body:
            open(os.path.join(OUT, "web_%s.png" % self.path[6:]), "wb").write(base64.b64decode(body.split(",", 1)[1]))
        elif self.path == "/log":
            LOG.append(body[:500])
        self.send_response(204)
        self.end_headers()

    def do_GET(self):
        if self.path.startswith("/wrap"):
            self._send(WRAP)
        elif self.path.startswith("/slow.png"):  # holds the page's load event so Firefox stays open
            time.sleep(HOLD)
            self.send_response(404)
            self.end_headers()
        elif self.path.startswith("/auto.html"):
            self._send(open(os.path.join(ROOT, "index.html"), "rb").read().replace(b'"args":[]', b'"args":["--","--autotest"]'))
        else:
            super().do_GET()


os.makedirs(OUT, exist_ok=True)
server = http.server.ThreadingHTTPServer(("127.0.0.1", PORT), functools.partial(Handler, directory=ROOT))
threading.Thread(target=server.serve_forever, daemon=True).start()
profile = tempfile.mkdtemp(prefix="webtest-profile-")
try:
    subprocess.run(["firefox", "--headless", "--no-remote", "--profile", profile, "--window-size=1280,720",
                    "--screenshot", os.path.join(profile, "page.png"), "http://127.0.0.1:%d/wrap" % PORT],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=HOLD + 60)
finally:
    server.shutdown()
    shutil.rmtree(profile, ignore_errors=True)
print("\n".join(LOG))
print("frames saved in", OUT)
started = any("Godot Engine" in l for l in LOG)
if RECIPE and not any("Sandbox: " in l and "(%s)" % RECIPE in l for l in LOG):
    started = False
    print("the recipe did not open")
errors = [l for l in LOG if l.startswith(("ERR", "REJ", "error"))]
sys.exit(0 if started and not errors else 1)
