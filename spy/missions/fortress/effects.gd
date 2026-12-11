extends Node3D
## Effects: short-lived things that happen on the site and then are gone. Fire where the crew burns brush and trees
## (flames that grow, flicker and die down; smoke rising and spreading), and a collapse (the stones of what fell break
## loose and tumble down, kicking up dust, before the heap they leave is drawn). Drawn as a few MultiMeshes, so a whole
## burning hillside is still only three draws. The site makes it; Groundworks lights fires, Construction brings things
## down. Nothing here is saved: it's only what you see while it happens.

var height_at: Callable                    # (x, z) → the ground's height
var flames: MultiMesh
var smoke: MultiMesh
var blocks: MultiMesh
var fires: Array = []                      # {pos, size, t, life, puff}
var puffs: Array = []                      # {pos, vel, t, life, size, col}: smoke and dust
var stones: Array = []                     # {pos, vel, rot (Basis), spin (axis, speed), size, col, t, life}
const Ground = preload("res://missions/fortress/ground.gd")
const GRAVITY := 9.8 * Ground.Q              # (the land's at a quarter: falling at a quarter of g takes as long as a real fall, so it looks full size)
const MAX_PUFFS := 600
const MAX_STONES := 900
const SMOKY := 25.0                         # past this many fires burning, they smoke no more than this many would
const MAX_FIRES := 300                     # (flames: 3 each; the buffers are made this big once, and only the visible count changes)


func setup(ground_height: Callable) -> void:
	height_at = ground_height
	var cone := CylinderMesh.new(); cone.top_radius = 0.0; cone.bottom_radius = 0.5; cone.height = 1.0; cone.radial_segments = 6; cone.rings = 1; cone.cap_bottom = false
	flames = _mm(cone, true, true)
	var ball := SphereMesh.new(); ball.radius = 0.5; ball.height = 1.0; ball.radial_segments = 6; ball.rings = 3
	smoke = _mm(ball, true, true)   # (smoke and dust unlit too: see-through puffs stacked up are the costly part, and lighting each layer doubles it)
	var box := BoxMesh.new()
	blocks = _mm(box, false, false)
	flames.instance_count = MAX_FIRES * 3; smoke.instance_count = MAX_PUFFS + 60; blocks.instance_count = MAX_STONES   # (made once: resizing them every frame would reallocate)
	for m in [flames, smoke, blocks]: m.visible_instance_count = 0


func _mm(mesh: Mesh, see_through: bool, unlit: bool) -> MultiMesh:
	var m := MultiMesh.new(); m.transform_format = MultiMesh.TRANSFORM_3D; m.use_colors = true; m.mesh = mesh; m.instance_count = 0
	var mi := MultiMeshInstance3D.new(); mi.multimesh = m; mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if see_through else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var mat := StandardMaterial3D.new(); mat.vertex_color_use_as_albedo = true
	if see_through: mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if unlit: mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # (fire lights itself; smoke needs no sun)
	mi.material_override = mat; add_child(mi)
	return m


# ---------------------------------------------------------------- fire

func ignite(at: Vector3, size: float, life := 6.0) -> void:   # a fire on this spot: grows, burns, dies down (size: about the plant's height)
	if fires.size() >= MAX_FIRES: return   # (a huge burn: the rest burn without their own flames)
	fires.append({"pos": at, "size": size, "t": 0.0, "life": life * randf_range(0.85, 1.15), "puff": 0.0, "seed": randf() * 100.0})


func _fires(dt: float) -> void:
	var xf: Array = []
	for f in fires.duplicate():
		f.t += dt
		if f.t >= f.life: fires.erase(f); continue
		var k: float = f.t / f.life
		var heat := smoothstep(0.0, 0.2, k) * (1.0 - smoothstep(0.55, 1.0, k))   # up quickly, burns, dies down
		f.puff -= dt
		if f.puff <= 0 and puffs.size() < MAX_PUFFS:   # smoke: thick while it burns, thin as it dies
			f.puff = (0.18 + (1.0 - heat) * 0.3) * maxf(1.0, fires.size() / SMOKY)   # (a big burn: its smoke merges into one cloud anyway, so the fires share it; hundreds of see-through puffs on top of each other cost the phone more than the rest of the site)
			var dark := 0.18 + 0.25 * (1.0 - heat)
			puffs.append({"pos": f.pos + Vector3(randf_range(-0.3, 0.3), f.size * 0.6, randf_range(-0.3, 0.3)), "vel": Vector3(randf_range(-0.15, 0.15), 0.5 + heat * 0.4, randf_range(-0.15, 0.15)), "t": 0.0, "life": 3.5, "size": 0.25 + f.size * 0.4, "grow": 1.6, "col": Color(dark, dark, dark * 1.05, 0.55)})
		for j in 3:   # three tongues of flame, flickering
			var fl: float = sin(f.t * (11.0 + j * 3.0) + f.seed + j) * 0.18 + 0.82
			var h: float = f.size * 1.5 * heat * fl * (1.0 - j * 0.22)
			if h < 0.03: continue
			var off: Vector3 = Vector3(cos(f.seed + j * 2.1), 0, sin(f.seed + j * 2.1)) * f.size * 0.18 * j
			var w: float = f.size * 0.8 * heat * (1.0 - j * 0.2)
			var col: Color = Color(1.0, 0.55 + 0.3 * j / 2.0 + 0.1 * fl, 0.1 + 0.15 * j, 0.85 - 0.15 * j)
			xf.append([Transform3D(Basis.from_scale(Vector3(w, h, w)), f.pos + off + Vector3(0, h / 2, 0)), col])
	_fill(flames, xf)


# ---------------------------------------------------------------- a collapse

func collapse(pieces: Array, out: Vector3) -> void:   # pieces: [centre, size, colour, along (Vector3)]: the stones of what fell; out: the way it leans as it goes
	for p in pieces:
		if stones.size() >= MAX_STONES: break
		var c: Vector3 = p[0]; var base: float = height_at.call(c.x, c.z)
		var up: float = clampf((c.y - base) / 1.5, 0.0, 1.5)   # (the higher it was, the further out it's thrown)
		var a: Vector3 = p[3]
		stones.append({"pos": c, "vel": (out * (0.6 + up * 2.2) * randf_range(0.7, 1.3) + Vector3(randf_range(-0.6, 0.6), randf_range(0.0, 1.2), randf_range(-0.6, 0.6))) * 0.5,
			"rot": Basis.looking_at(a.normalized() if a.length() > 0.01 else Vector3.FORWARD, Vector3.UP), "axis": Vector3(randf_range(-1, 1), randf_range(-0.3, 0.3), randf_range(-1, 1)).normalized(), "spin": randf_range(1.5, 4.0),
			"size": p[1], "col": p[2], "t": randf_range(-0.35, 0.0) * up, "life": 4.0, "rest": false})
	for k in 14:   # dust thrown up along the base
		if pieces.is_empty(): break
		var c: Vector3 = pieces[randi() % pieces.size()][0]; var y: float = height_at.call(c.x, c.z)
		puffs.append({"pos": Vector3(c.x, y + 0.4, c.z), "vel": Vector3(randf_range(-1, 1), randf_range(0.3, 0.9), randf_range(-1, 1)) + out * 0.6, "t": 0.0, "life": randf_range(2.5, 4.0), "size": 0.5, "grow": 2.2, "col": Color(0.66, 0.6, 0.5, 0.5)})


func _stones(dt: float) -> void:
	var xf: Array = []
	for s in stones.duplicate():
		s.t += dt
		if s.t >= s.life: stones.erase(s); continue
		if s.t < 0:   # (still standing a moment: it gives from the top down)
			xf.append([Transform3D(s.rot.scaled(s.size), s.pos), s.col]); continue
		if not s.rest:
			s.vel.y -= GRAVITY * dt; s.pos += s.vel * dt
			s.rot = Basis(s.axis, s.spin * dt) * s.rot
			var floor_y: float = height_at.call(s.pos.x, s.pos.z) + s.size.y * 0.35
			if s.pos.y < floor_y:   # it hits the ground: a bounce, slower each time; then it lies there
				s.pos.y = floor_y
				if absf(s.vel.y) > 1.0 and puffs.size() < MAX_PUFFS: puffs.append({"pos": s.pos, "vel": Vector3(randf_range(-0.5, 0.5), 0.5, randf_range(-0.5, 0.5)), "t": 0.0, "life": 2.0, "size": 0.3, "grow": 2.0, "col": Color(0.66, 0.6, 0.5, 0.4)})
				s.vel.y = -s.vel.y * 0.25; s.vel.x *= 0.5; s.vel.z *= 0.5; s.spin *= 0.5
				if s.vel.length() < 0.3: s.rest = true
		var fade: float = clampf((s.life - s.t) / 0.5, 0.0, 1.0)   # (sinks a little as the heap takes its place)
		xf.append([Transform3D(s.rot.scaled(s.size * (0.6 + 0.4 * fade)), s.pos - Vector3(0, (1.0 - fade) * 0.3, 0)), s.col])
	_fill(blocks, xf)


func _puffs(dt: float) -> void:
	var xf: Array = []
	for p in puffs.duplicate():
		p.t += dt
		if p.t >= p.life: puffs.erase(p); continue
		var k: float = p.t / p.life
		p.pos += p.vel * dt; p.vel *= 1.0 - 0.6 * dt; p.vel.y += 0.15 * dt
		var r: float = p.size * (1.0 + p.grow * k)
		var col: Color = p.col; col.a *= (1.0 - k) * smoothstep(0.0, 0.1, k)
		xf.append([Transform3D(Basis.from_scale(Vector3.ONE * r), p.pos), col])
	_fill(smoke, xf)


func _fill(m: MultiMesh, xf: Array) -> void:
	var n := mini(xf.size(), m.instance_count)
	for i in n: m.set_instance_transform(i, xf[i][0]); m.set_instance_color(i, xf[i][1])
	m.visible_instance_count = n


func busy() -> bool:   # something's still burning, falling or settling
	return not (fires.is_empty() and stones.is_empty() and puffs.is_empty())


func _process(dt: float) -> void:
	if not busy() and flames.visible_instance_count + smoke.visible_instance_count + blocks.visible_instance_count == 0: return
	_fires(dt); _stones(dt); _puffs(dt)
