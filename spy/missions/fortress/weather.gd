extends Node3D
## Weather and seasons (the user's design): each day's weather by the month, the way Suwon's runs (dry winters, the 장마
## monsoon in July). Rain (snow in winter) slows the work outside; rain spoils timber left in the open (a shed by the yard
## keeps it dry) and rice with no shed at all to keep it in. In the coldest months the ground freezes: no digging, packing or
## draining till spring (the days still pass), and stone work goes slower. Monsoon rain floods dug trench near the stream.
## The ones with no bed in a shed may get sick in the cold and the wet. The foreman says when the season turns.
## It owns today's weather and what you see of it. Others ask: pace (how fast work goes today), frozen, waiting_out.

signal changed                             # something to save

const Calendar = preload("res://missions/fortress/calendar.gd")
const Treasury = preload("res://missions/fortress/treasury.gd")
const TalkBox = preload("res://gui/talk_box.gd")
const F := "십장 · the foreman"
const SKY := {"clear": "", "rain": "비 · rain", "snow": "눈 · snow"}

var Wd: Dictionary                         # site.json's weather: chances by month, the freeze, the monsoon, how much it slows and spoils
var calendar: Calendar
var treasury: Treasury
var stores: Node3D
var crew: Node3D
var groundworks: Node3D
var construction: Node3D
var injuries: Node
var box: TalkBox
var gloss: Dictionary
var ground: Node3D
var today := "clear"                       # clear / rain / snow
var was_frozen := false
var held_off := false                      # (the tests: no weather unless a test says so)
var rng := RandomNumberGenerator.new()
var fall: CPUParticles3D                   # the rain or snow, round where you are
var sun: DirectionalLight3D
var sun_energy := 1.0


func setup(data: Dictionary, cal: Calendar, talk_box: TalkBox, words: Dictionary, light: DirectionalLight3D) -> void:
	Wd = data; calendar = cal; box = talk_box; gloss = words; sun = light; sun_energy = light.light_energy
	rng.randomize()
	fall = CPUParticles3D.new(); fall.amount = 900; fall.lifetime = 0.9; fall.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX; fall.emission_box_extents = Vector3(10, 0.5, 10)
	fall.direction = Vector3(0.05, -1, 0); fall.spread = 3.0; fall.gravity = Vector3(0, -9.8, 0); fall.local_coords = false; fall.emitting = false
	var q := QuadMesh.new(); q.size = Vector2(0.008, 0.22); fall.mesh = q
	var m := StandardMaterial3D.new(); m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y; m.albedo_color = Color(0.8, 0.84, 0.9, 0.3)
	fall.material_override = m; add_child(fall)


func month() -> int:
	return int(calendar.date()[1])


func frozen() -> bool:   # the coldest weeks (from freeze to thaw: mid-December to late February): the ground's frozen hard
	if held_off: return false
	var t := calendar.date(); var md := int(t[1]) * 100 + int(t[2]); var a := int(Wd.freeze[0]) * 100 + int(Wd.freeze[1]); var b := int(Wd.thaw[0]) * 100 + int(Wd.thaw[1])
	return md >= a or md <= b


func pace() -> float:   # how fast the work outside goes today: slower in rain or snow, and stone in the cold
	var p := 1.0
	if today != "clear": p *= float(Wd.wet_pace)
	if frozen(): p *= float(Wd.cold_pace)
	return p


func waiting_out() -> bool:   # the ground's frozen and digging, packing or draining is waiting on spring: the days still pass
	return frozen() and groundworks.frozen_work()


func new_day() -> void:   # (the calendar's day) today's weather, and what it does
	var now_frozen := frozen()
	if now_frozen != was_frozen:
		was_frozen = now_frozen; _say("frozen" if now_frozen else "thaw", "the ground's frozen: no digging, packing or draining till spring" if now_frozen else "the ground's thawed: digging can go on")
	if held_off: today = "clear"; _show(); return
	var m := month()
	if m == (Wd.monsoon_months as Array)[0] and int(calendar.date()[2]) == 1: _say("monsoon", "the monsoon rains (장마) have come: the stream rises")
	today = ("snow" if now_frozen else "rain") if rng.randf() < float((Wd.chance as Array)[m - 1]) else "clear"
	_show(); changed.emit()
	if today == "clear": return
	if today == "rain":   # the wet: timber in the open, rice with nowhere dry
		var sheds: Array = construction.sheds_up()
		var yard: Vector3 = stores.yard_pos()
		var covered := sheds.any(func(p): return Vector2(p.x, p.z).distance_to(Vector2(yard.x, yard.z)) < float(Wd.shed_by_yard_m) * 0.25)
		if not covered and stores.timber() > 0:
			var lost := maxi(1, roundi(stores.timber() * float(Wd.spoil_timber))); stores.take_timber(mini(lost, stores.timber()))
		if sheds.is_empty() and treasury.rice() > 0:
			var gone := maxi(1, roundi(treasury.rice() * float(Wd.spoil_rice))); treasury.eat(float(mini(gone, treasury.rice())))
		if (Wd.monsoon_months as Array).has(m): _floods()
	injuries.exposed(crew.unsheltered(), float(Wd.cold_sick if now_frozen else Wd.wet_sick), "cold" if now_frozen else "wet")


func _floods() -> void:   # monsoon rain: the stream rises into dug trench close to it
	var stream: Array = ground.D.stream[0]; var near: float = float(Wd.flood_m) * 0.25; var cells: Array = []
	for i in ground.cells_of("d"):
		var q := Vector2((i % ground.W + 0.5) * ground.STEP, (i / ground.W + 0.5) * ground.STEP)
		for k in range(stream.size() - 1):
			var c := Geometry2D.get_closest_point_to_segment(q, Vector2(stream[k][0], stream[k][1]), Vector2(stream[k + 1][0], stream[k + 1][1]))
			if c.distance_to(q) < near:
				if rng.randf() < float(Wd.flood_chance): cells.append(i)
				break
	if not cells.is_empty(): groundworks.flood_soon(cells)


func _show() -> void:   # the rain or snow round where you are, the light dimmed
	fall.emitting = today != "clear"
	if today == "snow": fall.mesh.size = Vector2(0.03, 0.03); fall.gravity = Vector3(0, -1.5, 0); (fall.material_override as StandardMaterial3D).albedo_color = Color(1, 1, 1, 0.85)
	else: fall.mesh.size = Vector2(0.008, 0.22); fall.gravity = Vector3(0, -9.8, 0); (fall.material_override as StandardMaterial3D).albedo_color = Color(0.8, 0.84, 0.9, 0.3)
	sun.light_energy = sun_energy * (0.55 if today != "clear" else 1.0)


func follow(cam: Camera3D, map_view: bool) -> void:   # (each frame: the fall stays just in front of the camera, where you see it; none on the map)
	fall.visible = not map_view
	if today != "clear": fall.global_position = cam.global_position - cam.global_transform.basis.z * 10.0 + Vector3(0, 4, 0)


func sky_text() -> String:   # for the date tag: today's weather, and the frozen ground
	var t: String = SKY[today]
	if frozen(): t += ("  ·  " if t != "" else "") + "땅이 얼었음 · ground frozen"
	return t


func _say(key: String, facts: String) -> void:
	var line := String(Wd.lines.get(key, ""))
	var said := [{"who": F, "ko": line if line != "" else "[ line to come · %s ]" % facts}]
	if box.visible: box.closed.connect(func(): box.say(said, "", gloss, Callable()), CONNECT_ONE_SHOT)
	else: box.say(said, "", gloss, Callable())


func to_save() -> Dictionary:
	return {"weather": {"today": today, "frozen": was_frozen}}


func from_save(sv: Dictionary) -> void:
	var s: Dictionary = sv.get("weather", {})
	today = String(s.get("today", "clear")); was_frozen = bool(s.get("frozen", frozen())); _show()
