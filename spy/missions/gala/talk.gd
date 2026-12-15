## The gala's conversations: what each person thinks of you, as numbers, and (later) what they say next.
## No scene here: the party asks, then plays the line and shows the tiles. The board "Gala · how a conversation
## runs" is the design; the numbers to tune are in talk.json.
## Each person's picture of you (`pic`) holds, besides what the party tracks (met, told, doubt…):
##   keen   how keen they are to keep talking: starts by role, -1 an exchange, +1 for news they wanted (cap: start + 2)
##   like   0-3: 2 or more and they've taken to you (they vouch for you, walk with you…)
##   trust  0-3: what they'll tell you
const Lines = preload("res://core/lines.gd")

static var D: Dictionary = Lines.data("talk")


static func _start(what: String, role: String) -> int:
	var t: Dictionary = D.start[what]
	return t.get(role, t.get("guest", 0))


static func new_pic(role: String) -> Dictionary:   # a stranger's picture of you
	return {"met": false, "told": [], "second": [], "wary": false, "doubt": 0, "checked": false, "told_sec": false, "vouched": false, "asked": [], "concern": {},
		"keen": _start("keen", role), "keen0": _start("keen", role), "like": _start("like", role), "trust": _start("trust", role),
		"said": [], "talked": [], "meant": [], "rude": false}   # lines they've said to you tonight · subjects you've talked about · subjects they asked what you meant


static func likes(pic: Dictionary) -> bool:   # they've taken to you
	return pic.like >= 2


static func warm(pic: Dictionary) -> void:   # you answered well: they like you a little more and trust you more
	pic.like = mini(pic.like + 1, 3); pic.trust = mini(pic.trust + 1, 3)


static func cool(pic: Dictionary) -> void:   # something about you looked odd: whatever they'd warmed to is gone
	pic.like = mini(pic.like, 1); pic.trust = maxi(pic.trust - 1, 0)


static func exchange(pic: Dictionary, wanted := false) -> void:   # after each exchange: a little less keen, unless you told them something they wanted to know
	pic.keen = mini(pic.keen - 1 + (1 if wanted else 0), pic.keen0 + D.points.keen_cap)

# ---------------------------------------------------------------- their move: say something, wait for you, or leave

const STAFF := ["security", "guard", "bartender"]   # they don't walk off when they doubt you: they check you instead
const ANSWERS := {"name": "name", "job": "job", "from": "from", "host": "invited"}   # your questions (b_<k>) and the subject each is about
static var _all: Array = []


static func _with(l: Dictionary) -> Dictionary:   # a line, with what its kind holds unless it says otherwise
	var out: Dictionary = D.kinds.get(l.kind, {}).duplicate()
	out.merge(l, true)
	for k in ["who", "when", "about", "tone"]: if not out.has(k): out[k] = "anyone" if k == "who" else ""
	for k in ["wants", "repeat"]: if not out.has(k): out[k] = false
	return out


static func lines() -> Array:   # every line someone could say to you in a conversation, each with what it holds (the Korean stays where it already lives)
	if _all: return _all
	var gala := Lines.data("gala")
	for f in Lines.data("cover").facts:
		for i in f.qs.size(): _all.append(_with({"id": "q_%s_%d" % [f.k, i], "kind": "question", "about": f.k, "q": i}))
		if gala.check.has(f.k): _all.append(_with({"id": "c_" + f.k, "kind": "check", "about": f.k}))
	for k in ANSWERS: _all.append(_with({"id": "ans_" + k, "kind": "answer", "about": ANSWERS[k]}))
	for id in ["x_again", "x_huh1", "x_huh2", "x_huh3"]: _all.append(_with({"id": id, "kind": "huh"}))
	for id in D.lines: _all.append(_with(D.lines[id].merged({"id": id})))
	return _all


static func line(id: String) -> Dictionary:
	for l in lines(): if l.id == id: return l
	return {}


## ctx, from the party: who they are and where the talk stands
##   id, role   · asker: they're someone who asks people who they are · knows: subjects they'd never ask about (the host invited you)
##   subject    what you just talked about ("" at the start)
##   asked_you  they'd just asked you something · you_asked: the subject you just asked them about ("" if not)
##   missed     they couldn't tell what you meant · talks: exchanges so far
static func _sensible(l: Dictionary, pic: Dictionary, ctx: Dictionary) -> bool:   # step 1: drop what makes no sense now
	if l.kind == "leave": return false   # (leaving is its own move)
	if l.id in pic.said and not l.repeat: return false   # said tonight
	match l.who:
		"askers": if not ctx.asker: return false
		"anyone": pass
		_: if not (ctx.id in l.who or ctx.role in l.who): return false
	if l.kind in ["question", "check"] and l.about in ctx.get("knows", []): return false
	if l.has("trust") and pic.trust < l.trust: return false   # they don't trust you with it yet
	if ctx.you_asked != "" and not ctx.missed: return l.kind == "answer" and l.about == ctx.you_asked   # you asked them something: they answer it
	match l.when:
		"not_told": return not (l.about in pic.told)
		"heard": return l.about in pic.second
		"you_asked": return false   # (answers only come straight after your question)
		"missed": return ctx.missed and not (ctx.subject in pic.meant)   # what did you mean? once per subject
	return true


static func scores(pic: Dictionary, ctx: Dictionary) -> Array:   # step 2: points for everything they could do: [[move, points], ...]
	var P: Dictionary = D.points
	var guest: bool = not (ctx.role in STAFF)
	var out := []
	for l in lines():
		if not _sensible(l, pic, ctx): continue
		var n: int = P.say
		if l.kind == "huh": n += P.huh
		elif l.about != "" and l.about == ctx.subject: n += P.on_subject
		elif l.about != "" and l.about in pic.talked: n += P.talked
		if l.who is Array: n += P.for_them if ctx.id in l.who else P.for_job
		if l.kind == "info": n += P.info
		if l.kind == "check": n += P.gossip
		if l.tone == "friendly" and guest: n += P.friendly_doubt * pic.doubt
		if l.kind in ["question", "check"] and not guest: n += P.check_doubt * pic.doubt
		out.append([{"do": "say", "line": l}, n])
	out.append([{"do": "wait"}, 0 if ctx.asked_you else P.wait])
	out.append([{"do": "leave"}, P.leave_keen * maxi(0, 3 - pic.keen) + (P.leave_doubt * pic.doubt if guest else 0)])
	return out


static func choose(pic: Dictionary, ctx: Dictionary) -> Dictionary:   # step 3: pick among the best, by chance (more points, likelier)
	var all := []   # the wordings of one thing count as one option (two ways to ask your name aren't twice as likely), then one wording by chance
	var seen := {}
	var lst := scores(pic, ctx); lst.shuffle()
	for s in lst:
		var key: String = s[0].do if s[0].do != "say" else "%s|%s" % [s[0].line.kind, s[0].line.about]
		if not seen.has(key): seen[key] = all.size(); all.append(s)
		elif s[1] > all[seen[key]][1]: all[seen[key]] = s
	var best := -INF
	for s in all: best = maxf(best, s[1])
	var near := all.filter(func(s): return s[1] >= best - D.points.window and s[1] > 0)
	if near.is_empty(): return _leave(pic, ctx)   # nothing worth doing: they move on
	var total := 0.0
	for s in near: total += s[1]
	var r := randf() * total
	var got: Dictionary = near[-1][0]
	for s in near:
		r -= s[1]
		if r <= 0.0: got = s[0]; break
	return _leave(pic, ctx) if got.do == "leave" else got


static func _leave(pic: Dictionary, ctx: Dictionary) -> Dictionary:   # a way of leaving that fits the talk
	if pic.doubt > 0: return {"do": "leave", "how": "cold"}
	if randf() < 0.25: return {"do": "leave", "how": "called"}
	return {"do": "leave", "how": "bye" if ctx.talks >= 2 else "nod"}


static func said(pic: Dictionary, l: Dictionary, subject: String) -> void:   # step 4: they remember what they said, and the subject's now been talked about
	pic.said.append(l.id)
	if l.kind == "huh": pic.meant.append(subject)   # (a "what did you mean?" is about what you were just talking about)
	elif l.about != "" and not (l.about in pic.talked): pic.talked.append(l.about)

# ---------------------------------------------------------------- what they make of what you said: the board's four checks, in order
## words: the Korean of the tiles you said, in order ("~" ones join the word before). The result, first check that fails:
##   missed  they couldn't tell what you meant (the pieces that carry the meaning aren't there)
##   clash   they could, and it doesn't fit your cover or what they heard (even in perfect Korean)
##   clumsy  understood, but the order or an ending is off, or something's missing: they notice your Korean is shaky, nothing more
##   casual  not polite enough for who they are
##   good

static func _polite(words: Array) -> bool:
	return not words.any(func(w): return w in D.casual)


static func _done(r: String, words: Array) -> String:   # (understood, fits, tidy: the last check left is politeness)
	return r if r != "good" or _polite(words) else "casual"


static func judge_answer(words: Array, f: Dictionary, check := false) -> String:   # your answer to their question about fact f (check: "I heard you're…?")
	var want: Array = f.chunks.map(func(c): return c[0])
	var got := words.duplicate()
	var yn: String = got.pop_front() if got and got[0] in ["네", "아니요"] else ""
	if check and yn == "아니요": return "clash"   # that's not what they heard
	if check and yn == "네" and got.is_empty(): return _done("good", words)   # 네 is enough
	if f.get("yn", false):   # a yes/no question: 아니요 is your cover's answer, 네 says the opposite
		if yn == "네": return "clash"
		if yn == "아니요" and got.is_empty(): return _done("good", words)
	if not f.key.all(func(i): return want[i] in got): return "missed"
	return _done("good" if got == want else "clumsy", words)


static func judge_question(words: Array, back: Dictionary) -> Array:   # your question: [which of them it is ("" if they can't tell), how it came out]
	for q in back:
		if words == back[q].chunks.map(func(c): return c[0]): return [q, _done("good", words)]
	for q in back:   # its topic and nothing from another question: they get it, shaky as it is
		var want: Array = back[q].chunks.map(func(c): return c[0])
		if want[0] in words and words.all(func(w): return w in want): return [q, "clumsy"]
	return ["", "missed"]
