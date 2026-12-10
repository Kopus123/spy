extends RefCounted
## Your endings, remembered across games (user://endings.json). Every time a game checks an ending you used or read,
## it notes it here, right or wrong. Each ending keeps a 'miss' score: a slip adds 1 (up to 5), getting it right takes
## 0.5 off. Games pick their rounds with weak endings more often (weight 1 + misses), and their debriefs say which are
## coming back. Keys: now · did · doing · was_doing · will · want · must (time & meaning), casual · polite · formal (speech
## style), respect (시). Use: const Progress = preload("res://minigames/progress.gd").

const KEYS := ["now", "did", "doing", "was_doing", "will", "want", "must", "casual", "polite", "formal", "respect"]
const NAMES := {"now": "the plain present", "did": "았/었 (done)", "doing": "고 있어요 (doing now)", "was_doing": "고 있었어요 (was doing)",
	"will": "ㄹ 거예요 (going to)", "want": "고 싶어요 (wants to)", "must": "아/어야 해요 (has to)",
	"casual": "casual 아/어", "polite": "polite 요", "formal": "formal 습니다", "respect": "respect 시"}
const MAX_MISS := 5.0
static var path := "user://endings.json"
static var _d: Dictionary = {}
static var _loaded := false


static func _load() -> void:
	if _loaded: return
	_loaded = true; _d = {}
	if FileAccess.file_exists(path):
		var j = JSON.parse_string(FileAccess.get_file_as_string(path))
		if j is Dictionary: _d = j


static func _save() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f: f.store_string(JSON.stringify(_d))


static func use(p: String) -> void:   # (tests: their own file, started empty)
	path = p; _loaded = false
	if FileAccess.file_exists(p): DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	_load()


static func note(key: String, ok: bool) -> void:   # one ending, used or read: right or wrong
	if not key in KEYS: return
	_load()
	var e: Dictionary = _d.get(key, {"miss": 0.0, "right": 0, "wrong": 0})
	if ok: e.right = int(e.right) + 1; e.miss = maxf(0.0, float(e.miss) - 0.5)
	else: e.wrong = int(e.wrong) + 1; e.miss = minf(MAX_MISS, float(e.miss) + 1.0)
	_d[key] = e
	_save()


static func miss(key: String) -> float:
	_load()
	return float(_d.get(key, {}).get("miss", 0.0))


static func weight(keys: Array) -> float:   # how much a round should come up: more for weak endings
	var w := 1.0
	for k in keys: w += miss(k)
	return w


static func pick(pool: Array, n: int, keys_of: Callable) -> Array:   # n rounds from the pool, weak endings more likely (no repeats), in a random order
	var left := pool.duplicate(); var out := []
	while out.size() < n and not left.is_empty():
		var total := 0.0
		for r in left: total += weight(keys_of.call(r))
		var x := randf() * total
		for i in left.size():
			x -= weight(keys_of.call(left[i]))
			if x <= 0.0 or i == left.size() - 1: out.append(left[i]); left.remove_at(i); break
	out.shuffle()
	return out


static func weak(n := 2) -> Array:   # the endings you slip on most
	_load()
	var ks := KEYS.filter(func(k): return miss(k) >= 1.0)
	ks.sort_custom(func(a, b): return miss(a) > miss(b))
	return ks.slice(0, n)


static func weak_line() -> String:   # for the debriefs
	var w := weak()
	if w.is_empty(): return ""
	return "Coming back more often: " + ", ".join(w.map(func(k): return NAMES[k])) + "."
