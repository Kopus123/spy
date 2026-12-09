"""Cuts the dialog fonts down to the characters the game uses (keeps the app small).

The full fonts (OFL, from github.com/google/fonts) live in fonts_full/ at the repo root, not in git:
  SongMyung-Regular.ttf, GowunBatang-Regular.ttf, GowunBatang-Bold.ttf
Run this after adding Korean text anywhere (a missing character shows in a plainer fallback font):

  python tools/subset_fonts.py
"""
import pathlib, sys
from fontTools import subset

ROOT = pathlib.Path(__file__).resolve().parent.parent
FULL = ROOT / "fonts_full"
OUT = ROOT / "spy" / "fonts"
chars = set(chr(c) for c in range(0x20, 0x7F)) | set("·…—–“”‘’→←↑↓✓✕▶▭◯−×")
for p in list((ROOT / "spy").glob("*.gd")) + list((ROOT / "spy" / "data").glob("*.json")):
    chars |= set(p.read_text(encoding="utf-8"))
chars = {c for c in chars if c.isprintable() and c not in "\r\n\t"}
for name in ["SongMyung-Regular.ttf", "GowunBatang-Regular.ttf", "GowunBatang-Bold.ttf"]:
    src = FULL / name
    if not src.exists(): print("missing", src, "(download it from github.com/google/fonts, ofl/)"); sys.exit(1)
    opts = subset.Options(); opts.layout_features = ["*"]; opts.name_IDs = ["*"]; opts.notdef_outline = True
    f = subset.load_font(str(src), opts); s = subset.Subsetter(opts); s.populate(text="".join(sorted(chars))); s.subset(f)
    subset.save_font(f, str(OUT / name), opts)
    print("%-26s %7d KB" % (name, (OUT / name).stat().st_size // 1024))
print(len(chars), "characters")
