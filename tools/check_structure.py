"""Checks that the code keeps the shape CLAUDE.md describes, so it can't slide back without anyone noticing.

    python tools/check_structure.py        (spy.py test runs it first, every time)

Rules (each break is printed as FAIL file:line, and the tests stop):
  1. Shared code (core/, gui/) doesn't name a mission or a minigame. The known ones, waiting for their own fix
     (the menu that lists the missions, the data registry, the pause menu's restart), are in KNOWN below: a new one fails.
  2. A mission doesn't name another mission.
  3. Inside the Fortress, only the site (hwaseong.gd) and its tests touch the site: no system uses `site.`.
  4. Inside the Fortress, no system calls another system's private function (`x._name`) or writes its variables
     (`x.name = ...`). The site may hand systems what they need when it sets them up; tests (and bench.gd, which measures, and debug_tools.gd, the shortcuts) may look anywhere.
It also prints a NOTE for any script past 800 lines (CLAUDE.md: past ~800 a file needs a reason).
"""
import re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SPY = ROOT / "spy"
FORTRESS = SPY / "missions" / "fortress"
SITE = {"hwaseong.gd"}                                   # the Fortress's site: it sets the systems up and wires them
TESTS = {"hwaseong_test.gd", "bench.gd", "debug_tools.gd"}   # (the tests, the bench that measures the site on the phone, and the debug panel: they may look anywhere)
SYSTEMS = ["treasury", "stores", "ground", "view", "notes", "crew", "groundworks", "construction", "plan", "order_talk", "work", "con", "look", "box"]   # the names the Fortress's scripts use for each other
KNOWN = {   # shared code naming a mission today: (file, what it names). Each is a later fix (README: "Later phases")
    ("core/lines.gd", "missions/gala"), ("core/lines.gd", "missions/fortress"), ("core/lines.gd", "minigames/"),
    ("gui/menu.gd", "missions/gala"), ("gui/menu.gd", "missions/fortress"), ("gui/menu.gd", "minigames/"),
    ("gui/pause_menu.gd", "missions/gala"),
}


def code(line):   # the line without its comment (a # inside a string is left alone)
    out, q = "", None
    for ch in line:
        if q:
            out += ch
            if ch == q: q = None
        elif ch in "\"'": q = ch; out += ch
        elif ch == "#": break
        else: out += ch
    return out


def scripts(folder):
    return sorted(p for p in folder.rglob("*.gd") if ".godot" not in p.parts)


def main():
    fails, notes = [], []
    rel = lambda p: p.relative_to(SPY).as_posix()
    for p in scripts(SPY / "core") + scripts(SPY / "gui"):   # 1
        for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
            for m in re.finditer(r"(missions/[a-z_]+|minigames/)", code(line)):
                if (rel(p), m.group(1)) not in KNOWN: fails.append("%s:%d shared code names %s" % (rel(p), n, m.group(1)))
    missions = [d for d in (SPY / "missions").iterdir() if d.is_dir()]
    for d in missions:   # 2
        others = [o.name for o in missions if o != d]
        for p in scripts(d):
            for n, line in enumerate(p.read_text(encoding="utf-8").splitlines(), 1):
                for o in others:
                    if "missions/%s/" % o in code(line): fails.append("%s:%d the %s mission names the %s mission" % (rel(p), n, d.name, o))
    private = re.compile(r"(?<![\w.])(%s)\._[a-z]\w*" % "|".join(SYSTEMS))
    write = re.compile(r"(?<![\w.])(%s)\.([a-z]\w*)\s*(=|\+=|-=)(?!=)" % "|".join(SYSTEMS))
    for p in scripts(FORTRESS):   # 3, 4
        if p.name in TESTS or p.name == "court.gd": continue   # (the council is a scene of its own, not a site system)
        text = p.read_text(encoding="utf-8")
        own = set(re.findall(r"(?m)^\s*(\w+) = \w+\.new\(\)", text))   # (what it makes itself is its own: its panel, its child view)
        for n, line in enumerate(text.splitlines(), 1):
            c = code(line)
            if p.name not in SITE and re.search(r"(?<![\w.])site\.(?!json)", c): fails.append("%s:%d a system reaches into the site: %s" % (rel(p), n, c.strip()[:90]))
            for m in private.finditer(c): fails.append("%s:%d calls another system's private %s" % (rel(p), n, m.group(0)))
            if p.name in SITE: continue
            for m in write.finditer(c):
                if m.group(1) in own: continue
                fails.append("%s:%d writes another system's %s" % (rel(p), n, m.group(0).rstrip("=+- ")))
    for p in scripts(SPY / "missions") + scripts(SPY / "core") + scripts(SPY / "gui") + scripts(SPY / "minigames"):
        n = len(p.read_text(encoding="utf-8").splitlines())
        if n > 800 and "test" not in p.name and p.name != "gala.gd": notes.append("NOTE %s is %d lines (past ~800 a file needs a reason)" % (rel(p), n))
    for f in fails: print("FAIL  structure: " + f)
    for t in notes: print(t)
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
