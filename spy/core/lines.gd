## All the game's Korean lives in .json files, one per part of the game, each beside the scene it belongs to (see WHERE).
## The code only says what happens; the words come from here. To add lines, edit the data file (and run
## `python tools/spy.py voices` to record any new "voice" entries): no code changes.
## Each file is read once, the first time something asks for it, and kept.

static var _cache := {}
const WHERE := {   # each part's data file, in its mission's or minigame's folder
	"gala": "res://missions/gala/gala.json", "cover": "res://missions/gala/cover.json", "talk": "res://missions/gala/talk.json",
	"court": "res://missions/fortress/court.json", "hwaseong": "res://missions/fortress/hwaseong.json", "site": "res://missions/fortress/site.json", "letters": "res://missions/fortress/letters.json", "plea": "res://missions/fortress/plea.json",
	"intercept": "res://minigames/intercept/intercept.json", "slip": "res://minigames/slip/slip.json", "parts": "res://minigames/parts/parts.json", "night": "res://minigames/night/night.json", "say": "res://minigames/say/say.json",
}


static func data(part: String) -> Dictionary:
	if not _cache.has(part):
		var f := FileAccess.open(WHERE.get(part, "res://%s.json" % part), FileAccess.READ)
		var got: Variant = JSON.parse_string(f.get_as_text()) if f else null
		if got == null: push_error("%s.json is missing or broken" % part); got = {}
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
