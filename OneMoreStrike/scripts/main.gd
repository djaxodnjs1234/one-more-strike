## 화면 흐름·입력 처리.
## 타이틀 → 의뢰 선택 → 대장간 → 납품 → (이벤트) → 장터 → 의뢰 선택 … (끝없이)
## 환생(일시 정지 메뉴, 또는 파산하면 자동) → (새 대장간 도착) → 영구 강화 → 새 삶 → 의뢰 선택 …
## 입력: 게임패드(기본) · 키보드 · 마우스(올리면 선택, 클릭 실행, 우클릭 뒤로)
class_name Main
extends Node

enum Screen {
	TITLE, SETTINGS, HOWTO, ACHIEVEMENTS, ORDER_SELECT, FORGE, PAUSE, CONFIRM,
	ORDER_DONE, EVENT, SHOP, GAMEOVER, REBIRTH, ARRIVAL, GOALS,
}

const GAME_ACTIONS := ["confirm", "back", "power", "deliver", "pause"]
const NAV_ACTIONS := ["nav_left", "nav_right", "nav_up", "nav_down"]
const REPEAT_DELAY := 0.38
const REPEAT_RATE := 0.09
const SCREEN_INPUT_GRACE := 0.22
const POST_STRIKE_GRACE := 0.18  # 연출을 넘기려고 연타하다 다음 타격이 실수로 나가지 않게 잠깐 입력을 막는다
const HOWTO_PAGES := 4
const ACH_PER_PAGE := 8
const TOAST_TIME := 4.2
const GAMBLE_SPIN := 1.1         # 도박 이벤트: 결과가 나오기 전 굴리는 시간
const GAMBLE_HOLD := 0.9         # 결과를 보여 주는 시간
const GAMEPLAY_SCREENS := [Screen.ORDER_SELECT, Screen.FORGE, Screen.ORDER_DONE, Screen.EVENT, Screen.SHOP]
const SAVE_SCREENS := [Screen.ORDER_SELECT, Screen.FORGE, Screen.ORDER_DONE, Screen.EVENT, Screen.SHOP,
	Screen.GAMEOVER, Screen.REBIRTH, Screen.ARRIVAL]
const REBIRTH_COLS := 5          # 영구 강화 화면: 카드 5열 × 2줄, 그 아래에 「새 삶 시작」 버튼

signal screen_changed(screen: int)
signal strike_completed(result: Dictionary)

@onready var forge_view: ForgeView = $ForgeView
@onready var hud: Hud = $HudLayer/Hud

var state := GameState.new()
var screen: int = Screen.TITLE
var return_screen: int = Screen.TITLE
var return_index := 0
var pause_return: int = Screen.FORGE
var confirm_return: int = Screen.PAUSE
var confirm_return_index := 0
var menu_index := 0
var forge_focus := 0
var howto_page := 0
var ach_page := 0
var busy := false
var input_grace := 0.0
var disconnected := false
var reconnected := false
var device_style := "keyboard"
var active_joy := -1
var joy_name := ""
var message := ""
var message_kind := ""
var message_time := 0.0
var message_screen := -1         # 문구를 띄운 화면 (다른 화면으로 넘어가면 장터·이벤트용 알림은 숨긴다)
var last_strike: Dictionary = {}
var pre_strike: GameState = null # 판정이 드러나기 전까지 화면에 보여 줄 '타격 직전' 상태 (결과가 미리 새지 않게)
var strike_anim_t := 0.0
var confirm_kind := ""
var has_save := false
var shop_replace_id := ""        # 유물 칸이 가득 찼을 때 교체할 유물을 고르는 중
var gamble_anim: Dictionary = {} # 도박 이벤트 연출 {ev, r, t, done}
var toasts: Array = []           # 도전과제 달성 알림 [{id, t}]
var run_achievements: Array = [] # 이번 판에 달성한 도전과제
var strike_counter := 0          # 실제로 실행된 타격 수 (중복 입력 테스트용)
var forced_seed := -1
var debug_next_roll := -1        # 자동 테스트·캡처 전용: 다음 타격 판정값 지정
var test_speed := 1.0
var intro_slow_off := false     # 테스트: 첫 삶의 느린 망치질을 끈다 (연출 시간 검사용)
var strike_speed_now := 1.0
var user_args: Dictionary = {}
var _nav_hold: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	forge_view.process_mode = Node.PROCESS_MODE_PAUSABLE
	InputSetup.setup()
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	forge_view.main = self
	hud.main = self
	_parse_args()
	get_window().title = Loc.t("game.title")
	var pads := Input.get_connected_joypads()
	if pads.size() > 0:
		_set_joy_device(pads[0])
	Sfx.start_ambience()
	_go(Screen.TITLE)
	if user_args.has("autotest") or user_args.has("capture"):
		var at: Node = load("res://scripts/autotest.gd").new()
		at.name = "AutoTest"
		at.set("main", self)
		add_child(at)


func _parse_args() -> void:
	for a in OS.get_cmdline_user_args():
		var s := String(a).trim_prefix("--")
		var kv := s.split("=", true, 1)
		user_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if user_args.has("seed"):
		forced_seed = int(user_args["seed"])
	if user_args.has("autotest") or user_args.has("capture"):
		Settings.use_test_profile(String(user_args.get("lang", "ko")))
		Profile.use_test_profile()
		RunSave.clear(false)


func is_test_run() -> bool:
	return user_args.has("autotest") or user_args.has("capture")


## 화면에 그릴 상태: 망치질 연출 중 판정이 드러나기 전이면 타격 직전 상태
func view_state() -> GameState:
	if busy and pre_strike != null and not forge_view.revealed():
		return pre_strike
	return state


func anim_speed() -> float:
	return Settings.anim_speed() * test_speed


## 망치질 연출 속도: 첫 삶에서는 아주 느리게 시작해 점점 보통 속도로 ('빠른 연출'을 켜면 생략)
func strike_speed() -> float:
	if Settings.fast_anim or intro_slow_off:
		return anim_speed()
	return anim_speed() * state.intro_anim_mul()


# ─── 매 프레임 ───────────────────────────────────────────────
func _process(delta: float) -> void:
	input_grace = maxf(0.0, input_grace - delta)
	message_time += delta
	if busy:
		strike_anim_t += delta * strike_speed_now
	if not gamble_anim.is_empty():
		gamble_anim["t"] = float(gamble_anim["t"]) + delta * anim_speed()
	if not disconnected and screen in GAMEPLAY_SCREENS:
		state.play_time += delta
	if not toasts.is_empty() and not disconnected:
		toasts[0]["t"] = float(toasts[0]["t"]) + delta
		if float(toasts[0]["t"]) >= TOAST_TIME:
			toasts.pop_front()
	forge_view.title_mode = _is_title_backdrop()
	_poll_actions(delta)
	hud.queue_redraw()


func _is_title_backdrop() -> bool:
	if screen == Screen.TITLE:
		return true
	if screen == Screen.CONFIRM:
		return confirm_return == Screen.TITLE
	if screen in [Screen.SETTINGS, Screen.HOWTO, Screen.ACHIEVEMENTS, Screen.GOALS]:
		return return_screen == Screen.TITLE
	return false


## 액션은 '눌린 순간'에만 한 번 처리한다. 버튼을 누르고 있어도 반복 타격하지 않는다.
## (방향 입력만 길게 누르면 메뉴 이동이 반복된다)
func _poll_actions(delta: float) -> void:
	for a in GAME_ACTIONS:
		if Input.is_action_just_pressed(a):
			_on_action(a)
	for a in NAV_ACTIONS:
		if Input.is_action_just_pressed(a):
			_nav_hold[a] = 0.0
			_on_action(a)
		elif Input.is_action_pressed(a):
			_nav_hold[a] = float(_nav_hold.get(a, 0.0)) + delta
			if _nav_hold[a] >= REPEAT_DELAY:
				_nav_hold[a] -= REPEAT_RATE
				_on_action(a, true)
		else:
			_nav_hold[a] = 0.0


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		if event.pressed:
			_set_joy_device(event.device)
	elif event is InputEventJoypadMotion:
		if absf(event.axis_value) > 0.6:
			_set_joy_device(event.device)
	elif event is InputEventKey:
		if event.pressed and not event.echo:
			_set_device("keyboard")
			var k: int = event.physical_keycode
			if k == KEY_F11 or (k == KEY_F and event.ctrl_pressed and event.meta_pressed):
				_toggle_fullscreen()
	elif event is InputEventMouseMotion:
		if event.relative.length() > 0.0:
			_set_device("mouse")
			_mouse_hover(event.position)
	elif event is InputEventMouseButton:
		if not event.pressed:
			return
		_set_device("mouse")
		match event.button_index:
			MOUSE_BUTTON_LEFT:
				_mouse_click(event.position)
			MOUSE_BUTTON_RIGHT:
				_on_action("back")
			MOUSE_BUTTON_WHEEL_UP:
				_mouse_wheel(event.position, 1)
			MOUSE_BUTTON_WHEEL_DOWN:
				_mouse_wheel(event.position, -1)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and screen == Screen.FORGE and not busy and not is_test_run():
		_open_pause()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_all()


func _exit_tree() -> void:
	Fonts.clear_cache()


func _save_all() -> void:
	Settings.save()
	if screen in SAVE_SCREENS or screen in [Screen.PAUSE, Screen.CONFIRM, Screen.SETTINGS, Screen.HOWTO, Screen.ACHIEVEMENTS, Screen.GOALS]:
		if state.phase in ["select", "blank", "forge", "done", "event", "shop", "rebirth"] and gamble_anim.is_empty():
			_save_run()
	Profile.flush()


func _set_device(style: String) -> void:
	if device_style == style:
		return
	device_style = style
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if style == "mouse" else Input.MOUSE_MODE_HIDDEN


func _set_joy_device(device: int) -> void:
	active_joy = device
	joy_name = Input.get_joy_name(device)
	_set_device(InputSetup.pad_style(device))


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if connected:
		joy_name = Input.get_joy_name(device)
		if disconnected:
			reconnected = true
			Sfx.play("ui_select")
		if active_joy < 0 or active_joy == device:
			_set_joy_device(device)
		return
	# 연결 끊김: 사용 중이던 패드이거나 남은 패드가 없으면 멈춘다
	var remaining := Input.get_connected_joypads()
	remaining.erase(device)
	if device == active_joy or remaining.is_empty():
		disconnected = true
		reconnected = false
		get_tree().paused = true
		Sfx.play("warn")
		if remaining.size() > 0:
			_set_joy_device(remaining[0])
		else:
			active_joy = -1
			joy_name = ""


func _resume_from_disconnect() -> void:
	disconnected = false
	reconnected = false
	get_tree().paused = false
	input_grace = SCREEN_INPUT_GRACE
	Sfx.play("ui_select")


# ─── 화면 전환 ───────────────────────────────────────────────
func _go(s: int) -> void:
	screen = s
	menu_index = _default_index(s)
	input_grace = SCREEN_INPUT_GRACE
	if s in SAVE_SCREENS:
		_save_run()
		_sync()
	if s == Screen.TITLE:
		has_save = RunSave.exists(Settings.persist)
	Profile.flush()
	screen_changed.emit(s)


## 저장된 진행 단계(phase)에 맞는 화면으로 간다
func _go_phase() -> void:
	match state.phase:
		"select":
			_go(Screen.ORDER_SELECT)
		"blank":
			_new_blade()
		"forge":
			_go(Screen.FORGE)
		"done":
			_go(Screen.ORDER_DONE)
		"rebirth":
			_go(Screen.REBIRTH)
		"event":
			Sfx.play("event")
			_go(Screen.EVENT)
		"shop":
			shop_replace_id = ""
			Sfx.play("shop")
			_go(Screen.SHOP)
		_:
			_go(Screen.TITLE)


func _default_index(s: int) -> int:
	match s:
		Screen.CONFIRM:
			return 1
		Screen.REBIRTH:
			return Balance.UPGRADE_IDS.size()     # 「새 삶 시작」에 포커스
	return 0


func _save_run() -> void:
	RunSave.save(state, Settings.persist)
	has_save = true


func _sync() -> void:
	var fresh := Profile.sync(state)
	if fresh.is_empty():
		return
	for id in fresh:
		toasts.append({"id": id, "t": 0.0})
		run_achievements.append(id)
	Sfx.play("achievement")


func _on_label(on: bool) -> String:
	return Loc.t("opt.on") if on else Loc.t("opt.off")


func menu_items() -> Array:
	match screen:
		Screen.TITLE:
			var items: Array = []
			if has_save:
				items.append({"id": "continue", "label": Loc.t("menu.continue")})
				items.append({"id": "new_game", "label": Loc.t("menu.new_game")})
			else:
				items.append({"id": "start", "label": Loc.t("menu.start")})
			items.append({"id": "achievements", "label": Loc.t("menu.achievements")})
			items.append({"id": "howto", "label": Loc.t("menu.howto")})
			items.append({"id": "settings", "label": Loc.t("menu.settings")})
			items.append({"id": "quit", "label": Loc.t("menu.quit")})
			return items
		Screen.SETTINGS:
			return [
				{"id": "sfx", "label": Loc.t("set.sfx"), "value": "%d%%" % (Settings.sfx_volume * 10), "adjust": true, "bar": Settings.sfx_volume},
				{"id": "amb", "label": Loc.t("set.amb"), "value": "%d%%" % (Settings.ambience_volume * 10), "adjust": true, "bar": Settings.ambience_volume},
				{"id": "shake", "label": Loc.t("set.shake"), "value": _on_label(Settings.screen_shake), "adjust": true},
				{"id": "fast", "label": Loc.t("set.fast"), "value": _on_label(Settings.fast_anim), "adjust": true},
				{"id": "fullscreen", "label": Loc.t("set.fullscreen"), "value": _on_label(Settings.fullscreen), "adjust": true},
				{"id": "vibration", "label": Loc.t("set.vibration"), "value": _on_label(Settings.vibration), "adjust": true},
				{"id": "language", "label": Loc.t("set.language"), "value": Loc.t("lang." + Settings.language), "adjust": true},
				{"id": "back", "label": Loc.t("menu.back")},
			]
		Screen.HOWTO, Screen.ACHIEVEMENTS, Screen.GOALS:
			return [{"id": "back", "label": Loc.t("menu.back")}]
		Screen.PAUSE:
			return [
				{"id": "resume", "label": Loc.t("menu.resume")},
				{"id": "rebirth", "label": rebirth_label(), "enabled": state.rebirth_block() == "", "rebirth": true},
				{"id": "goals", "label": Loc.t("menu.goals")},
				{"id": "howto", "label": Loc.t("menu.howto")},
				{"id": "achievements", "label": Loc.t("menu.achievements")},
				{"id": "settings", "label": Loc.t("menu.settings")},
				{"id": "title", "label": Loc.t("menu.save_title")},
			]
		Screen.CONFIRM:
			return [{"id": "yes", "label": Loc.t("menu.yes")}, {"id": "no", "label": Loc.t("menu.no")}]
		Screen.ORDER_SELECT:
			var out: Array = []
			for i in range(state.offers.size()):
				out.append({"id": "offer", "index": i, "label": Loc.t("select.take")})
			return out
		Screen.ORDER_DONE:
			return [{"id": "next", "label": Loc.t("done.next_shop")}]
		Screen.REBIRTH:
			var ups: Array = []
			for uid in Balance.UPGRADE_IDS:
				ups.append({"id": "upgrade", "up": uid, "enabled": state.upgrade_block(uid) == ""})
			ups.append({"id": "start_life", "label": Loc.t("rebirth.start")})
			return ups
		Screen.ARRIVAL:
			return [{"id": "arrival_next", "label": Loc.t("hint.continue")}]
		Screen.EVENT:
			if state.event.is_empty():
				return []
			var eid: String = state.event["id"]
			var ea := event_args()
			return [
				{"id": "event_opt", "index": 0, "label": Loc.t("event.%s.opt0" % eid, ea),
					"sub": Loc.t("event.%s.sub0" % eid, ea), "enabled": state.event_option_block(0) == ""},
				{"id": "event_opt", "index": 1, "label": Loc.t("event.%s.opt1" % eid, ea),
					"sub": Loc.t("event.%s.sub1" % eid, ea), "enabled": state.event_option_block(1) == ""},
			]
		Screen.SHOP:
			if shop_replace_id != "":
				var slots: Array = []
				for i in range(state.tools.size()):
					slots.append({"id": "slot", "index": i, "tool": state.tools[i],
						"enabled": state.buy_tool_block(shop_replace_id, i) == ""})
				slots.append({"id": "cancel_replace", "label": Loc.t("shop.cancel")})
				return slots
			var items2: Array = []
			for id in state.shop.get("tools", []):
				var b := state.buy_tool_block(id)
				items2.append({"id": "tool", "tool": id, "enabled": b == "" or b == Loc.t("block.tools_full")})
			items2.append({"id": "reroll", "enabled": state.reroll_block() == ""})
			items2.append({"id": "leave", "label": Loc.t("shop.leave")})
			return items2
		Screen.GAMEOVER:
			return [{"id": "bankrupt_next", "label": Loc.t("over.next")}]
	return []


## 일시 정지 메뉴의 환생 항목 이름: 받을 불씨, 장소를 옮길 수 있으면 그 장소 이름
func rebirth_label() -> String:
	var n := state.rebirth_embers() + state.move_bonus()
	if state.can_move():
		var nid := String(Campaign.location(state.location_index() + 1)["id"])
		return Loc.t("menu.rebirth_move", {"place": Loc.t("loc." + nid), "n": n})
	return Loc.t("menu.rebirth", {"n": n})


# ─── 액션 처리 ───────────────────────────────────────────────
func _on_action(a: String, is_repeat: bool = false) -> void:
	if disconnected:
		if a == "confirm":
			_resume_from_disconnect()
		return
	if busy:
		# 타격 연출 중 버튼을 누르면 연출만 빨리 넘긴다 (다음 타격이 예약되지는 않는다)
		if screen == Screen.FORGE and a in ["confirm", "power", "deliver"]:
			forge_view.skip_strike()
		return
	if input_grace > 0.0 and not a.begins_with("nav"):
		return
	if screen == Screen.FORGE:
		_forge_action(a)
		return
	if screen == Screen.REBIRTH and a.begins_with("nav"):
		_rebirth_nav(a)
		return
	var items := menu_items()
	match a:
		"nav_up":
			if screen == Screen.ORDER_SELECT:
				_move_menu(-1, items, true)
			else:
				_move_menu(-1, items, is_repeat)
		"nav_down":
			if screen == Screen.ORDER_SELECT:
				_move_menu(1, items, true)
			else:
				_move_menu(1, items, is_repeat)
		"nav_left":
			_side(-1, items)
		"nav_right":
			_side(1, items)
		"confirm":
			if items.size() > 0:
				_activate(items[clampi(menu_index, 0, items.size() - 1)])
		"back", "pause":
			_back()
		"power", "deliver":
			pass


func _move_menu(d: int, items: Array, is_repeat: bool) -> void:
	if items.size() <= 1:
		return
	var ni := menu_index + d
	if is_repeat:
		ni = clampi(ni, 0, items.size() - 1)
	else:
		ni = wrapi(ni, 0, items.size())
	if ni != menu_index:
		menu_index = ni
		Sfx.play("ui_move")


## 영구 강화 화면: 5열 × 2줄 카드 + 아래 「새 삶 시작」 버튼 사이를 십자키로 오간다
func _rebirth_nav(a: String) -> void:
	var n := Balance.UPGRADE_IDS.size()
	var i := menu_index
	var ni := i
	match a:
		"nav_left":
			if i < n:
				ni = maxi(0, i - 1)
		"nav_right":
			if i < n:
				ni = mini(n - 1, i + 1)
		"nav_up":
			if i >= n:
				ni = n - REBIRTH_COLS + REBIRTH_COLS / 2
			elif i >= REBIRTH_COLS:
				ni = i - REBIRTH_COLS
		"nav_down":
			if i < n - REBIRTH_COLS:
				ni = i + REBIRTH_COLS
			elif i < n:
				ni = n
	if ni != i:
		menu_index = ni
		Sfx.play("ui_move")


func page_count() -> int:
	return HOWTO_PAGES if screen == Screen.HOWTO else int(ceil(Balance.ACHIEVEMENTS.size() / float(ACH_PER_PAGE)))


func _side(d: int, items: Array) -> void:
	if screen == Screen.HOWTO or screen == Screen.ACHIEVEMENTS:
		var cur := howto_page if screen == Screen.HOWTO else ach_page
		var np := clampi(cur + d, 0, page_count() - 1)
		if np != cur:
			if screen == Screen.HOWTO:
				howto_page = np
			else:
				ach_page = np
			Sfx.play("ui_move")
		return
	if screen in [Screen.CONFIRM, Screen.ORDER_SELECT, Screen.EVENT]:
		_move_menu(d, items, true)
		return
	if items.is_empty():
		return
	var it: Dictionary = items[clampi(menu_index, 0, items.size() - 1)]
	if it.get("adjust", false):
		_adjust(it["id"], d, false)


## 설정 값 조절. wrap=true면 끝에서 처음으로 돈다(확인 버튼으로 조절할 때).
func _adjust(id: String, d: int, wrap: bool) -> void:
	match id:
		"sfx":
			Settings.sfx_volume = _step_value(Settings.sfx_volume, d, 0, 10, wrap)
			Settings.apply()
			Settings.save()
			Sfx.play("strike")
			return
		"amb":
			Settings.ambience_volume = _step_value(Settings.ambience_volume, d, 0, 10, wrap)
			Settings.apply()
			Settings.save()
		"shake":
			Settings.screen_shake = not Settings.screen_shake
			Settings.save()
		"fast":
			Settings.fast_anim = not Settings.fast_anim
			Settings.save()
		"fullscreen":
			_toggle_fullscreen()
		"vibration":
			Settings.vibration = not Settings.vibration
			Settings.save()
			rumble("great")
		"language":
			Settings.cycle_language(d)
	Sfx.play("ui_move")


func _step_value(v: int, d: int, lo: int, hi: int, wrap: bool) -> int:
	var n := v + d
	if wrap:
		return lo if n > hi else (hi if n < lo else n)
	return clampi(n, lo, hi)


func _toggle_fullscreen() -> void:
	Settings.fullscreen = not Settings.fullscreen
	Settings.apply()
	Settings.save()


func _open_sub(s: int) -> void:
	Sfx.play("ui_select")
	return_screen = screen
	return_index = menu_index
	if s == Screen.HOWTO:
		howto_page = 0
	_go(s)


func _confirm(kind: String) -> void:
	Sfx.play("ui_select")
	confirm_kind = kind
	confirm_return = screen
	confirm_return_index = menu_index
	_go(Screen.CONFIRM)


func _activate(it: Dictionary) -> void:
	var id: String = it["id"]
	if it.get("adjust", false):
		_adjust(id, 1, true)
		return
	if not it.get("enabled", true) and not (id in ["tool", "reroll", "slot", "event_opt", "upgrade", "rebirth"]):
		_warn(Loc.t("warn.unavailable"))
		return
	match id:
		"continue":
			Sfx.play("ui_select")
			continue_game()
		"start":
			Sfx.play("ui_select")
			new_game()
		"new_game":
			_confirm("new_game")
		"rebirth":
			var rb := state.rebirth_block()
			if rb != "":
				_warn(rb)
				return
			_confirm("rebirth")
		"upgrade":
			_buy_upgrade(String(it["up"]))
		"start_life":
			_start_life()
		"arrival_next":
			Sfx.play("ui_select")
			_go(Screen.REBIRTH)
		"bankrupt_next":
			Sfx.play("ui_select")
			if bool(state.meta.get("last_rebirth", {}).get("moved", false)):
				Sfx.play("arrive")
				_go(Screen.ARRIVAL)
			else:
				_go(Screen.REBIRTH)
		"howto":
			_open_sub(Screen.HOWTO)
		"settings":
			_open_sub(Screen.SETTINGS)
		"achievements":
			ach_page = 0
			_open_sub(Screen.ACHIEVEMENTS)
		"goals":
			_open_sub(Screen.GOALS)
		"quit":
			_save_all()
			get_tree().quit()
		"back":
			_back()
		"resume":
			Sfx.play("ui_back")
			_go(pause_return)
		"title":
			Sfx.play("ui_select")
			if screen == Screen.PAUSE:
				_save_run()
			_go(Screen.TITLE)
		"yes":
			Sfx.play("ui_select")
			match confirm_kind:
				"new_game":
					new_game()
				"rebirth":
					do_rebirth()
				_:
					_go(Screen.TITLE)
		"no":
			Sfx.play("ui_back")
			_return_from_confirm()
		"offer":
			_accept_offer(int(it["index"]))
		"next":
			Sfx.play("ui_select")
			state.advance_from_done()
			_go_phase()
			# 첫 납품 뒤 한 번: 어디까지 가면 무엇을 받는지, 환생하면 무엇을 살 수 있는지 보여 준다
			if not bool(state.meta.get("goals_seen", false)):
				state.meta["goals_seen"] = true
				_open_sub(Screen.GOALS)
		"event_opt":
			_choose_event(int(it["index"]))
		"tool":
			_shop_tool(String(it["tool"]))
		"slot":
			_shop_replace(int(it["index"]))
		"cancel_replace":
			Sfx.play("ui_back")
			shop_replace_id = ""
			menu_index = 0
		"reroll":
			var r2 := state.reroll_shop()
			if r2["ok"]:
				Sfx.play("shop")
				_after_shop_change()
			else:
				_warn(state.reroll_block())
		"leave":
			Sfx.play("ui_select")
			state.leave_shop()
			_go_phase()


func _back() -> void:
	match screen:
		Screen.SETTINGS, Screen.HOWTO, Screen.ACHIEVEMENTS, Screen.GOALS:
			Sfx.play("ui_back")
			_go(return_screen)
			menu_index = return_index
		Screen.PAUSE:
			Sfx.play("ui_back")
			_go(pause_return)
		Screen.CONFIRM:
			Sfx.play("ui_back")
			_return_from_confirm()
		Screen.SHOP:
			if shop_replace_id != "":
				Sfx.play("ui_back")
				shop_replace_id = ""
				menu_index = 0
			else:
				_open_pause()
		Screen.ORDER_SELECT, Screen.EVENT, Screen.ORDER_DONE:
			_open_pause()
		Screen.REBIRTH:
			var last := Balance.UPGRADE_IDS.size()
			if menu_index != last:
				menu_index = last
				Sfx.play("ui_move")
		Screen.TITLE:
			var last := menu_items().size() - 1
			if menu_index != last:
				menu_index = last
				Sfx.play("ui_move")


## 확인 대화상자를 닫으면 그 대화상자를 연 메뉴 항목으로 포커스를 돌려준다
func _return_from_confirm() -> void:
	_go(confirm_return)
	menu_index = confirm_return_index


func _open_pause() -> void:
	if screen in [Screen.PAUSE, Screen.CONFIRM, Screen.SETTINGS, Screen.HOWTO, Screen.ACHIEVEMENTS, Screen.GOALS]:
		return
	Sfx.play("ui_select")
	pause_return = screen
	_go(Screen.PAUSE)


# ─── 환생 ────────────────────────────────────────────────────
func do_rebirth() -> void:
	var r := state.rebirth(false)
	if not r["ok"]:
		_warn(String(r.get("reason", "")))
		_go(Screen.PAUSE)
		return
	Sfx.play("rebirth")
	_reset_run_view()
	_sync()
	if r["moved"]:
		Sfx.play("arrive")
		_go(Screen.ARRIVAL)
	else:
		_go(Screen.REBIRTH)


func _buy_upgrade(id: String) -> void:
	var block := state.upgrade_block(id)
	if block != "":
		_warn(block)
		return
	var r := state.buy_upgrade(id)
	if r["ok"]:
		Sfx.play("buy")
		Sfx.play("relic")
		_msg(Loc.t("rebirth.bought", {"name": Loc.t("up." + id), "lv": r["level"]}), "info")
		_save_run()
		_sync()


func _start_life() -> void:
	if not state.begin_life():
		return
	Sfx.play("new_blank")
	Profile.begin_run(state, true)
	_reset_run_view()
	_go(Screen.ORDER_SELECT)


# ─── 의뢰·장터·이벤트 ──────────────────────────────────────────
func _accept_offer(i: int) -> void:
	if not state.accept_offer(i):
		return
	Sfx.play("ui_select")
	if _check_bankrupt():
		return
	_on_new_sword(state.last_start)


func _choose_event(opt: int) -> void:
	var block := state.event_option_block(opt)
	if block != "":
		_warn(block)
		return
	var ev := state.event.duplicate(true)
	var r := state.choose_event(opt)
	if not r["ok"]:
		return
	if r.has("win"):
		# 도박: 잠깐 굴린 뒤 결과를 보여 준다
		busy = true
		gamble_anim = {"ev": ev, "r": r, "t": 0.0, "done": false}
		Sfx.play("coin_flip")
		await get_tree().create_timer(GAMBLE_SPIN / anim_speed(), false).timeout
		gamble_anim["done"] = true
		Sfx.play("gamble_win" if r["win"] else "gamble_lose")
		rumble("great" if r["win"] else "break")
		await get_tree().create_timer(GAMBLE_HOLD / anim_speed(), false).timeout
		gamble_anim = {}
		busy = false
	else:
		Sfx.play("buy" if int(r.get("paid", 0)) > 0 else "ui_select")
	_go_phase()
	var key := "event.%s.%s" % [r["id"], ("win" if r["win"] else "lose") if r.has("win") else "done%d" % opt]
	var kind := "info"
	if r.has("win"):
		kind = "great" if r["win"] else "break"
	_msg(Loc.t(key, event_result_args(ev, r)), kind)


func _shop_tool(id: String) -> void:
	var block := state.buy_tool_block(id)
	if block == Loc.t("block.tools_full"):
		Sfx.play("ui_select")
		shop_replace_id = id
		menu_index = 0
		return
	if block != "":
		_warn(block)
		return
	var r := state.buy_tool(id)
	if r["ok"]:
		Sfx.play("buy")
		Sfx.play("relic")
		_msg(Loc.t("shop.bought", {"tool": Loc.t("tool." + id)}), "info")
		_after_shop_change()


func _shop_replace(slot: int) -> void:
	var block := state.buy_tool_block(shop_replace_id, slot)
	if block != "":
		_warn(block)
		return
	var r := state.buy_tool(shop_replace_id, slot)
	if r["ok"]:
		Sfx.play("buy")
		_msg(Loc.t("shop.replaced", {"tool": Loc.t("tool." + String(r["id"])), "old": Loc.t("tool." + String(r["sold"])), "g": _gold(int(r["refund"]))}), "info")
		shop_replace_id = ""
		menu_index = 0
		_after_shop_change()


func _after_shop_change() -> void:
	var n := menu_items().size()
	menu_index = clampi(menu_index, 0, n - 1)
	_save_run()
	_sync()


func _gold(v: int) -> String:
	return Loc.gold(v)


## 이벤트 문구에 넣을 값 (금화는 언어에 맞게 바꿔 넣는다)
func event_args(e: Dictionary = {}) -> Dictionary:
	if e.is_empty():
		e = state.event
	var a := {}
	for k in e:
		a[k] = e[k]
	for k in ["cost", "gold", "bet"]:
		if e.has(k):
			a[k] = Loc.gold(int(e[k]))
	if e.has("bet"):
		a["win"] = Loc.gold(int(e["bet"]) * 2)
	return a


func event_result_args(ev: Dictionary, r: Dictionary) -> Dictionary:
	var a := event_args(ev)
	if r.has("tool"):
		a["tool"] = Loc.t("tool." + String(r["tool"]))
	return a


# ─── 대장간 ──────────────────────────────────────────────────
func _forge_action(a: String) -> void:
	match a:
		"nav_left":
			forge_focus = wrapi(forge_focus - 1, 0, 3)
			Sfx.play("ui_move")
		"nav_right":
			forge_focus = wrapi(forge_focus + 1, 0, 3)
			Sfx.play("ui_move")
		"confirm":
			activate_forge_button(forge_focus)
		"power":
			do_strike(true)
		"deliver":
			do_deliver()
		"back", "pause":
			_open_pause()


func activate_forge_button(i: int) -> void:
	match i:
		0:
			do_strike(false)
		1:
			do_strike(true)
		2:
			do_deliver()


func do_strike(power: bool = false) -> void:
	if busy or screen != Screen.FORGE:
		return
	if not state.can_strike(power):
		_warn(state.strike_block_reason(power))
		_check_bankrupt()
		return
	busy = true
	strike_counter += 1
	strike_speed_now = strike_speed()
	var snap := GameState.new()
	snap.from_dict(state.to_dict())
	var r := state.strike(power, debug_next_roll)
	snap.gold -= int(r.get("cost", 0))           # 비용은 바로 나가고, 결과(단계·콤보·보상)는 판정 순간에 바뀐다
	pre_strike = snap
	debug_next_roll = -1
	last_strike = r
	strike_anim_t = 0.0
	_msg("", "")
	_save_run()
	forge_view.play_strike(r, strike_speed_now)
	await forge_view.strike_finished
	pre_strike = null
	busy = false
	input_grace = maxf(input_grace, POST_STRIKE_GRACE)
	_after_strike(r)
	strike_completed.emit(r)


func _after_strike(r: Dictionary) -> void:
	var from: int = r["from"]
	var to: int = r["to"]
	match String(r["effective"]):
		"great":
			_msg(Loc.t("msg.jackpot" if r["power"] else "msg.great", {"from": from, "to": to}), "great")
		"success":
			_msg(Loc.t("msg.success", {"from": from, "to": to}), "success")
		"hold":
			_msg(Loc.t("msg.guarded" if r["guarded"] else "msg.hold", {"lv": to}), "guarded" if r["guarded"] else "hold")
		"revive":
			_msg(Loc.t("msg.revived", {"from": from, "to": to}), "guarded")
		"break":
			_msg(Loc.t("msg.break", {"lv": from, "g": Loc.gold(state.blank_gold_cost())}), "break")
	# 장소 목표 달성 (마을 +15 → 항구 / 항구 +18 → 왕성 / 왕성 +20 → 전설)
	match String(r.get("goal", "")):
		"count":
			Sfx.play("achievement")
			var nid2 := String(Campaign.location(state.location_index() + 1)["id"])
			_msg(Loc.t("msg.goal_count", {"lv": state.location_goal(), "have": state.goal_progress(),
				"n": state.location_goal_count(), "place": Loc.t("loc." + nid2)}), "great")
		"move":
			Sfx.play("achievement")
			var nid := String(Campaign.location(state.location_index() + 1)["id"])
			_msg(Loc.t("msg.goal_move", {"place": Loc.t("loc." + nid)}), "great")
		"legend":
			Sfx.play("achievement")
			_msg(Loc.t("msg.legend"), "great")
	_sync()
	if _check_bankrupt():
		return
	if not state.has_sword():
		_new_blade()


func do_deliver() -> void:
	if busy or screen != Screen.FORGE:
		return
	if not state.can_deliver():
		_warn(state.deliver_block_reason())
		return
	busy = true
	state.deliver()
	Sfx.play("coin")
	forge_view.play_deliver()
	await get_tree().create_timer(0.75 / anim_speed(), false).timeout
	busy = false
	Sfx.play("fanfare")
	_msg("", "")
	_go(Screen.ORDER_DONE)


## 검이 없으면 새 검을 올린다 (부서진 뒤 · 이어하기). 돈이 모자라면 파산.
func _new_blade() -> void:
	if _check_bankrupt():
		return
	var r := state.start_sword()
	if not r["ok"]:
		_check_bankrupt()
		return
	_on_new_sword(r)


func _on_new_sword(r: Dictionary) -> void:
	Sfx.play("new_blank")
	forge_view.play_new_sword()
	forge_focus = 0
	if screen != Screen.FORGE:
		_go(Screen.FORGE)
	else:
		_save_run()
	if int(r.get("bonus_levels", 0)) > 0:
		_msg(Loc.t("msg.bonus_levels", {"n": r["bonus_levels"]}), "great")
	elif not message_kind in ["break"]:
		_msg("", "")
	_check_bankrupt()


## 파산하면 그 자리에서 강제로 환생한다 (불씨는 조금 덜 받는다)
func _check_bankrupt() -> bool:
	state._update_bankrupt()
	if state.bankrupt and state.phase in ["blank", "forge"]:
		Sfx.play("fail")
		var fresh := Profile.on_bankrupt(state)
		for id in fresh:
			toasts.append({"id": id, "t": 0.0})
			run_achievements.append(id)
		state.rebirth(true)
		_go(Screen.GAMEOVER)
		return true
	return false


func new_game() -> void:
	var sd := forced_seed if forced_seed >= 0 else int(Time.get_ticks_usec() % 2147483647) ^ randi()
	state = GameState.new()
	state.new_game(absi(sd), Profile.unlocked_tools())
	Profile.begin_run(state, true)
	_reset_run_view()
	_go(Screen.ORDER_SELECT)


func continue_game() -> bool:
	var gs := GameState.new()
	if not RunSave.load_into(gs, Settings.persist):
		RunSave.clear(Settings.persist)
		has_save = false
		_warn(Loc.t("warn.save_broken"))
		return false
	state = gs
	Profile.begin_run(state, false)
	_reset_run_view()
	_go_phase()
	return true


func _reset_run_view() -> void:
	forge_view.reset()
	last_strike = {}
	strike_counter = 0
	run_achievements = []
	shop_replace_id = ""
	gamble_anim = {}
	forge_focus = 0
	_msg("", "")


func _msg(text: String, kind: String) -> void:
	message = text
	message_kind = kind
	message_time = 0.0
	message_screen = screen


func _warn(text: String) -> void:
	Sfx.play("warn")
	_msg(text, "warn")


# ─── 마우스 ──────────────────────────────────────────────────
func _mouse_hover(pos: Vector2) -> void:
	if disconnected or busy:
		return
	var r := hud.region_at(pos)
	if r.is_empty():
		return
	match r["kind"]:
		"menu", "adjust":
			if screen != Screen.FORGE and menu_index != r["index"]:
				menu_index = r["index"]
				Sfx.play("ui_move")
		"forge":
			if forge_focus != r["index"]:
				forge_focus = r["index"]
				Sfx.play("ui_move")


func _mouse_click(pos: Vector2) -> void:
	if disconnected:
		_resume_from_disconnect()
		return
	if busy:
		if screen == Screen.FORGE:
			forge_view.skip_strike()
		return
	if input_grace > 0.0:
		return
	var r := hud.region_at(pos)
	if r.is_empty():
		return
	match r["kind"]:
		"menu":
			menu_index = r["index"]
			_on_action("confirm")
		"adjust":
			menu_index = r["index"]
			var items := menu_items()
			if menu_index < items.size():
				_adjust(items[menu_index]["id"], r["dir"], false)
		"forge":
			forge_focus = r["index"]
			activate_forge_button(forge_focus)
		"page":
			_side(r["dir"], [])


func _mouse_wheel(pos: Vector2, d: int) -> void:
	if disconnected or busy:
		return
	if screen in [Screen.HOWTO, Screen.ACHIEVEMENTS]:
		_side(-d, [])
		return
	var r := hud.region_at(pos)
	if r.is_empty() or not (r["kind"] in ["menu", "adjust"]):
		return
	var items := menu_items()
	var idx: int = r["index"]
	if idx < items.size() and items[idx].get("adjust", false) and items[idx]["id"] in ["sfx", "amb"]:
		menu_index = idx
		_adjust(items[idx]["id"], d, false)


## 게임패드 진동 (마지막으로 쓴 장치가 패드일 때만). 결과마다 세기를 다르게 한다.
var last_rumble := ""


func rumble(kind: String) -> void:
	last_rumble = kind
	if not Settings.vibration or active_joy < 0 or not (device_style in ["xbox", "ps", "nintendo", "generic"]):
		return
	var spec: Array = {
		"strike": [0.3, 0.0, 0.07], "success": [0.35, 0.1, 0.12], "great": [0.55, 0.65, 0.35],
		"hold": [0.15, 0.0, 0.06], "break": [0.6, 1.0, 0.5], "guard": [0.45, 0.5, 0.25],
		"tap": [0.12, 0.0, 0.04], "slam": [0.7, 0.8, 0.3], "fever": [0.5, 0.6, 0.45],
	}.get(kind, [0.3, 0.0, 0.08])
	Input.start_joy_vibration(active_joy, spec[0], spec[1], spec[2])


# ─── HUD 보조 ────────────────────────────────────────────────
func button_label(action: String) -> String:
	match device_style:
		"keyboard":
			return {"confirm": "Space", "back": "Esc", "power": "Q", "deliver": "E", "pause": "P"}.get(action, action)
		"mouse":
			return {"confirm": Loc.t("btn.click"), "back": Loc.t("btn.rclick"), "power": "Q", "deliver": "E", "pause": "Esc"}.get(action, action)
		"ps":
			return {"confirm": "×", "back": "○", "power": "□", "deliver": "△", "pause": "OPTIONS"}.get(action, action)
		"nintendo":
			return {"confirm": "B", "back": "A", "power": "Y", "deliver": "X", "pause": "+"}.get(action, action)
	return {"confirm": "A", "back": "B", "power": "X", "deliver": "Y", "pause": "Menu"}.get(action, action)


## 첫 삶의 첫 피버에만 화면 위에 한 줄 도움말
func tutorial_tip() -> String:
	if not state.has_sword() or screen != Screen.FORGE or busy:
		return ""
	if state.in_fever() and int(state.meta.get("rebirths", 0)) == 0 and int(state.stats.get("fevers", 0)) <= 1:
		return Loc.t("tip.fever", {"b": int(round((1.0 - Balance.FEVER_BREAK_MUL) * 100))})
	return ""


## 처음 하는 사람 안내 (첫 삶의 첫 주문): 화면을 어둡게 하고 눌러야 할 곳만 밝힌다.
## {"target": strike|power|deliver|odds, "text": 짧은 글, "action": 버튼 그림} · 안내가 없으면 빈 사전
func coach_step() -> Dictionary:
	if not state.is_tutorial() or not state.has_sword() or screen != Screen.FORGE or busy:
		return {}
	var strikes := int(state.stats["strikes"])
	if state.can_deliver():
		return {"target": "deliver", "text": Loc.t("coach.deliver"), "action": "deliver"}
	match strikes:
		0:
			return {"target": "strike", "text": Loc.t("coach.strike"), "action": "confirm"}
		1:
			return {"target": "odds", "text": Loc.t("coach.odds"), "action": ""}
		2:
			return {"target": "power", "text": Loc.t("coach.power"), "action": "power"}
	return {}
