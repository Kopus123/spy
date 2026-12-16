extends "res://missions/fortress/hwaseong.gd"
## The site's tests (python tools/spy.py test hwaseong): runs as hwaseong_test.tscn, the site with these added.

const LetterCheck = preload("res://missions/fortress/letter_check.gd")
const Battle = preload("res://missions/fortress/battle.gd")


# ---------------------------------------------------------------- what the tests look at
## The tests read and change the site's state only through these. When a system moves out of the site (the
## refactor in missions/fortress/README.md), only its helpers here change, not every test line.
func t_money() -> int: return treasury.money()
func t_set_money(v: int) -> void: treasury.set_amounts(v, treasury.rice())
func t_timber() -> int: return stores.timber()
func t_set_timber(v: int) -> void: stores.set_timber(v)
func t_earth() -> int: return stores.earth()
func t_add_earth(at: Vector3, n: int) -> void: stores.add_earth(at, n)   # (a mound of n, here)
func t_rice() -> int: return treasury.rice()
func t_painted() -> Dictionary: return groundworks.painted   # cell → job marked on the map, not yet ordered
func t_queued() -> Dictionary: return groundworks.queued   # cell → job ordered, waiting for a worker
func t_piles() -> Array: return stores.piles   # log piles by the cutting
func t_mounds() -> Array: return stores.mounds   # earth mounds
func t_logs_in_yard() -> int: return stores.logs_in_yard()
func t_told() -> Dictionary: return told   # what the foreman has already said
func t_changed() -> Dictionary: return ground.changed   # cell → its ground now
func t_set_cell(i: int, k: String) -> void: ground.set_cell(i, k)   # ("" = back to the land as it was)
func t_workers() -> Array: return crew.workers
func t_b(d: Dictionary) -> Dictionary: return construction.state_of(d)   # a stretch's or part's building record
func t_built(d: Dictionary) -> bool: return not construction.state_of(d).is_empty()   # (ordered: it has a record)
func t_floods() -> Dictionary: return groundworks.floods
func t_teams() -> Array: return groundworks.teams   # packing teams
func t_orders() -> Array: return groundworks.book.orders + construction.book.orders   # the orders on the work list
func t_cut() -> Dictionary: return ground.cut   # cells whose plants are gone
func t_yard() -> Node3D: return stores.yard
func t_notes() -> Array: return notes.shown_texts()   # the notes on screen
func t_note_shown(start: String) -> bool: return t_notes().any(func(t): return String(t).begins_with(start))
func t_work_rows() -> Array: return notes.row_texts()
func t_next_text() -> String: return notes.next_text()

# ---------------------------------------------------------------- tester (python tools/spy.py test hwaseong)

var _fails := 0
const TICK := 4.0 / 30.0                   # (the tester's fast-forward step: everything moves at a quarter-size pace, so each step covers 4 frames of play)
var W := 0                                 # (the land's size, for the tests' sums: Ground's, read when they start)
var H := 0
var STEP := 2.0
func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: _fails += 1


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://").path_join("../build/spy"); DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(nm + ".png"))


func _finger(b: Control) -> void:   # (tester) a real touch on the middle of a button: down, up
	var at := b.get_global_rect().get_center()
	if b != box.next_b and Time.get_ticks_msec() - int(box.taps[1][0]) < 850 and at.distance_to(box.taps[1][1]) < 60:
		await get_tree().create_timer(0.85, true, false, true).timeout   # (a person doesn't tap the same spot twice that fast; the game ignores it if they do)
	for down in [true, false]:
		var t := InputEventScreenTouch.new(); t.index = 0; t.position = at; t.pressed = down; Input.parse_input_event(t)
		await get_tree().create_timer(0.08).timeout
	await get_tree().process_frame


func _sketch(pts: Array) -> void:   # (tester) draw with a finger through these map points
	var sp: Array = pts.map(func(p): return view.cam.unproject_position(Vector3(p.x, ground.height_at(p.x, p.y), p.y)))
	var vp := get_viewport().get_visible_rect()
	if not sp.all(func(s): return vp.has_point(s)):   # (a drawing off the screen draws nothing: say so, so a failure says why)
		print("NOTE  sketch points off the screen (viewport %s, points %s): the window or camera wasn't as expected" % [vp.size, sp])
	var d := InputEventMouseButton.new(); d.button_index = MOUSE_BUTTON_LEFT; d.pressed = true; d.position = sp[0]; Input.parse_input_event(d)
	await get_tree().process_frame
	for k in range(1, sp.size()):
		for j in 8:
			var m := InputEventMouseMotion.new(); m.position = (sp[k - 1] as Vector2).lerp(sp[k], (j + 1) / 8.0); m.button_mask = MOUSE_BUTTON_MASK_LEFT; Input.parse_input_event(m)
			await get_tree().process_frame
	var u := InputEventMouseButton.new(); u.button_index = MOUSE_BUTTON_LEFT; u.pressed = false; u.position = sp[sp.size() - 1]; Input.parse_input_event(u)
	await get_tree().process_frame


func _tap_world(p: Vector2) -> void:   # (tester) a tap on the map here
	var at := view.cam.unproject_position(Vector3(p.x, ground.height_at(p.x, p.y), p.y))
	for down in [true, false]:
		var b := InputEventMouseButton.new(); b.button_index = MOUSE_BUTTON_LEFT; b.pressed = down; b.position = at; Input.parse_input_event(b)
		await get_tree().process_frame


func talk_box_open() -> bool:
	return box.visible


func _find(kind: String, near: Vector3) -> Vector3:   # (tester) the nearest cell of this ground
	var best := Vector3.ZERO; var bd := INF
	for r in H:
		for c in W:
			if ground.D.ground[r][c] != kind: continue
			var p := Vector3(c * STEP + STEP / 2, 0, r * STEP + STEP / 2); var d := p.distance_to(near)
			if d < bd: bd = d; best = p
	best.y = ground.height_at(best.x, best.z); return best


func _run_test() -> void:
	W = ground.W; H = ground.H; STEP = ground.STEP
	get_window().position = Vector2i(-3000, 60)
	await get_tree().process_frame
	print("== hwaseong")
	var real: Array = letters.lines
	_check(not real.is_empty() and real.all(func(l): return l.when in Letters.EVENTS), "the doc's %d lines each come on an event the site announces" % real.size())
	letters.use(JSON.parse_string(FileAccess.get_file_as_string("res://missions/fortress/test_saves/letters_example.json")).lines, S.gloss)   # (a worked line with its facts, until the user's are in)
	for v in ["start", "map"]:
		if v == "map": view.toggle_map()
		for k in 5: await get_tree().process_frame
		print("  perf %s: draw calls %d, objects %d, primitives %d, fps %d" % [v, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Engine.get_frames_per_second()])
		if v == "map": view.toggle_map(); t_told().erase("intro")
	box.skip()   # (the foreman's hello: heard properly later)
	_check(W * H == ground.D.heights.size() and W * STEP > 400 and H * STEP > 400, "the site: %d × %d m, a quarter of real size" % [W * STEP, H * STEP])
	var hill := Vector2(ground.D.hill[0], ground.D.hill[1])
	var inside: Array = []   # the stream's points on the site
	for line in ground.D.stream:
		for p in line:
			if p[0] > 0 and p[1] > 0 and p[0] < W * STEP and p[1] < H * STEP: inside.append(p)
	var sx: float = inside[inside.size() / 2][0]; var sz: float = inside[inside.size() / 2][1]
	_check(inside.all(func(p): return ground.kind_at(p[0], p[1]) == "m"), "mud all along the stream (%d points)" % inside.size())
	_check(inside.all(func(p): return p[2] > ground.height_at(p[0], p[1]) + 0.2), "the water runs the whole way through, above its bed everywhere")
	var down := true
	for i in range(1, ground.D.stream[0].size()): down = down and ground.D.stream[0][i][2] <= ground.D.stream[0][i - 1][2]
	_check(down, "and it never runs uphill (north to south)")
	_check(hill.x < W * STEP * 0.4 and ground.height_at(hill.x, hill.y) > ground.height_at(sx, sz) + 12.0, "팔달산 on the west, well above the stream (%.0f m vs %.0f m)" % [ground.height_at(hill.x, hill.y), ground.height_at(sx, sz)])
	_check(ground.kind_at(sx, sz) == "m" and sx > hill.x, "수원천 runs east of the hill, with mud on its banks")
	var counts := {"f": 0, "m": 0, "r": 0, "b": 0}
	for row in ground.D.ground:
		for ch in row: counts[ch] += 1
	_check(counts.values().all(func(v): return v > 500), "four kinds of ground: %s" % str(counts))
	await _shot("hwaseong_start")
	view.toggle_map(); box.skip(); await get_tree().process_frame
	await _shot("hwaseong_map")
	_check(view.map_view and view.cam.position.y > 400, "지도: the whole site from above")
	var vp := get_viewport().get_visible_rect().size
	var g: Variant = view.ground_hit(Vector2(vp.x / 2, (view.TOP_PX + vp.y - view.BAR_PX) / 2))   # (the middle of the open space: below the tags, above the bar)
	_check(g != null and absf(g.x - W * STEP / 2) < 30 and absf(g.z - H * STEP / 2) < 30, "tap the map: it finds the ground under your finger")
	var lo := view.cam.unproject_position(Vector3(W * STEP / 2, 0, (H - 1) * STEP)); var hi := view.cam.unproject_position(Vector3(W * STEP / 2, 0, 0))
	_check(lo.y < vp.y - 120 and hi.y > 0, "the whole map shows above the tool bar (bottom edge at %d px, bar at %d)" % [lo.y, vp.y - 120])
	view.toggle_map()
	# mud slows you
	var m := _find("m", view.player.position); var f := _find("f", view.player.position)
	var speeds := {}
	for at in [m, f]:
		view.player.position = at; view.target = at + Vector3(3, 0, 0)
		var before := view.player.position
		_process(0.1)
		speeds[ground.kind_at(at.x, at.z)] = view.player.position.distance_to(before) / 0.1
	_check(speeds.get("m", 9.0) < speeds.get("f", 0.0) * 0.6, "mud is slow going (%.1f vs %.1f m/s)" % [speeds.get("m", 0.0), speeds.get("f", 0.0)])
	view.player.position = m; view.target = m; _process(0.01)
	view.yaw = 0.9; view.pitch = -0.35; view.dist = 30.0; view.place_camera()
	await _shot("hwaseong_stream")
	var sp2: Array = inside[int(inside.size() * 0.8)]; view.player.position = Vector3(sp2[0] + 12, ground.height_at(sp2[0] + 12, sp2[1]), sp2[1]); view.target = view.player.position
	view.yaw = 0.2; view.pitch = -0.5; view.dist = 70.0; view.place_camera()
	await _shot("hwaseong_stream_south")
	var hp := Vector3(hill.x + 20, 0, hill.y); view.player.position = Vector3(hp.x, ground.height_at(hp.x, hp.z), hp.z); view.target = view.player.position
	view.yaw = 1.3; view.pitch = -0.3; view.dist = 40.0; view.place_camera(); _process(0.01)
	_check(view.cam.position.y > ground.height_at(view.cam.position.x, view.cam.position.z), "the camera never goes under the hill")
	await _shot("hwaseong_hill")
	view.yaw = -2.2; view.pitch = -0.35; view.dist = 60.0; view.place_camera()
	await _shot("hwaseong_from_hill")
	# the horse: far off, he comes; ride at four times walking; get off and he stays
	var a := _find("f", Vector3(W * STEP * 0.8, 0, H * STEP * 0.3)); view.player.position = a; view.target = a
	_check(view.player.position.distance_to(view.horse.position) > 50, "the horse is far away (%.0f m)" % view.player.position.distance_to(view.horse.position))
	view.toggle_ride()
	_check(view.calling and not view.riding and ride_b.text.begins_with("오는 중…"), "말 타기: he's called over")
	for k in 600:
		_process(TICK)
		if view.riding: break
	_check(view.riding and view.horse.position.distance_to(view.player.position) < 0.1 and view.rider.position.y > 1.0 * Ground.Q, "he trots over and you get on")
	view.target = view.player.position + Vector3(-20, 0, 0); var p0 := view.player.position
	_process(0.1)
	var sp := Vector2(view.player.position.x - p0.x, view.player.position.z - p0.z).length() / 0.1
	_check(sp > view.WALK * 2.5 * float(ground.GROUND[ground.kind_at(p0.x, p0.z)][2]), "riding: %.1f m/s (walking is %.0f)" % [sp, view.WALK])
	for k in 60: _process(TICK)
	view.yaw = 2.2; view.pitch = -0.25; view.dist = 4.0; view.place_camera()
	await _shot("hwaseong_horse")
	view.toggle_ride()
	_check(not view.riding and view.rider.position.y == 0.0 and view.player.position.distance_to(view.horse.position) > 0.8 * Ground.Q and ride_b.text.begins_with("말 타기"), "내리기: you get off beside him; he stays")
	# site prep: paint on the map, order the crew in Korean
	t_told().erase("intro")   # (the earlier map looks skipped his hello)
	_check(t_workers().size() == 8 and crew.foreman != null and t_money() == C.money and res_l.text.contains("520,000"), "the crew waits at the camp; the council's 520,000냥, 1,500 sacks of rice, no timber")
	await _finger(map_b)
	_check(view.map_view and work.visible and box.visible and box.ko_text.begins_with("나리"), "지도: the foreman says paint where to clear; the cut / dig / erase bar")
	while box.next_b.is_visible_in_tree(): await _finger(box.next_b)
	await _finger(work.order_b)
	_check(box.visible and box.ko_text.contains("칠한 곳이 없습니다"), "명령하기 with nothing marked: the foreman says so (it doesn't just sit there)")
	box.skip()
	_process(0.6)
	_check(t_next_text().contains("성벽을 그리세요"), "the next-step line: " + t_next_text())
	var camp := Vector3(W * STEP * Crew.CAMP.x, 0, H * STEP * Crew.CAMP.y)
	var bc := _find("b", camp); var bi := int(bc.z / STEP) * W + int(bc.x / STEP)
	await _finger(work.tool_bs.cut)
	_check(t_note_shown("베기 · cut: the pines (소나무) stand on the grey hill"), "베기 in hand: a note says where the pines are (timber) and what's only brush")
	for o in [Vector3(0, 0, 0), Vector3(3, 0, 0), Vector3(0, 0, 3), Vector3(3, 0, 3)]: groundworks.paint_at(view.cam.unproject_position(bc + o), work.tool)
	var n_cut := t_painted().size()
	_check(n_cut > 4 and t_painted().has(bi) and t_painted().values().all(func(k): return k == "cut") and groundworks.cost("cut") > 0, "베기: paint the brush (%d cells, %s냥)" % [n_cut, Treasury.fmt(groundworks.cost("cut"))])
	await _shot("hwaseong_paint")
	var m0 := t_money()
	await _finger(work.order_b)
	_check(box.choices.get_child_count() == 3 and box.choice("베다") != null, "명령하기: three verbs (베다 cut, 심다 plant, 태우다 burn)")
	await _shot("hwaseong_order")
	await _finger(box.choice("베다")); await get_tree().process_frame
	_check(box.choice("베어라") != null and box.choice("베세요") != null, "then the endings, with what each one is")
	await _finger(box.choice("베세요"))
	_check(t_money() == m0 - int(S.confused_cost) and t_painted().size() == n_cut and t_queued().is_empty(), "-세요 to workers: they're confused, −30냥, nothing happens")
	while box.visible: await _finger(box.next_b)
	m0 = t_money(); var cost := groundworks.cost("cut"); var r0 := t_rice()
	_check(work.cost_l.text.contains("쌀 %d섬" % treasury.rice_for(cost)), "the cost line shows the rice part of the wages too: " + work.cost_l.text.replace("\n", " "))
	await _finger(work.order_b); await _finger(box.choice("베다")); await get_tree().process_frame; await _finger(box.choice("베어라"))
	_check(t_money() == m0 - cost and t_painted().is_empty() and t_queued().size() == n_cut, "베어라: 예, 나리! The wages are paid (%s냥)" % Treasury.fmt(cost))
	_check(t_rice() == r0 - treasury.rice_for(cost) and treasury.rice_for(cost) >= 1, "part of the wages is paid in rice: %d 섬" % treasury.rice_for(cost))
	_check(t_note_shown("Ordered: cutting"), "a note at the top says it in English: " + str(t_notes().back()))
	_jobs(); await get_tree().process_frame
	_check(t_orders().size() == 1 and t_work_rows().size() >= 1 and String(t_work_rows()[0]).contains("0 / %d" % n_cut), "and the work list shows it: " + str(t_work_rows().front()))
	_check(notes.tab_b.text.ends_with("jobs 1") and not notes.list.visible and not notes.next_on, "folded away: a small 일 · jobs 1 tab; the next-step line stays down while they work")
	await _finger(notes.tab_b)
	_check(notes.list.visible, "tap the tab: the list opens")
	while box.visible: await _finger(box.next_b)
	view.toggle_map(); view.player.position = bc + Vector3(10, 0, 10); view.target = view.player.position; view.yaw = 0.7; view.pitch = -0.4; view.dist = 22.0; view.place_camera()
	for k in 20: _process(TICK)
	await get_tree().process_frame
	_jobs(); await get_tree().process_frame
	await _shot("hwaseong_crew")
	var r_keep := t_rice()
	treasury.set_amounts(t_money(), 0)
	for k in 200: _process(TICK)
	_check(crew.working() == 0 and not t_queued().is_empty() and notes.log_lines.any(func(l): return l[1] == "no_rice"), "out of rice: the workers stop, work still waiting, and a note says to buy rice (%d working, %d cells waiting)" % [crew.working(), t_queued().size()])
	if box.visible: box.skip()
	await _finger(rice_b)
	_check(rice_pc.visible, "쌀 사기: the merchants' prices")
	var rr := rice_pc.get_global_rect()
	_check(get_viewport().get_visible_rect().encloses(rr) and not rr.intersects(rice_b.get_global_rect()) and not rr.intersects(orders_b.get_global_rect()), "all of it on the screen, clear of 쌀 사기 and 어명 (%s)" % rr)
	var m1 := t_money()
	await _finger(rice_pc.get_child(0).get_child(1).get_child(1))   # (50섬)
	_check(t_rice() == 50 and t_money() == m1 - 50 * int(S.rice.price), "buy 50 섬 for %d냥" % (50 * int(S.rice.price)))
	await _finger(rice_pc.get_child(0).get_child(1).get_child(3))   # (닫기)
	for k in 60: _process(TICK)
	_check(crew.working() > 0 and not rice_pc.visible, "with rice, they come back to work")
	treasury.set_amounts(t_money(), r_keep)
	var r1 := t_rice(); var eaten0 := worked_s
	for k in 200: _process(TICK)
	_check(t_rice() < r1, "the crew at work eats rice: %d → %d 섬 over %.0f worker-seconds" % [r1, t_rice(), worked_s - eaten0])
	treasury.set_amounts(t_money(), 5000)   # (the rest of the test isn't about rice)
	for k in 3000:
		if t_queued().is_empty(): break
		_process(TICK)
	_check(t_queued().is_empty() and not ground.has_plants(bi) and ground.kind_of(bi) == "f", "the crew cuts it: the brush is gone, firm ground")
	_check(int(t_orders()[0].done) == n_cut and t_note_shown("✓ Done"), "✓ Done: the list fills up and a note says it's finished")
	_check(box.visible and box.ko_text.contains("베었습니다"), "the foreman: 다 베었습니다")
	box.skip()
	await _shot("hwaseong_cleared")
	# dig where it's cleared; refused where it isn't (zoomed in: a smaller brush, clear of the mud by the stream)
	view.toggle_map(); await get_tree().process_frame
	if box.visible: box.skip()
	view.zoom(0.3); view.map_at = Vector2(bc.x, bc.z); view.place_camera(); await get_tree().process_frame
	await _finger(work.tool_bs.dig)
	var oi := -1; var od := INF   # a bush that's still standing
	for i in ground.bush_at:
		var d := Vector2((i % W) * STEP - camp.x - 40, (i / W) * STEP - camp.z - 40).length()
		if d < od: od = d; oi = i
	var other := Vector3((oi % W) * STEP + 1, 0, (oi / W) * STEP + 1); other.y = ground.height_at(other.x, other.z)
	groundworks.paint_at(view.cam.unproject_position(other), work.tool)
	_check(t_told().has("need_cut") and box.visible and box.ko_text.contains("나무부터") and not t_painted().has(oi), "dig where things still grow: the foreman says cut first")
	box.skip(); t_painted().clear()
	groundworks.paint_at(view.cam.unproject_position(bc + Vector3(1.5, 0, 1.5)), work.tool)
	if box.visible: box.skip()   # (if the patch reaches the mud by the stream, the foreman warns about it)
	var n_dig := t_painted().size()
	_check(n_dig > 0 and t_painted().has(bi) and t_painted().values().all(func(k): return k == "dig"), "파기: paint the cleared ground (%d cells)" % n_dig)
	await _finger(work.order_b); await _finger(box.choice("파다")); await get_tree().process_frame; await _finger(box.choice("파라"))
	while box.visible: await _finger(box.next_b)
	for k in 3000:
		if t_queued().is_empty(): break
		_process(TICK)
	_check(t_queued().is_empty() and ground.kind_of(bi) == "d" and ground.GROUND["d"][0] == "파낸 땅", "파라: they dig the trench")
	var cx := (bi % W) * STEP + STEP / 2; var cz := (bi / W) * STEP + STEP / 2
	_check(t_earth() == n_dig * int(S.earth_per_dig) and not t_mounds().is_empty() and t_mounds().all(func(m): return not ground.kind_of(int(m.z / STEP) * W + int(m.x / STEP)) in ["d", "p"]),
		"the earth goes up on mounds beside the trench, not in it: 흙 %d" % t_earth())
	_check(t_told().has("pack_hint") and box.visible and box.ko_text.begins_with("나리, 다 팠습니다") , "the foreman: it's dug; then that it has to be packed with a 달구")
	_check(float(ground.D.heights[bi]) / 10.0 - ground.hts[bi] > ground.TRENCH - 0.01 and ground.chunks.size() > 30, "and the ground really goes down: a %.1f m trench" % ground.TRENCH)
	if box.visible: box.skip()
	view.toggle_map(); view.player.position = Vector3(cx + 14, 0, cz + 12); view.player.position.y = ground.height_at(view.player.position.x, view.player.position.z); view.target = view.player.position
	view.yaw = 0.85; view.pitch = -0.28; view.dist = 18.0; view.place_camera(); _process(0.01)
	await get_tree().process_frame
	await _shot("hwaseong_trench")
	view.toggle_map(); await get_tree().process_frame
	if box.visible: box.skip()
	# packing: teams of four ram the trench with a 달구, using the earth from the mounds
	if box.visible: box.skip()
	await _finger(work.tool_bs.pack)
	groundworks.paint_at(view.cam.unproject_position(other), work.tool)
	_check(t_told().has("need_dig") and box.visible and box.ko_text.contains("판 곳에서만"), "다지기 where nothing's dug: only dug ground can be packed")
	box.skip(); t_painted().clear()
	groundworks.paint_at(view.cam.unproject_position(bc + Vector3(1.5, 0, 1.5)), work.tool)
	var n_pack := t_painted().size(); var e0 := t_earth(); var m0p := t_money()
	_check(n_pack > 0 and t_painted().values().all(func(k): return k == "pack") and groundworks.cost("pack") == n_pack * int(S.cost.pack), "paint the trench to pack (%d cells, %s냥)" % [n_pack, Treasury.fmt(groundworks.cost("pack"))])
	var dug_all := t_changed().keys().filter(func(i): return t_changed()[i] == "d").size()
	t_painted().clear(); await _tap_world(Vector2(bc.x + 1.5, bc.z + 1.5))
	_check(t_painted().size() == dug_all and dug_all >= n_pack, "or tap the trench once: all of it is marked, edges and all (%d cells; the brush got %d)" % [dug_all, n_pack])
	n_pack = t_painted().size()
	await _finger(work.order_b)
	_check(box.ko_text.begins_with("판 땅을") and box.choice("다지다") != null, "판 땅을 ___ : 다지다 (ram down), 파다, 메우다")
	await _finger(box.choice("다지다")); await get_tree().process_frame; await _finger(box.choice("다져라"))
	while box.visible: await _finger(box.next_b)
	_check(t_money() == m0p - n_pack * int(S.cost.pack) and t_queued().size() == n_pack, "다져라: the wages are paid")
	view.toggle_map(); view.player.position = bc + Vector3(9, 0, 9); view.player.position.y = ground.height_at(view.player.position.x, view.player.position.z); view.target = view.player.position; view.yaw = 0.8; view.pitch = -0.35; view.dist = 16.0; view.place_camera()
	var t0 := t_timber(); var big := stores.new_pile(bc + Vector3(30, 0, 30)); stores.stack_on(big, 400)   # (the bug: three killed, logs waiting; two hauled on and on while a team of three waited for a fourth)
	crew.lose(3)
	var saw_team := false; var shot_done := false; var killed := false
	for k in 9000:
		if t_queued().is_empty() and t_teams().is_empty(): break
		_process(TICK)
		if t_teams().any(func(t): return t.state == "ram" and t.members.size() == 4): saw_team = true
		if saw_team and not killed:   # (the bug: one of a team killed in an attack, the rest of the crew at the camp; the three left waited forever for a fourth)
			killed = true; var tm: Dictionary = t_teams().filter(func(t): return t.state == "ram")[0]
			tm.members[0].doomed = true; crew.burying = true
			for w in t_workers():
				if not t_teams().any(func(t): return t.members.has(w)): w.state = "idle"   # (the ones in no team; a team still forming keeps its own)
		if saw_team and not shot_done:
			shot_done = true; await get_tree().process_frame; await _shot("hwaseong_pack")
	if box.visible: box.skip()
	var used := n_pack * int(S.earth_per_pack)
	_check(saw_team and ground.kind_of(bi) == "p" and ground.GROUND["p"][0] == "다진 땅", "four to a 달구, up and down: the trench is packed (다진 땅)")
	_check(t_queued().is_empty() and t_teams().is_empty(), "three killed with logs waiting, then one of a team: whole teams pack (only hands left over haul), the rest are called back, the packing gets done")
	crew.hire(crew.missing())
	stores.remove_pile(big); t_set_timber(t0)
	for w in t_workers():
		if w.state in ["fetch", "haul"]: w.logs = 0; w.fetch = 0; w.state = "pick"; (w.node.get_node("jige") as Node3D).visible = false
	_check(t_earth() == e0 - used, "and the mounds give up their earth: 흙 %d → %d" % [e0, t_earth()])
	view.toggle_map(); await get_tree().process_frame
	if box.visible: box.skip()
	# calling a ground job off: the cells nobody's started go back, with their wages; the patches in hand get finished
	view.zoom(0.35); view.map_at = Vector2(other.x, other.z); view.place_camera(); await get_tree().process_frame
	await _finger(work.tool_bs.cut); groundworks.paint_at(view.cam.unproject_position(other), work.tool)
	if box.visible: box.skip()
	var n_c := t_painted().size(); var m_c0 := t_money()
	await _finger(work.order_b); await _finger(box.choice("베다")); await get_tree().process_frame; await _finger(box.choice("베어라"))
	while box.visible: await _finger(box.next_b)
	for k in 20: _process(TICK)
	var taken := t_queued().values().filter(func(q): return q.get("taken", false)).size(); var m_c1 := t_money()
	var x_row := -1
	for k in t_work_rows().size(): if String(t_work_rows()[k]).begins_with("베기"): x_row = k
	_check(n_c > taken and x_row >= 0, "a cutting job under way: %d cells, %d in hand; its row has an ✕" % [n_c, taken])
	notes.cancel_row(x_row)
	_check(t_queued().size() == taken and t_money() == m_c1 + (m_c0 - m_c1) * (n_c - taken) / n_c and t_note_shown("Called off"), "✕ ✕: the %d not started are called off, their wages back (%s냥)" % [n_c - taken, Treasury.fmt(t_money() - m_c1)])
	for k in 3000:
		if t_queued().is_empty(): break
		_process(TICK)
	_check(t_queued().is_empty() and t_orders().all(func(o): return int(o.done) >= int(o.total)), "the patches in hand get finished: its row ticks done")
	for k in 3000:
		if t_piles().is_empty() and crew.logs_carried() == 0: break
		_process(TICK)
	if box.visible: box.skip()
	# mud: dig it undrained and it floods; drain it and it's firm
	var mi_ := -1; var md := INF
	for i in W * H:
		if ground.D.ground[i / W][i % W] != "m" or ground.kind_of(i) != "m" or ground.plant_near(i): continue
		var d := Vector2((i % W) * STEP - camp.x, (i / W) * STEP - camp.z).length()
		if d < md: md = d; mi_ = i
	var mp := Vector3((mi_ % W) * STEP + 1, 0, (mi_ / W) * STEP + 1); mp.y = ground.height_at(mp.x, mp.z)
	view.zoom(0.35); view.map_at = Vector2(mp.x, mp.z); view.place_camera(); await get_tree().process_frame
	await _finger(work.tool_bs.dig)
	groundworks.paint_at(view.cam.unproject_position(mp), work.tool)
	_check(t_painted().has(mi_) and box.visible and box.ko_text.contains("물이 차서"), "파기 on mud: the foreman warns it'll flood (you can still do it)")
	box.skip()
	var mud_cells: Array = t_painted().keys()
	await _finger(work.order_b); await _finger(box.choice("파다")); await get_tree().process_frame; await _finger(box.choice("파라"))
	while box.visible: await _finger(box.next_b)
	for k in 6000:
		if t_queued().is_empty(): break
		_process(TICK)
	if box.visible: box.skip()
	_check(ground.kind_of(mi_) == "d" and t_floods().has(mi_), "they dig it; the water's on its way")
	for k in int(float(S.flood_time) * 30) + 30: _process(TICK)
	_check(ground.kind_of(mi_) == "x" and ground.GROUND["x"][0] == "물 찬 구덩이" and groundworks.flood_mm != null and groundworks.flood_mm.instance_count >= mud_cells.filter(func(i): return ground.D.ground[i / W][i % W] == "m").size(), "and it floods: 물 찬 구덩이 (%d cells)" % groundworks.flood_mm.instance_count)
	_check(box.visible and box.ko_text.contains("무너졌습니다"), "the foreman: it's flooded, it's all caved in")
	box.skip()
	view.toggle_map(); view.player.position = mp + Vector3(8, 0, 8); view.player.position.y = ground.height_at(view.player.position.x, view.player.position.z); view.target = view.player.position; view.yaw = 0.8; view.pitch = -0.4; view.dist = 18.0; view.place_camera()
	await get_tree().process_frame; await _shot("hwaseong_flooded"); view.toggle_map(); view.zoom(0.35); view.map_at = Vector2(mp.x, mp.z); view.place_camera(); await get_tree().process_frame
	if box.visible: box.skip()
	await _finger(work.tool_bs.pack); groundworks.paint_at(view.cam.unproject_position(mp), work.tool)
	_check(not t_painted().has(mi_) and box.visible and box.ko_text.contains("물부터"), "you can't pack a flooded pit: drain it first")
	box.skip(); t_painted().clear()
	await _finger(work.tool_bs.drain); groundworks.paint_at(view.cam.unproject_position(mp), work.tool)
	_check(t_told().has("need_mud"), "the brush reaches firm ground too: only the mud and the flooded pit get marked (the foreman says so once)")
	if box.visible: box.skip()
	var n_dr := t_painted().size(); var e1 := t_earth()
	_check(t_painted().has(mi_) and t_painted().values().all(func(k): return k == "drain"), "물 빼기: paint the flooded pit and the mud round it (%d cells)" % n_dr)
	await _finger(work.order_b)
	_check(box.ko_text.begins_with("물을") and box.choice("빼다") != null, "물을 ___ : 빼다 (drain), 붓다 (pour), 막다 (block)")
	await _finger(box.choice("빼다")); await get_tree().process_frame; await _finger(box.choice("빼라"))
	while box.visible: await _finger(box.next_b)
	for k in 6000:
		if t_queued().is_empty(): break
		_process(TICK)
	if box.visible: box.skip()
	_check(ground.kind_of(mi_) == "f" and absf(ground.hts[mi_] - float(ground.D.heights[mi_]) / 10.0) < 0.01 and groundworks.flood_mm.instance_count == 0 and t_earth() == e1 - n_dr * int(S.earth_per_drain),
		"빼라: the water's out, the pit filled with earth from the mounds: firm ground (흙 %d → %d)" % [e1, t_earth()])
	await _finger(work.tool_bs.dig); groundworks.paint_at(view.cam.unproject_position(mp), work.tool)
	_check(t_painted().has(mi_) and not box.visible, "dig there now: no warning")
	await _finger(work.order_b); await _finger(box.choice("파다")); await get_tree().process_frame; await _finger(box.choice("파라"))
	while box.visible: await _finger(box.next_b)
	for k in 6000:
		if t_queued().is_empty(): break
		_process(TICK)
	if box.visible: box.skip()
	_check(ground.kind_of(mi_) == "d" and not t_floods().has(mi_), "and it stays dry")
	view.zoom(10.0); view.map_at = Vector2(W, H) * STEP / 2; view.place_camera()
	# pines on the hill give timber; burning them gives none
	var pi: int = -1; var bd := INF
	for i in ground.pine_at:
		var d := Vector2((i % W) * STEP - hill.x, (i / W) * STEP - hill.y).length()
		if d < bd: bd = d; pi = i
	var pp := Vector3((pi % W) * STEP + 1, 0, (pi / W) * STEP + 1); pp.y = ground.height_at(pp.x, pp.z)
	await _finger(work.tool_bs.cut)
	groundworks.paint_at(view.cam.unproject_position(pp), work.tool); groundworks.paint_at(view.cam.unproject_position(pp + Vector3(4, 0, 0)), work.tool)
	var pine_cells: Array = t_painted().keys().filter(func(i): return ground.has_pine(i))
	var pines := pine_cells.size()
	await _finger(work.order_b)
	_check(box.ko_text.begins_with("나무를"), "on the hill it's 나무를 ___ (the trees)")
	await _finger(box.choice("베다")); await get_tree().process_frame; await _finger(box.choice("베어라"))
	while box.visible: await _finger(box.next_b)
	var near_cut := INF
	if not t_piles().is_empty():
		for i in pine_cells: near_cut = minf(near_cut, t_piles()[0].pos.distance_to(Vector3((i % W) * STEP, t_piles()[0].pos.y, (i / W) * STEP)))
	_check(t_piles().size() == 1 and near_cut < t_piles()[0].pos.distance_to(t_yard().position) and ground.kind_of(int(t_piles()[0].pos.z / STEP) * W + int(t_piles()[0].pos.x / STEP)) != "r",
		"the logs will be stacked at the foot of the hill (%.0f m from the nearest felled tree, %.0f m from the yard)" % [near_cut, t_piles()[0].pos.distance_to(t_yard().position)] if not t_piles().is_empty() else "a pile near the cutting")
	var saw_jige := false; var most := 0; var hauled_during := false; var most_hauling := 0
	for k in 12000:
		if t_queued().is_empty() and t_piles().is_empty() and t_workers().all(func(w): return w.get("logs", 0) == 0): break
		if not t_piles().is_empty(): most = maxi(most, int(t_piles()[0].logs))
		if not t_queued().is_empty() and t_workers().any(func(w): return w.state == "haul"): hauled_during = true
		if not t_queued().is_empty(): most_hauling = maxi(most_hauling, crew.hauling())
		if box.visible and done_lines.has(box.ko_text): box.skip()   # (you tap the foreman's "done" away: it slows the site while it's up)
		_process(TICK)
		if t_workers().any(func(w): return w.node.get_node("jige").visible): saw_jige = true
		if not t_piles().is_empty() and int(t_piles()[0].logs) >= 12 and not t_told().has("_shot"):
			t_told()["_shot"] = true
			view.player.position = t_piles()[0].pos + Vector3(6, 0, 9); view.target = view.player.position; view.yaw = 0.8; view.pitch = -0.35; view.dist = 16.0
			view.toggle_map(); await get_tree().process_frame; await _shot("hwaseong_haul"); view.toggle_map()
	_check(saw_jige and most > 0 and hauled_during and most_hauling <= maxi(2, crew.size() / 4 + 1), "logs go on 지게 to the pile while they chop (%d at most); a few carry them on to the yard meanwhile (%d at once), so the timber comes in while the cutting goes on" % [most, most_hauling])
	t_told().erase("_shot")
	_check(t_logs_in_yard() > 0 and t_piles().is_empty(), "then they carry the pile to the timber yard (%d logs there)" % t_logs_in_yard())
	_check(pines > 0 and t_timber() == pines * int(S.timber_per_pine) and not ground.has_pine(pi), "the pines come down: %d timber" % t_timber())
	await _finger(speed_b)
	_check(Engine.time_scale == 10.0 and speed_b.text == "10×", "the speed button: 10×")
	await _finger(speed_b); await _finger(speed_b)
	_check(Engine.time_scale == 1.0 and speed_b.text == "1×", "then 20×, then back to 1×")
	# burning: 태워라 clears it with fire (no timber), the ground left black
	if not view.map_view: view.toggle_map(); await get_tree().process_frame
	if box.visible: box.skip()
	var bz := -1; var bzd := INF
	for i in ground.bush_at:
		var d := Vector2((i % W) * STEP - camp.x + 70, (i / W) * STEP - camp.z - 30).length()
		if d < bzd and not t_queued().has(i): bzd = d; bz = i
	var bp := Vector3((bz % W) * STEP + 1, 0, (bz / W) * STEP + 1); bp.y = ground.height_at(bp.x, bp.z)
	view.zoom(0.35); view.map_at = Vector2(bp.x, bp.z); view.place_camera(); await get_tree().process_frame
	t_painted().clear(); await _finger(work.tool_bs.cut); groundworks.paint_at(view.cam.unproject_position(bp), work.tool)
	if box.visible: box.skip()
	var burn_cells: Array = t_painted().keys(); var tb_b := t_timber()
	await _finger(work.order_b); await _finger(box.choice("태우다")); await get_tree().process_frame; await _finger(box.choice("태워라"))
	while box.visible: await _finger(box.next_b)
	var burn_shot := false
	for k in 6000:
		if t_queued().is_empty(): break
		_process(TICK)
		if not burn_shot and effects.fires.size() >= 6:
			burn_shot = true; view.toggle_map(); view.player.position = bp + Vector3(12, 0, 12); view.player.position.y = ground.height_at(view.player.position.x, view.player.position.z); view.target = view.player.position
			view.yaw = 0.8; view.pitch = -0.3; view.dist = 16.0; view.place_camera()
			for fr in 40: await get_tree().process_frame
			await _shot("hwaseong_burn"); view.toggle_map()
	_check(burn_shot and t_timber() == tb_b and burn_cells.all(func(i): return not ground.has_plants(i) and ground.scorched.has(i)), "태워라: they burn it (flames and smoke); it's cleared, the ground's black, and no timber (%d cells)" % burn_cells.size())
	if box.visible: box.skip()
	# saving: leave and come back, it's all still there
	save_game()
	var copy: Node3D = load("res://missions/fortress/hwaseong.tscn").instantiate(); copy.reloaded = true; get_tree().root.add_child(copy)
	await get_tree().process_frame
	_check(copy.stores.timber() == t_timber() and copy.treasury.money() == t_money() and copy.ground.kind_of(bi) == ground.kind_of(bi) and copy.stores.earth() == t_earth() and copy.stores.mounds.size() == t_mounds().size() and copy.ground.cut.size() == t_cut().size() and not copy.ground.has_pine(pi) and copy.stores.logs_in_yard() == t_logs_in_yard(),
		"saved: come back and the money, timber, earth mounds, cut trees, packed trench and log pile are as you left them (%d cells cut)" % t_cut().size())
	_check(absf(copy.ground.hts[bi] - ground.hts[bi]) < 0.01 and copy.view.player.position.distance_to(view.player.position) < 0.5, "and the trench is still dug, you're where you were")
	copy.queue_free(); await get_tree().process_frame
	if box.visible: box.skip()
	await _shot("hwaseong_map_after")
	_check(ground.plant_mis.all(func(p): return p[0].visibility_range_end == 0.0), "on the map every tree shows, however far")
	var r_far := roundi(Groundworks.BRUSH_PX * view.m_per_px() / STEP)
	view.zoom(0.25); view.map_at = Vector2(hill.x + 30, hill.y); view.place_camera(); await get_tree().process_frame
	var r_near := roundi(Groundworks.BRUSH_PX * view.m_per_px() / STEP)
	_check(view.map_h < view.map_top() * 0.3 and r_near < r_far, "pinch in on the map: the brush stays the same size on screen, so it covers less ground (%d → %d cells)" % [r_far, r_near])
	await _shot("hwaseong_map_zoom")
	# planning the fortress: the King's gates are marked; draw the walls through them, set them, place parts, the stonemason's review
	view.toggle_map(); view.toggle_map(); await get_tree().process_frame
	if box.visible: box.skip()
	_check(plan.mode_b.visible and not plan.on and plan.parts.filter(func(p): return p.king).size() == 4 and plan.look.labels.size() == 4, "on the map: a plan / work switch; the King's four gates are marked and named")
	await _finger(plan.mode_b)
	_check(plan.on and plan.bar.visible and not work.visible and box.visible and box.who_l.text == "석수", "설계: the plan tools; the master stonemason explains (in Korean)")
	while box.visible: await _finger(box.next_b)
	await _shot("hwaseong_plan_start")
	var G := {}
	for p in plan.parts: if p.king: G[p.key] = Vector2(p.x, p.z)
	await _finger(plan.tool_bs.wall)
	await _sketch([G.north, G.north.lerp(G.east, 0.5) + Vector2(0, -6), G.east, G.east.lerp(G.south, 0.5) + Vector2(18, 0), G.south, G.south.lerp(G.west, 0.5) + Vector2(-60, 10), G.west, G.north + Vector2(-3, 2)])
	var w0: Dictionary = plan.walls[0] if not plan.walls.is_empty() else {}
	_check(plan.walls.size() == 1 and w0.closed and w0.pts.size() >= 6, "sketch a loop with your finger: it becomes a closed wall of %d points" % (w0.pts.size() if not w0.is_empty() else 0))
	_check(plan.parts.all(func(p): return not p.king or plan.on_wall(p)), "its corners snap onto the four gates")
	await _shot("hwaseong_plan_loop")
	var found: Array = plan.problems()
	_check(found.has(S.plan.review.stream) and not found.has(S.plan.review.no_loop), "it loops, but it crosses the stream with no floodgate")
	# a floodgate where it crosses: tap on the wall at the stream
	await _finger(plan.tool_bs.floodgate)
	for h in plan._crosses_stream(): await _tap_world(h + Vector2(6, 4))   # (a little off: it snaps onto the water)
	var n_parts: int = plan.parts.size()
	await _tap_world(G.north.lerp(G.south, 0.5) + Vector2(30, 0))   # (empty ground, with the last floodgate's panel open)
	_check(plan.parts.size() == n_parts and not plan.panel.visible, "with a part's panel open, tapping empty ground just closes it (no stray floodgate)")
	_check(plan.parts.filter(func(p): return p.kind == "floodgate").size() == plan._crosses_stream().size() and not plan.problems().has(S.plan.review.stream), "수문: tap the wall where the stream crosses: a floodgate sits on the wall there (%d)" % plan._crosses_stream().size())
	# settings: tap a stretch
	await _finger(plan.tool_bs.floodgate)   # (work.tool off)
	var e: Array = plan.seg_ends(w0, 0)
	await _tap_world(((e[0] as Vector2) + (e[1] as Vector2)) / 2 + ((e[1] as Vector2) - (e[0] as Vector2)).normalized() * 6.0)
	_check(plan.sel.get("wall", -1) == 0 and plan.panel.visible, "tap a stretch of wall: its settings")
	await _shot("hwaseong_plan_panel")
	var h0 := int(w0.segs[plan.sel.seg].h)
	plan.apply_set(w0.segs[plan.sel.seg], "h", h0 + 2); plan.apply_set(w0.segs[plan.sel.seg], "mat", "brick"); plan.apply_set(w0.segs[plan.sel.seg], "parapet", "both")
	_check(int(w0.segs[plan.sel.seg].h) == h0 + 2 and w0.segs[plan.sel.seg].mat == "brick" and w0.segs.filter(func(x): return x.mat == "brick").size() == 1, "height, material, parapet: just this stretch")
	plan.scope_all = true; plan.apply_set(w0.segs[plan.sel.seg], "t", 8); plan.scope_all = false
	_check(w0.segs.all(func(x): return int(x.t) == 8), "or the whole wall at once")
	plan.apply_set(w0.segs[plan.sel.seg], "h", 9); plan.apply_set(w0.segs[plan.sel.seg], "t", 3)
	_check(plan.problems().has(S.plan.review.thin), "tall and thin: the stonemason says it'll fall over")
	plan._undo(); plan._undo()
	_check(plan.problems().has(S.plan.review.thin) == false, "되돌리기: undo")
	w0 = plan.walls[0]
	var sk := 0; var hs := int(w0.segs[sk].h); var ts := int(w0.segs[sk].t)
	plan.apply_set(w0.segs[sk], "t", ts - 1); for k in 3: plan.apply_set(w0.segs[sk], "h", hs - 1 - k)
	plan._undo(); w0 = plan.walls[0]
	_check(int(w0.segs[sk].h) == hs and int(w0.segs[sk].t) == ts - 1, "pressing − three times on the height is one change: one undo takes it all back, not the thickness before it")
	plan._undo(); w0 = plan.walls[0]
	# a watchtower on its own falls; on the wall it's fine; the King's gates can't be deleted
	await _finger(plan.tool_bs.tower); await _tap_world((G.north + G.south) / 2 + Vector2(25, 0))   # (the middle of the fortress, nowhere near a wall)
	_check(plan.problems().has(S.plan.review.part_loose), "a watchtower placed away from the walls: it'll fall")
	await _finger(plan.tool_bs.delete); await _tap_world(Vector2(plan.parts.back().x, plan.parts.back().z)); await _tap_world(G.north)
	_check(not plan.parts.any(func(p): return p.kind == "tower") and plan.parts.filter(func(p): return p.king).size() == 4 and plan.parts.all(func(p): return not p.king or plan.on_wall(p)), "지우기: the tower goes; the King's gates stay (and the wall on them)")
	await _finger(plan.tool_bs.delete)
	# a gate across a gap: two open walls; with the gate tool tap one's end, then the other's
	var gq: Vector2 = (G.north + G.south) / 2 + Vector2(-40, 0)
	var nw0: int = plan.walls.size(); var mh0: float = view.map_h; var ma0: Vector2 = view.map_at
	view.zoom(0.2); view.map_at = gq; view.place_camera(); await get_tree().process_frame   # (zoomed in, as you would to draw it)
	await _finger(plan.tool_bs.wall)
	await _sketch([gq + Vector2(-30, 0), gq + Vector2(-4, 0)]); await _sketch([gq + Vector2(4, 0), gq + Vector2(30, 0)])
	await _finger(plan.tool_bs.gate)
	await _tap_world(gq + Vector2(-4, 0))
	_check(plan.walls.size() == nw0 + 2 and not plan.gate_end.is_empty() and t_note_shown("문 · gate: now tap"), "문 on a wall's open end: it asks for the end across the gap")
	await _tap_world(gq + Vector2(4, 0))
	var gg: Dictionary = plan.parts.back(); var gw := roundi(float(gg.size) * Construction.GATE_L / Ground.Q)
	_check(plan.walls.size() == nw0 + 1 and gg.kind == "gate" and plan.on_wall(gg) and Vector2(gg.x, gg.z).distance_to(gq) < 0.5 and gw == 32, "then the other end: a gate fills the gap (%d m) and the two walls join through it" % gw)
	_check(plan.panel.visible and plan.panel.box.find_children("*", "Label", true, false).any(func(l): return l.text == "32 m"), "its panel gives its width in metres (32 m), not × a size")
	await _tap_world(gq + Vector2(-30, 0)); await _tap_world(gq + Vector2(30, 0))
	_check(plan.parts.back() == gg and plan.walls.size() == nw0 + 1, "a gap wider than a gate can span (60 m): no gate")
	plan._undo(); plan._undo(); plan._undo()
	_check(plan.walls.size() == nw0 and not plan.parts.has(gg), "되돌리기 ×3: the gate, then the two walls, gone again")
	view.map_h = mh0; view.map_at = ma0; view.place_camera(); await get_tree().process_frame
	await _finger(plan.tool_bs.gate)
	# review → keep planning: the box closes
	plan.review()
	while box.next_b.is_visible_in_tree(): await _finger(box.next_b)
	await _finger(box.choice("더 고칠게요"))
	_check(not box.visible and plan.bar.visible, "검토 → 더 고칠게요 · keep planning: the box goes away, the plan tools are back")
	# review → mark the trench
	_fortress_price_check()
	var n_before := t_painted().size()
	plan.review()
	_check(box.visible and box.who_l.text == "석수", "검토: the stonemason looks it over")
	while box.next_b.is_visible_in_tree(): await _finger(box.next_b)
	await _finger(box.choice("이대로 파기"))
	var fp: Dictionary = plan.footprint()
	_check(not plan.on and work.visible and t_painted().size() > n_before and fp.keys().all(func(i): return t_painted().has(i) or t_queued().has(i) or ground.kind_of(i) in ["d", "p"]), "이대로 파기: the trench along the walls is marked (%d cells: cut where things grow, drain the mud, dig the rest)" % (t_painted().size() - n_before))
	_check(t_painted().values().has("cut") and t_painted().values().has("dig"), "…cutting and digging, ready to order")
	_process(0.6)
	_check(t_next_text().contains("명령하기"), "next step: " + t_next_text())
	if box.visible: box.skip()
	await _shot("hwaseong_plan_marked")
	view.toggle_map(); view.player.position = G.east + Vector2(14, 14) if false else Vector3(G.east.x + 14, 0, G.east.y + 16); view.player.position.y = ground.height_at(view.player.position.x, view.player.position.z); view.target = view.player.position
	view.yaw = 0.6; view.pitch = -0.3; view.dist = 30.0; view.place_camera(); await get_tree().process_frame
	await _shot("hwaseong_plan_3d")
	var wp: Vector2 = plan.walls[0].pts[1].lerp(plan.walls[0].pts[2], 0.4)
	view.player.position = Vector3(wp.x + 5, 0, wp.y + 6); view.player.position.y = ground.height_at(view.player.position.x, view.player.position.z); view.target = view.player.position
	view.yaw = 0.9; view.pitch = -0.25; view.dist = 9.0; view.place_camera(); await get_tree().process_frame
	await _shot("hwaseong_plan_close")
	view.toggle_map()
	# building: stretch 0 on packed trench, stretch 1 on unpacked trench, stretch 2 not dug at all
	if not view.map_view: view.toggle_map()
	await get_tree().process_frame
	if box.visible: box.skip()
	var wl: Dictionary = plan.walls[0]
	for i in construction._seg_cells(wl, 0): t_set_cell(i, "p")
	for i in construction._seg_cells(wl, 1): if not t_changed().get(i, "") in ["p"]: t_set_cell(i, "d")
	t_painted().clear(); t_queued().clear()
	for i in construction._seg_cells(wl, 2): if t_changed().get(i, "") in ["d", "p"]: t_set_cell(i, "")
	t_set_money(2000000); var tb0 := t_timber()
	await _finger(work.tool_bs.build)
	var qs: Array = []   # (where each stretch was tapped)
	for k in 3:
		var ee: Array = plan.seg_ends(wl, k); var best_q := Vector2.ZERO; var best_d := -1.0
		for fr in [0.5, 0.35, 0.65, 0.2, 0.8]:   # (a spot on the stretch clear of gates and floodgates: tapping those picks them instead)
			var q: Vector2 = (ee[0] as Vector2).lerp(ee[1], fr); var dmin := INF
			for part_q in plan.parts: dmin = minf(dmin, q.distance_to(Vector2(part_q.x, part_q.z)))
			if dmin > best_d: best_d = dmin; best_q = q
		await _tap_world(best_q); qs.append(best_q)
	_check(construction.selected.size() == 3 and work.cost_l.text.contains("쌓기 3구간"), "쌓기: tap three stretches of the plan to pick them (%s)" % work.cost_l.text.split("
")[-1])
	await _shot("hwaseong_build_pick")
	var mb := t_money()
	await _finger(work.order_b)
	_check(box.ko_text.begins_with("성벽을") and box.choice("쌓다") != null, "명령하기: 성벽을 ___ : 쌓다 (build), 허물다 (tear down), 옮기다 (move)")
	await _finger(box.choice("쌓다")); await get_tree().process_frame; await _finger(box.choice("쌓아라"))
	var heard_b := ""
	while box.visible: heard_b += box.ko_text; await _finger(box.next_b)
	_check(construction.jobs.size() == 2 and t_b(wl.segs[0]).state == "building" and t_b(wl.segs[1]).state == "building" and not t_built(wl.segs[2]), "two stretches start; the undug one can't (the trench isn't there)")
	_check(heard_b.contains("기초부터") and heard_b.contains("금이 갑니다") and t_money() == mb - construction.seg_cost(wl, 0) - construction.seg_cost(wl, 1) and t_timber() == tb0 - construction.timber_need(wl, 0) - construction.timber_need(wl, 1),
		"the foreman: dig the foundation first there; the unpacked one will crack. Paid for two (and %d timber for the brick stretch)" % (tb0 - t_timber()))
	_check(construction.carts.size() >= 2, "ox carts set off from the quarry with stone (%d)" % construction.carts.size())
	# calling one off part way: what's up stays, the rest is paid back; ordered again, it carries on for what's left
	for k in 6000:
		if int(t_b(wl.segs[0]).done) >= 2: break
		_process(TICK)
	var s0: Dictionary = wl.segs[0]; var u0 := construction.units_of(wl, 0); var d0 := int(t_b(s0).done)
	var m_c := t_money(); var t_c := t_timber(); var rows_c := t_work_rows().size()
	_check(t_orders().any(func(o): return int(o.ref) == int(t_b(s0).ref)) and rows_c >= 2, "each stretch under way has its row on the work list, with an ✕ to call it off")
	construction.cancel(int(t_b(s0).ref))
	var back := roundi(construction.seg_cost(wl, 0) * (1.0 - d0 / float(u0)))
	_check(t_b(s0).state == "stopped" and int(t_b(s0).done) == d0 and construction.jobs.size() == 1 and t_money() == m_c + back and not construction.carts.any(func(c): return is_same(c.job.get("wall"), wl) and int(c.job.get("seg", -1)) == 0),
		"✕ ✕: called off at %d of %d sections; they stay, the carts turn back, %s냥 comes back" % [d0, u0, Treasury.fmt(back)])
	for k in 300: _process(TICK)
	_check(int(t_b(s0).done) == d0 and plan.locked(s0), "nothing more goes up there; what's up stays locked in the plan")
	await _tap_world(qs[0]); var m_r := t_money()
	_check(construction.selected.size() == 2 and construction.picked_cost() == construction.seg_cost(wl, 2) + back, "pick it again: it costs only what's left (%s냥; the undug stretch is still picked too)" % Treasury.fmt(back))
	await _finger(work.order_b); await _finger(box.choice("쌓다")); await get_tree().process_frame; await _finger(box.choice("쌓아라"))
	while box.visible: await _finger(box.next_b)
	_check(t_b(s0).state == "building" and int(t_b(s0).done) == d0 and t_money() == m_r - back and construction.jobs.size() == 2, "ordered again: it carries on from section %d" % d0)
	# what's being built is locked in the plan: its line, its settings; undo leaves it alone
	var ptool: String = plan.tool; var pts0: Array = wl.pts.duplicate(); var picks0: Array = construction.selected.duplicate(); var nseg0: int = wl.segs.size()
	var em: Vector2 = ((plan.seg_ends(wl, 0)[0] as Vector2) + (plan.seg_ends(wl, 0)[1] as Vector2)) / 2
	plan.tool = "wall"; plan._press(plan._scr(wl.pts[0])); plan._release(plan._scr(wl.pts[0]) + Vector2(80, 0))
	_check(plan.drag.is_empty() and wl.pts == pts0 and t_note_shown("That wall is being built"), "a wall being built: its points can't be dragged")
	plan._press(plan._scr(em)); plan._release(plan._scr(em))
	_check(wl.pts == pts0 and wl.segs.size() == nseg0, "or split with a new point (that gave two stretches one building record)")
	plan.tool = "delete"; plan._press(plan._scr(em)); plan._release(plan._scr(em))
	_check(plan.walls.any(func(x): return is_same(x, wl)), "or deleted")
	plan.tool = ptool
	plan.sel = {"wall": plan.walls.find(wl), "seg": 0}; var lh := int(wl.segs[0].h); var lt2 := int(wl.segs[2].t)
	plan.apply_set(wl.segs[0], "h", lh + 3)
	_check(int(wl.segs[0].h) == lh and t_note_shown("That's being built (or built): its settings stay"), "a stretch being built: its height can't change (the stone wall would change with it)")
	plan.scope_all = true; plan.apply_set(wl.segs[0], "t", lt2 + 2); plan.scope_all = false
	_check(int(wl.segs[0].t) != lt2 + 2 and int(wl.segs[1].t) != lt2 + 2 and int(wl.segs[2].t) == lt2 + 2, "the whole wall at once: only the stretch not built changes")
	var lb0: Dictionary = t_b(wl.segs[0]); var walls0: Array = plan.walls.duplicate()
	plan._undo()
	_check(plan.walls.any(func(x): return is_same(x, wl)) and is_same(t_b(wl.segs[0]), lb0) and int(wl.segs[2].t) == lt2 and construction.jobs.all(func(j): return plan.walls.any(func(x): return is_same(x, j.wall))), "undo: the setting goes back; the wall being built is the same one the crew is building")
	plan.history.append(var_to_str({"walls": [], "parts": plan.parts}))   # (a step saved before this wall was drawn)
	plan._undo()
	_check(plan.walls.size() == 1 and is_same(plan.walls[0], wl) and wl.pts == pts0, "undo back past drawing it: the wall being built stays (it was dropped before)")
	plan.walls = walls0; plan.sel = {}; construction.selected = picks0; plan.redraw(); work.cost_text()
	view.toggle_map(); var mid0: Array = plan.seg_ends(wl, 0); var mp0: Vector2 = ((mid0[0] as Vector2) + (mid0[1] as Vector2)) / 2
	view.player.position = Vector3(mp0.x + 12, 0, mp0.y + 12); view.player.position.y = ground.height_at(view.player.position.x, view.player.position.z); view.target = view.player.position; view.yaw = 0.7; view.pitch = -0.3; view.dist = 22.0; view.place_camera()
	var shot_mid := false
	for k in 40000:
		_process(TICK)
		if talk_box_open(): box.skip()
		if not shot_mid and int(t_b(wl.segs[0]).done) > construction.units_of(wl, 0) / 2: shot_mid = true; await get_tree().process_frame; await _shot("hwaseong_build_rising")
		if t_b(wl.segs[0]).state != "building" and t_b(wl.segs[1]).state != "building": break
	_check(t_b(wl.segs[0]).state == "done" and int(t_b(wl.segs[0]).done) == construction.units_of(wl, 0), "the crew carries the stone up and the wall rises section by section: built (%d sections)" % int(t_b(wl.segs[0]).done))
	_check(construction.meshes.pieces.size() >= ceili(construction.units_of(wl, 0) / float(construction.meshes.CHUNK)) and construction.meshes.pieces.values().all(func(mi): return mi.mesh != null), "a real wall stands there now, earth bank behind it (in %d pieces: a section placed redraws only its own)" % construction.meshes.pieces.size())
	await get_tree().process_frame; await _shot("hwaseong_built")
	var ef1: Array = plan.seg_ends(wl, 1); var mid1: Vector2 = ((ef1[0] as Vector2) + (ef1[1] as Vector2)) / 2; var out1: Vector2 = -construction.inner_of(wl, 1)   # (looking at the unpacked stretch from outside, to see it go)
	if view.map_view: view.toggle_map()
	view.player.position = Vector3(mid1.x + out1.x * 8, 0, mid1.y + out1.y * 8); view.player.position.y = ground.height_at(view.player.position.x, view.player.position.z); view.target = view.player.position
	view.yaw = atan2(out1.x, out1.y); view.pitch = -0.25; view.dist = 22.0; view.place_camera()
	for k in 3000:
		_process(TICK)
		if talk_box_open(): box.skip()
		if t_b(wl.segs[1]).state == "fallen": break
	_check(t_b(wl.segs[0]).state == "done" and t_b(wl.segs[1]).state == "fallen", "the stretch on unpacked trench cracks, then falls; the packed one stands")
	var n_stones := effects.stones.size()
	for fr in 6: await get_tree().process_frame
	await _shot("hwaseong_collapse")
	for k in 90: _process(TICK)
	_check(n_stones > 10 and construction.falling.is_empty(), "it comes down: %d stones break loose and tumble, then the heap lies where it stood" % n_stones)
	# gates: the King's north gate (big: an urn wall, a two-storey pavilion) on packed ground; a gate off the walls falls once it's up
	if not view.map_view: view.toggle_map()
	await get_tree().process_frame
	if box.visible: box.skip()
	var gn: Dictionary = plan.parts.filter(func(p): return p.king and p.key == "north")[0]
	plan.parts.append({"id": plan._new_id(), "kind": "gate", "x": G.north.x + 30.0, "z": G.north.y + 70.0, "size": 1.0, "mat": "stone", "king": false})
	var gl: Dictionary = plan.parts.back(); plan.redraw()
	for q in [gn, gl]:
		for i in construction.part_cells(q): t_set_cell(i, "p")
	t_set_timber(200); t_set_money(2000000)
	if work.tool != "build": await _finger(work.tool_bs.build)
	await _tap_world(G.north); await _tap_world(Vector2(gl.x, gl.z))
	_check(construction.psel.size() == 2 and work.cost_l.text.contains("문 2"), "쌓기: tap two gates to pick them (%s)" % work.cost_l.text.split("
")[-1])
	var mg := t_money(); var tg := t_timber(); var lg0 := t_logs_in_yard()
	await _finger(work.order_b)
	_check(box.ko_text.begins_with("성벽과 성문을") and box.choice("쌓다") != null, "명령하기 with the gates (and the undug stretch still picked): 성벽과 성문을 ___")
	await _finger(box.choice("쌓다")); await get_tree().process_frame; await _finger(box.choice("쌓아라"))
	var heard_g := ""
	while box.visible: heard_g += box.ko_text; await _finger(box.next_b)
	_check(t_built(gn) and t_built(gl) and construction.jobs.filter(func(j): return j.has("part")).size() == 2 and t_money() == mg - construction.part_cost(gn) - construction.part_cost(gl) and t_timber() == tg - construction.gate_timber(gn) - construction.gate_timber(gl),
		"both gates start; paid %s냥 and %d timber" % [Treasury.fmt(mg - t_money()), tg - t_timber()])
	_check(t_logs_in_yard() == mini(t_timber() / 2, 120) and (t_logs_in_yard() < lg0 or tg - t_timber() < 2), "the timber spent comes off the yard's stack (%d logs, was %d)" % [t_logs_in_yard(), lg0])
	_check(heard_g.contains("목재를") and heard_g.contains("혼자 서면 무너집니다"), "the foreman: stone and timber are coming; the gate off the walls will fall")
	view.toggle_map()
	view.player.position = Vector3(G.north.x + 10, 0, G.north.y + 14); view.player.position.y = ground.height_at(view.player.position.x, view.player.position.z); view.target = view.player.position; view.yaw = 0.5; view.pitch = -0.28; view.dist = 20.0; view.place_camera()
	var shot_arch := false; var saw_wood := false
	for k in 60000:
		_process(TICK)
		if talk_box_open(): box.skip()
		if t_b(gn).get("stage", "") == "wood": saw_wood = true
		if not shot_arch and saw_wood: shot_arch = true; await get_tree().process_frame; await _shot("hwaseong_gate_base")
		if t_b(gn).state != "building" and t_b(gl).state != "building": break
	_check(saw_wood and t_b(gn).state == "done" and int(t_b(gn).done) == construction.gate_stone(gn) and int(t_b(gn).wood) == construction.gate_timber(gn), "the stone base and arch go up, then timber comes from the yard for the pavilion: the north gate is built (%d stone, %d timber)" % [int(t_b(gn).done), int(t_b(gn).wood)])
	view.player.position = Vector3(gn.x, ground.height_at(gn.x, gn.z), gn.z); view.target = view.player.position; view.dist = 30.0; view.pitch = -0.32
	for yy in [0.3, 0.3 + PI]:   # (from inside, then from outside: the urn wall)
		view.yaw = yy; view.place_camera(); await get_tree().process_frame; await _shot("hwaseong_gate_built" if yy < 1 else "hwaseong_gate_outside")
	for k in 1200:
		_process(TICK)
		if talk_box_open(): box.skip()
		if t_b(gl).state == "fallen": break
	_check(t_b(gl).state == "fallen" and t_b(gn).state == "done", "the gate standing on its own falls; the King's gate on the wall stands")
	view.toggle_map()
	# watchtowers: their settings; one with arched windows and a pavilion; a brick one with flat-topped windows and no pavilion (it cracks over them)
	if not view.map_view: view.toggle_map()
	await get_tree().process_frame
	if box.visible: box.skip()
	construction.selected.clear(); construction.psel.clear()
	var ew: Array = plan.seg_ends(plan.walls[0], 0)
	var tq1: Vector2 = (ew[0] as Vector2).lerp(ew[1], 0.35); var tq2: Vector2 = (ew[0] as Vector2).lerp(ew[1], 0.7)
	plan.parts.append({"id": plan._new_id(), "kind": "tower", "x": tq1.x, "z": tq1.y, "size": 1.0, "mat": "stone", "king": false}); var t1: Dictionary = plan.parts.back(); t1.merge(plan.TOWER.duplicate())
	plan.parts.append({"id": plan._new_id(), "kind": "tower", "x": tq2.x, "z": tq2.y, "size": 1.0, "mat": "brick", "king": false}); var t2: Dictionary = plan.parts.back(); t2.merge(plan.TOWER.duplicate())
	t1.win = 2.0; t1.h = 9.0; t2.win = 2.0; t2.win_top = "flat"; t2.roof = "no"
	for c in plan.panel.box.get_children(): c.free()
	plan.panel._part_panel(t1)
	var texts := ""
	for c in plan.panel.box.find_children("*", "", true, false):
		if c is Label or c is Button: texts += c.text + " | "
	_check(texts.contains("높이") and texts.contains("총안") and texts.contains("창 · windows") and texts.contains("창 위") and texts.contains("누각"), "a watchtower's settings: height, gun holes, windows, arched or flat window tops, a pavilion on top")
	for c in plan.panel.box.get_children(): c.free()
	t1.h = 4.0
	_check(plan.problems().has(S.plan.review.tower_low), "a watchtower lower than the wall: the stonemason says you can't see over it")
	t1.h = 9.0
	_check(not plan.problems().has(S.plan.review.tower_low) and plan.problems().has(S.plan.review.flat_windows), "flat-topped windows: he warns they'll crack")
	_check(plan.part_cost(t1) > plan.part_cost(t2), "the taller tower with a pavilion costs more (%s냥 vs %s냥)" % [Treasury.fmt(plan.part_cost(t1)), Treasury.fmt(plan.part_cost(t2))])
	for q in [t1, t2]:
		for i in construction.part_cells(q): t_set_cell(i, "p")
	t_set_timber(200); t_set_money(2000000); plan.redraw()
	if work.tool != "build": await _finger(work.tool_bs.build)
	await _tap_world(tq1); await _tap_world(tq2)
	_check(construction.psel.size() == 2 and work.cost_l.text.contains("망루 2"), "쌓기: tap two watchtowers to pick them (%s)" % work.cost_l.text.replace("\n", " "))
	var tt := t_timber()
	await _finger(work.order_b)
	_check(box.ko_text.begins_with("망루를") and box.choice("쌓다") != null, "명령하기: 망루를 ___")
	var tm := t_money(); var tw: int = construction.picked_cost() / 10
	await _finger(box.choice("허물다")); await get_tree().process_frame; await _finger(box.choice("허물어라"))
	var heard_t := ""
	while box.visible: heard_t += box.ko_text; await _finger(box.next_b)
	_check(heard_t.contains("허물 것이") and t_money() == tm - tw and not t_built(t1) and construction.psel.size() == 2 and t_note_shown("Wrong word: 허물다"), "허물어라 (tear down), the wrong verb: wages wasted (%s냥), nothing goes up, still picked" % Treasury.fmt(tw))
	await _finger(work.order_b)
	await _finger(box.choice("쌓다")); await get_tree().process_frame; await _finger(box.choice("쌓아라"))
	while box.visible: await _finger(box.next_b)
	_check(t_built(t1) and t_built(t2) and t_timber() == tt - construction.part_timber(t1) - construction.part_timber(t2), "both start; timber paid: the pavilion's, and the kilns for the brick one (%d)" % (tt - t_timber()))
	view.toggle_map()
	var rt: Array = construction.part_rect(t1); var tc: Vector2 = rt[0]; var tout: Vector2 = tc - tq1
	var mid_t: Vector2 = (tq1 + tq2) / 2 + tout.normalized() * 2.0
	view.player.position = Vector3(mid_t.x, 0, mid_t.y); view.player.position.y = ground.height_at(mid_t.x, mid_t.y); view.target = view.player.position
	view.yaw = atan2(tout.x, tout.y) + 0.5; view.pitch = -0.32; view.dist = 30.0; view.place_camera()   # (from outside the wall, looking along it at both towers)
	var saw_t := false; var t2_wood := false
	for k in 60000:
		_process(TICK)
		if talk_box_open(): box.skip()
		if t_b(t2).get("stage", "") == "wood": t2_wood = true
		if not saw_t and t_b(t1).get("stage", "") == "wood": saw_t = true; await get_tree().process_frame; await _shot("hwaseong_tower_body")
		if t_b(t1).state != "building" and t_b(t2).state != "building": break
	_check(saw_t and t_b(t1).state == "done" and int(t_b(t1).wood) == construction.gate_timber(t1), "the body rises, then the pavilion goes up on top: built")
	_check(not t2_wood and t_b(t2).state in ["done", "cracked"], "no pavilion: the brick tower is done when its body is")
	var hud_c: CanvasItem = work.order_b.get_parent().get_parent() as CanvasItem
	var to2 := tout.normalized(); var al2: Vector2 = ((ew[1] as Vector2) - (ew[0] as Vector2)).normalized()
	for vv in [[t1, 1.0], [t2, -1.0]]:   # (each tower up close from outside, a little to one side; the HUD hidden for the picture)
		var rq: Array = construction.part_rect(vv[0]); var cq: Vector2 = rq[0]
		view.player.position = Vector3(cq.x, ground.height_at(cq.x, cq.y), cq.y); view.target = view.player.position
		var cam_dir: Vector2 = (to2 + al2 * 0.6 * float(vv[1])).normalized(); view.yaw = atan2(cam_dir.x, cam_dir.y); view.pitch = -0.22; view.dist = 12.0; view.place_camera()
		if hud_c: hud_c.visible = false
		await get_tree().process_frame; await _shot("hwaseong_tower_built" if vv[1] > 0 else "hwaseong_tower_flat")
		if hud_c: hud_c.visible = true
	for k in 1500:
		_process(TICK)
		if talk_box_open(): box.skip()
		if t_b(t2).state == "cracked": break
	_check(t_b(t2).state == "cracked" and t_b(t2).get("why", "") == "flat" and t_b(t1).state == "done", "the flat-topped windows crack over the top; the arched ones hold")
	await get_tree().process_frame; await _shot("hwaseong_tower_cracked")
	view.toggle_map()
	# floodgates: the two at the crossings; one arched with grates and a pavilion, one flat-topped with neither (the stonemason warns; it cracks)
	if not view.map_view: view.toggle_map()
	await get_tree().process_frame
	if box.visible: box.skip()
	construction.selected.clear(); construction.psel.clear()
	var fgs: Array = plan.parts.filter(func(p): return p.kind == "floodgate")
	var f1: Dictionary = fgs[0]; var f2: Dictionary = fgs[1]
	f2.top = "flat"; f2.grates = "no"; f2.roof = "no"
	for c in plan.panel.box.get_children(): c.free()
	plan.panel._part_panel(f1)
	var ftexts := ""
	for c in plan.panel.box.find_children("*", "", true, false):
		if c is Label or c is Button: ftexts += c.text + " | "
	for c in plan.panel.box.get_children(): c.free()
	_check(ftexts.contains("물길 · water passages") and ftexts.contains("홍예") and ftexts.contains("쇠창살") and ftexts.contains("누각"), "a floodgate's settings: how many passages, arched or flat, iron grates, a pavilion")
	_check(plan.problems().has(S.plan.review.no_grates) and plan.problems().has(S.plan.review.flood_flat) and not plan.problems().has(S.plan.review.stream), "no grates and flat tops: the stonemason warns about both (and the crossings are covered)")
	t_set_money(2000000); t_set_timber(200)
	if work.tool != "build": await _finger(work.tool_bs.build)
	await _tap_world(Vector2(f1.x, f1.z)); await _tap_world(Vector2(f2.x, f2.z))
	_check(construction.psel.size() == 2 and work.cost_l.text.contains("수문 2"), "쌓기: tap both floodgates (%s)" % work.cost_l.text.replace("\n", " "))
	stores.take_earth(Vector3(f1.x, 0, f1.z), t_earth())   # (no earth for the cofferdams yet)
	var fm0 := t_money()
	await _finger(work.order_b); await _finger(box.choice("쌓다")); await get_tree().process_frame; await _finger(box.choice("쌓아라"))
	var heard_ne := ""
	while box.visible: heard_ne += box.ko_text; await _finger(box.next_b)
	_check(heard_ne.contains(S.build.no_earth_dam) and t_money() == fm0 and not t_built(f1) and construction.psel.size() == 2 and t_note_shown("Not enough earth to dam"), "no earth for the cofferdams: the foreman says so, nothing is paid or started")
	t_add_earth(Vector3(f1.x + 12.0, 0, f1.z + 12.0), 80); var fe0 := t_earth()
	await _finger(work.order_b)
	_check(box.ko_text.begins_with("수문을"), "명령하기: 수문을 ___")
	await _finger(box.choice("쌓다")); await get_tree().process_frame; await _finger(box.choice("쌓아라"))
	var heard_f := ""
	while box.visible: heard_f += box.ko_text; await _finger(box.next_b)
	_check(t_built(f1) and t_b(f1).stage == "dam" and heard_f.contains("물막이를"), "they start with a cofferdam: 먼저 물막이를 쌓아 물길을 돌리겠습니다")
	view.toggle_map()
	var fs1: Array = construction.stream_at(Vector2(f1.x, f1.z)); var fdn: Vector2 = fs1[1]
	view.player.position = Vector3(f1.x, 0, f1.z) + Vector3(fdn.x, 0, fdn.y) * 10.0; view.player.position.y = ground.height_at(view.player.position.x, view.player.position.z); view.target = view.player.position
	view.yaw = atan2(fdn.x, fdn.y); view.pitch = -0.3; view.dist = 16.0; view.place_camera()
	var shot_dam := false; var f2_wood := false
	for k in 80000:
		_process(TICK)
		if talk_box_open(): box.skip()
		if t_b(f2).get("stage", "") == "wood": f2_wood = true
		if not shot_dam and t_b(f1).get("stage", "") == "stone" and int(t_b(f1).done) > construction.gate_stone(f1) / 2: shot_dam = true; await get_tree().process_frame; await _shot("hwaseong_flood_building")
		if t_b(f1).state != "building" and t_b(f2).state != "building": break
	_check(t_earth() <= fe0 - 2 * int(S.build.dam_units) * int(S.build.dam_earth), "the dams take earth from the mounds (%d used)" % (fe0 - t_earth()))
	_check(t_b(f1).state == "done" and t_b(f1).get("dam_gone", false) and int(t_b(f1).wood) == construction.gate_timber(f1), "dam, then piers and arches, then the pavilion; the dam comes down: built")
	_check(not f2_wood and t_b(f2).state in ["done", "cracked"], "no pavilion: the second is done when its stone is")
	var hud_f: CanvasItem = work.order_b.get_parent().get_parent() as CanvasItem
	view.player.position = Vector3(f1.x, 0, f1.z) + Vector3(fdn.x, 0, fdn.y) * 4.0; view.player.position.y = ground.height_at(view.player.position.x, view.player.position.z); view.target = view.player.position
	view.yaw = atan2(fdn.x, fdn.y) + 0.4; view.pitch = -0.18; view.dist = 14.0; view.place_camera()
	hud_f.visible = false; await get_tree().process_frame; await _shot("hwaseong_flood_built"); hud_f.visible = true
	for k in 1500:
		_process(TICK)
		if talk_box_open(): box.skip()
		if t_b(f2).state == "cracked": break
	_check(t_b(f2).state == "cracked" and t_b(f2).get("why", "") == "flat", "the flat-topped floodgate cracks over its passages")
	# a wall across the stream with no floodgate: the water backs up and washes it out
	view.toggle_map()
	await get_tree().process_frame
	if box.visible: box.skip()
	var wsl: Array = ground.D.stream[0]; var wsi := 110
	var wsp := Vector2(wsl[wsi][0], wsl[wsi][1]); var wsd := (Vector2(wsl[wsi + 1][0], wsl[wsi + 1][1]) - wsp).normalized(); var wsx := Vector2(-wsd.y, wsd.x)
	plan.walls.append({"id": plan._new_id(), "pts": [wsp - wsx * 9.0, wsp + wsx * 9.0], "closed": false, "segs": [plan._copy_seg(plan.DEFAULT)]})
	var wx: Dictionary = plan.walls.back(); var wxi: int = plan.walls.size() - 1
	for i in construction._seg_cells(wx, 0): t_set_cell(i, "p")
	plan.redraw(); construction.selected.clear(); construction.psel.clear(); construction.selected.append([wxi, 0])
	await _finger(work.order_b); await _finger(box.choice("쌓다")); await get_tree().process_frame; await _finger(box.choice("쌓아라"))
	var heard_w := ""
	while box.visible: heard_w += box.ko_text; await _finger(box.next_b)
	_check(heard_w.contains("수문이 없습니다") and t_built(wx.segs[0]), "a wall across the stream with no floodgate: the foreman warns, it goes up anyway")
	view.toggle_map()
	for k in 40000:
		_process(TICK)
		if talk_box_open(): box.skip()
		if t_built(wx.segs[0]) and t_b(wx.segs[0]).state == "fallen": break
	_check(t_b(wx.segs[0]).state == "fallen" and t_b(wx.segs[0]).get("why", "") == "stream", "the water backs up behind it and washes it out")
	plan.walls.remove_at(wxi); plan.redraw()
	view.toggle_map()
	view.toggle_map()
	# saved with everything else
	save_game()
	var copy2: Node3D = load("res://missions/fortress/hwaseong.tscn").instantiate(); copy2.reloaded = true; get_tree().root.add_child(copy2)
	await get_tree().process_frame
	_check(t_built(copy2.plan.walls[0].segs[0]) and t_b(copy2.plan.walls[0].segs[0]).state == "done", "the built wall is saved too")
	_check(copy2.plan.parts.any(func(p): return p.king and p.key == "north" and t_built(p) and t_b(p).state == "done"), "and the built gate")
	_check(copy2.plan.parts.any(func(p): return p.kind == "tower" and p.get("win_top", "") == "flat" and p.get("roof", "") == "no" and t_built(p) and t_b(p).state == "cracked"), "and the towers, with their settings")
	_check(copy2.plan.walls.size() == plan.walls.size() and copy2.plan.walls[0].pts.size() == plan.walls[0].pts.size() and copy2.plan.parts.size() == plan.parts.size() and copy2.plan.walls[0].closed, "the plan is saved: walls, their settings, the parts")
	copy2.queue_free(); await get_tree().process_frame
	view.toggle_map()
	await _market_check()
	await _letters_check()
	_calendar_check()
	await _plea_check()
	await _roads_check()
	await _sheds_check()
	await _weather_check()
	await _royal_check()
	await _injuries_check()
	await _war_check()
	await _debug_check()
	await _old_save_check()
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)


# ---------------------------------------------------------------- the King's market
## Planned inside the ring; it needs no trench, only cleared ground; ordered on its own with 짓다 (a building), not 쌓다;
## footing stones from the quarry, then timber stalls from the yard; it stands on its own and never falls.
func _market_check() -> void:
	var w0: Dictionary = plan.walls[0]; var mid := Vector2.ZERO
	for q in w0.pts: mid += q
	mid /= w0.pts.size()
	_check(w0.closed and plan.inside_walls(mid) and not plan.inside_walls(mid + Vector2(5000, 0)), "inside the ring of wall, or not")
	var loose_before := plan.problem_list().filter(func(pr): return String(pr[0]).contains("on its own")).size()
	plan.parts.append({"id": plan._new_id(), "kind": "market", "x": mid.x, "z": mid.y, "size": 1.0, "mat": "stone", "king": false})
	var m: Dictionary = plan.parts.back(); plan.redraw()
	_check(not plan.loose(m) and plan.part_cost(m) == int(S.plan.cost.market) and plan.problem_list().filter(func(pr): return String(pr[0]).contains("on its own")).size() == loose_before, "장터: a market stands on its own (not a part off the walls), %s냥" % Treasury.fmt(plan.part_cost(m)))
	var cells: Array = construction.part_cells(m)
	if not cells.any(func(i): return ground.has_plants(i)): ground.set_cell(cells[0], "b")   # (brush on it, to see it refused)
	t_set_money(300000); t_set_timber(200)
	construction.selected.clear(); construction.psel.clear(); construction.psel.append(m)
	await _finger(work.order_b); await _finger(box.choice("짓다")); await get_tree().process_frame; await _finger(box.choice("지어라"))
	while box.visible: await _finger(box.next_b)
	_check(not t_built(m) and t_note_shown("It can't be built yet: trees or brush"), "brush where it goes: it can't be built until it's cleared")
	var growing: Array = cells.filter(func(i): return ground.has_plants(i))
	var was_map := view.map_view; var marks_before: Dictionary = t_painted().duplicate()
	if not was_map: view.toggle_map()
	view.map_at = Vector2(m.x, m.z); view.place_camera(); await get_tree().process_frame
	for i in growing:   # 베기 painted where it grows, as a finger would (the playtester's market spot marked nothing)
		groundworks.paint_at(view.cam.unproject_position(Vector3((i % W) * STEP + STEP / 2, ground.height_at((i % W) * STEP + STEP / 2, (i / W) * STEP + STEP / 2), (i / W) * STEP + STEP / 2)), "cut")
	_check(growing.all(func(i): return t_painted().get(i, "") == "cut"), "베기 over it marks what grows there (%d of %d cells)" % [growing.filter(func(i): return t_painted().get(i, "") == "cut").size(), growing.size()])
	groundworks.painted = marks_before   # (the brush caught growing cells round it too: back as they were)
	for i in growing: ground.remove_plant(i)
	if not was_map: view.toggle_map()
	while box.visible: box.skip()   # (the map's opening line, if it spoke)
	await get_tree().create_timer(0.5).timeout
	construction.selected.append([0, 0])
	await _finger(work.order_b)
	_check(t_note_shown("Order the market (and sheds) on their own") and not box.visible, "picked with a stretch of wall: order it on its own (walls are 쌓다, a market 짓다)")
	construction.selected.clear()
	await _finger(work.order_b)
	_check(box.choice("짓다") != null and box.choice("쌓다") != null, "장터를 ___: 짓다 (build a building), or 쌓다 (stack)")
	await _finger(box.choice("짓다")); await get_tree().process_frame; await _finger(box.choice("지어라"))
	while box.visible: await _finger(box.next_b)
	_check(t_built(m) and t_b(m).stage == "stone" and not t_b(m).loose, "지어라: footing stones come by ox cart")
	for k in 40000:
		_process(TICK)
		if talk_box_open(): box.skip()
		if t_b(m).state == "done": break
	_check(t_b(m).state == "done" and int(t_b(m).wood) == construction.gate_timber(m), "then timber stalls from the yard: the market is built")
	if view.map_view: view.toggle_map()
	view.player.position = Vector3(mid.x + 6, 0, mid.y + 6); view.target = Vector3(mid.x, 0, mid.y); view.yaw = 0.8; view.pitch = -0.5; view.dist = 14.0; view.place_camera()
	await get_tree().process_frame; await _shot("hwaseong_market")
	view.toggle_map()
	for k in 300: _process(TICK)
	_check(t_b(m).state == "done", "and it stands: no wall needed, nothing to fall")
	# the King's orders: each counts once it's built and standing
	var os: Array = kings_orders.orders()
	_check(os.size() == 6 and os[3][1] and os[5][1], "어명: six orders; the market inside the walls is met, and the wages")
	_check(not kings_orders.all_met(), "not all met yet: %s" % ", ".join(os.filter(func(o): return not o[1]).map(func(o): return String(o[0]) + " (" + String(o[2]) + ")")))
	await _finger(orders_b)
	_check(kings_orders.visible and kings_orders.rows.get_child_count() == 6, "the 어명 button opens the list")
	await get_tree().process_frame; await _shot("hwaseong_orders")
	await _finger(orders_b)
	_check(not kings_orders.visible, "and closes it")


# ---------------------------------------------------------------- letters to Henry
## Every line in the user's doc: its When is an event the site announces, its right letters come out all right, and
## each wrong letter gets the fact it names wrong and no other. Then the whole relay: the stonemason spoke when a wall
## cracked (earlier in this test), you write with a fact left out, Henry asks, you answer, the firm gains; a wrong
## letter costs it; it's all saved.
func _letters_check() -> void:
	var bad: Array = []
	for l in letters.lines:
		if not l.when in Letters.EVENTS: bad.append("%s: When %s isn't an event" % [l.id, l.when])
		for r in l.right:
			var got := LetterCheck.check(r, l.facts)
			if got.values().any(func(v): return v != "right"): bad.append("%s right letter %s → %s" % [l.id, r.left(40), got])
		for w in l.wrong:
			var got := LetterCheck.check(w[0], l.facts)
			if got[w[1]] != "wrong" or got.keys().any(func(k): return k != w[1] and got[k] == "wrong"): bad.append("%s wrong letter %s → %s" % [l.id, String(w[0]).left(40), got])
	_check(bad.is_empty(), "every line's test letters from the doc read as they should (%d lines)%s" % [letters.lines.size(), "" if bad.is_empty() else ": " + "; ".join(bad.slice(0, 4))])
	_check(LetterCheck.check("They did not pound it, and never in thin layers.", letters.line("packing").facts) == {"pound": "wrong", "thin layers": "wrong", "until it bounces": "left_out"}, "not and never turn a fact round; a fact not mentioned is left out, not wrong")
	_check(letters.said.has("packing") and letters.waiting.has("packing"), "when the wall cracked, the stonemason told you how the earth should be packed (waiting for your letter)")
	var ph := {"id": "ph", "who": "석수 · the stonemason", "when": "fell_loose", "ko": "", "means": "", "words": {}, "facts": []}
	letters.lines.append(ph); letters.heard("fell_loose"); await get_tree().process_frame
	_check(box.visible and box.ko_text.contains("line to come") and not letters.waiting.has("ph"), "a line not written yet: said as a placeholder in brackets, and it's in no letter")
	box.skip(); letters.lines.erase(ph)
	_check(letter_b.text.begins_with("편지 1"), "the letter button says one thing is waiting to be told")
	var was := letters.dollars
	await _finger(letter_b)
	_check(letter_view.visible and not letter_view.send_b.disabled, "편지 opens the letter screen, ready to write")
	letter_view.pen.text = "Dear Henry, the mason says they pound the earth in thin layers, a hand deep at a time."
	await get_tree().process_frame; await _shot("hwaseong_letter")
	await _finger(letter_view.send_b)
	_check(letters.asking.size() == 1 and letters.last_from_him().contains("How long did they pound each layer?") and letters.dollars == was, "a fact left out: Henry asks about it instead of guessing; nothing lost yet")
	letter_view.pen.text = "They keep ramming each layer until the rammer springs back."
	await _finger(letter_view.send_b)
	_check(letters.asking.is_empty() and letters.waiting.is_empty() and letters.dollars == was + 1800 and letters.last_from_him().contains("Boston"), "answered: every fact right, the firm gains $1,800 on the Boston job")
	_check(letter_b.text == "편지\nletter" and letter_view.send_b.disabled, "nothing left to tell: the button's count goes, and there's nothing to send")
	await _finger(letter_view.close_b)
	_check(not letter_view.visible, "닫기 closes it")
	letters.waiting = ["packing"]   # (told again, to try a wrong letter)
	letters.send("They pound the earth in one thick layer until it bounces back.")
	_check(letters.asking.is_empty() and letters.dollars == was + 1800 - 2400 and letters.last_from_him().contains("Hartford"), "a wrong fact: Henry builds it that way and the firm loses $2,400")
	save_game()
	var copy: Node3D = load("res://missions/fortress/hwaseong.tscn").instantiate(); copy.reloaded = true; get_tree().root.add_child(copy)
	await get_tree().process_frame
	_check(copy.letters.dollars == letters.dollars and copy.letters.said.has("packing") and copy.letters.post.size() == letters.post.size(), "the letters and the firm's money are saved")
	copy.queue_free(); await get_tree().process_frame


# ---------------------------------------------------------------- the calendar
func _calendar_check() -> void:
	_check(calendar.text(0) == "1794년 2월 28일" and calendar.text(2) == "1794년 3월 2일" and calendar.text(307) == "1795년 1월 1일", "the date: the work began 28 Feb 1794; two days on it's 3월 2일; the year turns")
	_check(date_l.text.begins_with(calendar.text()) and calendar.clock > 0.0, "the date shows on the site, and the clock has been running (%s)" % calendar.text())


# ---------------------------------------------------------------- the war
## A general's warning a month ahead (his line still a placeholder: the bare facts); the attack pops up and the site
## stops; skipped, the rest is fought in a moment; what it did (money from the King and settlers, or what was carried
## off). The fight itself, on made-up fields: a full ring holds the big army; a gap on its side, or no walls, lets it
## in. Damage mended with 고치다; one damaged too badly falls. Dead workers hired back with 구하다. Then 완공, skipping
## ahead to the general's warning and the big attack, and the end.
func _war_check() -> void:
	if box.visible: box.skip()
	if not view.map_view: view.toggle_map()
	war.held_off = false; war.rng.seed = 7
	war.coming = {"side": "north", "comes": true, "said": "north", "conf": "sure", "warned": true, "visited": false, "final": false}
	war.next_day = calendar.days() + 31
	calendar.skip(1)
	_check(war.coming.visited and box.visible and box.ko_text.contains("north · pretty sure"), "a month before, a general rides in: his warning (the user's line to come; for now the bare facts: north, pretty sure)")
	box.skip()
	var money0 := t_money(); var raids0 := war.raids.size(); var people0 := town.people; var fav0 := plea.favour
	calendar.skip(30)
	_check(get_tree().paused and battle_view.visible and battle_view.title_l.text.contains("north"), "the attack comes: the site stops and the fight shows from above (%s)" % battle_view.title_l.text)
	for k in 20: await get_tree().process_frame
	await _shot("hwaseong_battle")
	await _finger(battle_view.skip_b)
	for k in 2000:
		await get_tree().process_frame
		if battle_view.result_pc.visible: break
	_check(battle_view.result_pc.visible and war.battle.over, "건너뛰기: the rest of the fight runs to its end; what happened shows (%s)" % battle_view.result_l.text.replace("\n", " / "))
	var res: Dictionary = war.battle.result()
	await _finger(battle_view.close_b)
	_check(not get_tree().paused and not battle_view.visible and war.raids.size() == raids0 + 1 and war.next_day > calendar.days(), "closed: the site goes on, and the next attack is planned")
	if res.held: _check(t_money() == money0 + int(S.war.reward) and plea.favour == fav0 + 1 and town.people >= people0 + int(S.war.settlers.after_win), "held: the King sends %s냥, he's pleased, more people settle" % Treasury.fmt(int(S.war.reward)))
	else: _check(t_money() < money0 and int(res.civilians_dead) >= 0, "lost: they carried money off")
	# the fight on made-up fields (the same rules): the walls decide it
	var big := {"bands": [{"kind": "army", "n": int(S.war.final.army), "rams": int(S.war.final.rams), "cannons": int(S.war.final.cannons), "side": Vector2(0, -1)}], "soldiers": int(S.war.soldiers), "field_army": 0, "people": 3000}
	var outcome := func(field: Dictionary) -> Dictionary:
		var b := Battle.new(); b.setup(field, big.duplicate(true), 11); b.run_to_end(); return b.result()
	var full: Dictionary = outcome.call(_ring_field(false)); var gap: Dictionary = outcome.call(_ring_field(true))
	var open: Dictionary = outcome.call({"segs": [], "gates": [], "towers": [], "market": {}, "town": Vector2(250, 220), "inside": func(_p): return false, "ring": false})
	_check(full.held and int(full.civilians_dead) == 0, "a full ring of wall with its gates and towers holds the big army (%d of them dead, %d soldiers lost)" % [full.enemy_dead, full.soldiers_dead])
	_check(not gap.held and not open.held, "a gap in the wall on their side lets them into the town (%d killed); with no walls at all they walk in" % gap.civilians_dead)
	# damage, and mending it
	var wi := -1; var k := -1
	for i in plan.walls.size():
		for j in plan.walls[i].segs.size():
			if k < 0 and t_b(plan.walls[i].segs[j]).get("state", "") == "done": wi = i; k = j
	var seg: Dictionary = plan.walls[wi].segs[k]
	_check(construction.damage(seg.id, 0.4) == "damaged" and t_b(seg).state == "damaged" and construction.standing(seg), "an attack's damage: the stretch still stands, damaged")
	var cols: PackedColorArray = plan.look.ghost.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] if plan.look.ghost.mesh.get_surface_count() > 0 else PackedColorArray()
	var red := false
	for c in cols: red = red or (Vector4(c.r, c.g, c.b, c.a) - Vector4(plan.look.HURT.r, plan.look.HURT.g, plan.look.HURT.b, plan.look.HURT.a)).length() < 0.01   # (stored in less precision)
	_check(red, "on the map it shows red, to find and mend")
	_check(construction.repair_cost(seg, plan.walls[wi], k) == roundi(construction.seg_cost(plan.walls[wi], k) * 0.4 * construction.REPAIR), "mending it costs by how bad it is: %s냥" % Treasury.fmt(construction.repair_cost(seg, plan.walls[wi], k)))
	while box.visible and box.next_b.visible: await _finger(box.next_b)   # (the messenger's line after the attack: heard first)
	await get_tree().create_timer(0.5).timeout   # (not taken for a fast second tap on 다음)
	t_set_money(300000)
	construction.selected.clear(); construction.psel.clear(); construction.selected.append([wi, k])
	await _finger(work.order_b)
	_check(box.choice("고치다") != null and box.choice("허물다") != null, "성벽을 ___: 고치다 (mend), or 허물다 (tear down)")
	await _finger(box.choice("고치다")); await get_tree().process_frame; await _finger(box.choice("고쳐라"))
	while box.visible: await _finger(box.next_b)
	_check(t_b(seg).state == "repairing", "고쳐라: stone comes by ox cart and the crew sets it back")
	for n in 40000:
		_process(TICK)
		if talk_box_open(): box.skip()
		if t_b(seg).state != "repairing": break
	_check(t_b(seg).state == "done" and not t_b(seg).has("harm"), "mended: it stands as it was built")
	_check(construction.damage(seg.id, 0.8) == "fell" and t_b(seg).state == "fallen", "damaged too badly, it comes down: built again, not mended")
	for n in 200: _process(TICK)
	# workers killed, hired back
	var crew0: int = crew.size()
	crew.lose(2)
	for n in 4000:
		_process(TICK)
		if crew.size() == crew0 - 2: break
	_check(crew.size() == crew0 - 2 and crew.missing() == 2 and hire_b.visible, "two workers killed: the crew is smaller until you hire more (일꾼 구하기)")
	var m0 := t_money()
	await _finger(hire_b); await _finger(box.choice("구하다")); await get_tree().process_frame; await _finger(box.choice("구해라"))
	while box.visible: await _finger(box.next_b)
	_check(crew.size() == crew0 and t_money() == m0 - 2 * int(S.war.hire_fee) and not hire_b.visible, "일꾼을 구해라: two new workers, %s냥 to take them on" % Treasury.fmt(2 * int(S.war.hire_fee)))
	# 완공: the big attack is coming; skip ahead to it
	kings_orders.toggle()
	await _finger(kings_orders.finish_b); await _finger(kings_orders.finish_b)
	_check(war.finished and war.coming.final and war.days_left() >= int(S.war.final.wait[0]) - 1, "완공 (tapped twice): the big attack is coming, in %d days" % war.days_left())
	kings_orders.toggle(); _war_buttons()
	_check(skip_b.visible, "건너뛰기: skip ahead")
	await _finger(skip_b)
	_check(box.visible and box.ko_text.contains("the big attack"), "skipped to the general's warning of the big attack (%s)" % calendar.text())
	box.skip()
	await _finger(skip_b)
	_check(get_tree().paused and battle_view.visible, "and to the attack itself")
	await _finger(battle_view.skip_b)
	for n in 3000:
		await get_tree().process_frame
		if battle_view.result_pc.visible: break
	_check(battle_view.result_pc.visible and (not war.battle.broke_in or not war.battle.ways_in.is_empty()), "where they got in, kept for the map (%s)" % ", ".join(war.battle.ways_in.values().map(func(w): return "%s %d" % [w.how, w.n])))
	await get_tree().process_frame; await _shot("hwaseong_battle_end")
	await _finger(battle_view.close_b)
	_check(war.outcome in ["won", "lost"] and end_pc != null and end_pc.visible, "the end: the fortress %s" % ("held: mission complete" if war.outcome == "won" else "fell: mission failed"))
	await get_tree().process_frame; await _shot("hwaseong_end")
	end_pc.queue_free()


func _ring_field(gap: bool) -> Dictionary:   # (tester) a made-up fortress: a ring of 16 stretches, four gates, eight towers (a gap: no wall on the north)
	var c := Vector2(250, 220); var R := 110.0; var pts := PackedVector2Array()
	for i in 16: pts.append(c + Vector2(cos(i * TAU / 16), sin(i * TAU / 16)) * R)
	var segs: Array = []
	for i in 16:
		var mid := (pts[i] + pts[(i + 1) % 16]) / 2
		segs.append({"id": i, "a": pts[i], "b": pts[(i + 1) % 16], "height": 0.0 if gap and (mid - c).normalized().dot(Vector2(0, -1)) > 0.95 else 1.0, "unfinished": false})
	var gates: Array = []
	for d in [Vector2(0, -1), Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0)]: gates.append({"id": 100 + gates.size(), "pos": c + d * R, "big": d.y != 0, "open": false})
	var towers: Array = []
	for i in 8: towers.append({"id": 200 + i, "pos": c + Vector2(cos(i * TAU / 8 + 0.2), sin(i * TAU / 8 + 0.2)) * R})
	return {"segs": segs, "gates": gates, "towers": towers, "market": {}, "town": c, "inside": func(p): return Geometry2D.is_point_in_polygon(p, pts), "ring": true}


# ---------------------------------------------------------------- roads
## Drawn in 설계 like a wall (길 · road); picked with 쌓기, ordered on their own with 닦다; built a section at a time from the
## mounds' earth; carts take the road where it's quicker, and the crew walks faster on it.
func _roads_check() -> void:
	if box.visible: box.skip()
	if not view.map_view: view.toggle_map()
	var a := Vector2.ZERO; var b := Vector2.ZERO   # a stretch of firm, clear, dry ground near the camp, 24 m long, clear of the walls
	var fp: Dictionary = plan.footprint()
	for dir in [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1), Vector2(1, 1).normalized(), Vector2(-1, 1).normalized()]:
		for off in range(4, 60, 4):
			var dv: Vector2 = dir; var p: Vector2 = Vector2(crew.camp_at.x, crew.camp_at.z) + dv * off; var ok := true
			for s in 17:
				var q: Vector2 = p + dv * s * 2.0; var c := int(q.y / STEP) * W + int(q.x / STEP)
				if ground.kind_of(c) != "f" or ground.has_plants(c) or fp.has(c) or fp.has(c + 1) or fp.has(c - 1) or fp.has(c + W) or fp.has(c - W): ok = false; break
			if ok and roads._blocked(p, p + dv * 32.0) == "": a = p + dv * 4.0; b = p + dv * 28.0; break   # (room either side: a finger's line isn't exact)
		if a != b: break
	_check(a != b, "firm clear ground for a road near the camp (%s → %s)" % [a, b])
	view.map_at = (a + b) / 2; view.zoom(0.35); view.place_camera(); await get_tree().process_frame
	if not plan.on: await _finger(plan.mode_b)
	await _finger(plan.tool_bs.road)
	await _sketch([a, (a + b) / 2, b])
	_check(roads.lines.size() == 1 and roads.sections(roads.lines[0]).size() >= 20, "길 · road: drawn like a wall (%d sections of %d m)" % [roads.sections(roads.lines[0]).size() if not roads.lines.is_empty() else 0, int(S.roads.unit_m)])
	await _finger(plan.mode_b)
	await _finger(work.tool_bs.build)
	if box.visible: box.skip()
	var mid := (a + b) / 2
	var sp := view.cam.unproject_position(Vector3(mid.x, ground.height_at(mid.x, mid.y), mid.y))
	await _tap_world(mid)
	_check(roads.has_picks() and work.cost_l.text.contains("길"), "쌓기: tap the road to pick it; the cost line shows it: " + work.cost_l.text.replace("\n", " "))
	var m0 := t_money(); var cost := roads.picked_cost()
	await _finger(work.order_b)
	_check(box.ko_text.begins_with("길을") and box.choice("닦다") != null, "명령하기: 길을 ___ : 닦다 (make a road), 쓸다, 막다")
	if box.choice("닦다") == null: box.skip(); return
	await _finger(box.choice("닦다")); await get_tree().process_frame; await _finger(box.choice("닦아라"))
	while box.visible: await _finger(box.next_b)
	var r: Dictionary = roads.lines[0]
	_check(not (r.ordered as Array).has(false) and t_money() == m0 - cost, "닦아라: the whole road ordered, the wages paid (%s냥)" % Treasury.fmt(cost))
	for k in 20000:
		if not (r.done as Array).has(false): break
		_process(TICK)
		if box.visible and done_lines.has(box.ko_text): box.skip()
	_check(not (r.done as Array).has(false), "the crew rams earth from the mounds along it, section by section: the road is built")
	await get_tree().process_frame; await _shot("hwaseong_road_map")
	view.toggle_map(); view.player.position = Vector3(mid.x + 8, 0, mid.y + 8); view.player.position.y = ground.height_at(view.player.position.x, view.player.position.z); view.target = view.player.position; view.yaw = 0.8; view.pitch = -0.35; view.dist = 16.0; view.place_camera()
	await get_tree().process_frame; await _shot("hwaseong_road"); view.toggle_map()
	var on := Vector3(mid.x, 0, mid.y)
	_check(roads.speed_at(on) == float(S.roads.walk_mult) and roads.speed_at(on, true) == float(S.roads.cart_mult) and roads.speed_at(Vector3(a.x, 0, a.y) + Vector3(0, 0, 40)) == 1.0, "on the road the crew walks %.1f× as fast, carts %.1f×; off it, as before" % [float(S.roads.walk_mult), float(S.roads.cart_mult)])
	var way := roads.route(Vector3(a.x, 0, a.y) - Vector3((b - a).normalized().x, 0, (b - a).normalized().y) * 6.0, Vector3(b.x, 0, b.y) + Vector3((b - a).normalized().x, 0, (b - a).normalized().y) * 6.0)
	_check(way.size() > 2, "a cart going past both ends takes the road (%d points)" % way.size())
	var sv := roads.to_save()
	var copy := Roads.new(); copy.view = view; copy.notes = notes; add_child(copy); copy.setup(S.roads, S, ground); copy.from_save(sv)
	_check(copy.lines.size() == 1 and not (copy.lines[0].done as Array).has(false) and copy.speed_at(on) == float(S.roads.walk_mult), "the road is saved, built")
	copy.queue_free()
	if box.visible: box.skip()
	road_at = mid; road_dir = (b - a).normalized()


var road_at := Vector2.ZERO
var road_dir := Vector2.ZERO


# ---------------------------------------------------------------- sheds
## 막사 · shed in 설계: placed anywhere (it stands on its own); ordered with the market's verb, 짓다; all timber. Its beds are
## room to hire more hands; the crew sleeps at the nearest shed instead of walking back to the camp.
func _sheds_check() -> void:
	if box.visible: box.skip()
	if not view.map_view: view.toggle_map()
	var at := road_at + Vector2(-road_dir.y, road_dir.x) * 5.0   # beside the road, on the clear ground found for it
	view.map_at = at; view.zoom(0.35); view.place_camera(); await get_tree().process_frame
	if not plan.on: await _finger(plan.mode_b)
	await _finger(plan.tool_bs.shed)
	await _tap_world(at)
	var sheds := plan.parts.filter(func(p): return p.kind == "shed")
	_check(sheds.size() == 1 and not plan.loose(sheds[0]), "막사 · shed: placed where you tap; it stands on its own, off the walls")
	await _finger(plan.tool_bs.shed); await _finger(plan.mode_b)
	await _finger(work.tool_bs.build)
	if box.visible: box.skip()
	await _tap_world(at)
	_check(construction.psel.has(sheds[0]) and work.cost_l.text.contains("막사 1"), "쌓기: tap it to pick it (%s)" % work.cost_l.text.replace("\n", " "))
	await _finger(work.order_b)
	_check(box.ko_text.begins_with("막사를") and box.choice("짓다") != null, "명령하기: 막사를 ___ : 짓다, like the market (a building)")
	if box.choice("짓다") == null: box.skip(); return
	await _finger(box.choice("짓다")); await get_tree().process_frame; await _finger(box.choice("지어라"))
	while box.visible: await _finger(box.next_b)
	_check(t_b(sheds[0]).get("stage", "") == "wood", "지어라: all timber, carted from the yard")
	for k in 20000:
		if construction.standing(sheds[0]): break
		_process(TICK)
		if box.visible and done_lines.has(box.ko_text): box.skip()
	_check(construction.standing(sheds[0]), "the shed goes up: posts, plank walls, a thatched roof")
	view.toggle_map(); view.player.position = Vector3(at.x + 7, 0, at.y + 7); view.player.position.y = ground.height_at(view.player.position.x, view.player.position.z); view.target = view.player.position; view.yaw = 0.8; view.pitch = -0.3; view.dist = 12.0; view.place_camera()
	await get_tree().process_frame; await _shot("hwaseong_shed"); view.toggle_map()
	if box.visible: box.skip()
	var beds := construction.beds(sheds[0])
	_check(crew.room() == int(S.crew) + beds and crew.missing() >= beds and hire_b.visible, "its %d beds: room to hire more hands (일꾼 구하기)" % beds)
	crew.hire(crew.missing())
	_check(crew.size() == int(S.crew) + beds and crew.unsheltered() == int(S.crew), "hired: %d workers; %d sleep in the shed, the first %d still in the camp's tents" % [crew.size(), beds, int(S.crew)])
	var w: Dictionary = t_workers()[0]
	_check(crew._bed(w).distance_to(Vector3(at.x, 0, at.y)) < 1.0, "the crew rests at the shed, not back at the camp")
	var sv := crew.to_save(); var n := crew.size()
	crew.from_save({"crew": n}); _check(crew.size() == n, "a crew past eight is saved and loaded at its size")


# ---------------------------------------------------------------- weather and seasons
## Each day's weather by the month; rain slows the work and spoils timber in the open (a shed by the yard keeps it dry);
## the monsoon floods dug trench by the stream; the ground freezes in midwinter (no digging till it thaws; the days pass).
func _days_to(m: int, d: int) -> int:   # (tester) days from today to the next m/d
	var n := 1
	while true:
		var t := calendar.date(calendar.days() + n)
		if int(t[1]) == m and int(t[2]) == d: return n
		n += 1
	return n


func _weather_check() -> void:
	if box.visible: box.skip()
	var Wd: Dictionary = weather.Wd; var chance0: Array = (Wd.chance as Array).duplicate()
	weather.held_off = false; weather.rng.seed = 5
	Wd.chance = chance0.map(func(_c): return 1.0)
	calendar.skip(_days_to(7, 10))
	if box.visible: box.skip()
	_check(weather.today == "rain" and weather.pace() < 1.0 and date_l.text.contains("비 · rain"), "July: rain (the 장마), the work outside slower (×%.1f); the date says so: %s" % [weather.pace(), date_l.text])
	if view.map_view: view.toggle_map()
	for k in 30: weather.follow(view.cam, view.map_view); await get_tree().process_frame
	await _shot("hwaseong_rain")
	var yard: Vector3 = stores.yard_pos()
	var covered: bool = construction.sheds_up().any(func(p): return Vector2(p.x, p.z).distance_to(Vector2(yard.x, yard.z)) < float(Wd.shed_by_yard_m) * 0.25)
	t_set_timber(100); calendar.skip(1)
	if box.visible: box.skip()
	_check(t_timber() == (100 if covered else 95), "a wet day: timber in the open spoils (100 → %d), unless a shed stands by the yard (%s)" % [t_timber(), "one does" if covered else "none does"])
	var stream: Array = ground.D.stream[0]; var sp := Vector2(stream[stream.size() / 2][0], stream[stream.size() / 2][1]) + Vector2(3.0, 0)
	var cell := int(sp.y / STEP) * W + int(sp.x / STEP)
	t_set_cell(cell, "d"); Wd.flood_chance = 1.0
	weather._floods()
	for k in 3: _process(TICK)
	_check(ground.kind_of(cell) == "x", "monsoon rain: the stream rises into dug trench beside it")
	t_set_cell(cell, ""); Wd.flood_chance = 0.35
	if box.visible: box.skip()
	calendar.skip(_days_to(1, 10))
	if box.visible: box.skip()
	_check(weather.frozen() and weather.today == "snow" and date_l.text.contains("얼었음"), "January: snow, the ground frozen hard: " + date_l.text)
	var dig := int(sp.y / STEP) * W + int(sp.x / STEP) + 6
	t_queued()[dig] = {"kind": "dig", "burn": false, "ref": 0, "pay": 0}
	var w: Dictionary = t_workers()[0]
	_check(not groundworks.take_task(w, (w.node as Node3D).position) and weather.waiting_out() and not groundworks.wants_hands(), "no digging till it thaws; the days still pass, waiting for spring")
	t_queued().erase(dig)
	calendar.skip(_days_to(3, 1))
	if box.visible: box.skip()
	_check(not weather.frozen(), "March: the ground's thawed")
	Wd.chance = chance0; weather.held_off = true; weather.today = "clear"; weather._show(); _date_line()


# ---------------------------------------------------------------- the King's visits
## He comes (mid-build, a messenger's month of warning; and after 완공), the site stops, and he walks it with you: at each
## thing standing he asks what it is, and you answer formally. Pleased: money; not: pleas harder, and a new order.
func _royal_walk(answers: Array) -> void:   # (tester) walk with him; answers per stop: right, casual, wrong
	var i := 0
	for k in 4000:
		if royal.state == "": return
		if royal.state == "noun" and box.visible:
			var what: String = royal.stops[royal.at][1]; var how: String = answers[mini(i, answers.size() - 1)]
			var pick: String = royal.R.nouns[what] if how != "wrong" else royal.R.nouns["shed" if what != "shed" else "gate"]
			await _finger(box.choice(pick)); await get_tree().process_frame
			await _finger(box.choice(royal.forms(pick)[1 if how == "casual" else 0][0])); i += 1
			continue
		if box.visible and royal.state != "noun": await _finger(box.next_b); continue
		royal._process(0.5); await get_tree().process_frame


func _royal_check() -> void:
	if box.visible: box.skip()
	royal.held_off = false
	var d0 := calendar.days(); var m0 := t_money()
	royal.come("mid")
	_check(royal.walking() and royal.party.size() == 4 and box.visible and box.ko_text.contains("line to come"), "the King comes: his party (masked, a red parasol over him), the messenger's word (a line to come); %d stops" % royal.stops.size())
	for k in 30: _process(TICK)
	_check(calendar.days() == d0, "while he's here the site waits on him: no time passes")
	if box.visible: await _finger(box.next_b)
	for k in 400:
		if royal.state != "walk": break
		royal._process(0.5); await get_tree().process_frame
	if royal.state == "ask":
		await get_tree().process_frame; await _shot("hwaseong_king")
	_check(royal.state == "ask" and box.ko_text.contains("asks what this is"), "at the first thing standing he stops and asks what it is (a line to come)")
	await _finger(box.next_b)
	_check(royal.state == "noun" and box.choice(royal.R.nouns.gate) != null and box.choice(royal.R.nouns.tower) != null, "you say what it is: 성문, 망루, 수문…")
	var w: String = royal.R.nouns[royal.stops[0][1]]
	await _finger(box.choice(w)); await get_tree().process_frame
	_check(box.choice(w + "입니다") != null and box.choice(royal.forms(w)[1][0]) != null, "then how, to the King: %s, %s, %s" % [royal.forms(w)[0][0], royal.forms(w)[1][0], royal.forms(w)[2][0]])
	await _finger(box.choice(w + "입니다"))
	_check(royal.right == 1 and box.ko_text.contains("pleased with the answer"), "%s: formal, as he's owed; he's pleased" % (w + "입니다"))
	var pm: float = royal.R.pleased_mid; royal.R.pleased_mid = 0.0
	await _royal_walk(["casual", "wrong", "right"])
	royal.R.pleased_mid = pm
	var v: Array = royal.visits.back() if not royal.visits.is_empty() else []
	_check(not v.is_empty() and v[3] and t_money() == m0 + int(v[4]) and int(v[4]) > 0 and not royal.walking() and royal.party.is_empty(), "he judges it (answers, nothing broken, fine work, how grand, his orders): pleased, %s냥 from the palace; he leaves" % (Treasury.fmt(int(v[4])) if not v.is_empty() else "?"))
	var anger0: int = plea.anger; var n0: int = kings_orders.orders().size()
	royal.R.pleased_mid = 1.01
	royal.come("mid"); await _royal_walk(["wrong"])
	royal.R.pleased_mid = pm
	_check(not royal.visits.back()[3] and plea.anger > anger0 and royal.asked.size() == 1 and kings_orders.orders().size() == n0 + 1, "not pleased: no reward, pleas harder for a while, and he adds an order to the 어명 list (%s)" % (kings_orders.orders().back()[0] if not kings_orders.orders().is_empty() else ""))
	plea.anger = anger0; royal.asked.clear()
	royal.at_finish()
	_check(royal.final_day == calendar.days() + int(royal.R.finish_after) and box.visible and box.ko_text.contains("finished"), "완공: a messenger says he's coming to see it finished, in %d days" % int(royal.R.finish_after))
	box.skip(); royal.final_day = -1; royal.mid_day = -1; royal.held_off = true


# ---------------------------------------------------------------- workers hurt
## Falls when working high, floods, wounds when the enemy gets in, sickness with no day off: light (days), bad (weeks) or
## the worst (never works again); a doctor each time; the foreman says it. A day off, ordered in Korean, rests them.
func _injuries_check() -> void:
	if box.visible: box.skip()
	crew.hire(crew.missing()); crew.heal(999)
	for k in 5: _process(TICK)
	injuries.held_off = false; injuries.rng.seed = 3; injuries.since_rest = 0   # (rested: the days so far would make them sick)
	var I: Dictionary = injuries.I; var odds0: Dictionary = I.odds.duplicate(true); var fall0: float = I.fall_per_m
	var n0 := crew.size(); var m0 := t_money()
	I.odds.battle = [1.0, 0.0, 0.0]
	injuries.wounded(int(I.wounded_per))   # (enough enemies inside for one worker's wound)
	var hurt := t_workers().filter(func(w): return int(w.get("hurt", 0)) > 0)
	_check(hurt.size() == 1 and int(hurt[0].hurt) == int(I.days.light) and t_money() == m0 - int(I.doctor.light), "the enemy got in: a worker wounded, lightly (back in %d days); the doctor paid (%d냥)" % [int(I.days.light), int(I.doctor.light)])
	_check(box.visible and box.ko_text.contains("wounded in the attack"), "the foreman tells you (the user's line to come; for now the bare facts): " + box.ko_text)
	box.skip()
	for k in 400:
		_process(TICK)
		if hurt[0].state == "hurt": break
	_check(hurt[0].state == "hurt" and crew.able() == n0 - 1 and crew.working() < n0, "he goes back to the camp and doesn't work; the crew has one hand fewer")
	for k in int(I.days.light): calendar.skip(1)
	if box.visible: box.skip()
	_check(int(hurt[0].get("hurt", 0)) == 0 and hurt[0].state != "hurt" and crew.able() == n0, "%d days later he's well, and back to work" % int(I.days.light))
	I.odds.fall = [0.0, 0.0, 1.0]; I.fall_per_m = 1.0
	var w: Dictionary = t_workers().filter(func(x): return x.state in ["idle", "home", "pick"])[0]; w.state = "c_place"
	injuries.fell((w.node as Node3D).position + Vector3(0.5, 0, 0), "tower", -1.0)
	_check(w.get("doomed", false) and box.visible and box.ko_text.contains("fell") and box.ko_text.contains("never work again"), "a fall setting stone high on a tower, the worst: he'll never work again")
	box.skip(); w.state = "pick"
	for k in 5: _process(TICK)
	_check(crew.size() == n0 - 1 and crew.missing() == 1 and hire_b.visible, "he goes home for good: hire another (일꾼 구하기)")
	injuries.fell(Vector3.ZERO, "wall", float(I.safe_m))
	_check(crew.size() == n0 - 1 and not box.visible, "nobody falls working low (%d m or less)" % int(I.safe_m))
	crew.hire(crew.missing())
	injuries.since_rest = int(I.rest_free) - 1; injuries.told_tired = false
	calendar.skip(1)
	_check(box.visible and box.ko_text.contains("tired"), "no day off for %d days: the foreman says the crew is tired" % int(I.rest_free))
	box.skip()
	var d0 := calendar.days()
	await _finger(rest_b)
	_check(box.visible and box.ko_text.begins_with("오늘은") and box.choice("쉬다") != null, "쉬는 날: 오늘은 ___ : 쉬다 (rest), 놀다, 떠나다")
	await _finger(box.choice("쉬다")); await get_tree().process_frame; await _finger(box.choice("쉬어라"))
	var rested := false
	for k in 6:
		if not box.visible: break
		if box.ko_text.contains("day off"): rested = true
		await _finger(box.next_b)
	_check(rested and injuries.since_rest == 0 and calendar.days() == d0 + 1, "쉬어라: the crew takes the day off; it passes at once, and they're rested")
	if box.visible: box.skip()
	I.odds = odds0; I.fall_per_m = fall0; injuries.held_off = true; crew.heal(999)


# ---------------------------------------------------------------- pleading to the King
## The account he weighs is kept as the site works (spent; wasted: what fell, the fines); riding to court takes it
## there; what he grants comes back into the money when the site loads again; too soon, and he's displeased.
func _plea_check() -> void:
	_check(treasury.spent > 0 and treasury.wasted > 0 and construction.left_to_build() >= 0, "the account the King asks about: %s냥 spent, %s냥 of it wasted (what fell down, the fines)" % [Treasury.fmt(treasury.spent), Treasury.fmt(treasury.wasted)])
	_check(Plea.amount("전하, 돈 십만 냥을 주십시오") == 100000 and Plea.amount("12만 5천냥") == 125000 and Plea.amount("다만 천천히 하겠습니다") == 0, "a sum in a plea: Korean numbers or digits (and 다만, 천천히 aren't sums)")
	t_set_money(10000); plea.last_at = -1.0e9; plea.anger = 0
	go_to_court()
	_check(not Plea.trip.is_empty() and int(Plea.trip.money) == 10000, "입궐: the site is saved and what the King weighs goes with you to court")
	var t: Dictionary = Plea.trip.duplicate(); t.left = 400000; t.wasted = 0
	var v := Plea.judge(t, 100000, false, false, {})
	_check(v.verdict == "granted" and int(v.granted) == 100000, "you lack 390,000냥 and ask 100,000: granted in full")
	_check(Plea.judge(t, 900000, false, false, {}).verdict == "greedy" and int(Plea.judge(t, 900000, false, false, {}).anger) == 1, "ask far more than you lack: less, and he's displeased")
	var w2: Dictionary = t.duplicate(); w2.wasted = int(w2.spent) / 4
	_check(int(Plea.judge(w2, 100000, false, false, {}).granted) == 50000, "a quarter wasted: he gives half")
	var s2: Dictionary = t.duplicate(); s2.money = 500000
	_check(Plea.judge(s2, 100000, false, false, {}).verdict == "enough", "money enough for the rest of the plan: nothing")
	_check(Plea.judge(t, 0, false, false, {}).verdict == "no_amount", "no sum he can make out: nothing")
	Plea.back = v; Plea.trip = {}
	save_game()
	var copy: Node3D = load("res://missions/fortress/hwaseong.tscn").instantiate(); copy.reloaded = true; get_tree().root.add_child(copy)
	await get_tree().process_frame
	_check(copy.treasury.money() == 110000 and copy.treasury.granted == treasury.granted + 100000 and copy.plea.pleas.size() == plea.pleas.size() + 1 and Plea.back.is_empty(), "back at the site: the 100,000냥 he granted is in the money, the plea is remembered")
	var t3: Dictionary = copy.plea.go()
	_check(Plea.judge(t3, 100000, false, false, {}).verdict == "too_soon", "ride straight back and ask again: too soon, he's displeased")
	Plea.trip = {}
	copy.queue_free(); await get_tree().process_frame


# ---------------------------------------------------------------- the debug panel
## Every shortcut does what it says, through the game's own code, on a save of its own; each ready-made site loads, and the
## finished fortress meets every order of the King's and stays standing.
func _debug_check() -> void:
	while box.visible: box.skip()
	if view.map_view: view.toggle_map()
	var mine := save_path; letters.use(preload("res://core/lines.gd").data("letters").lines, S.gloss)   # (the doc's lines from here, not the worked example)
	await _finger(debug.open_b)
	_check(DebugTools.on and save_path == DebugTools.SAVE and debug.paper.visible and war.held_off, "DEBUG: the panel opens, and from here the site saves to a file of its own")
	for t in debug.shortcuts():
		debug.show_tab(t); await get_tree().process_frame; await get_tree().process_frame
		var r := get_viewport().get_visible_rect().size
		if not (debug.paper.position.y + debug.paper.size.y <= r.y and debug.paper.position.x + debug.paper.size.x <= r.x - 260): _check(false, "the %s tab runs off the screen (%s)" % [t, debug.paper.size])
		await _shot("hwaseong_debug_%s" % t.to_lower().replace(" ", "_"))
	var press := func(tab: String, start: String) -> void:
		for s in debug.shortcuts()[tab]:
			if String(s[0]).begins_with(start): debug.tab = tab; debug.run(s); return
		_check(false, "no shortcut %s in %s" % [start, tab])
	var m0 := t_money(); press.call("Work", "+100"); _check(t_money() == m0 + 100000 and debug.paper.visible, "+100,000냥, and the panel stays open")
	press.call("Letters", "Forget"); press.call("Letters", "Hear:"); await get_tree().process_frame; await get_tree().process_frame
	_check(letters.waiting.size() == 1 and box.visible and box.ko_text == letters.lines.filter(func(l): return not l.facts.is_empty())[0].ko, "Hear: the worker says that line, and it waits for a letter")
	press.call("Letters", "Henry asks"); await get_tree().process_frame
	_check(letter_view.visible and letter_view.picks.visible, "Henry asks which it is, on the letter screen")
	while not letters.picking.is_empty(): letters.pick(0)
	press.call("Letters", "An old"); _check(letters.waiting.size() == 1, "an old line comes back")
	press.call("Letters", "Word"); _check(debug.info.text.contains("("), "the words' strengths: " + debug.info.text.left(60))
	press.call("People", "Everyone"); var hurt0 := crew.laid_up(); var size0 := crew.size()
	press.call("People", "A fall"); _check(crew.workers.filter(func(w): return int(w.get("hurt", 0)) > 0).size() == hurt0 + 1 or crew.workers.any(func(w): return w.get("doomed", false)) or crew.size() < size0, "a fall: somebody's hurt")
	await get_tree().process_frame; _check(box.visible, "and the foreman says so")
	press.call("People", "Two"); _check(crew.missing() >= 2 and hire_b.visible, "two killed: hiring shows")
	press.call("War", "General"); _check(box.visible and war.coming.visited, "the general's warning")
	press.call("War", "Small"); _check(get_tree().paused and battle_view.visible, "raiders, now")
	war.battle.run_to_end(); battle_view.visible = false; battle_view.closed.emit(); _check(war.battle == null and not get_tree().paused, "and the fight settles as it does in the game")
	press.call("War", "The big"); war.battle.run_to_end(); battle_view.visible = false; battle_view.closed.emit(); _check(war.outcome in ["won", "lost"], "the big attack decides it")
	press.call("The King", "His visit,\nwhile"); _check(war.outcome == "" and royal.walking() and end_pc == null, "afterwards you can go on; and the King comes")
	press.call("The King", "His visit,\nfinished"); _check(royal.walking() and royal.kind == "final", "again, for the finished fortress")
	weather.held_off = false   # (the tests keep the sky clear)
	press.call("Weather", "Monsoon"); _check(not royal.walking() and weather.today == "rain" and weather.month() == 7, "monsoon rain in July")
	press.call("Weather", "Snow"); _check(weather.today == "snow" and weather.frozen(), "snow, the ground frozen")
	press.call("Weather", "Clear"); _check(weather.today == "clear", "and a clear sky")
	weather.held_off = true
	press.call("The King", "Plead"); _check(int(Plea.trip.get("money", 0)) <= 3000 and not Plea.trip.is_empty(), "to court, short of money"); Plea.trip = {}
	for level in ["empty", "drawn", "packed", "built"]:
		var d: Dictionary = debug.make_save(level)
		var f := FileAccess.open("user://hwaseong_test_save.json", FileAccess.WRITE); f.store_string(JSON.stringify(d)); f.close()
		DebugTools.on = false; var copy: Node3D = load("res://missions/fortress/hwaseong.tscn").instantiate(); copy.reloaded = true; get_tree().root.add_child(copy)
		await get_tree().process_frame; await get_tree().process_frame; copy.war.held_off = true; copy.royal.held_off = true
		match level:
			"empty": _check(copy.plan.walls.is_empty() and copy.treasury.money() == 900000, "Empty site: nothing drawn, money to spend")
			"drawn": _check(copy.plan.problems().is_empty() or copy.plan.problem_list().all(func(p): return String(p[0]).contains("mud") or String(p[0]).contains("costs more")), "Drawn: a plan the stonemason has nothing against but mud to drain (%s)" % str(copy.plan.problem_list().map(func(p): return p[0])))
			"packed":
				_check(copy.plan.footprint().keys().all(func(i): return copy.ground.kind_of(i) == "p" and not copy.ground.has_plants(i)), "Dug and packed: the whole trench is ready to build on")
				copy.construction._start([0, 0], 0.0); var day: int = copy.calendar.days(); var n := 0
				while n < 40000 and (n < 10 or not copy.debug._idle()): copy.debug.step(); n += 1
				copy.box.skip()
				_check(copy.construction.standing(copy.plan.walls[0].segs[0]) and copy.calendar.days() == day, "Finish all work now: a stretch ordered is built, and no day has passed")
			"built":
				for k in 400: copy.construction.tick(TICK)
				var st: Array = copy.plan.walls[0].segs + copy.plan.parts
				_check(copy.kings_orders.all_met(), "Finished fortress: every order of the King's is met (%s)" % str(copy.kings_orders.orders().filter(func(o): return not o[1]).map(func(o): return o[0] + " " + o[2])))
				_check(st.all(func(x): return copy.construction.standing(x)) and copy.crew.room() > 8 and copy.roads.lines.size() == 1, "and it all stays standing, with sheds and a road (%d pieces)" % st.size())
				copy.debug.crack(); copy.debug.harm(0.45)
				for k in 30: copy.construction.tick(TICK)
				_check(st.any(func(x): return copy.construction.state_of(x).state == "cracked") and st.any(func(x): return copy.construction.state_of(x).state == "damaged"), "one cracks and one's damaged when asked")
				copy.view.cam.current = true; copy.view.toggle_map(); await get_tree().process_frame; await get_tree().process_frame; await _shot("hwaseong_debug_fortress")
		copy.queue_free(); await get_tree().process_frame
	view.cam.current = true
	DebugTools.on = false; DebugTools.surprises = false; save_path = mine


# ---------------------------------------------------------------- old saves still load
## A save from 3.20 (test_saves/save_3_20.json: everything built, plus work under way) is loaded into a fresh
## site and saved straight back: it must come out the same. Every refactor step has to pass this, so the
## progress on the phone survives.
func _fortress_price_check() -> void:   # the whole of Hwaseong built properly costs about what the King gave (870,000냥), never more: 5,744 m of 5 m stone wall 6 m thick, its ground cleared, dug and packed, 4 gates (2 big), 2 floodgates, 12 watchtowers
	var L := 5744.0; var fp: Dictionary = plan.footprint(); var len_now := 0.0
	for w in plan.walls: len_now += plan.wall_len(w) / Ground.Q
	var per_cell := 0.0; var c: Dictionary = S.cost
	for i in fp:
		if ground.has_pine(i): per_cell += int(c.trees)
		elif ground.has_plants(i): per_cell += int(c.brush)
		var k: String = ground.D.ground[i / W][i % W]
		per_cell += int({"r": c.dig_rock, "m": c.dig_mud}.get(k, c.dig)) + int(c.pack) + (int(c.drain) if k == "m" else 0)
	var ground_cost := L * fp.size() / len_now * per_cell / fp.size()
	var wall_cost := L * 5 * 6 * float(S.plan.cost.stone)
	var parts_cost := 0
	for key in ["north", "south", "east", "west"]: parts_cost += plan.part_cost({"kind": "gate", "size": 1.0, "king": true, "key": key})
	for k in 2: parts_cost += plan.part_cost(plan.FLOOD.merged({"kind": "floodgate", "size": 1.0}))
	for k in 12: parts_cost += plan.part_cost(plan.TOWER.merged({"kind": "tower", "size": 1.0}))
	var total := roundi(ground_cost + wall_cost + parts_cost)
	_check(total <= 870000 and total >= 780000, "built properly, the whole fortress costs about the King's 870,000냥: %s냥 (walls %s, ground %s, gates, floodgates and towers %s)" % [Treasury.fmt(total), Treasury.fmt(roundi(wall_cost)), Treasury.fmt(roundi(ground_cost)), Treasury.fmt(parts_cost)])


func _old_save_check() -> void:   # a 3.20 save (building records inside the plan, no ids) loads, converts, and the converted save round-trips
	var fixture := "res://missions/fortress/test_saves/save_3_20.json"
	var old: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(fixture))
	var a: Dictionary = await _load_and_save(FileAccess.get_file_as_string(fixture))
	var diff: Array = []
	_json_diff(_plain(old), _plain(a), "", diff)
	_check(diff.is_empty(), "a 3.20 save (built walls, gates, towers, floodgates; jobs, logs, a flood and a wall under way) loads and saves back with nothing lost%s" % ("" if diff.is_empty() else ": " + ", ".join(diff.slice(0, 8))))
	var moved := 0; var lost: Array = []   # every building record that was inside the plan is now Construction's, under that piece's id
	for wi in old.plan.walls.size():
		for k in old.plan.walls[wi].segs.size():
			var ob: Dictionary = old.plan.walls[wi].segs[k].get("b", {})
			if not ob.is_empty(): moved += 1; _json_diff(ob, _no_ref(a.built.get(str(int(a.plan.walls[wi].segs[k].id)), {})), "wall %d stretch %d" % [wi, k], lost)
	for key in ["parts", "king"]:
		for i in old.plan[key].size():
			var ob: Dictionary = old.plan[key][i].get("b", {})
			if not ob.is_empty(): moved += 1; _json_diff(ob, _no_ref(a.built.get(str(int(a.plan[key][i].id)), {})), "%s %d" % [key, i], lost)
	_check(moved >= 6 and lost.is_empty() and a.built.size() == moved, "its %d building records move out of the plan into Construction's, by id%s" % [moved, "" if lost.is_empty() else ": " + ", ".join(lost.slice(0, 6))])
	_check(not a.get("build_orders", []).is_empty() and not a.get("ground_orders", []).is_empty() and a.queued.values().all(func(q): return int(q.get("ref", 0)) > 0),
		"the work under way gets its rows on the work list back (%d building, %d ground), so it can be called off" % [a.get("build_orders", []).size(), a.get("ground_orders", []).size()])
	var b2: Dictionary = await _load_and_save(JSON.stringify(a))
	var diff2: Array = []
	_json_diff(a, b2, "", diff2)
	_check(diff2.is_empty(), "the converted save loads and saves back unchanged%s" % ("" if diff2.is_empty() else ": " + ", ".join(diff2.slice(0, 8))))


func _load_and_save(text: String) -> Dictionary:   # a fresh copy of the site loads this save and saves it again
	var f := FileAccess.open("user://hwaseong_test_save.json", FileAccess.WRITE); f.store_string(text); f.close()   # (where a test copy of the site loads from)
	var site3: Node3D = load("res://missions/fortress/hwaseong.tscn").instantiate(); site3.reloaded = true; get_tree().root.add_child(site3)
	await get_tree().process_frame
	site3.save_path = "user://hwaseong_roundtrip.json"; site3.save_game()
	site3.queue_free(); await get_tree().process_frame
	return JSON.parse_string(FileAccess.get_file_as_string("user://hwaseong_roundtrip.json"))


func _plain(sv: Dictionary) -> Dictionary:   # a save without the building records, ids and order rows (what's the same before and after 3.21)
	var d: Dictionary = sv.duplicate(true); d.erase("built"); d.erase("build_orders"); d.erase("ground_orders"); d.erase("letters"); d.erase("plea"); d.erase("calendar"); d.erase("crew"); d.erase("town"); d.erase("war"); d.erase("order_talk"); d.erase("hurt"); d.erase("injuries"); d.erase("roads"); d.erase("weather"); d.erase("royal"); d.erase("spent"); d.erase("wasted"); d.erase("granted")
	for i in d.get("queued", {}): d.queued[i].erase("ref"); d.queued[i].erase("pay")
	for w in d.plan.walls:
		w.erase("id")
		for s in w.segs: s.erase("id"); s.erase("b")
	for key in ["parts", "king"]:
		for p in d.plan[key]: p.erase("id"); p.erase("b")
	return d


func _no_ref(b: Dictionary) -> Dictionary:   # (a record's order row is new in 3.21)
	var c := b.duplicate(); c.erase("ref"); return c


func _json_diff(a: Variant, b: Variant, path: String, out: Array) -> void:   # where two saves differ (numbers within 0.5: a frame passes between load and save)
	if (a is float or a is int) and (b is float or b is int):
		if absf(float(a) - float(b)) > 0.5: out.append("%s: %s → %s" % [path, a, b])
		return
	if typeof(a) != typeof(b): out.append("%s: %s → %s" % [path, type_string(typeof(a)), type_string(typeof(b))]); return
	if a is Dictionary:
		for k in a: if not b.has(k): out.append(path + "/" + str(k) + " lost")
		for k in b: if not a.has(k): out.append(path + "/" + str(k) + " added")
		for k in a: if b.has(k): _json_diff(a[k], b[k], path + "/" + str(k), out)
	elif a is Array:
		if a.size() != b.size(): out.append("%s: %d items → %d" % [path, a.size(), b.size()]); return
		for i in a.size(): _json_diff(a[i], b[i], "%s[%d]" % [path, i], out)
	elif a != b: out.append("%s: %s → %s" % [path, a, b])
