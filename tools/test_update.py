"""On Windows or Linux: lets the old test version update itself to the new one, and checks that the new one opens and closes.

Usage: python tools/test_update.py OLD.zip NEW.zip PORT. Linux needs python-xlib, and a screen such as xvfb-run.
"""
import functools, hashlib, http.server, json, os, pathlib, re, shutil, subprocess, sys, tempfile, threading, time, zipfile

old, new, port = pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]), int(sys.argv[3])
windows = os.name == "nt"
here = pathlib.Path(__file__).resolve().parent.parent
version = re.search(r'^config/version="(.*)"', (here / "project.godot").read_text(encoding="utf-8"), re.M)[1]
data = (pathlib.Path(os.environ["APPDATA"]) / "Godot" if windows else pathlib.Path.home() / ".local/share/godot") / "app_userdata/Bridge Scorer"
name = "Bridge Scorer.exe" if windows else "Bridge Scorer"
if (data / "data").exists():
    sys.exit("Bridge Scorer has data here, so this test won't touch it.")

if not windows:
    # Godot only looks these names up when it starts, and with no desktop running nothing else has made them.
    from Xlib import X, display, protocol
    d = display.Display()
    d.intern_atom("WM_PROTOCOLS"), d.intern_atom("WM_DELETE_WINDOW")
    d.sync()

web = pathlib.Path(tempfile.mkdtemp())
# Not in the temporary folder, where the app takes itself for one opened inside a zip. The name has awkward characters on purpose.
home = pathlib.Path.home() / "Bridge Scorer's test é"
shutil.rmtree(home, ignore_errors=True)
home.mkdir()
app = home / name
asset = "Bridge-Scorer-Windows.zip" if windows else "Bridge-Scorer-Linux.zip"
url = f"test/app/releases/download/v{version}"
(web / url).mkdir(parents=True)
shutil.copy(new, web / url / asset)
(web / "repos/test/app/releases").mkdir(parents=True)
(web / "repos/test/app/releases/latest").write_text(json.dumps({"tag_name": f"v{version}", "body": "Test", "assets": [{
    "name": asset, "size": new.stat().st_size, "digest": "sha256:" + hashlib.sha256(new.read_bytes()).hexdigest(),
    "browser_download_url": f"http://127.0.0.1:{port}/{url}/{asset}"}]}))
server = http.server.ThreadingHTTPServer(("127.0.0.1", port), functools.partial(http.server.SimpleHTTPRequestHandler, directory=web))
threading.Thread(target=server.serve_forever, daemon=True).start()


def unpack(zip, to):
    with zipfile.ZipFile(zip) as z:
        z.extract(name, to)
    os.chmod(to / name, 0o755)


def running():
    if windows:
        out = subprocess.run(["powershell", "-NoProfile", "-Command", "(Get-Process 'Bridge Scorer' -ErrorAction SilentlyContinue).Id"], capture_output=True, text=True).stdout
    else:
        out = subprocess.run(["pgrep", "-f", "^" + str(app)], capture_output=True, text=True).stdout
    return [int(x) for x in out.split()]


def stop():
    for pid in running():
        subprocess.run(["taskkill", "/F", "/PID", str(pid)] if windows else ["kill", "-9", str(pid)])


def close(pid):
    """The same as the window's close button."""
    if windows:
        subprocess.run(["taskkill", "/PID", str(pid)], check=True)  # /F would stop it at once instead
        return
    window = next(w for w in d.screen().root.query_tree().children if w.get_wm_name() == "Bridge Scorer")
    window.send_event(protocol.event.ClientMessage(window=window, client_type=d.intern_atom("WM_PROTOCOLS"),
        data=(32, [d.intern_atom("WM_DELETE_WINDOW"), X.CurrentTime, 0, 0, 0])))
    d.sync()


def fail(why):
    print(why)
    for f in [data / "update-problem.txt", data / "logs/godot.log"]:
        if f.exists():
            print(f"--- {f.name}\n{f.read_text(encoding='utf-8', errors='replace')}")
    print([x.name for x in home.iterdir()])
    stop()
    sys.exit(1)


want = hashlib.sha256(zipfile.ZipFile(new).read(name)).digest()
unpack(old, home)
subprocess.Popen([app], cwd=home).wait(60)
until = time.time() + 60
while hashlib.sha256(app.read_bytes()).digest() != want or not running():
    if time.time() > until:
        fail("It did not update, or did not open again.")
    time.sleep(1)
time.sleep(8)  # long enough to see that it stays open and clears up
pids = running()
if len(pids) != 1:
    fail(f"It should be open once, but it is open {len(pids)} times.")
if [x.name for x in home.iterdir()] != [name] or (data / "updates").exists():
    fail("The old version was not cleared away.")
if not windows and not os.access(app, os.X_OK):
    fail("The new version can't be run.")
print(f"Updated to {version}, and it opened.")
if len(sys.argv) > 4:
    from PIL import ImageGrab
    ImageGrab.grab().save(sys.argv[4])
stop()
time.sleep(1)
p = subprocess.Popen([app], cwd=home)
time.sleep(8)
if p.poll() is not None:
    fail(f"It closed by itself with {p.returncode}.")
close(p.pid)
try:
    code = p.wait(20)
except subprocess.TimeoutExpired:
    fail("It did not close.")
if code != 0:
    fail(f"It crashed while closing, with {code}.")
print("It closed.")
shutil.rmtree(home)
shutil.rmtree(web, ignore_errors=True)
