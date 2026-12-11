extends Node
## Bench: measures the site on the phone (`python tools/spy.py bench`). It only runs when user://bench.json is there: the
## site then works on a copy of your save (yours isn't touched), and this goes through a few situations, a few seconds
## each, printing what every frame cost to the log ("BENCH ..." lines: adb logcat). Then it deletes bench.json and goes
## back to the menu. Situations: standing, the whole map, a section of wall being placed every frame, a big fire,
## a collapse; then a full redraw of what's built and a save, timed on their own.

const RUN := 6.0                           # seconds measured in each situation (after half a second to settle)
var site: Node
var steps: Array = []                      # [name, start (Callable), end (Callable)]
var k := -1
var t := 0.0
var frames: Array = []                     # [frame ms, cpu render ms, gpu render ms, draws, primitives]
var each_frame: Callable = Callable()      # (a situation's own work, every frame)


func _ready() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://bench.json"))   # (once only, even if it stops half way)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	print("BENCH start: %s, %d x %d" % [OS.get_model_name(), get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y])
	var v = site.view; var con = site.construction
	var seg := _a_built_stretch()
	steps = [
		["standing", Callable(), Callable()],
		["no shadows", func(): site.sun.shadow_enabled = false, func(): site.sun.shadow_enabled = true],
		["3D at 75% resolution", func(): get_viewport().scaling_3d_scale = 0.75, func(): get_viewport().scaling_3d_scale = 1.0],
		["the whole map", func(): v.toggle_map(); v.map_h = v.map_top(); v.place_camera(), func(): v.toggle_map()],
		["a wall section placed every frame", func(): if not seg.is_empty(): each_frame = func(): con.meshes.redraw_seg(seg[0], seg[1], 0), func(): each_frame = Callable()],
		["a big fire (150 fires)", func():
			for i in 150:
				var p: Vector3 = v.player.position + Vector3(randf_range(-6, 6), 0, randf_range(2, 10))
				site.effects.ignite(Vector3(p.x, site.ground.height_at(p.x, p.z), p.z), randf_range(0.5, 1.5), 7.0), Callable()],
		["a collapse", func():
			var pieces: Array = con.meshes.wall_pieces(seg[0], seg[1]) if not seg.is_empty() else []
			if pieces.is_empty():   # (nothing built: stones where a wall would be)
				for i in 200: pieces.append([v.player.position + Vector3(randf_range(-6, 6), randf_range(0.2, 1.4), 6), Vector3(0.3, 0.3, 0.5), Color(0.7, 0.68, 0.63), Vector3.RIGHT])
			site.effects.collapse(pieces, Vector3(0, 0, -1)), Callable()],
	]


func _a_built_stretch() -> Array:   # [wall, k] of a stretch with some sections up, or []
	for w in site.plan.walls:
		for kk in site.plan.seg_count(w):
			var b: Dictionary = site.construction.state_of(w.segs[kk])
			if int(b.get("done", 0)) > 0 and b.get("state", "") != "fallen": return [w, kk]
	return []


func _process(dt: float) -> void:
	t += dt
	if k < 0:
		if t < 2.0: return   # (let the site settle after loading)
		_next(); return
	if each_frame.is_valid(): each_frame.call()
	if t > 0.5:
		var vp := get_viewport().get_viewport_rid()
		frames.append([dt * 1000.0, RenderingServer.viewport_get_measured_render_time_cpu(vp), RenderingServer.viewport_get_measured_render_time_gpu(vp),
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	if t > RUN + 0.5: _report(); _next()


func _next() -> void:
	if k >= 0 and steps[k][2].is_valid(): steps[k][2].call()
	k += 1; t = 0.0; frames = []
	if k < steps.size():
		if steps[k][1].is_valid(): steps[k][1].call()
		return
	_alone(); print("BENCH done")
	get_tree().change_scene_to_file("res://gui/menu.tscn")


func _report() -> void:
	if frames.is_empty(): return
	var n := float(frames.size()); var sum := [0.0, 0.0, 0.0, 0.0, 0.0]; var worst := 0.0
	for f in frames:
		for i in 5: sum[i] += f[i]
		worst = maxf(worst, f[0])
	print("BENCH %s: %.0f fps, frame %.1f ms (worst %.0f), render cpu %.1f ms, gpu %.1f ms, %d draws, %dk triangles" % [steps[k][0], n / RUN, sum[0] / n, worst, sum[1] / n, sum[2] / n, roundi(sum[3] / n), roundi(sum[4] / n / 1000.0)])


func _alone() -> void:   # timed on their own: redrawing everything built, and a save
	var a := Time.get_ticks_usec(); site.construction.meshes.draw()
	var draw_ms := (Time.get_ticks_usec() - a) / 1000.0
	a = Time.get_ticks_usec(); site.save_game()
	var save_ms := (Time.get_ticks_usec() - a) / 1000.0
	print("BENCH alone: redraw everything built %.1f ms (%d pieces); a save %.1f ms (%d KB)" % [draw_ms, site.construction.meshes.pieces.size(), save_ms, FileAccess.get_file_as_string(site.save_path).length() / 1024])
