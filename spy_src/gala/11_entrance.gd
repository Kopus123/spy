# ---------------------------------------------------------------- the entrance: the building's lobby, before the party

# You come in off the street. The doorman has the guest list: he asks your name, then who invited you. Get both right
# and the rope opens to the lift up. Two misses and you're not on the list: he turns you away, and the caterers'
# service door is your way in (its lift comes up in the staff corridor). The party's clock doesn't start until you're up.
const LB := Vector3(-50.0, 0, 60.0)        # the lobby (far off, like the other rooms)
const LB_START := Vector3(-50.0, 0, 64.0)  # just inside the street doors
const DM_AT := Vector3(-48.6, 0, 57.8)     # where the doorman stands, beside the rope
const DM_QS := ["name", "invited"]         # what he checks, in order
const DM_STRIKES := 2                      # wrong this many times and you're not on the list
var in_lobby := false
var doorman := {}
var dm_step := 0                           # which of his questions you're on
var dm_strikes := 0
var dm_cleared := false                    # he let you through: the rope's open
var dm_turned := false                     # he turned you away: the service door's open
var dm_wait := 0.0                         # a breath before he asks (again)
var door_ask := false                      # the doorman's waiting for your answer
var entered := ""                          # how you got up: "lift" or "service"
var rope: Node3D
var service_door: Node3D


func _lobby() -> void:   # marble, a gold lift behind a velvet rope, the doorman at his podium, a grey service door
	var c := LB; var w := 12.0; var d := 10.0
	var fl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(w, d); fl.mesh = pm; fl.material_override = _mat(Color(0.82, 0.8, 0.76)); fl.position = c; add_child(fl)
	var wc := Color(0.3, 0.28, 0.26)
	_box(c + Vector3(0, 0, -d / 2), Vector3(w, 1.6, 0.3), wc); _box(c + Vector3(w / 2, 0, 0), Vector3(0.3, 1.6, d), wc)
	_box(c + Vector3(-w / 2, 0, -2.8), Vector3(0.3, 1.6, 4.4), wc); _box(c + Vector3(-w / 2, 0, 3.3), Vector3(0.3, 1.6, 3.4), wc)   # a gap for the service door (z -0.6 to 1.6)
	_box(c + Vector3(-3.8, 0, d / 2), Vector3(4.4, 1.6, 0.3), wc); _box(c + Vector3(3.8, 0, d / 2), Vector3(4.4, 1.6, 0.3), wc)
	_box(c + Vector3(0, 0, d / 2 + 0.05), Vector3(3.0, 1.9, 0.2), Color(0.5, 0.65, 0.75), false)          # glass street doors behind you
	_box(c + Vector3(0, 0, d / 2 + 0.4), Vector3(3.2, 1.6, 0.3), Color(0.5, 0.65, 0.75))                  # (shut)
	var gold := Color(0.95, 0.75, 0.25)
	_box(c + Vector3(0, 0, 0.5), Vector3(3.0, 0.02, 7.0), Color(0.15, 0.12, 0.12), false)                 # a dark runner up the middle
	for x in [-1.52, 1.52]: _glow(c + Vector3(x, 0.02, 0.5), Vector3(0.06, 0.02, 7.0), gold)
	# the lift: gold doors at the back, behind a low partition and the rope
	_glow(c + Vector3(0, 0, -d / 2 + 0.2), Vector3(1.8, 1.9, 0.1), gold)
	_sign("LIFT · 엘리베이터 · 42F", 48, c + Vector3(0, 2.3, -d / 2 + 0.3), self)
	var lp := MeshInstance3D.new(); var lpm := BoxMesh.new(); lpm.size = Vector3(2.0, 0.03, 1.2); lp.mesh = lpm
	var lm := _mat(Color(0.95, 0.85, 0.45)); lm.emission_enabled = true; lm.emission = Color(0.95, 0.8, 0.35); lm.emission_energy_multiplier = 0.6
	lp.material_override = lm; lp.position = c + Vector3(0, 0.02, -3.9); add_child(lp)
	for x in [-3.9, 3.9]: _box(c + Vector3(x, 0, -2.6), Vector3(4.2, 0.9, 0.4), Color(0.2, 0.35, 0.25))   # planters either side of the rope
	for x in [-1.75, 1.75]: _box(c + Vector3(x, 0, -2.6), Vector3(0.14, 1.0, 0.14), gold)                 # the rope's posts
	rope = _box(c + Vector3(0, 0.75, -2.6), Vector3(3.4, 0.25, 0.3), Color(0.55, 0.05, 0.1))              # the velvet rope (solid: you can't pass)
	_box(c + Vector3(2.6, 0, -1.8), Vector3(1.0, 1.1, 0.6), Color(0.18, 0.12, 0.08))                       # his podium, the guest list on it
	_glow(c + Vector3(2.6, 1.1, -1.8), Vector3(0.5, 0.03, 0.35), Color(0.95, 0.95, 0.85))
	# the service door, left wall
	service_door = _box(c + Vector3(-w / 2 - 0.05, 0, 0.5), Vector3(0.2, 1.9, 2.2), Color(0.4, 0.4, 0.42))   # solid: shut till it's opened
	var ss := _sign("직원 출입구 · SERVICE", 34, c + Vector3(-w / 2 + 0.4, 2.3, 0.5), self); ss.modulate = Color(0.8, 0.85, 0.9)
	_box(ST + Vector3(0, 0, 1.4), Vector3(1.4, 1.9, 0.1), Color(0.5, 0.5, 0.52), false)                 # up in the staff corridor: the service lift's doors
	var sl := _sign("화물용 · SERVICE LIFT", 30, ST + Vector3(0, 2.1, 1.2), self); sl.modulate = Color(0.8, 0.85, 0.9)
	for x in [-4.5, 4.5]: _box(c + Vector3(x, 0, 3.6), Vector3(0.6, 1.2, 0.6), Color(0.2, 0.45, 0.25))   # plants by the doors
	var lt := OmniLight3D.new(); lt.position = c + Vector3(0, 3.0, 0); lt.light_color = Color(1.0, 0.9, 0.75); lt.light_energy = 1.8; lt.omni_range = 10.0; add_child(lt)
	# the doorman: black suit, the staff's mask
	var b := CharacterBody3D.new(); b.collision_layer = 8; b.collision_mask = 1; add_child(b)
	var s := CollisionShape3D.new(); var cap := CapsuleShape3D.new(); cap.radius = 0.28; cap.height = 1.5; s.shape = cap; s.position.y = 0.75; b.add_child(s)
	var look := _look(Color(0.08, 0.08, 0.1)); b.add_child(look); look.add_child(_mask_mesh())
	var au := AudioStreamPlayer3D.new(); au.position.y = 1.5; au.unit_size = 2.4; au.max_distance = 18.0; au.max_db = 2.0; b.add_child(au)
	var ko := _sign("", 40, Vector3(0, 2.4, 0), b)
	b.position = DM_AT; b.rotation.y = 0.0
	doorman = {"id": "doorman", "role": "doorman", "body": b, "look": look, "audio": au, "ko": ko, "busy": false, "gone": false, "glance": 0.0, "said": ""}


func _lobby_start() -> void:   # (every run, and the tester) you, just inside the street doors; nothing decided yet
	in_lobby = true; in_back = false; in_rest = false; in_staff = false
	dm_step = 0; dm_strikes = 0; dm_cleared = false; dm_turned = false; dm_wait = 1.5; door_ask = false; entered = ""
	rope.visible = true; (rope as StaticBody3D).collision_layer = 1
	service_door.position.z = LB.z + 0.5
	doorman.busy = false; doorman.said = ""; doorman.body.position = DM_AT; doorman.body.rotation.y = 0.0
	player.velocity = Vector3.ZERO; player.position = LB_START; body_mesh.rotation.y = 0.0   # facing in, toward the lift
	cam.position = player.position + CAM_OFF; door_lock = Vector3.INF
	_plg("You come in off the street into the lobby. The doorman stands by a velvet rope in front of the lift; there's a grey service door on the left.")


func _lobby_tick(dt: float) -> void:   # the doorman: he asks when you walk up, and turns to keep you in view
	var dm: Dictionary = doorman
	var d := player.position.distance_to(dm.body.position)
	dm.ko.text = _en(dm.said) if d < READ + 0.6 else ""
	if dm.busy or door_ask: return
	var m: Vector3 = player.position - dm.body.position; m.y = 0
	var face := atan2(-m.x, -m.z) if d < 5.0 and not dm_cleared else 0.0
	dm.body.rotation.y = lerp_angle(dm.body.rotation.y, face, 1.0 - exp(-5.0 * dt))
	if dm_cleared or done: return
	dm_wait -= dt
	if dm_wait > 0.0 or d >= 2.4 or not asking.is_empty(): return
	if dm_turned: _line(dm, "dm_sorry"); dm_wait = 6.0   # he won't look at the list again
	else: _door_question()


func _door_question() -> void:
	door_ask = true
	_ask(doorman, [doorman], "", DM_QS[dm_step], 0)


func _door_answer(how: String) -> void:   # right: on to the next, or up you go · wrong: once more, then you're not on the list
	var dm: Dictionary = doorman
	asking = {}; ask_ui.visible = false; ask_busy = true; door_ask = false
	if how == "walked": dm.busy = false; ask_busy = false; dm_wait = 1.0; return   # he waits for you to come back
	if how == "good":
		dm_step += 1
		if dm_step < DM_QS.size():
			dm.busy = false; ask_busy = false; dm_wait = 0.3; return
		await _line(dm, "dm_ok")
		dm_cleared = true; dm.busy = false; ask_busy = false; played.append("dm_cleared")
		rope.visible = false; (rope as StaticBody3D).collision_layer = 0
		_plg("The doorman unhooks the rope. The lift is yours.")
		return
	dm_strikes += 1
	if dm_strikes < DM_STRIKES:
		await _line(dm, "dm_again"); dm.busy = false; ask_busy = false; dm_wait = 0.2; return
	await _line(dm, "dm_no")
	dm_turned = true; dm.busy = false; ask_busy = false; played.append("dm_turned")
	create_tween().tween_property(service_door, "position:z", LB.z - 1.7, 0.6)   # (the caterers prop it open: it slides into the wall)
	_handler("h_planb")
	_plg("The doorman won't let you up. The service door on the left swings open.")


func _lobby_doors() -> void:   # the lift (once he's let you through), and the service door (once he's turned you away)
	var p := player.position
	if absf(p.x - LB.x) < 1.0 and p.z < LB.z - 3.4:
		if dm_cleared: _go_up("lift")
	elif p.x < LB.x - 5.4 and absf(p.z - LB.z - 0.5) < 1.0:
		if dm_turned: _go_up("service")
		elif sub_t <= 0.0: sub.text = "Locked: staff only"; sub_t = 1.5


func _go_up(how: String) -> void:   # up to the 42nd floor: the party's clock starts now
	in_lobby = false; entered = how
	fade.color.a = 1.0; player.velocity = Vector3.ZERO
	if how == "lift":
		player.position = START; body_mesh.rotation.y = 0.0
	else:   # the caterers' lift comes up in the staff corridor
		in_staff = true; player.position = ST + Vector3(0, 0, 0.6); body_mesh.rotation.y = -PI / 2
	cam.position = player.position + CAM_OFF; door_lock = player.position
	create_tween().tween_property(fade, "color:a", 0.0, 0.8)
	played.append("up_" + how)
	_plg("The lift goes up. " + ("You step out into the party." if how == "lift" else "You come out in a grey staff corridor: the party's through the door on the right, Choi's room through the brown one on the left."))
	_handler("h_in" if how == "lift" else "h_in_staff")
