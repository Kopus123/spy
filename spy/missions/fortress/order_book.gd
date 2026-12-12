extends RefCounted
## Order book: the orders one system has under way, for the work list. Groundworks and Construction each keep one
## (they know what's done; the site only shows the rows). Each order: what it is, how many cells or loads, how many
## are done; once done it stays on the list a few seconds, ticked. Saved with the system that keeps it.

signal finished(kind: String, burn: bool)   # an order done in full (not called off part way): its owner turns it into a site event
var notes                                   # Notes: "✓ Done: …" when an order finishes
var orders: Array = []                      # {ref, kind, name, unit, total, done, burn, at_done (seconds, 0 = not yet)}
var next_ref := 1


func add(kind: String, name: String, unit: String, total: int, burn := false) -> int:   # name: "파기 · digging the trench"; unit: "cells" / "sections" / "loads"
	var ref := next_ref; next_ref += 1
	orders.append({"ref": ref, "kind": kind, "name": name, "unit": unit, "total": total, "done": 0, "burn": burn, "at_done": 0.0})
	return ref


func find(ref: int) -> Dictionary:
	for o in orders:
		if int(o.ref) == ref: return o
	return {}


func progress(ref: int, n := 1) -> void:   # n more done
	var o := find(ref)
	if o.is_empty() or _done(o): return
	o.done = mini(int(o.done) + n, int(o.total))
	if _done(o): _finish(o)


func shrink(ref: int, n: int) -> void:   # n of it called off (cancelled): it's done once the rest is
	var o := find(ref)
	if o.is_empty(): return
	o.total = maxi(int(o.total) - n, int(o.done))
	if int(o.total) == 0: orders.erase(o)
	elif _done(o) and float(o.at_done) == 0.0: _finish(o, true)


func drop(ref: int) -> void:
	var o := find(ref)
	if not o.is_empty(): orders.erase(o)


func _done(o: Dictionary) -> bool:
	return int(o.done) >= int(o.total)


func _finish(o: Dictionary, cut_short := false) -> void:
	o.at_done = _now()
	if not cut_short: finished.emit(String(o.kind), bool(o.burn))
	if notes != null: notes.announce("✓ Done: %s (%d %s)%s%s" % [String(o.name).split(" · ")[-1], o.total, o.unit, ", no timber (burned)" if o.burn else "", ", the rest called off" if cut_short else ""])


func tick() -> void:   # done rows go after 5 real seconds (at 20× too)
	var now := _now()
	orders = orders.filter(func(o): return float(o.at_done) == 0.0 or now - float(o.at_done) < 5.0)


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


func rows(cancel: Callable) -> Array:   # the work list's rows: [text, progress, warn, cancel (a Callable, or null once done)]
	var out: Array = []
	for o in orders:
		var done := _done(o)
		out.append([("✓ " if done else "") + "%s  %d / %d" % ["태우기 · burning brush & trees (no timber)" if o.burn else o.name, o.done, o.total], float(o.done) / maxf(float(o.total), 1.0), false, null if done else cancel.bind(int(o.ref))])
	return out


func to_save() -> Array:
	return orders.filter(func(o): return not _done(o)).map(func(o): return {"ref": o.ref, "kind": o.kind, "name": o.name, "unit": o.unit, "total": o.total, "done": o.done, "burn": o.burn})


func from_save(a: Array) -> void:
	orders = []
	for o in a:
		orders.append({"ref": int(o.ref), "kind": o.kind, "name": o.name, "unit": o.unit, "total": int(o.total), "done": int(o.done), "burn": bool(o.burn), "at_done": 0.0})
		next_ref = maxi(next_ref, int(o.ref) + 1)
