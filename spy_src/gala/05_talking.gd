# ---------------------------------------------------------------- talking with you: their questions, your answers, your turn

func _talk_target() -> Dictionary:   # who the Talk button would talk to
	if not asking.is_empty() or back or done or escorting or _off_floor() or killed: return {}
	var n := _nearest()
	if n.is_empty() or not (_asks(n) or n.role == "bartender") or n.away or n.leaving or n.coming or n.tell or n.following: return {}
	if n.id in GUARDS and (disguised or (n.role == "security" and (hunting or armed or distract_t > 0.0))): return {}   # (dressed as one of them, or he's busy with something worse)
	return n


func _companion() -> Dictionary:   # someone walking with you, close enough to talk to
	if not asking.is_empty() or back or done or escorting: return {}
	for p in people:
		if p.following and not p.busy and not p.gone and player.position.distance_to(p.body.position) < 3.0: return p
	return {}


func _talk_btn() -> void:
	var p := _talk_target()
	if p.is_empty(): return
	say_t = 0.0
	if p.busy: talk_wait = p; talk_btn.text = "..."   # they finish what they're saying first
	else: _talk_to(p)


func _talk_to(p: Dictionary) -> void:   # you speak first
	if p.is_empty(): return
	_convo_start(p, true)


func _say_tick(dt: float) -> void:   # walk up to someone: "Say something?" for a few seconds; leave it, and it's their move (maybe nothing)
	if not asking.is_empty(): return   # (mid-talk)
	var t := _talk_target()
	if t != say_for:
		if t.is_empty() and not say_for.is_empty() and not say_for.gone and player.position.distance_to(say_for.body.position) < TAG_RANGE + 0.5: return   # still beside them: no new "Say something?" till you've walked away
		say_for = t; say_t = SAY_UP if not t.is_empty() else 0.0
		return
	if say_t <= 0.0: return
	say_t -= dt
	if say_t > 0.0: return
	if no_ask or disguised or t.busy or not talk_wait.is_empty(): return   # (nobody quizzes the staff; testing: nobody starts on you)
	_convo_start(t, false)

# ---------------------------------------------------------------- a conversation: their move (talk.gd decides), your chance, round again until someone leaves

func _convo_start(p: Dictionary, you_first: bool) -> void:
	_convo_open(p)
	if you_first: _turn(p)
	else: _their_move()


func _convo_open(p: Dictionary) -> void:
	say_t = 0.0
	convo = {"subject": "", "asked_you": false, "you_asked": "", "missed": false, "talks": 0}
	asking = p; p.busy = true; ask_busy = false; ask_fact = {}
	ask_group = people.filter(func(o): return o == p or (p.spot != "" and o.spot == p.spot and not o.gone and not o.leaving and _asks(o)))   # whoever's standing with them hears it
	var d: Vector3 = player.position - p.body.position
	p.body.rotation.y = atan2(-d.x, -d.z)
	for o in ask_group:
		if o != p and not o.busy: o.glance = 3.0


func _on(c: Dictionary) -> bool:   # still the same talk? (you can walk off while they're mid-line and start another: the old one mustn't touch it)
	return is_same(c, convo)


func _close(c: Dictionary) -> void:   # that talk's over, if it isn't already
	if _on(c): _back_end()


func _their_move() -> void:   # say something, wait for you, or leave
	var p: Dictionary = asking
	if p.is_empty() or convo.is_empty() or done: return
	if skip_turn and convo.talks > 0: _back_end(); return   # (tester) one exchange, then they go back to their talk
	var m := Talk.choose(p.pic, convo.merged({"id": p.id, "role": p.role, "asker": _asks(p), "knows": ["invited"] if p.role == "host" else []}, true))
	convo.asked_you = false; convo.you_asked = ""; convo.missed = false
	if m.do == "leave": await _part(p, m.how); return
	if m.do == "wait": _turn(p); return   # your chance to speak
	var l: Dictionary = m.line
	Talk.said(p.pic, l, convo.subject)
	if l.about != "": convo.subject = l.about
	match l.kind:
		"question": _ask(p, ask_group, "", l.about, l.q)
		"check": _ask(p, ask_group, l.about)   # "I heard you're…?"
		_:
			var c := convo
			ask_ui.visible = false; ask_busy = true
			await _line(p, l.id)
			if not _on(c): return
			ask_busy = false
			if l.kind == "huh": _turn_ui() if back else _question()   # what did you mean? and you get to say it again
			elif l.wants: _turn(p)
			else: _exchanged(false)


func _exchanged(wanted: bool) -> void:   # one exchange done: a little less keen (unless you told them what they wanted to know); their move again
	var p: Dictionary = asking
	if p.is_empty() or convo.is_empty(): return
	Talk.exchange(p.pic, wanted); convo.talks += 1
	_their_move()


func _answered(how: String) -> void:   # what they make of your answer (talk.gd's checks: missed · clash · clumsy · casual · good, or silent), and what the group remembers
	var who: Dictionary = asking
	ask_ui.visible = false; ask_busy = true
	var k: String = ask_fact.k
	var got := how in ["good", "clumsy", "casual"]   # they understood, and it fits
	var came: bool = who.came and not convo.has("passed")   # they came over to check you
	for o in ask_group:
		if o.gone: continue
		o.pic.met = true
		if got:
			if not (k in o.pic.told): o.pic.told.append(k)
			o.pic.second.erase(k)   # now they heard it from you
			if o.pic.concern.get("k", "") == k or (o == who and came): o.pic.concern = {}   # that's cleared up
		if how == "good" and not ask_phone and o.pic.doubt == 0: Talk.warm(o.pic)
		if how == "clash":   # it doesn't add up, however good your Korean
			_doubt(o, 2 if ask_check and o == who else 1)
			if _asks(o): o.pic.concern = {"why": "differ" if ask_check else "clash", "k": k, "q": ask_q, "src": "direct" if o == who else "saw"}
	if how == "casual": who.pic.like = maxi(who.pic.like - 1, 0)   # not polite enough: they like you less
	if how == "silent":   # they asked, you said nothing: a small slip
		_slip(who)
		if who.pic.doubt > 0: who.pic.concern = {"why": "silent", "k": k, "q": ask_q, "src": "direct"}
	reactions.append("answer_" + how)
	if got and (ask_check or came): _doubt(who, -1); convo.passed = true   # you passed their check
	var say := ""
	if got and (ask_check or came): say = "x_fine" if not ask_phone else "x_cool"
	elif how in ["good", "clumsy"]: say = "x_ok" if not ask_phone else "x_cool"
	elif how == "casual": say = "x_cool"
	elif how == "clash": say = "x_differ" if ask_check else "x_cool"
	var c := convo
	if say != "": await _line(who, say)
	if not _on(c): return
	ask_busy = false
	convo.asked_you = true; convo.missed = how == "missed"; convo.subject = k
	_exchanged(got)


func _part(p: Dictionary, how: String) -> void:   # they end it the way that fits: goodbye, a nod, coldly, or someone calls them away
	var c := convo
	reactions.append("left_" + how)
	ask_ui.visible = false; ask_busy = true
	match how:
		"bye": await _line(p, "go_bye")
		"cold": await _line(p, "x_cool")
		"called": await _line(p, "called")
	if not _on(c): return
	var grp := ask_group
	_back_end()
	if how == "called" and not p.gone and not p.following and p.slot >= 0 and not (p.role in Talk.STAFF): p.timer = 0.0   # off to whoever called them (staff stay at their post)
	for o in (grp if how == "cold" else [p]): o.glance = -3.0   # and they turn back to their own talk


func _walked_off() -> void:   # you walk away mid-talk: rude, so they're less keen next time; it counts against you only if they already doubt you
	var who: Dictionary = asking
	who.pic.rude = true; who.pic.keen -= 1
	reactions.append("walked")
	if who.pic.doubt > 0 and _asks(who):
		_doubt(who, 1)
		if not back and not ask_fact.is_empty(): who.pic.concern = {"why": "walked", "k": ask_fact.k, "q": ask_q, "src": "direct"}   # they'll want that answer
	var grp := ask_group
	_back_end()
	for o in grp: o.glance = -3.0


func _turn_keys(who: Dictionary) -> Array:
	if who.role == "bartender": return ["b_wine"]
	if who.id in GUARDS: return ["b_name", "b_job", "b_from", "b_appt"]   # (he's on duty: no 같이 가요)
	return ["b_name", "b_job", "b_from", "b_appt", "b_thanks" if who.get("following", false) else "b_go"]


func _will_follow(p: Dictionary) -> bool:   # each of them decides from what they think of you
	if p.pic.doubt > 0 or p.role in Talk.STAFF: return false
	var ok: bool = Talk.likes(p.pic)
	match p.role:
		"host": return ok and randf() < 0.9   # looking after her guests is her job
		"broker": return ok and randf() < 0.5
		"assistant": return ok and randf() < 0.3
	if ok: return randf() < 0.85
	if p.pic.met: return randf() < 0.4
	return randf() < 0.15


func _go_ask(who: Dictionary) -> void:   # 같이 가요?
	if who.following: await _line(who, "go_yes"); return
	if _will_follow(who):
		await _line(who, "go_yes"); _start_follow(who)
	else: await _line(who, ["go_no1", "go_no2"].pick_random())


func _start_follow(p: Dictionary) -> void:
	slots_taken.erase("%s:%d" % [p.spot, p.slot])
	p.following = true; p.follow_t = 30.0; p.slot = -1; p.spot = ""; p.errand = false; p.timer = INF
	reactions.append("follow")


func _end_follow(p: Dictionary, say := false) -> void:   # back to the party
	if not p.following: return
	p.following = false
	if say and not p.gone: _line(p, "go_bye")
	_send_back(p)


func _follow(p: Dictionary, dt: float) -> void:   # a step behind you, wherever you go
	if p.busy: return
	p.follow_t -= dt
	if p.pic.doubt > 0 or p.follow_t <= 0.0 or done: _end_follow(p, true); return
	var behind: Vector3 = player.position + Vector3(sin(body_mesh.rotation.y), 0, cos(body_mesh.rotation.y)) * 1.1
	var gap: Vector3 = player.position - p.body.position; gap.y = 0
	if gap.length() > 1.5:
		p.goto = behind; p.speed = SPEED; p.coming = true; _walk(p, dt); p.coming = false; p.speed = 1.4
	else:
		p.body.velocity = Vector3.ZERO
		p.body.rotation.y = lerp_angle(p.body.rotation.y, atan2(-gap.x, -gap.z), 1.0 - exp(-5.0 * dt))


func _ask(p: Dictionary, group: Array, check := "", fact := "", q := -1) -> void:   # "and who are you?", or "I heard you're…?"
	asking = p; ask_group = group; p.busy = true; ask_tries = 0; ask_phone = false; back = false
	ask_check = check != ""
	if ask_check:
		ask_fact = _fact(check); ask_q = 0; ask_text = CHECK[check]; ask_clip = "c_" + check
	else:
		ask_fact = _fact(fact) if fact != "" else _pick_fact(p)
		ask_q = q if q >= 0 and q < ask_fact.qs.size() else randi() % ask_fact.qs.size()
		ask_text = ask_fact.qs[ask_q][0]; ask_clip = "q_%s_%d" % [ask_fact.k, ask_q]
	var d: Vector3 = player.position - p.body.position
	p.body.rotation.y = atan2(-d.x, -d.z)
	for o in group:
		if o != p and not o.busy: o.glance = 3.0
	_question()


func _pick_fact(p: Dictionary) -> Dictionary:   # something about you they don't know yet (and nothing silly: the host knows she invited you)
	var ok := Cover.FACTS.filter(func(f): return not (p.role == "host" and f.k == "invited"))
	var left := ok.filter(func(f): return not (f.k in p.pic.told))
	return (left if left else ok).pick_random()


func _question() -> void:
	var p: Dictionary = asking
	ask_t = 15.0; picked.clear(); _show_pick()
	ask_label.text = _en(ask_text); hear_btn.visible = true; done_btn.visible = false; right_btn.visible = english
	var tiles := []
	for i in ask_fact.chunks.size(): tiles.append([ask_fact.k, i])
	tiles += [["yn", 0], ["yn", 1]]
	var others: Array = (deal_now if deal_ask else Cover.FACTS).filter(func(o): return o.k != ask_fact.k); others.shuffle()
	for i in others[0].chunks.size(): tiles.append([others[0].k, i])
	var seen := {}; var deck := []
	for t in tiles:
		var tx: String = _chunk(t)[0]
		if not seen.has(tx): seen[tx] = 1; deck.append(t)
	deck.shuffle()
	for c in tile_box.get_children(): c.queue_free()
	tile_map.clear()
	for t in deck:   # Korean only in here
		var kt: String = _chunk(t)[0].trim_prefix("~")
		var b := _btn(_en(kt), 22 if english else 26, Vector2(104, 80)); b.pressed.connect(_pick.bind(t)); tile_box.add_child(b)
		tile_map[kt] = t
	ask_ui.visible = true
	_plg("ASKED: %s speaks to you, waiting for your answer (15 s). Your pieces: %s" % [_desc(p), " | ".join(tile_map.keys())])
	var c := convo
	ask_busy = true
	await _line(p, ask_clip)
	if _on(c): ask_busy = false


func _line(p: Dictionary, id: String) -> void:   # one person says one line out loud, and you see it if you're close
	if p.gone: return
	var cid: String = Lines.pick(LINES, id) if LINES.has(id) else id   # one of the line's wordings (data/gala.json)
	if id.begins_with("ans_") and guest_ans.has(p.id): cid = "ans_%s_%d" % [id.trim_prefix("ans_"), guest_ans[p.id][id.trim_prefix("ans_")][0]]   # tonight's answer
	var vid := _vk(p) + "_" + cid
	p.audio.stream = _clip(vid); played.append(vid)
	if p.audio.stream: p.audio.play()   # (no recording yet: a line still being written shows, silent)
	p["said"] = ask_text if id == ask_clip else REACT.get(id.trim_prefix("x_"), [""])[0]
	if id.begins_with("ans_"): p["said"] = guest_ans[p.id][id.trim_prefix("ans_")][1] if guest_ans.has(p.id) else ANS[_vk(p)][id.trim_prefix("ans_")]
	if LINES.has(cid): p["said"] = LINES[cid][0]
	if Talk.D.lines.has(id): p["said"] = Talk.D.lines[id].ko
	_perceive(p, p.said)
	_hear(p, _en(p.said) if english else GLOSS.get(id, p.said), vid)
	await _wait_line(p.audio, p.said)
	p["said"] = ""


func _fact(k: String) -> Dictionary:
	if BACK.has(k): return BACK[k]
	for f in deal_now:
		if f.k == k: return f
	if k == "yn": return Cover.YN
	for f in Cover.FACTS:
		if f.k == k: return f
	return {}


func _chunk(t: Array) -> Array:
	return _fact(t[0]).chunks[t[1]]


func _pick(t: Array) -> void:
	if ask_busy or picked.size() >= 4: return
	picked.append(t); _show_pick()
	me_voice.stream = _mine("t_%s_%d" % [_aud(t[0]), t[1]]); me_voice.play()


func _joined(ts: Array) -> String:
	var s := ""
	for t in ts:
		var w: String = _chunk(t)[0]
		if w.begins_with("~"): s += w.substr(1)
		elif s == "": s = w
		else: s += " " + w
	return s


func _show_pick() -> void:
	if ans_label == null: return
	ans_label.text = (_joined(picked) if not english else " ".join(picked.map(func(t): return _en(_chunk(t)[0].trim_prefix("~"))))) if picked else ("Tap the pieces to ask" if back else "Tap the pieces to answer")
	ans_label.modulate = Color.WHITE if picked else Color(1, 1, 1, 0.45)
	say_btn.disabled = picked.is_empty()


func _judge(p: Array, f: Dictionary) -> String:   # good · order · part · wrong (same rules as the car)
	var want := []
	for i in f.chunks.size(): want.append(_chunk([f.k, i])[0])
	var got := p.map(func(t): return _chunk(t)[0])
	if got.size() > 1 and (got[0] == "네" or (got[0] == "아니요" and f.get("yn", false))): got = got.slice(1)
	if got == want: return "good"
	if got.size() == want.size() and got.all(func(w): return w in want) and want.all(func(w): return w in got): return "order"
	if got.all(func(w): return w in want): return "part"
	return "wrong"


func _judge_check(p: Array, f: Dictionary) -> String:   # good · differ · or judged like any answer
	var first: String = _chunk(p[0])[0]
	if first == "네": return "good" if p.size() == 1 or _judge(p.slice(1), f) == "good" else "wrong"
	if first == "아니요": return "differ"
	return _judge(p, f)


func _wait_line(au: Node, text := "") -> void:   # until the line's been said (the tester just waits its length, on the fast clock)
	if au.stream == null:   # not recorded yet: time to read it
		await get_tree().create_timer(maxf(1.5, text.length() * 0.12)).timeout; return
	if test:
		var n: float = au.stream.get_length() if au.stream else 0.0
		au.stop(); await _secs(maxf(n, 0.05)); return
	await get_tree().process_frame
	while is_instance_valid(au) and au.playing: await get_tree().process_frame


func _me(id: String) -> void:   # Eric says it
	me_voice.stream = _mine(id); me_voice.play()
	await _wait_line(me_voice)


func _say_it() -> void:
	if ask_busy or picked.is_empty() or asking.is_empty(): return
	if back: _say_back(); return
	ask_busy = true
	var who: Dictionary = asking
	if not convo.is_empty():   # a conversation: talk.gd's checks
		var c := convo
		var how := Talk.judge_answer(picked.map(func(t): return _chunk(t)[0]), ask_fact, ask_check)
		if how == "good":
			if picked[0][0] == "yn": await _me("t_yn_%d" % picked[0][1])
			if picked.size() > 1 or picked[0][0] != "yn": await _me("a_" + _aud(ask_fact.k))
		else:
			for t in picked: await _me("t_%s_%d" % [_aud(t[0]), t[1]])
		if _on(c): _answered(how)
		return
	var r := _judge_check(picked, ask_fact) if ask_check else _judge(picked, ask_fact)
	if r == "good":
		if picked[0][0] == "yn": await _me("t_yn_%d" % picked[0][1])
		if picked.size() > 1 or picked[0][0] != "yn": await _me("a_" + _aud(ask_fact.k))
	else:
		for t in picked: await _me("t_%s_%d" % [_aud(t[0]), t[1]])
	if asking != who: return
	if r == "differ": _ask_end("differ"); return
	if r != "good" and r != "wrong" and ask_tries == 0:   # close: they didn't quite catch it
		ask_tries = 1
		await _line(who, HUH.pick_random())
		if asking == who: _question()
		return
	_ask_end("good" if r == "good" else "bad")


func _ask_end(how: String) -> void:   # how it went decides what they think of you, and they remember (walked: you walked off · cut: something else ended it)
	if not convo.is_empty():
		if how == "walked": _walked_off()
		elif how == "silent" and not back: _answered("silent")
		elif how == "silent": ask_ui.visible = false; _exchanged(false)   # your chance, and you let it go: nothing wrong with that
		else: _back_end()
		return
	if how == "cut": how = "walked"
	var who: Dictionary = asking   # a set piece: the doorman, the assistant's check, the broker's three questions
	if who.is_empty(): return
	if door_ask: _door_answer(how); return
	if deal_ask: _deal_answer(how); return
	if gate_check and who == gate_by: _gate_result(how); return
	_back_end()   # (every other question comes in a conversation)

func _turn(who: Dictionary) -> void:   # your chance to speak
	back = true; asking = who; ask_tries = 0; ask_busy = false
	if not (who in ask_group): ask_group = [who]
	_turn_ui()


func _turn_ui() -> void:   # every question piece you know, mixed up
	ask_t = 12.0; picked.clear(); _show_pick()
	ask_label.text = "Your turn: ask them something"; hear_btn.visible = false; done_btn.visible = true; right_btn.visible = false
	var deck := []
	for q in _turn_keys(asking):
		for i in BACK[q].chunks.size(): deck.append([q, i])
	deck.shuffle()
	for c in tile_box.get_children(): c.queue_free()
	tile_map.clear()
	for t in deck:
		var kt: String = _chunk(t)[0]
		var b := _btn(_en(kt), 20 if english else 24, Vector2(104, 80)); b.pressed.connect(_pick.bind(t)); tile_box.add_child(b)
		tile_map[kt] = t
	ask_ui.visible = true
	_plg("YOUR TURN to ask %s something (12 s). Pieces: %s. Or: done" % [_desc(asking), " | ".join(tile_map.keys())])


func _say_back() -> void:   # your question: shaky but understood is enough
	ask_busy = true
	var who: Dictionary = asking
	var c := convo
	var jq := Talk.judge_question(picked.map(func(t): return _chunk(t)[0]), BACK)
	var q: String = jq[0]
	if jq[1] == "good": await _me("ask_" + q)
	else:
		for t in picked: await _me("t_%s_%d" % [_aud(t[0]), t[1]])
	if not _on(c): return
	ask_ui.visible = false
	if q == "": convo.missed = true; ask_busy = false; _exchanged(false); return   # they couldn't tell what you meant: their move (maybe "what did you mean?")
	if q == "b_appt": await _appt(who); return
	if q == "b_wine":   # 네, 여기 있습니다: you face her and take the glass
		await _line(who, "r_wine")
		var d: Vector3 = who.body.position - player.position; body_mesh.rotation.y = atan2(-d.x, -d.z)
		if not ("drink" in inv): inv.append("drink")
		sips = SIPS; hand = "drink"; _props(); _close(c); return
	var k := q.trim_prefix("b_")
	if k == "go": await _go_ask(who); _close(c); return
	if k == "thanks":   # off you go, and thanks
		await _line(who, "go_bye"); _close(c); _end_follow(who); return
	if k in who.pic.asked:   # you asked that already: and again, and again, they start to wonder what you're up to
		await _line(who, "x_cool"); _slip(who)
		if _on(c): ask_busy = false; _exchanged(false)
		return
	who.pic.asked.append(k); reactions.append("told_" + k)
	convo.you_asked = Talk.ANSWERS[k]; convo.subject = convo.you_asked
	ask_busy = false
	_their_move()   # they answer it (unless they've had enough)

func _back_end() -> void:   # the talk's over: they go back to theirs
	var who: Dictionary = asking
	convo = {}; back = false; asking = {}; ask_ui.visible = false; ask_busy = false; done_btn.visible = false
	if who.is_empty(): return
	who.busy = false
	if who.came: who.came = false; _send_back(who)


func _hear_q() -> void:
	if not asking.is_empty() and not ask_busy: _line(asking, ask_clip)


func _shown(id: String) -> String:   # a line as it shows over their head: Korean, the hard words translated (or all English, in English mode)
	if english: return _en(LINES[id][0])
	return GLOSS.get(id, LINES[id][0])
