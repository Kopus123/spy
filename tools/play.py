"""Play the game by hand from the command line (for playtesting agents).

  python tools/play.py start [--keep]   launch the game from the main menu (a fresh game unless --keep), windowed, 1280x720
  python tools/play.py look             screenshot + what's on screen
  python tools/play.py tap X Y          a tap (screen pixels, 1280x720)
  python tools/play.py hold X Y SECS    press and hold
  python tools/play.py drag X1 Y1 X2 Y2 [X3 Y3 ...]   a finger dragged through the points
  python tools/play.py zoom in|out [TIMES] [X Y]       zoom the map (like a pinch)
  python tools/play.py wait SECS [SPEED]               let time pass (SPEED 1-20, like the game's speed button)
  python tools/play.py stop

Every command prints the screenshot's path, then each button and text on screen: [B] for buttons (tap at x,y), [T] for text.
"""
import json, os, pathlib, shutil, subprocess, sys, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
SPY = ROOT / "spy"
AG = ROOT / "build" / "agent"
GODOT = pathlib.Path.home() / "Downloads/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64_console.exe"
USER = pathlib.Path(os.environ.get("APPDATA", "")) / "Godot/app_userdata/Spy box"


def send(cmd, timeout=120):
    AG.mkdir(parents=True, exist_ok=True)
    last = 0
    try: last = json.loads((AG / "res.json").read_text(encoding="utf-8")).get("id", 0)
    except Exception: pass
    cmd["id"] = int(time.time() * 1000) % 1000000000
    if cmd["id"] == last: cmd["id"] += 1
    tmp = AG / "cmd.tmp"; tmp.write_text(json.dumps(cmd), encoding="utf-8"); os.replace(tmp, AG / "cmd.json")
    end = time.time() + timeout
    while time.time() < end:
        try:
            r = json.loads((AG / "res.json").read_text(encoding="utf-8"))
            if r.get("id") == cmd["id"]: return r
        except Exception: pass
        time.sleep(0.1)
    print("no answer from the game (is it running? python tools/play.py start)"); sys.exit(1)


def show(r):
    if r.get("note"): print("NOTE:", r["note"])
    print("screenshot:", r.get("shot"), "  scene:", r.get("scene"))
    for e in r.get("screen", []):
        print("[%s] (%d,%d %dx%d) %s" % ("B" if e["kind"] == "button" else "T", e["x"], e["y"], e["w"], e["h"], e["text"]))


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    a = sys.argv[1:]
    if not a: print(__doc__); return
    op = a[0]
    if op == "start":
        if "--keep" not in a:
            for f in ["hwaseong_save.json"]:
                p = USER / f
                if p.exists(): shutil.copy(p, AG.parent / ("agent_backup_" + f)) if AG.parent.exists() else None; p.unlink()
        AG.mkdir(parents=True, exist_ok=True)
        for f in AG.glob("*"): f.unlink()
        log = open(AG.parent / "agent_game.log", "w", encoding="utf-8")
        subprocess.Popen([str(GODOT), "--path", str(SPY), "--resolution", "1280x720", "--", "--agent"], stdout=log, stderr=subprocess.STDOUT)
        time.sleep(6)
        show(send({"op": "look"}, timeout=90)); return
    if op == "look": r = send({"op": "look"})
    elif op == "tap": r = send({"op": "tap", "x": float(a[1]), "y": float(a[2])})
    elif op == "hold": r = send({"op": "hold", "x": float(a[1]), "y": float(a[2]), "secs": float(a[3]) if len(a) > 3 else 1.0})
    elif op == "drag":
        n = [float(v) for v in a[1:]]; r = send({"op": "drag", "pts": [[n[i], n[i + 1]] for i in range(0, len(n) - 1, 2)]})
    elif op == "zoom":
        r = send({"op": "wheel", "dir": a[1], "times": int(a[2]) if len(a) > 2 else 3, "x": float(a[3]) if len(a) > 4 else 640, "y": float(a[4]) if len(a) > 4 else 360})
    elif op == "wait":
        secs = float(a[1]); r = send({"op": "wait", "secs": secs, "speed": float(a[2]) if len(a) > 2 else 1.0}, timeout=secs + 60)
    elif op == "stop":
        try: send({"op": "quit"}, timeout=10)
        except SystemExit: pass
        print("stopped"); return
    else: print(__doc__); return
    show(r)


if __name__ == "__main__":
    main()
