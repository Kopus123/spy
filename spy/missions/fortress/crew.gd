extends Node3D
## Crew: the workers (eight: site.json's crew) and their foreman at the camp east of the stream (faceless: a rag over the face, a wooden mask).
## It owns the workers: their figures and tools, walking, carrying logs from the piles to the yard, going home. What a free
## worker does next is the site's call (find_work); the jobs hand work out through these functions: a patch to clear or dig
## (send_to_patch), a place in a packing team (send_to_team, lift, in_place, release), or a load to carry from a pile to
## the work (carry).

signal changed                             # logs stacked or delivered: something to save

const CAMP := Vector2(0.62, 0.52)          # the work camp, as a fraction of the site (east of the stream)
const Ground = preload("res://missions/fortress/ground.gd")
const Stores = preload("res://missions/fortress/stores.gd")
const Notes = preload("res://missions/fortress/notes.gd")
var ground: Ground
var stores: Stores
var notes: Notes                            # (set once the screen is up)
var mat: Callable                          # (key, colour, roughness) → a material
var blk: Callable                          # (parent, size, at, material) → a box
var ball: Callable                         # (parent, radius, at, material) → a sphere
var find_work: Callable                    # (worker): the site gives a free worker something to do, or sends them home
var work_waiting: Callable                 # () → true if a job wants hands (the ones at home come back)
var road_speed: Callable                   # (where) → how much faster there (a built road), or 1
var S: Dictionary                          # site.json: how many, how fast, how long things take
var workers: Array = []                    # {node, state, t, home; on a patch: cells, job, on_done; in a team: team; hauling: logs, fetch, pile; carrying: from, to, picked, placed}
var foreman: Node3D
var camp_at := Vector3.ZERO
var burying := false                       # some killed in an attack are still finishing the load in hand
var beds: Array = []                       # [where, how many] for each shed standing: the crew sleeps at the nearest; room for more hands


func setup(land: Ground, store: Stores, lines: Dictionary, material: Callable, box: Callable, sphere: Callable) -> void:   # eight workers and their foreman at the camp; the timber yard beside it
	ground = land; stores = store; S = lines; mat = material; blk = box; ball = sphere
	var W := ground.W; var H := ground.H; var STEP := ground.STEP
	var camp := Vector3(W * STEP * CAMP.x, 0, H * STEP * CAMP.y)
	var spot := camp + Vector3(16, 0, 4); var best := spot; var bd := INF   # the nearest firm, flat ground east of the camp (not the mud by the stream)
	for r in range(int(spot.z / STEP) - 12, int(spot.z / STEP) + 12):
		for c in range(int(spot.x / STEP) - 12, int(spot.x / STEP) + 12):
			var ok := true
			for dr in range(-3, 4):
				for dc in range(-4, 5):
					if r + dr < 0 or c + dc < 0 or r + dr >= H or c + dc >= W or ground.D.ground[r + dr][c + dc] != "f": ok = false
			var p := Vector3(c * STEP, 0, r * STEP)
			if ok and p.distance_to(spot) < bd: bd = p.distance_to(spot); best = p
	stores.place_yard(Vector3(best.x, ground.height_at(best.x, best.z), best.z))   # four posts and a rope: the timber yard
	foreman = _person(Color(0.4, 0.33, 0.24), "wood"); foreman.position = camp + Vector3(-2, 0, -2); foreman.position.y = ground.height_at(foreman.position.x, foreman.position.z); add_child(foreman)
	camp_at = camp
	hire(int(S.crew))


func hire(n: int) -> void:   # new workers at the camp (the start, or hired to replace the dead)
	for j in n:
		var k := workers.size()
		var p := _person(Color(0.8, 0.76, 0.66), "rag"); var at := camp_at + Vector3((k % 4) * 1.4, 0, (k / 4) * 1.4)
		p.position = Vector3(at.x, ground.height_at(at.x, at.z), at.z); add_child(p)
		workers.append({"node": p, "state": "idle", "cells": [], "t": 0.0, "home": p.position})
	if n > 0: changed.emit()


func lose(n: int) -> void:   # killed in an attack: the ones at the camp at once; one at work finishes the load in hand first (so no job is left holding them)
	var order := workers.filter(func(w): return w.state in ["idle", "home"]) + workers.filter(func(w): return not w.state in ["idle", "home"])
	for w in order.slice(0, mini(n, order.size())): w.doomed = true
	_bury(); changed.emit()


func _bury() -> void:
	for w in workers.duplicate():
		if w.get("doomed", false) and w.state in ["idle", "home", "pick", "hurt_go", "hurt"]: (w.node as Node3D).queue_free(); workers.erase(w)
	burying = workers.any(func(w): return w.get("doomed", false))


func missing() -> int:   # workers short of a full crew: the dead not yet replaced, and room in the sheds
	return maxi(0, room() - workers.filter(func(w): return not w.get("doomed", false)).size())


func room() -> int:   # the camp's tents (site.json's crew), and the beds in the sheds
	var n := int(S.crew)
	for b in beds: n += int(b[1])
	return n


func unsheltered() -> int:   # the ones with no bed in a shed (in the camp's tents: cold in winter, wet in the rain)
	var n := 0
	for b in beds: n += int(b[1])
	return maxi(0, workers.filter(func(w): return not w.get("doomed", false)).size() - n)


func _bed(w: Dictionary) -> Vector3:   # where they go to rest: the nearest shed, or the camp
	var best: Vector3 = w.home; var bd := INF; var at: Vector3 = (w.node as Node3D).position
	for b in beds:
		var d: float = at.distance_to(b[0])
		if d < bd: bd = d; best = b[0]
	return best


func to_save() -> Dictionary:
	var alive := workers.filter(func(w): return not w.get("doomed", false))
	return {"crew": alive.size(), "hurt": alive.filter(func(w): return int(w.get("hurt", 0)) > 0).map(func(w): return int(w.hurt))}


func from_save(sv: Dictionary) -> void:   # (a crew made smaller by an attack stays smaller)
	var n := int(sv.get("crew", workers.size()))
	while workers.size() > n: var w: Dictionary = workers.pop_back(); (w.node as Node3D).queue_free()
	if workers.size() < n: hire(n - workers.size())   # (hired past eight, with sheds to sleep in)
	var hurt: Array = sv.get("hurt", [])
	for k in mini(hurt.size(), workers.size()): workers[k].hurt = int(hurt[k]); workers[k].state = "hurt"   # (laid up at the camp, where they start)


func _person(robe: Color, mask: String) -> Node3D:   # a worker (a rag over the face) or the foreman (a carved wooden mask): no faces
	var p := Node3D.new(); p.scale = Vector3.ONE * Ground.Q   # (drawn life-size, shrunk to the land's quarter)
	var b := MeshInstance3D.new(); var cap := CapsuleMesh.new(); cap.radius = 0.36; cap.height = 1.45; cap.radial_segments = 12; cap.rings = 2; b.mesh = cap; b.material_override = mat.call("r%s" % robe.to_html(), robe); b.position = Vector3(0, 0.72, 0); p.add_child(b)
	ball.call(p, 0.23, Vector3(0, 1.66, 0), mat.call("skin", Color(0.86, 0.68, 0.52)))
	var band := MeshInstance3D.new(); var bm := BoxMesh.new(); bm.size = Vector3(0.5, 0.08, 0.5); band.mesh = bm; band.material_override = mat.call("band", Color(0.86, 0.82, 0.72)); band.position = Vector3(0, 1.86, 0); p.add_child(band)
	var face := MeshInstance3D.new(); var fm := BoxMesh.new(); fm.size = Vector3(0.48, 0.5, 0.05); face.mesh = fm; face.position = Vector3(0, 1.62, 0.24); p.add_child(face)
	face.material_override = mat.call("rag", Color(0.74, 0.68, 0.56)) if mask == "rag" else mat.call("mask_wood", Color(0.55, 0.37, 0.2))
	if mask != "rag": return p
	var hand := Node3D.new(); hand.position = Vector3(0.36, 1.05, 0.12); hand.name = "tool"; p.add_child(hand)   # swings from the shoulder
	var wood: Material = mat.call("handle", Color(0.5, 0.36, 0.2)); var iron: Material = mat.call("iron", Color(0.3, 0.3, 0.32), 0.5)
	var axe := Node3D.new(); axe.name = "axe"; hand.add_child(axe)   # 도끼: a long handle, an iron head
	(blk.call(axe, Vector3(0.06, 0.95, 0.06), Vector3(0, 0.1, 0.2), wood) as Node3D).rotation.x = 1.0
	blk.call(axe, Vector3(0.05, 0.16, 0.24), Vector3(0, 0.38, 0.58), iron)
	var spade := Node3D.new(); spade.name = "spade"; spade.visible = false; hand.add_child(spade)   # 삽: a handle and a flat iron blade
	(blk.call(spade, Vector3(0.06, 1.0, 0.06), Vector3(0, -0.1, 0.25), wood) as Node3D).rotation.x = 0.7
	(blk.call(spade, Vector3(0.24, 0.3, 0.03), Vector3(0, -0.45, 0.55), iron) as Node3D).rotation.x = 0.7
	var jige := Node3D.new(); jige.name = "jige"; jige.visible = false; jige.position = Vector3(0, 0.95, -0.36); p.add_child(jige)   # 지게: the A-frame carrier on the back
	for sx in [-1, 1]: (blk.call(jige, Vector3(0.06, 1.4, 0.06), Vector3(sx * 0.2, 0, 0), wood) as Node3D).rotation.z = -sx * 0.1
	for y in [-0.3, 0.2]: blk.call(jige, Vector3(0.42, 0.05, 0.05), Vector3(0, y, 0), wood)
	var logm: Material = mat.call("log", Color(0.52, 0.36, 0.22))
	for k in 3:
		var lg := MeshInstance3D.new(); var cy := CylinderMesh.new(); cy.top_radius = 0.1; cy.bottom_radius = 0.1; cy.height = 1.4; cy.radial_segments = 6; lg.mesh = cy
		lg.material_override = logm; lg.rotation.z = PI / 2; lg.position = Vector3(0, 0.05 + k * 0.17, -0.14 - (k % 2) * 0.1); jige.add_child(lg)
	return p


# ---------------------------------------------------------------- what the jobs ask of it

func size() -> int:
	return workers.size()


func working() -> int:   # on the job (not idle at the camp, gone home or laid up): they're the ones eating the site's rice
	return workers.filter(func(w): return not w.state in ["idle", "home", "hurt_go", "hurt"]).size()


func able() -> int:   # the ones who can work: not killed, not hurt (a team of four is made from these)
	return workers.filter(func(w): return not w.get("doomed", false) and int(w.get("hurt", 0)) <= 0).size()


func hurt(w: Dictionary, days: int) -> void:   # off work for days; one at work finishes the load in hand first (so no job is left holding them), then goes to the camp
	w.hurt = maxi(int(w.get("hurt", 0)), days)
	if w.state in ["idle", "home"]: w.state = "hurt_go"; _hands(w, false)   # (at the camp already, or on the way)
	changed.emit()


func heal(days: int) -> void:   # days went by: the hurt get better; the ones well again come back to work
	var back := false
	for w in workers:
		if int(w.get("hurt", 0)) <= 0: continue
		w.hurt = int(w.hurt) - days
		if int(w.hurt) > 0: continue
		w.erase("hurt"); back = true
		if w.state in ["hurt_go", "hurt"]: w.state = "pick"; _hands(w, true)
	if back: changed.emit()


func retire(w: Dictionary) -> void:   # hurt too badly to work again: he goes home for good once the load in hand is down (hired back like the dead)
	w.doomed = true; burying = true; changed.emit()


func laid_up() -> int:
	return workers.filter(func(w): return int(w.get("hurt", 0)) > 0).size()


func wake() -> void:   # new work: the idle and the ones walking home come and look
	for w in workers:
		if w.state in ["idle", "home"]: w.state = "pick"


func go_home(w: Dictionary) -> void:
	w.state = "home"


func send_to_patch(w: Dictionary, cells: Array, job: String, on_done: Callable) -> void:   # clear or dig these cells; on_done(cells) → the logs they got
	w.cells = cells; w.job = job; w.on_done = on_done; w.state = "go"


func send_to_team(w: Dictionary, team: Dictionary) -> void:   # to their place round the 달구 (team: {center, members})
	w.team = team; w.state = "team_go"; _hands(w, false)


func in_place(w: Dictionary) -> bool:   # at their place round the 달구
	return w.state == "team"


func lift(w: Dictionary, up: float) -> void:   # (on their toes with the 달구)
	var n: Node3D = w.node; n.position.y = ground.height_at(n.position.x, n.position.z) + up


func carry(w: Dictionary, from: Vector3, to: Vector3, picked: Callable, placed: Callable) -> void:   # a load on the 지게 from the pile at from to the work at to: picked() at the pile, placed() once it's set in
	w.from = from; w.to = to; w.picked = picked; w.placed = placed; w.state = "c_fetch"; _hands(w, false)


func release(w: Dictionary) -> void:   # done with them: back to looking for work, tool in hand
	w.erase("team"); _hands(w, true); w.state = "pick"


func walk(w: Dictionary, goal: Vector3, dt: float) -> bool:   # a step towards goal; true once there
	var n: Node3D = w.node
	var to := goal - n.position; to.y = 0
	if to.length() < 0.5: return true
	n.position += to.normalized() * minf(to.length(), float(S.walk_speed) * (float(road_speed.call(n.position)) if road_speed.is_valid() else 1.0) * dt); n.rotation.y = atan2(to.x, to.z)
	n.position.y = ground.height_at(n.position.x, n.position.z) + absf(sin(Time.get_ticks_msec() * 0.012 + n.get_instance_id())) * 0.015
	return false


func logs_carried() -> int:   # logs on someone's back right now
	var n := 0
	for w in workers: n += int(w.get("logs", 0))
	return n


func hauling() -> int:   # on their way to a pile or carrying logs to the yard
	return workers.filter(func(w): return w.state in ["fetch", "haul"]).size()


func fetch_logs(w: Dictionary) -> bool:   # a pile waiting to go to the yard: load up from it
	var p := stores.pile_to_fetch((w.node as Node3D).position)
	if p.is_empty(): return false
	var take := mini(int(S.logs_per_trip), int(p.logs) - int(p.reserved)); stores.reserve_from(p, take); w.fetch = take; w.pile = p; w.state = "fetch"
	return true


func _hands(w: Dictionary, show: bool) -> void:   # (round the 달구 they hold its ropes, not a tool)
	var tl: Node3D = w.node.get_node("tool"); tl.visible = show


# ---------------------------------------------------------------- each worker, each frame

func tick(dt: float) -> void:   # (the site calls it each frame, so the tester's fast-forward runs it too)
	for w in workers: _work(w, dt)
	if burying: _bury()


func _work(w: Dictionary, dt: float) -> void:   # the job at hand; logs go on the pile at the foot of the work, and to the yard once the cutting's done
	var n: Node3D = w.node
	match w.state:
		"pick":
			if int(w.get("hurt", 0)) > 0: w.state = "hurt_go"; _hands(w, false)
			elif not w.get("doomed", false): find_work.call(w)
		"hurt_go":   # hurt: back to the camp (or the nearest shed), to be looked after
			if walk(w, _bed(w), dt): w.state = "hurt"
		"hurt": pass
		"go":
			var STEP := ground.STEP; var c: int = w.cells[0]
			if walk(w, Vector3((c % ground.W) * STEP + STEP / 2, 0, (c / ground.W) * STEP + STEP / 2), dt):
				var cut_job: bool = w.job == "cut"
				w.state = "work"; w.t = float(S.cut_time) if cut_job else float(S.dig_time)
				n.get_node("tool/axe").visible = cut_job; n.get_node("tool/spade").visible = not cut_job
		"work":
			w.t -= dt
			var tl: Node3D = n.get_node("tool"); tl.rotation.x = sin(w.t * 14.0) * 0.8   # chopping / digging
			if w.t <= 0:
				tl.rotation.x = 0
				var logs: int = w.on_done.call(w.cells)
				w.cells = []; w.state = "pick"
				if logs > 0:   # the trunks go on the 지게, a short walk down to this job's pile
					w.logs = logs; n.get_node("jige").visible = true; w.pile = stores.nearest_pile(n.position); w.state = "stack"
		"stack":
			var p: Dictionary = w.pile
			if walk(w, p.pos + Vector3(randf_range(-0.3, 0.3), 0, 0.5), dt):
				stores.stack_on(p, int(w.logs)); w.logs = 0; n.get_node("jige").visible = false; changed.emit(); w.state = "pick"
		"fetch":   # to a pile, load up
			var p: Dictionary = w.pile
			if walk(w, p.pos + Vector3(randf_range(-0.3, 0.3), 0, 0.5), dt):
				stores.take_from(p, int(w.fetch)); w.logs = w.fetch; w.fetch = 0; n.get_node("jige").visible = true; w.state = "haul"
		"haul":   # loaded: to the yard
			if walk(w, stores.yard_pos() + Vector3(randf_range(-0.5, 0.5), 0, 0.8), dt):
				stores.deliver(int(w.logs)); changed.emit(); w.logs = 0; n.get_node("jige").visible = false; w.state = "pick"
				drop_empty_piles()
				if stores.piles.is_empty() and logs_carried() == 0: notes.announce("✓ All the logs are in the yard: timber %d." % stores.timber())
		"team_go":   # to their place round the 달구
			var t: Dictionary = w.team
			var k: int = t.members.find(w)
			var spot: Vector3 = t.center + Vector3(cos(k * TAU / 4) * 0.35, 0, sin(k * TAU / 4) * 0.35)
			if walk(w, spot, dt): w.state = "team"; n.look_at(Vector3(t.center.x, n.position.y, t.center.z), Vector3.UP); n.rotate_y(PI)
		"team": pass   # (the team does the work together: Groundworks runs it)
		"c_fetch":   # to the pile, load up
			if walk(w, w.from + Vector3(randf_range(-0.3, 0.3), 0, 0.45), dt):
				w.picked.call(); n.get_node("jige").visible = true; w.state = "c_carry"
		"c_carry":
			if walk(w, w.to, dt): w.state = "c_place"; w.t = float(S.place_time)
		"c_place":   # setting it in
			w.t -= dt; n.position.y = ground.height_at(n.position.x, n.position.z) + absf(sin(w.t * 9.0)) * 0.025
			if w.t <= 0:
				n.get_node("jige").visible = false
				w.placed.call(); release(w)
		"home":
			if work_waiting.call() or not stores.pile_to_fetch(n.position).is_empty():
				w.state = "pick"; return
			if walk(w, _bed(w), dt): w.state = "idle"   # (the nearest shed, if one stands: less walking than back to the camp)


func drop_empty_piles() -> void:
	for p in stores.piles.duplicate():
		if int(p.logs) <= 0 and int(p.reserved) <= 0 and not workers.any(func(w): return w.get("pile", {}) == p and w.state in ["stack", "fetch"]):
			stores.remove_pile(p)
