"""Reads the user's doc "화성 · Lines to relay" (exported as Markdown) into letters.json and plea.json, the game's copies.

The doc is the one source: the user writes each line's Korean there (who, when, Korean, meaning, new words) and the
checker's facts and test letters sit under it. This turns it into data; never edit letters.json by hand.

    python spy/missions/fortress/lines_from_doc.py [the exported .md files]

The doc has a tab per feature: "Letters to Henry" (## The lines) and "Pleading to the King". Give both tabs' exports
(or one export of all tabs). With no files it takes, from Downloads, the newest .md holding each tab (the doc's
⋯ → Export → Markdown, once on each tab). A line with no facts (a placeholder, or Korean written but facts not added
yet) is said in the game but isn't in any letter.
Each fact is one item under Facts, its parts split by |:
    thin layers | words: dictionary form (as the line says it) = its English, more English; … | topic: earth, soil
      | counts: … | against: … | ask: his open question | choices: the right answer / a wrong one / another
      | if wrong: -2400 · what happened
"Any time: yes" on a line lets a worker bring it up again at any moment (not one about something that has just happened).
It stops on anything it can't read (a missing field, a When that isn't an event, a wrong letter naming no fact), and
lists Korean words with no meaning yet (not in site.json's glosses or the line's New words), words that could never
come back (in no line that's "Any time: yes"), and words only one line uses (you'd learn the line, not the word).
"""
import json, re, sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE / "letters.json"
PLEA = HERE / "plea.json"
PLEA_LINES = ["asks", "granted", "part", "greedy", "wasteful", "too_soon", "angry", "no_work", "enough", "no_amount"]   # (plea.gd's verdicts, and "asks": why you've come)
FIELDS = ["who", "when", "korean", "means", "new words", "any time", "if all right", "facts", "right letters", "wrong letters"]


def unescape(s):
    return re.sub(r"\\([\\`*_{}\[\]()#+\-.!|~>])", r"\1", s).strip()


def money(s, where):   # "+1800 · text" → [1800, "text"]
    m = re.match(r"\s*([+-−]?\s*\$?[\d,]+)\s*·\s*(.+)", s)
    if not m: sys.exit(f"{where}: write it as  +1800 · what happens  (got: {s!r})")
    return [abs(int(re.sub(r"[^\d]", "", m.group(1)))), m.group(2).strip()]


def words_of(ko):   # the words the talk box makes tappable, as its key_of finds them (no punctuation)
    return [re.sub(r"[.,!?\"'“”‘’…·:;()\[\]~]", "", w) for w in ko.split()]


def korean_word(s, ko, where):   # "얇다 (얇게) = thin" → {word, said, en}
    m = re.match(r"\s*(\S+?)\s*(?:\(([^)]+)\))?\s*=\s*(.+)", s)
    if not m: sys.exit(f"{where}: words: write each as  dictionary form (as said) = English, English  (got: {s!r})")
    said = (m.group(2) or m.group(1)).strip()
    if said not in words_of(ko): sys.exit(f"{where}: the line doesn't say {said!r} (it's matched to the word you tap, so write it exactly as it is in the line)")
    return {"word": m.group(1), "said": said, "en": [x.strip() for x in m.group(3).split(",") if x.strip()]}


def read(md):
    lines_part = md.split("\n## The lines", 1)
    if len(lines_part) < 2: sys.exit("No '## The lines' section in the doc.")
    lines_part[1] = re.split(r"\n#+ Pleading to the King\s*\n", lines_part[1], maxsplit=1)[0]
    events = set(re.findall(r"^\|\s*([a-z][a-z\\_]*)\s*\|", md.split("\n## The lines", 1)[0], re.M)) - {"When"}
    events = {e.replace("\\_", "_") for e in events}
    out = []
    for block in re.split(r"\n### ", lines_part[1])[1:]:
        head, *rest = block.split("\n")
        name = unescape(head)
        fields, cur = {}, None
        for raw in rest:
            if not raw.strip(): continue
            if raw.startswith("## "): break
            m = re.match(r"^- \s*(?:\*\*)?([A-Za-z ]+?):(?:\*\*)?\s*(.*)$", raw)
            if m and m.group(1).lower() in FIELDS:
                cur = m.group(1).lower(); fields[cur] = {"text": unescape(m.group(2)), "items": []}
            elif re.match(r"^\s+- ", raw) and cur:
                fields[cur]["items"].append(unescape(re.sub(r"^\s+- ", "", raw)))
        where = f"line '{name}'"
        for f in ["who", "when"]:
            if f not in fields or not fields[f]["text"]: sys.exit(f"{where}: '{f.title()}:' is missing or empty")
        ko = fields.get("korean", {"text": ""})["text"]; means = fields.get("means", {"text": ""})["text"]
        if not means and fields.get("facts", {"items": []})["items"]: sys.exit(f"{where}: facts but no 'Means:'")
        if not fields.get("facts", {"items": []})["items"]:   # a placeholder, or written but its facts not added yet: said, not in any letter
            out.append({"id": name, "who": fields["who"]["text"], "when": fields["when"]["text"], "ko": ko, "means": means, "words": {}, "facts": []})
            if out[-1]["when"] not in events: sys.exit(f"{where}: When: {out[-1]['when']!r} isn't one of the events in the doc's table ({', '.join(sorted(events))})")
            continue
        when = fields["when"]["text"]
        if when not in events: sys.exit(f"{where}: When: {when!r} isn't one of the events in the doc's table ({', '.join(sorted(events))})")
        nw = fields.get("new words", {"text": "", "items": []})
        words = {}
        for item in nw["items"] + [p for p in re.split(r"\s*;\s*", nw["text"]) if p]:
            if "=" not in item: sys.exit(f"{where}: New words: write each as  word = meaning  (got: {item!r})")
            k, v = item.split("=", 1); words[k.strip()] = v.strip()
        facts = []
        for item in fields["facts"]["items"]:
            parts = [p.strip() for p in item.split("|")]
            fact = {"name": parts[0], "words": [], "topic": [], "counts": [], "against": [], "ask": "", "choices": [], "loss": [0, ""]}
            for p in parts[1:]:
                k, _, v = p.partition(":"); k = k.strip().lower()
                if k == "counts": fact["counts"] = [x.strip() for x in v.split(",") if x.strip()]
                elif k == "against": fact["against"] = [x.strip() for x in v.split(",") if x.strip()]
                elif k == "topic": fact["topic"] = [x.strip() for x in v.split(",") if x.strip()]
                elif k == "choices": fact["choices"] = [x.strip() for x in v.split("/") if x.strip()]
                elif k == "words": fact["words"] = [korean_word(x, ko, f"{where}, fact '{parts[0]}'") for x in v.split(";") if x.strip()]
                elif k == "ask": fact["ask"] = v.strip()
                elif k == "if wrong": fact["loss"] = money(v, f"{where}, fact '{parts[0]}', if wrong")
                else: sys.exit(f"{where}, fact '{parts[0]}': unknown part {k!r} (words, topic, counts, against, ask, choices, if wrong)")
            for need in ["words", "topic", "counts", "ask"]:
                if not fact[need]: sys.exit(f"{where}, fact '{parts[0]}': '{need}' is missing")
            if len(fact["choices"]) != 3: sys.exit(f"{where}, fact '{parts[0]}': 'choices' needs three answers split by /, the right one first (got {len(fact['choices'])})")
            if not fact["loss"][1]: sys.exit(f"{where}, fact '{parts[0]}': 'if wrong' is missing")
            facts.append(fact)
        names = {f["name"] for f in facts}
        wrong = []
        for item in fields.get("wrong letters", {"items": []})["items"]:
            letter, arrow, fact = item.rpartition("→")
            if not arrow or fact.strip() not in names: sys.exit(f"{where}: each wrong letter ends with  → the fact it gets wrong  (one of: {', '.join(sorted(names))}); got {item!r}")
            wrong.append([letter.strip(), fact.strip()])
        if "if all right" not in fields: sys.exit(f"{where}: 'If all right:' is missing")
        out.append({"id": name, "who": fields["who"]["text"], "when": when, "any_time": fields.get("any time", {"text": ""})["text"].lower().startswith("yes"), "ko": fields.get("korean", {"text": ""})["text"],
                    "means": fields["means"]["text"], "words": words, "gain": money(fields["if all right"]["text"], f"{where}, if all right"),
                    "facts": facts, "right": fields.get("right letters", {"items": []})["items"], "wrong": wrong})
    if len({l["id"] for l in out}) != len(out): sys.exit("Two lines have the same name after ###.")
    return out


def read_plea(md):   # the King's lines at a plea (each "- key: Korean"), the words that count, new words
    part = re.split(r"\n#+ Pleading to the King\s*\n", "\n" + md, maxsplit=1)
    if len(part) < 2: sys.exit("No 'Pleading to the King' tab in the export.")
    lines, words, gloss = {k: "" for k in PLEA_LINES}, {"reason": [], "polite": []}, {}
    for raw in part[1].split("\n"):
        if raw.startswith("# "): break
        raw = raw.replace("\\_", "_")   # (the export escapes too\_soon)
        m = re.match(r"^\s*- \s*([A-Za-z_ ]+?)\s*(?:\([^)]*\))?\s*:\s*(.*)$", raw)   # "- granted (he gives all you asked): 그의 말"
        if m:
            k = m.group(1).strip().lower().replace(" ", "_"); v = unescape(m.group(2))
            if k in lines: lines[k] = v
            elif k in words: words[k] = [x.strip() for x in re.split(r"[,，]", v) if x.strip()]
            else: sys.exit(f"The plea: unknown '{m.group(1)}:' (lines: {', '.join(PLEA_LINES)}; words: reason, polite)")
        elif re.match(r"^\s*- .+=", raw):
            k, v = unescape(re.sub(r"^\s*- ", "", raw)).split("=", 1); gloss[k.strip()] = v.strip()
    return {"_about": "GENERATED from the doc '화성 · Lines to relay' (The plea) by lines_from_doc.py: don't edit. The King's lines at a plea "
                      "(empty: a placeholder), the words that count in your plea (reason, polite; empty: not judged yet), new words' meanings.",
            "lines": lines, "words": words, "gloss": gloss}


def main():
    if len(sys.argv) > 1: files = [Path(a) for a in sys.argv[1:]]
    else:
        found = sorted((Path.home() / "Downloads").glob("*.md"), key=lambda p: p.stat().st_mtime, reverse=True)
        files = []
        for mark in ["\n## The lines", "Pleading to the King"]:   # (the newest export holding each tab)
            f = next((f for f in found if mark in f.read_text(encoding="utf8", errors="ignore")), None)
            if f is None: sys.exit(f"No export of the tab with {mark.strip()!r} in Downloads: in the doc, open that tab, ⋯ → Export → Markdown.")
            if f not in files: files.append(f)
    md = "\n\n".join(f.read_text(encoding="utf8") for f in files)
    lines = read(md)
    gloss = json.loads((HERE / "site.json").read_text(encoding="utf8")).get("gloss", {})
    data = {"_about": "GENERATED from the doc '화성 · Lines to relay' by lines_from_doc.py: don't edit; change the doc and run it again. "
                      "Each line: who says it, when (a site event), the Korean (empty: a placeholder, shown in brackets), its meaning, "
                      "new words' meanings, what the firm gains if your letter gets every fact right, the facts (the Korean words it rests on, its topic, the English "
                      "that counts for and against, your partner's question if it's left out, the three answers to tap (the right one first), what it costs if wrong), whether it can come up at any time, and test letters (tested by _letters_check in hwaseong_test.gd). No facts: said, but in no letter.",
            "lines": lines}
    OUT.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n", encoding="utf8")
    plea = read_plea(md)
    PLEA.write_text(json.dumps(plea, ensure_ascii=False, indent=1) + "\n", encoding="utf8")
    print(f"the plea: {sum(1 for v in plea['lines'].values() if v)} of {len(PLEA_LINES)} King's lines written; words: reason {len(plea['words']['reason'])}, polite {len(plea['words']['polite'])}")
    print(f"{len(lines)} lines from {', '.join(f.name for f in files)} → {OUT.name}")
    for l in lines:
        if not l["ko"]: print(f"  {l['id']}: placeholder (no Korean yet)")
        elif not l["facts"]: print(f"  {l['id']}: written, its facts and test letters still to add (said, not in any letter yet)")
        missing = [w for w in words_of(l["ko"]) if w and w not in gloss and w not in l["words"]]
        if missing: print(f"  {l['id']}: words with no meaning yet: {', '.join(missing)}")
    uses = {}   # each Korean word the facts rest on → the lines that use it
    for l in lines:
        for w in {w["word"] for f in l["facts"] for w in f["words"]}: uses.setdefault(w, []).append(l)
    stuck = [w for w, ls in uses.items() if not any(l["any_time"] for l in ls)]
    once = [w for w, ls in uses.items() if len(ls) == 1 and w not in stuck]
    if stuck: print(f"  words that may never come back (in no 'Any time: yes' line): {', '.join(stuck)}")
    if once: print(f"  words only one line uses: {', '.join(once)}")


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf8")
    main()
