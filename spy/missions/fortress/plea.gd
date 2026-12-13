extends Node
## Pleading to the King for more money (the user's design: the council's budget is less than the whole fortress
## costs; you ride to Hanyang when you need more, and he can refuse, or grow angry if you ask too often).
## The site owns the plea's state (this node, saved with the site; its time is the site's calendar); the court scene is where it happens. Going: the site
## saves, go() puts what the King will weigh in `trip`, and the court opens on the plea. There you plead in Korean;
## judge() decides; the court puts the verdict in `back` and returns; the site, loading again, collect()s it.
## (Static, so they outlive the change of scene. If the game is closed at court, nothing was granted: the site's save
## is from before the ride.)
##
## What the King weighs, the way a king would:
## - how much you really lack: what's left of the plan to build, less the money you still have. Asking with plenty
##   left, or before anything's been built, gets nothing;
## - waste: what was thrown away (fines, wrong orders, what fell) against what's been spent: the more, the less he trusts you;
## - your plea: a sum he can understand (digits, or Korean numbers like 십만), and, once the user has written them in the
##   doc, words giving a reason and words that address him properly (plea.json);
## - asking far more than you lack: he gives less, and it angers him;
## - how often: again too soon, and he's angered and refuses; angered twice, he won't hear you until it cools;
## - an attack beaten off pleases him (war.gd): his anger goes, and he trusts you a little more each time.

signal changed                              # something to save

const Lines = preload("res://core/lines.gd")
const Treasury = preload("res://missions/fortress/treasury.gd")
const SOON := 900.0                         # site seconds before asking again doesn't anger him
const COOL := 2400.0                        # site seconds for his anger to ease by one
const FIRST_WORK := 0.1                     # of the council's budget spent on the work before he'll hear a plea

static var trip := {}                       # going to court: what he weighs (set by go(), read by the court)
static var back := {}                       # coming back: his verdict (set by the court, read by collect())

var now: Callable                           # → the site's clock (calendar.gd), in site seconds
var last_at := -1.0e9                       # when you last pleaded
var angry_at := -1.0e9                      # when a visit last displeased him (his anger eases from the later of the two)
var anger := 0                              # 0 calm, 1 displeased, 2 won't hear you
var favour := 0                             # attacks beaten off: each makes him trust you a little more
var pleas: Array = []                       # [[clock, asked, granted, verdict]]
var treasury: Treasury
var left_to_build: Callable                 # → what the rest of the plan would cost
var budget := 0                             # the council's budget


func setup(money: Treasury, left: Callable, council_budget: int, clock: Callable) -> void:
	treasury = money; left_to_build = left; budget = council_budget; now = clock


func tick() -> void:
	if anger > 0 and float(now.call()) - maxf(last_at, angry_at) > COOL * anger: anger -= 1; changed.emit()


func go() -> Dictionary:   # what the King will weigh, for the court
	trip = {"money": treasury.money(), "left": int(left_to_build.call()), "spent": treasury.spent, "wasted": treasury.wasted,
		"budget": budget, "since": float(now.call()) - last_at, "anger": anger, "favour": favour, "pleas": pleas.size()}
	return trip


func please() -> void:   # an attack was beaten off: he's pleased with you
	anger = 0; favour += 1; changed.emit()


func displease() -> void:   # the King wasn't pleased at a visit: pleas are harder for a while, and he trusts you a little less
	anger = mini(anger + 1, 2); angry_at = float(now.call()); favour = maxi(0, favour - 1); changed.emit()


func collect() -> String:   # back from court: what he granted comes in. Returns the verdict ("" if you weren't at court)
	if back.is_empty(): return ""
	var v: Dictionary = back; back = {}; trip = {}
	if int(v.granted) > 0: treasury.grant(int(v.granted))
	last_at = float(now.call()); anger = int(v.anger)
	pleas.append([last_at, int(v.asked), int(v.granted), String(v.verdict)])
	changed.emit()
	return String(v.verdict)


static func judge(t: Dictionary, asked: int, has_reason: bool, polite: bool, words: Dictionary) -> Dictionary:   # → {verdict, granted, asked, anger}
	var anger: int = t.anger
	var lack: int = maxi(0, int(t.left) - int(t.money))
	var out := {"asked": asked, "granted": 0, "anger": anger}
	if anger >= 2: out["verdict"] = "angry"; return out
	if float(t.since) < SOON: out["verdict"] = "too_soon"; out["anger"] = anger + 1; return out
	if int(t.spent) < roundi(int(t.budget) * FIRST_WORK): out["verdict"] = "no_work"; return out
	if asked <= 0: out["verdict"] = "no_amount"; return out
	if lack <= 0: out["verdict"] = "enough"; return out
	var trust := clampf(1.0 - 2.0 * float(t.wasted) / maxf(float(t.spent), 1.0) + 0.1 * int(t.get("favour", 0)), 0.2, 1.0)   # (a fifth wasted: he gives 60%; each attack beaten off wins back a tenth)
	var argued := 1.0
	if not words.get("reason", []).is_empty(): argued -= 0.0 if has_reason else 0.25   # (once the user's words are in: no reason given, a quarter less)
	if not words.get("polite", []).is_empty(): argued -= 0.0 if polite else 0.25
	var greedy := asked > lack * 3 / 2
	var g := float(lack if greedy else mini(asked, lack)) * trust * argued * (0.5 if greedy else 1.0)
	out["granted"] = int(floor(g / 1000.0)) * 1000   # (in thousands of 냥)
	if greedy: out["anger"] = anger + 1
	out["verdict"] = "greedy" if greedy else "wasteful" if trust < 0.75 else "granted" if out["granted"] >= asked else "part"
	if out["granted"] <= 0: out["verdict"] = "wasteful"
	return out


static func english(v: Dictionary, t: Dictionary) -> String:   # what he decided, for a player who skips the Korean
	var g := Treasury.fmt(int(v.granted)); var a := Treasury.fmt(int(v.asked))
	match String(v.verdict):
		"granted": return "The King grants all %s냥." % g
		"part": return "The King grants %s냥 of the %s냥 you asked for: what he thinks you really lack." % [g, a]
		"greedy": return "You asked for far more than you lack. Displeased, the King grants only %s냥." % g
		"wasteful":
			var pct := roundi(100.0 * float(t.wasted) / maxf(float(t.spent), 1.0))
			return "%d%% of what's been spent was wasted. The King %s." % [pct, "grants only %s냥" % g if int(v.granted) > 0 else "gives nothing"]
		"too_soon": return "You were here not long ago. The King is displeased and gives nothing."
		"angry": return "The King is angry and won't hear you. Let some time pass."
		"no_work": return "Little has been built yet. The King wants to see work before he gives more."
		"enough": return "You still have enough to build the rest of your plan. The King gives nothing."
		"no_amount": return "He couldn't tell how much you're asking for. Say a sum with 냥 (digits or Korean numbers)."
	return ""


static func amount(text: String) -> int:   # the biggest sum in the plea: digits ("120000", "120,000", "12만") or Korean numbers ("십이만", "오만 오천")
	var t := text.replace(",", "")
	var re := RegEx.new(); re.compile("[0-9일이삼사오육칠팔구십백천만억 ]+")
	var best := 0
	for m in re.search_all(t):
		var toks: Array = Array(m.get_string().split(" ", false)).filter(func(w): return _counts(w))   # (이, 사, 오 alone are ordinary syllables: 돈이, 사람)
		if toks.size() == 1 and String(toks[0]).length() == 1 and not t.substr(m.get_end()).strip_edges().begins_with("냥"): continue   # (만 alone is "only", 다만 "but"; 만 냥 is a sum)
		best = maxi(best, _value("".join(toks)))
	return best


static func _counts(w: String) -> bool:   # a word that's part of a number: it has a digit or a unit in it
	for ch in w:
		if (ch >= "0" and ch <= "9") or ch in ["십", "백", "천", "만", "억"]: return true
	return false


static func _value(w: String) -> int:   # "십이만오천" → 125000, "12만" → 120000
	var digits := {"일": 1, "이": 2, "삼": 3, "사": 4, "오": 5, "육": 6, "칠": 7, "팔": 8, "구": 9}
	var small := {"십": 10, "백": 100, "천": 1000}
	var big := {"만": 10000, "억": 100000000}
	var total := 0; var part := 0; var num := 0; var last := 100000
	var i := 0
	while i < w.length():
		var ch := w[i]
		if ch >= "0" and ch <= "9":
			var j := i
			while j < w.length() and w[j] >= "0" and w[j] <= "9": j += 1
			num = int(w.substr(i, j - i)); i = j; continue
		if digits.has(ch): num = digits[ch]
		elif small.has(ch):
			if int(small[ch]) >= last: return 0   # (천천히 is "slowly": units only ever come down, 천 then 백 then 십)
			part += (num if num > 0 else 1) * int(small[ch]); num = 0; last = small[ch]
		elif big.has(ch): total += maxi(part + num, 1) * int(big[ch]); part = 0; num = 0; last = 100000
		i += 1
	return total + part + num


func to_save() -> Dictionary:
	return {"plea": {"last_at": last_at, "angry_at": angry_at, "anger": anger, "favour": favour, "pleas": pleas}}


func from_save(sv: Dictionary) -> void:
	var d: Dictionary = sv.get("plea", {})
	last_at = float(d.get("last_at", -1.0e9)); angry_at = float(d.get("angry_at", -1.0e9)); anger = int(d.get("anger", 0)); favour = int(d.get("favour", 0)); pleas = d.get("pleas", [])
