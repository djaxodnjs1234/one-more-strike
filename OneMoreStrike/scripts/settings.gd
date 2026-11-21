## 설정 저장 (자동 로드: Settings). user://settings.cfg
## 기록·도전과제는 Profile(user://profile.cfg), 진행 중인 판은 RunSave(user://run_save.txt)에 저장한다.
extends Node

signal changed

const SETTINGS_PATH := "user://settings.cfg"
const LANGUAGES := ["ko", "en"]

var sfx_volume: int = 8          # 0~10
var ambience_volume: int = 5     # 0~10 (화로 환경음)
var screen_shake: bool = true
var fast_anim: bool = false
var fullscreen: bool = false
var vibration: bool = true       # 게임패드 진동
var language: String = ""        # ""이면 처음 실행 시 시스템 언어로 정한다

var _ready_done := false
var persist := true              # 자동 테스트·캡처 중에는 false (실제 기록을 건드리지 않음)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load()
	if language == "":
		language = "ko" if OS.get_locale_language() == "ko" else "en"
	Loc.lang = language
	_ready_done = true
	apply()


func _load() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		sfx_volume = clampi(int(cf.get_value("audio", "sfx", sfx_volume)), 0, 10)
		ambience_volume = clampi(int(cf.get_value("audio", "ambience", ambience_volume)), 0, 10)
		screen_shake = bool(cf.get_value("video", "shake", screen_shake))
		fast_anim = bool(cf.get_value("video", "fast_anim", fast_anim))
		fullscreen = bool(cf.get_value("video", "fullscreen", fullscreen))
		vibration = bool(cf.get_value("input", "vibration", vibration))
		var lang := str(cf.get_value("general", "language", ""))
		language = lang if lang in LANGUAGES else ""


## 자동 테스트용: 디스크에 쓰지 않고 기본값으로 시작
func use_test_profile(lang: String = "ko") -> void:
	persist = false
	sfx_volume = 8
	ambience_volume = 5
	screen_shake = true
	fast_anim = false
	fullscreen = false
	vibration = true
	language = lang if lang in LANGUAGES else "ko"
	apply()


func save() -> void:
	if not persist:
		return
	var cf := ConfigFile.new()
	cf.set_value("audio", "sfx", sfx_volume)
	cf.set_value("audio", "ambience", ambience_volume)
	cf.set_value("video", "shake", screen_shake)
	cf.set_value("video", "fast_anim", fast_anim)
	cf.set_value("video", "fullscreen", fullscreen)
	cf.set_value("input", "vibration", vibration)
	cf.set_value("general", "language", language)
	cf.save(SETTINGS_PATH)


func cycle_language(d: int) -> void:
	var i := LANGUAGES.find(language)
	language = LANGUAGES[wrapi(i + d, 0, LANGUAGES.size())]
	apply()
	save()


func apply() -> void:
	if not _ready_done:
		return
	Loc.lang = language
	_set_bus("SFX", sfx_volume)
	_set_bus("Ambience", ambience_volume)
	if DisplayServer.get_name() != "headless":
		var want := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
		if DisplayServer.window_get_mode() != want:
			DisplayServer.window_set_mode(want)
		get_window().title = Loc.t("game.title")
	changed.emit()


func _set_bus(bus_name: String, vol: int) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	AudioServer.set_bus_mute(idx, vol <= 0)
	AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(vol, 0.001) / 10.0))


func bus_volume_db(bus_name: String) -> float:
	var idx := AudioServer.get_bus_index(bus_name)
	return AudioServer.get_bus_volume_db(idx) if idx >= 0 else 0.0


func anim_speed() -> float:
	return 1.6 if fast_anim else 1.0
