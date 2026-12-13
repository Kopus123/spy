extends Node3D
## The King's visits (the user's design): once while the fortress is going up (on a day nobody knows ahead, a messenger
## warning you a month before) and once when you say it's finished (완공). The site stops; he walks it with you, his servants
## and their red parasol behind him (masked, like everyone: no faces), stopping at what stands: the gates first, then towers,
## a floodgate, the market. At each he asks what it is; you answer, to the King, in the formal speech he's owed (pick the
## word, then the ending). Then he judges: your answers, nothing broken, fine work (pavilions, parapets), how grand it is,
## and his orders (어명). Pleased: money from the palace. Displeased: no reward, pleas at court are harder for a while, and he
## adds an order to the 어명 list where it fell shortest. His lines are the user's to write (placeholders till then).
## It owns when he comes, the walk, what he asked for since, and what he thought.

signal changed                             # something to save
signal started                             # he's arrived: the site stops (the map closes, 1×)
signal ended                               # he's gone

const TalkBox = preload("res://gui/talk_box.gd")
const Treasury = preload("res://missions/fortress/treasury.gd")
const KING := "전하 · the King"
const MESSENGER := "전령 · the King's messenger"
const EXTRA := {"mend": "부서진 곳 없음", "roofs": "문루와 누각을 올림", "towers": "망루 %d개"}   # what he can add to the 어명 list (Korean: he said it)

var R: Dictionary                          # site.json's royal: when, how fast, how pleased, the rewards, the words, the lines
var calendar: Node
var box: TalkBox
var gloss: Dictionary
var notes: Node
var treasury: Treasury
var plea: Node
var kings_orders: Control
var plan: Node3D
var construction: Node3D
var view: Node3D
var mat: Callable
var blk: Callable
var ball: Callable
var rng := RandomNumberGenerator.new()
var held_off := false                      # (the tests bring him themselves)
var mid_day := -1                          # the day of the visit while it's going up (-1: not planned yet)
var final_day := -1                        # the day he comes after 완공
var warned := false
var visits: Array = []                     # [day, "mid" / "final", score, pleased, reward]
var asked: Array = []                      # orders he added: "mend", "roofs", "towers"
var state := ""                            # "": not here; arrive, walk, ask, noun, ending, react, verdict
var kind := ""                             # this visit: mid or final
var stops: Array = []                      # [where (Vector2), what (noun key)]
var at := 0
var right := 0                             # answers he liked
var noun := ""
var king: Node3D
var party: Array = []                      # the King, two servants, the parasol


func setup(data: Dictionary, talk_box: TalkBox, words: Dictionary) -> void:
	R = data; box = talk_box; gloss = words; rng.randomize()


func new_day() -> void:   # (the calendar's day) the warning, then the visit, when their days come
	if held_off or state != "": return
	var d: int = calendar.days()
	if mid_day < 0 and visits.is_empty(): mid_day = d + rng.randi_range(int(R.first[0]), int(R.first[1])); changed.emit()
	if mid_day >= 0 and not warned and d >= mid_day - int(R.warn) and not box.visible:
		warned = true; _say(MESSENGER, "warn", "His Majesty will visit the site in about a month"); changed.emit()
	if mid_day >= 0 and d >= mid_day and not box.visible: mid_day = -1; come("mid")
	elif final_day >= 0 and d >= final_day and not box.visible: final_day = -1; come("final")


func at_finish() -> void:   # (완공) he'll come to see it finished
	if held_off: return
	mid_day = -1; final_day = calendar.days() + int(R.finish_after)
	_say(MESSENGER, "coming", "His Majesty comes in %d days to see the fortress finished" % int(R.finish_after)); changed.emit()


func walking() -> bool:   # he's here: the site waits on him
	return state != ""


# ---------------------------------------------------------------- the visit

func come(which: String) -> void:   # he arrives, at the first stop, and the walk begins
	kind = which; stops = _stops(); at = 0; right = 0
	_party(Vector3(stops[0][0].x, 0, stops[0][0].y) + Vector3(6, 0, 6))
	state = "arrive"; started.emit()
	_say(MESSENGER, "arrive", "His Majesty has come to see the %s" % ("work" if kind == "mid" else "fortress finished"))


func _stops() -> Array:   # what he looks at: the gates standing first, then towers, a floodgate, the market, a shed; else the wall going up
	var out: Array = []
	for k in ["gate", "tower", "floodgate", "market", "shed"]:
		for p in plan.parts:
			if out.size() >= int(R.stops): break
			if p.kind == k and construction.standing(p): out.append([_front(p), k])
	if out.is_empty():   # nothing standing yet: the wall going up (or the plan staked out on the ground)
		for w in plan.walls:
			for s in plan.seg_count(w):
				if not out.is_empty() or construction.state_of(w.segs[s]).is_empty(): continue
				var e: Array = plan.seg_ends(w, s); out.append([(e[0] + e[1]) / 2.0, "wall"])
	if out.is_empty(): out.append([Vector2(view.player.position.x, view.player.position.z), "wall"])
	return out


func _front(p: Dictionary) -> Vector2:   # where to stand to look at it: a little way off, inside
	var q := Vector2(p.x, p.z)
	if p.kind in ["market", "shed"]: return q + Vector2(0, 5)
	return q + construction.inner_at(q, plan.wall_dir_near(q)) * 5.0


func _process(dt: float) -> void:
	if state == "": return
	_follow()
	match state:
		"arrive", "react":
			if not box.visible:
				if at < stops.size(): state = "walk"
				else: state = "verdict"; _verdict()
		"walk":
			var goal: Vector2 = stops[at][0]
			if _walk_to(Vector3(goal.x, 0, goal.y), dt):
				state = "ask"; _say(KING, "ask", "the King asks what this is")   # (not what it is: that's yours to answer)
		"ask":
			if not box.visible: state = "noun"; _ask_noun()
		"noun", "ending":
			if not box.visible: _answered(false, false)   # (closed without an answer: he waited for nothing)
		"verdict":
			if not box.visible: _leave()


func _ask_noun() -> void:   # what it is: the word
	var opts: Array = []
	for k in ["wall", "gate", "tower", "floodgate", "market", "shed"]: opts.append(["%s · %s" % [R.nouns[k], R.nouns_en[k]], k])
	box.choose(KING, "___", "What is it?", opts, gloss, func(k: String):
		noun = k; state = "ending"; _ask_ending())


func _ask_ending() -> void:   # how you say it to him
	var w: String = R.nouns[noun]
	var opts: Array = []
	for e in forms(w): opts.append(["%s\n%s" % [e[0], e[1]], e[2]])
	box.choose(KING, "___", "How do you say it to the King?", opts, gloss, func(formal: bool):
		_answered(noun == stops[at][1], formal))


func forms(w: String) -> Array:   # [said, what kind of speech, to the King?]: 성문입니다 · 성문이에요 · 성문이다 (after a vowel: 망루예요, 망루다)
	var fin := (w.unicode_at(w.length() - 1) - 0xAC00) % 28 != 0
	return [[w + "입니다", "formal (하십시오체)", true], [w + ("이에요" if fin else "예요"), "polite (해요체)", false], [w + ("이다" if fin else "다"), "plain (해라체)", false]]


func _answered(word_ok: bool, formal: bool) -> void:
	if word_ok and formal: right += 1
	state = "react"; at += 1
	var key := "right" if word_ok and formal else ("wrong_word" if not word_ok else "casual")
	_say(KING, key, {"right": "pleased with the answer", "wrong_word": "that's not what it is", "casual": "displeased at being spoken to that way"}[key])


func _verdict() -> void:   # what he thought: pleased, a reward; or not, and what he wants
	var parts := judge()
	var score := 0.0
	for k in parts: score += float(parts[k])
	score /= parts.size()
	var pleased := score >= float(R.pleased_mid if kind == "mid" else R.pleased_finish)
	var reward := roundi(float(R.reward_mid if kind == "mid" else R.reward_finish) * score / 1000.0) * 1000 if pleased else 0
	var facts := ""
	if pleased:
		treasury.grant(reward); plea.please()
		facts = "pleased · %s냥" % Treasury.fmt(reward)
		notes.announce("The King was pleased: %s냥 from the palace." % Treasury.fmt(reward))
	else:
		plea.displease()
		var worst := ""; var low := 2.0
		for k in ["broken", "fine", "grand"]:
			if float(parts[k]) < low: low = float(parts[k]); worst = k
		var add: String = {"broken": "mend", "fine": "roofs", "grand": "towers"}[worst]
		if not asked.has(add): asked.append(add)
		facts = "displeased · he wants: %s" % {"mend": "everything broken mended", "roofs": "pavilions on the gates and towers", "towers": "%d watchtowers" % int(R.towers_wanted)}[add]
		notes.announce("The King was not pleased: no reward, and pleas at court will be harder for a while. He added an order (어명).", true)
	visits.append([calendar.days(), kind, snappedf(score, 0.01), pleased, reward])
	_say(KING, "pleased" if pleased else "displeased", facts)
	changed.emit()


func judge() -> Dictionary:   # each 0 to 1: your answers, nothing broken, fine work, how grand, his orders met
	var built: Array = []; var all_ok := true
	for w in plan.walls:
		for s in w.segs:
			var r: Dictionary = construction.state_of(s)
			if r.is_empty(): continue
			built.append(s)
			if r.get("state", "") in ["damaged", "cracked", "fallen"]: all_ok = false
	var tops := 0; var top_of := 0
	for p in plan.parts:
		var r: Dictionary = construction.state_of(p)
		if not r.is_empty() and r.get("state", "") in ["damaged", "cracked", "fallen"]: all_ok = false
		if p.kind in ["gate", "tower", "floodgate"] and construction.standing(p): top_of += 1; tops += 1 if p.get("roof", "yes") == "yes" else 0
	var walls_fine := built.filter(func(s): return s.get("parapet", "none") != "none").size()
	var fine := float(tops + walls_fine) / maxf(top_of + built.size(), 1) if top_of + built.size() > 0 else 0.5
	var m := 0.0; var h := 0.0; var n := 0
	for w in plan.walls:
		for k in plan.seg_count(w): m += plan.seg_len(w, k) / plan.Q; h += float(w.segs[k].h); n += 1
	var grand := clampf(m / float(R.grand_m), 0.0, 1.0) * clampf(h / maxf(n, 1) / 5.0, 0.0, 1.0)
	var os: Array = kings_orders.orders()
	return {"words": float(right) / maxf(stops.size(), 1), "broken": 1.0 if all_ok else 0.0, "fine": fine, "grand": grand, "orders": float(os.filter(func(o): return o[1]).size()) / maxf(os.size(), 1)}


func orders() -> Array:   # what he added at a visit, for the 어명 list: [the order, met?, what's missing]
	var out: Array = []
	for a in asked:
		match a:
			"mend":
				var bad := 0
				for d in _pieces():
					if construction.state_of(d).get("state", "") in ["damaged", "cracked"]: bad += 1
				out.append([EXTRA.mend, bad == 0, "%d still damaged or cracked" % bad])
			"roofs":
				var no: int = plan.parts.filter(func(p): return p.kind in ["gate", "tower", "floodgate"] and (p.get("roof", "yes") != "yes" or not construction.standing(p))).size()
				out.append([EXTRA.roofs, no == 0, "%d without a pavilion standing" % no])
			"towers":
				var up: int = plan.parts.filter(func(p): return p.kind == "tower" and construction.standing(p)).size()
				out.append([EXTRA.towers % int(R.towers_wanted), up >= int(R.towers_wanted), "%d standing" % up])
	return out


func _pieces() -> Array:
	var out: Array = plan.parts.duplicate()
	for w in plan.walls: out.append_array(w.segs)
	return out


func _leave() -> void:
	for n in party: (n as Node).queue_free()
	party = []; king = null; state = ""; ended.emit()


# ---------------------------------------------------------------- the King and his servants, walking

func _party(where: Vector3) -> void:   # the King (red robe, a gold mask, the black winged hat), two servants, the red parasol over him
	king = _figure(Color(0.72, 0.1, 0.08), Color(0.85, 0.68, 0.25), true); king.position = where
	party = [king]
	for s in [-1, 1]:
		var sv := _figure(Color(0.2, 0.3, 0.5), Color(0.55, 0.37, 0.2), false); sv.position = where + Vector3(s * 0.9, 0, 1.0); party.append(sv)
	var pole := Node3D.new(); pole.scale = Vector3.ONE * 0.25; add_child(pole); party.append(pole)
	blk.call(pole, Vector3(0.05, 2.6, 0.05), Vector3(0, 1.3, 0), mat.call("parasol_pole", Color(0.4, 0.25, 0.12)))
	var top := MeshInstance3D.new(); var cn := CylinderMesh.new(); cn.top_radius = 0.05; cn.bottom_radius = 0.9; cn.height = 0.35; cn.radial_segments = 12; top.mesh = cn
	top.material_override = mat.call("parasol", Color(0.75, 0.12, 0.1)); top.position = Vector3(0, 2.6, 0); pole.add_child(top)
	for n in party: n.position.y = construction.ground.height_at(n.position.x, n.position.z)


func _figure(robe: Color, mask: Color, crown: bool) -> Node3D:   # (no faces: a mask)
	var p := Node3D.new(); p.scale = Vector3.ONE * 0.25; add_child(p)
	var b := MeshInstance3D.new(); var cap := CapsuleMesh.new(); cap.radius = 0.4; cap.height = 1.5; cap.radial_segments = 12; cap.rings = 2; b.mesh = cap; b.material_override = mat.call("r%s" % robe.to_html(), robe); b.position = Vector3(0, 0.75, 0); p.add_child(b)
	ball.call(p, 0.23, Vector3(0, 1.7, 0), mat.call("skin", Color(0.86, 0.68, 0.52)))
	blk.call(p, Vector3(0.46, 0.48, 0.05), Vector3(0, 1.66, 0.24), mat.call("m%s" % mask.to_html(), mask))   # the mask
	if crown:   # 익선관: a black hat, its two wings up behind
		blk.call(p, Vector3(0.44, 0.26, 0.44), Vector3(0, 1.95, 0), mat.call("hat", Color(0.08, 0.08, 0.1)))
		for s in [-1, 1]: blk.call(p, Vector3(0.2, 0.18, 0.04), Vector3(s * 0.18, 2.12, -0.2), mat.call("hat", Color(0.08, 0.08, 0.1)))
	return p


func _walk_to(goal: Vector3, dt: float) -> bool:   # the party a step on (true once there)
	var to := goal - king.position; to.y = 0
	if to.length() < 0.4: return true
	var step := to.normalized() * minf(to.length(), float(R.walk_speed) * dt)
	for n in party:
		n.position += step; n.position.y = construction.ground.height_at(n.position.x, n.position.z)
		if n != party[3]: n.rotation.y = atan2(to.x, to.z)
	return false


func _follow() -> void:   # you walk beside him; the camera on the two of you
	if king == null: return
	var k := king.position
	party[3].position = k + Vector3(0, 0, -0.15)   # (the parasol over him)
	party[3].position.y = construction.ground.height_at(k.x, k.z)
	view.walk_beside(k)


func _say(who: String, key: String, facts: String) -> void:
	var line := String(R.lines.get(key, ""))
	box.say([{"who": who, "ko": line if line != "" else "[ line to come · %s ]" % facts}], "", gloss, Callable())


# ---------------------------------------------------------------- saving

func to_save() -> Dictionary:
	return {"royal": {"mid_day": mid_day, "final_day": final_day, "warned": warned, "visits": visits, "asked": asked}}


func from_save(sv: Dictionary) -> void:   # (a visit under way when the game closed: he comes again from the start)
	var d: Dictionary = sv.get("royal", {})
	mid_day = int(d.get("mid_day", -1)); final_day = int(d.get("final_day", -1)); warned = bool(d.get("warned", false))
	visits = d.get("visits", []); asked = d.get("asked", [])
