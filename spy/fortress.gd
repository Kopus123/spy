extends Node3D
## Mission 2 (the user's idea): building Hwaseong Fortress. THIS IS A 3D TEST ONLY, in grey-box shapes: a stretch of
## stone wall with its brick parapet, a gate with a wooden pavilion and a tiled roof, a corner tower, scaffolding, a stone
## pile, and workers carrying stone so the unfinished wall goes up block by block while you watch. You (the architect and
## official, in a blue robe and black hat) walk where you tap. Drag to look around, pinch (or the + / − buttons) to zoom.
## No Korean or rules yet: it's here to see whether 3D feels right on the phone.

const BLOCK := Vector3(1.6, 0.8, 1.4)     # one stone in the unfinished wall
const GAP_COLS := 8                       # the unfinished stretch: this many stones long…
const GAP_ROWS := 5                       # …and this many high when it's done
const WALL_H := 4.0
var test := false
var cam: Camera3D
var yaw := 0.6
var pitch := -0.55
var dist := 26.0
var player: Node3D
var target := Vector3.ZERO
var workers: Array = []                   # {node, state: to_pile/to_wall, carry: Node3D}
var laid := 0                             # stones in the unfinished stretch so far
var gap_origin := Vector3.ZERO
var stone_pile: Node3D
var pressed := false
var press_at := Vector2.ZERO
var dragging := false
var touches := {}
var pinch_from := 0.0
var mats := {}
var hud_l: Label


func _ready() -> void:
	test = "--fortresstest" in OS.get_cmdline_user_args()
	_materials()
	_world()
	_build_fortress()
	_build_site()
	_build_people()
	_build_hud()
	_place_camera()
	if test: _run_test()


func _mat(k: String, col: Color, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = rough; mats[k] = m; return m


func _materials() -> void:
	_mat("ground", Color(0.42, 0.46, 0.3)); _mat("dirt", Color(0.52, 0.42, 0.3))
	_mat("stone", Color(0.72, 0.7, 0.66)); _mat("stone_new", Color(0.82, 0.8, 0.74)); _mat("brick", Color(0.42, 0.42, 0.44))
	_mat("wood", Color(0.45, 0.28, 0.16)); _mat("red", Color(0.62, 0.17, 0.12)); _mat("green", Color(0.2, 0.45, 0.36))
	_mat("roof", Color(0.2, 0.21, 0.23)); _mat("cloth", Color(0.86, 0.82, 0.72)); _mat("skin", Color(0.86, 0.68, 0.52))
	_mat("hat", Color(0.08, 0.08, 0.09)); _mat("robe", Color(0.2, 0.32, 0.6)); _mat("pole", Color(0.6, 0.45, 0.28))
	_mat("rag", Color(0.74, 0.68, 0.56)); _mat("rag_seam", Color(0.5, 0.44, 0.34)); _mat("lacquer", Color(0.05, 0.05, 0.07), 0.25); _mat("gold", Color(0.85, 0.66, 0.28), 0.4); _mat("cord", Color(0.62, 0.14, 0.12))


func _box(parent: Node3D, size: Vector3, at: Vector3, mat: String, rot := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = size; mi.mesh = b; mi.material_override = mats[mat]
	mi.position = at; mi.rotation.y = rot; parent.add_child(mi); return mi


func _world() -> void:
	var env := WorldEnvironment.new(); var e := Environment.new()
	var sky := Sky.new(); var sm := ProceduralSkyMaterial.new(); sm.sky_top_color = Color(0.38, 0.55, 0.8); sm.sky_horizon_color = Color(0.78, 0.82, 0.86)
	sm.ground_horizon_color = Color(0.6, 0.6, 0.55); sky.sky_material = sm; e.sky = sky; e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.ambient_light_energy = 0.8; e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e; add_child(env)
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-50, -35, 0); sun.light_energy = 1.2; sun.shadow_enabled = true; add_child(sun)
	var g := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(160, 160); g.mesh = pm; g.material_override = mats.ground; add_child(g)
	var d := MeshInstance3D.new(); var dm := PlaneMesh.new(); dm.size = Vector2(34, 22); d.mesh = dm; d.material_override = mats.dirt; d.position = Vector3(4, 0.01, 8); add_child(d)


func _wall(from: Vector3, to: Vector3) -> void:   # a finished stretch: stone wall, brick parapet with gaps (여장)
	var mid := (from + to) / 2.0; var len := from.distance_to(to); var ang := atan2(to.x - from.x, to.z - from.z) - PI / 2
	var w := Node3D.new(); w.position = mid; w.rotation.y = ang; add_child(w)
	_box(w, Vector3(len, WALL_H, 3.0), Vector3(0, WALL_H / 2, 0), "stone")
	var n := int(len / 1.4)
	for k in n:   # merlons along the outer edge
		_box(w, Vector3(1.0, 1.1, 0.5), Vector3(-len / 2 + 0.7 + k * len / n, WALL_H + 0.55, -1.25), "brick")
	_box(w, Vector3(len, 0.25, 3.2), Vector3(0, WALL_H, 0), "brick")


func _build_fortress() -> void:
	# the gate: a stone base with an arched opening, a two-storey wooden pavilion, tiled roofs
	var gate := Node3D.new(); gate.position = Vector3(0, 0, 0); add_child(gate)
	_box(gate, Vector3(4.5, 6.0, 7.0), Vector3(-4.75, 3.0, 0), "stone"); _box(gate, Vector3(4.5, 6.0, 7.0), Vector3(4.75, 3.0, 0), "stone")
	_box(gate, Vector3(5.0, 1.6, 7.0), Vector3(0, 5.2, 0), "stone")
	for k in 4:   # the arch: stepped in from both sides at the top of the opening
		var w := 0.7 - k * 0.15
		for s in [-1, 1]: _box(gate, Vector3(w, 0.4, 7.0), Vector3(s * (2.5 - w / 2), 4.6 - 0.0 + k * 0.4 - 0.6, 0), "stone")
	_box(gate, Vector3(14.6, 0.4, 7.6), Vector3(0, 6.2, 0), "brick")
	for x in [-5.5, -2.0, 2.0, 5.5]:
		for z in [-2.6, 2.6]: _box(gate, Vector3(0.45, 3.0, 0.45), Vector3(x, 7.9, z), "red")
	_box(gate, Vector3(12.6, 0.5, 6.4), Vector3(0, 9.5, 0), "green")
	_roof(gate, Vector3(0, 10.9, 0), Vector3(15.5, 2.4, 8.4))
	for x in [-3.0, 3.0]:
		for z in [-1.6, 1.6]: _box(gate, Vector3(0.4, 2.2, 0.4), Vector3(x, 13.0, z), "red")
	_roof(gate, Vector3(0, 15.2, 0), Vector3(10.0, 2.2, 5.6))
	# finished wall to the left, the corner tower, and the stretch to the right that's still going up
	_wall(Vector3(-7, 0, 0), Vector3(-26, 0, -8))
	var tower := Node3D.new(); tower.position = Vector3(-29, 0, -9.5); add_child(tower)
	_box(tower, Vector3(6, 7.5, 6), Vector3(0, 3.75, 0), "stone"); _box(tower, Vector3(6.4, 0.4, 6.4), Vector3(0, 7.5, 0), "brick")
	for x in [-2.2, 2.2]:
		for z in [-2.2, 2.2]: _box(tower, Vector3(0.35, 2.2, 0.35), Vector3(x, 8.7, z), "red")
	_roof(tower, Vector3(0, 10.5, 0), Vector3(7.4, 2.4, 7.4))
	_wall(Vector3(7, 0, 0), Vector3(15, 0, 3))
	gap_origin = Vector3(15.2, 0, 3.1)   # (the unfinished stretch carries on from here)


func _roof(parent: Node3D, at: Vector3, size: Vector3) -> void:   # a tiled roof: a low wide prism with eaves curling up at the corners
	var mi := MeshInstance3D.new(); var pr := PrismMesh.new(); pr.size = size; mi.mesh = pr; mi.material_override = mats.roof; mi.position = at; parent.add_child(mi)
	_box(parent, Vector3(size.x + 0.6, 0.18, size.z + 0.6), at - Vector3(0, size.y / 2 - 0.05, 0), "roof")
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			var tip := _box(parent, Vector3(1.0, 0.18, 0.4), at + Vector3(sx * (size.x / 2 + 0.2), -size.y / 2 + 0.25, sz * (size.z / 2 + 0.2)), "roof")
			tip.rotation = Vector3(0, PI / 4 * sx * sz, 0.35 * sx)


func _gap_block(i: int) -> Vector3:   # where stone i of the unfinished stretch goes (course by course, from the finished end)
	var dir := Vector3(0.94, 0, 0.34).normalized()
	var col := i % GAP_COLS; var row := i / GAP_COLS
	return gap_origin + dir * (BLOCK.x * (col + 0.5)) + Vector3(0, BLOCK.y * (row + 0.5), 0)


func _build_site() -> void:   # scaffolding along the unfinished stretch, the foundation laid, a pile of stone
	var dir := Vector3(0.94, 0, 0.34).normalized(); var ang := atan2(dir.x, dir.z) - PI / 2
	for k in GAP_COLS:   # the foundation course is down already
		_box(self, Vector3(BLOCK.x * 0.98, 0.2, 3.0), gap_origin + dir * (BLOCK.x * (k + 0.5)) + Vector3(0, 0.1, 0), "stone", ang)
	for k in 5:
		var p := gap_origin + dir * (k * 3.0) + Vector3(0, 0, 2.2)
		_box(self, Vector3(0.18, 5.0, 0.18), p + Vector3(0, 2.5, 0), "pole")
		if k < 4:
			_box(self, Vector3(3.0, 0.15, 0.6), p + dir * 1.5 + Vector3(0, 2.4, 0), "pole", ang)
	stone_pile = Node3D.new(); stone_pile.position = Vector3(10, 0, 16); add_child(stone_pile)
	for k in 14: _box(stone_pile, BLOCK * 0.95, Vector3((k % 4) * 1.7 - 2.5, 0.4 + (k / 8) * 0.8, ((k / 4) % 2) * 1.5), "stone_new", 0.1 * (k % 3))


func _person(col: String, hat: bool) -> Node3D:   # a figure: body, head, a hat, and a mask that says who they are (no faces, ever)
	var p := Node3D.new()
	var b := MeshInstance3D.new(); var cap := CapsuleMesh.new(); cap.radius = 0.38; cap.height = 1.5; b.mesh = cap; b.material_override = mats[col]; b.position = Vector3(0, 0.75, 0); p.add_child(b)
	var h := MeshInstance3D.new(); var sp := SphereMesh.new(); sp.radius = 0.24; sp.height = 0.48; h.mesh = sp; h.material_override = mats.skin; h.position = Vector3(0, 1.72, 0); p.add_child(h)
	if hat:   # a black gat: a wide brim and a crown
		_box(p, Vector3(0.9, 0.04, 0.9), Vector3(0, 1.9, 0), "hat")
		var c := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.16; cy.bottom_radius = 0.2; cy.height = 0.3; c.mesh = cy; c.material_override = mats.hat; c.position = Vector3(0, 2.06, 0); p.add_child(c)
	else: _box(p, Vector3(0.5, 0.08, 0.5), Vector3(0, 1.93, 0), "cloth")   # a headband
	_mask(p, "official" if hat else "worker")
	return p


func _mask(p: Node3D, role: String) -> void:   # masks mark rank: you can tell who someone is from across the site
	if role == "worker":   # a rag: a sheet of rough cloth hung from the headband over the face, seams sewn across
		_box(p, Vector3(0.5, 0.56, 0.05), Vector3(0, 1.66, 0.25), "rag")
		for s in [-1, 1]: _box(p, Vector3(0.05, 0.5, 0.36), Vector3(s * 0.25, 1.68, 0.08), "rag")   # (it wraps round the sides)
		for y in [1.56, 1.76]: _box(p, Vector3(0.5, 0.025, 0.06), Vector3(0, y, 0.255), "rag_seam")
	else:   # an official: smooth black lacquer, a gold rim, tied on with a red cord
		var rim := MeshInstance3D.new(); var rs := SphereMesh.new(); rs.radius = 0.25; rs.height = 0.5; rim.mesh = rs; rim.material_override = mats.gold
		rim.scale = Vector3(0.96, 1.12, 0.3); rim.position = Vector3(0, 1.7, 0.2); p.add_child(rim)
		var m := MeshInstance3D.new(); var ms := SphereMesh.new(); ms.radius = 0.25; ms.height = 0.5; m.mesh = ms; m.material_override = mats.lacquer
		m.scale = Vector3(0.88, 1.04, 0.3); m.position = Vector3(0, 1.7, 0.225); p.add_child(m)
		var cord := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.255; cy.bottom_radius = 0.255; cy.height = 0.035; cord.mesh = cy; cord.material_override = mats.cord
		cord.position = Vector3(0, 1.78, 0); p.add_child(cord)


func _build_people() -> void:
	player = _person("robe", true); player.position = Vector3(2, 0, 12); add_child(player); target = player.position
	for k in 6:
		var w := _person("cloth", false); w.position = stone_pile.position + Vector3(randf_range(-3, 3), 0, randf_range(-2, 2)); add_child(w)
		workers.append({"node": w, "state": "to_pile", "carry": null, "wait": randf() * 2.0})


func _build_hud() -> void:
	var cl := CanvasLayer.new(); add_child(cl)
	var t := Label.new(); t.text = "화성 · Hwaseong Fortress  ·  3D test"; t.position = Vector2(24, 16); t.add_theme_font_size_override("font_size", 26); t.add_theme_color_override("font_outline_color", Color(0, 0, 0)); t.add_theme_constant_override("outline_size", 6); cl.add_child(t)
	hud_l = Label.new(); hud_l.position = Vector2(24, 54); hud_l.add_theme_font_size_override("font_size", 20); hud_l.add_theme_color_override("font_outline_color", Color(0, 0, 0)); hud_l.add_theme_constant_override("outline_size", 5); cl.add_child(hud_l)
	var tip := Label.new(); tip.text = "Drag to look around  ·  tap the ground to walk  ·  pinch or + / − to zoom"; tip.position = Vector2(24, 670); tip.add_theme_font_size_override("font_size", 18)
	tip.add_theme_color_override("font_outline_color", Color(0, 0, 0)); tip.add_theme_constant_override("outline_size", 5); cl.add_child(tip)
	var menu := Button.new(); menu.text = "MENU"; menu.add_theme_font_size_override("font_size", 18); menu.position = Vector2(1164, 10); menu.size = Vector2(100, 40)
	menu.pressed.connect(func(): get_tree().change_scene_to_file("res://menu.tscn")); cl.add_child(menu)
	for k in 2:
		var z := Button.new(); z.text = ["+", "−"][k]; z.add_theme_font_size_override("font_size", 30); z.position = Vector2(1190, 560 + k * 74); z.size = Vector2(66, 66)
		z.pressed.connect(func(): dist = clampf(dist * (0.8 if k == 0 else 1.25), 8.0, 70.0); _place_camera()); cl.add_child(z)
	cam = Camera3D.new(); cam.fov = 55; add_child(cam)


func _place_camera() -> void:   # orbit round you
	if cam == null or player == null: return
	var focus := player.position + Vector3(0, 1.5, 0)
	var off := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.position = focus + off; cam.look_at(focus, Vector3.UP)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed: touches[e.index] = e.position
		else: touches.erase(e.index)
		if touches.size() == 2: pinch_from = touches.values()[0].distance_to(touches.values()[1])
	elif e is InputEventScreenDrag and touches.size() == 2:   # pinch: zoom
		touches[e.index] = e.position
		var d: float = touches.values()[0].distance_to(touches.values()[1])
		if pinch_from > 0.0: dist = clampf(dist * pinch_from / d, 8.0, 70.0); _place_camera()
		pinch_from = d
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: dist = clampf(dist * 0.9, 8.0, 70.0); _place_camera()
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: dist = clampf(dist * 1.1, 8.0, 70.0); _place_camera()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed: pressed = true; dragging = false; press_at = e.position
			else:
				if pressed and not dragging and touches.size() < 2: _tap(e.position)
				pressed = false
	elif e is InputEventMouseMotion and pressed and touches.size() < 2:   # one finger: look around
		if not dragging and e.position.distance_to(press_at) > 12.0: dragging = true
		if dragging:
			yaw -= e.relative.x * 0.006; pitch = clampf(pitch - e.relative.y * 0.004, -1.35, -0.12); _place_camera()


func _tap(at: Vector2) -> void:   # walk where you tapped on the ground
	var from := cam.project_ray_origin(at); var dir := cam.project_ray_normal(at)
	if absf(dir.y) < 0.001: return
	var t := -from.y / dir.y
	if t > 0: target = from + dir * t; target.y = 0


func _process(dt: float) -> void:
	var to := target - player.position; to.y = 0
	if to.length() > 0.15:
		var step := minf(to.length(), 6.0 * dt)
		player.position += to.normalized() * step; player.rotation.y = atan2(to.x, to.z)
		player.position.y = absf(sin(Time.get_ticks_msec() * 0.012)) * 0.08
		_place_camera()
	for w in workers: _work(w, dt)
	hud_l.text = "The east wall: %d of %d stones" % [laid, GAP_COLS * GAP_ROWS]


func _work(w: Dictionary, dt: float) -> void:   # fetch a stone from the pile, carry it to the wall, set it, go back
	var n: Node3D = w.node
	if w.wait > 0.0: w.wait -= dt; return
	var goal: Vector3 = stone_pile.position + Vector3(0, 0, -2.0) if w.state == "to_pile" else _gap_block(mini(laid, GAP_COLS * GAP_ROWS - 1)) * Vector3(1, 0, 1) + Vector3(0, 0, 2.6)
	var to := goal - n.position; to.y = 0
	if to.length() > 0.4:
		n.position += to.normalized() * minf(to.length(), (2.6 if w.carry else 3.4) * dt); n.rotation.y = atan2(to.x, to.z)
		n.position.y = absf(sin(Time.get_ticks_msec() * 0.01 + n.get_instance_id())) * 0.07
		return
	if w.state == "to_pile":   # pick one up: it rides on the shoulder
		var s := _box(n, BLOCK * 0.55, Vector3(0, 2.0, 0), "stone_new"); w.carry = s; w.state = "to_wall"; w.wait = 0.6
	else:
		if w.carry: n.remove_child(w.carry); w.carry.queue_free(); w.carry = null
		_lay(); w.state = "to_pile"; w.wait = 0.8


func _lay() -> void:   # one more stone goes into the wall
	if laid >= GAP_COLS * GAP_ROWS: return
	var dir := Vector3(0.94, 0, 0.34).normalized()
	_box(self, BLOCK * Vector3(0.97, 0.95, 1.0) + Vector3(0, 0, 1.6), _gap_block(laid) + Vector3(0, 0.2, 0), "stone_new", atan2(dir.x, dir.z) - PI / 2)
	laid += 1


# ---------------------------------------------------------------- tester (godot res://fortress.tscn -- --fortresstest)

var _fails := 0
func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: _fails += 1


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://").path_join("../build/spy"); DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(nm + ".png"))


func _run_test() -> void:
	get_window().position = Vector2i(-3000, 60)
	await get_tree().process_frame
	print("== fortress")
	_check(workers.size() == 6 and player != null and laid == 0, "a site: you, six workers, a gate, walls, a tower, the unfinished stretch")
	await _shot("fortress_start")
	var c0 := cam.global_position
	yaw += 1.2; _place_camera()
	_check(cam.global_position.distance_to(c0) > 5.0, "drag: the camera swings round you")
	await _shot("fortress_turned")
	var d0 := dist; dist *= 0.5; _place_camera()
	_check(dist < d0, "zoom in")
	yaw = 0.6; dist = 26.0; _place_camera()
	_tap(get_viewport().get_visible_rect().size * Vector2(0.5, 0.8))
	var p0 := player.position
	for k in 60: _process(1.0 / 30.0)
	_check(player.position.distance_to(p0) > 0.5, "tap the ground: you walk there")
	for k in 3000: _process(1.0 / 30.0)
	_check(laid > 6, "the workers carry stone over and the wall goes up (%d stones)" % laid)
	yaw = -0.3; pitch = -0.45; dist = 30.0; player.position = Vector3(14, 0, 12); _place_camera()
	await _shot("fortress_building")
	var masked := workers.all(func(w): return w.node.get_child_count() >= 8) and player.get_child_count() >= 7
	_check(masked, "everyone wears a mask that shows their rank: rags on the workers, black lacquer on you")
	pitch = -0.15; dist = 6.0; yaw = 0.3; player.position = Vector3(-6, 0, 24); player.rotation.y = 0.3; target = player.position
	var w0: Node3D = workers[0].node; w0.position = player.position + Vector3(1.4, 0, 0.4); w0.rotation.y = 0.3; workers[0].wait = 99.0
	_place_camera()
	await _shot("fortress_masks")
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
