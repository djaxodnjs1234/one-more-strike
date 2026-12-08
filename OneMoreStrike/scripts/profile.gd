## 플레이어 기록 (자동 로드: Profile). user://profile.cfg
## 도전과제 달성, 모든 삶 누적 기록(life), 삶별 최고 기록(best_run), 환생·장소 기록(meta 값의 최고치)을 저장한다.
## 도전과제 판정은 Balance.ACHIEVEMENTS 데이터대로: stat 값이 n 이상이면 달성.
## (불씨·영구 강화 같은 진행 상태 자체는 이어하기 저장 파일(RunSave)에 GameState.meta로 들어 있다)
extends Node

signal unlocked(id: String)

const PATH := "user://profile.cfg"
const LIFE_SYNC_KEYS := ["strikes", "deliveries", "guard_saves", "great"]
const META_KEYS := ["rebirths", "location", "legend", "maxed_upgrades", "best_level"]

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
		"runs": 0, "tools_owned": 0}
	best_run = {}
	tools_owned = []
	records = {"best_level": 0, "rebirths": 0, "location": 0}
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


## 새 게임·새 삶·이어하기를 시작할 때: 누적 기록 계산 기준점을 현재 삶 기록으로 맞춘다
func begin_run(gs: GameState, is_new: bool) -> void:
	_snap = {}
	for k in LIFE_SYNC_KEYS:
		_snap[k] = int(gs.stats.get(k, 0))
	if is_new:
		life["runs"] = int(life["runs"]) + 1
		_dirty = true
	gs.unlocked_tools = unlocked_tools()


## 삶 기록을 누적 기록에 반영하고, 새로 달성한 도전과제 id 목록을 돌려준다
func sync(gs: GameState) -> Array:
	for k in META_KEYS:
		var mv := int(gs.meta.get(k, 0))
		if mv > int(best_run.get(k, 0)):
			best_run[k] = mv
			_dirty = true
		if records.has(k) and mv > int(records[k]):
			records[k] = mv
			_dirty = true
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
	# 지금 버전에 있는 유물만 센다 (예전 버전의 도구 이름은 빼고)
	life["tools_owned"] = tools_owned.filter(func(x): return Balance.TOOLS.has(x)).size()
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
	match String(a["src"]):
		"life":
			return float(life.get(stat, 0))
		"meta":
			var mv := float(best_run.get(stat, 0))
			if gs:
				mv = maxf(mv, float(gs.meta.get(stat, 0)))
			return mv
	var v := float(best_run.get(stat, 0))
	if gs:
		v = maxf(v, float(gs.stats.get(stat, 0)))
	return v


func is_done(id: String) -> bool:
	return achievements.has(id)


func done_count() -> int:
	# 지금 버전의 도전과제만 센다 (예전 버전에서 달성한 다른 id는 빼고)
	var n := 0
	for a in Balance.ACHIEVEMENTS:
		if achievements.has(a["id"]):
			n += 1
	return n


func unlocked_tools() -> Array:
	var out: Array = []
	for id in Balance.TOOL_IDS:
		var u: String = Balance.TOOLS[id]["unlock"]
		if u == "" or achievements.has(u):
			out.append(id)
	return out


func on_bankrupt(gs: GameState) -> Array:
	life["bankrupts"] = int(life["bankrupts"]) + 1
	_dirty = true
	var fresh := sync(gs)
	flush()
	return fresh
