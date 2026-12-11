extends Node3D
## Stores: the site's materials and where they sit. Timber and the timber yard (with a log stacked there for every
## 2 timber), the log piles at the foot of each cutting, and earth (흙) on its mounds beside the trench.
## It's the only thing that changes them: others ask it to add, take, reserve and find. Where things go (which bank
## the earth is thrown on, where the yard stands, which pile a worker heads for) is decided by whoever asks.

signal changed                             # timber or earth went up or down

const Ground = preload("res://missions/fortress/ground.gd")
var height: Callable                       # (x, z) → the ground's height there
var mat: Callable                          # (key, colour) → a shared material
var blk: Callable                          # (parent, size, position, material) → a box
var per_pine := 2                          # timber from one load of logs

var _timber := 0
var yard: Node3D                           # the timber yard: posts and a rope, logs stacked inside
var _yard_logs: Array[MeshInstance3D] = []   # the logs stacked in the yard, bottom first
var piles: Array = []                      # {pos, logs, reserved, node}: logs stacked at the foot of a cutting
var _earth := 0
var earth_reserved := 0                    # promised to packing teams already at work
var mounds: Array = []                     # {x, z, amt}
var mound_mm: MultiMesh
var mounds_dirty := false


func setup(height_at: Callable, material: Callable, box: Callable, timber_per_pine: int) -> void:
	height = height_at; mat = material; blk = box; per_pine = timber_per_pine


func _process(_dt: float) -> void:
	if mounds_dirty: mounds_dirty = false; _draw_mounds()


# ---------------------------------------------------------------- timber and the yard

func timber() -> int:
	return _timber


func set_timber(n: int) -> void:   # (a loaded game)
	_timber = n; _stack_logs(); changed.emit()


func take_timber(n: int) -> void:   # spent on a pavilion, doors, the kilns (the caller checked there's enough)
	_timber -= n; _stack_logs(); changed.emit()


func return_timber(n: int) -> void:   # an order called off: the timber it hadn't used comes back to the yard
	_timber += n; _stack_logs(); changed.emit()


func deliver(loads: int) -> void:   # logs carried into the yard: timber you can use, stacked where you can see it
	_timber += loads * per_pine; _stack_logs(); changed.emit()


func place_yard(at: Vector3) -> void:   # four posts and a rope
	yard = Node3D.new(); yard.position = at; yard.scale = Vector3.ONE * Ground.Q; add_child(yard)   # (laid out life-size, at the land's quarter)
	var wood: Material = mat.call("yard_post", Color(0.4, 0.27, 0.16)); var rope: Material = mat.call("rope", Color(0.85, 0.75, 0.5))
	for sx in [-1, 1]:
		for sz in [-1, 1]: blk.call(yard, Vector3(0.12, 1.2, 0.12), Vector3(sx * 3.2, 0.6, sz * 2.2), wood)
	for k in 2:
		blk.call(yard, Vector3(6.4, 0.04, 0.04), Vector3(0, 1.0, (k * 2 - 1) * 2.2), rope)
		blk.call(yard, Vector3(0.04, 0.04, 4.4), Vector3((k * 2 - 1) * 3.2, 1.0, 0), rope)


func yard_pos() -> Vector3:
	return yard.position


func logs_in_yard() -> int:
	return _yard_logs.size()


func _stack_logs() -> void:   # a log in the yard for every 2 timber, in rows of six, piled up; spent timber comes off the top
	if yard == null: return
	var want := mini(_timber / 2, 120)
	while _yard_logs.size() > want:
		_yard_logs.pop_back().queue_free()
	var logm: Material = mat.call("log", Color(0.55, 0.38, 0.22))
	while _yard_logs.size() < want:
		var k := _yard_logs.size(); var lg := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.16; cy.bottom_radius = 0.16; cy.height = 2.6; cy.radial_segments = 6
		lg.mesh = cy; lg.material_override = logm; lg.rotation.z = PI / 2
		var layer: int = (k / 6) % 5 + (k / 60) * 5
		lg.position = Vector3(-1.6 + ((k / 30) % 2) * 3.2, 0.16 + layer * 0.3, -1.6 + (k % 6) * 0.34 + (layer % 2) * 0.17)
		yard.add_child(lg); _yard_logs.append(lg)


# ---------------------------------------------------------------- log piles at the cuttings

func new_pile(at: Vector3) -> Dictionary:
	for p in piles:   # (a job right next to an old pile adds to it)
		if p.pos.distance_to(at) < 12.0: return p
	var node := Node3D.new(); node.position = at; node.scale = Vector3.ONE * Ground.Q; add_child(node)
	var p := {"pos": at, "logs": 0, "reserved": 0, "node": node}
	piles.append(p); return p


func nearest_pile(at: Vector3) -> Dictionary:
	var best: Dictionary = {}; var bd := INF
	for p in piles:
		var d: float = at.distance_to(p.pos)
		if d < bd: bd = d; best = p
	return best


func pile_to_fetch(at: Vector3) -> Dictionary:   # the nearest pile with logs nobody's come for yet
	var best: Dictionary = {}; var bd := INF
	for p in piles:
		if int(p.logs) - int(p.reserved) <= 0: continue
		var d: float = at.distance_to(p.pos)
		if d < bd: bd = d; best = p
	return best


func stack_on(p: Dictionary, loads: int) -> void:   # loads put down on a pile
	p.logs += loads; _show_pile(p)


func reserve_from(p: Dictionary, loads: int) -> void:   # a worker's on the way to take these
	p.reserved += loads


func take_from(p: Dictionary, loads: int) -> void:   # the reserved loads picked up
	p.logs -= loads; p.reserved -= loads; _show_pile(p)


func remove_pile(p: Dictionary) -> void:
	p.node.queue_free(); piles.erase(p)


func logs_on_piles() -> int:
	var n := 0
	for p in piles: n += int(p.logs)
	return n


func _show_pile(p: Dictionary) -> void:   # a log for each load, in a little stack
	var node: Node3D = p.node
	for c in node.get_children(): c.queue_free()
	var logm: Material = mat.call("log", Color(0.55, 0.38, 0.22))
	for k in mini(int(p.logs), 40):
		var lg := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.14; cy.bottom_radius = 0.14; cy.height = 2.2; cy.radial_segments = 6
		lg.mesh = cy; lg.material_override = logm; lg.rotation.z = PI / 2
		var layer := k / 5
		lg.position = Vector3(0, 0.14 + layer * 0.26, -0.6 + (k % 5) * 0.3 + (layer % 2) * 0.15); node.add_child(lg)


# ---------------------------------------------------------------- earth on its mounds

func earth() -> int:
	return _earth


func free_earth() -> int:   # not promised to a packing team
	return _earth - earth_reserved


func add_earth(at: Vector3, n: int) -> void:   # thrown up on the bank here: onto a mound already there, if close
	_earth += n; mounds_dirty = true; changed.emit()
	for m in mounds:
		if Vector2(m.x, m.z).distance_to(Vector2(at.x, at.z)) < 1.5: m.amt += n; return
	mounds.append({"x": at.x, "z": at.z, "amt": n})


func take_earth(at: Vector3, n: int) -> void:   # from the nearest mounds
	_earth -= n; mounds_dirty = true; changed.emit()
	while n > 0 and not mounds.is_empty():
		var best: Dictionary = mounds[0]; var bd := INF
		for m in mounds:
			var d := Vector2(m.x, m.z).distance_to(Vector2(at.x, at.z))
			if d < bd: bd = d; best = m
		var t := mini(n, int(best.amt)); best.amt -= t; n -= t
		if best.amt <= 0: mounds.erase(best)


func reserve_earth(n: int) -> void:
	earth_reserved += n


func release_earth(n: int) -> void:
	earth_reserved -= n


func mounds_in(centre: Vector2, half: float) -> Array:   # the mounds sitting in this square
	return mounds.filter(func(m): return absf(m.x - centre.x) < half + 0.01 and absf(m.z - centre.y) < half + 0.01)


func move_mound(m: Dictionary, to: Vector2) -> void:   # shovelled over to new ground
	m.x = to.x; m.z = to.y; mounds_dirty = true


func redraw_mounds() -> void:
	mounds_dirty = true


func _draw_mounds() -> void:   # low brown heaps, bigger the more earth in them
	if mound_mm == null:
		var sp := SphereMesh.new(); sp.radius = 1.0; sp.height = 1.0; sp.radial_segments = 8; sp.rings = 3; sp.is_hemisphere = true
		mound_mm = MultiMesh.new(); mound_mm.transform_format = MultiMesh.TRANSFORM_3D; mound_mm.mesh = sp
		var mi := MultiMeshInstance3D.new(); mi.multimesh = mound_mm; mi.material_override = mat.call("spoil", Color(0.45, 0.33, 0.2)); add_child(mi)
	mound_mm.instance_count = mounds.size()
	for k in mounds.size():
		var m: Dictionary = mounds[k]; var s := clampf(0.5 + float(m.amt) * 0.09, 0.5, 1.6)
		mound_mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3(s * 1.15, s * 0.7, s * 1.15)), Vector3(m.x, float(height.call(m.x, m.z)) - 0.05, m.z)))


# ---------------------------------------------------------------- saving (the same fields the save has always had)

func to_save(carried := 0) -> Dictionary:   # carried: logs on someone's back right now (they go back on the first pile, or into the timber)
	var ps: Array = []
	for p in piles: ps.append({"x": p.pos.x, "z": p.pos.z, "logs": int(p.logs)})
	if not ps.is_empty(): ps[0].logs += carried
	return {"timber": _timber + (carried * per_pine if ps.is_empty() else 0), "earth": _earth, "mounds": mounds, "piles": ps}


func from_save(sv: Dictionary) -> void:
	_timber = int(sv.get("timber", 0)); _earth = int(sv.get("earth", 0))
	for m in sv.get("mounds", []): mounds.append({"x": float(m.x), "z": float(m.z), "amt": int(m.amt)})
	mounds_dirty = true
	for pd in sv.get("piles", []):
		var p := new_pile(Vector3(pd.x, float(height.call(pd.x, pd.z)), pd.z)); p.logs += int(pd.logs); _show_pile(p)
	_stack_logs(); changed.emit()
