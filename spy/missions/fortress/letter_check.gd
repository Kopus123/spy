extends RefCounted
## Letter check: does a letter in English say what a worker told you? (You relay it to your partner in America; see
## letters.gd.) No AI: each line's facts list the English that counts for them and against them (letters.json, from the
## user's doc), and this reads the letter the way a careful reader would, for just those facts:
## - word families: endings come off (pounding, pounded, pounds → pound), irregular forms meet (broke → break), number
##   words become digits, "till" is "until";
## - typos: a scrambled -ing or -ed comes off too ("poundnig"), and a word close to one the facts use is read as that
##   one: one letter off from six letters up, two from nine ("hamer" → "hammer"). Never in shorter words ("found" isn't
##   "pound"), never when two fit as well, and never to a word that's only in wrong answers (a guess mustn't cost you);
## - small words don't matter (the, a, they, was...), and a phrase's words may come in any order, close together
##   ("the layers were thin" = "thin layers");
## - negation turns a phrase round ("didn't pound", "no layers"), within its own clause: a full stop, a comma, "but",
##   "and", "because" end it, and two negatives cancel;
## - a phrase that counts against wins over a shorter one inside it ("thick layer" isn't "layer").
## - a phrase that's right for one fact and wrong for another (two lines in one letter) counts for the fact whose topic
##   is nearest in that sentence; with no topic to tell them apart, both facts are "both".
## Each fact comes out "right", "wrong", "both" (said both ways), "unclear" (a word this doesn't know, next to the fact's
## topic or one letter off the fact's own word) or "left_out". Your partner asks about the last three instead of guessing,
## so a letter that's only hard to read is never marked wrong. (Spec: the board "Fortress · Letters algorithm", charts 1 and 5.)
## Limits: it knows each fact's listed words only (another way of saying it gets added in the doc, and its right
## letters are tested); a wrong detail outside the facts isn't noticed.

const STOP := ["a", "an", "the", "of", "to", "in", "on", "at", "by", "for", "from", "with", "as", "into", "onto", "it", "its",
	"they", "them", "their", "we", "us", "our", "he", "him", "his", "she", "her", "i", "me", "my", "you", "your", "this", "that",
	"these", "those", "there", "here", "is", "are", "was", "were", "be", "been", "being", "am", "do", "does", "did", "have", "has",
	"had", "will", "would", "shall", "should", "can", "could", "may", "might", "must", "just", "really", "very", "quite", "like",
	"what", "which", "who", "how", "said", "says", "say", "told", "tell", "tells", "dear", "henry"]
const NEG := ["not", "no", "never", "nothing", "nor", "without", "neither", "none", "hardly", "barely"]
const ENDS := ["|", "."]             # what words() puts where a clause ends, and where a sentence does
const BREAK := ["but", "because", "and", "then", "so", "although", "though", "however", "while", "whereas", "also", "instead"]
const CONTRACT := [["won't", "will not"], ["can't", "can not"], ["cannot", "can not"], ["shan't", "shall not"], ["n't", " not"],
	["'re", ""], ["'ve", ""], ["'ll", ""], ["'d", ""], ["'s", ""], ["'m", ""], ["'", ""]]
const SAME := {"till": "until", "til": "until", "untill": "until",
	"dont": "not", "doesnt": "not", "didnt": "not", "isnt": "not", "arent": "not", "wasnt": "not", "werent": "not", "wont": "not", "cant": "not", "cannot": "not", "couldnt": "not", "shouldnt": "not", "wouldnt": "not", "hasnt": "not", "havent": "not", "aint": "not"}   # (typed without the apostrophe, as on a phone)
const IRREGULAR := {"broke": "break", "broken": "break", "built": "build", "laid": "lay", "threw": "throw", "thrown": "throw",
	"dug": "dig", "fell": "fall", "fallen": "fall", "went": "go", "gone": "go", "made": "make", "rang": "ring", "rung": "ring",
	"sank": "sink", "sunk": "sink", "struck": "strike", "kept": "keep", "beaten": "beat", "men": "man", "feet": "foot",
	"thicker": "thick", "thinner": "thin", "harder": "hard", "deeper": "deep", "began": "begin", "begun": "begin", "got": "get",
	"gave": "give", "given": "give", "took": "take", "taken": "take", "stood": "stand", "held": "hold", "wove": "weave", "woven": "weave"}
const NUMBERS := {"zero": 0, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
	"ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16, "seventeen": 17,
	"eighteen": 18, "nineteen": 19, "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70,
	"eighty": 80, "ninety": 90, "hundred": 100, "dozen": 12}
const PLAIN := ["put", "puts", "thing", "things", "something", "anything", "everything", "stuff", "some", "any", "all", "every", "each", "more", "much", "many", "other", "another",
	"make", "makes", "made", "use", "uses", "used", "using", "get", "gets", "got", "go", "goes", "going", "went", "come", "comes", "came", "take", "takes", "took", "keep", "keeps", "kept",
	"work", "works", "worked", "way", "time", "now", "here", "well", "good", "always", "only", "need", "needs", "want", "wants", "know", "think", "explained", "explains", "called", "about",
	"if", "when", "where", "why", "before", "after", "again", "or", "out", "up", "down", "over", "off", "one", "ones", "big", "new", "old",
	"mason", "stonemason", "foreman", "general", "worker", "workers", "crew", "people", "men", "man", "korean", "koreans", "partner", "hello", "sir"]   # everyday words: on their own they say nothing about a fact, so they don't make it "unclear"
const SCRAMBLED := ["nig", "ign", "gni", "gin", "ngi", "in", "ng", "ig", "de"]   # -ing and -ed as fingers slip on them (only taken off when a word the facts use is left)
const BESIDE := 2                   # an unknown word this close to the fact's topic is about it ("tamp the earth"), plain words aside
const NEAR := 4                     # how far back a "not" reaches to the phrase it turns round
const SPREAD := 2                   # small gaps allowed inside a phrase ("thin even layers")


static func check(letter: String, facts: Array, known := {}) -> Dictionary:   # fact name → its mark
	var got := read(letter, facts, known)
	var out := {}
	for n in facts.size(): out[facts[n].name] = got[n].mark
	return out


static func vocab(facts: Array) -> Dictionary:   # every word root these facts use → true if it's only in wrong answers. Made once for all the lines, and passed to read()
	var out := {}
	for f in facts:
		for p in f.get("against", []):
			for w in words(String(p)):
				if not w in ENDS and not out.has(w): out[w] = true
		for p in f.counts + f.get("topic", []):
			for w in words(String(p)):
				if not w in ENDS: out[w] = false
	return out


static func read(letter: String, facts: Array, known := {}) -> Array:   # each fact, in order: {mark, said: the word roots of whatever was wrong}
	if known.is_empty(): known = vocab(facts)
	var toks := words(letter, known)
	var found: Array = []   # per fact: [counts said, against said]
	for f in facts: found.append([_all(toks, f.counts), _all(toks, f.get("against", []))])
	var kept: Array = []
	for n in facts.size(): kept.append([0, 1].map(func(side): return found[n][side].filter(func(m): return not _inside(m, _others(found, n, side)))))   # "layer" inside "thick layer": it isn't this; "few … time" inside "a few inches at a time" (another fact's): it isn't that
	var clash := _share_out(toks, facts, kept)
	var out: Array = []
	for n in facts.size():
		var c: Array = kept[n][0]; var a: Array = kept[n][1]
		var bad: Array = a.filter(func(m): return not m.neg) + c.filter(func(m): return m.neg)
		var yes := c.any(func(m): return not m.neg)
		var said: Array = []
		for m in bad:
			for i in m.used: said.append(toks[i])
		var mark := "both" if clash.has(n) or (yes and not bad.is_empty()) else "right" if yes else "wrong" if not bad.is_empty() else "unclear" if _unknown(toks, facts[n], known) else "left_out"
		out.append({"mark": mark, "said": said})
	return out


static func _share_out(toks: Array, facts: Array, kept: Array) -> Dictionary:   # a phrase that's wrong for one fact and right for another: only the fact it's about keeps it. → the facts nobody can tell apart
	var clash := {}; var drop: Array = []
	for n in facts.size():
		for m in kept[n][1]:
			for g in facts.size():
				if g == n: continue
				for k in kept[g][0]:
					if k.used != m.used: continue
					var dn := _topic_gap(toks, m.used, facts[n]); var dg := _topic_gap(toks, m.used, facts[g])
					if dn == dg: clash[n] = true; clash[g] = true
					elif dn < dg: drop.append([g, 0, k])
					else: drop.append([n, 1, m])
	for d in drop: kept[d[0]][d[1]].erase(d[2])
	return clash


static func _topic_gap(toks: Array, used: Array, fact: Dictionary) -> int:   # how far the fact's topic is from these words, in their sentence (a comma counts as far; 999: not there)
	var topic := _roots(fact.get("topic", [])); var best := 999
	for dir in [-1, 1]:
		var j: int = used.min() if dir < 0 else used.max(); var gap := 0
		while j >= 0 and j < toks.size() and toks[j] != ".":
			if toks[j] in topic: best = mini(best, gap); break
			gap += 10 if toks[j] == "|" else 1; j += dir
	return best


static func _unknown(toks: Array, fact: Dictionary, known: Dictionary) -> bool:   # you said something about this fact, in a word this doesn't know
	var topic := _roots(fact.get("topic", [])); var own := _roots(fact.counts).filter(func(w): return w.length() >= 4)
	for i in toks.size():
		var t: String = toks[i]
		if t in ENDS or known.has(t) or t in NEG or t.is_valid_int() or _is_plain(t): continue
		if own.any(func(w): return changes(t, w) == 1): return true
		for dir in [-1, 1]:
			var j: int = i + dir; var steps := 0
			while j >= 0 and j < toks.size() and not toks[j] in ENDS and steps < BESIDE:
				if toks[j] in topic: return true
				if not _is_plain(toks[j]): steps += 1
				j += dir
	return false


static func _roots(phrases: Array) -> Array:
	var out: Array = []
	for p in phrases: out.append_array(words(String(p)).filter(func(w): return not w in ENDS))
	return out


static var _plain := {}
static func _is_plain(root: String) -> bool:
	if _plain.is_empty():
		for w in PLAIN: _plain[w] = true; _plain[stem(w)] = true
	return _plain.has(root)


static func _others(found: Array, n: int, side: int) -> Array:   # every phrase said except this fact's own on this side
	var out: Array = []
	for k in found.size():
		for s in 2:
			if k != n or s != side: out.append_array(found[k][s])
	return out


static func _inside(m: Dictionary, others: Array) -> bool:   # m's words are all part of longer phrases said on the other side
	var cover := {}
	for o in others:
		if o.used.any(func(i): return i in m.used):
			for i in o.used: cover[i] = true
	return m.used.all(func(i): return cover.has(i)) and cover.size() > m.used.size()


static func words(text: String, known := {}) -> Array:   # the letter as word roots, "|" where a clause ends and "." where a sentence does; with known words (vocab), typos fixed to them
	var t := text.to_lower().replace("’", "'").replace("‘", "'")
	for c in CONTRACT: t = t.replace(c[0], c[1])
	var raw: Array = []
	var cur := ""
	for ch in t:
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"): cur += ch
		else:
			if cur != "": raw.append(cur); cur = ""
			if ch in ".!?\n": raw.append(".")
			elif ch in ",;:()-–—": raw.append("|")
	if cur != "": raw.append(cur)
	var out: Array = []
	for w in raw:
		w = SAME.get(w, w)
		if w in ENDS or w in BREAK:
			if out.is_empty(): continue
			if not out.back() in ENDS: out.append("." if w == "." else "|")
			elif w == ".": out[-1] = "."
			continue
		if w in STOP: continue
		if NUMBERS.has(w):   # "twenty five" → 25, "two hundred" → 200
			var n: int = NUMBERS[w]
			if not out.is_empty() and str(out.back()).is_valid_int():
				var last := int(out.back())
				if n == 100 or n == 12: out[-1] = str(last * n); continue
				if last % 10 == 0 and last >= 20 and last < 100 and n < 10: out[-1] = str(last + n); continue
			out.append(str(n)); continue
		out.append(stem(w) if known.is_empty() else _meant(w, known))
	return out


static func _meant(w: String, known: Dictionary) -> String:   # a word's root, or the one the facts use that it's a typo of
	var r := stem(w)
	if known.has(r) or w in NEG or r.is_valid_int() or _is_plain(w): return r
	for tail in SCRAMBLED:
		if w.length() - tail.length() >= 3 and w.ends_with(tail):
			var base := stem(w.left(-tail.length()) + "ing")
			if known.has(base): return base
	var best := 99; var who := r; var tie := false
	for k in known:
		var n := maxi(r.length(), k.length())
		if n < 6 or k in NEG or k.is_valid_int() or absi(r.length() - k.length()) > 2: continue   # (short words get no second guess)
		var d := changes(r, k)
		if d > (1 if n < 9 else 2) or d > best: continue
		tie = d == best; best = d; who = k
	return r if tie or known.get(who, false) else who


static func changes(a: String, b: String) -> int:   # how many letters to change, add, drop or swap with the next one to turn a into b (edit distance)
	var prev2: Array = []; var prev: Array = range(b.length() + 1)
	for i in range(1, a.length() + 1):
		var row: Array = [i]
		for j in range(1, b.length() + 1):
			var d: int = mini(mini(int(prev[j]), int(row[j - 1])) + 1, int(prev[j - 1]) + (0 if a[i - 1] == b[j - 1] else 1))
			if i > 1 and j > 1 and a[i - 1] == b[j - 2] and a[i - 2] == b[j - 1]: d = mini(d, int(prev2[j - 2]) + 1)
			row.append(d)
		prev2 = prev; prev = row
	return prev[b.length()]


static func stem(w: String) -> String:   # a word's root: the same for every form of it (it needn't be a real word, only the same each time)
	var was := ""
	while w != was:   # (again until nothing comes off: "springs" → "spring" → "spr", like "spring" itself)
		was = w; w = _strip(w)
	return w


static func _strip(w: String) -> String:   # one ending off
	if IRREGULAR.has(w): return IRREGULAR[w]
	elif w.length() > 4:
		if w.ends_with("ies") or w.ends_with("ied"): w = w.left(-3) + "y"
		elif w.ends_with("ing"): w = _undouble(w.left(-3))
		elif w.ends_with("ed") and w.length() > 4: w = _undouble(w.left(-2))
		elif w.ends_with("sses"): w = w.left(-2)
		elif w.ends_with("ches") or w.ends_with("shes") or w.ends_with("xes") or w.ends_with("zes"): w = w.left(-2)
		elif w.ends_with("ly"): w = w.left(-2)
		elif w.ends_with("s") and not (w.ends_with("ss") or w.ends_with("us") or w.ends_with("is")): w = w.left(-1)
	elif w.length() == 4 and w.ends_with("s") and not (w.ends_with("ss") or w.ends_with("us") or w.ends_with("is")): w = w.left(-1)
	if w.length() > 3 and w.ends_with("e"): w = w.left(-1)   # (use / used / using all come to "us")
	return w


static func _undouble(w: String) -> String:   # ramm → ram, stopp → stop (but fill, pass, buzz stay)
	if w.length() > 2 and w.right(1) == w.substr(w.length() - 2, 1) and not w.right(1) in ["l", "s", "z", "e", "o"]: return w.left(-1)
	return w


static func _all(toks: Array, phrases: Array) -> Array:   # every place one of these phrases is said: [{used: [token indexes], neg}]
	var out: Array = []
	var seen := {}
	for p in phrases:
		var pw := words(String(p)).filter(func(x): return not x in ENDS)
		if pw.is_empty(): continue
		for i in toks.size():
			var used := _at(toks, i, pw)
			if used.is_empty(): continue
			var key := str(used)
			if seen.has(key): continue
			seen[key] = true
			out.append({"used": used, "neg": _negated(toks, used)})
	return out


static func _at(toks: Array, i: int, pw: Array) -> Array:   # the phrase's words, starting at token i, all within a short stretch of one clause (any order)
	if not toks[i] in pw: return []
	var used: Array = []
	var free := pw.duplicate()
	var j := i
	while j < toks.size() and j < i + pw.size() + SPREAD and not toks[j] in ENDS:
		for k in free.size():
			if toks[j] == free[k]: used.append(j); free.remove_at(k); break
		if free.is_empty(): return used
		j += 1
	return []


static func _negated(toks: Array, used: Array) -> bool:   # an odd number of "not"s just before the phrase, or inside it, in its clause
	var n := 0
	var j: int = used.min() - 1
	while j >= 0 and j >= used.min() - NEAR and not toks[j] in ENDS:
		if toks[j] in NEG: n += 1
		j -= 1
	for k in range(used.min(), used.max() + 1):
		if not k in used and toks[k] in NEG: n += 1
	return n % 2 == 1
