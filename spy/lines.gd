## All the game's Korean lives in spy/data/*.json, one file per part of the game (gala, cover, slip, say, night, parts).
## The code only says what happens; the words come from here. To add lines, edit the data file (and run
## `python tools/spy.py voices` to record any new "voice" entries): no code changes.
## Each file is read once, the first time something asks for it, and kept.

static var _cache := {}


static func data(part: String) -> Dictionary:
	if not _cache.has(part):
		var f := FileAccess.open("res://data/%s.json" % part, FileAccess.READ)
		var got: Variant = JSON.parse_string(f.get_as_text()) if f else null
		if got == null: push_error("data/%s.json is missing or broken" % part); got = {}
		_cache[part] = _ints(got)
	return _cache[part]


static func _ints(v: Variant) -> Variant:   # JSON numbers come in as floats: whole ones go back to ints (they're indexes and counts)
	if v is float and v == floorf(v): return int(v)
	if v is Array:
		var a: Array = v
		for i in a.size(): a[i] = _ints(a[i])
		return a
	if v is Dictionary:
		var d: Dictionary = v
		for k in d.keys(): d[k] = _ints(d[k])
		return d
	return v


static func pick(table: Dictionary, id: String) -> String:   # one wording of a line: "id", or one of its extra wordings "id_v2", "id_v3"…
	var ids := [id]
	var k := 2
	while table.has("%s_v%d" % [id, k]): ids.append("%s_v%d" % [id, k]); k += 1
	return ids[randi() % ids.size()]
