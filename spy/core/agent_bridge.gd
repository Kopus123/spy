extends Node
## A remote hand for playtesting agents (only with --agent on the command line; otherwise it does nothing):
## tools/play.py writes one command to build/agent/cmd.json; this does it like a real finger or mouse, waits for the screen
## to settle, then writes build/agent/res.json with a screenshot and what's on the screen (button and label text, where).

var dir := ""
var last_id := -1
var busy := false
var shots := 0


func _ready() -> void:
	if not "--agent" in OS.get_cmdline_user_args(): set_process(false); return
	dir = ProjectSettings.globalize_path("res://").path_join("../build/agent"); DirAccess.make_dir_recursive_absolute(dir)
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_dt: float) -> void:
	var f := FileAccess.open(dir.path_join("cmd.json"), FileAccess.READ)
	if f == null: return
	var c: Variant = JSON.parse_string(f.get_as_text()); f.close()
	if not (c is Dictionary) or int(c.get("id", -1)) == last_id: return
	if c.get("op", "") == "quit": _write({"id": int(c.id), "ok": true}); get_tree().quit(); return   # (even mid-command: stop always stops)
	if busy: return
	last_id = int(c.id); busy = true
	await _do(c)
	busy = false


func _mouse(at: Vector2, down: bool) -> void:
	var b := InputEventMouseButton.new(); b.button_index = MOUSE_BUTTON_LEFT; b.pressed = down; b.position = at; b.global_position = at
	b.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	Input.parse_input_event(b)


func _move(at: Vector2) -> void:
	var m := InputEventMouseMotion.new(); m.position = at; m.global_position = at; m.button_mask = MOUSE_BUTTON_MASK_LEFT; Input.parse_input_event(m)


func _frames(n: int) -> void:
	for i in n: await get_tree().process_frame


func _do(c: Dictionary) -> void:
	var note := ""
	match String(c.get("op", "")):
		"tap":
			var at := Vector2(float(c.x), float(c.y))
			_mouse(at, true); await get_tree().create_timer(0.08, true, false, true).timeout; _mouse(at, false)
		"hold":   # press, keep it down for secs, let go
			var at := Vector2(float(c.x), float(c.y))
			_mouse(at, true); await get_tree().create_timer(float(c.get("secs", 1.0)), true, false, true).timeout; _mouse(at, false)
		"drag":   # through a list of points [[x, y], ...]
			var pts: Array = c.pts
			_mouse(Vector2(pts[0][0], pts[0][1]), true); await _frames(2)
			for k in range(1, pts.size()):
				var a := Vector2(pts[k - 1][0], pts[k - 1][1]); var b := Vector2(pts[k][0], pts[k][1])
				for j in 10: _move(a.lerp(b, (j + 1) / 10.0)); await _frames(1)
			await _frames(2); _mouse(Vector2(pts[-1][0], pts[-1][1]), false)
		"wheel":   # zoom the map: dir "in" or "out", times
			for i in int(c.get("times", 1)):
				var w := InputEventMouseButton.new(); w.button_index = MOUSE_BUTTON_WHEEL_UP if c.get("dir", "in") == "in" else MOUSE_BUTTON_WHEEL_DOWN
				w.pressed = true; w.position = Vector2(float(c.get("x", 640)), float(c.get("y", 360))); w.global_position = w.position; Input.parse_input_event(w)
				var up := w.duplicate() as InputEventMouseButton; up.pressed = false; Input.parse_input_event(up)   # (a real wheel lets go too; a press never let go keeps every later tap on the control under it)
				await _frames(1)
		"wait":   # let game time pass (speed: how fast; none: the speed the game is set to, its own button's)
			var was := Engine.time_scale; var sp := clampf(float(c.get("speed", was)), 1.0, 20.0); Engine.time_scale = sp   # (it used to drop to 1× when no speed was given: the playtest measured 20× as no faster than 10×)
			await get_tree().create_timer(float(c.get("secs", 1.0)), true, false, true).timeout
			Engine.time_scale = was
		"look": pass
		_: note = "unknown op"
	await get_tree().create_timer(0.35, true, false, true).timeout
	if DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_MINIMIZED:   # (a minimized window draws nothing, so the frame below would never come: the hand hung)
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED); note = "the game window was minimized; restored it"; await _frames(2)
	await RenderingServer.frame_post_draw
	shots += 1
	var path := dir.path_join("shot_%03d.png" % shots)
	get_viewport().get_texture().get_image().save_png(path)
	_write({"id": last_id, "ok": note == "", "note": note, "shot": path, "scene": get_tree().current_scene.name if get_tree().current_scene else "", "screen": _screen()})


func _screen() -> Array:   # what a player can see: buttons (tappable) and text, top to bottom
	var out: Array = []; var vp := get_viewport().get_visible_rect()
	_walk(get_tree().root, out, vp)
	out.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	return out


func _walk(n: Node, out: Array, vp: Rect2) -> void:
	if n is CanvasItem and not (n as CanvasItem).is_visible_in_tree(): return
	if n is Control:
		var r := (n as Control).get_global_rect()
		if r.intersects(vp) and r.size.x > 2 and r.size.y > 2:
			var t := ""
			if n is Button: t = (n as Button).text
			elif n is Label: t = (n as Label).text
			elif n is RichTextLabel: t = (n as RichTextLabel).get_parsed_text()
			if t.strip_edges() != "" or n is Button:
				out.append({"kind": "button" if n is Button else "text", "text": t.replace("\n", " / ").strip_edges(), "x": roundi(r.get_center().x), "y": roundi(r.get_center().y), "w": roundi(r.size.x), "h": roundi(r.size.y)})
	for k in n.get_children(): _walk(k, out, vp)


func _write(d: Dictionary) -> void:
	var f := FileAccess.open(dir.path_join("res.json"), FileAccess.WRITE); f.store_string(JSON.stringify(d)); f.close()
