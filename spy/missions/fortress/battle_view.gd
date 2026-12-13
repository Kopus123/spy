extends Control
## An attack, seen from above (the user's design: it pops up, you watch, you can skip it). It draws a fight
## (battle.gd) over the land: the walls as far as they stand, gates, towers, the market and the town; the King's
## soldiers and the enemy as little figures (faceless, seen from above), ladders at the walls, rams at the gates,
## cannon, arrows and shot. It steps the fight on as it plays; skipping runs the rest as fast as the phone can, a few
## frames' worth (the same result; never a frozen screen).
## The site pauses while it's up. Closing it says so (closed), and the site has War settle what happened.

signal closed

const INK := Color(0.137, 0.09, 0.063)
const FRIEND := Color(0.16, 0.24, 0.5)      # the King's soldiers: dark blue coats
const ARMY := Color(0.62, 0.12, 0.08)
const BANDIT := Color(0.45, 0.32, 0.18)
const HAT := Color(0.08, 0.07, 0.06)
const STONE := Color(0.62, 0.6, 0.56)

var battle: RefCounted
var land: Texture2D                         # the land's colours, a pixel a cell (Ground)
var land_size := Vector2.ONE                # the land in game metres
var view := Rect2()                         # the part of the land shown (game metres)
var speed := 2.0
var acc := 0.0
var skipping := false
var waiting := true                         # (it comes up still: a tap on 시작 starts it, so it never plays out unseen)
var start_b: Button
const BUDGET := 12                          # ms a frame for stepping the fight (skipping: as many steps as fit)
var title_l: Label
var count_l: Label
var speed_b: Button
var skip_b: Button
var result_pc: PanelContainer
var result_l: Label
var close_b: Button
var font: Font


func setup(land_tex: Texture2D, size_m: Vector2, stylebox: Callable, button: Callable, display_font: Font) -> void:
	land = land_tex; land_size = size_m; font = display_font
	visible = false; z_index = 40; process_mode = Node.PROCESS_MODE_ALWAYS; mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var top := HBoxContainer.new(); top.position = Vector2(20, 12); top.add_theme_constant_override("separation", 12); add_child(top)
	var tag := PanelContainer.new(); tag.add_theme_stylebox_override("panel", stylebox.call("tag.png", 10, Vector4(16, 6, 16, 6))); top.add_child(tag)
	var col := VBoxContainer.new(); col.add_theme_constant_override("separation", 0); tag.add_child(col)
	title_l = Label.new(); title_l.add_theme_font_size_override("font_size", 22); title_l.add_theme_color_override("font_color", ARMY); title_l.add_theme_font_override("font", font); col.add_child(title_l)
	count_l = Label.new(); count_l.add_theme_font_size_override("font_size", 17); count_l.add_theme_color_override("font_color", INK); col.add_child(count_l)
	start_b = button.call(top, "시작\nstart", 16, Vector2(116, 52)); start_b.pressed.connect(func(): waiting = false; start_b.visible = false)
	speed_b = button.call(top, "2×", 22, Vector2(116, 52)); speed_b.pressed.connect(func(): speed = {2.0: 4.0, 4.0: 8.0}.get(speed, 2.0); speed_b.text = "%d×" % int(speed))
	skip_b = button.call(top, "건너뛰기\nskip", 16, Vector2(116, 52)); skip_b.pressed.connect(func(): skipping = true; skip_b.visible = false)
	result_pc = PanelContainer.new(); result_pc.add_theme_stylebox_override("panel", stylebox.call("tag.png", 10, Vector4(24, 16, 24, 16))); result_pc.visible = false; add_child(result_pc)
	var rc := VBoxContainer.new(); rc.add_theme_constant_override("separation", 10); result_pc.add_child(rc)
	result_l = Label.new(); result_l.add_theme_font_size_override("font_size", 20); result_l.add_theme_color_override("font_color", INK); result_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; result_l.custom_minimum_size.x = 520; rc.add_child(result_l)
	close_b = button.call(rc, "닫기\nclose", 16, Vector2(116, 52)); close_b.pressed.connect(func(): visible = false; closed.emit())


func show_fight(b: RefCounted, title: String) -> void:
	battle = b; acc = 0.0; skipping = false; waiting = true; start_b.visible = true; title_l.text = title; result_pc.visible = false; skip_b.visible = true; speed_b.visible = true
	view = _frame(); visible = true; queue_redraw()


const TOP := 92.0                           # (the screen's top row: the title and buttons; the land is shown below it)


func _area() -> Rect2:   # where the land is drawn on the screen
	var scr := get_viewport_rect().size
	return Rect2(0, TOP, scr.x, scr.y - TOP)


func _frame() -> Rect2:   # the walls and the town, with room round them for the enemy coming in; the shape of the screen below the top row
	var r := Rect2(battle.town, Vector2.ZERO)
	for s in battle.segs: r = r.expand(s.a).expand(s.b)
	for g in battle.gates: r = r.expand(g.pos)
	r = r.grow(55.0)
	var scr := _area().size; var asp := scr.x / maxf(scr.y, 1.0)
	if r.size.x / r.size.y < asp: r = r.grow_individual((r.size.y * asp - r.size.x) / 2, 0, (r.size.y * asp - r.size.x) / 2, 0)
	else: r = r.grow_individual(0, (r.size.x / asp - r.size.y) / 2, 0, (r.size.x / asp - r.size.y) / 2)
	return r


func _process(dt: float) -> void:
	if not visible or battle == null or battle.over or (waiting and not skipping): return
	var t0 := Time.get_ticks_msec()
	if skipping:
		while not battle.over and Time.get_ticks_msec() - t0 < BUDGET: battle.step()
	else:
		acc += dt * speed
		while acc >= battle.DT and not battle.over and Time.get_ticks_msec() - t0 < BUDGET: battle.step(); acc -= battle.DT
		acc = minf(acc, battle.DT * 4)   # (a slow phone: the fight slows rather than piling up)
	if battle.over: _finish()
	_counts(); queue_redraw()


func _counts() -> void:
	var foes: int = battle.enemies.filter(func(e): return e.hp > 0 and e.state != battle.GONE).size()
	var ours: int = battle.friends.filter(func(f): return f.hp > 0).size()
	count_l.text = "적 · enemy %d   아군 · soldiers %d%s" % [foes, ours, ("   ⚠ 마을 · in the town: %d" % battle.in_town) if battle.in_town > 0 else ""]


func _finish() -> void:   # the fight is over: what happened, until you close it
	_counts(); queue_redraw()
	var r: Dictionary = battle.result()
	skip_b.visible = false; speed_b.visible = false; start_b.visible = false
	result_l.text = ("✓ 막아냈습니다 · They were beaten off." if r.held else "⚠ 뚫렸습니다 · They broke into the town.") + \
		"\nEnemy dead: %d · soldiers lost: %d of %d%s" % [r.enemy_dead, r.soldiers_dead, battle.friends.size(), ("\nTownspeople killed: %d" % r.civilians_dead) if int(r.civilians_dead) > 0 else ""]
	result_pc.visible = true; result_pc.reset_size()
	var scr := get_viewport_rect().size; var sz := result_pc.size; var best := Vector2.ZERO; var fewest := 1 << 30   # (in a corner, the one that hides fewest of the rings: the map shows where they got in)
	for c in [Vector2(scr.x - sz.x - 16, scr.y - sz.y - 16), Vector2(16, scr.y - sz.y - 16), Vector2(scr.x - sz.x - 16, 90), Vector2(16, 90)]:
		var hid: int = battle.ways_in.values().filter(func(w): return Rect2(c, sz).grow(40).has_point(_p(w.at))).size()
		if hid < fewest: fewest = hid; best = c
	result_pc.position = best


func _p(m: Vector2) -> Vector2:   # a point on the land → the screen
	var a := _area()
	return a.position + (m - view.position) / view.size * a.size


func _draw() -> void:
	if battle == null: return
	var scr := get_viewport_rect().size; var k := _area().size.x / view.size.x   # (pixels a metre)
	draw_rect(Rect2(Vector2.ZERO, scr), Color(0.2, 0.17, 0.12))
	draw_texture_rect(land, Rect2(_p(Vector2.ZERO), land_size * k), false)
	draw_circle(_p(battle.town), battle.TOWN_R * k, Color(0.55, 0.42, 0.26, 0.35))   # the town
	if battle.market.size() > 0: draw_rect(Rect2(_p(battle.market.pos) - Vector2(10, 6) * k, Vector2(20, 12) * k), Color(0.45, 0.3, 0.16).lerp(Color.BLACK, float(battle.market.harm)))
	for s in battle.segs:   # the walls: thick where they stand, thin where part built, gone where breached
		if float(s.height) <= 0.0: draw_dashed_line(_p(s.a), _p(s.b), Color(0.85, 0.82, 0.7, 0.6), 1.5, 6.0); continue
		var breached: bool = float(s.harm) >= battle.BREACH
		var col := STONE.lerp(Color(0.4, 0.2, 0.15), clampf(float(s.harm) / battle.BREACH, 0, 1))
		if breached: draw_dashed_line(_p(s.a), _p(s.b), col, 3.0, 4.0)
		else: draw_line(_p(s.a), _p(s.b), col, maxf(2.0, 2.2 * k * float(s.height)))
	for g in battle.gates:
		draw_rect(Rect2(_p(g.pos) - Vector2(3, 3) * k, Vector2(6, 6) * k), Color(0.3, 0.2, 0.12) if not g.broken else Color(0.3, 0.2, 0.12, 0.3), not g.broken, 2.0 if g.broken else -1.0)   # (a width only for the outline: a filled one warns every frame)
	for tw in battle.towers: draw_rect(Rect2(_p(tw.pos) - Vector2(2.2, 2.2) * k, Vector2(4.4, 4.4) * k), STONE.darkened(0.25))
	for s in battle.shots:
		var a := _p(s.a); var b := _p(s.b)
		if s.big: draw_line(a, b, Color(0.1, 0.1, 0.1, 0.8), 2.5)
		else: draw_line(a.lerp(b, 0.6), b, Color(0.95, 0.9, 0.75, 0.8), 1.0)
	var r := maxf(4.5, 1.1 * k)   # (a figure: big enough to see on the phone)
	for f in battle.friends: _person(_p(f.pos), r, FRIEND, f.hp <= 0)
	for e in battle.enemies:
		if e.state == battle.GONE: continue
		var at := _p(e.pos)
		match String(e.kind):
			"ram": _ram(at, r, e)
			"cannon": _cannon(at, r, e)
			_:
				if e.state == battle.CLIMB and e.hp > 0: draw_line(at, _p(e.entry.at), Color(0.55, 0.4, 0.22), 2.0)   # its ladder
				_person(at, r, ARMY if e.kind == "army" else BANDIT, e.hp <= 0)
	if battle.over: _ways_in()
	draw_string_outline(font, _p(battle.town) + Vector2(-34, -battle.TOWN_R * k - 6), "마을 · town", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 4, Color(0.95, 0.9, 0.78))
	draw_string(font, _p(battle.town) + Vector2(-34, -battle.TOWN_R * k - 6), "마을 · town", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, INK)


const HOW := {"no_wall": "성벽 없음 · no wall here", "breach": "무너진 성벽 · wall broken by cannon", "ladders": "사다리 · over the wall on ladders",
	"no_gate": "성문 없음 · gate not built", "rammed": "성문 부서짐 · gate rammed open", "around": "돌아서 · round the end of the walls"}


func _ways_in() -> void:   # the fight's over: where they got in, ringed, with how and how many
	for w in battle.ways_in.values():
		var at := _p(w.at)
		draw_arc(at, 22.0, 0, TAU, 32, Color(0.95, 0.15, 0.08), 4.0)
		var t := "%s (%d)" % [HOW[w.how], w.n]
		var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x; var lx := 26.0 if at.x + 26.0 + tw < get_viewport_rect().size.x else -26.0 - tw   # (kept on the screen)
		draw_string_outline(font, at + Vector2(lx, 6), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color(0.98, 0.94, 0.84))
		draw_string(font, at + Vector2(lx, 6), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(0.6, 0.08, 0.04))


func _person(at: Vector2, r: float, col: Color, dead: bool) -> void:   # from above: shoulders and a hat (no face)
	if dead: draw_line(at - Vector2(r, r) * 0.6, at + Vector2(r, r) * 0.6, Color(0.2, 0.2, 0.2, 0.4), 1.5); draw_line(at + Vector2(-r, r) * 0.6, at + Vector2(r, -r) * 0.6, Color(0.2, 0.2, 0.2, 0.4), 1.5); return
	draw_circle(at, r, col)
	draw_circle(at, r * 0.55, HAT)


func _ram(at: Vector2, r: float, e: RefCounted) -> void:   # a roofed ram on wheels
	if e.hp <= 0: draw_rect(Rect2(at - Vector2(r, r), Vector2(r, r) * 2), Color(0.2, 0.15, 0.1, 0.4)); return
	draw_rect(Rect2(at - Vector2(r * 1.6, r), Vector2(r * 3.2, r * 2)), Color(0.42, 0.28, 0.14))
	draw_line(at - Vector2(r * 1.6, 0), at + Vector2(r * 1.6, 0), Color(0.25, 0.16, 0.08), 2.0)


func _cannon(at: Vector2, r: float, e: RefCounted) -> void:
	if e.hp <= 0: draw_circle(at, r, Color(0.1, 0.1, 0.1, 0.3)); return
	var to: Vector2 = (_p(e.entry.at) - at).normalized()
	draw_line(at - to * r, at + to * r * 2.2, Color(0.12, 0.12, 0.12), r * 0.9)
	draw_circle(at, r * 0.8, Color(0.35, 0.24, 0.12))
