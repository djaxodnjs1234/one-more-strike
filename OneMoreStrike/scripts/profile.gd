## 플레이어 기록 (자동 로드: Profile). user://profile.cfg
## 도전과제 달성, 모든 판 누적 기록(life), 판별 최고 기록(best_run), 캠페인·무한 단조 기록을 저장한다.
## 도전과제 판정은 Balance.ACHIEVEMENTS 데이터대로: stat 값이 n 이상이면 달성.
extends Node

signal unlocked(id: String)

const PATH := "user://profile.cfg"
const LEGACY_RECORDS := "user://records.cfg"     # v1.0 기록 파일 (있으면 한 번 가져온다)
const LIFE_SYNC_KEYS := ["strikes", "deliveries", "guard_saves", "great"]

var achievements: Dictionary = {}   # id → 달성 시각(유닉스 초)
var life: Dictionary = {}
var best_run: Dictionary = {}
var tools_owned: Array = []
var records: Dictionary = {}
var _snap: Dictionary = {}
var _dirty := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_reset()
	_load()


func _reset() -> void:
	achievements = {}
	life = {"strikes": 0, "deliveries": 0, "guard_saves": 0, "great": 0, "bankrupts": 0,
		"campaign_clears": 0, "runs": 0, "tools_owned": 0}
	best_run = {}
	tools_owned = []
	records = {"best_gold": 0, "best_grade": "", "best_stars": 0, "best_time": 0.0, "endless_best": 0}
	_snap = {}
	_dirty = false


func use_test_profile() -> void:
	_reset()


func _persist() -> bool:
	return Settings.persist


func _load() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) == OK:
		achievements = cf.get_value("achievements", "done", {})
		life.merge(cf.get_value("life", "values", {}), true)
		best_run = cf.get_value("best", "values", {})
		tools_owned = cf.get_value("life", "tools_owned", [])
		records.merge(cf.get_value("records", "values", {}), true)
		return
	var old := ConfigFile.new()
	if old.load(LEGACY_RECORDS) == OK:
		records["best_gold"] = int(old.get_value("records", "best_gold", 0))
		records["best_grade"] = str(old.get_value("records", "best_grade", ""))
		life["campaign_clears"] = int(old.get_value("records", "clears", 0))
		life["runs"] = int(old.get_value("records", "runs", 0))


func flush() -> void:
	if not _dirty or not _persist():
		_dirty = false
		return
	var cf := ConfigFile.new()
	cf.set_value("achievements", "done", achievements)
	cf.set_value("life", "values", life)
	cf.set_value("life", "tools_owned", tools_owned)
	cf.set_value("best", "values", best_run)
	cf.set_value("records", "values", records)
	cf.save(PATH)
	_dirty = false


## 새 판·이어하기를 시작할 때: 누적 기록 계산 기준점을 현재 판 기록으로 맞춘다
func begin_run(gs: GameState, is_new: bool) -> void:
	_snap = {}
	for k in LIFE_SYNC_KEYS:
		_snap[k] = int(gs.stats.get(k, 0))
	if is_new:
		life["runs"] = int(life["runs"]) + 1
		_dirty = true
	gs.unlocked_tools = unlocked_tools()


## 판 기록을 누적 기록에 반영하고, 새로 달성한 도전과제 id 목록을 돌려준다
func sync(gs: GameState) -> Array:
	for k in LIFE_SYNC_KEYS:
		var v := int(gs.stats.get(k, 0))
		var d := v - int(_snap.get(k, v))
		if d > 0:
			life[k] = int(life.get(k, 0)) + d
			_dirty = true
		_snap[k] = v
	for t in gs.tools:
		if not (t in tools_owned):
			tools_owned.append(t)
			_dirty = true
	life["tools_owned"] = tools_owned.size()
	for k in gs.stats:
		var v = gs.stats[k]
		if (v is int or v is float) and float(v) > float(best_run.get(k, 0)):
			best_run[k] = v
			_dirty = true
	var fresh: Array = []
	for a in Balance.ACHIEVEMENTS:
		var id: String = a["id"]
		if achievements.has(id):
			continue
		if value_for(a, gs) >= float(a["n"]):
			achievements[id] = int(Time.get_unix_time_from_system())
			fresh.append(id)
			_dirty = true
	if not fresh.is_empty():
		gs.unlocked_tools = unlocked_tools()
		flush()
		for id in fresh:
			unlocked.emit(id)
	return fresh


func value_for(a: Dictionary, gs: GameState = null) -> float:
	var stat: String = a["stat"]
	if String(a["src"]) == "life":
		return float(life.get(stat, 0))
	var v := float(best_run.get(stat, 0))
	if gs:
		v = maxf(v, float(gs.stats.get(stat, 0)))
	return v


func is_done(id: String) -> bool:
	return achievements.has(id)


func done_count() -> int:
	return achievements.size()


func unlocked_tools() -> Array:
	var out: Array = []
	for id in Balance.TOOL_IDS:
		var u: String = Balance.TOOLS[id]["unlock"]
		if u == "" or achievements.has(u):
			out.append(id)
	return out


func endless_unlocked() -> bool:
	return achievements.has("campaign")


func on_bankrupt(gs: GameState) -> Array:
	life["bankrupts"] = int(life["bankrupts"]) + 1
	if gs.mode == "endless":
		records["endless_best"] = maxi(int(records["endless_best"]), gs.order_number)
	_dirty = true
	var fresh := sync(gs)
	flush()
	return fresh


## 캠페인 클리어 기록. 새 최고 금화면 true
func record_clear(gs: GameState) -> bool:
	life["campaign_clears"] = int(life["campaign_clears"]) + 1
	var best := false
	if gs.gold > int(records["best_gold"]):
		records["best_gold"] = gs.gold
		records["best_grade"] = gs.grade()["grade"]
		records["best_stars"] = gs.stars
		records["best_time"] = gs.play_time
		best = true
	_dirty = true
	flush()
	return best
