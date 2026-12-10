extends "res://missions/fortress/site_land.gd"
## The site's life: you and the horse, the map and the work bar, the crew and their orders, earth, mud, the notes,
## saving. The land itself (and every variable) is in site_land.gd; the tests are in hwaseong_test.gd.

func _ready() -> void:
	test = "--hwaseongtest" in OS.get_cmdline_user_args() and not reloaded
	if test or reloaded: save_path = "user://hwaseong_test_save.json"
	if test and FileAccess.file_exists(save_path): DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))   # (each test starts clean)
	W = D.w; H = D.h; STEP = D.step
	var t0 := Time.get_ticks_msec()
	hts.resize(W * H)
	for i in W * H: hts[i] = float(D.heights[i]) / 10.0
	var sv: Dictionary = _read_save()   # (what you'd done last time: the ground first, so the land is built with it)
	for k in sv.get("changed", {}):
		changed[int(k)] = sv.changed[k]
		if sv.changed[k] in ["d", "p", "x"]: _sink(int(k))
	var t1 := Time.get_ticks_msec(); _sky()
	_land(); var t2 := Time.get_ticks_msec()
	_stream()
	_plants(); var t3 := Time.get_ticks_msec()
	_player()
	_hud()
	if test: print("  load: data %d ms, land %d ms, plants %d ms, all %d ms" % [t1 - t0, t2 - t1, t3 - t2, Time.get_ticks_msec() - t0])
	money = S.money; rice = S.rice
	_crew()
	_restore(sv)
	_place_camera()
	if test: call("_run_test")   # (the tests live in hwaseong_test.gd)


# ---------------------------------------------------------------- you (the official: black gat, lacquer mask; no faces)

func _player() -> void:
	player = Node3D.new(); add_child(player); rider = Node3D.new(); player.add_child(rider)
	var b := MeshInstance3D.new(); var cap := CapsuleMesh.new(); cap.radius = 0.38; cap.height = 1.5; b.mesh = cap; b.material_override = _mat("robe", Color(0.2, 0.32, 0.6)); b.position = Vector3(0, 0.75, 0); rider.add_child(b)
	_ball(rider, 0.24, Vector3(0, 1.72, 0), _mat("skin", Color(0.86, 0.68, 0.52)))
	var hat := _mat("hat", Color(0.08, 0.08, 0.09))
	var brim := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.9, 0.04, 0.9); brim.mesh = bm; brim.material_override = hat; brim.position = Vector3(0, 1.9, 0); rider.add_child(brim)
	var cr := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.16; cy.bottom_radius = 0.2; cy.height = 0.3; cr.mesh = cy; cr.material_override = hat; cr.position = Vector3(0, 2.06, 0); rider.add_child(cr)
	_ball(rider, 0.25, Vector3(0, 1.7, 0.2), _mat("gold", Color(0.85, 0.66, 0.28), 0.4), Vector3(0.96, 1.12, 0.3))
	_ball(rider, 0.25, Vector3(0, 1.7, 0.225), _mat("lacquer", Color(0.05, 0.05, 0.07), 0.25), Vector3(0.88, 1.04, 0.3))
	var start := Vector3(W * STEP * 0.55, 0, H * STEP * 0.5)   # just east of the stream, mid-site
	player.position = Vector3(start.x, height_at(start.x, start.z), start.z); target = player.position
	dot = MeshInstance3D.new(); var dm := CylinderMesh.new(); dm.top_radius = 0.35; dm.bottom_radius = 0.35; dm.height = 0.04; dot.mesh = dm
	var dmat := StandardMaterial3D.new(); dmat.albedo_color = Color(1, 0.85, 0.3); dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; dot.material_override = dmat
	dot.visible = false; add_child(dot)
	_horse()


func _horse() -> void:   # a bay horse with a red saddle (a plain block of a head: no face)
	horse = Node3D.new(); add_child(horse)
	var coat := _mat("horse", Color(0.42, 0.26, 0.15)); var dark := _mat("mane", Color(0.12, 0.08, 0.06)); var red := _mat("saddle", Color(0.62, 0.17, 0.12))
	_blk(horse, Vector3(0.62, 0.75, 1.8), Vector3(0, 1.25, 0), coat)
	var neck := _blk(horse, Vector3(0.36, 0.95, 0.42), Vector3(0, 1.75, 0.95), coat); neck.rotation.x = 0.55
	_blk(horse, Vector3(0.3, 0.36, 0.72), Vector3(0, 2.12, 1.35), coat)
	var mane := _blk(horse, Vector3(0.1, 0.8, 0.2), Vector3(0, 1.95, 0.78), dark); mane.rotation.x = 0.55
	var tail := _blk(horse, Vector3(0.12, 0.8, 0.14), Vector3(0, 1.15, -1.0), dark); tail.rotation.x = -0.35
	_blk(horse, Vector3(0.7, 0.12, 0.7), Vector3(0, 1.66, -0.05), red)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			var leg := Node3D.new(); leg.position = Vector3(sx * 0.2, 0.95, sz * 0.68); leg.name = "leg"; horse.add_child(leg)
			_blk(leg, Vector3(0.17, 0.95, 0.17), Vector3(0, -0.47, 0), coat)
	var at := player.position + Vector3(2.0, 0, 1.0)
	horse.position = Vector3(at.x, height_at(at.x, at.z), at.z)


func _blk(parent: Node3D, size: Vector3, at: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = size; mi.mesh = b; mi.material_override = m; mi.position = at; parent.add_child(mi); return mi


func _ride() -> void:   # 말 타기: get on (if he's far off, he comes to you first); 내리기: get off, he stays there
	if riding:
		riding = false; rider.position = Vector3.ZERO
		var off := player.global_transform.basis.x * 1.2
		player.position += off; target = player.position
	elif player.position.distance_to(horse.position) < 2.5: _mount()
	else: calling = true
	_ride_text()


func _mount() -> void:
	riding = true; calling = false
	player.position = Vector3(horse.position.x, player.position.y, horse.position.z); target = player.position; player.rotation.y = horse.rotation.y
	rider.position = Vector3(0, 1.3, 0)
	_ride_text()


func _ride_text() -> void:
	ride_b.text = "내리기\nget off" if riding else ("오는 중…\ncoming" if calling else "말 타기\nride")


func _ball(parent: Node3D, r: float, at: Vector3, m: Material, squash := Vector3.ONE) -> void:
	var mi := MeshInstance3D.new(); var s := SphereMesh.new(); s.radius = r; s.height = r * 2; mi.mesh = s; mi.material_override = m
	mi.position = at; mi.scale = squash; parent.add_child(mi)


# ---------------------------------------------------------------- the screen

func _sb(name: String, margin: int, pad := Vector4(14, 8, 14, 8)) -> StyleBoxTexture:
	var st := StyleBoxTexture.new(); st.texture = load("res://ui/" + name)
	st.texture_margin_left = margin; st.texture_margin_right = margin; st.texture_margin_top = margin; st.texture_margin_bottom = margin
	st.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT; st.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
	st.content_margin_left = pad.x; st.content_margin_top = pad.y; st.content_margin_right = pad.z; st.content_margin_bottom = pad.w
	return st


func _button(parent: Node, s: String, size: int, sz: Vector2) -> Button:   # the fortress's carved-wood buttons
	var b := Button.new(); b.text = s; b.add_theme_font_size_override("font_size", size); b.size = sz; b.custom_minimum_size = sz
	var name := "btn_%dx%d.png" % [int(sz.x), int(sz.y)]
	var st: StyleBox
	if ResourceLoader.exists("res://ui/" + name):
		var t := StyleBoxTexture.new(); t.texture = load("res://ui/" + name); st = t
	else: st = _sb("btn.png", 16)
	for k in ["normal", "hover", "pressed", "focus"]: b.add_theme_stylebox_override(k, st)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]: b.add_theme_color_override(k, Color(0.953, 0.89, 0.753))
	b.add_theme_color_override("font_outline_color", Color(0.1, 0.06, 0.03)); b.add_theme_constant_override("outline_size", 3); b.add_theme_font_override("font", F_SONG)
	parent.add_child(b); return b


func _hud() -> void:
	var layer := CanvasLayer.new(); add_child(layer)
	var cl := Control.new(); cl.set_anchors_preset(Control.PRESET_FULL_RECT); cl.mouse_filter = Control.MOUSE_FILTER_IGNORE; layer.add_child(cl)
	var th := Theme.new(); th.default_font = F_GOWUN; cl.theme = th
	var tag := PanelContainer.new(); tag.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(16, 6, 16, 6))); tag.position = Vector2(20, 14); tag.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(tag)
	ground_l = Label.new(); ground_l.add_theme_font_size_override("font_size", 26); ground_l.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); tag.add_child(ground_l)
	var title := PanelContainer.new(); title.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(16, 4, 16, 4))); title.position = Vector2(20, 70); title.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(title)
	var tl := Label.new(); tl.text = "화성 터 · the site at Suwon"; tl.add_theme_font_size_override("font_size", 18); tl.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); title.add_child(tl)
	menu_b = _button(cl, "MENU", 22, Vector2(116, 52)); menu_b.pressed.connect(func(): get_tree().change_scene_to_file("res://gui/menu.tscn"))
	map_b = _button(cl, "지도\nmap", 16, Vector2(116, 52)); map_b.pressed.connect(_toggle_map)
	ride_b = _button(cl, "말 타기\nride", 16, Vector2(116, 52)); ride_b.pressed.connect(_ride)
	log_b = _button(cl, "기록
log", 16, Vector2(116, 52)); log_b.pressed.connect(_show_log)   # the notes so far (at 20× they go by fast)
	log_pc = PanelContainer.new(); log_pc.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(18, 12, 18, 12))); log_pc.visible = false; log_pc.z_index = 30; cl.add_child(log_pc)
	log_l = Label.new(); log_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; log_l.custom_minimum_size.x = 560; log_l.add_theme_font_size_override("font_size", 17); log_l.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); log_pc.add_child(log_l)
	log_pc.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: log_pc.visible = false)
	speed_b = _button(cl, "1×", 22, Vector2(116, 52))   # (while developing: run the site 1×, 10× or 20× as fast)
	speed_b.pressed.connect(func():
		Engine.time_scale = {1.0: 10.0, 10.0: 20.0}.get(Engine.time_scale, 1.0); speed_b.text = "%d×" % int(Engine.time_scale))
	reset_b = _button(cl, "RESET", 20, Vector2(116, 52))   # (while developing: start the site over; tap twice)
	reset_b.pressed.connect(func():
		if reset_b.text == "RESET": reset_b.text = "SURE?\ntap again"; reset_b.add_theme_font_size_override("font_size", 16); get_tree().create_timer(6.0, true, false, true).timeout.connect(func(): if is_instance_valid(reset_b): reset_b.text = "RESET"; reset_b.add_theme_font_size_override("font_size", 20))
		else: reset_game())
	var rt := PanelContainer.new(); rt.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(16, 4, 16, 4))); rt.position = Vector2(20, 112); rt.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(rt)
	nt = PanelContainer.new(); nt.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(16, 4, 16, 4))); nt.position = Vector2(20, 154); nt.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(nt)
	next_l = Label.new(); next_l.add_theme_font_size_override("font_size", 19); next_l.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); nt.add_child(next_l)   # what to do next
	jobs_box = VBoxContainer.new(); jobs_box.position = Vector2(20, 198); jobs_box.add_theme_constant_override("separation", 4); jobs_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(jobs_box)
	toast_box = VBoxContainer.new(); toast_box.add_theme_constant_override("separation", 6); toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE; toast_box.z_index = 20; cl.add_child(toast_box)
	res_l = Label.new(); res_l.add_theme_font_size_override("font_size", 22); res_l.add_theme_color_override("font_color", Color(0.56, 0.16, 0.12)); res_l.add_theme_font_override("font", F_SONG); rt.add_child(res_l)
	_prep_bar(cl)
	plan = SitePlan.new(); add_child(plan); plan.setup(self, cl, bar)
	build = SiteBuild.new(); add_child(build); build.setup(self, plan)
	fps_l = Label.new(); fps_l.add_theme_font_size_override("font_size", 20); fps_l.add_theme_color_override("font_color", Color(1, 1, 1))   # (while developing: how fast it runs)
	fps_l.add_theme_color_override("font_outline_color", Color(0, 0, 0)); fps_l.add_theme_constant_override("outline_size", 5); fps_l.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(fps_l)
	box = TalkBox.new(); cl.add_child(box)
	cam = Camera3D.new(); cam.fov = 55; cam.far = 2000; add_child(cam)
	get_viewport().size_changed.connect(_layout); _layout()


func _show_log(keep := false) -> void:   # 기록: the notes so far, newest first; tap it (or 기록 again) to close
	if log_pc.visible and not keep: log_pc.visible = false; return
	var r := get_viewport().get_visible_rect().size
	var lines: Array = log_lines.map(func(x): return "• " + String(x[0])); lines.reverse()
	log_l.text = "기록 · notes so far (newest first)

" + ("
".join(lines) if not lines.is_empty() else "(nothing yet)")
	log_pc.visible = true; log_pc.reset_size(); log_pc.position = Vector2(r.x - 150 - 600, 14)


func _set_next(t: String) -> void:   # the next-step line: wrapped short of the buttons on the right; the work list and notes go under it
	var r := get_viewport().get_visible_rect().size; var maxw := r.x - 20 - 150 - 32
	if next_l.text != t:
		next_l.text = t
		var w := next_l.get_theme_font("font").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x
		next_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if w > maxw else TextServer.AUTOWRAP_OFF
		next_l.custom_minimum_size.x = maxw if w > maxw else 0.0
		nt.reset_size()
	var below := nt.position.y + nt.size.y + 8
	jobs_box.position.y = below; toast_box.position.y = below


func _layout() -> void:
	var r := get_viewport().get_visible_rect().size
	fps_l.position = Vector2(r.x - 250, 22)
	toast_box.position = Vector2(470, 198); toast_box.size.x = r.x - 470 - 150   # (under the next-step line, right of the work list, left of the buttons)
	toast_w = toast_box.size.x
	menu_b.position = Vector2(r.x - 130, 10); map_b.position = Vector2(r.x - 130, 72); ride_b.position = Vector2(r.x - 130, 134); reset_b.position = Vector2(r.x - 130, 196); speed_b.position = Vector2(r.x - 130, 258); log_b.position = Vector2(r.x - 130, 320)
	bar.position = Vector2(0, r.y - 120); bar.size = Vector2(r.x, 120)
	var x := maxf(124.0, (r.x - (TOOLS.size() * 124 - 4 + 14 + 150 + 16 + 220)) / 2.0)   # (right of the plan / work switch)
	for k in TOOLS: tool_bs[k].position = Vector2(x, 12); x += 124
	x += 10; cost_l.position = Vector2(x, 10); x += 150 + 16
	order_b.position = Vector2(x, 12)
	if plan != null: plan.layout(r, bar)


func _toggle_map() -> void:   # the whole site from above, and back; on the map you can mark ground to clear
	map_view = not map_view; map_b.text = "돌아가기\nback" if map_view else "지도\nmap"
	if map_view: map_h = _map_top(); map_at = Vector2(W, H) * STEP / 2
	for p in plant_mis: p[0].visibility_range_end = 0.0 if map_view else p[1]   # every tree shows on the map
	sun.shadow_enabled = not map_view
	paint_dirty = true
	if not map_view: tool = ""; _tool_marks()
	bar.visible = map_view and not plan.on
	_place_camera()
	plan.show_bar(map_view); plan.redraw()
	if map_view and not told.has("intro"): told.intro = true; box.say(S.intro, "", S.gloss, Callable())


func _place_camera() -> void:
	if cam == null or player == null: return
	($Env as WorldEnvironment).environment.fog_enabled = not map_view   # (no haze over the map)
	if map_view:   # straight down over map_at, map_h up; the map sits in the space above the tool bar
		var top := _map_top()
		map_h = clampf(map_h, 40.0, top)
		var half := (top - map_h) / top * Vector2(W, H) * STEP / 2   # (zoomed in, you can slide to the edges, not past them)
		var mid := Vector2(W, H) * STEP / 2
		map_at = Vector2(clampf(map_at.x, mid.x - half.x, mid.x + half.x), clampf(map_at.y, mid.y - half.y, mid.y + half.y))
		var down := 60.0 * _m_per_px()   # (half the bar's height: what's at map_at shows in the middle of the open space, not behind the bar)
		cam.position = Vector3(map_at.x, map_h, map_at.y + down + 0.01); cam.look_at(Vector3(map_at.x, 0, map_at.y + down), Vector3(0, 0, -1)); return
	var focus := player.position + Vector3(0, 1.5, 0)
	var off := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.position = focus + off
	cam.position.y = maxf(cam.position.y, height_at(cam.position.x, cam.position.z) + 1.0)   # never under the hill
	cam.look_at(focus, Vector3.UP)


func _map_top() -> float:   # zoomed all the way out: the whole site fits between the top of the screen and the bar
	var vp := get_viewport().get_visible_rect().size
	var mpp := maxf(H * STEP * 1.04 / (vp.y - 120.0), W * STEP * 1.04 / vp.x)
	return mpp * vp.y / (2.0 * tan(deg_to_rad(cam.fov / 2.0)))


func _m_per_px() -> float:   # on the map: how many metres one screen pixel covers
	return 2.0 * map_h * tan(deg_to_rad(cam.fov / 2.0)) / get_viewport().get_visible_rect().size.y


func _zoom(f: float, at := Vector2(-1, -1)) -> void:   # on the map, towards the point under your fingers (or the mouse), not the middle
	if map_view:
		var before: Variant = _flat(at) if at.x >= 0 else null
		map_h *= f; _place_camera()
		if before != null: map_at += (before as Vector2) - (_flat(at) as Vector2)
	else: dist = clampf(dist * f, 8.0, 140.0)
	_place_camera()
	if map_view and plan != null: plan._draw_handles()


func _input(e: InputEvent) -> void:   # fingers counted here, before any button sees them (a finger lifted off a button must still count as lifted)
	if e is InputEventScreenTouch:
		if e.pressed: touches[e.index] = e.position
		else: touches.erase(e.index)


func _unhandled_input(e: InputEvent) -> void:
	if map_view and plan.input(e): return
	if e is InputEventScreenTouch:
		if touches.size() == 2:
			pinch_from = touches.values()[0].distance_to(touches.values()[1]); pinch_mid = (touches.values()[0] + touches.values()[1]) / 2
			painting = false; pressed = false   # (two fingers: zoom and slide, never paint)
	elif e is InputEventScreenDrag and touches.size() == 2:
		touches[e.index] = e.position
		var d: float = touches.values()[0].distance_to(touches.values()[1]); var mid: Vector2 = (touches.values()[0] + touches.values()[1]) / 2
		if pinch_from > 0.0 and d > 0.0: _zoom(pinch_from / d, mid if map_view else Vector2(-1, -1))
		if map_view: map_at -= (mid - pinch_mid) * _m_per_px(); _place_camera()
		pinch_from = d; pinch_mid = mid
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: _zoom(0.9, e.position)
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: _zoom(1.1, e.position)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if box.visible: return
			if map_view and tool == "build" and touches.size() < 2:   # building: tap stretches of the plan to pick them
				if e.pressed: build.toggle_pick(e.position)
				return
			if map_view and tool != "" and touches.size() < 2:   # painting: press, drag, let go
				painting = e.pressed
				if e.pressed: _paint_at(e.position)
				return
			if e.pressed: pressed = true; dragging = false; press_at = e.position
			else:
				if pressed and not dragging and touches.size() < 2: _tap(e.position)
				pressed = false
	elif e is InputEventMouseMotion and painting and map_view and tool != "" and tool != "build" and touches.size() < 2:
		_paint_at(e.position)
	elif e is InputEventMouseMotion and pressed and touches.size() < 2:
		if not dragging and e.position.distance_to(press_at) > 12.0: dragging = true
		if not dragging: return
		if map_view: map_at -= e.relative * _m_per_px(); _place_camera()   # one finger on the map (no tool): slide it
		else: yaw -= e.relative.x * 0.006; pitch = clampf(pitch - e.relative.y * 0.004, -1.35, -0.08); _place_camera()


func _flat(at: Vector2) -> Vector2:   # the map point under a spot on the screen (the camera looks straight down)
	var from := cam.project_ray_origin(at); var dir := cam.project_ray_normal(at)
	var p := from + dir * (-from.y / minf(dir.y, -0.001))
	return Vector2(p.x, p.z)


func ground_hit(at: Vector2) -> Variant:   # where a point on the screen meets the land (marching down the ray), or null
	var from := cam.project_ray_origin(at); var dir := cam.project_ray_normal(at)
	var t := 0.0
	while t < 1500.0:
		var p := from + dir * t
		if p.x >= 0 and p.z >= 0 and p.x <= (W - 1) * STEP and p.z <= (H - 1) * STEP and p.y <= height_at(p.x, p.z):
			return Vector3(p.x, height_at(p.x, p.z), p.z)
		t += 0.5 if t < 80 else 2.0
	return null


func _tap(at: Vector2) -> void:   # walk there (from the map: go there and come back down)
	if map_view and plan.on: return   # (planning: a tap picks things, it doesn't take you anywhere)
	var g: Variant = ground_hit(at)
	if g == null: return
	target = g; dot.position = target + Vector3(0, 0.05, 0); dot.visible = true
	if map_view: player.position = target; _toggle_map()


func _process(dt: float) -> void:
	var to := target - player.position; to.y = 0
	var k := kind_at(player.position.x, player.position.z)
	if to.length() > 0.15:
		var step := minf(to.length(), (GALLOP if riding else WALK) * float(GROUND[k][2]) * dt)   # mud, brush and rock slow you down (the horse too)
		player.position += to.normalized() * step; player.rotation.y = atan2(to.x, to.z)
		if to.length() <= step + 0.15: dot.visible = false
		_place_camera()
	player.position.y = height_at(player.position.x, player.position.z)
	var moving := to.length() > 0.15
	if riding:   # he's under you
		horse.position = player.position; horse.rotation.y = player.rotation.y
	elif calling:   # he trots over
		var h := player.position - horse.position; h.y = 0
		if h.length() < 1.6: _mount()
		else:
			horse.position += h.normalized() * minf(h.length(), GALLOP * 0.8 * dt); horse.rotation.y = atan2(h.x, h.z)
			horse.position.y = height_at(horse.position.x, horse.position.z); moving = true
	if moving and (riding or calling): gait += dt * (14.0 if riding else 10.0)
	var swing := sin(gait) * 0.6 if moving and (riding or calling) else 0.0
	var n := 0
	for leg in horse.get_children():
		if leg.name.begins_with("leg"):
			leg.rotation.x = swing * (1 if n in [0, 3] else -1); n += 1
	rider.position.y = (1.3 + absf(sin(gait)) * 0.08) if riding else 0.0
	for w in workers: _work(w, dt)
	_teams(dt)
	build.tick(dt)
	_flood(dt)
	if water_dirty: water_dirty = false; _draw_flood()
	if mounds_dirty: mounds_dirty = false; _draw_mounds()
	if dirty_tex: ground_tex.update(ground_img); dirty_tex = false
	if paint_dirty: paint_dirty = false; _redraw_paint()
	for ck in dirty_chunks: _chunk(ck.x, ck.y)
	dirty_chunks.clear()
	fps_l.text = "FPS %d" % Engine.get_frames_per_second()
	_toasts_tick(dt)
	if flood_batch > 0:
		flood_note_t -= dt
		if flood_note_t <= 0 or floods.is_empty():
			flood_total += flood_batch; flood_batch = 0
			toast("⚠ Flooded: %d cells dug in mud without draining filled with water and caved in. Drain them (물 빼기), then dig again." % flood_total, true, "flood")
	jobs_t -= dt
	if jobs_t <= 0.0: jobs_t = 0.25; _jobs()
	next_t -= dt
	if next_t <= 0.0: next_t = 0.5; _set_next("다음 · next:  " + _next_step())
	save_t += dt
	if save_t > 5.0:   # every few seconds, if anything changed
		save_t = 0.0
		if dirty_save: save_game()
	var waiting := 0
	for p in piles: waiting += int(p.logs)
	for w in workers: waiting += int(w.get("logs", 0))
	res_l.text = "돈 %s냥 · 쌀 %s섬 · 목재 %d · 흙 %d" % [_n(money), _n(rice), timber, earth] + ("  (+%d to haul)" % (waiting * int(S.timber_per_pine)) if waiting > 0 else "")
	ground_l.text = "%s · %s" % [GROUND[k][0], GROUND[k][1]]


# ---------------------------------------------------------------- site prep (the user's design): paint on the map, order in Korean, the crew clears and digs

func _n(v: int) -> String:   # 870000 → 870,000
	var s := str(v); var out := ""
	while s.length() > 3: out = "," + s.substr(s.length() - 3) + out; s = s.substr(0, s.length() - 3)
	return s + out


func _prep_bar(cl: Control) -> void:   # on the map: cut, dig, erase, what it costs, give the order
	bar = Control.new(); bar.visible = false; bar.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(bar)
	var bg := Panel.new(); var st := StyleBoxTexture.new(); st.texture = load("res://ui/dlg_frame.jpg")
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]: st.set_texture_margin(side, 40)
	bg.add_theme_stylebox_override("panel", st); bg.set_anchors_preset(Control.PRESET_FULL_RECT); bar.add_child(bg)
	for k in TOOLS:
		var b := _button(bar, {"cut": "베기\ncut", "dig": "파기\ndig", "pack": "다지기\npack", "drain": "물 빼기\ndrain", "build": "쌓기\nbuild", "erase": "지우기\nerase"}[k], 21, Vector2(120, 96))
		b.pressed.connect(func(): tool = "" if tool == k else k; _tool_marks()); tool_bs[k] = b
	cost_l = Label.new(); cost_l.add_theme_font_size_override("font_size", 20); cost_l.add_theme_color_override("font_color", Color(0.96, 0.92, 0.82))
	cost_l.add_theme_color_override("font_outline_color", Color(0, 0, 0)); cost_l.add_theme_constant_override("outline_size", 4); bar.add_child(cost_l)
	order_b = _button(bar, "명령하기\ngive the order", 22, Vector2(220, 96)); order_b.pressed.connect(_order)
	var pm := PlaneMesh.new(); pm.size = Vector2(STEP, STEP)
	paint_mm = MultiMesh.new(); paint_mm.transform_format = MultiMesh.TRANSFORM_3D; paint_mm.use_colors = true; paint_mm.mesh = pm
	var mi := MultiMeshInstance3D.new(); mi.multimesh = paint_mm
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.vertex_color_use_as_albedo = true; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m; add_child(mi)
	_tool_marks()


func _tool_marks() -> void:   # the chosen tool lit; the cost of what's marked
	for k in tool_bs:
		var name := "btn_120x96%s.png" % ("_sel" if k == tool else "")
		var st: StyleBox
		if ResourceLoader.exists("res://ui/" + name): var t := StyleBoxTexture.new(); t.texture = load("res://ui/" + name); st = t
		else: st = _sb("btn_sel.png" if k == tool else "btn.png", 16)
		for s in ["normal", "hover", "pressed", "focus"]: tool_bs[k].add_theme_stylebox_override(s, st)
	_cost_text()


func _cost_text() -> void:
	var n := {"cut": 0, "dig": 0, "pack": 0, "drain": 0}
	for i in painted: n[painted[i]] += 1
	var lines: Array = []
	for k in ["cut", "dig", "pack", "drain"]:
		if n[k] > 0: lines.append("%s %d칸 · %s냥" % [{"cut": "베기", "dig": "파기", "pack": "다지기", "drain": "물 빼기"}[k], n[k], _n(_cost(k))])
	if build != null and build.has_picks(): lines.append("쌓기 %s\n%s냥" % [build.picks_text(), _n(build.picked_cost())])
	cost_l.text = "\n".join(lines) if not lines.is_empty() else "칠한 곳 없음\nnothing marked"
	cost_l.add_theme_font_size_override("font_size", 17)


func _cost(kind: String) -> int:   # wages for what's marked: trees cost more than brush; rock is slow to dig, mud quick
	var c: Dictionary = S.cost; var t := 0
	for i in painted:
		if painted[i] != kind: continue
		if kind == "cut": t += int(c.trees) if pine_at.has(i) else int(c.brush)
		elif kind == "pack": t += int(c.pack)
		elif kind == "drain": t += int(c.drain)
		else: t += int({"r": c.dig_rock, "m": c.dig_mud}.get(kind_of(i), c.dig))
	return t


func _plant_near(i: int) -> bool:   # a bush or pine right next to this cell (digging would leave it hanging over the trench)
	var r := i / W; var c := i % W
	for dr in [-1, 0, 1]:
		for dc in [-1, 0, 1]:
			var rr: int = r + dr; var cc: int = c + dc
			if rr < 0 or cc < 0 or rr >= H or cc >= W: continue
			if bush_at.has(rr * W + cc) or pine_at.has(rr * W + cc): return true
	return false


func has_plants(i: int) -> bool:   # anything to cut: a bush, a pine, or brush ground
	return bush_at.has(i) or pine_at.has(i) or kind_of(i) == "b"


func _paint_at(at: Vector2) -> void:   # a round brush, the same size on the screen at any zoom (cut: only where something grows; dig: only bare ground)
	var g: Variant = ground_hit(at)
	if g == null: return
	var c0 := int(g.x / STEP); var r0 := int(g.z / STEP); var R := maxi(0, roundi(BRUSH_PX * _m_per_px() / STEP))
	var refused := false; var mud_marked := false; var flood_refused := false
	for dr in range(-R, R + 1):
		for dc in range(-R, R + 1):
			if dr * dr + dc * dc > R * R + 1: continue
			var r := r0 + dr; var c := c0 + dc
			if r < 0 or c < 0 or r >= H or c >= W: continue
			var i := r * W + c
			if queued.has(i): continue
			match tool:
				"erase": painted.erase(i)
				"cut": if has_plants(i): painted[i] = "cut"
				"dig":
					if has_plants(i) or _plant_near(i): refused = true
					elif not kind_of(i) in ["d", "p", "x"]:
						painted[i] = "dig"
						if kind_of(i) == "m": mud_marked = true
				"pack":
					if kind_of(i) == "d": painted[i] = "pack"
					elif kind_of(i) == "x": flood_refused = true
					elif kind_of(i) != "p": refused = true
				"drain":
					if kind_of(i) in ["m", "x"]: painted[i] = "drain"
					else: refused = true
	if mud_marked and not mud_warned:   # the warning: digging in mud floods (you can still do it)
		mud_warned = true; painting = false
		box.say([{"who": "십장 · the foreman", "ko": S.mud_warn}], "", S.gloss, Callable())
		toast("⚠ That's mud: dug without draining it floods and caves in. Drain it first (물 빼기), or dig anyway.", true, "mud")
	if flood_refused:
		toast("Flooded pits can't be packed: drain them first (물 빼기).", true, "no_pack_flood")
		if not told.has("no_pack_flood"):
			told.no_pack_flood = true; painting = false
			box.say([{"who": "십장 · the foreman", "ko": S.no_pack_flood}], "", S.gloss, Callable())
	var why: String = {"dig": "need_cut", "pack": "need_dig", "drain": "need_mud"}.get(tool, "need_cut")
	if refused: toast({"need_cut": "Can't dig there yet: trees or brush in the way. Cut it first (베기).", "need_dig": "Packing (다지기) only works on ground that's been dug: some of that wasn't marked.", "need_mud": "Draining (물 빼기) only works on mud or flooded pits: some of that wasn't marked."}[why], true, why)
	if refused and not told.has(why):
		told[why] = true; painting = false
		box.say([{"who": "십장 · the foreman", "ko": S[why]}], "", S.gloss, Callable())
	paint_dirty = true   # (redrawn once a frame, not on every finger move)


func _redraw_paint() -> void:   # marked cells tinted on the ground: amber to cut, blue to dig, faint once ordered
	var cells: Array = painted.keys() + (queued.keys() if map_view else [])   # (ordered ground is tinted only on the map: on the ground you watch the work)
	paint_mm.instance_count = cells.size()
	for k in cells.size():
		var i: int = cells[k]; var x := (i % W) * STEP + STEP / 2; var z := (i / W) * STEP + STEP / 2
		paint_mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3(x, height_at(x, z) + 0.25, z)))
		var kind: String = painted[i] if painted.has(i) else queued[i].kind
		var col: Color = {"cut": Color(1, 0.62, 0.15), "dig": Color(0.25, 0.55, 1), "pack": Color(0.85, 0.3, 0.9), "drain": Color(0.2, 0.9, 0.85)}[kind]
		col.a = 0.55 if painted.has(i) else 0.12   # (ordered: just a hint, so you can watch the work)
		paint_mm.set_instance_color(k, col)
	_cost_text()


func _order() -> void:   # what's marked, said to the foreman: the verb, then the ending
	if box.double_tap(): return   # (a fast second tap on 다음 that landed here as the box closed)
	if tool == "build" or (painted.is_empty() and build.has_picks()): build.order(); return
	var kind := tool if tool in ["cut", "dig", "pack", "drain"] else ""
	if kind == "" or not painted.values().has(kind):
		kind = ""
		for k in ["cut", "dig", "pack", "drain"]:
			if kind == "" and painted.values().has(k): kind = k
	if kind == "":   # nothing marked: say so, don't just sit there
		box.say([{"who": "십장 · the foreman", "ko": S.nothing_marked}], "", S.gloss, Callable()); return
	var j: Dictionary = S.jobs[kind]
	var frame: String = j.frame if kind != "cut" else (j.frame_trees if painted.keys().any(func(i): return painted[i] == "cut" and pine_at.has(i)) else j.frame_brush)
	var verbs: Array = [j.right.duplicate()]; verbs[0].right = true
	for w in j.wrong: verbs.append(w)
	verbs.shuffle()
	box.choose("나 · you", frame, S.ask_verb, verbs.map(func(v): return [v.stem + "\n" + v.en, v]), S.gloss, func(v: Dictionary):
		var forms := [0, 1, 2]; forms.shuffle()
		box.choose("나 · you", frame.replace("___", "___  (" + v.en + ")"), S.ask_ending, forms.map(func(f): return [v.forms[f] + "\n" + S.endings_en[f], f]), S.gloss, func(f: int): _give(kind, frame, v, f)))


func _give(kind: String, frame: String, v: Dictionary, f: int) -> void:   # you call it out; how it lands
	dirty_save = true
	var said := frame.replace("___", v.forms[f]) + "!"
	var lines: Array = [{"who": "나 · you", "ko": said}]
	var cost := _cost(kind); var F := "십장 · the foreman"
	if f != 0:   # -세요 / -십시오 to workers: they don't know what to do with it
		money -= int(S.confused_cost); lines.append({"who": F, "ko": S.confused})
		toast("They didn't follow: %s is too polite for workers (use -아라/-어라). −%d냥, nothing done." % [v.forms[f], int(S.confused_cost)], true)
	elif cost > money:
		lines.append({"who": F, "ko": S.broke}); toast("Not enough money: that costs %s냥, you have %s냥." % [_n(cost), _n(money)], true)
	elif kind == "drain" and (v.get("right", false)) and earth < painted.values().count("drain") * int(S.earth_per_drain):   # filling takes earth from the mounds
		lines.append({"who": F, "ko": S.no_earth}); toast("Not enough earth to fill the mud (needs %d 흙, you have %d). Dig somewhere dry first." % [painted.values().count("drain") * int(S.earth_per_drain), earth], true)
	elif v.get("right", false) or v.get("kind", "") == "burn":
		money -= cost
		lines.append({"who": F, "ko": S.yes})
		var ordered: Array = painted.keys().filter(func(i): return painted[i] == kind)
		if kind == "cut" and v.get("kind", "") != "burn" and ordered.any(func(i): return pine_at.has(i)):
			_new_pile(_pile_spot(ordered.filter(func(i): return pine_at.has(i))))
		for i in ordered: queued[i] = {"kind": kind, "burn": v.get("kind", "") == "burn"}; painted.erase(i)
		orders.append({"kind": kind, "total": ordered.size(), "done": 0, "burn": v.get("kind", "") == "burn", "at_done": 0})
		if v.get("kind", "") == "burn": toast("태우다 = burn: they'll burn it. It gets cleared, but you get no timber. Paid %s냥." % _n(cost), true)
		else: toast("Ordered: %s, %d cells. Paid %s냥 in wages." % [String(JOB_EN[kind]).split(" · ")[1], ordered.size(), _n(cost)])
		for w in workers:
			if w.state == "idle": w.state = "pick"
		if v.get("kind", "") == "burn": told["burn_pending"] = true
		mud_warned = false   # (a new dig in mud gets the warning again)
	else:   # the wrong job, done properly: the wages are gone
		money -= cost; lines.append({"who": F, "ko": v.says})   # (no "yes sir, right away" first: he's reporting what they did)
		toast("Wrong word: %s means \"%s\", so that's what they did. −%s냥 wasted%s. Mark it again to have it done right." % [v.stem, v.en, _n(cost), "; the trench is filled back in" if v.get("kind", "") == "fill" else ""], true)
		for i in painted.keys():
			if painted[i] != kind: continue
			painted.erase(i)
			if v.get("kind", "") == "fill" and earth >= int(S.earth_per_dig):   # 메우다: the trench filled back in with its own earth
				_take_earth(Vector3((i % W) * STEP, 0, (i / W) * STEP), int(S.earth_per_dig)); _unsink(i); _recolor(i); dirty_tex = true
	_redraw_paint()
	box.say(lines, "", S.gloss, Callable())


func _person(robe: Color, mask: String) -> Node3D:   # a worker (a rag over the face) or the foreman (a carved wooden mask): no faces
	var p := Node3D.new()
	var b := MeshInstance3D.new(); var cap := CapsuleMesh.new(); cap.radius = 0.36; cap.height = 1.45; b.mesh = cap; b.material_override = _mat("r%s" % robe.to_html(), robe); b.position = Vector3(0, 0.72, 0); p.add_child(b)
	_ball(p, 0.23, Vector3(0, 1.66, 0), mats.skin)
	var band := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.5, 0.08, 0.5); band.mesh = bm; band.material_override = _mat("band", Color(0.86, 0.82, 0.72)); band.position = Vector3(0, 1.86, 0); p.add_child(band)
	var face := MeshInstance3D.new(); var fm := BoxMesh.new(); fm.size = Vector3(0.48, 0.5, 0.05); face.mesh = fm; face.position = Vector3(0, 1.62, 0.24); p.add_child(face)
	face.material_override = _mat("rag", Color(0.74, 0.68, 0.56)) if mask == "rag" else _mat("mask_wood", Color(0.55, 0.37, 0.2))
	if mask != "rag": return p
	var hand := Node3D.new(); hand.position = Vector3(0.36, 1.05, 0.12); hand.name = "tool"; p.add_child(hand)   # swings from the shoulder
	var wood := _mat("handle", Color(0.5, 0.36, 0.2)); var iron := _mat("iron", Color(0.3, 0.3, 0.32), 0.5)
	var axe := Node3D.new(); axe.name = "axe"; hand.add_child(axe)   # 도끼: a long handle, an iron head
	_blk(axe, Vector3(0.06, 0.95, 0.06), Vector3(0, 0.1, 0.2), wood).rotation.x = 1.0
	_blk(axe, Vector3(0.05, 0.16, 0.24), Vector3(0, 0.38, 0.58), iron)
	var spade := Node3D.new(); spade.name = "spade"; spade.visible = false; hand.add_child(spade)   # 삽: a handle and a flat iron blade
	_blk(spade, Vector3(0.06, 1.0, 0.06), Vector3(0, -0.1, 0.25), wood).rotation.x = 0.7
	_blk(spade, Vector3(0.24, 0.3, 0.03), Vector3(0, -0.45, 0.55), iron).rotation.x = 0.7
	var jige := Node3D.new(); jige.name = "jige"; jige.visible = false; jige.position = Vector3(0, 0.95, -0.36); p.add_child(jige)   # 지게: the A-frame carrier on the back
	for sx in [-1, 1]: _blk(jige, Vector3(0.06, 1.4, 0.06), Vector3(sx * 0.2, 0, 0), wood).rotation.z = -sx * 0.1
	for y in [-0.3, 0.2]: _blk(jige, Vector3(0.42, 0.05, 0.05), Vector3(0, y, 0), wood)
	var logm := _mat("log", Color(0.52, 0.36, 0.22))
	for k in 3:
		var lg := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.1; cy.bottom_radius = 0.1; cy.height = 1.4; cy.radial_segments = 6; lg.mesh = cy
		lg.material_override = logm; lg.rotation.z = PI / 2; lg.position = Vector3(0, 0.05 + k * 0.17, -0.14 - (k % 2) * 0.1); jige.add_child(lg)
	return p


func _crew() -> void:   # eight workers and their foreman at the camp, east of the stream; the timber yard beside it
	var camp := Vector3(W * STEP * CAMP.x, 0, H * STEP * CAMP.y)
	var spot := camp + Vector3(16, 0, 4); var best := spot; var bd := INF   # the nearest firm, flat ground east of the camp (not the mud by the stream)
	for r in range(int(spot.z / STEP) - 12, int(spot.z / STEP) + 12):
		for c in range(int(spot.x / STEP) - 12, int(spot.x / STEP) + 12):
			var ok := true
			for dr in range(-3, 4):
				for dc in range(-4, 5):
					if r + dr < 0 or c + dc < 0 or r + dr >= H or c + dc >= W or D.ground[r + dr][c + dc] != "f": ok = false
			var p := Vector3(c * STEP, 0, r * STEP)
			if ok and p.distance_to(spot) < bd: bd = p.distance_to(spot); best = p
	yard = Node3D.new(); yard.position = best; yard.position.y = height_at(best.x, best.z); add_child(yard)
	var wood := _mat("yard_post", Color(0.4, 0.27, 0.16))
	for sx in [-1, 1]:
		for sz in [-1, 1]: _blk(yard, Vector3(0.12, 1.2, 0.12), Vector3(sx * 3.2, 0.6, sz * 2.2), wood)   # four posts and a rope: the yard
	for k in 2:
		_blk(yard, Vector3(6.4, 0.04, 0.04), Vector3(0, 1.0, (k * 2 - 1) * 2.2), _mat("rope", Color(0.85, 0.75, 0.5)))
		_blk(yard, Vector3(0.04, 0.04, 4.4), Vector3((k * 2 - 1) * 3.2, 1.0, 0), mats.rope)
	foreman = _person(Color(0.4, 0.33, 0.24), "wood"); foreman.position = camp + Vector3(-2, 0, -2); foreman.position.y = height_at(foreman.position.x, foreman.position.z); add_child(foreman)
	for k in 8:
		var n := _person(Color(0.8, 0.76, 0.66), "rag"); var at := camp + Vector3((k % 4) * 1.4, 0, (k / 4) * 1.4)
		n.position = Vector3(at.x, height_at(at.x, at.z), at.z); add_child(n)
		workers.append({"node": n, "state": "idle", "cells": [], "t": 0.0, "home": n.position})


func _walk(w: Dictionary, goal: Vector3, dt: float) -> bool:   # a step towards goal; true once there
	var n: Node3D = w.node
	var to := goal - n.position; to.y = 0
	if to.length() < 0.5: return true
	n.position += to.normalized() * minf(to.length(), 12.0 * dt); n.rotation.y = atan2(to.x, to.z)
	n.position.y = height_at(n.position.x, n.position.z) + absf(sin(Time.get_ticks_msec() * 0.012 + n.get_instance_id())) * 0.06
	return false


func _work(w: Dictionary, dt: float) -> void:   # the crew: work the nearest ordered patch; logs go on the pile at the foot of the work, and to the yard once the cutting's done
	var n: Node3D = w.node
	if String(w.state).begins_with("b_"): build.work(w, dt); return   # (carrying stone for the walls)
	match w.state:
		"pick":
			if queued.is_empty():   # nothing left to cut or dig: carry what's piled up to the yard, build the walls, then home
				var p := _pile_to_fetch(n.position)
				if p.is_empty():
					if build.assign(w): return
					w.state = "home"; return
				var take := mini(3, int(p.logs) - int(p.reserved)); p.reserved += take; w.fetch = take; w.pile = p; w.state = "fetch"; return
			var best := -1; var bd := INF
			for i in queued:
				if queued[i].get("taken", false): continue
				var d := Vector2((i % W) * STEP - n.position.x, (i / W) * STEP - n.position.z).length_squared()
				if d < bd: bd = d; best = i
			if best < 0:   # nothing left to start: help a packing team that's short a pair of hands, or go home
				for t in teams:
					if t.state == "forming" and t.members.size() < _team_size(): t.members.append(w); w.team = t; w.state = "team_go"; _hands(w, false); return
				w.state = "home"; return
			if queued[best].kind == "pack": _join_team(w, best); return
			w.cells = []
			for dr in range(-1, 2):
				for dc in range(-1, 2):
					var i := best + dr * W + dc
					if queued.has(i) and not queued[i].get("taken", false) and queued[i].kind == queued[best].kind and absi((i % W) - (best % W)) <= 1:
						queued[i].taken = true; w.cells.append(i)
			w.state = "go"
		"go":
			if _walk(w, Vector3((w.cells[0] % W) * STEP + STEP / 2, 0, (w.cells[0] / W) * STEP + STEP / 2), dt):
				w.state = "work"; w.t = 0.9 if queued[w.cells[0]].kind == "cut" else 1.3
				var cut_job: bool = queued[w.cells[0]].kind == "cut"
				n.get_node("tool/axe").visible = cut_job; n.get_node("tool/spade").visible = not cut_job
		"work":
			w.t -= dt
			var tl: Node3D = n.get_node("tool"); tl.rotation.x = sin(w.t * 14.0) * 0.8   # chopping / digging
			if w.t <= 0:
				tl.rotation.x = 0
				var logs := 0
				for i in w.cells:
					if pine_at.has(i) and queued.has(i) and not queued[i].burn: logs += 1
					_apply(i)
				w.cells = []; w.state = "pick"
				if logs > 0:   # the trunks go on the 지게, a short walk down to this job's pile
					w.logs = logs; n.get_node("jige").visible = true; w.pile = _nearest_pile(n.position); w.state = "stack"
		"stack":
			var p: Dictionary = w.pile
			if _walk(w, p.pos + Vector3(randf_range(-1, 1), 0, 1.6), dt):
				p.logs += int(w.logs); w.logs = 0; n.get_node("jige").visible = false; _show_pile(p); dirty_save = true; w.state = "pick"
		"fetch":   # to a pile, load up
			var p: Dictionary = w.pile
			if _walk(w, p.pos + Vector3(randf_range(-1, 1), 0, 1.6), dt):
				p.logs -= int(w.fetch); p.reserved -= int(w.fetch); w.logs = w.fetch; w.fetch = 0; n.get_node("jige").visible = true; _show_pile(p); w.state = "haul"
		"haul":   # loaded: to the yard
			if _walk(w, yard.position + Vector3(randf_range(-2, 2), 0, 2.6), dt):
				_deliver(int(w.logs)); w.logs = 0; n.get_node("jige").visible = false; w.state = "pick"
				_drop_empty_piles()
				if piles.is_empty() and not workers.any(func(x): return int(x.get("logs", 0)) > 0): toast("✓ All the logs are in the yard: timber %d." % timber)
		"team_go":   # to their place round the 달구
			var t: Dictionary = w.team
			var k: int = t.members.find(w)
			var spot: Vector3 = t.center + Vector3(cos(k * TAU / 4) * 1.0, 0, sin(k * TAU / 4) * 1.0)
			if _walk(w, spot, dt): w.state = "team"; n.look_at(Vector3(t.center.x, n.position.y, t.center.z), Vector3.UP); n.rotate_y(PI)
		"team": pass   # (the team does the work together: _teams)
		"home":
			if queued.keys().any(func(i): return not queued[i].get("taken", false)) or not _pile_to_fetch(n.position).is_empty() or teams.any(func(t): return t.state == "forming" and t.members.size() < _team_size()) or (queued.is_empty() and build.has_work()):
				w.state = "pick"; return
			if _walk(w, w.home, dt): w.state = "idle"


func _pile_spot(cells: Array) -> Vector3:   # where this job's logs get stacked: from the ordered tree nearest the yard, walk towards the yard until off the rock and clear of the work (the foot of the hill)
	var best: int = cells[0]; var bd := INF
	for i in cells:
		var d := Vector2((i % W) * STEP, (i / W) * STEP).distance_to(Vector2(yard.position.x, yard.position.z))
		if d < bd: bd = d; best = i
	var p := Vector3((best % W) * STEP + 1, 0, (best / W) * STEP + 1)
	var dir := (yard.position - p); dir.y = 0; dir = dir.normalized()
	var at := p
	for k in 40:   # up to 80 m
		at = p + dir * (k * 2.0)
		var i := int(at.z / STEP) * W + int(at.x / STEP)
		var flat := absf(height_at(at.x + 2, at.z) - height_at(at.x - 2, at.z)) + absf(height_at(at.x, at.z + 2) - height_at(at.x, at.z - 2)) < 1.2
		if k > 2 and kind_of(i) in ["f", "b"] and not has_plants(i) and not painted.has(i) and not queued.has(i) and flat: break
	at.y = height_at(at.x, at.z)
	return at


func _nearest_pile(at: Vector3) -> Dictionary:
	var best: Dictionary = {}; var bd := INF
	for p in piles:
		var d: float = at.distance_to(p.pos)
		if d < bd: bd = d; best = p
	return best


func _pile_to_fetch(at: Vector3) -> Dictionary:   # the nearest pile with logs nobody's come for yet
	var best: Dictionary = {}; var bd := INF
	for p in piles:
		if int(p.logs) - int(p.reserved) <= 0: continue
		var d: float = at.distance_to(p.pos)
		if d < bd: bd = d; best = p
	return best


func _new_pile(at: Vector3) -> Dictionary:
	for p in piles:   # (a job right next to an old pile adds to it)
		if p.pos.distance_to(at) < 12.0: return p
	var node := Node3D.new(); node.position = at; add_child(node)
	var p := {"pos": at, "logs": 0, "reserved": 0, "node": node}
	piles.append(p); return p


func _show_pile(p: Dictionary) -> void:   # a log for each load, in a little stack
	var node: Node3D = p.node
	for c in node.get_children(): c.queue_free()
	var logm: Material = mats.log
	for k in mini(int(p.logs), 40):
		var lg := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.14; cy.bottom_radius = 0.14; cy.height = 2.2; cy.radial_segments = 6
		lg.mesh = cy; lg.material_override = logm; lg.rotation.z = PI / 2
		var layer := k / 5
		lg.position = Vector3(0, 0.14 + layer * 0.26, -0.6 + (k % 5) * 0.3 + (layer % 2) * 0.15); node.add_child(lg)


func _drop_empty_piles() -> void:
	for p in piles.duplicate():
		if int(p.logs) <= 0 and int(p.reserved) <= 0 and not workers.any(func(w): return w.get("pile", {}) == p and w.state in ["stack", "fetch"]):
			p.node.queue_free(); piles.erase(p)


# ---------------------------------------------------------------- earth: dug out onto a mound beside the trench, rammed back in by teams of four with a 달구

func _bank_near(i: int) -> int:   # the nearest cell beside the trench that's free to heap earth on (not trench, not growing, not marked): rings outward
	var r := i / W; var c := i % W
	for rad in range(1, 20):
		var best := -1; var bd := INF
		for dr in range(-rad, rad + 1):
			for dc in range(-rad, rad + 1):
				if maxi(absi(dr), absi(dc)) != rad: continue
				var rr: int = r + dr; var cc: int = c + dc
				if rr < 0 or cc < 0 or rr >= H or cc >= W: continue
				var j := rr * W + cc
				if kind_of(j) in ["d", "p"] or queued.has(j) or has_plants(j): continue
				var dd := float(dr * dr + dc * dc)
				if dd < bd: bd = dd; best = j
		if best >= 0: return best
	return i


func _throw_earth(i: int) -> void:   # the cell's earth goes up on the bank beside the trench (the nearest free ground), not carried anywhere
	_clear_mounds_in(i)
	var best := _bank_near(i)
	var at := Vector3((best % W) * STEP + STEP / 2, 0, (best / W) * STEP + STEP / 2)
	earth += int(S.earth_per_dig); mounds_dirty = true
	for m in mounds:   # (onto a mound already there, if close)
		if Vector2(m.x, m.z).distance_to(Vector2(at.x, at.z)) < 1.5: m.amt += int(S.earth_per_dig); return
	mounds.append({"x": at.x, "z": at.z, "amt": int(S.earth_per_dig)})


func _clear_mounds_in(i: int) -> void:   # a mound sitting where new trench goes is shovelled over to the nearest free bank
	var cx := (i % W) * STEP + STEP / 2; var cz := (i / W) * STEP + STEP / 2
	var moved := false
	for m in mounds:
		if absf(m.x - cx) < STEP / 2 + 0.01 and absf(m.z - cz) < STEP / 2 + 0.01:
			var j := _bank_near(i)
			if j == i: continue
			m.x = (j % W) * STEP + STEP / 2; m.z = (j / W) * STEP + STEP / 2; moved = true
	if moved: mounds_dirty = true


func _take_earth(at: Vector3, n: int) -> void:   # from the nearest mounds
	earth -= n; mounds_dirty = true
	while n > 0 and not mounds.is_empty():
		var best: Dictionary = mounds[0]; var bd := INF
		for m in mounds:
			var d := Vector2(m.x, m.z).distance_to(Vector2(at.x, at.z))
			if d < bd: bd = d; best = m
		var t := mini(n, int(best.amt)); best.amt -= t; n -= t
		if best.amt <= 0: mounds.erase(best)


func _draw_mounds() -> void:   # low brown heaps, bigger the more earth in them
	if mound_mm == null:
		var sp := SphereMesh.new(); sp.radius = 1.0; sp.height = 1.0; sp.radial_segments = 8; sp.rings = 3; sp.is_hemisphere = true
		mound_mm = MultiMesh.new(); mound_mm.transform_format = MultiMesh.TRANSFORM_3D; mound_mm.mesh = sp
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mound_mm; mi.material_override = _mat("spoil", Color(0.45, 0.33, 0.2)); add_child(mi)
	mound_mm.instance_count = mounds.size()
	for k in mounds.size():
		var m: Dictionary = mounds[k]; var s := clampf(0.5 + float(m.amt) * 0.09, 0.5, 1.6)
		mound_mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3(s * 1.15, s * 0.7, s * 1.15)), Vector3(m.x, height_at(m.x, m.z) - 0.05, m.z)))


func _unsink(i: int) -> void:   # filled back in: back to how it was (a corner stays down if the cell beside it is still dug)
	changed.erase(i)
	for v in [i, i + 1, i + W, i + W + 1]:
		if v >= W * H: continue
		var still := false
		for c in [v, v - 1, v - W, v - W - 1]:
			if c >= 0 and c < W * H and kind_of(c) in ["d", "p", "x"]: still = true
		hts[v] = float(D.heights[v]) / 10.0 - (TRENCH if still else 0.0)
	var r := i / W; var c := i % W
	for dr in [-1, 0, 1]:
		for dc in [-1, 0, 1]:
			var rr: int = r + dr; var cc: int = c + dc
			if rr >= 0 and cc >= 0 and rr < H and cc < W: dirty_chunks[Vector2i(mini(cc / CH, ceili(float(W - 1) / CH) - 1), mini(rr / CH, ceili(float(H - 1) / CH) - 1))] = true


func _join_team(w: Dictionary, cell: int) -> void:   # packing takes four round one rammer: join a team that's short, or start one on this patch
	for t in teams:
		if t.members.size() < _team_size() and t.state == "forming": t.members.append(w); w.team = t; w.state = "team_go"; _hands(w, false); return
	var cells: Array = []
	for dr in range(-1, 2):
		for dc in range(-1, 2):
			var i := cell + dr * W + dc
			if queued.has(i) and not queued[i].get("taken", false) and queued[i].kind == "pack" and absi((i % W) - (cell % W)) <= 1: cells.append(i)
	var need := cells.size() * int(S.earth_per_pack)
	if earth - earth_reserved < need:   # not enough earth on the mounds: they stop, the foreman says so
		w.state = "home"
		if not told.has("no_earth") and not box.visible: told.no_earth = true; box.say([{"who": "십장 · the foreman", "ko": S.no_earth}], "", S.gloss, Callable())
		if not told.has("no_earth_toast"):
			told.no_earth_toast = true; toast("⚠ Packing stopped: not enough earth on the mounds (each cell needs %d 흙). Dig more trench to get earth." % int(S.earth_per_pack), true)
			get_tree().create_timer(8.0).timeout.connect(func(): told.erase("no_earth_toast"))
		return
	for i in cells: queued[i].taken = true
	earth_reserved += need
	var c := Vector3.ZERO
	for i in cells: c += Vector3((i % W) * STEP + STEP / 2, 0, (i / W) * STEP + STEP / 2)
	c /= cells.size(); c.y = height_at(c.x, c.z)
	var t := {"cells": cells, "members": [w], "center": c, "state": "forming", "t": 0.0, "need": need, "ram": null}
	teams.append(t); w.team = t; w.state = "team_go"; _hands(w, false)


func _team_size() -> int:
	return mini(int(S.team), workers.size())


func _hands(w: Dictionary, show: bool) -> void:   # (round the 달구 they hold its ropes, not a tool)
	var tl: Node3D = w.node.get_node("tool"); tl.visible = show


func _teams(dt: float) -> void:   # each team: all four in place, then the 달구 goes up and down; then the patch is packed
	for t in teams.duplicate():
		if t.state == "forming":
			if t.members.size() >= _team_size() and t.members.all(func(m): return m.state == "team"):
				t.state = "ram"; t.t = 3.2
				var ram := Node3D.new(); ram.position = t.center; add_child(ram); t.ram = ram   # 달구: a heavy stone with four rope handles
				var stone := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.4; cy.bottom_radius = 0.46; cy.height = 0.7; cy.radial_segments = 8
				stone.mesh = cy; stone.material_override = _mat("ram_stone", Color(0.42, 0.41, 0.39)); stone.name = "stone"; ram.add_child(stone)
				for k in 4:
					var rope := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.04, 0.04, 0.85); rope.mesh = bm; rope.material_override = _mat("rope", Color(0.85, 0.75, 0.5))
					rope.position = Vector3(cos(k * TAU / 4) * 0.55, 0.35, sin(k * TAU / 4) * 0.55); rope.rotation.y = -k * TAU / 4 + PI / 2; rope.name = "rope%d" % k; stone.add_child(rope)
		elif t.state == "ram":
			t.t -= dt
			var lift := absf(sin(t.t * 4.0)) * 0.9   # up… thump
			(t.ram.get_node("stone") as Node3D).position.y = 0.28 + lift
			for m in t.members: m.node.position.y = height_at(m.node.position.x, m.node.position.z) + lift * 0.12
			if t.t <= 0:
				t.ram.queue_free()
				earth_reserved -= int(t.need); _take_earth(t.center, int(t.need))
				for i in t.cells: _apply(i)
				for m in t.members: m.state = "pick"; _hands(m, true); m.erase("team")
				teams.erase(t)


# ---------------------------------------------------------------- mud: dig in it without draining and the water comes in

func _flood(dt: float) -> void:
	if floods.is_empty(): return
	var now: Array = []
	for i in floods.keys():
		floods[i] -= dt
		if floods[i] <= 0: now.append(i)
	for i in now:
		floods.erase(i)
		if kind_of(i) in ["d", "p"]:   # (packed or not: packing doesn't hold in wet ground)
			changed[i] = "x"; _recolor(i); dirty_tex = true; water_dirty = true; dirty_save = true
			if queued.has(i) and queued[i].kind == "pack": queued.erase(i)
	if not now.is_empty():
		if flood_batch == 0: flood_note_t = 1.5
		if not toasts.any(func(t): return t.size() > 2 and t[2] == "flood"): flood_total = 0   # (a new flood counts from zero)
		flood_batch += now.size()
	if not now.is_empty() and not told.has("flooded_now"):
		told.flooded_now = true
		get_tree().create_timer(6.0).timeout.connect(func(): told.erase("flooded_now"))   # (one shout per flood, not one per cell)
		var say := func(): box.say([{"who": "십장 · the foreman", "ko": S.flooded}], "", S.gloss, Callable())
		if box.visible: box.hidden.connect(say, CONNECT_ONE_SHOT)
		else: say.call()


func _draw_flood() -> void:   # muddy water standing in the flooded pits
	if flood_mm == null:
		var pm := PlaneMesh.new(); pm.size = Vector2(STEP, STEP)
		flood_mm = MultiMesh.new(); flood_mm.transform_format = MultiMesh.TRANSFORM_3D; flood_mm.mesh = pm
		var mi := MultiMeshInstance3D.new(); mi.multimesh = flood_mm
		var m := _mat("floodwater", Color(0.3, 0.33, 0.3, 0.85), 0.1); m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; mi.material_override = m; add_child(mi)
	var cells: Array = changed.keys().filter(func(i): return changed[i] == "x")
	flood_mm.instance_count = cells.size()
	for k in cells.size():
		var i: int = cells[k]; var x := (i % W) * STEP + STEP / 2; var z := (i / W) * STEP + STEP / 2
		flood_mm.set_instance_transform(k, Transform3D(Basis.IDENTITY, Vector3(x, float(D.heights[i]) / 10.0 - 0.3, z)))


func _sink(i: int) -> void:   # a dug cell: its four corners go down (a trench wall slopes into the cell next to it)
	for v in [i, i + 1, i + W, i + W + 1]:
		if v < W * H: hts[v] = minf(hts[v], float(D.heights[v]) / 10.0 - TRENCH)


func toast(text: String, warn := false, key := "") -> void:   # a short note at the top: what just happened, in English (even if you skip every Korean line)
	if key != "" and not log_lines.is_empty() and log_lines.back()[1] == key: log_lines.back()[0] = ("⚠ " if warn else "") + text
	elif log_lines.is_empty() or log_lines.back()[0] != ("⚠ " if warn else "") + text: log_lines.append([("⚠ " if warn else "") + text, key])   # (not the same note twice in a row)
	if log_lines.size() > 14: log_lines.pop_front()
	if log_pc != null and log_pc.visible: _show_log(true)
	for t in toasts:   # (the same kind of note, or the very same note, still showing: update it rather than stack another)
		if (key != "" and t.size() > 2 and t[2] == key) or (t[0].get_child(0) as Label).text == text: (t[0].get_child(0) as Label).text = text; t[1] = 5.0; t[0].modulate.a = 1.0; return
	var pc := PanelContainer.new(); pc.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(16, 6, 16, 6))); pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new(); l.text = text; l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; l.custom_minimum_size.x = toast_w - 32; l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 20); l.add_theme_color_override("font_color", Color(0.6, 0.1, 0.06) if warn else Color(0.137, 0.09, 0.063)); pc.add_child(l)
	toast_box.add_child(pc); toasts.append([pc, 5.0 if warn else 4.0, key])
	while toasts.size() > 3: toasts[0][0].queue_free(); toasts.pop_front()


func _toasts_tick(dt: float) -> void:
	for t in toasts.duplicate():
		t[1] -= dt / maxf(Engine.time_scale, 1.0)   # (real seconds, even at 20×)
		if t[1] < 0.6: t[0].modulate.a = maxf(t[1] / 0.6, 0.0)
		if t[1] <= 0: t[0].queue_free(); toasts.erase(t)


func _order_done(kind: String) -> void:   # one cell of this kind finished: count it on its order
	for o in orders:
		if o.kind == kind and int(o.done) < int(o.total):
			o.done += 1
			if int(o.done) == int(o.total):
				o.at_done = Time.get_ticks_msec()
				toast("✓ Done: %s (%d %s)%s" % [String(JOB_EN[kind]).split(" · ")[1], o.total, "sections" if kind == "build" else ("loads" if kind in ["gate", "tower", "floodgate"] else "cells"), ", no timber (burned)" if o.burn else ""])
			return


func _jobs() -> void:   # the work list
	for c in jobs_box.get_children(): c.queue_free()
	var now := Time.get_ticks_msec()
	orders = orders.filter(func(o): return int(o.get("at_done", 0)) == 0 or now - int(o.at_done) < 5000)
	var rows: Array = []
	for o in orders: rows.append([("✓ " if int(o.done) >= int(o.total) else "") + "%s  %d / %d" % ["태우기 · burning brush & trees (no timber)" if o.get("burn", false) else JOB_EN[o.kind], o.done, o.total], float(o.done) / maxf(float(o.total), 1.0), false])
	var waiting := 0
	for p in piles: waiting += int(p.logs)
	for w in workers: waiting += int(w.get("logs", 0))
	if waiting > 0: rows.append(["목재 운반 · logs waiting to be hauled to the yard: %d" % (waiting * int(S.timber_per_pine)), -1.0, false])
	var at_piles := 0; var on_carts := 0
	var wood_at := 0
	for j in build.jobs:
		if j.has("part") and j.part.b.stage == "wood": wood_at += int(j.part.b.stone)
		else: at_piles += int(build._b(j).stone)
		on_carts += maxi(int(j.due), 0)
	if not build.jobs.is_empty(): rows.append(["돌 · stone at the work: %d loads%s%s" % [at_piles, (", timber waiting for pavilions: %d" % wood_at) if wood_at > 0 else "", (", %d more on the ox carts" % on_carts) if on_carts > 0 else ""], -1.0, false])
	if build.has_picks(): rows.append(["쌓기 · picked to build, not ordered yet: %s" % build.picks_en(), -1.0, false])
	if not floods.is_empty():
		var soon := 99.0
		for i in floods: soon = minf(soon, floods[i])
		rows.append(["⚠ 물이 차는 중 · water is seeping into %d cells dug in mud: they'll flood in %d s" % [floods.size(), ceili(soon)], -1.0, true])
	if not painted.is_empty():
		var n := {}
		for i in painted: n[painted[i]] = n.get(painted[i], 0) + 1
		var parts: Array = []
		for k in n: parts.append("%s %d" % [String(JOB_EN[k]).split(" · ")[0], n[k]])
		rows.append(["칠함 · marked, not ordered yet: " + ", ".join(parts), -1.0, false])
	for r in rows:
		var pc := PanelContainer.new(); pc.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(14, 3, 14, 5))); pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var v := VBoxContainer.new(); v.add_theme_constant_override("separation", 2); pc.add_child(v)
		var l := Label.new(); l.text = r[0]; l.add_theme_font_size_override("font_size", 17); l.add_theme_color_override("font_color", Color(0.6, 0.1, 0.06) if r[2] else Color(0.137, 0.09, 0.063)); v.add_child(l)
		if r[1] >= 0.0:
			var bar_ := ProgressBar.new(); bar_.show_percentage = false; bar_.custom_minimum_size = Vector2(360, 8); bar_.value = r[1] * 100.0
			var bg := StyleBoxFlat.new(); bg.bg_color = Color(0.3, 0.22, 0.14, 0.35); bar_.add_theme_stylebox_override("background", bg)
			var fg := StyleBoxFlat.new(); fg.bg_color = Color(0.36, 0.55, 0.25) if r[1] >= 1.0 else Color(0.62, 0.42, 0.16); bar_.add_theme_stylebox_override("fill", fg)
			v.add_child(bar_)
		jobs_box.add_child(pc)


func _next_step() -> String:   # what to do now, so there's never a dead end
	if plan.walls.is_empty(): return "지도 → 설계 → 성벽: 성벽을 그리세요 · draw the walls on the map (Plan)"
	if not painted.is_empty(): return "지도 → 명령하기: 칠한 일을 시키세요 · give the marked jobs (Order)"
	if not queued.is_empty() or not teams.is_empty() or not piles.is_empty(): return "일꾼들이 일하는 중 · the crew is working"
	var fp: Dictionary = plan.footprint()
	if fp.keys().any(func(i): return not kind_of(i) in ["d", "p", "x"]): return "설계 → 검토 → 이대로 파기: 석수에게 보이세요 · show the stonemason the plan (Review), then mark the trench"
	if fp.keys().any(func(i): return kind_of(i) == "x"): return "물 빼기: 물 찬 곳을 빼세요 · drain the flooded pits"
	if fp.keys().any(func(i): return kind_of(i) == "d") and not told.has("built_any"): return "다지기: 판 곳을 다지세요 · pack the trench (or build on it unpacked, and it cracks)"
	var left := 0; var all := 0
	for w in plan.walls:
		for k in plan.seg_count(w):
			all += 1
			if not (w.segs[k].has("b") and w.segs[k].b.state in ["done", "cracked", "building"]): left += 1
	var gates: Array = plan.parts.filter(func(p): return p.kind in ["gate", "tower", "floodgate"]); var g_left: int = gates.filter(func(p): return not (p.has("b") and p.b.state in ["done", "cracked", "building"])).size()
	if left > 0 or g_left > 0: return "쌓기 → 고르고 명령하기 · Build: pick stretches, gates, towers or floodgates on the map, then Order (%d of %d stretches, %d of %d gates, towers and floodgates left)" % [left, all, g_left, gates.size()]
	return "성이 다 섰습니다 · the walls, gates, towers and floodgates are all up"


func _deliver(n: int) -> void:   # logs into the yard: timber you can use, stacked where you can see it
	timber += n * int(S.timber_per_pine); dirty_save = true
	_stack_logs()


func _stack_logs() -> void:   # a log in the yard for every 2 timber, in rows of six, piled up
	var logm: Material = mats.log
	while logs_shown < mini(timber / 2, 120):
		var k := logs_shown; var lg := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.16; cy.bottom_radius = 0.16; cy.height = 2.6; cy.radial_segments = 6
		lg.mesh = cy; lg.material_override = logm; lg.rotation.z = PI / 2
		var layer: int = (k / 6) % 5 + (k / 60) * 5
		lg.position = Vector3(-1.6 + ((k / 30) % 2) * 3.2, 0.16 + layer * 0.3, -1.6 + (k % 6) * 0.34 + (layer % 2) * 0.17)
		yard.add_child(lg); logs_shown += 1


func _apply(i: int) -> void:   # one cell done
	var j: Dictionary = queued[i]; queued.erase(i)
	_order_done(j.kind)
	if j.kind == "drain":   # the water dug out to the stream, the cell filled with earth and trodden firm
		if kind_of(i) == "x": _unsink(i); water_dirty = true
		changed[i] = "f"; floods.erase(i); dirty_save = true
		if earth >= int(S.earth_per_drain): _take_earth(Vector3((i % W) * STEP, 0, (i / W) * STEP), int(S.earth_per_drain))
		_recolor(i); dirty_tex = true
		if queued.is_empty() and not box.visible: box.say([{"who": "십장 · the foreman", "ko": S.done_drain}], "", S.gloss, Callable())
		return
	if j.kind == "pack":
		changed[i] = "p"; dirty_save = true
		_recolor(i); dirty_tex = true
		if queued.is_empty() and not box.visible: box.say([{"who": "십장 · the foreman", "ko": S.done_pack}], "", S.gloss, Callable())
		return
	if j.kind == "cut":
		var gone := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0))
		if bush_at.has(i) or pine_at.has(i): cut[i] = true; dirty_save = true
		if bush_at.has(i):   # the bush shrinks away
			var b: Array = bush_at[i]; var bm: MultiMesh = mm["bush%s" % b[0]]; var t0: Transform3D = b[2]; bush_at.erase(i)
			create_tween().tween_method(func(f: float): bm.set_instance_transform(b[1], gone if f >= 1.0 else Transform3D(t0.basis.scaled(Vector3.ONE * (1.0 - f)), t0.origin)), 0.0, 1.0, 0.35)
		if pine_at.has(i):   # the pine tips over and falls, then it's gone (the logs are on someone's back)
			var p: Array = pine_at[i]; var cm: MultiMesh = mm["cone%s" % p[0]]; var tm: MultiMesh = mm["trunk%s" % p[0]]; var t0: Transform3D = p[2]; pine_at.erase(i)
			var axis := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized()
			create_tween().tween_method(func(f: float):
				if f >= 1.0: cm.set_instance_transform(p[1], gone); tm.set_instance_transform(p[1], gone); return
				var rot := Basis(axis, f * f * PI / 2)
				cm.set_instance_transform(p[1], Transform3D(rot * t0.basis, t0.origin + rot * (t0.basis * Vector3(0, 2.6, 0))))
				tm.set_instance_transform(p[1], Transform3D(rot * t0.basis, t0.origin + rot * (t0.basis * Vector3(0, 0.5, 0)))), 0.0, 1.0, 0.8)
		if kind_of(i) == "b": changed[i] = "f"
	else:
		if kind_of(i) == "m": floods[i] = float(S.flood_time)   # dug in undrained mud: the water's coming in
		changed[i] = "d"; dirty_save = true
		_sink(i)
		_throw_earth(i)
		var r := i / W; var c := i % W
		for dr in [-1, 0, 1]:
			for dc in [-1, 0, 1]:
				var rr: int = r + dr; var cc: int = c + dc
				if rr >= 0 and cc >= 0 and rr < H and cc < W: dirty_chunks[Vector2i(mini(cc / CH, ceili(float(W - 1) / CH) - 1), mini(rr / CH, ceili(float(H - 1) / CH) - 1))] = true
	_recolor(i); dirty_tex = true
	if queued.is_empty():
		_redraw_paint()
		var burned: bool = told.get("burn_pending", false)
		told.erase("burn_pending")
		var line: String = S.jobs.cut.wrong[1].says if burned else (S.done_cut if j.kind == "cut" else S.done_dig)
		var said: Array = [{"who": "십장 · the foreman", "ko": line}]
		if j.kind == "dig" and not told.has("pack_hint"): told.pack_hint = true; said.append({"who": "십장 · the foreman", "ko": S.pack_hint})   # (the first trench: he says it needs packing)
		if not box.visible: box.say(said, "", S.gloss, Callable())
	elif queued.size() % 40 == 0: _redraw_paint()


# ---------------------------------------------------------------- saving: the site as you left it (the user: "every time I leave, my progress resets")

func _read_save() -> Dictionary:
	if not FileAccess.file_exists(save_path): return {}
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	return got if got is Dictionary else {}


func save_game() -> void:
	dirty_save = false
	var q := {}
	for i in queued: q[str(i)] = {"kind": queued[i].kind, "burn": queued[i].burn}
	var ch := {}
	for i in changed: ch[str(i)] = changed[i]
	var pt := {}
	for i in painted: pt[str(i)] = painted[i]
	var carrying := 0   # (logs on someone's back go back on the pile they were nearest)
	var ps: Array = []
	for p in piles: ps.append({"x": p.pos.x, "z": p.pos.z, "logs": int(p.logs)})
	for w in workers:
		if int(w.get("logs", 0)) > 0:
			if ps.is_empty(): carrying += int(w.logs)
			else: ps[0].logs += int(w.logs)
	var d := {"money": money, "rice": rice, "timber": timber + carrying * int(S.timber_per_pine), "changed": ch, "cut": cut.keys(), "queued": q, "painted": pt,
		"piles": ps, "plan": plan.to_save(), "floods": floods.keys().map(func(i): return [i, floods[i]]), "earth": earth, "mounds": mounds, "told": told.keys().filter(func(k): return k != "burn_pending"), "player": [player.position.x, player.position.z], "horse": [horse.position.x, horse.position.z], "riding": riding}
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(d))


func _restore(sv: Dictionary) -> void:   # after the land and plants are built: take away what was cut, put back the money, the jobs, where you were
	if sv.is_empty(): return
	money = int(sv.get("money", money)); rice = int(sv.get("rice", rice)); timber = int(sv.get("timber", 0))
	var gone := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -50, 0))
	for k in sv.get("cut", []):
		var i := int(k); cut[i] = true
		if bush_at.has(i): mm["bush%s" % bush_at[i][0]].set_instance_transform(bush_at[i][1], gone); bush_at.erase(i)
		if pine_at.has(i):
			var p: Array = pine_at[i]; mm["cone%s" % p[0]].set_instance_transform(p[1], gone); mm["trunk%s" % p[0]].set_instance_transform(p[1], gone); pine_at.erase(i)
	for k in sv.get("queued", {}): queued[int(k)] = {"kind": sv.queued[k].kind, "burn": sv.queued[k].burn}
	for k in sv.get("painted", {}): painted[int(k)] = sv.painted[k]
	for k in sv.get("told", []): told[k] = true
	if sv.has("player"):
		var p := Vector3(sv.player[0], 0, sv.player[1]); p.y = height_at(p.x, p.z); player.position = p; target = p
		var h := Vector3(sv.horse[0], 0, sv.horse[1]); h.y = height_at(h.x, h.z); horse.position = h
		if sv.get("riding", false): _mount()
	earth = int(sv.get("earth", 0))
	plan.from_save(sv.get("plan", {}))
	build.restore()
	for f in sv.get("floods", []): floods[int(f[0])] = float(f[1])
	water_dirty = true
	for m in sv.get("mounds", []): mounds.append({"x": float(m.x), "z": float(m.z), "amt": int(m.amt)})
	mounds_dirty = true
	for pd in sv.get("piles", []):
		var p := _new_pile(Vector3(pd.x, height_at(pd.x, pd.z), pd.z)); p.logs += int(pd.logs); _show_pile(p)
	_stack_logs(); _redraw_paint()
	for w in workers:
		if not queued.is_empty() or not piles.is_empty(): w.state = "pick"


func _notification(what: int) -> void:   # leaving: to the menu, the app sent to the background, or closed
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT] and player != null and not reloaded:
		save_game()


func _exit_tree() -> void:   # off to the menu
	Engine.time_scale = 1.0   # (the speed-up is only for the site)
	if player != null and not reloaded: save_game()


func reset_game() -> void:   # (while developing) start the site over
	if FileAccess.file_exists(save_path): DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	reloaded = true   # (so leaving doesn't save it straight back)
	get_tree().reload_current_scene()
