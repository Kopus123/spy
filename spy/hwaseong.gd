extends Node3D
## Hwaseong, the site: the real land at Suwon, a quarter of real size (the user's design: the map comes first).
## 팔달산 on the west, 수원천 running north to south through the middle, mud by the water, rock on the hill,
## brush to clear. No walls yet: the player builds those later. Walk it; the ground under you says what it is.
## The land comes from spy/data/hwaseong.json (made by tools/hwaseong_terrain.py).

const Lines = preload("res://lines.gd")
var D: Dictionary = Lines.data("hwaseong")
const GROUND := {"f": ["단단한 땅", "firm ground", 1.0], "m": ["진흙", "mud: soft, it sinks walls", 0.45], "r": ["바위", "rock: the hill", 0.7], "b": ["덤불", "brush: needs clearing", 0.6]}
var test := false
var W := 0
var H := 0
var STEP := 2.0
var hts := PackedFloat32Array()
var cam: Camera3D
var player: Node3D
var target := Vector3.ZERO
var yaw := 0.6
var pitch := -0.45
var dist := 26.0
var pressed := false
var press_at := Vector2.ZERO
var dragging := false
var touches := {}
var pinch_from := 0.0
var map_view := false
var dot: MeshInstance3D
var ground_l: Label
var map_b: Button
var ride_b: Button
var rider: Node3D                         # you: the body sits up on the saddle when you ride
var horse: Node3D                         # 말: stays where you got off; called, it trots over
var riding := false
var calling := false
var gait := 0.0
const WALK := 6.0
const GALLOP := 24.0                      # four times walking: the far side in about 20 s
var zoom_bs: Array = []
var menu_b: Button
var mats := {}
var F_SONG: Font = load("res://fonts/SongMyung-Regular.ttf")
var F_GOWUN: Font = load("res://fonts/GowunBatang-Regular.ttf")


func _ready() -> void:
	test = "--hwaseongtest" in OS.get_cmdline_user_args()
	W = D.w; H = D.h; STEP = D.step
	hts.resize(W * H)
	for i in W * H: hts[i] = float(D.heights[i]) / 10.0
	_sky()
	_land()
	_stream()
	_plants()
	_player()
	_hud()
	_place_camera()
	if test: _run_test()


# ---------------------------------------------------------------- the land

func _mat(k: String, col: Color, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new(); m.albedo_color = col; m.roughness = rough; mats[k] = m; return m


func _sky() -> void:
	var env := WorldEnvironment.new(); var e := Environment.new()
	var sky := Sky.new(); var sm := ProceduralSkyMaterial.new(); sm.sky_top_color = Color(0.38, 0.55, 0.8); sm.sky_horizon_color = Color(0.78, 0.82, 0.86)
	sm.ground_horizon_color = Color(0.55, 0.55, 0.48); sky.sky_material = sm; e.sky = sky; e.background_mode = Environment.BG_SKY
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY; e.ambient_light_energy = 0.8; e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.fog_enabled = true; e.fog_light_color = Color(0.75, 0.8, 0.85); e.fog_density = 0.0005
	env.environment = e; add_child(env); env.name = "Env"
	var sun := DirectionalLight3D.new(); sun.rotation_degrees = Vector3(-48, -35, 0); sun.light_energy = 1.2; sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0; add_child(sun)


func kind_at(x: float, z: float) -> String:   # the ground at a point (f, m, r, b)
	var c := clampi(int(x / STEP), 0, W - 1); var r := clampi(int(z / STEP), 0, H - 1)
	return D.ground[r][c]


func height_at(x: float, z: float) -> float:   # bilinear between the four samples round the point
	var fx := clampf(x / STEP, 0, W - 1.001); var fz := clampf(z / STEP, 0, H - 1.001)
	var c := int(fx); var r := int(fz); var tx := fx - c; var tz := fz - r
	var a := hts[r * W + c]; var b := hts[r * W + c + 1]; var d := hts[(r + 1) * W + c]; var e := hts[(r + 1) * W + c + 1]
	return lerpf(lerpf(a, b, tx), lerpf(d, e, tx), tz)


func _ground_color(k: String, n: float) -> Color:
	match k:
		"m": return Color(0.3, 0.22, 0.15).lerp(Color(0.24, 0.18, 0.12), n)
		"r": return Color(0.45, 0.42, 0.36).lerp(Color(0.37, 0.35, 0.3), n)
		"b": return Color(0.28, 0.36, 0.18).lerp(Color(0.22, 0.31, 0.15), n)
	return Color(0.55, 0.5, 0.33).lerp(Color(0.47, 0.5, 0.3), n)


func _land() -> void:   # one mesh: a vertex per sample, coloured by its ground, a little noise so it isn't flat paint
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var noise := FastNoiseLite.new(); noise.seed = 1796; noise.frequency = 0.08
	for r in H:
		for c in W:
			var n := noise.get_noise_2d(c, r) * 0.5 + 0.5
			st.set_color(_ground_color(D.ground[r][c], n))
			st.set_uv(Vector2(c, r))
			st.add_vertex(Vector3(c * STEP, hts[r * W + c], r * STEP))
	for r in H - 1:
		for c in W - 1:
			var i := r * W + c
			st.add_index(i); st.add_index(i + 1); st.add_index(i + W)
			st.add_index(i + 1); st.add_index(i + W + 1); st.add_index(i + W)
	st.generate_normals()
	var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.name = "Land"
	var m := StandardMaterial3D.new(); m.vertex_color_use_as_albedo = true; m.vertex_color_is_srgb = true; m.roughness = 0.95; mi.material_override = m
	add_child(mi)
	# the land's edge: drop it down to a skirt so it doesn't float
	var sk := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(W * STEP + 400, 1, H * STEP + 400); sk.mesh = bm
	sk.position = Vector3(W * STEP / 2, -4.0, H * STEP / 2); sk.material_override = _mat("far", Color(0.42, 0.46, 0.3)); add_child(sk)


func _stream() -> void:   # 수원천: a ribbon of water down its bed
	var wm := _mat("water", Color(0.25, 0.42, 0.52, 0.85), 0.15); wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA; wm.metallic = 0.1; wm.cull_mode = BaseMaterial3D.CULL_DISABLED
	for line in D.stream:
		if line.size() < 2: continue
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for k in line.size():
			var p := Vector2(line[k][0], line[k][1])
			var q := Vector2(line[mini(k + 1, line.size() - 1)][0], line[mini(k + 1, line.size() - 1)][1])
			var o := Vector2(line[maxi(k - 1, 0)][0], line[maxi(k - 1, 0)][1])
			var dir := (q - o).normalized(); var side := Vector2(-dir.y, dir.x) * 2.6
			var y: float = line[k][2] if line[k].size() > 2 else height_at(p.x, p.y) + 0.45   # (the water level, never rising downstream)
			st.set_normal(Vector3.UP); st.add_vertex(Vector3(p.x + side.x, y, p.y + side.y))
			st.set_normal(Vector3.UP); st.add_vertex(Vector3(p.x - side.x, y, p.y - side.y))
		var mi := MeshInstance3D.new(); mi.mesh = st.commit(); mi.material_override = wm; mi.name = "Stream"; add_child(mi)


func _multi(mesh: Mesh, mat: Material, xf: Array) -> void:
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = mesh; mm.instance_count = xf.size()
	for i in xf.size(): mm.set_instance_transform(i, xf[i])
	var mi := MultiMeshInstance3D.new(); mi.multimesh = mm; mi.material_override = mat; add_child(mi)


func _plants() -> void:   # bushes on the brush, pines on the hill, boulders on the rock, puddles in the mud
	var rng := RandomNumberGenerator.new(); rng.seed = 1794
	var bush: Array = []; var pine: Array = []; var rock: Array = []; var pud: Array = []
	for r in H:
		for c in W:
			var k: String = D.ground[r][c]
			var x := c * STEP + rng.randf_range(-0.8, 0.8); var z := r * STEP + rng.randf_range(-0.8, 0.8); var y := height_at(x, z)
			var roll := rng.randf()
			if k == "b" and roll < 0.35:
				var s := rng.randf_range(0.7, 1.4)
				bush.append(Transform3D(Basis.from_scale(Vector3(s, s * 0.7, s)), Vector3(x, y + 0.3 * s, z)))
			elif k == "r" and roll < 0.06:
				var s := rng.randf_range(0.5, 1.3)
				rock.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.3, s * 0.7, s)), Vector3(x, y + 0.2 * s, z)))
			elif k == "r" and roll < 0.14 and y > 8.0:
				var s := rng.randf_range(0.8, 1.3)
				pine.append(Transform3D(Basis.from_scale(Vector3(s, s, s)), Vector3(x, y, z)))
			elif k == "m" and roll < 0.025:
				var s := rng.randf_range(0.4, 0.9)
				pud.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s * 1.5, 1, s)), Vector3(x, y + 0.04, z)))
	var sph := SphereMesh.new(); sph.radius = 0.6; sph.height = 1.2; sph.radial_segments = 8; sph.rings = 4
	_multi(sph, _mat("bush", Color(0.2, 0.32, 0.14)), bush)
	var bx := SphereMesh.new(); bx.radius = 0.5; bx.height = 0.8; bx.radial_segments = 6; bx.rings = 3
	_multi(bx, _mat("boulder", Color(0.55, 0.54, 0.5)), rock)
	var cone := CylinderMesh.new(); cone.top_radius = 0.0; cone.bottom_radius = 1.1; cone.height = 3.6; cone.radial_segments = 7
	var tr: Array = []; var trunk: Array = []
	for t in pine: tr.append(Transform3D(t.basis, t.origin + Vector3(0, 2.6, 0))); trunk.append(Transform3D(t.basis, t.origin + Vector3(0, 0.5, 0)))
	_multi(cone, _mat("pine", Color(0.13, 0.27, 0.16)), tr)
	var tk := CylinderMesh.new(); tk.top_radius = 0.12; tk.bottom_radius = 0.16; tk.height = 1.0; tk.radial_segments = 5
	_multi(tk, _mat("trunk", Color(0.4, 0.26, 0.16)), trunk)
	var disc := CylinderMesh.new(); disc.top_radius = 0.7; disc.bottom_radius = 0.7; disc.height = 0.02; disc.radial_segments = 10
	var pm := _mat("puddle", Color(0.3, 0.36, 0.38), 0.1); pm.metallic = 0.2
	_multi(disc, pm, pud)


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
	ride_b.text = "내리기" if riding else ("오는 중…" if calling else "말 타기")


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
	var tl := Label.new(); tl.text = "화성 터 · the site at Suwon (a quarter of real size)"; tl.add_theme_font_size_override("font_size", 18); tl.add_theme_color_override("font_color", Color(0.137, 0.09, 0.063)); title.add_child(tl)
	menu_b = _button(cl, "MENU", 22, Vector2(116, 52)); menu_b.pressed.connect(func(): get_tree().change_scene_to_file("res://menu.tscn"))
	map_b = _button(cl, "지도", 22, Vector2(116, 52)); map_b.pressed.connect(_toggle_map)
	ride_b = _button(cl, "말 타기", 22, Vector2(116, 52)); ride_b.pressed.connect(_ride)
	for k in 2:
		var z := _button(cl, ["+", "−"][k], 34, Vector2(76, 76)); zoom_bs.append(z)
		z.pressed.connect(func(): dist = clampf(dist * (0.8 if k == 0 else 1.25), 8.0, 140.0); _place_camera())
	cam = Camera3D.new(); cam.fov = 55; cam.far = 2000; add_child(cam)
	get_viewport().size_changed.connect(_layout); _layout()


func _layout() -> void:
	var r := get_viewport().get_visible_rect().size
	menu_b.position = Vector2(r.x - 130, 10); map_b.position = Vector2(r.x - 130, 72); ride_b.position = Vector2(r.x - 130, 134)
	for k in zoom_bs.size(): zoom_bs[k].position = Vector2(r.x - 90, r.y * 0.35 + k * 84)


func _toggle_map() -> void:   # the whole site from above, and back
	map_view = not map_view; map_b.text = "돌아가기" if map_view else "지도"
	map_b.add_theme_font_size_override("font_size", 18 if map_view else 22)
	_place_camera()


func _place_camera() -> void:
	if cam == null or player == null: return
	($Env as WorldEnvironment).environment.fog_enabled = not map_view   # (no haze over the map)
	if map_view:
		var mid := Vector3(W * STEP / 2, 0, H * STEP / 2)
		cam.position = mid + Vector3(0, maxf(W, H) * STEP * 1.05, 0.01); cam.look_at(mid, Vector3(0, 0, -1)); return
	var focus := player.position + Vector3(0, 1.5, 0)
	var off := Vector3(sin(yaw) * cos(pitch), -sin(pitch), cos(yaw) * cos(pitch)) * dist
	cam.position = focus + off
	cam.position.y = maxf(cam.position.y, height_at(cam.position.x, cam.position.z) + 1.0)   # never under the hill
	cam.look_at(focus, Vector3.UP)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		if e.pressed: touches[e.index] = e.position
		else: touches.erase(e.index)
		if touches.size() == 2: pinch_from = touches.values()[0].distance_to(touches.values()[1])
	elif e is InputEventScreenDrag and touches.size() == 2:
		touches[e.index] = e.position
		var d: float = touches.values()[0].distance_to(touches.values()[1])
		if pinch_from > 0.0: dist = clampf(dist * pinch_from / d, 8.0, 140.0); _place_camera()
		pinch_from = d
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP: dist = clampf(dist * 0.9, 8.0, 140.0); _place_camera()
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN: dist = clampf(dist * 1.1, 8.0, 140.0); _place_camera()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed: pressed = true; dragging = false; press_at = e.position
			else:
				if pressed and not dragging and touches.size() < 2: _tap(e.position)
				pressed = false
	elif e is InputEventMouseMotion and pressed and touches.size() < 2 and not map_view:
		if not dragging and e.position.distance_to(press_at) > 12.0: dragging = true
		if dragging: yaw -= e.relative.x * 0.006; pitch = clampf(pitch - e.relative.y * 0.004, -1.35, -0.08); _place_camera()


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
	ground_l.text = "%s · %s" % [GROUND[k][0], GROUND[k][1]]


# ---------------------------------------------------------------- tester (python tools/spy.py test hwaseong)

var _fails := 0
func _check(ok: bool, what: String) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok: _fails += 1


func _shot(nm: String) -> void:
	await RenderingServer.frame_post_draw
	var dir := ProjectSettings.globalize_path("res://").path_join("../build/spy"); DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join(nm + ".png"))


func _find(kind: String, near: Vector3) -> Vector3:   # (tester) the nearest cell of this ground
	var best := Vector3.ZERO; var bd := INF
	for r in H:
		for c in W:
			if D.ground[r][c] != kind: continue
			var p := Vector3(c * STEP + STEP / 2, 0, r * STEP + STEP / 2); var d := p.distance_to(near)
			if d < bd: bd = d; best = p
	best.y = height_at(best.x, best.z); return best


func _run_test() -> void:
	get_window().position = Vector2i(-3000, 60)
	await get_tree().process_frame
	print("== hwaseong")
	_check(W * H == D.heights.size() and W * STEP > 400 and H * STEP > 400, "the site: %d × %d m, a quarter of real size" % [W * STEP, H * STEP])
	var hill := Vector2(D.hill[0], D.hill[1])
	var inside: Array = []   # the stream's points on the site
	for line in D.stream:
		for p in line:
			if p[0] > 0 and p[1] > 0 and p[0] < W * STEP and p[1] < H * STEP: inside.append(p)
	var sx: float = inside[inside.size() / 2][0]; var sz: float = inside[inside.size() / 2][1]
	_check(inside.all(func(p): return kind_at(p[0], p[1]) == "m"), "mud all along the stream (%d points)" % inside.size())
	_check(inside.all(func(p): return p[2] > height_at(p[0], p[1]) + 0.2), "the water runs the whole way through, above its bed everywhere")
	var down := true
	for i in range(1, D.stream[0].size()): down = down and D.stream[0][i][2] <= D.stream[0][i - 1][2]
	_check(down, "and it never runs uphill (north to south)")
	_check(hill.x < W * STEP * 0.4 and height_at(hill.x, hill.y) > height_at(sx, sz) + 12.0, "팔달산 on the west, well above the stream (%.0f m vs %.0f m)" % [height_at(hill.x, hill.y), height_at(sx, sz)])
	_check(kind_at(sx, sz) == "m" and sx > hill.x, "수원천 runs east of the hill, with mud on its banks")
	var counts := {"f": 0, "m": 0, "r": 0, "b": 0}
	for row in D.ground:
		for ch in row: counts[ch] += 1
	_check(counts.values().all(func(v): return v > 500), "four kinds of ground: %s" % str(counts))
	await _shot("hwaseong_start")
	_toggle_map(); await get_tree().process_frame
	await _shot("hwaseong_map")
	_check(map_view and cam.position.y > 400, "지도: the whole site from above")
	var mid := get_viewport().get_visible_rect().size / 2
	var g: Variant = ground_hit(mid)
	_check(g != null and absf(g.x - W * STEP / 2) < 30 and absf(g.z - H * STEP / 2) < 30, "tap the map: it finds the ground under your finger")
	_toggle_map()
	# mud slows you
	var m := _find("m", player.position); var f := _find("f", player.position)
	var speeds := {}
	for at in [m, f]:
		player.position = at; target = at + Vector3(3, 0, 0)
		var before := player.position
		_process(0.1)
		speeds[kind_at(at.x, at.z)] = player.position.distance_to(before) / 0.1
	_check(speeds.get("m", 9.0) < speeds.get("f", 0.0) * 0.6, "mud is slow going (%.1f vs %.1f m/s)" % [speeds.get("m", 0.0), speeds.get("f", 0.0)])
	player.position = m; target = m; _process(0.01)
	_check(ground_l.text.begins_with("진흙"), "the tag says what's under you: " + ground_l.text)
	yaw = 0.9; pitch = -0.35; dist = 30.0; _place_camera()
	await _shot("hwaseong_stream")
	var sp2: Array = inside[int(inside.size() * 0.8)]; player.position = Vector3(sp2[0] + 12, height_at(sp2[0] + 12, sp2[1]), sp2[1]); target = player.position
	yaw = 0.2; pitch = -0.5; dist = 70.0; _place_camera()
	await _shot("hwaseong_stream_south")
	var hp := Vector3(hill.x + 20, 0, hill.y); player.position = Vector3(hp.x, height_at(hp.x, hp.z), hp.z); target = player.position
	yaw = 1.3; pitch = -0.3; dist = 40.0; _place_camera(); _process(0.01)
	_check(cam.position.y > height_at(cam.position.x, cam.position.z), "the camera never goes under the hill")
	await _shot("hwaseong_hill")
	yaw = -2.2; pitch = -0.35; dist = 60.0; _place_camera()
	await _shot("hwaseong_from_hill")
	# the horse: far off, he comes; ride at four times walking; get off and he stays
	var a := _find("f", Vector3(W * STEP * 0.8, 0, H * STEP * 0.3)); player.position = a; target = a
	_check(player.position.distance_to(horse.position) > 50, "the horse is far away (%.0f m)" % player.position.distance_to(horse.position))
	_ride()
	_check(calling and not riding and ride_b.text == "오는 중…", "말 타기: he's called over")
	for k in 600:
		_process(1.0 / 30.0)
		if riding: break
	_check(riding and horse.position.distance_to(player.position) < 0.1 and rider.position.y > 1.0, "he trots over and you get on")
	target = player.position + Vector3(-20, 0, 0); var p0 := player.position
	_process(0.1)
	var sp := Vector2(player.position.x - p0.x, player.position.z - p0.z).length() / 0.1
	_check(sp > WALK * 2.5 * float(GROUND[kind_at(p0.x, p0.z)][2]), "riding: %.1f m/s (walking is %.0f)" % [sp, WALK])
	for k in 60: _process(1.0 / 30.0)
	yaw = 2.2; pitch = -0.25; dist = 12.0; _place_camera()
	await _shot("hwaseong_horse")
	_ride()
	_check(not riding and rider.position.y == 0.0 and player.position.distance_to(horse.position) > 0.8 and ride_b.text == "말 타기", "내리기: you get off beside him; he stays")
	print("DONE %d failed" % _fails)
	get_tree().quit(1 if _fails else 0)
