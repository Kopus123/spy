extends Node
## Letters (the user's design): you and your partner Henry own an architecture firm in America; it was hired on this
## fortress, and everyone here takes you for a Korean speaker. When something happens on site, a worker tells you how
## the craft is done, in Korean (letters.json, read from the user's doc "화성 · Lines to relay"). You write it to Henry
## in English, from memory; he uses it on the firm's other contracts and its next ones. LetterCheck reads your letter
## for each line's facts. A wrong fact costs the firm in America; every fact right earns it (half for a line that has
## paid before). He makes sure before he spends money: facts you left out he asks about and you write back once; what
## still isn't plain he asks as "which is it?", and you tap one of three. Every fact ends right, right_late (only once he
## asked) or wrong. The letter goes and comes back at once (no waiting).
## Lines come back: WordMemory keeps how well you know each Korean word, and a line whose words are due is said again,
## when something it fits happens or, if it makes sense at any time, at any moment; the latest words first, with a rest of
## a few events between old lines. A line you've never heard always goes first, rest or not.
## (Spec: the board "Fortress · Letters algorithm": chart 4 is heard(), 1 and 5 LetterCheck, 6 and 2 and 7 here, 3 WordMemory.)
## Owns: which lines have been said, which are waiting to be told, Henry's questions, the firm's money, the letters.
## The site connects the jobs' happened(event) to heard(); the letter screen (letter_view.gd) calls send(), answer() and pick().

signal changed                              # something to save; the letter button's count
signal post_came                            # Henry's letter came (the letter screen shows it)

const Lines = preload("res://core/lines.gd")
const LetterCheck = preload("res://missions/fortress/letter_check.gd")
const WordMemory = preload("res://missions/fortress/word_memory.gd")
const TalkBox = preload("res://gui/talk_box.gd")
const Notes = preload("res://missions/fortress/notes.gd")
const EVENTS := ["cleared", "burned", "dug", "packed", "flooded", "dammed", "wall_built", "gate_built", "tower_built",
	"floodgate_built", "market_built", "cracked", "cracked_openings", "fell", "fell_loose", "washed_out", "attack_held", "attack_lost"]   # (what the jobs announce; the doc's When: table lists the same)
const START := 20000                        # the firm's money in America, in dollars
const KEEP := 12                            # letters kept

const NEW := 1000000.0                      # what a line you've never heard scores: more than any old one can
const REST := [3, 6]                         # after an old line, the next can come this many events later at the soonest, at random (the user: a player shouldn't owe a letter after every job)
const GREETING := "Dear partner,\n\n%s\n\nHenry"
const OPENINGS := ["Your letter came this morning, and I put it straight to work.", "Yours arrived with the noon post. Here is how it went.",
	"I read your letter twice and had men on it the same day.", "Good to have word from you. This is what came of it.", "Your letter is pinned over my drawing table. The news so far:"]

var lines: Array = Lines.data("letters").get("lines", [])
var known := {}                             # every word the lines' facts use (LetterCheck.vocab)
var memory := WordMemory.new()              # how well you know each Korean word
var events := 0                             # how many things have happened on site
var rest_until := 0                         # no old line before this event
var said := {}                              # line id → the event it was last said at
var paid := {}                              # line id → true: it has earned money
var waiting: Array = []                     # line ids told to you, not settled with Henry yet
var sending: Array = []                     # the ones in the letter he's asking about (a line said meanwhile goes in the next letter)
var looked_up := {}                         # line id → its words you tapped for their meaning, since it was said
var asking: Array = []                      # Henry's open questions, while he waits for your answer: [line id, fact name]
var picking: Array = []                     # his "which is it?" questions, the first one up now: {id, fact, options: texts, shuffled}
var results := {}                           # (while he's asking) line id → {fact → {mark, said}} from your letter
var opening := -1                           # how he started his last letter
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
	box.looked_up.connect(_looked_up)


func use(the_lines: Array, site_gloss: Dictionary) -> void:   # the lines to say (the tests use a worked example instead of the doc's)
	lines = the_lines; gloss = site_gloss.duplicate()
	for l in lines: gloss.merge(l.get("words", {}))
	var facts: Array = []
	for l in lines: facts.append_array(l.facts)
	known = LetterCheck.vocab(facts)


func line(id: String) -> Dictionary:
	for l in lines:
		if l.id == id: return l
	return {}


func heard(event: String) -> void:   # something happened on site: the line most worth saying now, if any is, is said to you
	events += 1
	var l := _next_line(event)
	if not l.is_empty(): say(l)


func say(l: Dictionary) -> void:   # a worker says this line; it waits for your letter
	if said.has(l.id): rest_until = events + randi_range(REST[0], REST[1])
	said[l.id] = events; to_say.append(l.id)
	if not l.facts.is_empty(): waiting.append(l.id); looked_up.erase(l.id)   # (a placeholder, or a line whose facts aren't in yet: said, but in no letter)
	changed.emit()
	_say_next.call_deferred()   # (after whatever the foreman says about it)


func _next_line(event: String) -> Dictionary:   # a line for this event, or an old one that makes sense at any time: one you've never heard first, then the most overdue words (an old line doesn't go first for fitting the event: the ones that fit kept others away for hundreds of events)
	return _best(lines.filter(func(l): return l.when == event or (said.has(l.id) and l.get("any_time", false))))


func _best(from: Array) -> Dictionary:   # the one worth the most; between two worth the same, the one heard longest ago, or the first in the doc
	var best := {}; var top := 0.0
	for l in from:
		if waiting.has(l.id) or (said.has(l.id) and events < rest_until): continue   # (you haven't written about it yet; or an old one came up only lately)
		var score := (0.0 if said.has(l.id) else NEW) + memory.pull(_korean(l.facts), events)
		if score > top or (score == top and not best.is_empty() and int(said.get(l.id, 0)) < int(said.get(best.id, 0))): best = l; top = score
	return best


static func _korean(facts: Array) -> Array:   # the Korean words these facts rest on, each once
	var out: Array = []
	for f in facts:
		for w in f.get("words", []):
			if not out.has(w.word): out.append(w.word)
	return out


func _looked_up(word: String) -> void:   # you tapped a word of the line on screen for its meaning
	for id in waiting:
		var l := line(id)
		if sending.has(id) or l.ko != box.ko_text: continue
		for f in l.facts:
			for w in f.get("words", []):
				if box.key_of(w.said) == word: looked_up[id] = looked_up.get(id, []) + [w.word]; changed.emit()


func _say_next() -> void:
	if to_say.is_empty() or box.visible: return
	var l := line(to_say.pop_front())
	var ko: String = l.ko if String(l.ko) != "" else "[ line to come ]"   # (a placeholder: the user hasn't written it yet)
	box.say([{"who": l.who, "ko": ko}], "", gloss, Callable())
	if l.facts.is_empty(): return
	var who: String = String(l.who).split(" · ")[-1]
	notes.announce("%s told you how it's done, in Korean. Henry will want it: write to him (편지 · letter)." % (who.left(1).to_upper() + who.substr(1)))


func send(text: String) -> void:   # your letter: what he understood from it
	if waiting.is_empty() or busy(): return
	post.append(["you", text])
	sending = waiting.duplicate(); results = {}; asking = []; picking = []
	var all: Array = []   # every fact in the letter: [line id, fact name]
	for id in sending:
		for f in line(id).facts: all.append([id, f.name])
	_read(text, all)
	for a in all:
		match String(results[a[0]][a[1]].mark):
			"left_out": asking.append(a)
			"both", "unclear": _which(a)
	if asking.is_empty(): _ask_which()
	else: _write("Your letter came. Before I put any of it to work, tell me more:\n%s" % "\n".join(asking.map(func(a): return "- " + _fact(a[0], a[1]).ask)))


func answer(text: String) -> void:   # your answer to his questions: those facts read again in it; still not plain, he asks which it is
	if asking.is_empty(): return
	post.append(["you", text])
	_read(text, asking)
	for a in asking:
		var got: Dictionary = results[a[0]][a[1]]
		if got.mark == "right": got.mark = "right_late"
		elif got.mark != "wrong": _which(a)
	asking = []
	_ask_which()


func pick(option: int) -> void:   # which of the three you tapped, for the first of his "which is it?" questions
	if picking.is_empty() or not asking.is_empty(): return
	var q: Dictionary = picking.pop_front(); var told: String = q.options[option]
	var right: bool = told == _fact(q.id, q.fact).choices[0]
	results[q.id][q.fact] = {"mark": "right_late" if right else "wrong", "said": [] if right else LetterCheck.words(told, known)}   # (late even if your letter's word was a good one: it may have been a guess)
	if picking.is_empty(): _settle()
	else: changed.emit()


func busy() -> bool:   # he's waiting for an answer
	return not asking.is_empty() or not picking.is_empty()


func question(q: Dictionary) -> String:   # one of his "which is it?" questions, in words
	return _fact(q.id, q.fact).ask


func _read(text: String, these: Array) -> void:   # these facts, read in your letter
	var got := LetterCheck.read(text, these.map(func(a): return _fact(a[0], a[1])), known)
	for n in these.size():
		if not results.has(these[n][0]): results[these[n][0]] = {}
		results[these[n][0]][these[n][1]] = got[n]


func _which(a: Array) -> void:
	var options: Array = _fact(a[0], a[1]).choices.duplicate(); options.shuffle()
	picking.append({"id": a[0], "fact": a[1], "options": options})


func _ask_which() -> void:   # what's still not plain: one letter, and you tap the answers
	if picking.is_empty(): _settle(); return
	_write("I'm about to put men on this, so I want to be certain. Which is it?\n%s" % "\n".join(picking.map(func(q): return "- " + String(_fact(q.id, q.fact).ask))))


func _settle() -> void:   # every fact is right, right_late or wrong: the firm's money, the words you know, his letter
	var parts: Array = []; var facts: Array = []; var tapped: Array = []
	for id in sending:
		var l := line(id); var got: Dictionary = results[id]; tapped.append_array(looked_up.get(id, []))
		for f in l.facts: facts.append({"mark": got[f.name].mark, "words": _korean([f]), "got": f.get("words", []).filter(func(w): return _says(got[f.name].said, w.en)).map(func(w): return w.word)})
		var wrong: Array = l.facts.filter(func(f): return got[f.name].mark == "wrong")
		for f in wrong: dollars -= int(f.loss[0]); parts.append("%s (−$%s)" % [f.loss[1], _fmt(int(f.loss[0]))])
		if wrong.is_empty():
			var gain := int(l.gain[0]) / (2 if paid.has(id) else 1)
			dollars += gain; paid[id] = true; parts.append("%s (+$%s)" % [l.gain[1], _fmt(gain)])
		waiting.erase(id); looked_up.erase(id)
	memory.settle(facts, tapped, events)
	sending = []; results = {}
	opening = (opening + 1 + randi() % (OPENINGS.size() - 1)) % OPENINGS.size() if opening >= 0 else randi() % OPENINGS.size()   # (never the one he used last time)
	_write("%s\n\n%s\n\nThe firm stands at $%s." % [OPENINGS[opening], "\n\n".join(parts), _fmt(dollars)])


static func _says(roots: Array, english: Array) -> bool:   # one of these English words is among what you said
	return english.any(func(e): return LetterCheck.words(String(e)).all(func(w): return roots.has(w)))


func _write(text: String) -> void:   # his letter
	post.append(["him", GREETING % text])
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
	return {"letters": {"said": said, "events": events, "rest_until": rest_until, "paid": paid.keys(), "waiting": waiting, "sending": sending, "looked_up": looked_up, "asking": asking, "picking": picking,
		"results": results, "words": memory.to_save(), "dollars": dollars, "opening": opening, "post": post, "to_say": to_say}}


func from_save(sv: Dictionary) -> void:
	var d: Dictionary = sv.get("letters", {})
	events = int(d.get("events", 0)); rest_until = int(d.get("rest_until", 0)); said = {}; paid = {}
	if d.get("said", {}) is Array:   # (saves from before lines came back: only which were said)
		for id in d.said: said[id] = 0
	else: said = d.get("said", {}).duplicate()
	for id in d.get("paid", []): paid[id] = true
	waiting = d.get("waiting", []).filter(func(id): return not line(id).is_empty() and not line(id).facts.is_empty())   # (a line taken out of the doc since)
	looked_up = d.get("looked_up", {}).duplicate(true); memory.from_save(d.get("words", {}))
	to_say = d.get("to_say", []).filter(func(id): return waiting.has(id))
	dollars = int(d.get("dollars", START)); opening = int(d.get("opening", -1)); post = d.get("post", [])
	sending = d.get("sending", []); asking = d.get("asking", []); picking = d.get("picking", []); results = d.get("results", {})
	if not _whole(): sending = []; asking = []; picking = []; results = {}   # (the doc changed while he was asking, or an older save: you write that letter again)
	if not to_say.is_empty(): _say_next.call_deferred()


func _whole() -> bool:   # a half-finished letter from a save still fits the lines
	if not sending.all(func(id): return waiting.has(id) and results.has(id) and line(id).facts.all(func(f): return results[id].has(f.name) and results[id][f.name] is Dictionary)): return false
	return asking.all(func(a): return sending.has(a[0])) and picking.all(func(q): return sending.has(q.id) and not _fact(q.id, q.fact).is_empty())
