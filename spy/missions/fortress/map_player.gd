extends Node3D
## Map and player: how you see the site and move about it. It owns the camera (walking along behind you, or the map
## from above, with its zoom and slide), the gestures that move it (pinch, two-finger slide, drag to turn round, tap
## to walk), you and the horse (walking, mud slowing you, riding, calling him over), and finding the land under a
## point on the screen. The site's tools get the touches first; what they don't use comes here. It announces
## map_toggled, zoomed and ride_changed; the site reacts (its bars, the plan, the ride button).

signal map_toggled(on: bool)
signal zoomed
signal ride_changed(text: String)

const Ground = preload("res://missions/fortress/ground.gd")
var ground: Ground                         # the land (heights, what's underfoot)
var env: Environment                       # (no haze over the map)
var mat: Callable                          # (key, colour, roughness) → a material
var blk: Callable                          # (parent, size, position, material) → a box
var ball: Callable                         # (parent, radius, position, material, squash) → a ball
var taps_walk: Callable = func() -> bool: return true   # (a tap only walks you when the site says so: not while planning)
var map_h := 0.0                           # the map camera's height (pinch to zoom)
var map_at := Vector2.ZERO                 # what it's over (drag to slide)
var pinch_mid := Vector2.ZERO
var cam: Camera3D
var player: Node3D
var target := Vector3.ZERO
var yaw := 0.6
var pitch := -0.45
var dist := 9.0
var pressed := false
var press_at := Vector2.ZERO
var dragging := false
var touches := {}
var pinch_from := 0.0
var map_view := false
var dot: MeshInstance3D
var rider: Node3D                         # you: the body sits up on the saddle when you ride
var horse: Node3D                         # 말: stays where you got off; called, it trots over
var riding := false
var calling := false
var gait := 0.0
const WALK := 1.5                         # (a quarter-size person at a brisk walk: 6 m/s real; the land's a quarter too)
const GALLOP := 6.0                       # four times walking: the far side in about 80 s


func setup(land: Ground, environment: Environment, material: Callable, box: Callable, sphere: Callable) -> void:
	ground = land; env = environment; mat = material; blk = box; ball = sphere
	cam = Camera3D.new(); cam.fov = 55; cam.far = 2000; add_child(cam)
	_make_you()


func _make_you() -> void:
	player = Node3D.new(); add_child(player); rider = Node3D.new(); rider.scale = Vector3.ONE * Ground.Q; player.add_child(rider)   # (you, life-size, at the land's quarter)
	var b := MeshInstance3D.new(); var cap := CapsuleMesh.new(); cap.radius = 0.38; cap.height = 1.5; cap.radial_segments = 12; cap.rings = 2; b.mesh = cap; b.material_override = mat.call("robe", Color(0.2, 0.32, 0.6)); b.position = Vector3(0, 0.75, 0); rider.add_child(b)
	ball.call(rider, 0.24, Vector3(0, 1.72, 0), mat.call("skin", Color(0.86, 0.68, 0.52)))
	var hat: Material = mat.call("hat", Color(0.08, 0.08, 0.09))
	var brim := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.9, 0.04, 0.9); brim.mesh = bm; brim.material_override = hat; brim.position = Vector3(0, 1.9, 0); rider.add_child(brim)
	var cr := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.16; cy.bottom_radius = 0.2; cy.height = 0.3; cy.radial_segments = 12; cr.mesh = cy; cr.material_override = hat; cr.position = Vector3(0, 2.06, 0); rider.add_child(cr)
	ball.call(rider, 0.25, Vector3(0, 1.7, 0.2), mat.call("gold", Color(0.85, 0.66, 0.28), 0.4), Vector3(0.96, 1.12, 0.3))
	ball.call(rider, 0.25, Vector3(0, 1.7, 0.225), mat.call("lacquer", Color(0.05, 0.05, 0.07), 0.25), Vector3(0.88, 1.04, 0.3))
	var start := Vector3(ground.W * ground.STEP * 0.55, 0, ground.H * ground.STEP * 0.5)   # just east of the stream, mid-site
	player.position = Vector3(start.x, ground.height_at(start.x, start.z), start.z); target = player.position
	dot = MeshInstance3D.new(); var dm := CylinderMesh.new(); dm.top_radius = 0.15; dm.bottom_radius = 0.15; dm.height = 0.04; dot.mesh = dm
	var dmat := StandardMaterial3D.new(); dmat.albedo_color = Color(1, 0.85, 0.3); dmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; dot.material_override = dmat
	dot.visible = false; add_child(dot)
	_horse()

func _horse() -> void:   # a bay horse with a red saddle (a plain block of a head: no face)
	horse = Node3D.new(); horse.scale = Vector3.ONE * Ground.Q; add_child(horse)
	var coat: Material = mat.call("horse", Color(0.42, 0.26, 0.15)); var dark: Material = mat.call("mane", Color(0.12, 0.08, 0.06)); var red: Material = mat.call("saddle", Color(0.62, 0.17, 0.12))
	blk.call(horse, Vector3(0.62, 0.75, 1.8), Vector3(0, 1.25, 0), coat)
	var neck: MeshInstance3D = blk.call(horse, Vector3(0.36, 0.95, 0.42), Vector3(0, 1.75, 0.95), coat); neck.rotation.x = 0.55
	blk.call(horse, Vector3(0.3, 0.36, 0.72), Vector3(0, 2.12, 1.35), coat)
	var mane: MeshInstance3D = blk.call(horse, Vector3(0.1, 0.8, 0.2), Vector3(0, 1.95, 0.78), dark); mane.rotation.x = 0.55
	var tail: MeshInstance3D = blk.call(horse, Vector3(0.12, 0.8, 0.14), Vector3(0, 1.15, -1.0), dark); tail.rotation.x = -0.35
	blk.call(horse, Vector3(0.7, 0.12, 0.7), Vector3(0, 1.66, -0.05), red)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			var leg := Node3D.new(); leg.position = Vector3(sx * 0.2, 0.95, sz * 0.68); leg.name = "leg"; horse.add_child(leg)
			blk.call(leg, Vector3(0.17, 0.95, 0.17), Vector3(0, -0.47, 0), coat)
	var at := player.position + Vector3(0.6, 0, 0.3)
	horse.position = Vector3(at.x, ground.height_at(at.x, at.z), at.z)

func toggle_ride() -> void:   # 말 타기: get on (if he's far off, he comes to you first); 내리기: get off, he stays there
	if riding:
		riding = false; rider.position = Vector3.ZERO
		var off := player.global_transform.basis.x * 1.2 * Ground.Q
		player.position += off; target = player.position
	elif player.position.distance_to(horse.position) < 0.7: _mount()
	else: calling = true
	ride_changed.emit(ride_text())

func _mount() -> void:
	riding = true; calling = false
	player.position = Vector3(horse.position.x, player.position.y, horse.position.z); target = player.position; player.rotation.y = horse.rotation.y
	rider.position = Vector3(0, 1.3 * Ground.Q, 0)   # (in the saddle)
	ride_changed.emit(ride_text())

func ride_text() -> String:   # what the ride button says
	return "내리기\nget off" if riding else ("오는 중…\ncoming" if calling else "말 타기\nride")

func toggle_map() -> void:   # the whole site from above, and back (the site reacts to map_toggled: its bars, the plan, the intro)
	map_view = not map_view
	if map_view: map_h = map_top(); map_at = Vector2(ground.W, ground.H) * ground.STEP / 2
	place_camera()
	map_toggled.emit(map_view)

func walk_beside(k: Vector3) -> void:   # (someone you walk with: the King on his visit) you at their side, the camera on them
	player.position = k + Vector3(-0.9, 0, -0.4); player.position.y = ground.height_at(player.position.x, player.position.z)
	target = k; place_camera()


func place_camera() -> void:
	if cam == null or player == null: return
	env.fog_enabled = not map_view   # (no haze over the map)
	if map_view:   # straight down over map_at, map_h up; the map sits in the space above the tool bar
		var top := map_top()
		map_h = clampf(map_h, 40.0, top)
		var half := (top - map_h) / top * Vector2(ground.W, ground.H) * ground.STEP / 2   # (zoomed in, you can slide to the edges, not past them)
		var mid := Vector2(ground.W, ground.H) * ground.STEP / 2
		map_at = Vector2(clampf(map_at.x, mid.x - half.x, mid.x + half.x), clampf(map_at.y, mid.y - half.y, mid.y + half.y))
		var down := (BAR_PX - TOP_PX) / 2.0 * m_per_px()   # (what's at map_at shows in the middle of the open space, not behind the bar or the tags)
		cam.position = Vector3(map_at.x, map_h, map_at.y + down + 0.01); cam.look_at(Vector3(map_at.x, 0, map_at.y + down), Vector3(0, 0, -1)); return
	var focus := player.position + Vector3(0, 0.4, 0)
	var off := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.position = focus + off
	cam.position.y = maxf(cam.position.y, ground.height_at(cam.position.x, cam.position.z) + 0.3)   # never under the hill
	cam.look_at(focus, Vector3.UP)

const TOP_PX := 185.0                       # the screen's top: the tags, the notes and the next-step line (nothing of the map hidden under them)
const BAR_PX := 120.0                       # the tool bar along the bottom

func map_top() -> float:   # zoomed all the way out: the whole site fits between the tags at the top and the bar
	var vp := get_viewport().get_visible_rect().size
	var mpp := maxf(ground.H * ground.STEP * 1.04 / (vp.y - BAR_PX - TOP_PX), ground.W * ground.STEP * 1.04 / vp.x)
	return mpp * vp.y / (2.0 * tan(deg_to_rad(cam.fov / 2.0)))

func m_per_px_out() -> float:   # the same, zoomed all the way out (things drawn for the map are sized so they show at this)
	return 2.0 * map_top() * tan(deg_to_rad(cam.fov / 2.0)) / get_viewport().get_visible_rect().size.y

func m_per_px() -> float:   # on the map: how many metres one screen pixel covers
	return 2.0 * map_h * tan(deg_to_rad(cam.fov / 2.0)) / get_viewport().get_visible_rect().size.y

func zoom(f: float, at := Vector2(-1, -1)) -> void:   # on the map, towards the point under your fingers (or the mouse), not the middle
	if map_view:
		var before: Variant = flat(at) if at.x >= 0 else null
		map_h *= f; place_camera()
		if before != null: map_at += (before as Vector2) - (flat(at) as Vector2)
	else: dist = clampf(dist * f, 2.0, 140.0)
	place_camera()
	zoomed.emit()

func _input(e: InputEvent) -> void:   # fingers counted here, before any button sees them (a finger lifted off a button must still count as lifted)
	if e is InputEventScreenTouch:
		if e.pressed: touches[e.index] = e.position
		else: touches.erase(e.index)

func gesture(e: InputEvent) -> bool:   # two fingers (pinch to zoom, slide) and the mouse wheel: always the view's. True if it used the event
	if e is InputEventScreenTouch:
		if touches.size() == 2:
			pinch_from = touches.values()[0].distance_to(touches.values()[1]); pinch_mid = (touches.values()[0] + touches.values()[1]) / 2
			pressed = false   # (two fingers: zoom and slide, never a tap)
			return true
	elif e is InputEventScreenDrag and touches.size() == 2:
		touches[e.index] = e.position
		var d: float = touches.values()[0].distance_to(touches.values()[1]); var mid: Vector2 = (touches.values()[0] + touches.values()[1]) / 2
		if pinch_from > 0.0 and d > 0.0: zoom(pinch_from / d, mid if map_view else Vector2(-1, -1))
		if map_view: map_at -= (mid - pinch_mid) * m_per_px(); place_camera()
		pinch_from = d; pinch_mid = mid
		return true
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: zoom(0.9, e.position); return true
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: zoom(1.1, e.position); return true
	return false


func pointer(e: InputEvent) -> void:   # one finger with no tool: tap to walk there, drag to slide the map or turn round
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed: pressed = true; dragging = false; press_at = e.position
		else:
			if pressed and not dragging and touches.size() < 2: _tap(e.position)
			pressed = false
	elif e is InputEventMouseMotion and pressed and touches.size() < 2:
		if not dragging and e.position.distance_to(press_at) > 12.0: dragging = true
		if not dragging: return
		if map_view: map_at -= e.relative * m_per_px(); place_camera()   # one finger on the map (no tool): slide it
		else: yaw -= e.relative.x * 0.006; pitch = clampf(pitch - e.relative.y * 0.004, -1.35, -0.08); place_camera()

func flat(at: Vector2) -> Vector2:   # the map point under a spot on the screen (the camera looks straight down)
	var from := cam.project_ray_origin(at); var dir := cam.project_ray_normal(at)
	var p := from + dir * (-from.y / minf(dir.y, -0.001))
	return Vector2(p.x, p.z)

func ground_hit(at: Vector2) -> Variant:   # where a point on the screen meets the land (marching down the ray), or null
	var from := cam.project_ray_origin(at); var dir := cam.project_ray_normal(at)
	var t := 0.0
	while t < 1500.0:
		var p := from + dir * t
		if p.x >= 0 and p.z >= 0 and p.x <= (ground.W - 1) * ground.STEP and p.z <= (ground.H - 1) * ground.STEP and p.y <= ground.height_at(p.x, p.z):
			return Vector3(p.x, ground.height_at(p.x, p.z), p.z)
		t += 0.5 if t < 80 else 2.0
	return null

func _tap(at: Vector2) -> void:   # walk there
	if not taps_walk.call(): return   # (on the map a tap picks things, it doesn't take you anywhere)
	var g: Variant = ground_hit(at)
	if g == null: return
	target = g; dot.position = target + Vector3(0, 0.05, 0); dot.visible = true

func tick(dt: float) -> void:   # you walk to where you tapped (mud, brush and rock slow you down); the horse follows or carries you
	var to := target - player.position; to.y = 0
	var k := ground.kind_at(player.position.x, player.position.z)
	if to.length() > 0.15:
		var step := minf(to.length(), (GALLOP if riding else WALK) * float(ground.GROUND[k][2]) * dt)   # mud, brush and rock slow you down (the horse too)
		player.position += to.normalized() * step; player.rotation.y = atan2(to.x, to.z)
		if to.length() <= step + 0.15: dot.visible = false
		place_camera()
	player.position.y = ground.height_at(player.position.x, player.position.z)
	var moving := to.length() > 0.15
	if riding:   # he's under you
		horse.position = player.position; horse.rotation.y = player.rotation.y
	elif calling:   # he trots over
		var h := player.position - horse.position; h.y = 0
		if h.length() < 0.5: _mount()
		else:
			horse.position += h.normalized() * minf(h.length(), GALLOP * 0.8 * dt); horse.rotation.y = atan2(h.x, h.z)
			horse.position.y = ground.height_at(horse.position.x, horse.position.z); moving = true
	if moving and (riding or calling): gait += dt * (14.0 if riding else 10.0)
	var swing := sin(gait) * 0.6 if moving and (riding or calling) else 0.0
	var n := 0
	for leg in horse.get_children():
		if leg.name.begins_with("leg"):
			leg.rotation.x = swing * (1 if n in [0, 3] else -1); n += 1
	rider.position.y = (1.3 + absf(sin(gait)) * 0.08) * Ground.Q if riding else 0.0


func to_save() -> Dictionary:   # (the same fields the save has always had)
	return {"player": [player.position.x, player.position.z], "horse": [horse.position.x, horse.position.z], "riding": riding}


func from_save(sv: Dictionary) -> void:
	if not sv.has("player"): return
	var p := Vector3(sv.player[0], 0, sv.player[1]); p.y = ground.height_at(p.x, p.z); player.position = p; target = p
	var h := Vector3(sv.horse[0], 0, sv.horse[1]); h.y = ground.height_at(h.x, h.z); horse.position = h
	if sv.get("riding", false): _mount()
	place_camera()
