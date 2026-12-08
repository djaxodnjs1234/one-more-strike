## 효과음 재생기 (자동 로드: Sfx). 효과음은 "SFX" 버스, 화로 소리는 "Ambience" 버스로 나간다.
## 모든 음높이가 있는 효과음은 C장조 안에서 만들었다(tools/gen_sfx.py, README의 '효과음 음악 설계' 참고).
## 성공·대성공은 도달한 단계마다 다른 파일(success_01~20, great_02~20)을 재생해 단계가 오를수록 선율이 올라간다.
extends Node

const NAMES := [
	"strike", "hold", "break", "guard", "coin", "new_blank",
	"tap_1", "tap_2", "tap_3", "tap_4", "power_windup", "power_slam", "jackpot", "relic",
	"coin_flip", "gamble_win", "gamble_lose", "revive",
	"ui_move", "ui_select", "ui_back", "warn", "fanfare", "arrive", "rebirth", "fever", "fail",
	"achievement", "shop", "buy", "event",
]
const POOL_SIZE := 12

var _streams := {}
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _ambience: AudioStreamPlayer
var played: Array = []           # 최근 재생 기록 (자동 테스트용)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_bus("SFX")
	_ensure_bus("Ambience")
	var names: Array = NAMES.duplicate()
	for lv in range(1, Balance.MAX_LEVEL + 1):
		names.append("success_%02d" % lv)
		if lv >= 2:
			names.append("great_%02d" % lv)
	for n in names:
		var path := "res://audio/%s.wav" % n
		if ResourceLoader.exists(path):
			_streams[n] = load(path)
	for i in range(POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_pool.append(p)
	_ambience = AudioStreamPlayer.new()
	_ambience.bus = "Ambience"
	_ambience.volume_db = -4.0
	if ResourceLoader.exists("res://audio/fire_loop.wav"):
		_ambience.stream = load("res://audio/fire_loop.wav")
	_ambience.finished.connect(func(): _ambience.play())
	add_child(_ambience)
	Settings.apply()


func _ensure_bus(bus_name: String) -> void:
	if AudioServer.get_bus_index(bus_name) >= 0:
		return
	AudioServer.add_bus()
	var idx := AudioServer.bus_count - 1
	AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, "Master")


func has_sound(sfx_name: String) -> bool:
	return _streams.has(sfx_name)


## pitch_jitter는 음높이가 없는 소리(김·불꽃)에만 쓴다. 음이 있는 소리는 조율이 어긋나지 않게 0으로 둔다.
func play(sfx_name: String, pitch_jitter: float = 0.0, volume_db: float = 0.0) -> void:
	played.append(sfx_name)
	if played.size() > 64:
		played.pop_front()
	if not _streams.has(sfx_name):
		return
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = _streams[sfx_name]
	p.pitch_scale = 1.0 + randf_range(-pitch_jitter, pitch_jitter)
	p.volume_db = volume_db
	p.play()


func play_success(level: int) -> void:
	play("success_%02d" % clampi(level, 1, Balance.MAX_LEVEL))


func play_great(level: int) -> void:
	play("great_%02d" % clampi(level, 2, Balance.MAX_LEVEL))


func start_ambience() -> void:
	if _ambience.stream and not _ambience.playing:
		_ambience.play()
