extends Node3D
## Hwaseong, the site (the user's design: the map comes first). It sets up the site's systems (Ground, Stores,
## Treasury, Notes, Map and player, Orders, Groundworks, planning, building) and still runs what hasn't moved out yet:
## the HUD and the work bar, the crew, the work list, saving. See README.md here for the map of who
## owns what. The tests are in hwaseong_test.gd.

const Lines = preload("res://core/lines.gd")
var S: Dictionary = Lines.data("site")          # site prep: the foreman, orders, costs
const TalkBox = preload("res://gui/talk_box.gd")
const Planning = preload("res://missions/fortress/planning.gd")
const Construction = preload("res://missions/fortress/construction.gd")
const Notes = preload("res://missions/fortress/notes.gd")
const Treasury = preload("res://missions/fortress/treasury.gd")
const Stores = preload("res://missions/fortress/stores.gd")
const Ground = preload("res://missions/fortress/ground.gd")
const MapPlayer = preload("res://missions/fortress/map_player.gd")
const OrderTalk = preload("res://missions/fortress/order_talk.gd")
const Groundworks = preload("res://missions/fortress/groundworks.gd")
const Crew = preload("res://missions/fortress/crew.gd")
var construction: Construction              # building: picking, ordering, the work, the records of what's built (construction.gd)
var plan: Planning                          # planning the fortress: walls, gates, towers, floodgates (planning.gd)
var tool := ""                             # "", "cut", "dig", "erase"
var tool_bs := {}
var order_b: Button
var cost_l: Label
var log_b: Button
var bar: Control
var res_l: Label
var treasury: Treasury                     # money and rice (treasury.gd)
var view: MapPlayer                        # the camera, the map, gestures, you and the horse (map_player.gd)
var ground: Ground                         # the land: heights, cells, plants, the stream (ground.gd)
var W := 0                                 # (the land's size: copies of Ground's, read once at the start)
var H := 0
var STEP := 2.0
var stores: Stores                         # timber and the yard, log piles, earth and its mounds (stores.gd)
var told := {}
var crew: Crew                             # the workers and the foreman (crew.gd)
var box: TalkBox
var painting := false
var sun: DirectionalLight3D
var save_path := "user://hwaseong_save.json"
var reloaded := false                      # (tester) a second copy, made only to check the save loads
var dirty_save := false
var reset_b: Button
var speed_b: Button
var save_t := 0.0
const TOOLS := ["cut", "dig", "pack", "drain", "build", "erase"]
var fps_l: Label
var orders: Array = []                     # {kind, total, done, burn, at_done}
var groundworks: Groundworks                # marking, ordering and finishing the ground jobs; packing teams; floods (groundworks.gd)
var order_talk: OrderTalk                     # calling orders out to the foreman in Korean (order_talk.gd)
var notes: Notes                           # the notes at the top, the log, the next-step line, the work list (notes.gd)
var jobs_t := 0.0
var JOB_EN: Dictionary = Groundworks.NAMES.merged({"build": "쌓기 · building the wall", "gate": "문 · building a gate", "tower": "망루 · building a watchtower", "floodgate": "수문 · building a floodgate"})   # (the work list's names: Groundworks' jobs and the building's)
var next_t := 0.0
var test := false
var ground_l: Label
var map_b: Button
var ride_b: Button
var menu_b: Button
var mats := {}
var F_SONG: Font = load("res://fonts/SongMyung-Regular.ttf")
var F_GOWUN: Font = load("res://fonts/GowunBatang-Regular.ttf")


func _ready() -> void:
	treasury = Treasury.new(); treasury.name = "Treasury"; add_child(treasury)
	test = "--hwaseongtest" in OS.get_cmdline_user_args() and not reloaded
	if test or reloaded: save_path = "user://hwaseong_test_save.json"
	if test and FileAccess.file_exists(save_path): DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))   # (each test starts clean)
	var t0 := Time.get_ticks_msec()
	var sv: Dictionary = _read_save()   # (what you'd done last time: the ground first, so the land is built with it)
	var t1 := Time.get_ticks_msec(); _sky()
	ground = Ground.new(); ground.name = "Ground"; add_child(ground); ground.setup(_mat, sv.get("changed", {}))
	W = ground.W; H = ground.H; STEP = ground.STEP   # (the land's size, read once: Ground owns it)
	var t2 := Time.get_ticks_msec(); var t3 := t2
	stores = Stores.new(); stores.name = "Stores"; add_child(stores)
	stores.setup(ground.height_at, func(k: String, c: Color) -> Material: return mats[k] if mats.has(k) else _mat(k, c), _blk, int(S.timber_per_pine))
	view = MapPlayer.new(); view.name = "View"; add_child(view)
	view.setup(ground, ($Env as WorldEnvironment).environment, _mat, _blk, _ball)
	crew = Crew.new(); crew.name = "Crew"; add_child(crew); crew.setup(ground, stores, _mat, _blk, _ball)
	_hud()
	view.map_toggled.connect(_on_map_toggled); view.zoomed.connect(func(): if view.map_view: plan.look.draw_handles())
	view.ride_changed.connect(func(t: String): ride_b.text = t)
	view.taps_walk = func() -> bool: return not (view.map_view and plan.on)   # (planning: a tap picks things, it doesn't take you anywhere)
	if test: print("  load: data %d ms, land %d ms, plants %d ms, all %d ms" % [t1 - t0, t2 - t1, t3 - t2, Time.get_ticks_msec() - t0])
	treasury.set_amounts(int(S.money), int(S.rice))   # (the King's budget; a save replaces it below)
	crew.notes = notes; crew.find_work = _find_work
	crew.work_waiting = func() -> bool: return groundworks.wants_hands() or (not groundworks.busy() and construction.has_work())
	crew.changed.connect(func(): dirty_save = true)
	_restore(sv)
	view.place_camera()
	if test: call("_run_test")   # (the tests live in hwaseong_test.gd)


# ---------------------------------------------------------------- materials and the sky

func _mat(k: String, col: Color, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = rough; mats[k] = m; return m


func _sky() -> void:
	var env := WorldEnvironment.new(); var e := Environment.new()
	var sky := Sky.new(); var sm := ProceduralSkyMaterial.new(); sm.sky_top_color = Color(0.38, 0.55, 0.8); sm.sky_horizon_color = Color(0.78, 0.82, 0.86)
	sm.ground_horizon_color = Color(0.55, 0.55, 0.48); sky.sky_material = sm; e.sky = sky; e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.ambient_light_energy = 0.8; e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.fog_enabled = true; e.fog_light_color = Color(0.75, 0.8, 0.85); e.fog_density = 0.0005
	env.environment = e; add_child(env); env.name = "Env"
	sun = DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-48, -35, 0); sun.light_energy = 1.2; sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0; sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS; add_child(sun)   # (shadows only near you: the phone)


# ---------------------------------------------------------------- you (the official: black gat, lacquer mask; no faces)

func _blk(parent: Node3D, size: Vector3, at: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = size; mi.mesh = b; mi.material_override = m; mi.position = at; parent.add_child(mi); return mi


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
	map_b = _button(cl, "지도\nmap", 16, Vector2(116, 52)); map_b.pressed.connect(func(): view.toggle_map())
	ride_b = _button(cl, "말 타기\nride", 16, Vector2(116, 52)); ride_b.pressed.connect(func(): view.toggle_ride())
	log_b = _button(cl, "기록
log", 16, Vector2(116, 52)); log_b.pressed.connect(func(): notes.toggle_log())   # the notes so far (at 20× they go by fast)
	speed_b = _button(cl, "1×", 22, Vector2(116, 52))   # (while developing: run the site 1×, 10× or 20× as fast)
	speed_b.pressed.connect(func():
		Engine.time_scale = {1.0: 10.0, 10.0: 20.0}.get(Engine.time_scale, 1.0); speed_b.text = "%d×" % int(Engine.time_scale))
	reset_b = _button(cl, "RESET", 20, Vector2(116, 52))   # (while developing: start the site over; tap twice)
	reset_b.pressed.connect(func():
		if reset_b.text == "RESET": reset_b.text = "SURE?\ntap again"; reset_b.add_theme_font_size_override("font_size", 16); get_tree().create_timer(6.0, true, false, true).timeout.connect(func(): if is_instance_valid(reset_b): reset_b.text = "RESET"; reset_b.add_theme_font_size_override("font_size", 20))
		else: reset_game())
	var rt := PanelContainer.new(); rt.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(16, 4, 16, 4))); rt.position = Vector2(20, 112); rt.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(rt)
	notes = Notes.new(); notes.name = "Notes"; add_child(notes); notes.setup(cl, _sb)   # the notes, the log, the next-step line, the work list
	res_l = Label.new(); res_l.add_theme_font_size_override("font_size", 22); res_l.add_theme_color_override("font_color", Color(0.56, 0.16, 0.12)); res_l.add_theme_font_override("font", F_SONG); rt.add_child(res_l)
	_prep_bar(cl)
	box = TalkBox.new()
	order_talk = OrderTalk.new(); order_talk.name = "OrderTalk"; add_child(order_talk); order_talk.setup(box, S, treasury, notes)
	order_talk.given.connect(func(): dirty_save = true)
	groundworks = Groundworks.new(); groundworks.name = "Groundworks"; groundworks.crew = crew; add_child(groundworks)
	groundworks.setup(ground, stores, treasury, notes, order_talk, view, box, S, told, _mat)
	groundworks.changed.connect(func(): dirty_save = true)
	groundworks.marks_changed.connect(_cost_text)
	groundworks.ordered.connect(func(kind: String, n: int, burn: bool): orders.append({"kind": kind, "total": n, "done": 0, "burn": burn, "at_done": 0}))
	groundworks.cell_done.connect(_order_done)
	groundworks.work_ordered.connect(crew.wake)
	plan = Planning.new(); plan.name = "Planning"; plan.notes = notes; plan.treasury = treasury; plan.stores = stores; plan.ground = ground; plan.view = view; plan.groundworks = groundworks; add_child(plan); plan.setup(cl, bar, S, box, told, _button, _sb, F_SONG)
	plan.changed.connect(func(): dirty_save = true)
	construction = Construction.new(); construction.name = "Construction"; construction.notes = notes; construction.treasury = treasury; construction.stores = stores; construction.ground = ground; construction.crew = crew; add_child(construction); construction.setup(plan, S, box, func(k: String, c: Color) -> Material: return mats[k] if mats.has(k) else _mat(k, c), _blk)
	plan.construction = construction
	construction.changed.connect(func(): dirty_save = true)
	construction.picks_changed.connect(_cost_text)
	construction.ordered.connect(func(kind: String, n: int, burn: bool):
		told.built_any = true; orders.append({"kind": kind, "total": n, "done": 0, "burn": burn, "at_done": 0}))
	construction.unit_done.connect(_order_done)
	fps_l = Label.new(); fps_l.add_theme_font_size_override("font_size", 20); fps_l.add_theme_color_override("font_color", Color(1, 1, 1))   # (while developing: how fast it runs)
	fps_l.add_theme_color_override("font_outline_color", Color(0, 0, 0)); fps_l.add_theme_constant_override("outline_size", 5); fps_l.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(fps_l)
	cl.add_child(box); construction.order_talk = order_talk   # (the box goes on top of everything)
	get_viewport().size_changed.connect(_layout); _layout()


func _layout() -> void:
	var r := get_viewport().get_visible_rect().size
	fps_l.position = Vector2(r.x - 250, 22)
	notes.layout(r)
	menu_b.position = Vector2(r.x - 130, 10); map_b.position = Vector2(r.x - 130, 72); ride_b.position = Vector2(r.x - 130, 134); reset_b.position = Vector2(r.x - 130, 196); speed_b.position = Vector2(r.x - 130, 258); log_b.position = Vector2(r.x - 130, 320)
	bar.position = Vector2(0, r.y - 120); bar.size = Vector2(r.x, 120)
	var x := maxf(124.0, (r.x - (TOOLS.size() * 124 - 4 + 14 + 150 + 16 + 220)) / 2.0)   # (right of the plan / work switch)
	for k in TOOLS: tool_bs[k].position = Vector2(x, 12); x += 124
	x += 10; cost_l.position = Vector2(x, 10); x += 150 + 16
	order_b.position = Vector2(x, 12)
	if plan != null: plan.layout(r)


func _on_map_toggled(on: bool) -> void:   # the map opened or closed: the bars, the plants, the plan, the foreman's hello
	map_b.text = "돌아가기\nback" if on else "지도\nmap"
	ground.show_all_plants(on)   # every tree shows on the map
	sun.shadow_enabled = not on
	groundworks.redraw_soon()
	if not on: tool = ""; _tool_marks()
	bar.visible = on and not plan.on
	plan.show_bar(on); plan.redraw()
	if on and not told.has("intro"): told.intro = true; box.say(S.intro, "", S.gloss, Callable())
func _unhandled_input(e: InputEvent) -> void:   # a touch: the plan's tools first, then two-finger gestures (the view's), then the work tools; what's left moves the view
	if view.map_view and plan.input(e): return
	if view.gesture(e): painting = false; return   # (two fingers: zoom and slide, never paint)
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if box.visible: return
		if view.map_view and tool == "build" and view.touches.size() < 2:   # building: tap stretches of the plan to pick them
			if e.pressed: construction.toggle_pick(e.position)
			return
		if view.map_view and tool != "" and view.touches.size() < 2:   # painting: press, drag, let go
			painting = e.pressed
			if e.pressed and groundworks.paint_at(e.position, tool): painting = false
			return
	elif e is InputEventMouseMotion and painting and view.map_view and tool != "" and tool != "build" and view.touches.size() < 2:
		if groundworks.paint_at(e.position, tool): painting = false
		return
	view.pointer(e)
func _process(dt: float) -> void:
	view.tick(dt)
	var k := ground.kind_at(view.player.position.x, view.player.position.z)
	crew.tick(dt)
	groundworks.tick(dt)
	construction.tick(dt)
	fps_l.text = "FPS %d" % Engine.get_frames_per_second()
	notes.tick(dt)
	jobs_t -= dt
	if jobs_t <= 0.0: jobs_t = 0.25; _jobs()
	next_t -= dt
	if next_t <= 0.0: next_t = 0.5; notes.set_next("다음 · next:  " + _next_step())
	save_t += dt
	if save_t > 5.0:   # every few seconds, if anything changed
		save_t = 0.0
		if dirty_save: save_game()
	var waiting := stores.logs_on_piles() + crew.logs_carried()
	res_l.text = "돈 %s냥 · 쌀 %s섬 · 목재 %d · 흙 %d" % [Treasury.fmt(treasury.money()), Treasury.fmt(treasury.rice()), stores.timber(), stores.earth()] + ("  (+%d to haul)" % (waiting * int(S.timber_per_pine)) if waiting > 0 else "")
	ground_l.text = "%s · %s" % [ground.GROUND[k][0], ground.GROUND[k][1]]


# ---------------------------------------------------------------- site prep (the user's design): paint on the map, order in Korean, the crew clears and digs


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
	var n: Dictionary = groundworks.marked() if groundworks != null else {}
	var lines: Array = []
	for k in n:
		if n[k] > 0: lines.append("%s %d칸 · %s냥" % [String(Groundworks.NAMES[k]).split(" · ")[0], n[k], Treasury.fmt(groundworks.cost(k))])
	if construction != null and construction.has_picks(): lines.append("쌓기 %s\n%s냥" % [construction.picks_text(), Treasury.fmt(construction.picked_cost())])
	cost_l.text = "\n".join(lines) if not lines.is_empty() else "칠한 곳 없음\nnothing marked"
	cost_l.add_theme_font_size_override("font_size", 17)


func _find_work(w: Dictionary) -> void:   # a worker is free: ground jobs first, then hauling logs to the yard, then building; otherwise home
	if groundworks.busy():
		if not groundworks.take_task(w, (w.node as Node3D).position): crew.go_home(w)
		return
	if crew.fetch_logs(w) or construction.assign(w): return
	crew.go_home(w)


func _order() -> void:   # what's marked, said to the foreman: the verb, then the ending
	if box.double_tap(): return   # (a fast second tap on 다음 that landed here as the box closed)
	if tool == "build" or (not groundworks.has_marks() and construction.has_picks()): construction.order(); return
	groundworks.order(tool)


func _order_done(kind: String) -> void:   # one cell of this kind finished: count it on its order
	for o in orders:
		if o.kind == kind and int(o.done) < int(o.total):
			o.done += 1
			if int(o.done) == int(o.total):
				o.at_done = Time.get_ticks_msec()
				notes.announce("✓ Done: %s (%d %s)%s" % [String(JOB_EN[kind]).split(" · ")[1], o.total, "sections" if kind == "build" else ("loads" if kind in ["gate", "tower", "floodgate"] else "cells"), ", no timber (burned)" if o.burn else ""])
			return


func _jobs() -> void:   # the work list's rows, from the jobs under way (Notes shows them)
	var now := Time.get_ticks_msec()
	orders = orders.filter(func(o): return int(o.get("at_done", 0)) == 0 or now - int(o.at_done) < 5000)
	var rows: Array = []
	for o in orders: rows.append([("✓ " if int(o.done) >= int(o.total) else "") + "%s  %d / %d" % ["태우기 · burning brush & trees (no timber)" if o.get("burn", false) else JOB_EN[o.kind], o.done, o.total], float(o.done) / maxf(float(o.total), 1.0), false])
	var waiting := stores.logs_on_piles() + crew.logs_carried()
	if waiting > 0: rows.append(["목재 운반 · logs waiting to be hauled to the yard: %d" % (waiting * int(S.timber_per_pine)), -1.0, false])
	var at_piles := 0; var on_carts := 0
	var wood_at := 0
	for j in construction.jobs:
		if j.has("part") and construction.state_of(j.part).stage == "wood": wood_at += int(construction.state_of(j.part).stone)
		else: at_piles += int(construction._b(j).stone)
		on_carts += maxi(int(j.due), 0)
	if not construction.jobs.is_empty(): rows.append(["돌 · stone at the work: %d loads%s%s" % [at_piles, (", timber waiting for pavilions: %d" % wood_at) if wood_at > 0 else "", (", %d more on the ox carts" % on_carts) if on_carts > 0 else ""], -1.0, false])
	if construction.has_picks(): rows.append(["쌓기 · picked to build, not ordered yet: %s" % construction.picks_en(), -1.0, false])
	notes.set_rows(rows + groundworks.rows())


func _next_step() -> String:   # what to do now, so there's never a dead end
	if plan.walls.is_empty(): return "지도 → 설계 → 성벽: 성벽을 그리세요 · draw the walls on the map (Plan)"
	if groundworks.has_marks(): return "지도 → 명령하기: 칠한 일을 시키세요 · give the marked jobs (Order)"
	if groundworks.busy() or groundworks.packing() or not stores.piles.is_empty(): return "일꾼들이 일하는 중 · the crew is working"
	var fp: Dictionary = plan.footprint()
	if fp.keys().any(func(i): return not ground.kind_of(i) in ["d", "p", "x"]): return "설계 → 검토 → 이대로 파기: 석수에게 보이세요 · show the stonemason the plan (Review), then mark the trench"
	if fp.keys().any(func(i): return ground.kind_of(i) == "x"): return "물 빼기: 물 찬 곳을 빼세요 · drain the flooded pits"
	if fp.keys().any(func(i): return ground.kind_of(i) == "d") and not told.has("built_any"): return "다지기: 판 곳을 다지세요 · pack the trench (or build on it unpacked, and it cracks)"
	var left := 0; var all := 0
	for w in plan.walls:
		for k in plan.seg_count(w):
			all += 1
			if not construction.state_of(w.segs[k]).get("state", "") in ["done", "cracked", "building"]: left += 1
	var gates: Array = plan.parts.filter(func(p): return p.kind in ["gate", "tower", "floodgate"]); var g_left: int = gates.filter(func(p): return not construction.state_of(p).get("state", "") in ["done", "cracked", "building"]).size()
	if left > 0 or g_left > 0: return "쌓기 → 고르고 명령하기 · Build: pick stretches, gates, towers or floodgates on the map, then Order (%d of %d stretches, %d of %d gates, towers and floodgates left)" % [left, all, g_left, gates.size()]
	return "성이 다 섰습니다 · the walls, gates, towers and floodgates are all up"


# ---------------------------------------------------------------- saving: the site as you left it (the user: "every time I leave, my progress resets")

func _read_save() -> Dictionary:
	if not FileAccess.file_exists(save_path): return {}
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	return got if got is Dictionary else {}


func save_game() -> void:
	dirty_save = false
	var gs: Dictionary = ground.to_save(); var vs: Dictionary = view.to_save(); var ws: Dictionary = groundworks.to_save()
	var carrying := 0   # (logs on someone's back go back on the first pile, or into the timber)
	var st: Dictionary = stores.to_save(); var ps: Array = st.piles
	if ps.is_empty(): carrying = crew.logs_carried()
	else: ps[0].logs += crew.logs_carried()
	var d := {"money": treasury.money(), "rice": treasury.rice(), "timber": int(st.timber) + carrying * int(S.timber_per_pine), "changed": gs.changed, "cut": gs.cut, "queued": ws.queued, "painted": ws.painted,
		"piles": ps, "plan": plan.to_save(), "built": construction.to_save(), "floods": ws.floods, "earth": st.earth, "mounds": st.mounds, "told": told.keys().filter(func(k): return k != "burn_pending"), "player": vs.player, "horse": vs.horse, "riding": vs.riding}
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(d))


func _restore(sv: Dictionary) -> void:   # after the land and plants are built: take away what was cut, put back the money, the jobs, where you were
	if sv.is_empty(): return
	treasury.from_save(sv); stores.from_save(sv)
	ground.load_cut(sv.get("cut", []))
	for k in sv.get("told", []): told[k] = true
	view.from_save(sv)
	plan.from_save(sv.get("plan", {}))
	construction.from_save(sv)
	groundworks.from_save(sv)
	if groundworks.busy() or not stores.piles.is_empty(): crew.wake()


func _notification(what: int) -> void:   # leaving: to the menu, the app sent to the background, or closed
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT] and view.player != null and not reloaded:
		save_game()


func _exit_tree() -> void:   # off to the menu
	Engine.time_scale = 1.0   # (the speed-up is only for the site)
	if view.player != null and not reloaded: save_game()


func reset_game() -> void:   # (while developing) start the site over
	if FileAccess.file_exists(save_path): DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	reloaded = true   # (so leaving doesn't save it straight back)
	get_tree().reload_current_scene()
