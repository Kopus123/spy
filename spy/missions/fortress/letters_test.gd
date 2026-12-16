extends Node
## Tests the letters to Henry on their own, with no site (a few seconds): python tools/spy.py test letters
## The whole relay on the real screen is in hwaseong_test.gd. Here: every letter worked out by hand on the board
## "Fortress · Letters algorithm", the cases that broke earlier versions of it, taps on "which is it?", saving halfway,
## and a game of 600 events with a player who makes mistakes (no word gets stuck, every fact gets settled).

const Letters = preload("res://missions/fortress/letters.gd")
const LetterCheck = preload("res://missions/fortress/letter_check.gd")
const LetterView = preload("res://missions/fortress/letter_view.gd")
const WordMemory = preload("res://missions/fortress/word_memory.gd")
const TalkBox = preload("res://gui/talk_box.gd")
const Notes = preload("res://missions/fortress/notes.gd")
var box: TalkBox
var notes: Notes
var layer: CanvasLayer
var _fails := 0


func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: _fails += 1


func _fact(name: String, words: Array, topic: Array, counts: Array, against: Array, choices: Array) -> Dictionary:   # words: [[Korean, English]]
	return {"name": name, "words": words.map(func(w): return {"word": w[0], "said": w[0], "en": [w[1]]}), "topic": topic, "counts": counts, "against": against,
		"ask": "%s?" % name, "choices": choices, "loss": [1000, "%s went wrong." % name]}


func _line(id: String, when: String, facts: Array, any_time := true) -> Dictionary:
	return {"id": id, "who": "석수 · the stonemason", "when": when, "any_time": any_time, "ko": " ".join(facts.map(func(f): return " ".join(f.words.map(func(w): return w.said)))), "means": "", "words": {}, "gain": [1000, "%s went well." % id], "facts": facts}


func _packing() -> Dictionary:   # the board's line: pound it, in thin layers, until it bounces. (Word lists, not a Korean sentence: the lines are the user's to write.)
	return _line("packing", "packed", [
		_fact("pound", [["다지다", "pound"]], ["earth"], ["pound", "ram"], ["loose", "pour"], ["pound it", "pile it up loose", "soak it"]),
		_fact("layers", [["얇다", "thin"], ["층", "layer"]], ["earth"], ["thin layer"], ["thick layer", "all at once"], ["in thin layers", "in thick layers", "all at once"]),
		_fact("bounces", [["까지", "until"], ["튀다", "bounce"]], ["rammer"], ["until bounce", "until spring back"], ["few times"], ["until it bounces", "a few times", "once"])])


func _letters(lines: Array) -> Letters:
	var l := Letters.new(); add_child(l); l.setup(box, notes, {}); l.use(lines, {}); l.memory.rng.seed = 7
	return l


func _strengths(l: Letters, words: Array) -> Array:
	return words.map(func(w): return int(l.memory.words[w].strength) if l.memory.words.has(w) else -1)


func _tap(l: Letters, right := true) -> void:   # answer every "which is it?"
	while not l.picking.is_empty():
		var q: Dictionary = l.picking[0]; var good: String = l._fact(q.id, q.fact).choices[0]; var at: int = q.options.find(good)
		l.pick(at if right else (at + 1) % 3)


func _ready() -> void:
	get_window().position = Vector2i(-3000, 60)
	layer = CanvasLayer.new(); add_child(layer)
	box = TalkBox.new(); layer.add_child(box)
	notes = Notes.new(); add_child(notes); notes.setup(box, func(_t, _m, _p = null): return StyleBoxFlat.new())
	await get_tree().process_frame
	print("== letters")
	_reading(); _doc_lines(); _board_letters(); _two_lines(); _memory(); _choosing(); _saving(); await _screen(); _long_game()
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)


func _marks(text: String, facts: Array) -> Array:
	return LetterCheck.read(text, facts).map(func(g): return g.mark)


func _reading() -> void:
	var f: Array = _packing().facts
	_check(LetterCheck.changes("hamer", "hammer") == 1 and LetterCheck.changes("hmamer", "hammer") == 1 and LetterCheck.changes("found", "pound") == 1 and LetterCheck.changes("cat", "dog") == 3, "edit distance: a letter added, two swapped, one changed")
	var known := LetterCheck.vocab([_fact("a", [], [], ["hammer"], ["batter"], []), _fact("b", [], [], ["hamper", "foundation", "pound"], [], [])])
	_check(LetterCheck.words("hammre poundnig foundatoin", known) == ["hammer", "pound", LetterCheck.stem("foundation")], "typos: swapped letters, a scrambled -ing, a long word")
	_check(LetterCheck.words("found hamber better", known) == ["found", "hamb", "bett"] or LetterCheck.words("found hamber better", known) == ["found", "hamber", "better"], "left alone: a short word one letter off, a tie between two words, a word close only to a wrong answer (%s)" % str(LetterCheck.words("found hamber better", known)))
	_check(_marks("They are pounding it, not in thick layers, until it bounces.", f) == ["right", "left_out", "right"], "\"not\" reaches only its own few words, up to the comma")
	_check(_marks("They dont pound it, it isnt in thin layers, until it bounces", f) == ["wrong", "wrong", "right"], "\"dont\" typed without its apostrophe is still a not")
	_check(_marks("They found it in thin layers until it bounces", f)[0] == "unclear", "one letter off in a short word (found for pound): unclear, he makes sure")
	_check(_marks("Blarg the earth, thin layers until it bounces", f)[0] == "unclear" and _marks("The mason says they do something to the earth, thin layers until it bounces", f)[0] == "left_out", "an unknown word beside the topic is unclear; plain words beside it say nothing")


func _doc_lines() -> void:   # the real lines, from the user's doc: their test letters, each word tappable, the three answers read as they should, and all of them waiting in one letter
	var l := Letters.new(); add_child(l); l.setup(box, notes, preload("res://core/lines.gd").data("site").gloss)
	var ready_lines: Array = l.lines.filter(func(x): return not x.facts.is_empty()); var bad: Array = []; var all: Array = []; var whole := ""
	for x in ready_lines:
		for w in String(x.ko).split(" ", false):
			if not l.gloss.has(box.key_of(w)): bad.append("%s: %s has no meaning" % [x.id, w])
		for t in x.right:
			if LetterCheck.check(t, x.facts, l.known).values().any(func(m): return m != "right"): bad.append("%s right: %s → %s" % [x.id, t, LetterCheck.check(t, x.facts, l.known)])
		for t in x.wrong:
			var got := LetterCheck.check(t[0], x.facts, l.known)
			if got[t[1]] != "wrong" or got.keys().any(func(k): return k != t[1] and got[k] == "wrong"): bad.append("%s wrong: %s → %s" % [x.id, t[0], got])
		for f in x.facts:
			for w in f.words:
				if not Array(String(x.ko).split(" ")).any(func(k): return box.key_of(k) == box.key_of(w.said)): bad.append("%s: the line doesn't say %s" % [x.id, w.said])
		all.append_array(x.facts); whole += x.right[0] + " "
	_check(bad.is_empty() and not ready_lines.is_empty(), "the doc's %d written lines: every test letter, every word%s" % [ready_lines.size(), "" if bad.is_empty() else ": " + "; ".join(bad.slice(0, 6))])
	var together := LetterCheck.read(whole, all, l.known)
	_check(together.all(func(g): return g.mark == "right"), "all of them told in one letter: every fact right (%s)" % str(range(all.size()).filter(func(n): return together[n].mark != "right").map(func(n): return "%s: %s" % [all[n].name, together[n].mark])))
	for x in ready_lines:   # told, written about, and paid: the whole way with the real line
		var was := l.dollars; l.heard(x.when); l.send(x.right[0])
		_check(not l.busy() and l.dollars == was + int(x.gain[0]) and l.last_from_him().contains(x.gain[1]), "%s: heard, written to Henry, and it earns $%d" % [x.id, int(x.gain[0])])
	box.skip()
	for x in ready_lines:   # only this one told: it mustn't answer another line's facts
		var alone := LetterCheck.read(x.right[0], all, l.known)
		for n in all.size():
			if not x.facts.has(all[n]) and alone[n].mark in ["right", "wrong"]: _check(false, "\"%s\" also answers %s (%s)" % [x.right[0], all[n].name, alone[n].mark])
	l.free()


func _board_letters() -> void:   # the nine letters on the board: your letter, what you tapped for its meaning, the marks, then how it ends
	var all := ["다지다", "얇다", "층", "까지", "튀다"]
	for t in [
		["They pound it in thin layers until it bounces", [], ["right", "right", "right"], 1000, [1, 1, 1, 1, 1]],
		["They pound it in thin layers until it bounces", ["얇다"], ["right", "right", "right"], 1000, [1, 0, 1, 1, 1]],
		["They pound it in thick layers until it bounces", [], ["right", "wrong", "right"], -1000, [1, 0, 0, 1, 1]],
		["They tamp the earth in thin layers until it bounces", [], ["unclear", "right", "right"], 1000, [0, 1, 1, 1, 1]],
		["They pound it in thin layrs until it bounces", [], ["right", "unclear", "right"], 1000, [1, 0, 0, 1, 1]],
		["They put the earth in thin layers until it bounces", [], ["left_out", "right", "right"], 1000, [0, 1, 1, 1, 1]],
		["They don't pound it. Thin layers, until it bounces", [], ["wrong", "right", "right"], -1000, [0, 1, 1, 1, 1]],
		["They pound thin layers and thick layers until it bounces", [], ["right", "both", "right"], 1000, [1, 0, 0, 1, 1]],
		["Hello Henry", [], ["left_out", "left_out", "left_out"], 1000, [0, 0, 0, 0, 0]],
	]:
		var l := _letters([_packing()]); var was := l.dollars
		l.heard("packed"); box.say([{"who": "석수", "ko": l.lines[0].ko}], "", {}, Callable())
		for w in t[1]: box.looked_up.emit(w)
		var marks := _marks(t[0], l.lines[0].facts)
		l.send(t[0])
		if not l.asking.is_empty(): l.answer("They pound it. In thin layers. Until it bounces.")
		_tap(l)
		_check(marks == t[2] and l.dollars - was == t[3] and _strengths(l, all) == t[4] and l.waiting.is_empty() and not l.busy(), "\"%s\"%s: %s, $%d, words at %s" % [t[0], " (looked up %s)" % t[1][0] if t[1] else "", marks, l.dollars - was, _strengths(l, all)])
		box.skip(); l.free()
	var l2 := _letters([_packing()]); l2.heard("packed"); l2.memory.from_save({"얇다": {"strength": 4, "since": 0, "wait": 1.0}, "층": {"strength": 4, "since": 0, "wait": 1.0}})
	l2.send("They don't pound it. In thick layers, until it bounces")
	_check(l2.last_from_him().ends_with("Henry") and l2.last_from_him().contains("pound went wrong") and l2.last_from_him().contains("layers went wrong") and _strengths(l2, ["얇다", "층"]) == [0, 4], "two facts wrong: both cost you and both are in his letter; \"thick layers\" shows you knew 층")
	l2.heard("packed"); var d := l2.dollars; l2.waiting = ["packing"]; l2.send("?"); l2.answer("no idea"); _tap(l2, false)
	_check(l2.dollars == d - 3000, "guessing wrong on his three questions costs all three")
	l2.waiting = ["packing"]; d = l2.dollars; l2.send("They pound it in thin layers until it bounces")
	_check(l2.dollars == d + 1000, "a line that only ever lost money still pays in full the first time it's right")
	l2.waiting = ["packing"]; d = l2.dollars; var first := l2.opening; l2.send("They pound it in thin layers until it bounces")
	_check(l2.dollars == d + 500 and l2.opening != first, "and half after that; he never opens two letters the same way")
	l2.free()


func _two_lines() -> void:   # thick for one thing, thin for another, in one letter
	var x := _line("x", "dug", [_fact("earth layers", [["두껍다", "thick"]], ["earth"], ["thick layer"], ["thin layer"], ["thick", "thin", "none"])])
	var y := _line("y", "packed", [_fact("lime layers", [["얇다", "thin"]], ["lime"], ["thin layer"], ["thick layer"], ["thin", "thick", "none"])])
	var f: Array = x.facts + y.facts
	_check(_marks("Use thick layers and thin layers.", f) == ["both", "both"], "two lines that swap answers, not saying which is which: he asks about both")
	_check(_marks("The earth goes in thick layers, the lime in thin layers.", f) == ["right", "right"], "saying which is which: both right")
	_check(_marks("The earth goes in thin layers. The lime goes in thick layers.", f) == ["wrong", "wrong"], "the wrong way round: both wrong")


func _memory() -> void:
	var m := WordMemory.new(); m.rng.seed = 3
	m.settle([{"mark": "right", "words": ["a"], "got": []}], [], 10)
	_check(m.words.a.strength == 1 and m.words.a.wait >= 3.0 and m.words.a.wait <= 5.0 and m.late("a", 10) < 0.0 and m.late("never", 99) < 0.0, "a new word goes up to 1 and comes back after about 4 events")
	var w: Dictionary = m.words.a.duplicate(); m.settle([{"mark": "right", "words": ["a"], "got": []}], [], 11)
	_check(m.words.a == w, "seen again before it's due: nothing changes, its wait goes on")
	m.from_save({"b": {"strength": 4, "since": 0, "wait": 32.0}}); m.settle([{"mark": "right", "words": ["b"], "got": []}], ["b"], 5)
	_check(m.words.b.strength == 2 and m.words.b.since == 5, "a strong word you had to look up drops to 2")
	m.from_save({"b": {"strength": 5, "since": 0, "wait": 64.0}}); m.settle([{"mark": "right_late", "words": ["b"], "got": []}], [], 70)
	_check(m.words.b.strength == 5 and m.words.b.wait <= 40.0, "only right once he asked: it stays, and comes back in half the time")
	var low := 99.0
	for k in 200: m.from_save({}); m.settle([{"mark": "right_late", "words": ["n"], "got": []}], [], k); low = minf(low, m.words.n.wait)
	_check(low >= 1.0, "a wait is never under 1")
	m.from_save({"s": {"strength": 5, "since": 0, "wait": 64.0}, "t": {"strength": 0, "since": 0, "wait": 2.0}})
	m.settle([{"mark": "wrong", "words": ["s", "t"], "got": []}], [], 5)
	_check(m.words.s.strength == 5 and m.words.t.strength == 0, "a wrong fact blames the word you're unsure of, not the one you know")
	m.settle([{"mark": "wrong", "words": ["s"], "got": []}], [], 6)
	_check(m.words.s.strength == 0, "unless it's the only one it could be")
	m.from_save({"p": {"strength": 2, "since": 0, "wait": 8.0}}); m.settle([{"mark": "right", "words": ["p", "q"], "got": []}, {"mark": "wrong", "words": ["p", "r"], "got": []}], [], 20)
	_check(m.words.p.strength == 3 and m.words.r.strength == 0, "right in one fact clears it in another that's wrong")


func _choosing() -> void:
	var f := func(w: String) -> Array: return [_fact(w, [[w, "stone"]], ["wall"], ["stone"], ["brick"], ["stone", "brick", "wood"])]
	var l := _letters([_line("new1", "dug", f.call("가")), _line("new2", "dug", f.call("나")), _line("once", "market_built", f.call("다"), false), _line("old", "fell", f.call("라"))])
	l.heard("dug"); _check(l.waiting == ["new1"], "two you've never heard: the first in the doc")
	l.heard("dug"); _check(l.waiting == ["new1", "new2"], "the one waiting for a letter isn't said twice; the other comes")
	l.heard("dug"); _check(l.waiting.size() == 2, "both waiting: nobody talks")
	l.send("stone"); l.heard("market_built"); l.heard("fell"); l.send("stone")
	_check(l.waiting.is_empty() and l.said.size() == 4, "all four told and settled")
	l.events = 100; l.memory.from_save({"가": {"strength": 0, "since": 90, "wait": 2.0}, "나": {"strength": 0, "since": 95, "wait": 4.0}, "다": {"strength": 0, "since": 0, "wait": 2.0}, "라": {"strength": 4, "since": 62, "wait": 32.0}})
	l.heard("burned"); _check(l.waiting == ["new1"], "an old line comes up, the one with the latest word; never the one that only makes sense when it happens")
	_check(l.rest_until >= 104 and l.rest_until <= 107, "then no old line for 3 to 6 events")
	while l.events < l.rest_until - 1: l.heard("burned")
	_check(l.waiting == ["new1"], "nobody brings one up while it lasts")
	l.lines.append(_line("new3", "burned", f.call("마"))); l.events -= 1; l.heard("burned"); _check(l.waiting == ["new1", "new3"], "a new line doesn't wait for it")
	l.heard("market_built"); _check(l.waiting == ["new1", "new3", "once"], "the one for one moment comes back when its moment does")
	box.skip(); l.free()


func _saving() -> void:   # saved while he's asking, and while you're picking
	var l := _letters([_packing()]); l.heard("packed"); l.send("They tamp the earth. Until it bounces.")
	var mid := _letters([_packing()]); mid.from_save(JSON.parse_string(JSON.stringify(l.to_save())))
	mid.answer("Er, layers"); var later := _letters([_packing()]); later.from_save(JSON.parse_string(JSON.stringify(mid.to_save())))
	_check(mid.asking.is_empty() and later.picking.size() == 2, "saved while he's asking, and again while you're picking: it goes on where it was")
	var was := later.dollars; _tap(later)
	_check(later.dollars == was + 1000 and later.events == 1 and later.memory.words.size() == 5, "and it ends the same way")
	var old := _letters([_packing()]); old.from_save({"letters": {"said": ["packing"], "waiting": ["packing"], "asking": [["packing", "pound"]], "results": {"packing": {"pound": "missing"}}, "dollars": 500.0, "post": []}})
	_check(old.said.has("packing") and old.waiting == ["packing"] and not old.busy() and old.dollars == 500, "a save from before: what was said is kept, and a half-asked letter is written again")
	box.skip()
	for x in [l, mid, later, old]: x.free()


func _screen() -> void:   # "which is it?" on the letter screen
	var l := _letters([_packing()]); l.heard("packed")
	var v := LetterView.new(); layer.add_child(v)
	v.setup(l, func(_t, _m, _p = null):
		var s := StyleBoxFlat.new(); s.bg_color = Color(0.95, 0.9, 0.78); s.set_content_margin_all(20); return s,
		func(p: Node, t: String, size: int, sz: Vector2) -> Button:
			var b := Button.new(); b.text = t; b.add_theme_font_size_override("font_size", size); b.custom_minimum_size = sz; p.add_child(b); return b)
	var r := get_viewport().get_visible_rect().size; v.layout(r); v.open()
	v.pen.text = "They tamp the earth. Thin layers and thick layers until it bounces"; v.send_b.pressed.emit()
	await get_tree().process_frame; await get_tree().process_frame
	_check(v.picks.visible and not v.pen.visible and not v.send_b.visible and v.ask_l.text.begins_with("pound?") and l.last_from_him().contains("Which is it?"), "he asks which it is: three buttons instead of the paper")
	var last := v.picks.get_child(2) as Button
	_check(last.get_global_rect().end.y <= r.y and last.size.y >= 60, "all three fit on the screen, big enough for a finger")
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://").path_join("../build/spy/letters_which.png"))
	var right: int = l.picking[0].options.find("pound it"); var b := v.picks.get_child(right) as Button
	b.pressed.emit(); b.pressed.emit()
	_check(l.picking.size() == 1, "a double tap answers one question, not two")
	_tap(l); await get_tree().process_frame
	_check(v.pen.visible and not v.picks.visible and v.send_b.visible and v.his_l.text.contains("packing went well"), "answered: his letter, and the paper's back")
	box.skip(); v.free(); l.free()


func _long_game() -> void:   # 600 events, 18 lines of 2 facts over 40 words, a player who gets things wrong
	seed(11); var rng := RandomNumberGenerator.new(); rng.seed = 11   # (the same game every run; the shuffled answers too)
	var lines: Array = []
	for n in 18:
		var facts: Array = []
		for k in 2:
			var a := "w%d" % ((n * 2 + k) % 40); var c := "w%d" % ((n * 7 + k * 3) % 40)
			facts.append(_fact("f%d" % k, [[a, "alpha"], [c, "beta"]], ["zone%s" % ["x", "y"][k]], ["%s done" % ["first", "second"][k]], ["%s undone" % ["first", "second"][k]], ["good", "bad", "worse"]))
		lines.append(_line("l%d" % n, Letters.EVENTS[n % 6], facts))
	var l := _letters(lines); var gap := {}; var heard := {}; var talks := 0; var unsettled := 0; var overdue := 0.0; var t0 := Time.get_ticks_msec()
	for e in 600:
		var before := l.waiting.size(); l.heard(Letters.EVENTS[rng.randi() % 6]); box.skip()
		if l.waiting.size() > before:
			talks += 1
			for w in Letters._korean(l.line(l.waiting.back()).facts):
				if heard.has(w): gap[w] = maxi(gap.get(w, 0), e - heard[w])
				heard[w] = e
		if not l.waiting.is_empty() and rng.randf() < 0.7:
			l.send(["first done, second done", "first done, second undone", "first undone", "hm", "first done and first undone, second done"][rng.randi() % 5])
			if not l.asking.is_empty(): l.answer(["first done. second done", "second undone", "?"][rng.randi() % 3])
			while not l.picking.is_empty(): l.pick(rng.randi() % 3)
			if l.busy() or not l.sending.is_empty(): unsettled += 1
		for w in l.memory.words:
			if int(l.memory.words[w].strength) >= 4: overdue = maxf(overdue, l.memory.late(w, l.events))
	var longest := 0
	for w in gap: longest = maxi(longest, gap[w])
	_check(unsettled == 0 and l.said.size() == 18, "600 events: every letter settled, every line heard (somebody talked %d times)" % talks)
	_check(overdue < 130.0 and longest < 200, "the words you know best aren't crowded out by all the weak ones: never more than %d events late (longest any word was away: %d)" % [overdue, longest])
	_check(talks > 100 and talks < 220, "and nobody nags: an old line only every 3 to 6 events")
	_check(l.post.size() <= Letters.KEEP, "and only his last letters are kept (%d ms)" % (Time.get_ticks_msec() - t0))
	l.free()
