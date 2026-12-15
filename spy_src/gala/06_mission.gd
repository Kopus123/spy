# ---------------------------------------------------------------- the mission: getting to the broker, the back room, the real buyer

func _appt(who: Dictionary) -> void:   # "최 사장님하고 약속 있어요": only two people at the party can take you to him
	var c := convo
	if gate != "" or has_drive: await _line(who, "x_cool"); _close(c); return
	match who.role:
		"assistant":   # it's her job: she checks who you are
			if who.pic.doubt >= 2: await _line(who, "appt_no"); _close(c); return
			_back_end(); who.busy = true
			gate_by = who; gate_check = true
			_ask(who, [who], "", "name")
		"host":   # she threw this party for the deal: she'll take you, if she likes you
			if Talk.likes(who.pic) and who.pic.doubt == 0: await _line(who, "appt_go"); _close(c); _open_gate(who)
			else: await _line(who, "appt_meh"); _close(c)
		"broker", "security", "guard": await _line(who, "appt_asst"); _close(c)   # (the guards know who he is, but it isn't their job)
		_: await _line(who, "appt_huh"); _doubt(who, 1); _close(c)   # a guest: no idea what you're on about


func _gate_result(how: String) -> void:   # the assistant heard your name
	var a: Dictionary = gate_by
	gate_check = false; asking = {}; ask_ui.visible = false; ask_busy = true
	if how == "good":
		await _line(a, "appt_wait"); ask_busy = false; _open_gate(a); return
	_doubt(a, 1); await _line(a, "appt_no")
	a.busy = false; ask_busy = false; gate_by = {}


func _open_gate(p: Dictionary) -> void:   # they fetch the broker: he goes into the back room, and they show you the door
	gate = p.role; gate_by = p; p.usher = true; p.busy = true; p.said_in = false
	if p.slot >= 0: slots_taken.erase("%s:%d" % [p.spot, p.slot]); p.slot = -1
	var br := _find("broker")
	if br.is_empty(): return
	if asking == br: _ask_end("cut")
	br.away = true; br.busy = true; br.following = false
	if br.slot >= 0: slots_taken.erase("%s:%d" % [br.spot, br.slot]); br.slot = -1


func _gate_tick(dt: float) -> void:   # the broker walks to the door and through it; they wait by the door for you
	_broker_tick(dt)
	if gate == "" or done: return
	var u: Dictionary = gate_by
	if u and u.usher and not u.gone:
		var at: Vector3 = DOOR_IN + Vector3(0.7, 0, 1.2)
		var to: Vector3 = at - u.body.position; to.y = 0
		if to.length() > 0.4: u.goto = at; u.speed = 1.8; u.coming = true; _walk(u, dt); u.coming = false
		else:
			u.body.velocity = Vector3.ZERO
			var m: Vector3 = player.position - u.body.position; m.y = 0
			if m.length() > 0.1: u.body.rotation.y = lerp_angle(u.body.rotation.y, atan2(-m.x, -m.z), 1.0 - exp(-5.0 * dt))
		if door_open and not u.said_in and not in_back and player.position.distance_to(u.body.position) < 3.5: u.said_in = true; _line(u, "appt_in")


func _guard_tick(dt: float) -> void:   # now and then the guard goes to the restroom for a bit
	var gd := _find("guard")
	if gd.is_empty() or done: return
	guard_t -= dt
	match gd.get("trip", ""):
		"":
			if guard_t <= 0.0 and not gd.busy and not gd.coming and not gd.tell and not gd.errand:
				gd.trip = "going"; gd.away = true; gd.busy = true
				if gd.slot >= 0: slots_taken.erase("%s:%d" % [gd.spot, gd.slot]); gd.slot = -1
		"going":
			var g: Vector3 = RR_DOOR - gd.body.position; g.y = 0
			if g.length() > 0.6: gd.goto = RR_DOOR; gd.speed = 1.6; gd.coming = true; _walk(gd, dt); gd.coming = false
			else: gd.trip = "walk_in"; _witness("wc", RR_DOOR); gd.body.position = RR + Vector3(-2.6, 0, 0); _plg("%s goes into the restroom." % _desc(gd))
		"walk_in":   # through the door and over to the sink
			var sink := RR + Vector3(1.0, 0, -1.9); var g2: Vector3 = sink - gd.body.position; g2.y = 0
			if g2.length() > 0.4: gd.goto = sink; gd.speed = 1.4; gd.coming = true; _walk(gd, dt); gd.coming = false
			else: gd.trip = "in"; gd.body.velocity = Vector3.ZERO; gd.body.rotation.y = 0.0; guard_t = 15.0
		"in":
			if guard_t <= 0.0: gd.trip = "walk_out"   # done: back to the door
		"walk_out":
			var dr := RR + Vector3(-2.6, 0, 0); var g3: Vector3 = dr - gd.body.position; g3.y = 0
			if g3.length() > 0.4: gd.goto = dr; gd.speed = 1.4; gd.coming = true; _walk(gd, dt); gd.coming = false
			else: gd.trip = ""; gd.away = false; gd.busy = false; gd.body.position = RR_DOOR; _send_back(gd); guard_t = 85.0   # (always the same: timings never change)


func _knock_out(gd: Dictionary) -> void:   # in a stall, out cold: his jacket and mask are yours, and nobody knows you now
	gd.gone = true; gd.trip = "out"
	var b: CharacterBody3D = gd.body
	b.collision_layer = 0; b.position = RR + Vector3(2.2, 0.3, 1.3); b.rotation = Vector3(-PI / 2, -PI / 2, 0)
	for m in gd.look.get_children():   # (his mask goes with you)
		if m is MeshInstance3D and m.mesh is BoxMesh and (m.mesh as BoxMesh).size.x == 0.5: m.visible = false
	disguised = true
	var c: Color = get_meta("looks")["guard"]
	(body_mesh.get_child(0) as MeshInstance3D).material_override = _mat(c)
	my_mask = _mask_mesh(); body_mesh.add_child(my_mask)
	_reset_pics()   # everyone: a guard they've never looked at twice
	heat_stage = 0; hunting = false
	var sec := _find("security")
	if sec and sec.shadow: sec.shadow = false; _send_back(sec)
	played.append("knockout"); sub.text = "You drag him into a stall. His jacket and mask are yours."; sub_t = 3.0
	_plg("You knock the guard out in a stall and put on his jacket and mask. Nobody will know you now.")


func _off_floor() -> bool:   # in one of the side rooms, out of the party's sight
	return in_back or in_rest or in_staff or in_lobby


func _on_break() -> bool:
	if no_breaks: return false
	for b in BREAKS:
		if clock >= b[0] and clock < b[1]: return true
	return false


func _broker_tick(dt: float) -> void:   # Choi goes to his room: for your meeting, or at his set times; and comes back out after a break
	if done: return
	var br := _find("broker")
	if br.is_empty(): return
	if gate == "" and not br.away and _on_break() and not br.busy:   # time for his break
		br.away = true; br.busy = true; br.following = false
		if br.slot >= 0: slots_taken.erase("%s:%d" % [br.spot, br.slot]); br.slot = -1
		_plg("%s heads for his back room." % _desc(br))
	if br.away and not br.inside:
		var g: Vector3 = DOOR_IN - br.body.position; g.y = 0
		if g.length() > 0.6: br.goto = DOOR_IN; br.speed = 1.8; br.coming = true; _walk(br, dt); br.coming = false
		else:
			br.inside = true; br.body.velocity = Vector3.ZERO; br.body.position = BR_SEAT; br.body.rotation.y = PI
			_witness("choi_in", DOOR_IN)
			if gate != "": door_open = true; create_tween().tween_property(back_door, "position:z", back_door.position.z + 1.25, 0.6)
			if in_back and came_back_way: _back_way_check()   # you're already in there: he walks in on you
	elif br.inside and gate == "" and not _on_break() and not (in_back and deal_step >= 0):   # break's over: back out to the party
		br.inside = false; br.away = false; br.busy = false; br.body.position = DOOR_IN + Vector3(0.8, 0, 0); _send_back(br)
		_witness("choi_out", DOOR_IN)


func _doors() -> void:   # walk into the door: from one room to the other
	if done or killed or escorting or not asking.is_empty() or back: return
	var p := player.position
	if door_lock != Vector3.INF:
		if p.distance_to(door_lock) < 1.3: return   # (just came through: no bouncing straight back)
		door_lock = Vector3.INF
	if not _off_floor():
		if door_open and p.x < -9.15 and absf(p.z - 2.5) < 0.9: _through(true)
		elif p.x > 9.15 and absf(p.z - 4.6) < 0.9: _go_room("rest")
		elif p.x < -9.15 and absf(p.z + 4.5) < 0.9:
			if "card" in inv: _go_room("staff")
			elif sub_t <= 0.0: sub.text = "Locked: a card reader"; sub_t = 1.5
	elif in_back:
		if p.x > BR.x + 4.6 and absf(p.z - BR.z) < 1.1: _through(false)
		elif p.x > BR.x + 4.6 and absf(p.z - BR.z + 2.5) < 0.9: _go_room("staff", true)
	elif in_lobby: _lobby_doors()
	elif in_rest and p.x < RR.x - 3.1 and absf(p.z - RR.z) < 1.0: _go_room("party", false, RR_DOOR)
	elif in_staff:
		if p.x > ST.x + 6.5: _go_room("party", false, ST_DOOR)
		elif p.x < ST.x - 6.5: _go_room("back")


func _go_room(r: String, from_back := false, at := Vector3.ZERO) -> void:   # the restroom, the staff corridor, and the back room's back door
	in_back = r == "back"; in_rest = r == "rest"; in_staff = r == "staff"
	fade.color.a = 1.0; player.velocity = Vector3.ZERO
	match r:
		"rest": player.position = RR + Vector3(-2.1, 0, 0); body_mesh.rotation.y = -PI / 2   # walking on in, toward the stalls
		"staff": player.position = ST + (Vector3(-5.6, 0, 0) if from_back else Vector3(5.6, 0, 0)); body_mesh.rotation.y = -PI / 2 if from_back else PI / 2
		"back":
			player.position = BR + Vector3(3.8, 0, -2.5); body_mesh.rotation.y = PI / 2; came_back_way = true
		"party": player.position = at; body_mesh.rotation.y = PI / 2 if at.x > 0.0 else -PI / 2   # facing into the room
	cam.position = player.position + CAM_OFF; door_lock = player.position
	create_tween().tween_property(fade, "color:a", 0.0, 0.45)
	_plg("You go through the door, into %s." % {"rest": "the restroom", "staff": "the staff corridor", "back": "Choi's room, by the back door", "party": "the party"}[r])
	if r != "party":
		for q in people:   # nobody comes along
			if q.following: _end_follow(q)
	if r == "back": _back_way_check()


func _back_way_check() -> void:   # in through the back: he shoots a stranger; a guard, he lets be
	var br := _find("broker")
	if br.is_empty() or not br.inside or killed or done or disguised: return
	ask_busy = true
	await _line(br, "deal_bad")
	_killed(br)


func _through(going_in: bool) -> void:
	in_back = going_in; in_rest = false; in_staff = false; came_back_way = false
	fade.color.a = 1.0
	player.velocity = Vector3.ZERO
	player.position = BR_ENTRY if going_in else DOOR_IN + Vector3(0.8, 0, 0)
	body_mesh.rotation.y = PI / 2 if going_in else -PI / 2
	cam.position = player.position + CAM_OFF; door_lock = player.position
	create_tween().tween_property(fade, "color:a", 0.0, 0.45)
	_plg("You go through the door, into %s" % ("the back room. The party's out of sight behind you." if going_in else "the party again."))
	if going_in:
		for p in people:   # nobody comes in after you
			if p.following: _end_follow(p)
		var u: Dictionary = gate_by
		if u and u.usher: u.usher = false; u.busy = false; _send_back(u)
		if blown and not has_drive: blow_t = 8.0


func _real_tick(dt: float) -> void:   # the real Eric Shin is coming: warned, then he's here, then he tells them who he is
	if done or killed: return
	if not no_real:
		if real_stage == 0 and clock >= REAL_WARN: real_stage = 1; _handler("h_real1")
		elif real_stage == 1 and clock >= REAL_AT: _real_arrive()
	if real_stage == 2: _real_walk(dt)
	if blow_t > 0.0:
		blow_t -= dt
		if blow_t <= 0.0: _broker_learns()


func _real_arrive() -> void:
	real_stage = 2
	real = _spawn("buyer", Color(0.45, 0.7, 1.0), true)
	real.role = "buyer"; real.usher = true; real.busy = true
	if real.slot >= 0: slots_taken.erase("%s:%d" % [real.spot, real.slot]); real.slot = -1
	for r in ["host", "assistant"]:   # they see him come in
		var w := _find(r)
		if w and not no_clues: _learn(w, "eric2", 0, randf_range(10.0, 20.0))
	_handler("h_real2"); _plg("Someone steps out of the lift: a man in light blue. The real Eric Shin.")


func _real_target() -> Dictionary:   # he asks for Choi's assistant, or failing her, the host
	for r in ["assistant", "host"]:
		var t := _find(r)
		if t and not t.away: return t
	return {}


func _splash(r: Dictionary) -> void:   # wine all over him: "아, 이게 뭐야!", and off to the restroom to clean up
	if r.gone or r.get("clean", "") != "": return
	r.clean = "go"; played.append("eric_splashed")
	_line(r, "r_ugh")
	_plg("The real Eric Shin, dripping wine, heads for the restroom.")


func _real_clean(dt: float) -> void:   # to the restroom, a minute at the sink, back out; then on with his evening
	var target := Vector3.ZERO
	match real.clean:
		"go": target = RR_DOOR
		"walk_in": target = RR + Vector3(-0.2, 0, -1.9)
		"walk_out": target = RR + Vector3(-2.6, 0, 0)
		"in":
			real.clean_t -= dt
			if real.clean_t <= 0.0: real.clean = "walk_out"
			return
	var g: Vector3 = target - real.body.position; g.y = 0
	if g.length() > 0.5: real.goto = target; real.speed = 1.8; real.coming = true; _walk(real, dt); real.coming = false; return
	match real.clean:
		"go": real.clean = "walk_in"; real.body.position = RR + Vector3(-2.6, 0, 0)
		"walk_in": real.clean = "in"; real.clean_t = 60.0; real.body.velocity = Vector3.ZERO; real.body.rotation.y = 0.0
		"walk_out": real.clean = ""; real.body.position = RR_DOOR


func _knock_out_real() -> void:   # out cold in the other stall: he never makes it to the meeting
	real.gone = true; real_out = true; real.clean = "out"
	var b: CharacterBody3D = real.body
	b.collision_layer = 0; b.position = RR + Vector3(2.2, 0.3, 2.6); b.rotation = Vector3(-PI / 2, -PI / 2, 0)
	played.append("ko_real"); sub.text = "Into the other stall: the real Eric Shin won't be meeting anyone tonight."; sub_t = 3.0
	_plg("You knock the real Eric Shin out in a stall.")


func _real_walk(dt: float) -> void:
	if real.gone: return
	if real.get("clean", "") != "": _real_clean(dt); return
	var t := _real_target()
	if t.is_empty() or real.gone: return
	var g: Vector3 = t.body.position - real.body.position; g.y = 0
	if g.length() > 1.4:
		real.goto = t.body.position; real.speed = 1.8; real.coming = true; _walk(real, dt); real.coming = false
	elif not t.busy or t.usher:
		real_stage = 3; _real_reveal(t)


func _real_reveal(t: Dictionary) -> void:   # "I'm Eric Shin, I have an appointment" — "...Eric Shin's already here"
	if t.usher: t.usher = false
	if asking == t: _ask_end("cut")
	await _talk("real", [[real, "b_self"], [t, "real_huh"]])
	blown = true; _handler("h_blown")
	for o in people:   # she knows, and so does anyone close enough to hear (not that they'd know you, in a guard's mask)
		if disguised: break
		if o.gone or not (o.id in ASKERS): continue
		if o == t or o.body.position.distance_to(t.body.position) < 5.0: _doubt(o, 3); o.glance = 4.0
	if in_back and not has_drive: blow_t = 8.0   # someone goes in to tell him
	real.busy = false


func _broker_learns() -> void:   # a knock, a word in his ear: he knows you're not the buyer
	var br := _find("broker")
	if br.is_empty() or not in_back or has_drive or killed or done: return
	if asking == br: asking = {}; ask_ui.visible = false; deal_ask = false
	ask_busy = true
	_plg("Someone slips into the back room and whispers to the broker.")
	await _line(br, "deal_bad")
	_killed(br)


func _deal_tick() -> void:   # step up to him and he starts: what you're after, the price, did you bring it
	if not in_back or came_back_way or deal_step != -1 or done or killed: return
	var br := _find("broker")
	if br and br.inside and player.position.distance_to(br.body.position) < 2.8:
		deal_step = 0; _deal()


func _deal() -> void:
	var br := _find("broker")
	ask_busy = true
	var d: Vector3 = player.position - br.body.position; br.body.rotation.y = atan2(-d.x, -d.z)
	await _line(br, "deal_hi")
	ask_busy = false
	_deal_ask()


func _deal_ask() -> void:
	var br := _find("broker")
	if br.is_empty() or done: return
	deal_ask = true
	_ask(br, [br], "", deal_now[deal_step].k, 0)


func _deal_answer(how: String) -> void:   # right, and he moves on; wrong, and you know too much to leave
	var br: Dictionary = asking
	asking = {}; ask_ui.visible = false; deal_ask = false; ask_busy = true
	if how == "good":
		deal_step += 1
		if deal_step < deal_now.size(): ask_busy = false; _deal_ask(); return
		await _line(br, "deal_ok")
		has_drive = true; inv.append("drive"); hand = "drive"; _props(); ask_busy = false; br.busy = true
		_handler("h_got"); _plg("He slides a USB drive across the table. You have the drive.")
		return
	await _line(br, "deal_bad")
	_killed(br)


func _killed(br: Dictionary) -> void:   # he shoots you, and your body goes in the corner
	killed = true
	var d: Vector3 = player.position - br.body.position; br.body.rotation.y = atan2(-d.x, -d.z)
	var snd := AudioStreamPlayer3D.new(); snd.stream = _shot_sound(); snd.position = br.body.position + Vector3(0, 1, 0); add_child(snd); snd.play()
	played.append("killed"); _plg("He pulls a gun and shoots you.")
	create_tween().tween_property(body_mesh, "rotation:x", -PI / 2, 0.3)
	await get_tree().create_timer(0.9).timeout
	var tw := create_tween(); tw.tween_property(fade, "color:a", 1.0, 0.5); await tw.finished
	player.position = BR + Vector3(-4.4, 0, 3.4); cam.position = player.position + CAM_OFF   # in the corner, behind the armchair
	create_tween().tween_property(fade, "color:a", 0.0, 0.8)
	await get_tree().create_timer(1.2).timeout
	_finish()
