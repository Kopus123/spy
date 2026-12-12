extends Node
## Letters (the user's design): you and your partner Henry own an architecture firm in America; it was hired on this
## fortress, and everyone here takes you for a Korean speaker. When something happens on site, a worker tells you how
## the craft is done, in Korean (letters.json, read from the user's doc "화성 · Lines to relay"). You write it to Henry
## in English, from memory; he uses it on the firm's other contracts and its next ones. LetterCheck reads your letter
## for each line's facts. A wrong fact costs the firm in America; every fact right earns it. Facts you left out or said
## both ways he asks about first, and you answer once. The letter goes and comes back at once (no waiting).
## Owns: which lines have been said, which are waiting to be told, Henry's questions, the firm's money, the letters.
## The site connects the jobs' happened(event) to heard(); the letter screen (letter_view.gd) calls send() and answer().

signal changed                              # something to save; the letter button's count
signal post_came                            # Henry's letter came (the letter screen shows it)

const Lines = preload("res://core/lines.gd")
const LetterCheck = preload("res://missions/fortress/letter_check.gd")
const TalkBox = preload("res://gui/talk_box.gd")
const Notes = preload("res://missions/fortress/notes.gd")
const EVENTS := ["cleared", "burned", "dug", "packed", "flooded", "dammed", "wall_built", "gate_built", "tower_built",
	"floodgate_built", "market_built", "cracked", "cracked_openings", "fell", "fell_loose", "washed_out", "attack_held", "attack_lost"]   # (what the jobs announce; the doc's When: table lists the same)
const START := 20000                        # the firm's money in America, in dollars
const KEEP := 12                            # letters kept

var lines: Array = Lines.data("letters").get("lines", [])
var said := {}                              # line id → true: told to you already
var waiting: Array = []                     # line ids told to you, not yet in a letter
var asking: Array = []                      # Henry's questions, while he waits for your answer: [line id, fact name]
var results := {}                           # (while he's asking) line id → {fact → result} from your letter
var dollars := START
var post: Array = []                        # [["you" / "him", text]], oldest first
var to_say: Array = []                      # lines heard while the talk box was busy: said when it's free
var box: TalkBox
var notes: Notes
var gloss := {}                             # the site's glosses and every line's new words


func setup(talk_box: TalkBox, site_notes: Notes, site_gloss: Dictionary) -> void:
	box = talk_box; notes = site_notes
	use(lines, site_gloss)
	box.closed.connect(_say_next)


func use(the_lines: Array, site_gloss: Dictionary) -> void:   # the lines to say (the tests use a worked example instead of the doc's)
	lines = the_lines; gloss = site_gloss.duplicate()
	for l in lines: gloss.merge(l.get("words", {}))


func line(id: String) -> Dictionary:
	for l in lines:
		if l.id == id: return l
	return {}


func heard(event: String) -> void:   # something happened on site: the next line for it, if any is left, is said to you
	for l in lines:
		if l.when == event and not said.has(l.id):
			said[l.id] = true; to_say.append(l.id)
			if not l.facts.is_empty(): waiting.append(l.id)   # (a placeholder, or a line whose facts aren't in yet: said, but in no letter)
			changed.emit()
			_say_next.call_deferred()   # (after whatever the foreman says about it)
			return


func _say_next() -> void:
	if to_say.is_empty() or box.visible: return
	var l := line(to_say.pop_front())
	var ko: String = l.ko if String(l.ko) != "" else "[ line to come ]"   # (a placeholder: the user hasn't written it yet)
	box.say([{"who": l.who, "ko": ko}], "", gloss, Callable())
	if l.facts.is_empty(): return
	var who: String = String(l.who).split(" · ")[-1]
	notes.announce("%s told you how it's done, in Korean. Henry will want it: write to him (편지 · letter)." % (who.left(1).to_upper() + who.substr(1)))


func send(text: String) -> void:   # your letter: what he understood from it
	if waiting.is_empty() or not asking.is_empty(): return
	post.append(["you", text])
	results = {}; asking = []
	for id in waiting:
		var l := line(id)
		results[id] = LetterCheck.check(text, l.facts)
		for f in l.facts:
			if results[id][f.name] in ["missing", "unclear"]: asking.append([id, f.name])
	if asking.is_empty(): _settle()
	else:
		var qs: Array = asking.map(func(a): return "- " + _fact(a[0], a[1]).ask)
		_write("Dear partner,\n\nYour letter came. Before I put any of it to work, tell me more:\n%s\n\nJ." % "\n".join(qs))


func answer(text: String) -> void:   # your answer to his questions: those facts read again in it; still not said is left out
	if asking.is_empty(): return
	post.append(["you", text])
	for a in asking:
		var got: String = LetterCheck.check(text, [_fact(a[0], a[1])])[a[1]]
		if not results.has(a[0]): results[a[0]] = {}
		results[a[0]][a[1]] = got if got in ["right", "wrong"] else "missing"
	asking = []
	_settle()


func _settle() -> void:   # he acts on what you told him: the firm's money in America
	var parts: Array = []
	for id in waiting:
		var l := line(id)
		var got: Dictionary = results.get(id, {})
		var wrong: Array = l.facts.filter(func(f): return got.get(f.name, "missing") == "wrong")
		if not wrong.is_empty():
			for f in wrong: dollars -= int(f.loss[0]); parts.append("%s (−$%s)" % [f.loss[1], _fmt(int(f.loss[0]))])
		elif l.facts.all(func(f): return got.get(f.name, "missing") == "right"):
			dollars += int(l.gain[0]); parts.append("%s (+$%s)" % [l.gain[1], _fmt(int(l.gain[0]))])
		else:
			var left: Array = l.facts.filter(func(f): return got.get(f.name, "missing") != "right").map(func(f): return String(f.ask).to_lower().trim_suffix("?"))
			parts.append("I'm holding off on what the %s said until I know %s." % [String(l.who).split(" · ")[-1], " or ".join(left)])
	waiting = []; results = {}
	_write("Dear partner,\n\n%s\n\nThe firm stands at $%s.\n\nJ." % ["\n\n".join(parts), _fmt(dollars)])


func _write(text: String) -> void:   # his letter
	post.append(["him", text])
	while post.size() > KEEP: post.pop_front()
	changed.emit(); post_came.emit()


func _fact(id: String, name: String) -> Dictionary:
	for f in line(id).facts:
		if f.name == name: return f
	return {}


static func _fmt(n: int) -> String:   # 21800 → "21,800"
	var s := str(absi(n))
	var out := ""
	while s.length() > 3: out = "," + s.right(3) + out; s = s.left(-3)
	return ("-" if n < 0 else "") + s + out


func last_from_him() -> String:
	for i in range(post.size() - 1, -1, -1):
		if post[i][0] == "him": return post[i][1]
	return ""


func to_save() -> Dictionary:
	return {"letters": {"said": said.keys(), "waiting": waiting, "asking": asking, "results": results, "dollars": dollars, "post": post, "to_say": to_say}}


func from_save(sv: Dictionary) -> void:
	var d: Dictionary = sv.get("letters", {})
	said = {}
	for id in d.get("said", []): said[id] = true
	waiting = d.get("waiting", []).filter(func(id): return not line(id).is_empty())   # (a line taken out of the doc since)
	asking = d.get("asking", []).filter(func(a): return waiting.has(a[0]) and not _fact(a[0], a[1]).is_empty())
	to_say = d.get("to_say", []).filter(func(id): return waiting.has(id))
	results = d.get("results", {})
	dollars = int(d.get("dollars", START)); post = d.get("post", [])
	if not to_say.is_empty(): _say_next.call_deferred()
