"""Cuts the dialog fonts down to the characters the game uses (keeps the app small).

The full fonts (OFL, from github.com/google/fonts) live in fonts_full/ at the repo root, not in git:
  SongMyung-Regular.ttf, GowunBatang-Regular.ttf, GowunBatang-Bold.ttf
ship runs this itself. It only cuts new fonts when the game's characters changed (new Korean text);
then Godot's imported copies are deleted so the export re-imports them. Otherwise nothing is touched,
so nothing gets re-imported (that re-import is the slow part of an export).

  python tools/subset_fonts.py           cut the fonts if the characters changed
  python tools/subset_fonts.py --force   cut them anyway
"""
import pathlib, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
FULL = ROOT / "fonts_full"
OUT = ROOT / "spy" / "fonts"
STAMP = OUT / "chars.txt"   # the characters the fonts were last cut for
NAMES = ["SongMyung-Regular.ttf", "GowunBatang-Regular.ttf", "GowunBatang-Bold.ttf"]


def game_chars():
    chars = set(chr(c) for c in range(0x20, 0x7F)) | set("·…—–“”‘’→←↑↓✓✕▶▭◯−×")
    for p in [p for p in (ROOT / "spy").rglob("*") if p.suffix in (".gd", ".json") and ".godot" not in p.parts]:
        chars |= set(p.read_text(encoding="utf-8"))
    return "".join(sorted(c for c in chars if c.isprintable() and c not in "\r\n\t"))


def cut(force=False):
    """Returns True if the fonts were re-cut (so Godot must re-import them)."""
    text = game_chars()
    have = STAMP.read_text(encoding="utf-8") if STAMP.exists() else ""
    if not force and have and set(text) <= set(have) and all((OUT / n).exists() for n in NAMES):
        print("fonts: no new characters (%d), left as they are" % len(text)); return False
    from fontTools import subset
    text = "".join(sorted(set(text) | set(have)))   # (never drop a character an earlier build had: cheaper than re-importing)
    for name in NAMES:
        src = FULL / name
        if not src.exists(): print("missing", src, "(download it from github.com/google/fonts, ofl/)"); sys.exit(1)
        opts = subset.Options(); opts.layout_features = ["*"]; opts.name_IDs = ["*"]; opts.notdef_outline = True
        f = subset.load_font(str(src), opts); s = subset.Subsetter(opts); s.populate(text=text); s.subset(f)
        subset.save_font(f, str(OUT / name), opts)
        print("%-26s %7d KB" % (name, (OUT / name).stat().st_size // 1024))
    STAMP.write_text(text, encoding="utf-8")
    imported = ROOT / "spy" / ".godot" / "imported"
    for n in NAMES:
        for p in imported.glob(n.replace(".ttf", "") + "*"): p.unlink()
    print("fonts: re-cut for %d characters; Godot will re-import them" % len(text))
    return True


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    cut("--force" in sys.argv)
