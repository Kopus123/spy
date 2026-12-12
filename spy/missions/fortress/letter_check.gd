extends RefCounted
## Letter check: does a letter in English say what a worker told you? (You relay it to your partner in America; see
## letters.gd.) No AI: each line's facts list the English that counts for them and against them (letters.json, from the
## user's doc), and this reads the letter the way a careful reader would, for just those facts:
## - word families: endings come off (pounding, pounded, pounds → pound), irregular forms meet (broke → break), number
##   words become digits, "till" is "until", and a one-letter typo in a long word (six letters or more) still counts;
## - small words don't matter (the, a, they, was...), and a phrase's words may come in any order, close together
##   ("the layers were thin" = "thin layers");
## - negation turns a phrase round ("didn't pound", "no layers"), within its own clause: a full stop, a comma, "but",
##   "and", "because" end it, and two negatives cancel;
## - a phrase that counts against wins over a shorter one inside it ("thick layer" isn't "layer").
## Each fact comes out right, wrong, missing (not said) or unclear (said both ways). Your partner asks about missing and
## unclear ones instead of guessing, so a letter that's only hard to read is never marked wrong.
## Limits: it knows each fact's listed words only (another way of saying it gets added in the doc, and its right
## letters are tested); a wrong detail outside the facts isn't noticed.

const STOP := ["a", "an", "the", "of", "to", "in", "on", "at", "by", "for", "from", "with", "as", "into", "onto", "it", "its",
	"they", "them", "their", "we", "us", "our", "he", "him", "his", "she", "her", "i", "me", "my", "you", "your", "this", "that",
	"these", "those", "there", "here", "is", "are", "was", "were", "be", "been", "being", "am", "do", "does", "did", "have", "has",
	"had", "will", "would", "shall", "should", "can", "could", "may", "might", "must", "just", "really", "very", "quite", "like",
	"what", "which", "who", "how", "said", "says", "say", "told", "tell", "tells", "dear", "josiah"]
const NEG := ["not", "no", "never", "nothing", "nor", "without", "neither", "none", "hardly", "barely"]
const BREAK := ["but", "because", "and", "then", "so", "although", "though", "however", "while", "whereas", "also", "instead"]
const CONTRACT := [["won't", "will not"], ["can't", "can not"], ["cannot", "can not"], ["shan't", "shall not"], ["n't", " not"],
	["'re", ""], ["'ve", ""], ["'ll", ""], ["'d", ""], ["'s", ""], ["'m", ""], ["'", ""]]
const SAME := {"till": "until", "til": "until", "untill": "until"}
const IRREGULAR := {"broke": "break", "broken": "break", "built": "build", "laid": "lay", "threw": "throw", "thrown": "throw",
	"dug": "dig", "fell": "fall", "fallen": "fall", "went": "go", "gone": "go", "made": "make", "rang": "ring", "rung": "ring",
	"sank": "sink", "sunk": "sink", "struck": "strike", "kept": "keep", "beaten": "beat", "men": "man", "feet": "foot",
	"thicker": "thick", "thinner": "thin", "harder": "hard", "deeper": "deep", "began": "begin", "begun": "begin", "got": "get",
	"gave": "give", "given": "give", "took": "take", "taken": "take", "stood": "stand", "held": "hold", "wove": "weave", "woven": "weave"}
const NUMBERS := {"zero": 0, "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9,
	"ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16, "seventeen": 17,
	"eighteen": 18, "nineteen": 19, "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70,
	"eighty": 80, "ninety": 90, "hundred": 100, "dozen": 12}
const NEAR := 4                     # how far back a "not" reaches to the phrase it turns round
const SPREAD := 2                   # small gaps allowed inside a phrase ("thin even layers")


static func check(letter: String, facts: Array) -> Dictionary:   # fact name → "right" / "wrong" / "missing" / "unclear"
	var toks := words(letter)
	var found: Array = []   # per fact: [counts said, against said]
	for f in facts: found.append([_all(toks, f.counts), _all(toks, f.get("against", []))])
	var out := {}
	for n in facts.size():
		var c: Array = found[n][0].filter(func(m): return not _inside(m, _others(found, n, 0)))   # "layer" inside "thick layer": it isn't this
		var a: Array = found[n][1].filter(func(m): return not _inside(m, _others(found, n, 1)))   # "few … time" inside "a few inches at a time" (another fact's): it isn't that
		var yes := c.any(func(m): return not m.neg)
		var no := a.any(func(m): return not m.neg) or c.any(func(m): return m.neg)
		out[facts[n].name] = "unclear" if yes and no else "right" if yes else "wrong" if no else "missing"
	return out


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


static func words(text: String) -> Array:   # the letter as word roots, "|" where a clause ends
	var t := text.to_lower().replace("’", "'").replace("‘", "'")
	for c in CONTRACT: t = t.replace(c[0], c[1])
	var raw: Array = []
	var cur := ""
	for ch in t:
		if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9"): cur += ch
		else:
			if cur != "": raw.append(cur); cur = ""
			if ch in ".,;:!?()\n-–—": raw.append("|")
	if cur != "": raw.append(cur)
	var out: Array = []
	for w in raw:
		w = SAME.get(w, w)
		if w == "|" or w in BREAK:
			if not out.is_empty() and out.back() != "|": out.append("|")
			continue
		if w in STOP: continue
		if NUMBERS.has(w):   # "twenty five" → 25, "two hundred" → 200
			var n: int = NUMBERS[w]
			if not out.is_empty() and str(out.back()).is_valid_int():
				var last := int(out.back())
				if n == 100 or n == 12: out[-1] = str(last * n); continue
				if last % 10 == 0 and last >= 20 and last < 100 and n < 10: out[-1] = str(last + n); continue
			out.append(str(n)); continue
		out.append(stem(w))
	return out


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
		var pw := words(String(p)).filter(func(x): return x != "|")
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
	if toks[i] == "|" or not pw.any(func(x): return same(toks[i], x)): return []
	var used: Array = []
	var free := pw.duplicate()
	var j := i
	while j < toks.size() and j < i + pw.size() + SPREAD and toks[j] != "|":
		for k in free.size():
			if same(toks[j], free[k]): used.append(j); free.remove_at(k); break
		if free.is_empty(): return used
		j += 1
	return []


static func _negated(toks: Array, used: Array) -> bool:   # an odd number of "not"s just before the phrase, or inside it, in its clause
	var n := 0
	var j: int = used.min() - 1
	while j >= 0 and j >= used.min() - NEAR and toks[j] != "|":
		if toks[j] in NEG: n += 1
		j -= 1
	for k in range(used.min(), used.max() + 1):
		if not k in used and toks[k] in NEG: n += 1
	return n % 2 == 1


static func same(a: String, b: String) -> bool:   # the same word, or a one-letter slip in a long one ("hamer" for "hammer"; not in short ones: "found" isn't "pound")
	if a == b: return true
	if a.length() < 6 or b.length() < 6 or absi(a.length() - b.length()) > 1 or a in NEG or b in NEG or a.is_valid_int() or b.is_valid_int(): return false
	return _one_off(a, b)


static func _one_off(a: String, b: String) -> bool:   # one letter changed, added or dropped
	if a.length() > b.length(): var t := a; a = b; b = t
	var i := 0
	while i < a.length() and a[i] == b[i]: i += 1
	if a.length() == b.length(): return a.substr(i + 1) == b.substr(i + 1)
	return a.substr(i) == b.substr(i + 1)
