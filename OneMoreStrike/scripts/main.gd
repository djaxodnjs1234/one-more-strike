## 화면 흐름·입력 처리.
## 타이틀 → 의뢰 선택 → 새 검 → 대장간 → 납품 → (장 완료) → (이벤트) → 장터 → 의뢰 선택 … → 엔딩 / 파산
## 입력: 게임패드(기본) · 키보드 · 마우스(올리면 선택, 클릭 실행, 우클릭 뒤로)
class_name Main
extends Node

enum Screen {
	TITLE, SETTINGS, HOWTO, ACHIEVEMENTS, ORDER_SELECT, BLANK, FORGE, PAUSE, CONFIRM,
	ORDER_DONE, CHAPTER_CLEAR, EVENT, SHOP, ENDING, GAMEOVER,
}

const GAME_ACTIONS := ["confirm", "back", "quench", "deliver", "pause"]
const NAV_ACTIONS := ["nav_left", "nav_right", "nav_up", "nav_down"]
const REPEAT_DELAY := 0.38
const REPEAT_RATE := 0.09
const SCREEN_INPUT_GRACE := 0.22
const HOWTO_PAGES := 5
const ACH_PER_PAGE := 8
const TOAST_TIME := 4.2
const GAMEPLAY_SCREENS := [Screen.ORDER_SELECT, Screen.BLANK, Screen.FORGE, Screen.ORDER_DONE,
	Screen.CHAPTER_CLEAR, Screen.EVENT, Screen.SHOP]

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
var strike_anim_t := 0.0
var blank_preforge := 0
var blank_guard := false
var confirm_kind := ""
var new_record := false
var has_save := false
var shop_replace_id := ""        # 도구함이 가득 찼을 때 교체할 도구를 고르는 중
var toasts: Array = []           # 도전과제 달성 알림 [{id, t}]
var run_achievements: Array = [] # 이번 판에 달성한 도전과제
var strike_counter := 0          # 실제로 실행된 타격 수 (중복 입력 테스트용)
var forced_seed := -1
var debug_next_roll := -1        # 자동 테스트·캡처 전용: 다음 타격 판정값 지정
var test_speed := 1.0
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


func anim_speed() -> float:
	return Settings.anim_speed() * test_speed


# ─── 매 프레임 ───────────────────────────────────────────────
func _process(delta: float) -> void:
	input_grace = maxf(0.0, input_grace - delta)
	message_time += delta
	if busy:
		strike_anim_t += delta * anim_speed()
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
	if screen in [Screen.SETTINGS, Screen.HOWTO, Screen.ACHIEVEMENTS]:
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
	if screen in GAMEPLAY_SCREENS or screen in [Screen.PAUSE, Screen.CONFIRM, Screen.SETTINGS, Screen.HOWTO, Screen.ACHIEVEMENTS]:
		if state.phase in ["select", "blank", "forge", "done", "chapter", "event", "shop"] and not state.bankrupt:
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
	if s in GAMEPLAY_SCREENS:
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
			_open_blank()
		"forge":
			_go(Screen.FORGE)
		"done":
			_go(Screen.ORDER_DONE)
		"chapter":
			Sfx.play("chapter")
			_go(Screen.CHAPTER_CLEAR)
		"event":
			Sfx.play("event")
			_go(Screen.EVENT)
		"shop":
			shop_replace_id = ""
			Sfx.play("shop")
			_go(Screen.SHOP)
		"finished":
			_enter_ending()
		_:
			_go(Screen.TITLE)


func _default_index(s: int) -> int:
	match s:
		Screen.BLANK:
			return 2
		Screen.CONFIRM:
			return 1
	return 0


func _save_run() -> void:
	if state.finished or state.bankrupt:
		return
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
			items.append({"id": "campaign", "label": Loc.t("menu.campaign")})
			var eu := Profile.endless_unlocked()
			items.append({"id": "endless", "label": Loc.t("menu.endless"), "enabled": eu, "locked": not eu})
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
		Screen.HOWTO, Screen.ACHIEVEMENTS:
			return [{"id": "back", "label": Loc.t("menu.back")}]
		Screen.PAUSE:
			return [
				{"id": "resume", "label": Loc.t("menu.resume")},
				{"id": "howto", "label": Loc.t("menu.howto")},
				{"id": "achievements", "label": Loc.t("menu.achievements")},
				{"id": "settings", "label": Loc.t("menu.settings")},
				{"id": "restart", "label": Loc.t("menu.restart")},
				{"id": "title", "label": Loc.t("menu.save_title")},
			]
		Screen.CONFIRM:
			return [{"id": "yes", "label": Loc.t("menu.yes")}, {"id": "no", "label": Loc.t("menu.no")}]
		Screen.ORDER_SELECT:
			var out: Array = []
			for i in range(state.offers.size()):
				out.append({"id": "offer", "index": i, "label": Loc.t("select.take")})
			return out
		Screen.BLANK:
			var sid := state.order_sword_id()
			var start_ok := state.can_start_sword(blank_preforge, blank_guard)
			return [
				{"id": "preforge", "label": Loc.t("blank.preforge"), "value": "+%d" % blank_preforge,
					"note": Loc.t("blank.preforge_note", {"n": ForgeRules.melt_cost(sid, state.mods())}), "adjust": true,
					"enabled": state.can_start_sword(1, false) or blank_preforge > 0},
				{"id": "guard", "label": Loc.t("blank.guard"), "value": Loc.t("menu.yes") if blank_guard else Loc.t("menu.no"),
					"note": Loc.t("blank.guard_note", {"n": Balance.GUARD_SCRAP_COST}), "adjust": true,
					"enabled": blank_guard or state.can_start_sword(blank_preforge, true)},
				{"id": "start", "label": Loc.t("blank.start"), "enabled": start_ok},
			]
		Screen.ORDER_DONE:
			var nxt := "done.next_shop"
			if state.finished:
				nxt = "done.next_ending"
			elif state.last_delivery.get("chapter_done", false):
				nxt = "done.next_chapter"
			return [{"id": "next", "label": Loc.t(nxt)}]
		Screen.CHAPTER_CLEAR:
			return [{"id": "next_chapter", "label": Loc.t("chapter.next")}]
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
			items2.append({"id": "scrap", "enabled": state.scrap_bundle_block() == ""})
			items2.append({"id": "reroll", "enabled": state.reroll_block() == ""})
			items2.append({"id": "leave", "label": Loc.t("shop.leave")})
			return items2
		Screen.ENDING:
			var e: Array = [{"id": "campaign", "label": Loc.t("menu.new_campaign")}]
			if Profile.endless_unlocked():
				e.append({"id": "endless", "label": Loc.t("menu.endless")})
			e.append({"id": "title", "label": Loc.t("menu.title")})
			return e
		Screen.GAMEOVER:
			return [{"id": "retry", "label": Loc.t("menu.retry")}, {"id": "title", "label": Loc.t("menu.title")}]
	return []


# ─── 액션 처리 ───────────────────────────────────────────────
func _on_action(a: String, is_repeat: bool = false) -> void:
	if disconnected:
		if a == "confirm":
			_resume_from_disconnect()
		return
	if busy:
		return
	if input_grace > 0.0 and not a.begins_with("nav"):
		return
	if screen == Screen.FORGE:
		_forge_action(a)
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
		"quench", "deliver":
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
	if screen in [Screen.CONFIRM, Screen.ORDER_SELECT, Screen.EVENT, Screen.ENDING]:
		_move_menu(d, items, true)
		return
	if items.is_empty():
		return
	var it: Dictionary = items[clampi(menu_index, 0, items.size() - 1)]
	if it.get("adjust", false):
		_adjust(it["id"], d, false)


## 설정·새 검 옵션 값 조절. wrap=true면 끝에서 처음으로 돈다(확인 버튼으로 조절할 때).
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
		"preforge":
			var mx := state.max_preforge()
			var np := _step_value(blank_preforge, d, 0, mx, wrap)
			# 살 수 없는 단계는 건너뛴다
			while np > 0 and not state.can_start_sword(np, blank_guard):
				np = 0 if (wrap or d > 0) else np - 1
			if np == blank_preforge and d > 0:
				_warn(Loc.t("warn.no_scrap_have", {"n": state.scrap}))
				return
			blank_preforge = np
		"guard":
			if not blank_guard and not state.can_start_sword(blank_preforge, true):
				_warn(Loc.t("warn.no_scrap_guard", {"n": Balance.GUARD_SCRAP_COST}))
				return
			blank_guard = not blank_guard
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
	if not it.get("enabled", true) and not (id in ["start", "tool", "scrap", "reroll", "slot", "event_opt", "endless"]):
		_warn(Loc.t("warn.unavailable"))
		return
	match id:
		"continue":
			Sfx.play("ui_select")
			continue_game()
		"campaign":
			if has_save and screen == Screen.TITLE:
				_confirm("new_campaign")
			else:
				Sfx.play("ui_select")
				new_game("campaign")
		"endless":
			if not Profile.endless_unlocked():
				_warn(Loc.t("warn.endless_locked"))
				return
			if has_save and screen == Screen.TITLE:
				_confirm("new_endless")
			else:
				Sfx.play("ui_select")
				new_game("endless")
		"retry":
			Sfx.play("ui_select")
			new_game(state.mode)
		"howto":
			_open_sub(Screen.HOWTO)
		"settings":
			_open_sub(Screen.SETTINGS)
		"achievements":
			ach_page = 0
			_open_sub(Screen.ACHIEVEMENTS)
		"quit":
			_save_all()
			get_tree().quit()
		"back":
			_back()
		"resume":
			Sfx.play("ui_back")
			_go(pause_return)
		"restart":
			_confirm("restart")
		"title":
			Sfx.play("ui_select")
			if screen == Screen.PAUSE:
				_save_run()
			_go(Screen.TITLE)
		"yes":
			Sfx.play("ui_select")
			match confirm_kind:
				"restart":
					new_game(state.mode)
				"new_campaign":
					new_game("campaign")
				"new_endless":
					new_game("endless")
				_:
					_go(Screen.TITLE)
		"no":
			Sfx.play("ui_back")
			_return_from_confirm()
		"offer":
			_accept_offer(int(it["index"]))
		"start":
			_do_start_sword()
		"next":
			Sfx.play("ui_select")
			state.advance_from_done()
			_go_phase()
		"next_chapter":
			Sfx.play("ui_select")
			state.advance_from_chapter()
			_go_phase()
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
		"scrap":
			var r := state.buy_scrap_bundle()
			if r["ok"]:
				Sfx.play("buy")
				_msg(Loc.t("shop.bought_scrap", {"n": Balance.SCRAP_BUNDLE_SCRAP}), "info")
				_after_shop_change()
			else:
				_warn(state.scrap_bundle_block())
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
		Screen.SETTINGS, Screen.HOWTO, Screen.ACHIEVEMENTS:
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
		Screen.ORDER_SELECT, Screen.BLANK, Screen.EVENT, Screen.ORDER_DONE, Screen.CHAPTER_CLEAR:
			_open_pause()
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
	if screen in [Screen.PAUSE, Screen.CONFIRM, Screen.SETTINGS, Screen.HOWTO, Screen.ACHIEVEMENTS]:
		return
	Sfx.play("ui_select")
	pause_return = screen
	_go(Screen.PAUSE)


# ─── 의뢰·장터·이벤트 ──────────────────────────────────────────
func _accept_offer(i: int) -> void:
	if not state.accept_offer(i):
		return
	Sfx.play("ui_select")
	_open_blank()


func _choose_event(opt: int) -> void:
	var block := state.event_option_block(opt)
	if block != "":
		_warn(block)
		return
	var r := state.choose_event(opt)
	if not r["ok"]:
		return
	Sfx.play("buy" if opt == 0 else "ui_select")
	_go_phase()
	_msg(Loc.t("event.%s.done%d" % [r["id"], opt]), "info")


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


## 이벤트 문구에 넣을 값 (금화·도구 이름은 언어에 맞게 바꿔 넣는다)
func event_args() -> Dictionary:
	var e := state.event
	var a := {}
	for k in e:
		a[k] = e[k]
	if e.has("cost"):
		a["cost"] = Loc.gold(int(e["cost"]))
	if e.has("gold"):
		a["gold"] = Loc.gold(int(e["gold"]))
	if e.has("tool"):
		a["tool"] = Loc.t("tool." + String(e["tool"]))
		a["tool_desc"] = Loc.t("tool.%s.desc" % e["tool"])
	if e.has("reward_mul"):
		a["pct"] = int(round((float(e["reward_mul"]) - 1.0) * 100))
	if e.has("strike_mul"):
		a["pct"] = int(round((1.0 - float(e["strike_mul"])) * 100))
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
		"quench":
			do_quench()
		"deliver":
			do_deliver()
		"back", "pause":
			_open_pause()


func activate_forge_button(i: int) -> void:
	match i:
		0:
			do_strike()
		1:
			do_quench()
		2:
			do_deliver()


func do_strike() -> void:
	if busy or screen != Screen.FORGE:
		return
	if not state.can_strike():
		_warn(state.strike_block_reason())
		_check_bankrupt()
		return
	busy = true
	strike_counter += 1
	var r := state.strike(debug_next_roll)
	debug_next_roll = -1
	last_strike = r
	strike_anim_t = 0.0
	_save_run()
	forge_view.play_strike(r, anim_speed())
	await forge_view.strike_finished
	busy = false
	_after_strike(r)
	strike_completed.emit(r)


func _after_strike(r: Dictionary) -> void:
	var from: int = r["from"]
	var to: int = r["to"]
	var sold := ""
	if int(r.get("scrap_sold", 0)) > 0:
		sold = Loc.t("msg.auto_sold", {"n": r["scrap_sold"]})
	if r["guarded"]:
		_msg(Loc.t("msg.guarded", {"lv": to}) + sold, "guarded")
	else:
		match r["outcome"]:
			"great":
				_msg(Loc.t("msg.great", {"from": from, "to": to}) + sold, "great")
			"success":
				var st := ""
				if int(r.get("streak", 0)) >= 3:
					st = Loc.t("msg.streak", {"n": r["streak"]})
				_msg(Loc.t("msg.success", {"from": from, "to": to}) + st + sold, "success")
			"hold":
				_msg(Loc.t("msg.hold", {"lv": to}) + sold, "hold")
			"break":
				_msg(Loc.t("msg.break", {"sword": Loc.t("sword." + String(r["sword_id"])), "lv": from, "n": r["scrap_gain"]}) + sold, "break")
	_sync()
	if _check_bankrupt():
		return
	if not state.has_sword():
		_open_blank()


func do_quench() -> void:
	if busy or screen != Screen.FORGE:
		return
	if not state.has_sword():
		return
	if not state.can_quench():
		_warn(Loc.t("warn.already_cold"))
		return
	var r := state.quench()
	Sfx.play("quench", 0.05)
	forge_view.play_quench(r["from"], r["to"])
	var z := ForgeRules.heat_zone(r["to"])
	_msg(Loc.t("msg.quench", {"from": r["from"], "to": r["to"], "zone": ForgeRules.heat_zone_name(z)}), "quench")
	_save_run()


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


func _open_blank() -> void:
	if _check_bankrupt():
		return
	blank_preforge = 0
	blank_guard = false
	_go(Screen.BLANK)


func _do_start_sword() -> void:
	if not state.can_start_sword(blank_preforge, blank_guard):
		_warn(state.blank_block_reason(blank_preforge, blank_guard))
		return
	var r := state.start_sword(blank_preforge, blank_guard)
	Sfx.play("new_blank")
	forge_view.play_new_sword()
	forge_focus = 0
	var extra := ""
	if int(r["bonus_levels"]) > 0:
		extra += Loc.t("msg.bonus_levels", {"n": r["bonus_levels"]})
	if int(r["free_guard"]) > 0:
		extra += Loc.t("msg.free_guard")
	if int(r["scrap_sold"]) > 0:
		extra += Loc.t("msg.auto_sold", {"n": r["scrap_sold"]})
	_msg(Loc.t("msg.new_sword", {"sword": Loc.t("sword." + state.sword_id), "lv": state.level}) + extra, "info")
	_go(Screen.FORGE)
	_check_bankrupt()


func _check_bankrupt() -> bool:
	state._update_bankrupt()
	if state.bankrupt and not state.finished:
		Sfx.play("fail")
		var fresh := Profile.on_bankrupt(state)
		for id in fresh:
			toasts.append({"id": id, "t": 0.0})
			run_achievements.append(id)
		RunSave.clear(Settings.persist)
		has_save = false
		_go(Screen.GAMEOVER)
		return true
	return false


func new_game(mode: String = "campaign") -> void:
	var sd := forced_seed if forced_seed >= 0 else int(Time.get_ticks_usec() % 2147483647) ^ randi()
	state = GameState.new()
	state.new_game(absi(sd), mode, Profile.unlocked_tools())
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
	new_record = false
	run_achievements = []
	shop_replace_id = ""
	forge_focus = 0
	_msg("", "")


func _enter_ending() -> void:
	new_record = Profile.record_clear(state)
	_sync()
	RunSave.clear(Settings.persist)
	has_save = false
	Sfx.play("ending")
	_go(Screen.ENDING)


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
	if busy or input_grace > 0.0:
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
	if idx < items.size() and items[idx].get("adjust", false) and items[idx]["id"] in ["sfx", "amb", "preforge"]:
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
	}.get(kind, [0.3, 0.0, 0.08])
	Input.start_joy_vibration(active_joy, spec[0], spec[1], spec[2])


# ─── HUD 보조 ────────────────────────────────────────────────
func button_label(action: String) -> String:
	match device_style:
		"keyboard":
			return {"confirm": "Space", "back": "Esc", "quench": "Q", "deliver": "E", "pause": "P"}.get(action, action)
		"mouse":
			return {"confirm": Loc.t("btn.click"), "back": Loc.t("btn.rclick"), "quench": "Q", "deliver": "E", "pause": "Esc"}.get(action, action)
		"ps":
			return {"confirm": "×", "back": "○", "quench": "□", "deliver": "△", "pause": "OPTIONS"}.get(action, action)
		"nintendo":
			return {"confirm": "B", "back": "A", "quench": "Y", "deliver": "X", "pause": "+"}.get(action, action)
	return {"confirm": "A", "back": "B", "quench": "X", "deliver": "Y", "pause": "Menu"}.get(action, action)


func tutorial_tip() -> String:
	if not state.is_tutorial() or not state.has_sword() or screen != Screen.FORGE:
		return ""
	var mouse := device_style == "mouse"
	if state.stats["strikes"] == 0:
		if mouse:
			return Loc.t("tip.first_strike_mouse")
		return Loc.t("tip.first_strike", {"btn": button_label("confirm")})
	if state.can_deliver():
		return Loc.t("tip.deliver_mouse") if mouse else Loc.t("tip.deliver", {"btn": button_label("deliver")})
	var z := ForgeRules.heat_zone(state.heat)
	if z == "hot":
		return Loc.t("tip.hot_mouse") if mouse else Loc.t("tip.hot", {"btn": button_label("quench")})
	if z == "cold":
		return Loc.t("tip.cold")
	if int(state.stats["strikes"]) <= 2:
		return Loc.t("tip.goal", {"lv": state.order["min_level"]})
	return Loc.t("tip.objective")
