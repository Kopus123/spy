extends RefCounted
## One attack, fought out (the user's design: you watch it, from above; what you built decides it). A plain simulation, a
## step at a time, so watching it and skipping it give the same result: the view (battle_view.gd) draws its state; War
## (war.gd) builds the field from the plan and what's standing, and applies the result.
##
## How the fight goes, the way a siege of the 1790s went:
## - the enemy comes from one side, in bands; each band scouts the side and goes for the cheapest ways in: a gap where no
##   wall stands (or a stretch only part built), a gate (a ram breaks it; the big gates' urn walls slow it), or a stretch
##   of wall (ladders: slow; they're shot from the walls and towers while they climb, and pushed off at the top);
## - the King's soldiers (a fixed number from the state; they bring their own bows and guns): two in three stand on the
##   walls, gates and towers facing the attack, and close up along the wall to where the enemy actually comes; the rest
##   are held back in the town, and go for any enemy that gets inside. With no wall there, they all form up in front of
##   the town. From a tower they shoot further and catch the enemy at the foot of the wall from the side;
## - the big army brings cannon: they batter the wall where it means to break in, until it gives;
## - raiders tear down what's still being built, and burn the market's stalls if they reach them;
## - in a small attack the capital's field army marches out to meet them (it's usually enough to drive raiders off);
## - an enemy inside the walls runs for the town; once a few are there, people die. Badly hurt, a band falls back.
## Each figure stands for about ten men.

const DT := 0.2                             # seconds a step
const LIMIT := 150.0                        # the longest a fight lasts (seconds); then the enemy gives up
const SPEED := 3.2                          # walking (game metres a second)
const RANGE := 34.0                         # a bow or a musket from the wall
const TOWER_RANGE := 48.0
const RELOAD := 2.2
const HIT := 0.22                           # a shot that hits (from a tower, at the wall's foot, more)
const CLIMB_S := 14.0                         # seconds up a ladder
const RAM_S := 30.0                           # seconds to break a gate (×2 behind an urn wall)
const CANNON_RANGE := 70.0
const CANNON_RELOAD := 6.0
const BREACH := 0.6                         # harm at which a wall gives way and can be walked through
const TOWN_R := 14.0                        # the town: within this of its centre
const BROKE := 5                            # enemies in the town at once: the town is broken into
const RESERVE := 0.25                      # of the soldiers held back in the town
enum {MARCH, CLIMB, RAM, WAIT, BATTER, INSIDE, TOWN, FLEE, GONE}   # what an enemy is doing
const FALL_BACK := {"army": 0.5, "bandit": 0.35}   # losses at which a band falls back


class Band:
	var kind := ""
	var n := 0
	var lost := 0
	var fled := false
	var side := Vector2.ZERO
	var home := Vector2.ZERO                # where it falls back to


class Unit:                                 # a figure: an enemy (kind army, bandit, ram, cannon) or one of the King's soldiers (kind soldier)
	var pos := Vector2.ZERO
	var hp := 1.0
	var kind := ""
	var state := MARCH                      # an enemy: MARCH, CLIMB, RAM, WAIT, BATTER, INSIDE, TOWN, FLEE, GONE
	var goal := Vector2.ZERO
	var entry := {}                         # the way in it's going for: {kind (gap, gate, wall, open), at, out, in, seg | gate}
	var band: Band
	var t := 0.0                            # (a soldier on the wall: how long with nobody in range)
	var cd := 0.0                           # till it can shoot again
	var post := ""                          # a soldier: wall, tower, gate, field (the field army walks)
	var walks := false
	var entered := false
	var look := 0.0                         # till it looks round for a new target to walk to (not every step)
	var to := Vector2.INF                   # where it's walking (a soldier closing up along the wall)


var segs: Array = []                        # {id, a, b, height (0..1 of the wall that stands), unfinished, harm}
var gates: Array = []                       # {id, pos, big, harm, broken}
var towers: Array = []                      # {id, pos}
var market := {}                            # {id, pos, harm} or {}
var town := Vector2.ZERO
var inside: Callable                        # (point) → inside the ring of walls
var ring := false
var enemies: Array = []                     # [Unit]
var friends: Array = []                     # [Unit]
var bands: Array = []                       # [Band]
var shots: Array = []                       # {a, b, t, big}: arrows and shot in the air (for the view)
var t := 0.0
var over := false
var civilians_dead := 0
var in_town := 0                            # enemies in the town now
var broke_in := false
var got_in := 0                             # enemies that got inside the walls (they're who catch the workers)
var ways_in := {}                           # where they got in: key → {at, how (no_wall, breach, ladders, no_gate, rammed, around), n}
var people := 0                             # how many live in the town
var rng := RandomNumberGenerator.new()
var _foes: Array = []                       # (this step: the enemies still fighting, the soldiers still standing, the enemies inside, the gates a ram is at)
var _ours: Array = []
var _in: Array = []
var _rammed := {}
var _gf := {}                               # (this step: enemies, then soldiers, by grid cell: a shot looks only at the cells in its range)
var _go := {}
const CELL := 16.0


func setup(field: Dictionary, attack: Dictionary, seed: int) -> void:   # field: from War (what stands); attack: {bands: [{kind, n, rams, cannons, side}], soldiers, field_army, people}
	rng.seed = seed
	segs = field.segs; gates = field.gates; towers = field.towers; market = field.get("market", {}); town = field.town; inside = field.inside; ring = field.ring
	people = int(attack.get("people", 0))
	for s in segs: s["harm"] = float(s.get("harm", 0.0))
	for g in gates: g["harm"] = float(g.get("harm", 0.0)); g["broken"] = g.get("open", false)   # (a gate not built yet: a way straight through)
	for b in attack.bands: _band(b)
	var dir: Vector2 = attack.bands[0].side
	_post(int(attack.soldiers), dir)
	for k in int(attack.get("field_army", 0)):   # the capital's field army: out from the town towards the attack
		var f := _soldier(town + Vector2(rng.randf_range(-8, 8), rng.randf_range(-8, 8)), "field"); f.hp = 2.0; f.walks = true; f.goal = town + dir * 30.0


func _soldier(at: Vector2, post: String) -> Unit:
	var f := Unit.new(); f.pos = at; f.kind = "soldier"; f.post = post; f.cd = rng.randf() * RELOAD; friends.append(f); return f


func _enemy_at(at: Vector2, band: Band, kind: String, e: Dictionary, goal: Vector2, hp := 1.0) -> void:
	var u := Unit.new(); u.pos = at; u.band = band; u.kind = kind; u.state = MARCH; u.entry = e; u.goal = goal; u.hp = hp; u.cd = rng.randf() * RELOAD; enemies.append(u)


func _band(b: Dictionary) -> void:   # a band: spread out beyond the walls on its side, and its ways in
	var dir: Vector2 = b.side; var start := town + dir * (_reach(dir) + 70.0)
	var band := Band.new(); band.kind = b.kind; band.n = int(b.n); band.side = dir; band.home = start + dir * 20.0; bands.append(band)
	var entries := _entries(dir, start)
	var across := Vector2(-dir.y, dir.x)
	var pour: bool = entries[0].kind == "gap" or entries[0].kind == "open" or (entries[0].kind == "gate" and entries[0].gate.broken)
	for k in int(b.n):   # a way straight in: most pour through it (a few try elsewhere); otherwise spread over the best few
		var e: Dictionary = entries[0] if pour and rng.randf() < 0.75 else entries[k % entries.size()]
		_enemy_at(start + across * rng.randf_range(-40, 40) + dir * rng.randf_range(0, 20), band, b.kind, e, e.out)
	for k in int(b.get("rams", 0)):   # a ram goes for a gate on this side, if there is one standing
		var g := _nearest_gate(dir)
		if g.is_empty(): break
		var e := {"kind": "gate", "gate": g, "at": g.pos, "out": g.pos + dir * 4.0, "in": g.pos - dir * 4.0}
		_enemy_at(start + across * rng.randf_range(-10, 10), band, "ram", e, e.out, 4.0)
	var wall_e: Array = entries.filter(func(x): return x.kind == "wall")
	for k in int(b.get("cannons", 0)):   # cannon: they stop in range of the stretch the band means to break, and batter it
		if wall_e.is_empty(): break
		var e2: Dictionary = wall_e[k % wall_e.size()]
		_enemy_at(start + across * rng.randf_range(-20, 20), band, "cannon", e2, (e2.at as Vector2) + dir * (CANNON_RANGE - 10.0), 3.0)


func _reach(dir: Vector2) -> float:   # how far the walls (or the town) go out on that side
	var r := TOWN_R * 2
	for s in segs:
		for p in [s.a, s.b]: r = maxf(r, ((p as Vector2) - town).dot(dir))
	return r


func _entries(dir: Vector2, start: Vector2) -> Array:   # the ways in on this side, best first: {kind (gap, gate, wall, open), at, out, in, seg | gate}
	var out: Array = []
	for s in segs:
		var mid: Vector2 = ((s.a as Vector2) + (s.b as Vector2)) / 2
		if (mid - town).dot(dir) <= 0: continue   # (the far side)
		var n := _outward(s)
		out.append({"kind": "gap" if _passable(s) else "wall", "seg": s, "at": mid, "out": mid + n * 3.0, "in": mid - n * 3.0})
	for g in gates:
		if ((g.pos as Vector2) - town).dot(dir) <= 0: continue
		out.append({"kind": "gate", "gate": g, "at": g.pos, "out": g.pos + dir * 4.0, "in": g.pos - dir * 4.0})
	if not ring or out.is_empty(): out.append({"kind": "open", "at": town, "out": town, "in": town})   # (the walls don't close: they can walk round)
	var cost := func(e: Dictionary) -> float:   # how a commander would weigh it: the walk, the work to get in, the towers over it
		var c: float = start.distance_to(e.out) + (e.out as Vector2).distance_to(town)
		match String(e.kind):
			"wall": c += 160.0
			"gate": c += 0.0 if e.gate.broken else 110.0 * (2.0 if e.gate.big else 1.0)
		for tw in towers:
			if (tw.pos as Vector2).distance_to(e.at) < TOWER_RANGE: c += 40.0
		return c
	out.sort_custom(func(x, y): return cost.call(x) < cost.call(y))
	return out.slice(0, mini(3, out.size()))


func _outward(s: Dictionary) -> Vector2:   # the side of the stretch away from the town
	var d: Vector2 = ((s.b as Vector2) - (s.a as Vector2)).normalized(); var n := Vector2(-d.y, d.x)
	var mid: Vector2 = ((s.a as Vector2) + (s.b as Vector2)) / 2
	return n if (mid - town).dot(n) > 0 else -n


func _passable(s: Dictionary) -> bool:   # nothing to climb: never built, low, or breached
	return float(s.height) < 0.5 or float(s.harm) >= BREACH


func _nearest_gate(dir: Vector2) -> Dictionary:
	var best := {}; var bd := -INF
	for g in gates:
		var d: float = ((g.pos as Vector2) - town).normalized().dot(dir)
		if d > 0.3 and d > bd and not g.broken: bd = d; best = g
	return best


func _post(n: int, dir: Vector2) -> void:   # the soldiers to their posts, facing the attack: towers, gates, and along the walls
	var spots: Array = []
	for tw in towers:
		if ((tw.pos as Vector2) - town).dot(dir) > 0: spots.append([tw.pos, "tower"])
	for g in gates:
		if ((g.pos as Vector2) - town).dot(dir) > 0 and not g.broken: spots.append([g.pos, "gate"])
	for s in segs:
		if _passable(s) or (((s.a as Vector2) + (s.b as Vector2)) / 2 - town).dot(dir) <= 0: continue
		var L: float = (s.a as Vector2).distance_to(s.b); var cnt := maxi(1, int(L / 10.0))
		for k in cnt: spots.append([(s.a as Vector2).lerp(s.b, (k + 0.5) / cnt) - _outward(s) * 0.8, "wall"])
	if spots.is_empty():   # no wall on that side: in front of the town
		for k in n: _soldier(town + dir * 18.0 + Vector2(-dir.y, dir.x) * rng.randf_range(-16, 16), "field")
		return
	var held_back := roundi(n * RESERVE)
	for k in held_back: var f := _soldier(town + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6)), "reserve"); f.walks = true; f.goal = town
	n -= held_back
	for k in n:
		var sp: Array = spots[k % spots.size()]
		_soldier((sp[0] as Vector2) + Vector2(rng.randf_range(-1.5, 1.5), rng.randf_range(-1.5, 1.5)), sp[1])


# ---------------------------------------------------------------- a step

func step() -> void:
	if over: return
	t += DT
	var still: Array = []
	for s in shots:
		s.t -= DT
		if s.t > 0: still.append(s)
	shots = still
	_foes.clear(); _ours.clear(); _in.clear(); _rammed.clear()
	for e: Unit in enemies:
		if e.hp <= 0 or e.state == GONE: continue
		_foes.append(e)
		if e.state == INSIDE or e.state == TOWN: _in.append(e)
		if e.kind == "ram": _rammed[e.entry.gate.id] = true
	for f: Unit in friends:
		if f.hp > 0: _ours.append(f)
	_gf = _grid(_foes); _go = _grid(_ours)
	for e: Unit in _foes: _enemy(e)
	for f: Unit in _ours: _friend(f)
	for b: Band in bands:   # a band badly hurt falls back
		if not b.fled and b.lost >= b.n * float(FALL_BACK[b.kind]): b.fled = true
	in_town = 0
	for e: Unit in _foes:
		if e.hp > 0 and e.state == TOWN: in_town += 1
	if in_town >= BROKE: broke_in = true
	if in_town > 0 and people > civilians_dead and rng.randf() < in_town * DT * 0.6: civilians_dead += 1
	if market.size() > 0 and in_town > 0: market.harm = minf(1.0, float(market.harm) + DT * 0.01 * in_town)
	if _foes.is_empty() or t >= LIMIT or (_ours.is_empty() and broke_in): over = true


func _enemy(e: Unit) -> void:
	if e.band.fled:   # falling back the way they came
		e.state = FLEE
		if _walk(e, e.band.home): e.state = GONE
		return
	match e.state:
		MARCH:
			if _walk(e, e.goal):
				if e.kind == "cannon": e.state = BATTER; e.cd = CANNON_RELOAD; return
				var en: Dictionary = e.entry
				match String(en.kind):
					"wall": e.state = INSIDE if _passable(en.seg) else CLIMB
					"gate": e.state = INSIDE if en.gate.broken else (RAM if e.kind == "ram" else WAIT)
					_: e.state = INSIDE
				e.t = 0.0
				if e.state == INSIDE: e.goal = en.in
		CLIMB:   # up the ladder; once a breach opens, through it instead
			var s: Dictionary = e.entry.seg
			s.harm = minf(1.0, float(s.harm) + DT * (0.004 if s.unfinished else 0.0004))
			e.t += DT
			if e.t >= CLIMB_S or _passable(s): e.state = INSIDE; e.goal = e.entry.in
		RAM:
			var g: Dictionary = e.entry.gate
			g.harm = minf(1.0, float(g.harm) + DT / (RAM_S * (2.0 if g.big else 1.0)))
			if g.harm >= 1.0: g.broken = true; e.state = INSIDE; e.goal = e.entry.in
		WAIT:   # at a gate, for the ram; with no ram left, ladders to the wall beside it
			if e.entry.gate.broken: e.state = INSIDE; e.goal = e.entry.in
			elif not _rammed.has(e.entry.gate.id): e.entry = _climb_near(e.entry.gate); e.state = MARCH; e.goal = e.entry.out
		BATTER:
			e.cd -= DT
			if e.cd <= 0:
				e.cd = CANNON_RELOAD; shots.append({"a": e.pos, "b": e.entry.at, "t": 0.5, "big": true})
				if rng.randf() < 0.7: e.entry.seg.harm = minf(1.0, float(e.entry.seg.harm) + 0.05)
			return
		INSIDE:
			if _walk(e, e.goal):
				if e.pos.distance_to(town) < TOWN_R: e.state = TOWN
				else: e.goal = town + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6))
		TOWN:
			e.pos += Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * SPEED * DT
	if not e.entered and (e.state == INSIDE or e.state == TOWN): e.entered = true; got_in += 1; _came_in(e.entry)
	if e.kind == "army" or e.kind == "bandit": _fight(e, _ours, false)


func _came_in(en: Dictionary) -> void:   # one more through this way in (for the map after a fight: the user wants to see where they got in)
	var how := "around"
	match String(en.kind):
		"gap": how = "breach" if float(en.seg.harm) >= BREACH else "no_wall"
		"wall": how = "breach" if float(en.seg.harm) >= BREACH else "ladders"
		"gate": how = "no_gate" if en.gate.get("open", false) else "rammed"
	var key := "%s %d %d" % [how, roundi(en.at.x), roundi(en.at.y)]
	if not ways_in.has(key): ways_in[key] = {"at": en.at, "how": how, "n": 0}
	ways_in[key].n += 1


func _climb_near(g: Dictionary) -> Dictionary:   # the stretch beside a gate, to put ladders to
	var best := {}; var bd := INF
	for s in segs:
		var d: float = (((s.a as Vector2) + (s.b as Vector2)) / 2).distance_to(g.pos)
		if d < bd: bd = d; best = s
	if best.is_empty(): return {"kind": "open", "at": town, "out": town, "in": town}
	var mid: Vector2 = ((best.a as Vector2) + (best.b as Vector2)) / 2
	return {"kind": "gap" if _passable(best) else "wall", "seg": best, "at": mid, "out": mid + _outward(best) * 3.0, "in": mid - _outward(best) * 3.0}


func _friend(f: Unit) -> void:
	f.look -= DT
	if f.post == "field" or f.post == "reserve":   # the field army: at the nearest enemy; the reserve: at whoever gets inside; else back to their place
		if f.look <= 0: f.look = 0.5; var tgt := _nearest(f.pos, _foes if f.post == "field" else _in, 300.0); f.to = tgt.pos if tgt != null else f.goal
		_walk(f, f.to)
	elif not _in.is_empty() and f.look <= 0:   # come down off the wall when they're inside below
		f.look = 0.5; var near_in := _nearest(f.pos, _in, 25.0)
		if near_in != null: f.to = near_in.pos
	elif f.t > 4.0 and f.to == Vector2.INF:   # nobody in range a while: along the wall to where they're coming
		var tgt := _nearest(f.pos, _foes, 400.0)
		if tgt != null and tgt.entry.has("at"): f.to = tgt.entry.at - ((tgt.entry.out as Vector2) - tgt.entry.at).normalized() * 1.5 + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3))
		else: f.t = 0.0
	if f.post != "field" and f.post != "reserve" and f.to != Vector2.INF and _walk(f, f.to): f.to = Vector2.INF; f.t = 0.0
	_fight(f, _foes, true)


func _fight(u: Unit, foes: Array, friendly: bool) -> void:   # shoot the nearest in range; hand to hand when close
	u.cd -= DT
	if u.cd > 0: return
	var on_tower := friendly and u.post == "tower"
	var tgt := _nearest_in(u.pos, _gf if friendly else _go, TOWER_RANGE if on_tower else RANGE)
	if tgt == null: u.cd = 0.5; u.t += 0.5; return   # (nobody in range: look again in a moment, not every step)
	u.t = 0.0
	u.cd = RELOAD * rng.randf_range(0.8, 1.2)
	var d := u.pos.distance_to(tgt.pos)
	var p := HIT
	if d < 2.5: p = 0.5   # (hand to hand)
	elif friendly:
		if on_tower: p += 0.12
		if tgt.state == CLIMB and d < 8.0: p = 0.55   # (at the top of the ladder: pushed off, or cut down)
		elif tgt.state == CLIMB or tgt.state == RAM or tgt.state == WAIT: p += 0.12   # (at the foot of the wall: caught from the walls and the towers)
	else:
		if u.state == CLIMB: p *= 0.3
		if tgt.post in ["wall", "tower", "gate"]: p *= 0.35   # (behind the parapet)
	if d >= 2.5: shots.append({"a": u.pos, "b": tgt.pos, "t": 0.3, "big": false})
	if rng.randf() < p:
		tgt.hp -= 1.0
		if tgt.hp <= 0 and tgt.band != null: tgt.band.lost += 1


func _grid(list: Array) -> Dictionary:
	var g := {}
	for u: Unit in list:
		var c := Vector2i(floori(u.pos.x / CELL), floori(u.pos.y / CELL))
		if g.has(c): g[c].append(u)
		else: g[c] = [u]
	return g


func _nearest_in(at: Vector2, g: Dictionary, r: float) -> Unit:   # the nearest within r, from the cells it could be in
	var best: Unit = null; var bd := r * r
	var c0 := Vector2i(floori((at.x - r) / CELL), floori((at.y - r) / CELL)); var c1 := Vector2i(floori((at.x + r) / CELL), floori((at.y + r) / CELL))
	for cy in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			var cell: Variant = g.get(Vector2i(cx, cy))
			if cell == null: continue
			for x: Unit in cell:
				if x.hp <= 0: continue
				var d := at.distance_squared_to(x.pos)
				if d < bd: bd = d; best = x
	return best


func _nearest(at: Vector2, list: Array, r: float) -> Unit:
	var best: Unit = null; var bd := r * r
	for x: Unit in list:
		if x.hp <= 0: continue
		var d := at.distance_squared_to(x.pos)
		if d < bd: bd = d; best = x
	return best


func _walk(u: Unit, goal: Vector2) -> bool:   # a step towards goal; true once there
	var to := goal - u.pos
	var sp := SPEED * (0.5 if u.kind == "ram" or u.kind == "cannon" else 1.0)
	if to.length() <= sp * DT: u.pos = goal; return true
	u.pos += to.normalized() * sp * DT
	return false


func run_to_end() -> void:   # skipping: the rest of the fight, at once (the same as watching it)
	while not over: step()


func result() -> Dictionary:   # what happened: {held, broke_in, civilians_dead, enemy_dead, soldiers_dead, harm: {id: harm}, got_in}
	var harm := {}
	for s in segs:
		if float(s.harm) > 0.0: harm[s.id] = float(s.harm)
	for g in gates:
		if float(g.harm) > 0.0: harm[g.id] = float(g.harm)
	if market.size() > 0 and float(market.harm) > 0.0: harm[market.id] = float(market.harm)
	return {"held": not broke_in, "broke_in": broke_in, "civilians_dead": civilians_dead,
		"enemy_dead": enemies.filter(func(e): return e.hp <= 0).size(), "soldiers_dead": friends.filter(func(f): return f.hp <= 0).size(),
		"harm": harm, "reached_town": in_town, "got_in": got_in, "ways_in": ways_in.values()}
