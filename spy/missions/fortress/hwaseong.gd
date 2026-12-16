extends Node3D
## Hwaseong, the site (the user's design: the map comes first). It sets up the site's systems and connects them; it
## keeps what only the whole site sees: the screen's buttons and labels, which way a touch goes, what a free worker does
## next, the work list and the next-step line (they read every system), and the save file (each system writes its own
## part of it). See README.md here for the map of who owns what. The tests are in hwaseong_test.gd.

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
const WorkBar = preload("res://missions/fortress/work_bar.gd")
const Effects = preload("res://missions/fortress/effects.gd")
const Bench = preload("res://missions/fortress/bench.gd")
const Letters = preload("res://missions/fortress/letters.gd")
const LetterView = preload("res://missions/fortress/letter_view.gd")
const Plea = preload("res://missions/fortress/plea.gd")
const KingsOrders = preload("res://missions/fortress/kings_orders.gd")
const Calendar = preload("res://missions/fortress/calendar.gd")
var calendar: Calendar                     # the date, and the site's clock (calendar.gd)
var date_l: Label
const War = preload("res://missions/fortress/war.gd")
const Injuries = preload("res://missions/fortress/injuries.gd")
const Roads = preload("res://missions/fortress/roads.gd")
const Weather = preload("res://missions/fortress/weather.gd")
const RoyalVisit = preload("res://missions/fortress/royal_visit.gd")
const Town = preload("res://missions/fortress/town.gd")
const BattleView = preload("res://missions/fortress/battle_view.gd")
const DebugTools = preload("res://missions/fortress/debug_tools.gd")
var debug: DebugTools                      # (while developing) shortcuts to try any part of the game, on a save of their own (debug_tools.gd)
var war: War                               # the attacks: the generals' warnings, the fights, the big attack (war.gd)
var injuries: Injuries                     # workers hurt: falls, floods, wounds, sickness; days off (injuries.gd)
var royal: RoyalVisit                      # the King's visits: mid-build and at 완공; the walk with him, his judgement (royal_visit.gd)
var weather: Weather                       # each day's weather, the seasons: rain, snow, frozen ground, the monsoon (weather.gd)
var roads: Roads                           # roads: drawn, built from the mounds' earth, faster going for carts and crew (roads.gd)
var town: Town                             # the people living inside the walls (town.gd)
var battle_view: BattleView                # an attack, seen from above (battle_view.gd)
var hire_b: Button
var rest_b: Button
var skip_b: Button
var end_pc: PanelContainer                 # the end: the fortress held, or it fell
var kings_orders: KingsOrders              # the King's orders and how far they're met (kings_orders.gd)
var orders_b: Button
var C: Dictionary = Lines.data("court")         # the council: the King's budget
var plea: Plea                             # riding to court to plead for more money (plea.gd; the plea itself is in court.gd)
var court_b: Button
var rice_b: Button
var rice_pc: PanelContainer                # buying rice: how many sacks
var worked_s := 0.0                        # (tester) worker-seconds on the job, to size how much rice they eat
var letters: Letters                       # what workers told you, your letters to Henry in America, the firm's money there (letters.gd)
var letter_view: LetterView                # the letter screen (letter_view.gd)
var letter_b: Button
var effects: Effects                       # fire, and stones falling when something collapses (effects.gd)
var work: WorkBar                          # the work tools at the bottom of the map (work_bar.gd)
var construction: Construction              # building: picking, ordering, the work, the records of what's built (construction.gd)
var plan: Planning                          # planning the fortress: walls, gates, towers, floodgates (planning.gd)
var log_b: Button
var res_l: Label
var res_tag: PanelContainer                 # the tag at the top left: the date, money, rice, timber, earth
var treasury: Treasury                     # money and rice (treasury.gd)
var view: MapPlayer                        # the camera, the map, gestures, you and the horse (map_player.gd)
var ground: Ground                         # the land: heights, cells, plants, the stream (ground.gd)
var stores: Stores                         # timber and the yard, log piles, earth and its mounds (stores.gd)
var told := {}
var crew: Crew                             # the workers and the foreman (crew.gd)
var box: TalkBox
var sun: DirectionalLight3D
var save_path := "user://hwaseong_save.json"
var reloaded := false                      # (tester) a second copy, made only to check the save loads
var dirty_save := false
var reset_b: Button
var speed_b: Button
var save_t := 0.0
var fps_l: Label
var groundworks: Groundworks                # marking, ordering and finishing the ground jobs; packing teams; floods (groundworks.gd)
var order_talk: OrderTalk                     # calling orders out to the foreman in Korean (order_talk.gd)
var notes: Notes                           # the notes at the top, the log, the next-step line, the work list (notes.gd)
var jobs_t := 0.0
var next_t := 0.0
var done_lines := {}                        # the foreman's 'it's done' lines (site.json done_lines): while one's up the site runs tenfold slower
var general_up := false                     # the general's warning is being said: the site waits for it
var idle_t := 0.0                          # (real seconds nobody's been working: the next-step line comes up after a few)
var test := false
var map_b: Button
var ride_b: Button
var menu_b: Button
var mats := {}
var F_SONG: Font = load("res://fonts/SongMyung-Regular.ttf")
var F_GOWUN: Font = load("res://fonts/GowunBatang-Regular.ttf")


func _ready() -> void:
	treasury = Treasury.new(); treasury.name = "Treasury"; add_child(treasury)
	calendar = Calendar.new(); calendar.name = "Calendar"; add_child(calendar)
	test = "--hwaseongtest" in OS.get_cmdline_user_args() and not reloaded
	if test or reloaded: save_path = "user://hwaseong_test_save.json"
	elif DebugTools.on: save_path = DebugTools.SAVE
	if test and FileAccess.file_exists(save_path): DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))   # (each test starts clean)
	var benching: bool = FileAccess.file_exists("user://bench.json") and not test   # (measuring on the phone: bench.gd, on a copy of the save)
	if benching:
		if FileAccess.file_exists(save_path): DirAccess.copy_absolute(ProjectSettings.globalize_path(save_path), ProjectSettings.globalize_path("user://bench_save.json"))
		save_path = "user://bench_save.json"; reloaded = true   # (reloaded: leaving doesn't save over anything)
	var t0 := Time.get_ticks_usec()
	var sv: Dictionary = _read_save()   # (what you'd done last time: the ground first, so the land is built with it)
	var t1 := Time.get_ticks_usec(); _sky()
	ground = Ground.new(); ground.name = "Ground"; add_child(ground); ground.setup(_mat, sv.get("changed", {}))
	effects = Effects.new(); effects.name = "Effects"; add_child(effects); effects.setup(ground.height_at)
	var t2 := Time.get_ticks_usec()
	stores = Stores.new(); stores.name = "Stores"; add_child(stores)
	stores.setup(ground.height_at, func(k: String, c: Color) -> Material: return mats[k] if mats.has(k) else _mat(k, c), _blk, int(S.timber_per_pine))
	view = MapPlayer.new(); view.name = "View"; add_child(view)
	view.setup(ground, ($Env as WorldEnvironment).environment, _mat, _blk, _ball)
	crew = Crew.new(); crew.name = "Crew"; add_child(crew); crew.setup(ground, stores, S, _mat, _blk, _ball)
	_hud()
	view.map_toggled.connect(_on_map_toggled); view.zoomed.connect(func(): if view.map_view: plan.look.draw_handles())
	view.ride_changed.connect(func(t: String): ride_b.text = t)
	view.taps_walk = func() -> bool: return not view.map_view   # (on the map a tap picks things; it never moves you there)
	treasury.set_amounts(int(C.money), int(C.rice))   # (the King's budget, from the council; a save replaces it below)
	treasury.wage_per = int(S.rice.wage_per); treasury.price = int(S.rice.price)
	crew.notes = notes; crew.find_work = _find_work
	crew.work_waiting = func() -> bool: return treasury.rice() > 0 and (groundworks.wants_hands() or (not groundworks.busy() and (construction.has_work() or roads.has_work())))
	crew.changed.connect(func(): dirty_save = true)
	var t3 := Time.get_ticks_usec()
	_restore(sv)
	view.place_camera()
	treasury.changed.connect(_money_line); stores.changed.connect(_money_line); _money_line()
	calendar.day_passed.connect(_date_line); _date_line(); _war_buttons()
	war.start()
	if benching: var bench := Bench.new(); bench.name = "Bench"; bench.site = self; add_child(bench)
	var ms := func(a: int, b: int) -> float: return (b - a) / 1000.0
	print("load: save file %.0f ms, land %.0f, plants %.0f, sky/effects %.0f, systems and screen %.0f, restoring the save %.0f; all %.0f ms" % [ms.call(t0, t1), ground.build_ms.land, ground.build_ms.plants, ms.call(t1, t2) - ground.build_ms.land - ground.build_ms.plants, ms.call(t2, t3), ms.call(t3, Time.get_ticks_usec()), ms.call(t0, Time.get_ticks_usec())])   # (on the phone it's in the log: adb logcat)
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
	var mi := MeshInstance3D.new(); var s := SphereMesh.new(); s.radius = r; s.height = r * 2; s.radial_segments = 12; s.rings = 6; mi.mesh = s; mi.material_override = m   # (12 × 6: the default 64 × 32 is 4,000 triangles a head)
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
	menu_b = _button(cl, "MENU", 22, Vector2(116, 52)); menu_b.pressed.connect(func(): get_tree().change_scene_to_file("res://gui/menu.tscn"))
	map_b = _button(cl, "지도\nmap", 16, Vector2(116, 52)); map_b.pressed.connect(func(): view.toggle_map())
	ride_b = _button(cl, "말 타기\nride", 16, Vector2(116, 52)); ride_b.pressed.connect(func(): view.toggle_ride())
	log_b = _button(cl, "기록
log", 16, Vector2(116, 52)); log_b.pressed.connect(func(): notes.toggle_log())   # the notes so far (at 20× they go by fast)
	speed_b = _button(cl, "1×", 22, Vector2(116, 52))   # (while developing: run the site 1×, 10× or 20× as fast)
	speed_b.pressed.connect(func(): _speed({1.0: 10.0, 10.0: 20.0}.get(Engine.time_scale, 1.0)))
	reset_b = _button(cl, "RESET", 20, Vector2(116, 52))   # (while developing: start the site over; tap twice)
	reset_b.pressed.connect(func():
		if reset_b.text == "RESET": reset_b.text = "SURE?\ntap again"; reset_b.add_theme_font_size_override("font_size", 16); get_tree().create_timer(6.0, true, false, true).timeout.connect(func(): if is_instance_valid(reset_b): reset_b.text = "RESET"; reset_b.add_theme_font_size_override("font_size", 20))
		else: reset_game())
	var rt := PanelContainer.new(); res_tag = rt; rt.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(16, 4, 16, 4))); rt.position = Vector2(20, 14); rt.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(rt)   # (money, rice, timber, earth: the one tag always up)
	notes = Notes.new(); notes.name = "Notes"; add_child(notes); notes.setup(cl, _sb)   # the notes, the log, the next-step line, the work list
	var rcol := VBoxContainer.new(); rcol.add_theme_constant_override("separation", 0); rcol.mouse_filter = Control.MOUSE_FILTER_IGNORE; rt.add_child(rcol)
	date_l = Label.new(); date_l.add_theme_font_size_override("font_size", 18); date_l.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); date_l.add_theme_font_override("font", F_SONG); rcol.add_child(date_l)   # (the date: 1794년 2월 28일)
	res_l = Label.new(); res_l.add_theme_font_size_override("font_size", 22); res_l.add_theme_color_override("font_color", Color(0.56, 0.16, 0.12)); res_l.add_theme_font_override("font", F_SONG); rcol.add_child(res_l)
	work = WorkBar.new(); work.name = "WorkBar"; cl.add_child(work)   # (set up below, once what it orders is up; on the screen now, under the plan's switch)
	box = TalkBox.new()
	order_talk = OrderTalk.new(); order_talk.name = "OrderTalk"; add_child(order_talk); order_talk.setup(box, S, treasury, notes)
	order_talk.given.connect(func(): dirty_save = true)
	groundworks = Groundworks.new(); groundworks.name = "Groundworks"; groundworks.crew = crew; groundworks.effects = effects; add_child(groundworks)
	groundworks.setup(ground, stores, treasury, notes, order_talk, view, box, S, told, _mat)
	groundworks.changed.connect(func(): dirty_save = true)
	groundworks.work_ordered.connect(crew.wake)
	plan = Planning.new(); plan.name = "Planning"; plan.notes = notes; plan.treasury = treasury; plan.stores = stores; plan.ground = ground; plan.view = view; plan.groundworks = groundworks; add_child(plan); plan.setup(cl, work, S, box, told, _button, _sb, F_SONG)
	plan.changed.connect(func(): dirty_save = true)
	construction = Construction.new(); construction.name = "Construction"; construction.notes = notes; construction.treasury = treasury; construction.stores = stores; construction.ground = ground; construction.crew = crew; construction.effects = effects; add_child(construction); construction.setup(plan, S, box, func(k: String, c: Color) -> Material: return mats[k] if mats.has(k) else _mat(k, c), _blk)
	plan.construction = construction
	roads = Roads.new(); roads.name = "Roads"; roads.stores = stores; roads.crew = crew; roads.treasury = treasury; roads.notes = notes; roads.order_talk = order_talk; roads.view = view; add_child(roads); roads.setup(S.roads, S, ground)
	roads.changed.connect(func(): dirty_save = true); plan.roads = roads; construction.roads = roads
	crew.road_speed = roads.speed_at
	construction.changed.connect(func(): dirty_save = true)
	construction.ordered.connect(func(): told.built_any = true)
	letters = Letters.new(); letters.name = "Letters"; add_child(letters); letters.setup(box, notes, S.gloss)
	groundworks.happened.connect(letters.heard); construction.happened.connect(letters.heard)
	construction.happened.connect(func(ev: String): if ev in ["shed_built", "fell", "washed_out"]: _housing.call_deferred())   # (a shed up, or one gone: once its record says so)
	letters.changed.connect(func(): dirty_save = true; _letter_text())
	letter_b = _button(cl, "편지\nletter", 16, Vector2(116, 52)); letter_b.pressed.connect(func(): letter_view.open())
	plea = Plea.new(); plea.name = "Plea"; add_child(plea); plea.setup(treasury, construction.left_to_build, int(C.money), func() -> float: return calendar.clock)
	plea.changed.connect(func(): dirty_save = true)
	court_b = _button(cl, "입궐\ncourt", 16, Vector2(116, 52)); court_b.pressed.connect(go_to_court)   # (ride to Hanyang to plead for money)
	rice_b = _button(cl, "쌀 사기\nbuy rice", 16, Vector2(116, 52)); rice_b.pressed.connect(func(): rice_pc.visible = not rice_pc.visible; _place_rice())
	orders_b = _button(cl, "어명\nKing's orders", 15, Vector2(116, 52)); orders_b.pressed.connect(func(): kings_orders.toggle())
	_rice_panel(cl)
	fps_l = Label.new(); fps_l.add_theme_font_size_override("font_size", 20); fps_l.add_theme_color_override("font_color", Color(1, 1, 1))   # (while developing: how fast it runs)
	fps_l.add_theme_color_override("font_outline_color", Color(0, 0, 0)); fps_l.add_theme_constant_override("outline_size", 5); fps_l.mouse_filter = Control.MOUSE_FILTER_IGNORE; cl.add_child(fps_l)
	work.roads = roads; work.setup(_button, _sb, groundworks, construction, view, box); roads.picks_changed.connect(work.cost_text)
	cl.add_child(box); construction.order_talk = order_talk   # (the box goes on top of everything)
	rice_pc.move_to_front()   # (but the rice you opened stays over it: the playtest's buys went into the box that came up over the panel)
	letter_view = LetterView.new(); letter_view.name = "LetterView"; cl.add_child(letter_view); letter_view.setup(letters, _sb, _button)   # (over the box: you write while it waits)
	kings_orders = KingsOrders.new(); kings_orders.name = "KingsOrders"; cl.add_child(kings_orders); kings_orders.setup(plan, construction, _sb, _button)
	town = Town.new(); town.name = "Town"; add_child(town); town.setup(S.war.settlers, _market_inside)
	town.changed.connect(func(): dirty_save = true; _date_line())
	war = War.new(); war.name = "War"; add_child(war); war.setup(S.war, calendar, plan, construction, treasury, plea, town, crew, box, notes, S.gloss)
	war.held_off = test   # (the tests start each fight themselves)
	war.changed.connect(func(): dirty_save = true; _war_buttons())
	war.happened.connect(letters.heard)
	for path in S.done_lines:
		var v: Variant = S
		for k in String(path).split("."): v = v[k]
		done_lines[v] = true
	war.happened.connect(func(ev: String): if ev == "warned": general_up = true; _speed(1.0))   # (the general rides in: back to 1×, and the site waits on his word)
	war.fight.connect(_on_fight); war.ended.connect(_on_end)
	injuries = Injuries.new(); injuries.name = "Injuries"; add_child(injuries); injuries.setup(S.injuries, crew, treasury, calendar, box, S.gloss, float(S.rice.eat_per_hour) * Calendar.DAY / 3600.0)
	injuries.changed.connect(func(): dirty_save = true); injuries.held_off = test
	weather = Weather.new(); weather.name = "Weather"; weather.treasury = treasury; weather.stores = stores; weather.crew = crew; weather.groundworks = groundworks; weather.construction = construction; weather.injuries = injuries; weather.ground = ground; add_child(weather)
	weather.setup(S.weather, calendar, box, S.gloss, sun); weather.held_off = test; groundworks.frozen = weather.frozen
	weather.changed.connect(func(): dirty_save = true; _date_line())
	construction.set_load.connect(injuries.fell); groundworks.flooded.connect(injuries.flooded); war.got_inside.connect(injuries.wounded)
	calendar.day_passed.connect(func(): weather.new_day(); injuries.new_day(); town.new_day(); war.new_day(); royal.new_day(); _war_buttons())
	crew.changed.connect(_war_buttons)
	battle_view = BattleView.new(); battle_view.name = "BattleView"; cl.add_child(battle_view); battle_view.setup(ground.ground_tex, Vector2(ground.W, ground.H) * ground.STEP, _sb, _button, F_SONG)
	battle_view.closed.connect(func(): get_tree().paused = false; war.settle())
	hire_b = _button(cl, "일꾼 구하기\nhire", 15, Vector2(116, 52)); hire_b.pressed.connect(_hire)
	rest_b = _button(cl, "쉬는 날\nday off", 15, Vector2(116, 52)); rest_b.pressed.connect(_rest)
	skip_b = _button(cl, "건너뛰기\nskip ahead", 15, Vector2(116, 52)); skip_b.pressed.connect(func(): war.skip_ahead())
	royal = RoyalVisit.new(); royal.name = "RoyalVisit"; royal.calendar = calendar; royal.notes = notes; royal.treasury = treasury; royal.plea = plea; royal.kings_orders = kings_orders; royal.plan = plan; royal.construction = construction; royal.view = view
	royal.mat = func(k: String, c: Color) -> Material: return _mat(k, c)
	royal.blk = _blk; royal.ball = _ball; add_child(royal); royal.setup(S.royal, box, S.gloss); royal.held_off = test; kings_orders.extra = royal.orders
	royal.changed.connect(func(): dirty_save = true); royal.started.connect(func(): if view.map_view: view.toggle_map()); royal.started.connect(_speed.bind(1.0))
	kings_orders.finish = func(): war.declare_finished(); royal.at_finish()
	kings_orders.is_finished = func() -> bool: return war.finished
	var orders_again := func(): if kings_orders.visible: kings_orders.show_list()
	construction.changed.connect(orders_again); plan.changed.connect(orders_again)
	debug = DebugTools.new(); debug.name = "Debug"; cl.add_child(debug); debug.setup(self)
	get_viewport().size_changed.connect(_layout); _layout()


func _layout() -> void:
	var r := get_viewport().get_visible_rect().size
	fps_l.position = Vector2(r.x - 250, 22)
	notes.layout(r, res_tag.position.y + res_tag.get_combined_minimum_size().y + 4)   # (the jobs tab and the next-step line under the tag, not over its money line)
	menu_b.position = Vector2(r.x - 130, 10); map_b.position = Vector2(r.x - 130, 72); ride_b.position = Vector2(r.x - 130, 134); reset_b.position = Vector2(r.x - 130, 196); speed_b.position = Vector2(r.x - 130, 258); log_b.position = Vector2(r.x - 130, 320); letter_b.position = Vector2(r.x - 130, 382); court_b.position = Vector2(r.x - 130, 444); rice_b.position = Vector2(r.x - 130, 506); orders_b.position = Vector2(r.x - 256, 506); hire_b.position = Vector2(r.x - 256, 444); skip_b.position = Vector2(r.x - 256, 382); rest_b.position = Vector2(r.x - 256, 320)
	kings_orders.layout(r)
	_place_rice()
	letter_view.layout(r); debug.layout(r)
	work.layout(r)
	if plan != null: plan.layout(r)


func _on_map_toggled(on: bool) -> void:   # the map opened or closed: the bars, the plants, the plan, the foreman's hello
	map_b.text = "돌아가기\nback" if on else "지도\nmap"
	ground.show_all_plants(on)   # every tree shows on the map
	sun.shadow_enabled = not on
	groundworks.redraw_soon()
	if not on: work.put_down()
	work.visible = on and not plan.on
	plan.show_bar(on); plan.redraw(); roads.redraw()
	if on and not told.has("intro"): told.intro = true; box.say(S.intro, "", S.gloss, Callable())
func _unhandled_input(e: InputEvent) -> void:   # a touch: the plan's tools first, then two-finger gestures (the view's), then the work tools; what's left moves the view
	if letter_view.visible: return   # (writing a letter: the site waits)
	if view.map_view and plan.input(e): return
	if view.gesture(e): work.stop_painting(); return   # (two fingers: zoom and slide, never paint)
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and box.visible: return   # (the talk box is up: taps are for it)
	if work.input(e): return   # (a tool in hand: painting, or picking what to build)
	view.pointer(e)
func _process(real_dt: float) -> void:
	view.tick(real_dt)
	if general_up and not box.visible: general_up = false
	var dt := real_dt * (0.0 if general_up or royal.walking() else 0.1 if box.visible and done_lines.has(box.ko_text) else 1.0)   # (the user: a 'done' line slows the site tenfold until you tap it away; the general's warning stops it)
	var wdt := dt * weather.pace()   # (rain, snow and cold slow the work, not the days)
	crew.tick(wdt)
	var at_work := crew.working()
	if at_work > 0 or weather.waiting_out(): calendar.tick(dt)   # (the user: time moves while the workers work; planning, reading and choosing take none; a frozen winter passes)
	weather.follow(view.cam, view.map_view)
	plea.tick()
	treasury.eat(at_work * dt / 3600.0 * float(S.rice.eat_per_hour))   # (the crew at work eats)
	worked_s += at_work * dt
	groundworks.tick(wdt)
	construction.tick(wdt)
	notes.tick(real_dt)
	jobs_t -= real_dt
	if jobs_t <= 0.0: jobs_t = 0.25; _jobs(); _money_line(); fps_l.text = "FPS %d" % Engine.get_frames_per_second()   # (four times a second is plenty: not every frame)
	next_t -= real_dt
	if next_t <= 0.0: next_t = 0.5; notes.set_next("다음 · next:  " + _next_step())
	idle_t = idle_t + real_dt / maxf(Engine.time_scale, 1.0) if _waiting_on_you() else 0.0
	notes.show_next(idle_t > 6.0 and not box.visible)   # (the next-step line only when nothing's being done: then it's up to you)
	save_t += real_dt
	if save_t > 5.0:   # every few seconds, if anything changed
		save_t = 0.0
		if dirty_save: save_game()


# ---------------------------------------------------------------- the crew, the work list, what to do next

func _find_work(w: Dictionary) -> void:   # a worker is free: ground jobs first, then hauling logs to the yard, then building; otherwise home
	if treasury.rice() <= 0:   # no rice: they won't work hungry
		if not notes.is_showing("no_rice"): notes.announce("Out of rice: the workers have stopped and gone back to the camp. Buy rice (쌀 사기) and they'll come back.", true, "no_rice")
		crew.go_home(w); return
	if groundworks.busy():   # (a quarter of the crew at most hauls the logs to the yard: the timber comes in while the cutting and digging go on)
		var haulers := 0.0 if groundworks.team_short() else float(crew.able() % groundworks.team_size()) if groundworks.pack_open() else maxf(1.0, crew.able() / 4.0)   # (packing: whole teams of four first, only the hands left over haul; else a team of three waited forever for a fourth who kept hauling)
		if crew.hauling() < haulers and crew.fetch_logs(w): return   # (the playtest: 176 logs sat by a long cutting job for three months while the build waited for timber)
		if not groundworks.take_task(w, (w.node as Node3D).position): crew.go_home(w)
		return
	if crew.fetch_logs(w) or construction.assign(w) or roads.assign(w): return
	crew.go_home(w)


func _jobs() -> void:   # the work list's rows, from the jobs under way (Notes shows them)
	var rows: Array = groundworks.rows() + construction.rows() + roads.rows()   # (each keeps its own orders; a row's ✕ calls one off)
	var waiting := stores.logs_on_piles() + crew.logs_carried()
	if waiting > 0: rows.append(["목재 운반 · logs waiting to be hauled to the yard: %d" % (waiting * int(S.timber_per_pine)), -1.0, false])
	notes.set_rows(rows)


func _money_line() -> void:   # the tag: money, rice, timber, earth (and logs still to haul); on a change, and four times a second for the hauling
	var waiting := stores.logs_on_piles() + crew.logs_carried()
	res_l.text = "돈 %s냥 · 쌀 %s섬 · 목재 %d · 흙 %d" % [Treasury.fmt(treasury.money()), Treasury.fmt(treasury.rice()), stores.timber(), stores.earth()] + ("  (+%d to haul)" % (waiting * int(S.timber_per_pine)) if waiting > 0 else "")


func _waiting_on_you() -> bool:   # nobody's working: nothing ordered left, no stone or logs moving
	return not groundworks.busy() and not groundworks.packing() and construction.jobs.is_empty() and stores.piles.is_empty() and crew.logs_carried() == 0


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
			if not (construction.standing(w.segs[k]) or construction.state_of(w.segs[k]).get("state", "") == "building"): left += 1
	var gates: Array = plan.parts.filter(func(p): return p.kind in ["gate", "tower", "floodgate", "market"]); var g_left: int = gates.filter(func(p): return not (construction.standing(p) or construction.state_of(p).get("state", "") == "building")).size()
	if left > 0 or g_left > 0: return "쌓기 → 고르고 명령하기 · Build: pick stretches, gates, towers, floodgates or the market on the map, then Order (%d of %d stretches, %d of %d gates, towers, floodgates and markets left)" % [left, all, g_left, gates.size()]
	return "성이 다 섰습니다 · the walls, gates, towers, floodgates and market are all up"


# ---------------------------------------------------------------- saving: the site as you left it (the user: "every time I leave, my progress resets")

func _rice_panel(cl: Control) -> void:   # buy rice from the merchants: a few sizes, at the price a sack
	rice_pc = PanelContainer.new(); rice_pc.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(18, 12, 18, 12))); rice_pc.visible = false; cl.add_child(rice_pc)
	var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 8); rice_pc.add_child(col)
	var l := Label.new(); l.text = "쌀 · rice: %d냥 a sack (섬)" % treasury.price; l.add_theme_font_size_override("font_size", 19); l.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); col.add_child(l)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 10); col.add_child(row)
	for n in [10, 50, 200]:
		var b := _button(row, "%d섬\n%s냥" % [n, Treasury.fmt(n * treasury.price)], 16, Vector2(116, 56))
		b.pressed.connect(func():
			if treasury.buy_rice(n): notes.announce("Bought %d 섬 of rice for %s냥." % [n, Treasury.fmt(n * treasury.price)]); crew.wake(); dirty_save = true
			else: notes.announce("Not enough money for %d 섬 (%s냥)." % [n, Treasury.fmt(n * treasury.price)], true))
	var x := _button(row, "닫기\nclose", 16, Vector2(100, 56)); x.pressed.connect(func(): rice_pc.visible = false)


func _place_rice() -> void:   # left of both button columns, its foot level with 쌀 사기 (measured first: before it's ever shown its size is 0, and it ran off the edge)
	rice_pc.reset_size(); var r := get_viewport().get_visible_rect().size
	rice_pc.position = Vector2(r.x - 266 - rice_pc.size.x, rice_b.position.y + rice_b.size.y - rice_pc.size.y)


func _date_line() -> void:   # the date, and how many live in the town
	var sky := weather.sky_text() if weather != null else ""
	date_l.text = calendar.text() + ("  ·  " + sky if sky != "" else "") + ("  ·  백성 %s명 · townspeople" % Treasury.fmt(town.people) if town.people > 0 else "")
	res_tag.reset_size(); notes.layout(get_viewport().get_visible_rect().size, res_tag.position.y + res_tag.size.y + 4, res_tag.position.x + res_tag.size.x)   # (the notes move right as the tag grows)


func _market_inside() -> bool:   # (the town grows faster once the King's market stands inside the walls)
	return plan.parts.any(func(p): return p.kind == "market" and construction.standing(p) and plan.inside_walls(Vector2(p.x, p.z)))


func _war_buttons() -> void:   # hire (once workers were killed, or a shed has beds), skip ahead (after 완공, until the big attack)
	hire_b.visible = crew.missing() > 0
	skip_b.visible = war.finished and war.outcome == ""
	if skip_b.visible: skip_b.text = "건너뛰기 %d일\nskip ahead" % war.days_left()


func _housing() -> void:   # the sheds standing: where the crew sleeps, and room to hire more
	crew.beds = construction.sheds_up().map(func(p): return [Vector3(p.x, 0, p.z), construction.beds(p)])
	_war_buttons()


func _hire() -> void:   # workers to replace the dead, or for a new shed's beds: you tell the foreman, in Korean
	order_talk.ask(S.jobs.hire, S.jobs.hire.frame, func(v: Dictionary, lines: Array):
		var n := crew.missing(); var cost := n * int(S.war.hire_fee)
		if not v.get("right", false): order_talk.wrong_word(v, cost / 4, lines); return
		if not order_talk.can_pay(cost, lines): return
		treasury.pay(cost); crew.hire(n); crew.wake(); lines.append({"who": OrderTalk.F, "ko": S.yes})
		notes.announce("Hired %d workers, %s냥 to take them on." % [n, Treasury.fmt(cost)]); dirty_save = true; _war_buttons())


func _rest() -> void:   # a day off for the crew: you tell the foreman, in Korean; the day passes at once (time moves only while they work)
	order_talk.ask(S.jobs.rest, S.jobs.rest.frame, func(v: Dictionary, lines: Array):
		if not v.get("right", false): order_talk.wrong_word(v, 30, lines); return
		lines.append({"who": OrderTalk.F, "ko": S.yes}); injuries.rest_day(); calendar.skip(1); dirty_save = true)


func _speed(s: float) -> void:   # the site's speed (1×, 10×, 20×)
	Engine.time_scale = s; speed_b.text = "%d×" % int(s)


func _on_fight(b: RefCounted, title: String) -> void:   # an attack: the site stops while you watch
	_speed(1.0)
	if box.visible: box.hide()
	kings_orders.visible = false; rice_pc.visible = false
	get_tree().paused = true
	battle_view.show_fight(b, title)


func _on_end(won: bool) -> void:   # the big attack is over: the mission is won, or lost
	save_game()
	end_pc = PanelContainer.new(); end_pc.add_theme_stylebox_override("panel", _sb("tag.png", 10, Vector4(30, 20, 30, 20))); end_pc.z_index = 50; battle_view.get_parent().add_child(end_pc)
	var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 14); end_pc.add_child(col)
	var l := Label.new(); l.add_theme_font_size_override("font_size", 26); l.add_theme_font_override("font", F_SONG); l.add_theme_color_override("font_color", Color(0.2, 0.42, 0.16) if won else Color(0.6, 0.1, 0.06))
	l.text = "화성을 지켜냈습니다\nThe fortress held. Mission complete." if won else "화성이 뚫렸습니다\nThe enemy broke in. Mission failed."; col.add_child(l)
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 12); col.add_child(row)
	if not won: var again := _button(row, "처음부터\nstart over", 16, Vector2(116, 52)); again.pressed.connect(reset_game)
	var menu := _button(row, "메뉴\nmenu", 16, Vector2(116, 52)); menu.pressed.connect(func(): get_tree().change_scene_to_file("res://gui/menu.tscn"))
	end_pc.reset_size(); end_pc.position = (get_viewport().get_visible_rect().size - end_pc.size) / 2


func _letter_text() -> void:   # the letter button: how many things you've been told and not written yet
	letter_b.text = "편지 %d\nletter" % letters.waiting.size() if not letters.waiting.is_empty() else "편지\nletter"


func _read_save() -> Dictionary:
	if not FileAccess.file_exists(save_path): return {}
	var got: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	return got if got is Dictionary else {}


func _saved() -> Array:   # every system that keeps something between visits, in the order they load (each saves and loads its own part of the one file)
	return [calendar, treasury, stores, ground, view, plan, construction, groundworks, letters, plea, town, crew, war, order_talk, injuries, roads, weather, royal]


func save_game() -> void:
	dirty_save = false
	var d := {"told": told.keys().filter(func(k): return k != "burn_pending")}
	for s in _saved():
		var part: Dictionary = stores.to_save(crew.logs_carried()) if s == stores else s.to_save()
		for k in part: assert(not d.has(k), "two systems save %s" % k)   # (each key in the file has one owner)
		d.merge(part)
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(d))


func _restore(sv: Dictionary) -> void:   # after the land and plants are built: take away what was cut, put back the money, the jobs, where you were
	if sv.is_empty(): return
	for k in sv.get("told", []): told[k] = true
	for s in _saved(): s.from_save(sv)
	_housing()
	if groundworks.busy() or not stores.piles.is_empty(): crew.wake()
	_letter_text()
	var granted_before := treasury.granted
	if plea.collect() != "":   # back from pleading at court
		var got := treasury.granted - granted_before
		notes.announce("Back from Hanyang: %s" % ("the King granted %s냥." % Treasury.fmt(got) if got > 0 else "the King gave nothing."), got == 0)
		dirty_save = true

func _notification(what: int) -> void:   # leaving: to the menu, the app sent to the background, or closed
	if what in [NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT] and view.player != null and not reloaded:
		save_game()


func _exit_tree() -> void:   # off to the menu
	Engine.time_scale = 1.0   # (the speed-up is only for the site)
	if view.player != null and not reloaded: save_game()


func go_to_court() -> void:   # ride to Hanyang: the site is saved as it is, the court opens on your plea, and you come back here
	save_game(); plea.go()
	if test: return
	get_tree().change_scene_to_file("res://missions/fortress/court.tscn")


func reset_game() -> void:   # (while developing, and after a lost fortress) start the site over, from the King's council
	get_tree().paused = false
	Plea.trip = {}; Plea.back = {}
	if FileAccess.file_exists(save_path): DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	reloaded = true   # (so leaving doesn't save it straight back)
	get_tree().change_scene_to_file("res://missions/fortress/court.tscn")
