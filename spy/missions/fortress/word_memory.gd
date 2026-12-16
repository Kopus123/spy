extends RefCounted
## Word memory: how well you know each Korean word the workers use, and when it should come back. (Spec: the board
## "Fortress · Letters algorithm", charts 3 and 4.) Letters owns one: it tells it what each letter showed, and asks it which
## lines are worth saying again.
## A word has a strength, 0 to 5, and a wait, counted in events on site. The wait doubles with each strength, varies a
## little so words learned together drift apart, and never ends: a word you know well still comes back, only rarely.
## Once its wait is over a word is due, and it gets later with every event until it's used. Words are compared by how many
## events late they are, not by how many times their wait: that way weak words still come first (their waits are short),
## but can't keep the ones you know well away for good (measured: hundreds of events, the other way).

const TOP := 5                      # the strongest a word gets
const LOOKED_UP := 2                # a word you had to look up is no stronger than this
const SURE := 3                     # from here on, a word isn't the first suspect when a fact is wrong
const FIRST_WAIT := 2.0             # events; doubles with each strength
const VARY := 0.25                  # each wait is up to this much shorter or longer

var words := {}                     # Korean word → {strength, since: the event count when its wait began, wait: in events}
var rng := RandomNumberGenerator.new()


func late(word: String, now: int) -> float:   # how many events late the word is: 0 when it's just due, less before that, and for a word you've never written about
	if not words.has(word): return -INF
	return float(now - int(words[word].since)) - float(words[word].wait)


func pull(the_words: Array, now: int) -> float:   # how much a line with these words is worth saying: how late its due words are, added up
	var sum := 0.0
	for word in the_words:
		var n := late(word, now)
		if n >= 0.0: sum += n + 1.0
	return sum


func settle(facts: Array, tapped: Array, now: int) -> void:   # a letter is done. facts: [{mark: "right" / "right_late" / "wrong", words: its words, got: the ones you clearly got}]
	var due := {}; var was := {}   # how each word stood before this letter (a new word counts as due, with no strength yet)
	for f in facts:
		for word in f.words:
			if due.has(word): continue
			due[word] = not words.has(word) or late(word, now) >= 0.0
			was[word] = int(words[word].strength) if words.has(word) else -1
			if not words.has(word): words[word] = {"strength": 0, "since": now, "wait": FIRST_WAIT}
	for word in tapped:
		if due.has(word) and int(words[word].strength) > LOOKED_UP: words[word].strength = LOOKED_UP
	var right := {}; var late := {}
	for f in facts:
		if f.mark == "right":
			for word in f.words:
				if not right.has(word) and due[word] and not word in tapped: words[word].strength = mini(TOP, int(words[word].strength) + 1)
				right[word] = true
		elif f.mark == "right_late":
			for word in f.words: late[word] = true
	for f in facts:
		if f.mark != "wrong": continue
		for word in _missed(f, right): words[word].strength = 0
	for word in due:
		if not due[word] and int(words[word].strength) == int(was[word]): continue   # (seen early: its wait goes on)
		var wait := FIRST_WAIT * pow(2.0, int(words[word].strength)) * (0.5 if late.has(word) and not right.has(word) else 1.0)
		words[word].since = now; words[word].wait = maxf(1.0, wait * rng.randf_range(1.0 - VARY, 1.0 + VARY))


func _missed(f: Dictionary, right: Dictionary) -> Array:   # a wrong fact: the words you most likely didn't know
	var suspects: Array = f.words.filter(func(w): return not w in f.got)   # (none left: you knew the words, it went wrong some other way, like a "not")
	var unsure: Array = suspects.filter(func(w): return int(words[w].strength) < SURE and not right.has(w))
	return suspects if unsure.is_empty() else unsure


func to_save() -> Dictionary:
	return words


func from_save(d: Dictionary) -> void:
	words = d.duplicate(true)
