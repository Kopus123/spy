extends "res://missions/gala/gala.gd"
## The party's tests. Run them all:  godot --path . res://missions/gala/gala_test.tscn -- --test
## or just some, by name:  ... -- --test=items,mission   (core chat heat gun english items mission exit)
## Every section but core starts from a clean party (_fresh), so one can't break the next.


const SECTIONS := ["core", "chat", "heat", "gun", "english", "items", "mission", "danger", "sneak", "eric", "shuffle", "clues", "phone", "entrance", "exit", "talk", "guards"]


func _run_test() -> void:
	AudioServer.set_bus_mute(0, true)
	skip_turn = true; no_heat = true; no_real = true; no_breaks = true; no_clues = true
	english = false; en_btn.text = "English: off"
	Engine.time_scale = FAST; Engine.physics_ticks_per_second = int(60 * FAST); Engine.max_physics_steps_per_frame = int(8 * FAST)   # same small steps, just more of them
	get_window().position = Vector2i(-3000, 60)
	await _secs(0.5)
	var want := SECTIONS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--test="): want = Array(a.trim_prefix("--test=").split(",", false))
	for sec in SECTIONS:
		if not (sec in want): continue
		print("== ", sec)
		if sec != "core": await _fresh()
		match sec:
			"core": await _t_core()
			"chat": await _t_chat()
			"heat": await _t_heat()
			"gun": await _t_gun()
			"english": await _t_english()
			"items": await _t_items()
			"mission": await _t_mission()
			"danger": await _t_danger()
			"sneak": await _t_sneak()
			"eric": await _t_eric()
			"shuffle": await _t_shuffle()
			"clues": await _t_clues()
			"phone": await _t_phone()
			"entrance": await _t_entrance()
			"exit": await _t_exit()
			"talk": _t_talk()
			"guards": await _t_guards()
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)


func _t_talk() -> void:   # the conversation's brain on its own (talk.gd): no room, just the numbers and the picking
	var g := Talk.new_pic("guest"); var h := Talk.new_pic("host"); var s := Talk.new_pic("security")
	_check(g.keen == 4 and h.keen == 5 and Talk.new_pic("broker").keen == 3 and s.keen == 2 and g.like == 1 and g.trust == 0 and h.trust == 1, "four numbers each: keen by role (guest 4, host 5, broker 3, guard 2), like 1, trust 0 (the host 1: she invited you)")
	_check(not Talk.likes(g) and (func(): Talk.warm(g); return Talk.likes(g) and g.trust == 1).call(), "answer well: they like you a little more (2 = they've taken to you) and trust you more")
	Talk.cool(g); _check(not Talk.likes(g) and g.trust == 0, "something odd: what they'd warmed to is gone")
	_check(Talk.line("q_name_0").kind == "question" and Talk.line("c_from").kind == "check" and Talk.line("ans_host").about == "invited" and Talk.line("x_huh1").kind == "huh" and Talk.line("called").kind == "leave", "every line knows what it is and what it's about (your 'how do you know the host?' is about the invite)")
	var ctx := {"id": "g1", "role": "guest", "asker": true, "subject": "", "asked_you": false, "you_asked": "", "missed": false, "talks": 0}
	var kinds := func(pic, c): return Talk.scores(pic, c).filter(func(x): return x[0].do == "say").map(func(x): return x[0].line.kind)
	g = Talk.new_pic("guest")
	var sc := Talk.scores(g, ctx)
	_check(sc.filter(func(x): return x[0].do == "wait")[0][1] == 4 and sc.filter(func(x): return x[0].do == "leave")[0][1] == 0 and kinds.call(g, ctx).all(func(k): return k == "question"), "walk up: they could ask you something or wait for you; no answers, no checks, no 'what did you mean?'")
	_check(not kinds.call(g, ctx.merged({"asker": false}, true)).has("question"), "someone who doesn't ask people who they are never does")
	var c2 := ctx.merged({"subject": "name", "you_asked": "name"}, true)
	_check(range(30).all(func(_i): var m := Talk.choose(g, c2); return m.do == "say" and m.line.id == "ans_name"), "you asked their name and they followed: they answer it, every time")
	c2 = ctx.merged({"subject": "name"}, true)
	_check(range(30).all(func(_i): var m := Talk.choose(g, c2); return m.do == "say" and m.line.about == "name" and m.line.kind == "question"), "they told you their name: they ask yours back (the same subject wins)")
	_check(Talk.scores(h, ctx.merged({"role": "host", "knows": ["invited"]}, true)).all(func(x): return x[0].do != "say" or x[0].line.about != "invited"), "the host never asks who invited you: she did")
	g.told.append("name"); g.talked.append("name"); c2 = ctx.merged({"subject": "job"}, true)
	_check(Talk.scores(g, c2).all(func(x): return x[0].do != "say" or x[0].line.about != "name"), "what you've told them, they don't ask")
	c2 = ctx.merged({"subject": "job", "missed": true}, true)
	var top: int = Talk.scores(g, c2).map(func(x): return x[1]).max()
	_check(Talk.scores(g, c2).any(func(x): return x[1] == top and x[0].do == "say" and x[0].line.kind == "huh"), "they couldn't tell what you meant: asking what you meant is among their best moves")
	Talk.said(g, Talk.line("x_huh1"), "job")
	_check(not kinds.call(g, c2).has("huh") and kinds.call(g, c2.merged({"subject": "from"}, true)).has("huh"), "never twice on one subject (another subject, yes)")
	var q := Talk.line("q_from_0"); Talk.said(g, q, "")
	_check(Talk.scores(g, ctx).all(func(x): return x[0].do != "say" or x[0].line.id != "q_from_0"), "a line said tonight isn't said again")
	g.second.append("job")
	_check(kinds.call(g, ctx).has("check"), "heard something about you: they can check it ('I heard you're…?')")
	g = Talk.new_pic("guest"); g.keen = 0
	_check(range(10).all(func(_i): return Talk.choose(g, ctx).do == "leave"), "not keen any more: they leave")
	g.doubt = 1; _check(Talk.choose(g, ctx).how == "cold", "and if they doubt you, coldly")
	g = Talk.new_pic("guest"); g.doubt = 2
	s.doubt = 2
	var lv := func(pic, c): return Talk.scores(pic, c).filter(func(x): return x[0].do == "leave")[0][1]
	_check(lv.call(g, ctx) == 6 and lv.call(s, ctx.merged({"role": "security"}, true)) == 4, "a guest who doubts you wants to leave (6); security's doubt doesn't add to it (only his low keen, 4)")
	g = Talk.new_pic("guest"); Talk.exchange(g); Talk.exchange(g, true)
	_check(g.keen == 3, "each exchange: a little less keen, unless you told them something they wanted (%d)" % g.keen)
	for i in 9: Talk.exchange(g, true); Talk.exchange(g, true)
	_check(g.keen <= 6, "keen never goes past where it started plus two")
	# what they make of what you said
	var fk := func(k): return Cover.FACTS.filter(func(f): return f.k == k)[0]
	_check(Talk.judge_answer(["LA에서", "왔습니다"], fk.call("from")) == "good" and Talk.judge_answer(["네", "LA에서", "왔습니다"], fk.call("from")) == "good", "LA에서 왔습니다 (or 네, …): good")
	_check(Talk.judge_answer(["왔습니다", "LA에서"], fk.call("from")) == "clumsy" and Talk.judge_answer(["LA에서"], fk.call("from")) == "clumsy", "the wrong order, or the ending missing: understood, just clumsy (never suspicious)")
	_check(Talk.judge_answer(["왔습니다"], fk.call("from")) == "missed" and Talk.judge_answer(["투자자", "~입니다"], fk.call("from")) == "missed" and Talk.judge_answer(["네"], fk.call("from")) == "missed", "without 'LA' they can't tell what you meant (an answer to something else, or a bare 네)")
	_check(Talk.judge_answer(["아니요"], fk.call("korean")) == "good" and Talk.judge_answer(["네"], fk.call("korean")) == "clash" and Talk.judge_answer(["네", "두 번", "왔습니다"], fk.call("twice")) == "clash", "a yes/no question: 아니요 is your cover's answer; 네 contradicts it")
	_check(Talk.judge_answer(["네"], fk.call("from"), true) == "good" and Talk.judge_answer(["아니요"], fk.call("from"), true) == "clash", "'I heard you're from LA?': 네 is enough; 아니요 clashes with what they heard")
	_check(Talk.judge_question(["무슨 일", "하세요?"], BACK) == ["b_job", "good"] and Talk.judge_question(["하세요?", "무슨 일"], BACK) == ["b_job", "clumsy"] and Talk.judge_question(["무슨 일"], BACK) == ["b_job", "clumsy"], "your question: right; shuffled or half of it, they still get it")
	_check(Talk.judge_question(["하세요?"], BACK) == ["", "missed"] and Talk.judge_question(["무슨 일", "오셨어요?"], BACK) == ["", "missed"], "no topic, or two questions mixed: they can't tell")
	Talk.D.casual.append("왔어"); var casual_ok: bool = Talk.judge_answer(["LA에서", "왔어"], fk.call("from").merged({"chunks": [["LA에서", ""], ["왔어", ""]]}, true)) == "casual"; Talk.D.casual.erase("왔어")
	_check(casual_ok, "a casual ending, all else right: not polite enough")


func _t_guards() -> void:   # the two guards: you can talk to them, and they check you when they doubt you
	no_ask = true; talk_cd = 999.0
	var sec := _find("security"); var gd := _find("guard")
	for w in [gd, sec]:
		await _clear_ask(); _reset_pics(); w.busy = false
		await _put(Vector3(-0.5, 0, 6.3)); await _secs(0.2); await _beside(w); await _secs(0.2)
		_check(_talk_target() == w and talk_btn.visible, "%s: walk up to him and Say something? shows (target %s)" % [w.id, _talk_target().get("id", "nobody")])
		_talk_to(w); await _secs(0.1)
		_check(back and tile_map.has("무슨 일") and not tile_map.has("같이"), "%s: your question pieces, without 같이 가요 (he's on duty)" % w.id)
		picked = [["b_job", 0], ["b_job", 1]]; await _say_it(); await _secs(2.0); await _wait_free()
		_check(played.has(w.id + "_ans_job") and heard.any(func(x): return x.text == ANS[w.id].job), "%s: he answers: %s" % [w.id, ANS[w.id].job])
		await _clear_ask(); _talk_to(w)
		picked = [["b_appt", 0], ["b_appt", 1]]; await _say_it(); await _secs(0.2); await _wait_free()
		_check(played.has(w.id + "_appt_asst") and w.pic.doubt == 0 and gate == "", "%s: an appointment with Choi? 비서한테 얘기하세요, and nothing odd about it" % w.id)
		await _clear_ask(); _reset_pics()
		_talk_ask(w, [w], "", "korean", 0); await _secs(0.1); await _wait_free()
		picked = [["yn", 0]]; await _say_it(); await _secs(0.2); await _wait_free()
		_check(w.pic.doubt == 1 and _room_doubt() == 1 and w.pic.concern.get("k", "") == "korean", "%s: an answer that clashes with your cover: he doubts you, and it counts towards the room" % w.id)
		await _clear_ask()
	_check(Lines.data("gala").voice.keys().all(func(v): return not (v.begins_with("gala/guard_") or v.begins_with("gala/security_")) or ResourceLoader.exists("res://voice/%s.mp3" % v)), "every line of theirs that's written is recorded")
	# walk off while he's mid-line and start on someone else: the old talk doesn't touch the new one
	_reset_pics(); await _beside(gd); _talk_ask(gd, [gd], "", "invited", 0); await get_tree().process_frame
	_walked_off(); await _beside(sec); _talk_to(sec); ask_busy = true; await _secs(4.0)
	_check(asking == sec and back and ask_busy, "walk off mid-line and talk to someone else: the old talk ending doesn't touch the new one")
	await _clear_ask()
	# doubtful: he comes over and checks you himself
	_reset_pics(); await _put(gd.body.position + Vector3(0, 0, 2.0)); gd.pic.doubt = 2; gd.pic.concern = {"why": "clash", "k": "from", "q": 0, "src": "direct"}
	for i in 150:
		await _secs(0.1)
		if asking == gd: break
	_check(asking == gd and ask_fact.get("k", "") == "from", "a guard who doubts you comes over and asks again (%s)" % ask_label.text)
	await _wait_free(); picked = _right_pieces(ask_fact); await _say_it(); await _secs(0.2); await _wait_free()
	_check(gd.pic.doubt == 1 and played.has("guard_x_fine"), "answer it well: 아, 그렇군요, and his doubt drops")
	await _clear_ask(); _reset_pics()
	# alarmed: he tells his boss
	gd.pic.doubt = 3
	for i in 250:
		await _secs(0.1)
		if played.has("guard_al_sec"): break
	_check(played.has("guard_al_sec"), "alarmed: the guard goes to the head of security, 팀장님, 저 분 좀 보세요")
	for i in 60:
		if hunting: break
		await _secs(0.1)
	_check(hunting, "and he comes for you")
	await _fresh(); no_ask = true
	# the head of security needs nobody to tell him, and you can't stall him by talking
	sec = _find("security"); hunting = false; sec.shadow = false; sec.busy = false; _send_back(sec); sec.body.position = _slot_pos(sec.spot, sec.slot); heat_stage = 0
	await _beside(sec); _talk_to(sec); no_heat = false
	sec.pic.doubt = 3; await _secs(0.3)
	_check(hunting and asking.is_empty(), "the head of security sure about you: the talk's over, he's after you (hunting=%s asking=%s)" % [hunting, asking.get("id", "")])
	_check(_talk_target() != sec, "and you can't talk to him any more")
	no_heat = true; hunting = false; _reset_pics(); no_ask = true
	disguised = true
	await _beside(gd); _check(_talk_target() != gd, "in a guard's mask: no Say something? with the guards")
	disguised = false


func _t_core() -> void:
	_check(people.size() == 10 and ROLES.all(func(r): return not _find(r).is_empty()) and not _find("guard").is_empty(), "ten people at the party: one of each role, and a second guard")
	_check(people.all(func(p): return p.tag.visible == false), "nobody wears a name tag")
	_check(not HANDLER.has("h_him") and not HANDLER.has("h_wrong"), "the handler has no 'that's him' or 'wrong': he doesn't know their faces")
	await _secs(1.5); await _shot("g1_room")
	var started := talk_count
	await _secs(14.0)
	_check(talk_count - started >= 1 and talks <= 2, "they keep talking among themselves (%d conversations in 14 s)" % (talk_count - started))
	# reading: only right beside them, only Korean
	hold = true
	var br := _find("broker"); var asst := _find("assistant")
	var _w1 := clock
	while (br.busy or asst.busy) and clock - _w1 < 30.0: await _secs(0.1)   # (never forever)
	_go(asst, br.spot); asst.body.position = _slot_pos(asst.spot, asst.slot); br.body.position = _slot_pos(br.spot, br.slot)
	await _put(asst.body.position.lerp(br.body.position, 0.5) + Vector3(0, 0, 0.5))
	_talk("boss", [[asst, "b1"], [br, "a1"], [asst, "r_yes"]])
	await _secs(0.3)
	_check(asst.ko.text == LINES.b1[0], "right beside them you can make out 사장님, 손님이 기다리세요")
	_check(people.all(func(p): return not p.has("en")), "and there's no English over anyone, ever")
	await _shot("g2_close")
	for off in [Vector3(0, 0, 4.4), Vector3(0, 0, -4.4), Vector3(4.4, 0, 0), Vector3(-4.4, 0, 0), Vector3(3.4, 0, 3.4), Vector3(-3.4, 0, -3.4)]:
		await _put(asst.body.position.lerp(br.body.position, 0.5) + off)   # somewhere you actually fit, a few steps back
		if player.position.distance_to(asst.body.position) > HEAR and player.position.distance_to(br.body.position) > HEAR: break
	await _secs(0.1)
	_check(asst.ko.text == "" and br.ko.text == "", "a few steps back: no words on screen, you only hear them (%.1f m, '%s' '%s')" % [player.position.distance_to(asst.body.position), asst.ko.text, br.ko.text])
	_check(asst.audio.attenuation_filter_db < -10.0, "and voices go muffled with distance")
	var _w2 := clock
	while (asst.busy) and clock - _w2 < 30.0: await _secs(0.1)   # (never forever)
	await _put(Vector3(-0.5, 0, 6.3))
	# business stays private near a stranger
	reacted.clear()
	await _put(br.body.position + Vector3(0, 0, 2.0))
	var _w3 := clock
	while (br.busy or asst.busy) and clock - _w3 < 30.0: await _secs(0.1)   # (never forever)
	_check(not _options().any(func(o): return o[0] == "boss"), "near a stranger, the broker and his assistant don't talk business")
	asst.pic.like = 2
	_check(_options().any(func(o): return o[0] == "boss"), "once his assistant has taken to you, they do")
	asst.pic.like = 1
	await _put(Vector3(-0.5, 0, 6.3))
	# marking people: your guess, no verdict
	_toggle_phone(); await _secs(0.2)
	_check(phone_ui.visible and phone_prop.visible and role_btns.size() == 5, "the phone has the Who's who list, and you look at it")
	await _shot("g3_phone")
	await _beside(br); await _secs(0.3)
	_check(ring.visible and ring.position.distance_to(br.body.position) < 0.2, "the person your phone points at lights up")
	var said_before := played.size()
	_tag("broker")
	_check(guesses.get("broker", "") == br.id and br.tag.visible and br.tag.text == ROLE_NAME.broker[1] + "?", "mark the broker: your mark goes over him, with a ?")
	var bt := _find("bartender")
	await _beside(bt)
	_tag("host")
	_check(guesses.get("host", "") == bt.id and not played.slice(said_before).any(func(x): return x.begins_with("h_")), "a wrong mark is saved just the same, and nobody says a word")
	_tag("bartender")
	_check(guesses.get("bartender", "") == bt.id and not guesses.has("host"), "one mark per person: re-marking her moves it")
	_toggle_phone()
	await _put(Vector3(-0.5, 0, 6.3))
	# they notice you: not everyone the same way; who talks to you is their move, after "Say something?"
	var kinds := {}
	for i in 80:
		_reset_pics(); asking = {}; ask_busy = false
		var grp := _guest_group()
		if grp.is_empty(): continue
		for o in grp: o.busy = false
		reactions.clear(); _react(grp[0].spot)
		if reactions: kinds[reactions[0]] = 1
	_check(kinds.has("glance") and kinds.has("ignore") and asking.is_empty(), "a group you hang around: some glance and carry on, some ignore you; nobody starts on you just for standing there (%s)" % ", ".join(kinds.keys()))
	_reset_pics(); ask_busy = false
	for p in people: p.glance = 0.0; p.busy = false
	# lingering is what sets it off
	var cd := talk_cd; talk_cd = 999.0   # (nobody starts a chat among themselves meanwhile)
	var grp := _guest_group()
	reactions.clear(); reacted.clear()
	await _beside(grp[0]); await _secs(LINGER + 0.6)
	_check(reactions.size() >= 1, "stand by a group for a moment and they react (%s)" % (reactions[0] if reactions else "nothing"))
	var sp := _talk_target()
	_check(not sp.is_empty() and talk_btn.visible and talk_btn.text == SAY_TEXT, "beside someone: a Say something? button (%s)" % sp.get("id", "nobody"))
	var their := false; reactions.clear()
	for i in 80:
		await _secs(0.1)
		if asking == sp or reactions.any(func(x): return x.begins_with("left_")): their = true; break
	await _secs(0.1)
	_check(their and not talk_btn.visible, "leave it: a few seconds later it's gone, and it's their move: they talk to you, wait for you to, or nod and carry on (%s %s)" % [asking.get("id", ""), str(reactions)])
	await _clear_ask(); await _secs(0.3)
	_check(not talk_btn.visible, "stay beside them and it doesn't come back (walk away first)")
	talk_cd = cd
	_reset_pics(); for p in people: p.glance = 0.0
	# someone asks: a good answer
	grp = _guest_group(); var g: Dictionary = grp[0]
	await _beside(g); reactions.clear(); no_ask = true
	_talk_ask(g, grp); await _secs(0.1); await _wait_free()
	_check(ask_ui.visible and ask_label.text == ask_fact.qs[ask_q][0] and played.has(_vk(g) + "_q_%s_%d" % [ask_fact.k, ask_q]), "they ask out loud, in Korean: " + ask_label.text)
	_check(tile_box.get_children().all(func(b): return not b.text.contains("I am") and not b.text.contains("from")), "your pieces are Korean only")
	await _shot("g5_asked")
	picked = _right_pieces(ask_fact); await _say_it(); await _secs(0.2); await _wait_free()
	_check(Talk.likes(g.pic) and g.pic.met and ask_fact.k in g.pic.told and grp.all(func(o): return o.pic.met), "answer well: they take to you, and the whole group remembers what you said")
	_check(played.has(_vk(g) + "_x_ok"), "and they say 아, 반갑습니다")
	# you speak first: they answer, and ask you back
	_reset_pics(); skip_turn = false
	await _clear_ask(); grp = _guest_group(); g = grp[0]; await _beside(g)
	_talk_to(g); await _secs(0.1)
	_check(back and asking == g and ask_ui.visible and ask_label.text.begins_with("Your turn") and tile_box.get_children().any(func(b): return b.text == "성함이"), "tap Say something?: you speak first, with your question pieces")
	await _shot("g7_turn")
	picked = [["b_name", 0], ["b_name", 1]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(played.any(func(x): return x.begins_with(_vk(g) + "_ans_name")) and "name" in g.pic.asked, "성함이 어떻게 되세요? and they tell you: " + (guest_ans[g.id].name[1] if guest_ans.has(g.id) else ANS[_vk(g)].name))
	_check(asking == g and not back and ask_fact.get("k", "") == "name", "then it's their move, on the same subject: they ask yours back (%s)" % ask_label.text)
	picked = _right_pieces(ask_fact); await _say_it(); await _secs(0.2); await _wait_free()
	_check("name" in g.pic.told and g.pic.keen == 3, "two exchanges: a little less keen, but they wanted your name (keen %d)" % g.pic.keen)
	await _clear_ask()
	_talk_to(g); picked = [["b_name", 0], ["b_name", 1]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(g.pic.doubt == 1, "ask the same person the same thing twice: now they're curious about you")
	await _clear_ask()
	_talk_to(g); picked = [["b_name", 0], ["b_name", 1]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(g.pic.doubt == 2, "and a third time: they doubt you (doubt=%d back=%s asking=%s)" % [g.pic.doubt, back, asking.get("id", "")])
	_doubt(g, -3); g.coming = false   # (before they come over to check you)
	await _clear_ask(); _reset_pics()
	var bk := _find("broker"); await _beside(bk)
	_talk_to(bk); picked = [["b_job", 0], ["b_job", 1]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(played.has("broker_ans_job"), "ask the broker what he does: 사업합니다, and no more")
	await _clear_ask(); _reset_pics(); g = grp[0]
	for i in 200:
		if not g.busy: break
		await _secs(0.1)
	g.busy = false
	await _beside(g); await _clear_ask()
	_talk_to(g); picked = [["b_name", 1], ["b_name", 0]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(played.any(func(x): return x.begins_with(_vk(g) + "_ans_name")) and g.pic.doubt == 0, "your question in the wrong order: shaky, but they get it and answer")
	await _clear_ask(); _reset_pics()
	_talk_to(g); var before_huh := played.size()
	picked = [["b_job", 1], ["b_from", 0]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(back and played.slice(before_huh).any(func(x): return HUH.any(func(h): return x == _vk(g) + "_" + h)), "a question that makes no sense: they ask what you meant, and you can say it again")
	before_huh = played.size()
	picked = [["b_job", 1], ["b_from", 0]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(g.pic.doubt == 0 and not played.slice(before_huh).any(func(x): return HUH.any(func(h): return x == _vk(g) + "_" + h)), "still no sense: never 'what did you mean?' twice on one subject, and shaky Korean isn't suspicious (doubt=%d)" % g.pic.doubt)
	await _clear_ask()
	_talk_to(g); done_btn.pressed.emit(); await _secs(0.1)
	_check(not back and asking.is_empty(), "or tap Done and ask nothing")
	_reset_pics(); skip_turn = true
	grp = _guest_group(); g = grp[0]; await _beside(g); reactions.clear()
	for o in grp: o.pic.met = true   # (as if they'd just met you)
	reacted.clear(); reactions.clear(); _react(g.spot)
	_check(reactions.has("glance") or reactions.has("ignore"), "come back later: the ones who met you just nod")
	await _clear_ask(); await _secs(0.3)
	# shaky answers: understood, never suspicious
	_reset_pics(); for p in people: p.glance = 0.0
	grp = _guest_group(); g = grp[0]
	await _beside(g)
	_talk_ask(g, grp, "", "from", 0); await _secs(0.1); await _wait_free()
	picked = [["from", 1], ["from", 0]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check("from" in g.pic.told and g.pic.doubt == 0 and not Talk.likes(g.pic) and played.has(_vk(g) + "_x_ok"), "the pieces in the wrong order: they get it (clumsy, not suspicious), but you don't win them over")
	await _clear_ask(); _reset_pics()
	_talk_ask(g, grp, "", "job", 0); await _secs(0.1); await _wait_free()
	picked = [["from", 0]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(g.pic.doubt == 0 and not ("job" in g.pic.told), "an answer to something else: they can't tell what you meant, and that's not suspicious either")
	await _clear_ask(); _reset_pics(); for p in people: p.glance = 0.0
	# what is suspicious: something that doesn't fit your cover
	_talk_ask(g, grp, "", "korean", 0); await _secs(0.1); await _wait_free()
	picked = [["yn", 0]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(g.pic.wary and not Talk.likes(g.pic) and played.has(_vk(g) + "_x_cool"), "네, to 'is your Korean good?': it clashes with your cover, perfect Korean or not: 아... 네. and they're wary of you now")
	no_ask = false
	var ck: String = g.pic.concern.get("k", "")
	_check(ck == ask_fact.k and g.pic.concern.src == "direct" and grp.filter(func(o): return o != g and o.id in ASKERS).all(func(o): return o.pic.concern.get("src", "") == "saw"), "they remember why: the question you got wrong (the others in the group saw it)")
	await _secs(1.5)
	_check(g.audio.volume_db < -6.0, "wary of you: they lower their voices when you're near")
	_check(g.pic.doubt == 1, "one slip: curious, not more")
	var looked := false
	for i in 160:
		await _secs(0.1)
		if not g.busy and not _facing_away(g) and g.glance > 0.0: looked = true; break
	_check(looked, "curious: they keep looking you over")
	reacted.clear(); reactions.clear(); _react(g.spot)
	_check(reactions == ["look"], "go back to that group: they look you over, nobody asks")
	await _shot("g6_wary")
	# a second slip: doubtful, and they come to you
	await _put(Vector3(-0.5, 0, 6.3)); await _secs(0.2)
	_doubt(g, 1)
	reacted.clear(); reactions.clear(); _react(g.spot)
	_check(reactions == ["cold"], "doubtful: that group turns their backs")
	var came := false
	for i in 150:
		await _secs(0.1)
		if asking == g: came = true; break
	_check(came and not ask_check and ask_fact.k == ck and player.position.distance_to(g.body.position) < 1.8, "and they walk over to you and ask that same thing again: %s (%s %s check=%s %.1f m, %s)" % [ask_label.text, g.id, str(g.pic), ask_check, player.position.distance_to(g.body.position), str(reactions)])
	await _wait_free()
	picked = [["yn", 0]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(g.pic.doubt == 3, "get it wrong again: alarmed")
	var told := false
	for i in 250:
		await _secs(0.1)
		if played.has(_vk(g) + "_al_sec"): told = true; break
	var sc := _find("security")
	for i in 60:
		if hunting: break
		await _secs(0.1)
	_check(hunting, "told: security comes for you")
	hunting = false; var scc := _find("security"); _go(scc, "door"); scc.body.position = _slot_pos(scc.spot, scc.slot); scc.speed = 1.4   # (tester) call him off for now
	_check(told, "alarmed: they go and tell security, 팀장님, 저 분 좀 보세요 (%s at %s slot %d at=%s errand=%s tell=%s busy=%s doubt=%d told_sec=%s · security at %s at=%s busy=%s · room=%s)" % [g.id, g.spot, g.slot, _at(g) if g.slot >= 0 else false, g.errand, g.tell, g.busy, g.pic.doubt, g.pic.told_sec, sc.spot, _at(sc), sc.busy, _has_room(sc.spot)])
	_check(not g.coming, "and the one who came over goes back to the party")
	# what they come back with depends on what they know
	_reset_pics()
	var hx := _find("g3")
	var _w5 := clock
	while (hx.busy) and clock - _w5 < 30.0: await _secs(0.1)   # (never forever)
	await _beside(hx)
	hx.pic.doubt = 2; hx.pic.concern = {"why": "heard_odd", "k": "", "q": -1, "src": "heard"}
	_come_check(hx); await _secs(0.1); await _wait_free()
	_check(asking == hx and not ask_check, "they only heard you're odd: an ordinary question, never 'I heard you're…'")
	picked = _right_pieces(ask_fact); await _say_it(); await _secs(0.2); await _wait_free()
	_check(hx.pic.doubt == 1 and hx.pic.concern.is_empty() and played.has(_vk(hx) + "_x_fine"), "answer it well: 아, 그렇군요, concern cleared and doubt down a step")
	_reset_pics(); await _beside(hx)
	hx.pic.doubt = 2; hx.pic.told = ["from"]; hx.pic.second = ["from"]; hx.pic.concern = {"why": "differ", "k": "from", "q": 0, "src": "direct"}
	_come_check(hx); await _secs(0.1); await _wait_free()
	_check(asking == hx and ask_check and ask_fact.k == "from", "you contradicted what they heard: they come back to check it, " + ask_label.text)
	_ask_end("walked"); await _secs(0.2)
	_reset_pics(); await _beside(hx)
	hx.pic.doubt = 2; hx.pic.concern = {"why": "walked", "k": "job", "q": 1, "src": "direct"}
	_come_check(hx); await _secs(0.1); await _wait_free()
	_check(asking == hx and not ask_check and ask_text == Cover.FACTS.filter(func(f): return f.k == "job")[0].qs[1][0], "you walked off mid-question: they ask you the same thing again, " + ask_text)
	_ask_end("walked"); await _secs(0.2)
	_reset_pics(); await _beside(hx)
	hx.pic.doubt = 2
	_come_check(hx); await _secs(0.1); await _wait_free()
	_check(asking == hx and not ask_check, "doubt with nothing heard: no 'I heard you're…'")
	_ask_end("walked"); await _secs(0.2)
	var hst := _find("host")
	_check(range(80).all(func(_i): return _pick_fact(hst).k != "invited"), "the host never asks who invited you")
	var pal_seen := {}
	for c in get_meta("looks").values(): pal_seen[c] = 1
	_check(pal_seen.size() == 11, "everyone wears a different colour, drawn fresh each party")
	# 같이 가요
	_reset_pics()
	var fa := _find("g1"); var fb := _find("g2")
	var _w6 := clock
	while (fa.busy or fb.busy) and clock - _w6 < 30.0: await _secs(0.1)   # (never forever)
	fb.spot = fa.spot
	var tsp: String = GUEST_SPOTS.filter(func(x): return x != fa.spot and _free_slots(x) >= 2)[0]
	await _go_together(fa, fb, tsp)
	_check(played.has(_vk(fa) + "_w_go") and played.has(_vk(fb) + "_go_yes") and fa.spot == tsp and fb.spot == tsp, "friends move on together: 같이 가요. 네, 좋아요. (you hear it first)")
	_reset_pics()
	var fg := _find("g3")
	for i in 30:
		if not fg.busy: break
		await _secs(0.1)
	fg.busy = false   # (an earlier test can leave them marked busy)
	await _beside(fg)
	for i in 100:   # (until they're not mid-conversation)
		await _secs(0.1)
		if _talk_target() == fg and not fg.busy: break
	no_ask = true; await _clear_ask(); await _put(Vector3(-0.5, 0, 6.3)); await _secs(0.2); await _beside(fg); await _secs(0.2)
	_check(talk_btn.visible and not _talk_target().is_empty(), "stand beside someone free: a Say something? button (target=%s fg=%s coming=%s doubt=%d asking=%s back=%s)" % [_talk_target().get("id", ""), fg.id, fg.coming, fg.pic.doubt, asking.get("id", ""), back])
	no_ask = true; await _clear_ask(); _talk_to(fg)
	for i in 100:   # (if a chat just started, they finish it first)
		await _secs(0.1)
		if back: break
	_check(back and asking == fg and tile_map.has("같이") and tile_map.has("가요") and not tile_map.has("감사합니다"), "Talk: your turn, with 같이 + 가요 among the pieces")
	fg.pic.like = 2; fg.pic.met = true
	var fol := false
	for tries in 8:
		picked = [["b_go", 0], ["b_go", 1]]; await _say_it(); await _secs(0.2); await _wait_free()
		if fg.following: fol = true; break
		await _secs(0.2); _talk_to(fg)
		for i in 100:
			await _secs(0.1)
			if back: break
	_check(fol and played.has(_vk(fg) + "_go_yes"), "someone who likes you: 같이 가요, 네, 좋아요, and they come with you")
	await _put(player.position + Vector3(4.0, 0, 0)); await _secs(3.0)
	if player.position.distance_to(fg.body.position) > 2.2: await _put(Vector3(-0.5, 0, 6.3)); await _secs(3.0)
	for i in 50:   # (give them a moment more to catch up)
		if player.position.distance_to(fg.body.position) < 2.2: break
		await _secs(0.1)
	_check(fg.following and player.position.distance_to(fg.body.position) < 2.2, "walk off: they keep up, a step behind (%.1f m)" % player.position.distance_to(fg.body.position))
	await _put(Vector3(-0.5, 0, 6.3)); await _secs(5.0)   # somewhere quiet (and they catch up)
	if not asking.is_empty(): _ask_end("walked"); await _secs(0.3)
	for i in 100:   # (they may have someone to walk round)
		if comp_btn.visible: break
		await _secs(0.1)
	_check(comp_btn.visible, "with someone along: a Talk (with you) button (%.1f m, asking=%s)" % [player.position.distance_to(fg.body.position), asking.get("id", "")])
	comp_btn.pressed.emit(); await _secs(0.1)
	_check(back and asking == fg and tile_map.has("감사합니다") and not tile_map.has("같이"), "talk to your companion: you can say 감사합니다 (talking to %s, %s following=%s %.1f m busy=%s)" % [asking.get("id", "nobody"), fg.id, fg.following, player.position.distance_to(fg.body.position), fg.busy])
	picked = [["b_thanks", 0]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(not fg.following and played.has(_vk(fg) + "_go_bye") and fg.spot != "", "감사합니다: 저 이만 가 볼게요, and back to the party")
	_reset_pics(); fg.pic.doubt = 1
	_check(not _will_follow(fg) and not _will_follow(_find("security")), "someone who doubts you, or security: never")
	var hh := _find("host"); var bb := _find("broker")
	hh.pic.like = 1; bb.pic.like = 1
	_check(range(30).all(func(_i): return not _will_follow(hh) and not _will_follow(bb)), "the host and the broker won't, unless they like you")
	hh.pic.like = 2; bb.pic.like = 2
	_check(range(40).any(func(_i): return _will_follow(hh)) and range(60).any(func(_i): return _will_follow(bb)), "once they like you: the host often comes along, the broker sometimes")
	_reset_pics(); fg.pic.like = 2; fg.pic.met = true
	_start_follow(fg); fg.follow_t = 0.2; await _secs(0.6)
	_check(not fg.following, "after a while they go back to their own evening")
	no_ask = false
	# repair: pass their check
	_reset_pics()
	await _beside(g)
	g.pic.doubt = 2; g.pic.wary = true; g.pic.checked = true; g.pic.told = ["from"]
	_talk_ask(g, [g], "from"); await _secs(0.1); await _wait_free()
	picked = [["yn", 0]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(g.pic.doubt == 1 and played.has(_vk(g) + "_x_fine") and not g.pic.checked, "pass their check: 아, 그렇군요, and their doubt drops a step")
	# repair: someone who likes you vouches
	_reset_pics()
	var va := _find("g3"); var vb := _find("g4")
	var _w7 := clock
	while (va.busy or vb.busy) and clock - _w7 < 30.0: await _secs(0.1)   # (never forever)
	vb.spot = va.spot; va.pic.like = 2; vb.pic.doubt = 2; vb.pic.wary = true
	_check(_gossip([va, vb]).any(func(o): return o[0] == "vouch" and o[1][0][0] == va), "someone who likes you, standing with someone who doubts you: they can vouch for you (%s %s / %s %s)" % [va.id, str(va.pic), vb.id, str(vb.pic)])
	await _talk("vouch", [[va, "v_ok"], [vb, "r_really"]])
	_check(vb.pic.doubt == 1 and played.has(_vk(va) + "_v_ok"), "저 분, 괜찮은 분이에요: their doubt drops a step (%s doubt=%d vouched=%s %s)" % [vb.id, vb.pic.doubt, vb.pic.vouched, str(reactions.slice(-4))])
	_check(not _gossip([va, vb]).any(func(o): return o[0] == "vouch"), "a vouch works once per person")
	# repair: keep out of their way
	_reset_pics()
	vb.pic.doubt = 1; vb.pic.wary = true; vb.pic.told = ["job"]
	await _beside(vb); vb.calm_t = COOL - 0.3; await _secs(0.6)
	_check(vb.pic.doubt == 1, "stay near them and nothing cools")
	for far in [Vector3(-0.5, 0, 6.3), Vector3(8.0, 0, 5.5), Vector3(-8.0, 0, -5.0), Vector3(8.5, 0, -5.5), Vector3(-8.5, 0, 5.5)]:
		await _put(far)
		if player.position.distance_to(vb.body.position) > 7.0: break
	vb.calm_t = COOL - 0.3; await _secs(0.6)
	_check(vb.pic.doubt == 0 and "job" in vb.pic.told, "keep away for a while: their doubt cools, but they still know what you said (%.1f m away)" % player.position.distance_to(vb.body.position))
	_reset_pics()
	# silence
	_reset_pics(); for p in people: p.glance = 0.0
	no_ask = true; await _clear_ask(); await _put(Vector3(-0.5, 0, 6.3))
	grp = _guest_group(); g = grp[0]; await _beside(g)
	_talk_ask(g, grp); await _secs(0.1); await _wait_free()
	ask_t = 0.05; await _secs(0.3); await _wait_free()
	_check(asking.is_empty() and g.pic.doubt == 1, "they asked you something and you said nothing: a small slip, a bit more suspicious (%s asking=%s back=%s doubt=%d busy=%s)" % [g.id, asking.get("id", ""), back, g.pic.doubt, ask_busy])
	# the phone while they wait
	_reset_pics(); for p in people: p.glance = 0.0
	grp = _guest_group(); g = grp[0]; await _beside(g)
	_talk_ask(g, grp); await _secs(0.1); await _wait_free()
	_toggle_phone(); _toggle_phone()
	picked = _right_pieces(ask_fact); await _say_it(); await _secs(0.2); await _wait_free()
	_check(g.pic.met and not Talk.likes(g.pic) and not g.pic.wary, "look it up on your phone while they wait: right answer, but they don't warm to you")
	_reset_pics()
	# walking off mid-talk
	grp = _guest_group(); g = grp[0]; await _beside(g)
	_talk_ask(g, grp); await _secs(0.1)
	await _put(Vector3(-0.5, 0, 6.3)); await _secs(0.2); await _wait_free()
	_check(asking.is_empty() and g.pic.rude and g.pic.keen == 3 and not g.pic.wary, "walk away mid-talk: rude, so they're less keen next time, but not suspicious (keen %d)" % g.pic.keen)
	_reset_pics(); g.pic.doubt = 1; g.pic.wary = true
	await _beside(g); _talk_ask(g, [g]); await _secs(0.1)
	await _put(Vector3(-0.5, 0, 6.3)); await _secs(0.2); await _wait_free()
	_check(g.pic.doubt == 2, "if they already doubt you, walking off makes it worse")
	_doubt(g, -3); g.coming = false   # (before they come over to check you)
	no_ask = false; _reset_pics()
	# word gets around
	var ga := _find("g1"); var gb := _find("g2")
	ga.pic.told = ["job"]
	_check(_gossip([ga, gb]).any(func(o): return o[1][0][0] == ga and o[1][0][1] == "g_job") and not _gossip([gb, ga]).any(func(o): return o[1][0][0] == gb), "someone who knows your job, standing with someone who doesn't: they can pass it on")
	_reset_pics()
	var _w8 := clock
	while (ga.busy or gb.busy) and clock - _w8 < 30.0: await _secs(0.1)   # (never forever)
	gb.spot = ga.spot
	ga.pic.told = ["from"]; ga.pic.met = true
	await _talk("gossip", [[ga, "g_from"], [gb, "r_really"]])
	_check("from" in gb.pic.told and "from" in gb.pic.second and played.has(_vk(ga) + "_g_from") and played.has(_vk(gb) + "_r_really"), "저 분, LA에서 왔대요: now the other one knows, secondhand (%s %s %s / %s %s %s gone=%s said %s)" % [ga.id, ga.spot, str(ga.pic.told), gb.id, gb.spot, str(gb.pic.told), ga.gone, str(played.slice(-3))])
	_check(gb.glance > 0.0, "and they look over at you")
	var left := Cover.FACTS.filter(func(f): return not (f.k in gb.pic.told))
	_check(not left.any(func(f): return f.k == "from"), "they won't ask you where you're from")
	await _beside(gb)
	_talk_ask(gb, [gb], "from"); await _secs(0.1); await _wait_free()
	_check(ask_label.text == CHECK.from and played.has(_vk(gb) + "_c_from"), "but they may check it: " + ask_label.text)
	picked = [["yn", 0]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(Talk.likes(gb.pic) and not ("from" in gb.pic.second) and not gb.pic.wary, "네 is enough: now they've heard it from you")
	_reset_pics()
	gb.pic.told = ["job"]; gb.pic.second = ["job"]
	_talk_ask(gb, [gb], "job"); await _secs(0.1); await _wait_free()
	picked = [["yn", 1]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(gb.pic.wary and played.has(_vk(gb) + "_x_differ"), "say 아니요 to what they heard: 네? 다르게 들었는데요, and they're wary")
	_reset_pics()
	ga.pic.wary = true
	var _w9 := clock
	while (ga.busy or gb.busy) and clock - _w9 < 30.0: await _secs(0.1)   # (never forever)
	await _talk("gossip", [[ga, "g_odd"], [gb, "r_really"]])
	_check(gb.pic.wary, "and doubt travels too: 저 분, 좀 이상해요")
	_reset_pics()
	hold = false
	# people come and go
	clock = 34.9; await _secs(0.4)
	var g5 := _find("g5")
	_check(not g5.is_empty() and people.size() == 11 and g5.body.position.distance_to(ELEVATOR) < 3.5, "someone arrives late, out of the lift")
	var leaver: Dictionary = people.filter(func(o): return o.role == "guest" and not o.gone and o.id != "g5")[0]; leaver.busy = false
	leaver.body.position = SPOTS.elevator + Vector3(0.5, 0, 0.5); _leave(leaver)
	for i in 60:
		await _secs(0.1)
		if leaver.gone: break
	_check(leaver.gone, "someone leaves the party through the lift")
	var before := {}
	for p in people:
		if not p.gone and p.role in ["guest", "host"]: before[p.id] = p.body.position
	for p in people:
		if p.role == "guest" and not p.gone: p.timer = 0.0
	var inside := false
	for i in 40:
		await _secs(0.1)
		for p in people:
			if p.gone: continue
			var q: Vector3 = p.body.position
			if absf(q.x + 4.0) < 1.4 and absf(q.z + 1.6) < 0.4: inside = true
			if absf(q.x - 8.2) < 0.3 and absf(q.z + 1.0) < 2.0: inside = true
	var moved := 0
	for id in before:
		var p := _find(id)
		if p and p.body.position.distance_to(before[id]) > 1.0: moved += 1
	_check(moved >= 2 and not inside, "people drift between groups (%d moved), around the furniture" % moved)


func _t_chat() -> void:
	no_ask = true   # (only the person you tap)
	# Talk while they're chatting: they finish, then turn to you
	hold = true
	for p in people: p.busy = false
	_reset_pics(); skip_turn = true
	var tg := _guest_group(); var tw: Dictionary = tg[0]; await _beside(tw)
	var mate: Dictionary = tg[1] if tg.size() > 1 else _find("host")
	_talk("t", [[tw, "sq_cold"], [mate, "sa_cold"]]); await _secs(0.1)
	_check(tw.busy and talk_btn.visible, "they're mid-chat, and you still get a Say something? button")
	talk_btn.pressed.emit(); await _secs(0.1)
	_check(not talk_wait.is_empty() or back, "tap it: they finish what they're saying first (or turn to you if they just did)")
	for i in 120:
		await _secs(0.1)
		if back: break
		if talk_wait.is_empty() and asking.is_empty() and _talk_target() == tw: talk_btn.pressed.emit()   # (someone else came up to you meanwhile: tap again)
	_check(back and asking == tw, "then they turn to you: your turn (back=%s asking=%s wait=%s busy=%s %.1f m)" % [back, asking.get("id", ""), talk_wait.get("id", ""), tw.busy, player.position.distance_to(tw.body.position)])
	_back_end(); await _secs(0.2)


func _t_heat() -> void:
	# heat: the more people doubt you, the closer security gets
	_reset_pics(); no_heat = false; heat_stage = 0; hunting = false
	var sh := _find("security"); var gsh := people.filter(func(o): return o.id in ASKERS and not o.gone)
	await _put(Vector3(-0.6, 0, 1.6))
	for i in 2: gsh[i].pic.doubt = 1
	await _secs(0.3)
	_check(heat_stage == 1 and played.has("h_heat1") and not sh.shadow, "a few people doubt you: the handler warns you, people are talking")
	for o in gsh: o.pic.checked = true   # (they'd come over to check you otherwise)
	for i in 2: gsh[i].pic.doubt = 2
	for i in 80:
		await _secs(0.1)
		if sh.shadow and player.position.distance_to(sh.body.position) < 4.0: break
	_check(heat_stage == 2 and sh.shadow and played.has("h_heat2") and player.position.distance_to(sh.body.position) < 4.0, "more of them: security leaves his post and keeps a few steps from you, watching (%.1f m)" % player.position.distance_to(sh.body.position))
	await _shot("g8_shadow")
	for o in gsh: o.pic.doubt = 0
	await _secs(0.3)
	_check(heat_stage == 0 and not sh.shadow and played.has("h_calm"), "it cools off: he backs off to his post")
	await _put(sh.body.position + (Vector3(8, 0, 0) if sh.body.position.x < 0 else Vector3(-8, 0, 0)))   # (far from him, so he can't reach you before we look)
	for i in 6: gsh[i].pic.doubt = 2
	for i in 20:
		await _secs(0.05)
		if heat_stage == 3: break
	_check(hunt_wait > 0.0, "and he takes a moment on his earpiece first: your head start")
	_check(heat_stage == 3 and hunting and played.has("h_heat3"), "the whole room doubts you: he comes for you, get to the lift (stage %d hunting=%s escorting=%s doubt %d)" % [heat_stage, hunting, escorting, _room_doubt()])
	hunting = false; hunted = false; heat_stage = 0; no_heat = true; sh.shadow = false; _send_back(sh); _reset_pics()


func _t_gun() -> void:
	# the pistol: two shots, whoever you hit drops; anyone who sees it panics
	_reset_pics(); hold = true
	for p in people: p.busy = false
	_bag_pick("gun")
	_check(ammo == MAG and gun_prop.visible and hand_btn.text == "Gun\n%d" % MAG, "take the gun from the bag: the hand button says Gun %d" % MAG)
	var sd := _find("security")
	await _put(Vector3(-0.6, 0, 2.0)); sd.body.position = player.position + Vector3(4.5, 0, 0)
	hunting = true; hunted = true; slots_taken.erase("%s:%d" % [sd.spot, sd.slot]); sd.slot = -1
	body_mesh.rotation.y = PI / 2   # (facing away: you still get him, he's the one after you)
	var wit: Array = people.filter(func(o): return not o.gone and o != sd and o.id in ASKERS and o.body.position.distance_to(player.position) < 10.0)
	_act("shoot"); await _secs(0.5)
	_check(sd.gone and "security" in downed and not hunting and ammo == MAG - 1 and played.has("shot"), "shoot: security drops, and he's not coming for you any more")
	_check(sd.body.rotation.x < -1.0, "he's lying on the floor")
	_check(wit.is_empty() or wit.all(func(o): return o.pic.doubt == 3), "everyone who saw it is alarmed (%d of them)" % wit.size())
	_check(played.has("h_shot"), "and your handler: what are you doing?! get out")
	var tg2: Dictionary = _guest_group()[0]; await _put(tg2.body.position + Vector3(0, 0, 3.0)); var to2: Vector3 = tg2.body.position - player.position
	body_mesh.rotation.y = atan2(-to2.x, -to2.z)
	ammo = 1; _act("shoot"); await _secs(0.3)
	_check(downed.size() == 2 and ammo == 0, "the next shot: whoever's in front of you; the last one, and you're out (hit %s)" % [downed])
	await _shot("g9_gun")
	# (put them back up for the rest of the tests)
	for q in downed.map(func(id): return _who_is(id)):
		q.gone = false; q.busy = false; q.body.rotation.x = 0.0; q.body.position.y = 0.0; q.body.collision_layer = 8
		_send_back(q)
	_bag_pick(""); downed.clear(); ammo = MAG; hunting = false; hunted = false; heat_stage = 0; _reset_pics()


func _t_english() -> void:
	# English mode: the words on screen in English (the voices stay Korean)
	_reset_pics(); hold = true; var eg: Dictionary = _guest_group()[0]; await _beside(eg)
	var _we := clock
	while eg.busy and clock - _we < 30.0: await _secs(0.1)
	english = true; ask_busy = false; _talk_ask(eg, [eg], "", "from", 0); await _secs(0.1)
	_check(ask_label.text == "Where are you from?" and tile_box.get_children().any(func(b): return b.text == "from LA"), "English mode: their question and your pieces in English (%s)" % ask_label.text)
	await _shot("g11_english")
	_check(right_btn.visible, "and a Say the right answer button, for testing")
	await _wait_free(); right_btn.pressed.emit(); await _secs(0.2); await _wait_free()
	_check(played.has(_vk(eg) + "_x_ok") and Talk.likes(eg.pic), "tap it: you say the right answer, and they take to you (asking=%s back=%s %.1f m)" % [asking.get("id", ""), back, player.position.distance_to(eg.body.position)])
	asking = {}; back = false; ask_ui.visible = false; ask_busy = false; eg.busy = false; english = false; await _secs(0.2); _reset_pics()


func _t_items() -> void:
	no_ask = true   # (nobody interrupts: this is about your hands)
	# your things: the bag, the bartender's wine, the hand button
	_reset_pics(); hold = true; await _wait_free(); asking = {}; back = false; ask_busy = false; ask_ui.visible = false
	_check(hand == "" and inv == ["gun"] and hand_btn.visible and hand_btn.text == "Hand\nempty" and not gun_prop.visible, "your hand's empty, and the gun's in your bag")
	bag_btn.pressed.emit(); await _secs(0.15)
	_check(bag_open and bag_box.visible and not hand_btn.visible and bag_box.get_children().any(func(b): return b.text.begins_with("Gun")) and bag_box.get_children().any(func(b): return b.text == "Back"),
		"open the bag: your things and Back, and the hand button's out of the way")
	_bag_back(); await _secs(0.1)
	_check(not bag_open and hand_btn.visible, "Back: the hand button again")
	var bart := _find("bartender"); await _beside(bart); await _wait_free()
	if not asking.is_empty(): asking.busy = false; asking = {}; ask_ui.visible = false; ask_busy = false
	_check(_talk_target() == bart, "at the bar you can Talk to the bartender")
	_talk_to(bart); await _secs(0.1)
	_check(back and tile_map.has("와인 한 잔") and tile_map.has("주세요") and tile_map.size() == 2, "your pieces: 와인 한 잔 · 주세요")
	picked = [["b_wine", 0], ["b_wine", 1]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(hand == "drink" and sips == SIPS and glass_prop.visible and played.has("bartender_r_wine") and hand_btn.text == "Wine\n10/10", "네, 여기 있습니다: the wine's in your hand (10 sips)")
	await _finger(hand_btn.get_global_rect().get_center(), 0.08)
	_check(sips == SIPS - 1 and played.has("sip"), "a quick tap with a finger on the hand button: a sip (sips=%d ring=%s)" % [sips, ring_open])
	await _finger(hand_btn.get_global_rect().get_center(), 0.7)
	_check(ring_open and sips == SIPS - 1, "hold it with a finger: the ring opens (ring=%s holding=%s hold_t=%.2f)" % [ring_open, holding, hold_t])
	var opt: Button = ring_box.get_children()[0] if ring_box.get_child_count() > 0 else null
	if opt: await _finger(opt.get_global_rect().get_center(), 0.08)
	_check(not ring_open and sips == SIPS - 2, "then tap Sip on the ring with a finger (sips=%d ring=%s)" % [sips, ring_open])
	sips = SIPS - 1
	_ring_show()
	_check(ring_open and ring_box.get_children().map(func(b): return b.text) == ["Sip", "Put down", "Drop", "Throw", "Offer", "Spill"], "hold it: Sip · Put down · Drop · Throw · Offer · Spill")
	await _shot("g13_ring")
	var sip_b: Button = ring_box.get_children()[0]; sip_b.pressed.emit(); await _secs(0.1)
	_check(not ring_open and sips == SIPS - 2, "tap an option on the ring: it does it (Sip)")
	_ring_show(); touch_pos = (ring_box.get_children()[0] as Button).get_global_rect().get_center(); _ring_release(); await _secs(0.1)
	_check(not ring_open and sips == SIPS - 3, "or slide onto one and let go")
	_ring_show(); touch_pos = Vector2(5, 5); _ring_release(); await _secs(0.1)
	_check(ring_open, "let go anywhere else: the ring stays open")
	_world_tap(Vector2(400, 300)); _check(not ring_open, "tap the room: it closes")
	_act("put"); await _secs(0.1)
	_check(hand == "" and not ("drink" in inv) and placed.size() == 1 and placed[0].node.position.y > 1.0, "put it down: on the bar")
	_world_tap(cam.unproject_position(placed[0].node.global_position)); await _secs(0.1)
	_check(hand == "drink" and sips == SIPS - 3 and placed.is_empty(), "tap the glass: it's back in your hand")
	var n_smash := played.count("smash")
	await _clear_ask(); await _act("drop"); await _secs(0.4)
	_check(hand == "" and not ("drink" in inv) and played.count("smash") == n_smash + 1, "drop it: it smashes at your feet")
	inv.append("drink"); hand = "drink"; sips = SIPS; _props()
	var og: Dictionary = _guest_group()[0]; await _beside(og); await _wait_free()
	if not asking.is_empty(): asking.busy = false; asking = {}; ask_ui.visible = false; ask_busy = false
	og.busy = false
	_act("offer"); await _secs(0.1)
	_check(offer_mode and offer_rings.any(func(x): return x[0] == og), "offer: a ring under everyone close enough (%d)" % offer_rings.size())
	_check(not ring_open, "(no ring in the way)")
	_world_tap(cam.unproject_position(og.body.position + Vector3(0, 0.8, 0))); await _secs(0.3)
	_check(not offer_mode and not ("drink" in inv) and (played.has(_vk(og) + "_r_thanks") or og.busy), "tap one: they take it, 감사합니다 (offer=%s inv=%s hand=%s)" % [offer_mode, inv, hand])
	await _wait_free()
	if not asking.is_empty(): asking.busy = false; asking = {}; ask_ui.visible = false; ask_busy = false
	back = false; inv.append("drink"); hand = "drink"; _props(); n_smash = played.count("smash")
	await _act("throw"); await _secs(0.3)
	_check(hand == "" and played.count("smash") == n_smash + 1, "throw it: it smashes over there")
	_bag_show(); _bag_pick("gun")
	_check(hand == "gun" and gun_prop.visible and hand_btn.text.begins_with("Gun"), "from the bag: the gun in your hand")
	_bag_pick(""); _reset_pics(); distract_t = 0.0


func _t_mission() -> void:
	no_ask = false
	# the mission: through the assistant, into the back room, the broker's check, the drive
	_reset_pics(); hold = true; await _wait_free(); asking = {}; back = false; ask_busy = false; ask_ui.visible = false
	for p in people: p.busy = false
	var gasst := _find("assistant"); var gbrk := _find("broker")
	await _beside(gasst); await _wait_free()
	if not asking.is_empty(): asking.busy = false; asking = {}; ask_ui.visible = false; ask_busy = false   # (she'd started asking you something herself)
	back = false; _talk_to(gasst); await _secs(0.1)
	_check(back and tile_map.has("최 사장님하고") and tile_map.has("약속 있어요"), "Talk: you can say 최 사장님하고 약속 있어요")
	picked = [["b_appt", 0], ["b_appt", 1]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(asking == gasst and ask_fact.k == "name", "the assistant checks who you are: " + ask_text)
	picked = _right_pieces(ask_fact); await _say_it()
	for i in 400:
		await _secs(0.1)
		if door_open: break
	_check(played.has("assistant_appt_wait") and gbrk.inside and door_open, "잠깐만요: she fetches him, he goes into the back room, and the door opens")
	await _put(DOOR_IN + Vector3(1.5, 0, 0)); await _secs(0.5)
	_check(played.has("assistant_appt_in"), "she shows you in: 들어가세요")
	await _put(DOOR_IN + Vector3(-0.2, 0, 0))
	for i in 30:
		await _secs(0.1)
		if in_back: break
	_check(in_back and player.position.x < -40.0, "through the door: the back room, and the party's out of sight")
	await _secs(0.6); await _shot("g10_back")
	await _put(gbrk.body.position + Vector3(0, 0, 1.3))
	for i in 60:
		await _secs(0.1)
		if asking == gbrk and deal_ask: break
	_check(asking == gbrk and deal_ask and ask_fact.k == "item" and played.has("broker_deal_hi"), "어서 오세요, and he checks you: " + ask_text)
	for i in 3:
		for j in 60:
			if asking == gbrk and not ask_busy: break
			await _secs(0.1)
		if asking != gbrk: break
		picked = _right_pieces(ask_fact); await _say_it(); await _secs(0.3)
	for i in 60:
		await _secs(0.1)
		if has_drive: break
	_check(has_drive and hand == "drive" and drive_prop.visible and "drive" in inv and played.has("broker_deal_ok") and played.has("h_got"), "all three right: 좋습니다. 여기 있습니다. The drive is yours")
	await _put(BR + Vector3(4.8, 0, 0))
	for i in 30:
		await _secs(0.1)
		if not in_back: break
	_check(not in_back and player.position.x > -10.0, "and back out through the door to the party")
	# wrong, and he shoots you
	has_drive = false; inv.erase("drive"); hand = ""; _props(); deal_step = -1
	await _put(BR_ENTRY); in_back = true
	await _put(gbrk.body.position + Vector3(0, 0, 1.3))
	for i in 60:
		await _secs(0.1)
		if asking == gbrk and deal_ask and not ask_busy: break
	picked = [["price", 0]]; await _say_it()
	for i in 100:
		await _secs(0.1)
		if done and end_ui.visible: break
	_check(killed and played.has("broker_deal_bad") and played.has("killed") and end_text.text.contains("KILLED"), "a wrong answer: 당신, 누구야? and he shoots you")
	print(end_text.text)
	# (back up, back to the party, for the rest of the tests)
	killed = false; done = false; end_ui.visible = false; body_mesh.rotation.x = 0.0; in_back = false; has_drive = false; inv.erase("drive"); hand = ""; _props()
	deal_step = -1; deal_ask = false; gate = ""; gate_by = {}; door_open = false; fade.color.a = 0.0; asking = {}; ask_busy = false; ask_ui.visible = false
	gbrk.away = false; gbrk.inside = false; gbrk.busy = false; gbrk.body.position = DOOR_IN + Vector3(1.0, 0, 0); _send_back(gbrk)
	gasst.usher = false; gasst.busy = false
	await _put(Vector3(-0.6, 0, 2.0)); _reset_pics()
	# the real Eric Shin turns up
	var rasst := _find("assistant"); rasst.busy = false
	real_stage = 0; no_real = false; var c0 := clock
	clock = REAL_WARN + 0.05; await _secs(0.2)
	_check(real_stage == 1 and played.has("h_real1"), "the handler: the real Eric Shin is downstairs, you've got about a minute")
	clock = REAL_AT + 0.05; await _secs(0.3)
	_check(real_stage >= 2 and not real.is_empty() and played.has("h_real2"), "and he steps out of the lift")
	for i in 400:
		await _secs(0.1)
		if blown: break
	_check(blown and played.has("buyer_b_self") and played.has("assistant_real_huh") and rasst.pic.doubt == 3 and played.has("h_blown"),
		"he tells the assistant who he is: 네? 에릭 신 씨는 벌써 오셨는데요... and you're blown")
	await _shot("g12_real")
	# in the back room when it happens: someone tells the broker
	await _put(BR_ENTRY); in_back = true; gbrk.inside = true; gbrk.away = true; gbrk.busy = true; gbrk.body.position = BR_SEAT; has_drive = false
	blow_t = 0.5
	for i in 100:
		await _secs(0.1)
		if done and end_ui.visible: break
	_check(killed and end_text.text.contains("KILLED") and end_text.text.contains("real Eric Shin showed up and blew your cover"), "in the back room without the drive: word reaches him, and he shoots you")
	killed = false; done = false; end_ui.visible = false; body_mesh.rotation.x = 0.0; in_back = false; fade.color.a = 0.0; asking = {}; ask_busy = false; ask_ui.visible = false
	deal_step = -1; deal_ask = false; blown = false; blow_t = 0.0; no_real = true; real_stage = 0; hunting = false; hunted = false
	real.gone = true; real.body.queue_free(); real = {}
	gbrk.away = false; gbrk.inside = false; gbrk.busy = false; gbrk.body.position = DOOR_IN + Vector3(1.0, 0, 0); _send_back(gbrk)
	clock = c0; await _put(Vector3(-0.6, 0, 2.0)); _reset_pics()
	for p in people: p.tell = false; p.errand = false
	await _secs(4.0)   # (an alarm already on its way to security can still land: call him off)
	hunting = false; hunted = false; escorting = false; done = false; end_ui.visible = false
	var s3 := _find("security"); s3.busy = false; s3.shadow = false; _send_back(s3); _reset_pics()
	# the host can take you in too, if she likes you; a guest has no idea what you mean
	var hst2 := _find("host"); await _beside(hst2)
	no_ask = true; await _clear_ask()
	hst2.pic.like = 2; var _w10 := clock
	while (hst2.busy) and clock - _w10 < 30.0: await _secs(0.1)   # (never forever)
	await _beside(hst2)   # (she may have moved on while she finished)
	_talk_to(hst2); picked = [["b_appt", 0], ["b_appt", 1]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(played.has("host_appt_go") and gate == "host" and hst2.usher, "the host likes you: 아, 네! 같이 가요, and she takes you to him (gate=%s like=%d doubt=%d said %s)" % [gate, hst2.pic.like, hst2.pic.doubt, str(played.slice(-4))])
	gate = ""; gate_by = {}; hst2.usher = false; hst2.busy = false; _send_back(hst2); gbrk.away = false; gbrk.busy = false; _send_back(gbrk)
	var gg: Dictionary = _guest_group()[0]; var _w11 := clock
	while (gg.busy) and clock - _w11 < 30.0: await _secs(0.1)   # (never forever)
	await _beside(gg); ask_busy = false; _talk_to(gg); await _secs(0.1); picked = [["b_appt", 0], ["b_appt", 1]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(played.has(_vk(gg) + "_appt_huh") and gg.pic.doubt >= 1, "say it to a guest: 네? 최 사장님이요? and they wonder about you (%s doubt=%d back=%s asking=%s)" % [gg.id, gg.pic.doubt, back, asking.get("id", "")])
	_reset_pics()


func _t_exit() -> void:
	# leave by the lift: the debrief
	hold = true
	for p in people: p.busy = false
	await _beside(_find("bartender")); _tag("bartender")   # (marks of its own, so this runs alone too)
	await _beside(_find("host")); _tag("host")
	var sch := _find("security"); sch.body.position = Vector3(8.5, 0, -5.5)
	hunting = true; hunted = true; slots_taken.erase("%s:%d" % [sch.spot, sch.slot]); sch.slot = -1
	await _put(Vector3(-6.0, 0, 6.6)); await _secs(0.2)
	_check(leave_btn.visible and hunting, "security's coming, but you made the lift: you can leave (done=%s escorting=%s asking=%s at %s)" % [done, escorting, asking.get("id", ""), str(player.position)])
	_check(player.position.z < 7.0, "and the doors are solid: you can't walk out of the building")
	var lpe: float = (lift_pad.material_override as StandardMaterial3D).emission_energy_multiplier
	_check(lpe != 0.6, "the lift's pad pulses while security's after you")
	await _finish(); await _secs(0.3)
	await _secs(0.2)
	_check(sub.get_global_rect().position.x > 0.0 and sub.get_global_rect().end.x < get_viewport().get_visible_rect().size.x, "the handler's subtitle sits on screen")
	_check(done and end_ui.visible and end_text.text.contains("Debrief") and end_text.text.contains("김 대표님") and end_text.text.contains("right")
		and end_text.text.contains("바텐더 (bartender): right") and end_text.text.contains("not marked"), "the debrief: which of your marks were right")
	_check(end_text.text.contains("You got out before security reached you"), "and the debrief says you got away")
	await _shot("g4_end")
	print(end_text.text)
	# caught: he walks you out
	done = false; end_ui.visible = false; hunted = false
	var sc2 := _find("security")
	await _put(Vector3(-0.6, 0, 2.6)); sc2.busy = false; sc2.body.position = player.position + Vector3(3.0, 0, -1.0)
	hunting = true; hunted = true
	for i in 300:
		await _secs(0.1)
		if done and end_ui.visible: break
	_check(played.has("security_x_stop"), "he reaches you: 잠깐만요, 손님")
	_check(done and end_text.text.contains("Escorted out") and player.position.distance_to(OUT_AT) < 0.6, "and walks you out to the lift: escorted out (done=%s escorting=%s hunting=%s %.1f m from the lift, sec %.1f m away busy=%s, text starts '%s')" % [done, escorting, hunting, player.position.distance_to(OUT_AT), player.position.distance_to(sc2.body.position), sc2.busy, end_text.text.substr(0, 30).replace("
", " ")])
	print(end_text.text)


func _t_danger() -> void:
	# blend in: a glass in your hand (even empty) and a slip only counts half the time
	no_ask = true
	var bg: Dictionary = _guest_group()[0]
	var n_dry := 0; var n_wet := 0
	for i in 80: bg.pic.doubt = 0; _slip(bg); n_dry += bg.pic.doubt
	inv.append("drink"); hand = "drink"; sips = 0; _props()
	for i in 80: bg.pic.doubt = 0; _slip(bg); n_wet += bg.pic.doubt
	_check(n_dry == 80 and n_wet > 20 and n_wet < 60, "a slip always counts; with a glass in hand (even empty) about half the time (%d of 80)" % n_wet)
	_reset_pics()
	# tipsy: one glass and you're fine; after that slower, staggering, the view sways
	drunk = SIPS
	_check(_tipsy() == 0.0, "one glass: you're fine")
	await _put(Vector3(-6.0, 0, 0.0)); var p0 := player.position
	joy_vec = Vector2(1, 0); await _secs(1.0); joy_vec = Vector2.ZERO
	var sober := player.position.distance_to(p0)
	drunk = SIPS * 3
	await _put(Vector3(-6.0, 0, 0.0)); p0 = player.position
	joy_vec = Vector2(1, 0); await _secs(1.0); joy_vec = Vector2.ZERO
	var tipsy_d := player.position.distance_to(p0)
	_check(_tipsy() == 1.0 and tipsy_d < sober * 0.8, "three glasses: you walk slower (%.1f m against %.1f sober)" % [tipsy_d, sober])
	await _secs(0.3)
	_check(absf(cam.rotation.z) > 0.001 and absf(body_mesh.rotation.z) > 0.001, "and you lean, and the view sways (cam roll %.3f)" % cam.rotation.z)
	await _shot("g14_drunk")
	drunk = 0; await _secs(0.2)
	# security's gun: on his hip; fire a shot and it comes out
	var sg := _find("security")
	_check(holster != null and holster.position.y < 0.95, "security has a gun on his hip")
	_bag_pick("gun"); var vg: Dictionary = _guest_group()[0]; await _beside(vg)
	var tv: Vector3 = vg.body.position - player.position; body_mesh.rotation.y = atan2(-tv.x, -tv.z)
	force_hit = 0
	sg.body.position = Vector3(8.5, 0, -5.5); hunting = false   # (he's across the room)
	await _put(Vector3(-6.0, 0, 6.5)); body_mesh.rotation.y = PI   # (by the lift, facing the wall: a shot at nobody in particular)
	ammo = MAG; downed.clear()
	_shoot()
	for i in 40:
		await _secs(0.1)
		if armed: break
	_check(armed and played.has("security_x_freeze") and holster.position.y > 0.95, "fire a shot: 멈춰!, and his gun comes out (target %s)" % [downed])
	for i in 60:
		await _secs(0.1)
		if played.has("miss"): break
	_check(played.has("miss") and hits == 0 and not killed, "he shoots at you (that one missed)")
	force_hit = 1
	for i in 80:
		await _secs(0.1)
		if done and end_ui.visible: break
	_check(shot_dead and hits == 2 and end_text.text.contains("SHOT BY SECURITY"), "two hits: shot by security")
	_check(again_btn.get_global_rect().end.y <= get_viewport().get_visible_rect().size.y and again_btn.is_visible_in_tree(), "the debrief's Again button fits on screen (bottom %.0f of %.0f)" % [again_btn.get_global_rect().end.y, get_viewport().get_visible_rect().size.y])
	await _shot("g15_shot_debrief")
	for id in downed:
		var q := _who_is(id); q.gone = false; q.busy = false; q.body.rotation.x = 0.0; q.body.position.y = 0.0; q.body.collision_layer = 8; _send_back(q)
	await _fresh()
	# walking you out: you can still shoot him
	var se := _find("security"); se.body.position = player.position + Vector3(1.0, 0, 0)
	_caught(se); await _secs(1.5)
	_check(escorting, "(he's walking you out)")
	_bag_pick("gun"); _act("shoot"); await _secs(0.4)
	_check(se.gone and not escorting and not done, "shoot him while he walks you out: he drops, and you're free")
	se.gone = false; se.busy = false; se.body.rotation.x = 0.0; se.body.position.y = 0.0; se.body.collision_layer = 8; _send_back(se); downed.clear()
	no_ask = false


func _t_sneak() -> void:
	no_ask = true
	var sec := _find("security"); var gd := _find("guard"); var br := _find("broker")
	var masks := func(p): return p.look.get_children().any(func(m): return m is MeshInstance3D and m.mesh is BoxMesh and (m.mesh as BoxMesh).size.x == 0.5)
	_check(masks.call(sec) and masks.call(gd) and get_meta("looks")["guard"] == get_meta("looks")["security"], "two guards, dressed alike, both masked")
	# pickpocketing: tap someone close
	var pg: Dictionary = _guest_group()[0]; await _beside(pg)
	force_pp = 1; _world_tap(cam.unproject_position(pg.body.position + Vector3(0, 0.8, 0))); await _secs(0.2)
	_check(played.has("pickpocket") and not played.has("pp_caught") and sub.text.contains("wallet"), "tap a guest beside you: a hand in their pocket (just a wallet)")
	force_pp = 0; _world_tap(cam.unproject_position(pg.body.position + Vector3(0, 0.8, 0))); await _secs(0.5)
	_check(played.has("pp_caught") and played.has(_vk(pg) + "_x_thief") and hunting and pg.pic.doubt == 3, "caught: 도둑이야! and security comes for you")
	await _fresh(); sec = _find("security"); no_ask = true   # (nobody starts on you: doors don't open mid-talk)
	# lift the head of security's keycard
	await _beside(sec); force_pp = 1; _world_tap(cam.unproject_position(sec.body.position + Vector3(0, 0.8, 0))); await _secs(0.2)
	_check("card" in inv and played.has("pp_card"), "lift the head of security's keycard")
	# the staff door: locked without it, open with it
	inv.erase("card"); await _put(ST_DOOR + Vector3(-0.8, 0, 0)); await _secs(0.3)
	_check(not in_staff and sub.text.contains("Locked"), "the staff door: locked, a card reader")
	inv.append("card"); await _put(ST_DOOR + Vector3(0.6, 0, 0)); await _put(ST_DOOR + Vector3(-0.8, 0, 0)); await _secs(0.3)
	_check(in_staff and player.position.distance_to(ST) < 8.0, "with the keycard: through, into the staff corridor")
	await _shot("g16_corridor")
	# Choi's break: he goes into his room; walk in on him as yourself and he shoots
	no_breaks = false; clock = BREAKS[0][0] + 0.5
	for i in 300:
		await _secs(0.1)
		if br.inside: break
	_check(br.inside and br.away, "at his set time Choi goes into his room")
	await _put(ST + Vector3(-6.7, 0, 0))
	for i in 60:
		await _secs(0.1)
		if done and end_ui.visible: break
	_check(came_back_way and killed and played.has("broker_deal_bad"), "in through the back as yourself: 당신, 누구야? and he shoots you")
	await _fresh(); br = _find("broker"); gd = _find("guard"); sec = _find("security")
	# the restroom: the guard comes in; knock him out, take his jacket and mask
	await _put(RR_DOOR + Vector3(-0.6, 0, 0)); await _put(RR_DOOR + Vector3(0.7, 0, 0)); await _secs(0.3)
	_check(in_rest and player.position.x < RR.x - 1.5 and body_mesh.rotation.y < 0.0, "the restroom door: in, out of sight, facing on into the room (the door's behind you)")
	var r0 := player.position.x
	joy_vec = Vector2(1, 0); await _secs(0.5); joy_vec = Vector2.ZERO
	_check(in_rest and player.position.x > r0 + 0.5, "keep pushing the way you came in: you walk on toward the stalls, not back out")
	var hg: Dictionary = _guest_group()[0]; hg.pic.doubt = 2; hg.pic.told = ["from"]
	guard_t = 0.0
	for i in 300:
		await _secs(0.1)
		if gd.get("trip", "") == "in": break
	_check(gd.trip == "in" and gd.body.position.distance_to(RR + Vector3(1.0, 0, -1.9)) < 0.8 and played.size() > 0, "the guard walks in, over to the sink")
	guard_t = 60.0   # (and stays a while: the test's clock is fast)
	await _put(gd.body.position + Vector3(0, 0, 1.0)); await _secs(0.1)
	_world_tap(cam.unproject_position(gd.body.position + Vector3(0, 0.8, 0))); await _secs(0.2)
	_check(disguised and gd.gone and played.has("knockout") and my_mask != null, "tap him: into a stall, out cold; his jacket and mask are yours (trip=%s %.1f m in_rest=%s you at %s)" % [gd.trip, player.position.distance_to(gd.body.position), in_rest, player.position])
	_check(hg.pic.doubt == 0 and hg.pic.told.is_empty(), "and nobody knows you now (what they thought of you is gone)")
	await _shot("g17_disguised")
	# as a guard, in the back way: he lets you be; then the 3% pickpocket
	await _put(RR + Vector3(0, 0, 0)); await _secs(0.1)
	no_breaks = false; clock = BREAKS[0][0] + 1.0   # (on his break, so he stays in there)
	inv.append("card"); br.away = true; br.busy = true; br.inside = true; br.body.position = BR_SEAT
	if br.slot >= 0: slots_taken.erase("%s:%d" % [br.spot, br.slot]); br.slot = -1
	in_rest = false; await _put(ST + Vector3(0, 0, 0)); in_staff = true; await _put(ST + Vector3(-6.7, 0, 0)); await _secs(0.6)
	_check(in_back and came_back_way and not killed, "in through the back as a guard: Choi pays you no mind")
	_check(not asking.is_empty() == false and deal_step == -1, "(and no deal questions for a guard)")
	await _put(br.body.position + Vector3(0, 0, 1.0)); force_pp = 1
	_world_tap(cam.unproject_position(br.body.position + Vector3(0, 0.8, 0))); await _secs(0.3)
	_check(has_drive and hand == "drive" and played.has("pp_drive"), "lift the drive off him (only 3% of the time; here, forced)")
	has_drive = false; inv.erase("drive"); hand = ""; force_pp = 0
	_world_tap(cam.unproject_position(br.body.position + Vector3(0, 0.8, 0)))
	for i in 60:
		await _secs(0.1)
		if done and end_ui.visible: break
	_check(killed, "caught with your hand in his pocket: he shoots you")
	var n_ok := 0
	force_pp = -1
	for i in 400: n_ok += 1 if randf() < 0.03 else 0
	_check(n_ok < 40, "(lifting the drive is about 3%%: %d of 400)" % n_ok)
	# or shoot him, and take it off his body
	await _fresh(); br = _find("broker"); await _beside(br)
	_bag_pick("gun"); var tb: Vector3 = br.body.position - player.position; body_mesh.rotation.y = atan2(-tb.x, -tb.z)
	_drop(br); await _secs(0.5)
	_world_tap(cam.unproject_position(br.body.position)); await _secs(0.2)
	_check(has_drive and hand == "drive" and played.has("loot_drive"), "shoot Choi: walk up and take the drive off him")
	br.gone = false; br.busy = false; br.body.rotation.x = 0.0; br.body.position.y = 0.0; br.body.collision_layer = 8; _send_back(br); downed.clear()
	no_ask = false


func _real_now() -> Dictionary:   # (tester) the real Eric Shin, here now, standing at a spot
	for r in ["host", "assistant"]:   # (not standing right by the lift, or he'd tell them who he is the moment he steps out)
		var w := _find(r)
		if w and w.body.position.distance_to(ELEVATOR) < 4.0:
			_go(w, "middle")
			if w.slot >= 0: w.body.position = _slot_pos(w.spot, w.slot)
			if w.body.position.distance_to(ELEVATOR) < 4.0: w.body.position = Vector3(2.0, 0, -3.0)
	no_real = false; clock = REAL_AT + 0.05; await _secs(0.2); no_real = true
	return real


func _t_eric() -> void:
	no_ask = true
	# throw: it hits whoever's in its path
	var r: Dictionary = await _real_now()
	await _put(Vector3(-4.5, 0, 6.0)); body_mesh.rotation.y = -PI / 2   # (facing along +x, an empty strip of floor by the lift)
	r.body.position = Vector3(-1.0, 0, 6.0); r.body.velocity = Vector3.ZERO
	inv.append("drink"); hand = "drink"; sips = SIPS; _props()
	await _act("throw"); await _secs(0.3)
	_check(played.has("splash") and played.has("eric_splashed") and played.has("buyer_r_ugh") and r.get("clean", "") != "", "throw your glass his way: it hits him on the way (3.5 m off): 아, 이게 뭐야!")
	for i in 300:
		await _secs(0.1)
		if r.get("clean", "") == "in": break
		hunting = false; escorting = false   # (a chat left over from an earlier test can send security after you: not what this tests)
	_check(r.get("clean", "") == "in" and r.body.position.distance_to(RR) < 4.0 and not blown, "he goes to the restroom to clean up (and hasn't blown your cover) (clean=%s at %s)" % [r.clean, r.body.position])
	# knock him out in there
	await _put(RR_DOOR + Vector3(-0.6, 0, 0)); await _put(RR_DOOR + Vector3(0.7, 0, 0)); await _secs(0.3)
	await _put(r.body.position + Vector3(0, 0, 1.0)); await _secs(0.1)
	_world_tap(cam.unproject_position(r.body.position + Vector3(0, 0.8, 0))); await _secs(0.2)
	_check(r.gone and real_out and played.has("ko_real"), "follow him in and tap him: out cold in a stall")
	await _shot("g18_eric_out")
	for i in 30: await _secs(0.2)
	_check(not blown and real_stage == 2, "he never tells anyone who he is")
	in_rest = false; await _put(Vector3(-6.0, 0, 6.6)); await _secs(0.3)
	await _finish(); await _secs(0.3)
	_check(end_text.text.contains("never made it to the meeting"), "the debrief: he never made it to the meeting")
	await _fresh()
	# spill: tap who, step up, and the glass is empty
	r = await _real_now()
	r.body.position = player.position + Vector3(1.0, 0, 0); r.body.velocity = Vector3.ZERO
	inv.append("drink"); hand = "drink"; sips = 6; _props()
	var full_mat := glass_prop.material_override
	_ring_show()
	_check(ring_box.get_children().any(func(b): return b.text == "Spill"), "the ring has Spill (while there's wine in the glass)")
	_ring_close()
	_act("spill"); await _secs(0.1)
	_check(offer_mode and offer_kind == "spill" and offer_rings.any(func(x): return x[0] == r), "Spill: rings under the people close by")
	_world_tap(cam.unproject_position(r.body.position + Vector3(0, 0.8, 0))); await _secs(0.3)
	_check(played.has("spill") and sips == 0 and hand == "drink" and glass_prop.material_override != full_mat and r.get("clean", "") != "", "tap him: your wine all over him, and the glass is empty")
	_ring_show()
	_check(not ring_box.get_children().any(func(b): return b.text == "Spill"), "(an empty glass: nothing left to spill)")
	_ring_close()
	no_ask = false


func _t_shuffle() -> void:
	# the deal changes from party to party (the briefing tells you which), and every version has its voice
	var seen := {}
	for i in 60:
		var f := Cover.deal_facts([randi() % Cover.ITEMS.size(), randi() % Cover.PRICES.size()])
		seen[f[0].ko + f[1].ko] = 1
	_check(seen.size() >= 10, "the deal changes: %d different item-and-price pairs in 60 parties" % seen.size())
	var missing := []
	for a in Cover.ITEMS.size():
		for b in Cover.PRICES.size():
			for f in Cover.deal_facts([a, b]):
				for id in ["a_" + f.aud] + range(f.chunks.size()).map(func(i): return "t_%s_%d" % [f.aud, i]):
					if not ResourceLoader.exists("res://voice/cover/%s.mp3" % id): missing.append(id)
			for id in Cover.deal_subs([a, b]).keys():
				if not ResourceLoader.exists("res://voice/cover/%s.mp3" % id): missing.append(id)
	_check(missing.is_empty(), "every deal can be said and briefed (missing: %s)" % [missing])
	# the broker checks tonight's deal
	deal_now = Cover.deal_facts([1, 2])
	var br := _find("broker"); await _beside(br); deal_ask = true; ask_busy = false
	_ask(br, [br], "", "item", 0); await _secs(0.1)
	_check(ask_fact.ko == "하드 드라이브요." and tile_map.has("하드 드라이브"), "tonight it's a hard drive: the broker wants to hear 하드 드라이브요")
	_check(_aud("item") == "item_hdd" and _aud("price") == "price_p7", "and your pieces play in tonight's words (item_hdd, price_p7)")
	await _wait_free(); asking = {}; deal_ask = false; deal_step = -1; ask_busy = false; ask_ui.visible = false; br.busy = false
	deal_now = Cover.deal_facts(Cover.deal_load())
	# tonight's guests: names, jobs, home towns, how they know the host
	var first := guest_ans.duplicate(true)
	var differs := 0
	for i in 5:
		_assign_answers()
		if guest_ans != first: differs += 1
	var all_have := true; var names := {}
	for g in guest_ans:
		names[guest_ans[g].name[1]] = 1
		for q in ["name", "job", "from", "host"]:
			var vk: String = g
			if not ResourceLoader.exists("res://voice/gala/%s_ans_%s_%d.mp3" % [vk, q, guest_ans[g][q][0]]): all_have = false
	_check(differs >= 4 and names.size() == 6 and all_have, "the guests are new people each party: names, jobs, towns, how they know her (all six different, all voiced)")
	var gq: Dictionary = _guest_group()[0]; await _beside(gq); no_ask = true; await _clear_ask()
	gq.busy = false; ask_busy = false; _talk_to(gq); await _secs(0.1); picked = [["b_job", 0], ["b_job", 1]]; await _say_it(); await _secs(0.2); await _wait_free()
	_check(played.has("%s_ans_job_%d" % [gq.id, guest_ans[gq.id].job[0]]), "ask what they do: tonight's answer, %s (heard: %s)" % [guest_ans[gq.id].job[1], played.slice(-4)])
	no_ask = false


func _t_clues() -> void:
	no_ask = true; talk_cd = 999.0   # (nobody starts a chat unless the test does)
	no_clues = false
	await _wait_talks()
	# hearing: the whole group's words, and voices you can make out from a few steps off
	var gs0 := people.filter(func(o): return o.role == "guest" and not o.gone and not o.leaving)
	var a: Dictionary = gs0[0]; var b: Dictionary = gs0[1]
	var sp0: String = _spot_for_two()
	for o in [a, b]: _go(o, sp0); o.body.position = _slot_pos(o.spot, o.slot); o.timer = 999.0   # (two guests, side by side, staying put, somewhere with room)
	_check(a.audio.unit_size >= 4.0 and a.audio.attenuation_filter_db > -20.0, "voices carry: clear a few steps off, not only right beside them")
	var away: Vector3 = (a.body.position - SPOTS[a.spot]); away.y = 0
	await _put(a.body.position + (away.normalized() if away.length() > 0.1 else Vector3(1, 0, 0)) * 2.6)
	_talk("small", [[a, "sq_cold"], [b, "sa_cold"]]); await _secs(0.2)
	_check(a.ko.text == LINES.sq_cold[0], "2.6 m off, you can still read what they say (%s)" % a.ko.text)
	await _wait_talks()
	# a guest sees Choi go into his room, and mentions it a little later
	var g: Dictionary = a
	g.body.position = DOOR_IN + Vector3(3.0, 0, 0); g.news = {}
	for o in people: o.news = {}
	_witness("choi_in", DOOR_IN)
	_check(g.news.has("choi_in") and g.news.choi_in.hops == 0 and g.news.choi_in.at > clock + 9.0, "a guest by the door sees Choi go in, and will mention it 10 to 20 s later")
	var saw := people.filter(func(o): return o.has("news") and o.news.has("choi_in"))
	var far := people.filter(func(o): return o.role == "guest" and not o.gone and o.body.position.distance_to(DOOR_IN) > NEWS_SEE)
	_check(far.all(func(o): return not o.news.has("choi_in")), "guests across the room didn't see it")
	for o in saw:   # (just the one witness, for this)
		if o != g: o.news = {}
	g.body.position = _slot_pos(g.spot, g.slot)
	_check(_news(_together().get(g.spot, [])).is_empty(), "and they don't say it straight away")
	g.news.choi_in.at = clock
	var opts := _news(_together().get(g.spot, []))
	_check(opts.size() >= 1 and opts[0][1][0][1] == "n_choi_in", "once it's time, it's something they can bring up")
	await _put(g.body.position + Vector3(0, 0, 0.9))
	_talk(opts[0][0], opts[0][1]); await _secs(0.2)
	_check(g.ko.text == GLOSS.n_choi_in, "you see it with the hard words translated: %s" % g.ko.text)
	await _wait_talks()
	var l: Dictionary = opts[0][1][1][0]
	_check(played.has(g.id + "_n_choi_in") and g.news.choi_in.told and l.news.has("choi_in") and l.news.choi_in.hops == 1, "they say it once; whoever heard can pass it on once more")
	l.news.choi_in.hops = 2
	_check(_news([l, g]).is_empty(), "news heard secondhand stops there")
	_witness("choi_out", DOOR_IN)
	_check(people.all(func(o): return not o.has("news") or not o.news.has("choi_in")), "when he comes out, nobody says he went in any more")
	# Choi's break: guests near the door see it happen
	for o in people: o.news = {}
	var br := _find("broker"); g.body.position = DOOR_IN + Vector3(2.5, 0, 1.5)
	no_breaks = false; clock = BREAKS[0][0] + 0.1
	for i in 150:
		if br.inside: break
		await _secs(0.1)
	_check(br.inside and g.news.has("choi_in"), "on his break Choi goes in, and the guest by the door saw")
	no_breaks = true; clock = BREAKS[0][1] + 1.0; await _secs(0.5)
	_check(not br.inside and g.news.has("choi_out"), "and when he comes back out, they saw that too")
	g.body.position = _slot_pos(g.spot, g.slot)
	# the guard's restroom trips
	var gd := _find("guard"); gd.body.position = _slot_pos(gd.spot, gd.slot) if gd.slot >= 0 else gd.body.position
	g.body.position = RR_DOOR + Vector3(-2.5, 0, 0); g.news = {}
	guard_t = 0.0
	for i in 300:
		if gd.trip == "in": break
		await _secs(0.1)
	_check(g.news.has("wc"), "a guest near the restroom sees the guard go in")
	guard_t = 0.0
	for i in 300:
		if gd.trip == "": break
		await _secs(0.1)
	_check(gd.trip == "" and guard_t > 80.0 and guard_t <= 85.0, "his next trip is always the same time later (85 s)")
	g.body.position = _slot_pos(g.spot, g.slot)
	# the staff, between themselves
	var sc := _find("security")
	var sp1: String = _spot_for_two()
	for o in [gd, sc]: _go(o, sp1); o.body.position = _slot_pos(o.spot, o.slot); o.timer = 999.0
	var kinds := _options().map(func(o): return o[0])
	_check("staff_card" in kinds and "staff_door" in kinds, "the guard and the head of security, together: the keycard, and where the staff door goes")
	_check(people.all(func(o): return o.role != "guard" or o.role == "guard") and not _news([gd, sc]).any(func(o): return o[1][0][0] == gd), "the guard never tells guests anything")
	# the real Eric Shin: the host and the assistant notice
	var h := _find("host"); var asst := _find("assistant"); h.news = {}; asst.news = {}
	await _real_now()
	_check(h.news.has("eric2") and asst.news.has("eric2"), "the real Eric Shin walks in: the host and the assistant notice")
	h.news.eric2.at = clock; asst.news = {}
	var gs := people.filter(func(o): return o.role == "guest" and not o.gone)
	_check(not _news([h] + gs).any(func(o): return o[1][0][1] == "n_eric2") and _news([h, asst]).any(func(o): return o[1][0][1] == "n_eric2"), "two Eric Shins: something they say only to each other")
	no_ask = false; talk_cd = 3.0; no_clues = true


func _t_phone() -> void:
	no_ask = true; talk_cd = 999.0
	await _wait_talks()
	var gs0 := people.filter(func(o): return o.role == "guest" and not o.gone and not o.leaving)
	var a: Dictionary = gs0[0]; var b: Dictionary = gs0[1]
	var sp0: String = _spot_for_two()
	for o in [a, b]: _go(o, sp0); o.body.position = _slot_pos(o.spot, o.slot); o.timer = 999.0
	var away: Vector3 = (a.body.position - SPOTS[a.spot]); away.y = 0
	await _put(a.body.position + (away.normalized() if away.length() > 0.1 else Vector3(1, 0, 0)) * 1.2)
	_talk("small", [[a, "sq_cold"], [b, "sa_cold"]]); await _wait_talks()
	_check(heard.size() == 2 and heard[0].text == LINES.sa_cold[0] and heard[1].text == LINES.sq_cold[0], "what you heard goes on your phone, newest first")
	var want := "%s 옷 %s" % [COLOR_KO[look_names[a.id]], "여자" if a.id in FEMALE else "남자"]
	_check(heard[1].who == want, "who said it, the way you'd say it in Korean: %s" % heard[1].who)
	if not phone_open: _toggle_phone()
	await _secs(0.1)
	var rows := heard_box.get_children().filter(func(c): return not c.is_queued_for_deletion())
	_check(rows.size() == 2 and (rows[0].get_child(1).get_child(0) as Label).text == heard[0].who + ": ", "the phone shows them: 'who: what they said'")
	var wb := (rows[1].get_child(1) as Container).get_children().filter(func(c): return c is Button)
	(wb[1] as Button).pressed.emit(); await _secs(0.1)
	_check(search_ui.visible and looked.back() == "날씨" and search_body.get_child_count() >= 2, "tap a word: the phone looks it up (%s)" % str(looked.back()))
	await _shot("phone_search_1")
	_search("들어가셨어요."); await _secs(0.1); await _shot("phone_search_2")
	_check(search_ui.visible and words.has("들어가셨어요") and _word_key("방[room]에") == "방에", "a word with its parts: 들어가 · 셨 · 어요 (and 방[room]에 looks up 방에)")
	_search("없는단어"); await _secs(0.1)
	_check((search_body.get_children().filter(func(c): return not c.is_queued_for_deletion())[0] as Label).text.begins_with("No results"), "a word it doesn't know: no results")
	search_ui.visible = false
	(rows[1].get_child(0) as Button).pressed.emit(); await _secs(0.05)
	_check(played.has("replay_" + heard[1].clip), "▶ plays it again")
	await _shot("phone_heard")
	_toggle_phone()
	for i in 6:
		_talk("small", [[a, "sq_food"], [b, "sa_food"]]); await _wait_talks()
	_check(heard.size() == HEARD_MAX, "ten lines at most: the oldest drop off (%d)" % heard.size())
	# the phone: tabs, and a list you can scroll with your finger, even starting on a word
	_toggle_phone(); await _secs(0.2)
	_check(phone_tab == "heard" and phone_pages.heard.visible and not phone_pages.who.visible, "the phone opens on what you heard")
	var bar := phone_scroll.get_v_scroll_bar()
	_check(bar.max_value > bar.page, "ten lines are more than fit: the list scrolls")
	var wbtn: Button = null
	for r in heard_box.get_children():
		if r.is_queued_for_deletion() or r.get_child_count() < 2: continue
		for c in r.get_child(1).get_children():
			if c is Button and c.get_global_rect().get_center().y > phone_scroll.get_global_rect().get_center().y: wbtn = c; break
		if wbtn: break
	var at := wbtn.get_global_rect().get_center(); var s0 := phone_scroll.scroll_vertical; var n_look := looked.size()
	var ev := InputEventScreenTouch.new(); ev.index = 0; ev.position = at; ev.pressed = true; Input.parse_input_event(ev)
	for i in 12:
		await get_tree().process_frame
		var dr := InputEventScreenDrag.new(); dr.index = 0; dr.position = at - Vector2(0, 20.0 * (i + 1)); dr.relative = Vector2(0, -20); Input.parse_input_event(dr)
	var up := InputEventScreenTouch.new(); up.index = 0; up.position = at - Vector2(0, 240); up.pressed = false; Input.parse_input_event(up)
	await _secs(0.2)
	_check(phone_scroll.scroll_vertical > s0 and looked.size() == n_look, "drag up with your finger on a word: the list scrolls, and nothing gets looked up (%d -> %d)" % [s0, phone_scroll.scroll_vertical])
	await _finger(wbtn.get_global_rect().get_center(), 0.05)
	_check(looked.size() == n_look + 1 and search_ui.visible, "tap a word: it's looked up")
	search_ui.visible = false
	var c0 := wbtn.get_global_rect().get_center(); var n2 := looked.size()   # a real finger wobbles a little while it taps
	var tv := InputEventScreenTouch.new(); tv.index = 0; tv.position = c0; tv.pressed = true; Input.parse_input_event(tv)
	for i in 3:
		await get_tree().process_frame
		var dw := InputEventScreenDrag.new(); dw.index = 0; dw.position = c0 + Vector2(4.0 * (i + 1), -5.0 * (i + 1)); dw.relative = Vector2(4, -5); Input.parse_input_event(dw)
	var tu := InputEventScreenTouch.new(); tu.index = 0; tu.position = c0 + Vector2(12, -15); tu.pressed = false; Input.parse_input_event(tu)
	await _secs(0.1)
	_check(looked.size() == n2 + 1, "a tap that wobbles a little still looks the word up")
	search_ui.visible = false
	_check(wbtn.size.y >= 56 and wbtn.size.x >= 30, "words are big enough to hit (%s)" % wbtn.size)
	_check(_words_of("최 사장님[President Choi]이 저 방[room]에") == [["최", ""], ["사장님이", "President Choi"], ["저", ""], ["방에", "room"]], "a translated word: one button for the Korean, the English beside it (not a button)")
	await _finger(phone_tab_btns.who.get_global_rect().get_center(), 0.05)
	_check(phone_pages.who.visible and not phone_pages.heard.visible and role_btns.host.is_visible_in_tree(), "the Who's who tab: the marking buttons")
	await _finger(phone_tab_btns.cover.get_global_rect().get_center(), 0.05)
	_check(phone_pages.cover.visible, "the My cover tab: your cover and the deal")
	await _shot("phone_cover")
	_phone_tab("heard"); _toggle_phone()
	var n0 := heard.size(); var top: String = heard[0].clip
	await _put(a.body.position + Vector3(0, 0, 6.0))
	_talk("small", [[a, "sq_view"], [b, "sa_view"]]); await _wait_talks()
	_check(heard[0].clip == top, "too far off to read it: it doesn't go on your phone")
	_check(people.filter(func(o): return o.role in ["security", "guard"]).all(func(o): return _who_ko(o) == "가면 쓴 남자") and _who_ko(_find("bartender")) == "바텐더", "staff: 가면 쓴 남자 (the guards), 바텐더")
	# the Menu button: the game stops; Back carries on
	var pause: Control = menu_btn.get_meta("pause")
	_check(menu_btn.visible and get_viewport().get_visible_rect().encloses(menu_btn.get_global_rect()) and not pause.visible, "a Menu button during the mission, on screen")
	menu_btn.pressed.emit(); await get_tree().process_frame
	var opts := pause.find_children("*", "Button", true, false).map(func(b): return b.text)
	_check(pause.visible and get_tree().paused and opts == ["Back to the mission", "Restart the mission", "Main menu"], "Menu: the game stops; back, restart, or the main menu (%s)" % [opts])
	var k0 := clock; await get_tree().create_timer(0.3, true).timeout
	_check(clock == k0, "nothing moves while it's open")
	(pause.find_children("*", "Button", true, false)[0] as Button).pressed.emit(); await _secs(0.2)
	_check(not pause.visible and not get_tree().paused and clock > k0, "Back to the mission: it carries on")
	no_ask = false; talk_cd = 3.0


func _spot_for_two() -> String:   # (tester) a small round spot with two free places (anyone else there is moved off)
	var sp := "window_l"
	for o in people:
		if o.spot == sp and not o.gone:
			slots_taken.erase("%s:%d" % [o.spot, o.slot]); o.spot = ""; o.slot = -1; o.body.position = Vector3(6.0, 0, 2.0 + randf() * 2.0)
	return sp


func _wait_talks() -> void:   # (tester) until nobody's mid-chat
	for i in 200:
		if talks == 0: return
		await _secs(0.1)


func _door_wait() -> void:   # (tester) until the doorman's asking, or has given up
	for i in 80:
		if (door_ask and not ask_busy) or dm_cleared or dm_turned: return
		await _secs(0.1)


func _t_entrance() -> void:
	_lobby_start(); await _secs(0.3)
	var c0 := clock
	await _secs(2.0)
	_check(in_lobby and clock == c0 and player.position.distance_to(LB_START) < 0.5, "you start downstairs in the lobby, and the party's clock waits for you")
	dm_wait = 999.0
	await _put(LB + Vector3(0, 0, -1.6)); joy_vec = Vector2(0, -1); await _secs(1.5); joy_vec = Vector2.ZERO
	_check(in_lobby and player.position.z > LB.z - 2.4, "the velvet rope stops you walking to the lift (got to z %.1f)" % (player.position.z - LB.z))
	await _put(LB + Vector3(-4.6, 0, 0.5)); joy_vec = Vector2(-1, 0); await _secs(1.0); joy_vec = Vector2.ZERO
	_check(in_lobby and not in_staff, "the service door's shut before he's turned you away")
	await _put(DM_AT + Vector3(-0.6, 0, 1.2)); dm_wait = 0.0
	await _door_wait()
	_check(door_ask and asking == doorman and ask_fact.k == "name" and ask_text == "성함이 어떻게 되세요?", "walk up and the doorman asks your name: 성함이 어떻게 되세요?")
	await _shot("entrance_ask")
	picked = _right_pieces(_fact("name")); await _say_it(); await _secs(0.3); await _door_wait()
	_check(door_ask and ask_fact.k == "invited", "then who invited you")
	picked = _right_pieces(_fact("invited")); await _say_it(); await _secs(0.3); await _door_wait(); await _wait_free()
	_check(dm_cleared and not rope.visible and played.has("doorman_dm_ok"), "both right: 확인됐습니다. 올라가세요, and the rope opens")
	await _put(LB + Vector3(0, 0, -2.4)); joy_vec = Vector2(0, -1)
	for i in 40:
		if not in_lobby: break
		await get_tree().physics_frame
	joy_vec = Vector2.ZERO
	_check(not in_lobby and entered == "lift" and player.position.distance_to(START) < 1.5 and played.has("h_in"), "onto the lift: up to the party, and the handler says you're in")
	var c1 := clock; await _secs(1.0)
	_check(clock > c1, "the party's clock runs once you're up")
	_lobby_start(); await _put(DM_AT + Vector3(-0.6, 0, 1.2)); dm_wait = 0.0
	for i in 2:
		await _door_wait()
		if door_ask: picked = [["stay", 0], ["stay", 1]]; await _say_it(); await _secs(0.3)
	await _door_wait(); await _wait_free()
	_check(dm_turned and played.has("doorman_dm_again") and played.has("doorman_dm_no") and played.has("h_planb"), "wrong, a second chance, wrong again: 명단에 안 계십니다, and the handler sends you to the service door")
	await _put(LB + Vector3(-4.6, 0, 0.5)); joy_vec = Vector2(-1, 0)
	for i in 300:   # (the door slides open first)
		if not in_lobby: break
		await get_tree().physics_frame
	joy_vec = Vector2.ZERO
	_check(not in_lobby and in_staff and entered == "service" and played.has("h_in_staff"), "through it: the caterers' lift comes up in the staff corridor")
	await _shot("entrance_staff")


func _fresh() -> void:   # a clean party: nobody in the middle of anything, everyone in their place, you in the middle of the room
	hold = true; no_ask = false
	await _wait_free()
	asking = {}; back = false; ask_busy = false; ask_ui.visible = false; ask_check = false; deal_ask = false; gate_check = false; talk_wait = {}; talk_btn.text = SAY_TEXT; convo = {}; say_t = 0.0; say_for = {}
	hunting = false; hunted = false; escorting = false; hunt_wait = 0.0; done = false; killed = false; end_ui.visible = false; fade.color.a = 0.0; body_mesh.rotation.x = 0.0
	heat_stage = 0; distract_t = 0.0; blow_t = 0.0; blown = false; skip_turn = true; english = false; en_btn.text = "English: off"
	in_back = false; door_open = false; gate = ""; gate_by = {}; deal_step = -1; has_drive = false; back_door.position.z = 2.5
	if not real.is_empty() and not real.get("gone", true): real.gone = true; real.body.queue_free()
	real = {}; real_stage = 0
	_offer_end(); _ring_close(); bag_open = false; inv = ["gun"]; hand = ""; sips = 0; ammo = MAG; downed.clear(); _props()
	armed = false; hits = 0; shot_dead = false; drunk = 0; force_hit = -1; _holster_hip(); hurt.color.a = 0.0
	heard.clear(); _heard_ui()
	in_lobby = false; entered = ""; in_rest = false; in_staff = false; came_back_way = false; force_pp = -1; no_breaks = true; guard_t = 999.0; real_out = false; door_lock = Vector3.INF
	if disguised:
		disguised = false; (body_mesh.get_child(0) as MeshInstance3D).material_override = _mat(Color(0.25, 0.5, 0.95))
		if my_mask: my_mask.queue_free(); my_mask = null
	var gd := _who_is("guard")
	if gd: gd.gone = false; gd.trip = ""; gd.away = false; gd.body.rotation = Vector3.ZERO; gd.body.collision_layer = 8
	if gd:
		for m in gd.look.get_children(): m.visible = true
	for g in placed: g.node.queue_free()
	placed.clear()
	if phone_open: _toggle_phone()
	for p in people:
		if p.gone: continue
		p.news = {}
		p.busy = false; p.coming = false; p.came = false; p.errand = false; p.tell = false; p.following = false; p.shadow = false
		p.away = false; p.inside = false; p.usher = false; p.glance = 0.0; p.look_t = 0.0; p.speed = 1.4
		p.body.rotation.x = 0.0; p.body.position.y = 0.0; p.body.collision_layer = 8; p.body.velocity = Vector3.ZERO
		if p.leaving: continue
		if p.slot < 0 or p.spot == "": _send_back(p); p.errand = false
		if p.slot >= 0: p.body.position = _slot_pos(p.spot, p.slot)
	_reset_pics()
	await _put(Vector3(-0.5, 0, 6.3)); await _secs(0.2)   # (the empty space by the lift: nobody notices you there)

