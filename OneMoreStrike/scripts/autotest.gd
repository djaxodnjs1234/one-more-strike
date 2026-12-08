## 자동 통합 테스트 / 화면 캡처 투어.
## 실제 입력 이벤트(게임패드 버튼·스틱, 키보드, 마우스)를 Input.parse_input_event로 엔진에 넣어
## 사람이 조작하는 것과 같은 경로로 화면 흐름 전체를 검증한다.
##   godot --headless --path . -- --autotest --seed=12345 --report=user://autotest.json
##   (캡처) godot --path . -- --capture=/절대/경로 --seed=7 [--lang=en]
extends Node

var main: Main
var passed := 0
var failed := 0
var log_lines: PackedStringArray = []
var capture_dir := ""
var _shot := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	capture_dir = String(main.user_args.get("capture", ""))
	if capture_dir == "1":
		capture_dir = ""
	Engine.max_fps = 120
	main.test_speed = 1.0 if capture_dir != "" else 8.0
	_run.call_deferred()


func _run() -> void:
	if capture_dir != "":
		await _capture_tour()
	else:
		await _full_flow()
	_finish()


# ─── 보조 ────────────────────────────────────────────────────
func check(cond: bool, msg: String) -> void:
	if cond:
		passed += 1
		log_lines.append("PASS  " + msg)
	else:
		failed += 1
		log_lines.append("FAIL  " + msg)
		printerr("AUTOTEST FAIL: " + msg)


func frames(n: int) -> void:
	for i in range(n):
		await get_tree().process_frame


func wait_idle(limit: int = 2000) -> void:
	await frames(2)                                  # 방금 넣은 입력이 처리될 틈을 준다
	var n := 0
	while (main.busy or main.forge_view.is_animating()) and n < limit:
		await get_tree().process_frame
		n += 1
	await frames(2)


func wait_grace() -> void:
	var n := 0
	while main.input_grace > 0.0 and n < 600:
		await get_tree().process_frame
		n += 1


func wait_screen(s: int, limit: int = 1500) -> bool:
	var n := 0
	while main.screen != s and n < limit:
		await get_tree().process_frame
		n += 1
	return main.screen == s


func pad(btn: int, pressed: bool, device: int = 0) -> void:
	var e := InputEventJoypadButton.new()
	e.device = device
	e.button_index = btn
	e.pressed = pressed
	e.pressure = 1.0 if pressed else 0.0
	Input.parse_input_event(e)


func axis(ax: int, value: float, device: int = 0) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = device
	e.axis = ax
	e.axis_value = value
	Input.parse_input_event(e)


func key(k: int, pressed: bool, echo: bool = false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = pressed
	e.echo = echo
	Input.parse_input_event(e)


## 화면(1280×720) 좌표 → 실제 창 좌표. 엔진이 다시 화면 좌표로 바꿔 _input에 전달한다.
func to_window(pos: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * pos


func mouse_move(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = to_window(pos)
	e.global_position = e.position
	e.relative = Vector2(3, 3)
	Input.parse_input_event(e)


func mouse_click(pos: Vector2, btn: int = MOUSE_BUTTON_LEFT) -> void:
	mouse_move(pos)
	await frames(2)
	for pressed in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = to_window(pos)
		e.global_position = e.position
		e.button_index = btn
		e.pressed = pressed
		Input.parse_input_event(e)
		await frames(2)


func tap(btn: int) -> void:
	await wait_grace()
	pad(btn, true)
	await frames(2)
	pad(btn, false)
	await frames(2)


func tap_key(k: int) -> void:
	await wait_grace()
	key(k, true)
	await frames(2)
	key(k, false)
	await frames(2)


func region_center(kind: String, index: int) -> Vector2:
	await frames(2)
	for r in main.hud.regions:
		if r["kind"] == kind and r["index"] == index:
			return (r["rect"] as Rect2).get_center()
	return Vector2(-100, -100)


func item_index(id: String) -> int:
	var items := main.menu_items()
	for i in range(items.size()):
		if items[i]["id"] == id:
			return i
	return -1


## 세로 메뉴에서 id 항목까지 십자키로 이동
func pad_to(id: String) -> void:
	var target := item_index(id)
	var guard := 0
	while main.menu_index != target and guard < 20:
		guard += 1
		await tap(JOY_BUTTON_DPAD_DOWN if main.menu_index < target else JOY_BUTTON_DPAD_UP)


func shot(name: String) -> void:
	if capture_dir == "":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	_shot += 1
	var path := "%s/%02d_%s.png" % [capture_dir, _shot, name]
	img.save_png(path)
	log_lines.append("SHOT  " + path)


## 한 번 타격하고 끝날 때까지 기다린다 (패드 A). roll ≥ 0이면 판정값 지정
func strike_pad(roll: int = -1) -> void:
	await wait_grace()
	main.debug_next_roll = roll
	await tap(JOY_BUTTON_A)
	await wait_idle()


## 판정이 드러날 때까지 기다린 뒤 extra초 더 (캡처용)
func wait_reveal(extra: float = 0.0) -> void:
	var n := 0
	while main.busy and not main.forge_view._reveal_done and n < 2000:
		await get_tree().process_frame
		n += 1
	if extra > 0.0:
		await get_tree().create_timer(extra).timeout


## 현재 주문을 납품 가능할 때까지 강화한다. sure=true면 판정값을 성공 구간(100)으로 지정해 빨리 진행한다.
func forge_until_deliverable(extra: int = 0, sure: bool = false, limit: int = 4000) -> void:
	var n := 0
	while n < limit:
		n += 1
		await wait_idle()
		if main.screen != Main.Screen.FORGE:
			return
		var gs := main.state
		var need: int = int(gs.order["min_level"]) + extra
		if gs.can_deliver() and (gs.level >= need or not gs.can_strike()):
			return
		await strike_pad(100 if sure else -1)


## 강타 (패드 X)
func strike_pad_power(roll: int = -1) -> void:
	await wait_grace()
	main.debug_next_roll = roll
	await tap(JOY_BUTTON_X)
	await wait_idle()


## 납품 완료 → (이벤트) → 장터 → 의뢰 선택까지 패드로 넘어간다
func advance_to_select() -> void:
	var S := Main.Screen
	var guard := 0
	while main.screen != S.ORDER_SELECT and guard < 30:
		guard += 1
		match main.screen:
			S.ORDER_DONE:
				await tap(JOY_BUTTON_A)
			S.EVENT:
				if main.state.event_option_block(0) != "":
					await tap(JOY_BUTTON_DPAD_DOWN)
				await tap(JOY_BUTTON_A)
			S.SHOP:
				if main.shop_replace_id != "":
					await tap(JOY_BUTTON_B)
				await tap(JOY_BUTTON_DPAD_UP)          # 첫 항목에서 위 → 마지막(장터 나가기)
				await tap(JOY_BUTTON_A)
			_:
				return
		await frames(4)


## 의뢰 하나를 받아서 납품까지 (패드)
func play_order(sure: bool = true) -> void:
	await tap(JOY_BUTTON_A)                          # 의뢰 받기 → 새 검이 바로 모루에 올라간다
	await wait_screen(Main.Screen.FORGE)
	await forge_until_deliverable(0, sure)
	await tap(JOY_BUTTON_Y)
	await wait_screen(Main.Screen.ORDER_DONE)


## 다음 타격이 '성공'이 되는 판정값
func success_roll() -> int:
	return ForgeRules.outcome_range(main.state.next_odds(), "success").x


# ─── 전체 흐름 ───────────────────────────────────────────────
func _full_flow() -> void:
	var S := Main.Screen
	await frames(10)
	check(main.screen == S.TITLE, "시작 화면은 타이틀")
	check(main.menu_items()[0]["id"] == "start" and not main.has_save, "저장 없음 → 첫 항목은 시작하기")
	check(item_index("continue") == -1 and item_index("new_game") == -1, "저장이 없으면 이어하기·처음부터 없음")

	# ── 타이틀 → 시작하기 (패드 A) ──
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.ORDER_SELECT), "패드 A: 시작하기 → 의뢰 선택")
	var gs := main.state
	check(gs.gold == Balance.START_GOLD and gs.order_number == 0 and gs.offers.size() == 2 and gs.location_id() == "village", "마을 대장간 · 의뢰 2개")
	check(int(gs.offers[0]["min_level"]) < int(gs.offers[1]["min_level"]), "왼쪽 안정 의뢰 < 오른쪽 고수익 의뢰")
	check(main.device_style != "keyboard" and main.device_style != "mouse", "패드 입력 후 버튼 표기가 패드로 전환 (%s)" % main.device_style)
	check(main.has_save, "새 게임 시작 즉시 자동 저장")
	# 아직 번 금화가 없으면 환생 불가
	await tap(JOY_BUTTON_B)
	check(await wait_screen(S.PAUSE), "B → 일시 정지")
	check(not main.menu_items()[item_index("rebirth")]["enabled"], "번 금화가 없으면 환생 항목 꺼짐")
	await pad_to("rebirth")
	await tap(JOY_BUTTON_A)
	check(main.screen == S.PAUSE and main.message_kind == "warn", "꺼진 환생 선택 → 안내만 (%s)" % main.message)
	await pad_to("goals")
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.GOALS), "일시 정지 → 목표 화면")
	await tap(JOY_BUTTON_B)
	check(await wait_screen(S.PAUSE), "목표 화면 B → 일시 정지로")
	await tap(JOY_BUTTON_B)
	check(await wait_screen(S.ORDER_SELECT), "B → 의뢰 선택으로 복귀")
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.FORGE), "의뢰 받기 → 바로 대장간")
	check(gs.has_sword() and gs.sword_id == "iron" and gs.level == 0, "무쇠 장검 +0 준비")
	check(gs.gold == Balance.START_GOLD - gs.blank_gold_cost(), "새 검 재료값 차감")
	var start_gold := gs.gold
	check(String(main.coach_step().get("target", "")) == "strike", "처음 대장간: 망치질 버튼을 밝혀 안내")
	check(main.strike_speed() < main.anim_speed() * 0.5, "첫 삶 첫 망치질은 아주 느리게 (×%.2f)" % (main.strike_speed() / main.anim_speed()))

	# ── 스틱·십자키로 행동 고르기 ──
	axis(JOY_AXIS_LEFT_X, 1.0)
	await frames(4)
	check(main.forge_focus == 1, "왼쪽 스틱 → 강타 선택")
	axis(JOY_AXIS_LEFT_X, 0.0)
	await frames(4)
	await tap(JOY_BUTTON_DPAD_RIGHT)
	check(main.forge_focus == 2, "십자키 → 납품 선택")
	await tap(JOY_BUTTON_A)
	check(main.message_kind == "warn" and gs.order_number == 0, "조건 미달 납품은 경고만 (%s)" % main.message)
	await tap(JOY_BUTTON_DPAD_LEFT)
	await tap(JOY_BUTTON_DPAD_LEFT)
	check(main.forge_focus == 0, "십자키 ← ← → 타격 선택")

	# ── 중복 타격 방지 (판정값을 '유지' 구간 950으로 고정) ──
	await wait_grace()
	var c0: int = main.strike_counter
	main.debug_next_roll = 950
	pad(JOY_BUTTON_A, true)
	await frames(90)
	pad(JOY_BUTTON_A, true)
	await frames(30)
	check(main.strike_counter == c0 + 1, "A를 누르고 있어도 타격 1회 (%d)" % (main.strike_counter - c0))
	pad(JOY_BUTTON_A, false)
	await wait_idle()
	check(gs.gold == start_gold - ForgeRules.strike_cost("iron", 0), "타격 비용 차감")
	check(String(main.coach_step().get("target", "")) == "odds", "첫 망치질 뒤 안내: 확률 칸")
	main.intro_slow_off = true      # 아래부터는 연출 시간을 재므로 느린 시작을 끈다
	var c1: int = main.strike_counter
	main.test_speed = 1.0
	main.debug_next_roll = 950
	var during_busy := 0
	var t_start := Time.get_ticks_msec()
	for i in range(6):
		pad(JOY_BUTTON_A, true)
		await frames(1)
		pad(JOY_BUTTON_A, false)
		await frames(1)
		if main.busy:
			during_busy += 1
	await wait_idle()
	var took := Time.get_ticks_msec() - t_start
	check(during_busy >= 5 and main.strike_counter == c1 + 1, "연출 중 연타 6회 → 타격 1회 (%d, 연출 중 입력 %d)" % [main.strike_counter - c1, during_busy])
	check(took < 1100, "연출 중 버튼 → 망치질 연출을 빨리 넘김 (%dms)" % took)
	# 넘긴 직후 바로 누른 버튼은 다음 타격으로 쓰이지 않는다
	var c1b: int = main.strike_counter
	pad(JOY_BUTTON_A, true)
	await frames(1)
	pad(JOY_BUTTON_A, false)
	await frames(2)
	check(main.strike_counter == c1b, "연출이 끝난 직후의 연타는 무시 (실수 타격 방지)")
	check(String(main.coach_step().get("target", "")) == "power", "두 번 친 뒤 안내: 강타 버튼")
	# 끝까지 기다리면 망치질(긴장 연출) 소리가 난다
	Sfx.played.clear()
	await wait_grace()
	main.debug_next_roll = 950
	pad(JOY_BUTTON_A, true)
	await frames(1)
	pad(JOY_BUTTON_A, false)
	await wait_idle()
	check(Sfx.played.has("tap_1") and Sfx.played.has("tap_2") and Sfx.played.has("strike"), "망치질 2번 → 내려치기 소리")
	main.test_speed = 8.0

	# ── 키보드 ──
	await wait_grace()
	var c2: int = main.strike_counter
	main.debug_next_roll = 950
	key(KEY_SPACE, true)
	await frames(3)
	for i in range(5):
		key(KEY_SPACE, true, true)
		await frames(2)
	key(KEY_SPACE, false)
	await wait_idle()
	check(main.strike_counter == c2 + 1, "Space 누름 + 키 반복 5회 → 타격 1회")
	check(main.device_style == "keyboard", "키보드 입력 후 버튼 표기가 키보드로 전환")

	# ── 강타 (X / Q) ──
	var g_pw := gs.gold
	var pw_cost := gs.strike_cost(true)
	check(pw_cost > gs.strike_cost(false), "강타가 더 비쌈 (%d)" % pw_cost)
	Sfx.played.clear()
	await strike_pad_power(950)
	check(gs.gold == g_pw - pw_cost and gs.stats["power_strikes"] == 1, "X 강타: 비용 %d" % pw_cost)
	check(main.last_strike["power"] and Sfx.played.has("power_windup") and Sfx.played.has("power_slam"), "강타 연출·효과음")
	await wait_grace()
	main.debug_next_roll = 950
	await tap_key(KEY_Q)
	await wait_idle()
	check(gs.stats["power_strikes"] == 2, "Q 강타")

	# ── 마우스 ──
	var qpos := await region_center("forge", 1)
	mouse_move(qpos)
	await frames(3)
	check(main.forge_focus == 1 and main.device_style == "mouse", "마우스를 올리면 강타 버튼 선택")
	var spos := await region_center("forge", 0)
	var c3: int = main.strike_counter
	main.debug_next_roll = 950
	await wait_grace()
	await mouse_click(spos)
	await wait_idle()
	check(main.strike_counter == c3 + 1, "마우스 클릭 → 타격 1회")
	await wait_grace()
	check(gs.level == 0 and gs.has_sword(), "입력 검증 타격은 모두 '유지' 판정 (+%d)" % gs.level)

	# ── 확률 표시 = 판정 ──
	var shown := gs.next_odds()
	await strike_pad()
	check(main.last_strike["odds"] == shown, "타격 직전 표시 확률과 판정 확률이 같음")
	check(main.last_rumble in ["great", "success", "hold", "break", "guard"], "결과별 진동 요청 (%s)" % main.last_rumble)

	# ── 판정이 드러나기 전에는 결과(단계·콤보·보상)를 미리 보여 주지 않는다 ──
	main.test_speed = 1.0
	var lv0 := gs.level
	await wait_grace()
	main.debug_next_roll = 100
	await tap(JOY_BUTTON_A)
	await frames(3)
	check(main.busy and not main.forge_view.revealed() and gs.level > lv0 and main.view_state().level == lv0, "망치질 중에는 화면에 이전 단계 표시 (+%d)" % lv0)
	check(main.view_state().gold == gs.gold, "비용은 바로 빠져 보임")
	await wait_idle()
	check(main.view_state() == gs, "연출이 끝나면 실제 상태 표시")
	main.test_speed = 8.0

	# ── 첫 주문 완료 ──
	await forge_until_deliverable()
	check(gs.stats["break"] == 0, "첫 주문(+%d)에서 파괴 없음" % gs.order["min_level"])
	check(String(main.coach_step().get("target", "")) == "deliver", "납품할 수 있으면 납품 버튼 안내")
	var reward := gs.current_reward()
	var bonus := gs.objective_bonus()
	var g_before := gs.gold
	await tap(JOY_BUTTON_Y)
	check(await wait_screen(S.ORDER_DONE), "Y 납품 → 납품 완료 화면")
	check(gs.gold == g_before + reward + bonus and gs.stars == 1, "보상 %d + 목표 보너스 %d, 별 1개" % [reward, bonus])
	check(Profile.is_done("first_delivery") and "first_delivery" in main.run_achievements, "도전과제 '첫 납품' 달성")
	check(main.toasts.any(func(x): return x["id"] == "first_delivery"), "도전과제 알림 대기열에 '첫 납품' (%d개)" % main.toasts.size())
	check(main.menu_items()[0]["id"] == "next", "납품 완료 → 계속")

	# ── 첫 납품 뒤 한 번: 목표 화면 → 이벤트(있으면) → 장터 ──
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.GOALS), "첫 납품 뒤 목표 화면이 한 번 뜸")
	check(bool(gs.meta.get("goals_seen", false)) and main.return_screen in [S.EVENT, S.SHOP], "목표 화면을 닫으면 이벤트·장터로")
	await frames(5)
	await tap(JOY_BUTTON_B)
	await frames(5)
	if main.screen == S.EVENT:
		check(main.menu_items().size() == 2, "이벤트 선택지 2개 (%s)" % gs.event["id"])
		await tap(JOY_BUTTON_DPAD_DOWN)
		check(main.menu_index == 1, "십자키로 이벤트 선택지 이동")
		await tap(JOY_BUTTON_DPAD_UP)
	else:
		check(await wait_screen(S.SHOP), "이벤트가 없으면 바로 장터")
		gs.phase = "event"
		gs.event = {}
		main._go(S.EVENT)
		await frames(3)
	# 주사위 도박: 굴리는 연출 → 판돈만큼 얻거나 잃음
	gs.event = {"id": "dice", "bet": 50}
	main.menu_index = 0
	var g_dice := gs.gold
	await tap(JOY_BUTTON_A)
	check(main.busy and not main.gamble_anim.is_empty() and main.screen == S.EVENT, "주사위를 굴리는 동안 결과를 숨김")
	var spin_done := false
	for i in range(400):
		await get_tree().process_frame
		if not main.gamble_anim.is_empty() and main.gamble_anim["done"]:
			spin_done = true
			break
	check(spin_done, "굴린 뒤 결과 공개")
	check(await wait_screen(S.SHOP), "도박 이벤트 → 장터 열림")
	var dice_win: bool = gs.gold > g_dice
	check(gs.gold == g_dice + (50 if dice_win else -50), "주사위: 판돈 ±50 (%d → %d)" % [g_dice, gs.gold])
	check(main.message_kind == ("great" if dice_win else "break") and Sfx.played.has("gamble_win" if dice_win else "gamble_lose"), "결과 문구·효과음")
	check(main.menu_items().size() == gs.shop["tools"].size() + 2, "장터 항목: 유물 + 다시 진열·나가기")
	# 살 수 있는 도구 고르기 (패드)
	var buy_i := -1
	var items := main.menu_items()
	for i in range(items.size()):
		if items[i]["id"] == "tool" and gs.buy_tool_block(items[i]["tool"]) == "":
			buy_i = i
			break
	if buy_i < 0:
		gs.gold += 400                               # 살 돈이 모자라면 테스트용으로 보충
		buy_i = 0
	while main.menu_index != buy_i:
		await tap(JOY_BUTTON_DPAD_DOWN)
	var tid: String = main.menu_items()[buy_i]["tool"]
	var gold_b := gs.gold
	await tap(JOY_BUTTON_A)
	check(gs.has_tool(tid) and gs.gold == gold_b - gs.tool_price(tid), "패드로 유물 구매 (%s)" % tid)
	check(Sfx.played.has("buy"), "구매 효과음")
	# 유물 칸이 가득 찼을 때 교체 (패드)
	gs.gold += 100000
	gs.tools = ["heavy_anvil", "merchant_scale", "twin_anvil", "glass_hammer"]
	for t2 in gs.tools:
		gs.tool_paid[t2] = 100
	gs.shop["tools"] = ["war_drum", "midas_touch"]
	main.menu_index = 0
	await frames(3)
	await tap(JOY_BUTTON_A)
	check(main.shop_replace_id == "war_drum" and main.menu_items().size() == 5, "가득 찬 유물 칸 → 교체할 칸 고르기")
	await tap(JOY_BUTTON_B)
	check(main.shop_replace_id == "" and main.screen == S.SHOP, "B → 교체 취소")
	await tap(JOY_BUTTON_A)
	await tap(JOY_BUTTON_DPAD_DOWN)
	await tap(JOY_BUTTON_A)
	check(gs.has_tool("war_drum") and not gs.has_tool("merchant_scale") and gs.tools.size() == 4, "두 번째 칸(상인의 저울)을 전쟁 북으로 교체")
	# 마우스로 유물 사고 장터 나가기
	check(item_index("mystery") == -1, "장터에 수상한 꾸러미 없음")
	gs.tools.pop_back()
	if (gs.shop["tools"] as Array).is_empty():
		gs.reroll_shop()
	main._sync()
	await wait_grace()
	var want: String = gs.shop["tools"][0]
	await mouse_click(await region_center("menu", item_index("tool")))
	check(gs.has_tool(want) and gs.tools.size() == 4, "마우스 클릭으로 유물 구매 (%s)" % want)
	await mouse_click(await region_center("menu", item_index("leave")))
	check(await wait_screen(S.ORDER_SELECT) and gs.offers.size() == 2, "장터 나가기 → 의뢰 2개 중 선택")

	# ── 의뢰 선택 ──
	await tap(JOY_BUTTON_DPAD_RIGHT)
	check(main.menu_index == 1, "십자키 → 오른쪽 의뢰")
	mouse_move(await region_center("menu", 0))
	await frames(3)
	check(main.menu_index == 0, "마우스 가리키기 → 왼쪽 의뢰")
	await tap(JOY_BUTTON_DPAD_RIGHT)
	var pick: Dictionary = gs.offers[1]
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.FORGE) and gs.order["sword"] == pick["sword"] and int(gs.order["min_level"]) == int(pick["min_level"]), "고른 의뢰 수락 (%s +%d)" % [pick["sword"], pick["min_level"]])
	check(gs.next_odds() == ForgeRules.get_odds(gs.sword_id, gs.level, gs.mods()), "유물 보정이 들어간 확률을 표시")
	check(gs.next_odds(true) == ForgeRules.get_odds(gs.sword_id, gs.level, gs.mods(), true), "강타 확률도 유물 보정 포함")
	gs.tools = []                                    # 이후 판정을 예측할 수 있게 유물을 비운다
	# ── 피버: 게이지가 차면 몇 번 공짜 + 대성공↑ 파괴↓ ──
	gs.fever_left = 0
	gs.fever_gauge = gs.fever_need() - 1
	gs.level = 0
	var odds_before := gs.next_odds()
	Sfx.played.clear()
	await strike_pad(950)
	check(gs.in_fever() and main.last_strike.get("fever_start", false) and gs.fever_left == gs.fever_length(), "게이지가 차면 피버 시작 (%d번)" % gs.fever_left)
	check(Sfx.played.has("fever") and gs.stats["fevers"] >= 1, "피버 효과음·기록")
	check(Profile.is_done("first_fever"), "도전과제 '불이 붙었다'")
	var gf := gs.gold
	var fo := gs.next_odds()
	check(fo["great"] > odds_before["great"] and gs.strike_cost() == 0, "피버: 대성공↑ · 비용 0")
	await strike_pad(950)
	check(gs.gold == gf and int(main.last_strike["cost"]) == 0 and main.last_strike["fever"], "피버 중 타격은 공짜")
	while gs.in_fever():
		await strike_pad(950)
	check(not gs.in_fever() and gs.strike_cost() > 0, "피버가 끝나면 다시 유료")
	await forge_until_deliverable(0, true)
	await tap(JOY_BUTTON_Y)
	check(await wait_screen(S.ORDER_DONE), "주문 2 납품")

	# ── 파괴 → 재도전 (주문 3) ──
	await advance_to_select()
	await tap(JOY_BUTTON_A)
	await wait_screen(S.FORGE)
	gs.tools = ["insurance"]
	while gs.next_odds()["break"] == 0:
		await strike_pad(100)
	var breaks_before: int = gs.stats["break"]
	var spent_before := gs.blade_spent + gs.strike_cost()
	var lv_broken := gs.level
	await strike_pad(999)
	check(gs.stats["break"] == breaks_before + 1 and main.last_strike["effective"] == "break", "파괴 판정 (판정값 999)")
	check(int(main.last_strike["refund"]) == int(round(spent_before * float(Balance.TOOLS["insurance"]["refund"]))), "보험 증서: 쓴 금화 일부 환급 (%d)" % main.last_strike["refund"])
	check(main.screen == S.FORGE and gs.has_sword() and gs.level == 0, "파괴 → 새 검이 바로 모루에 올라감")
	check(main.message_kind == "break" and main.message.contains("+%d" % lv_broken), "파괴 문구 유지 (%s)" % main.message)
	await forge_until_deliverable(0, true)
	await tap(JOY_BUTTON_Y)
	await wait_screen(S.ORDER_DONE)

	# ── 주문은 끝없이: 요구 단계가 오르고 5번째마다 큰 의뢰 ──
	await advance_to_select()
	check(main.screen == S.ORDER_SELECT and gs.order_number == 3, "주문 4 의뢰 선택")
	await play_order(true)
	await advance_to_select()
	check(gs.order_number == 4 and gs.offers[1]["boss"] and not gs.offers[0]["boss"], "5번째 주문: 오른쪽은 큰 의뢰")
	check(int(gs.offers[0]["min_level"]) > int(Campaign.location(0)["base_level"]), "요구 단계 상승 (+%d)" % gs.offers[0]["min_level"])

	# ── 목표 단계 달성 → 환생하면 항구로 ──
	await tap(JOY_BUTTON_A)
	await wait_screen(S.FORGE)
	var goal := gs.location_goal()
	gs.fever_left = 0
	gs.gold += 20000
	gs.level = goal - 1
	main._sync()
	Sfx.played.clear()
	await strike_pad(success_roll())
	check(gs.goal_progress() == 1 and not gs.can_move() and main.message.contains("1/%d" % gs.location_goal_count()), "+%d 검 첫 자루 → 진행 표시 (%s)" % [goal, main.message])
	gs.meta["goal_progress"] = gs.location_goal_count() - 1
	gs.blade_goal = false
	gs.level = goal - 1
	Sfx.played.clear()
	await strike_pad(success_roll())
	check(gs.level == goal and gs.can_move(), "+%d 검 %d자루 → 이동 준비" % [goal, gs.location_goal_count()])
	check(main.message.contains(Loc.t("loc.harbor")) and Sfx.played.has("achievement"), "목표 달성 알림 (%s)" % main.message)
	var emb := gs.rebirth_embers() + gs.move_bonus()
	check(emb > int(Campaign.location(1)["move_bonus"]), "환생하면 받을 불씨 %d (도착 선물 포함)" % emb)
	await tap(JOY_BUTTON_B)
	await wait_screen(S.PAUSE)
	var rb: Dictionary = main.menu_items()[item_index("rebirth")]
	check(rb["enabled"] and String(rb["label"]).contains(Loc.t("loc.harbor")) and String(rb["label"]).contains(str(emb)), "일시 정지: %s" % rb["label"])
	await pad_to("rebirth")
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.CONFIRM) and main.confirm_kind == "rebirth" and main.menu_index == 1, "환생 확인 (기본 '아니오')")
	await tap(JOY_BUTTON_B)
	check(await wait_screen(S.PAUSE) and main.menu_items()[main.menu_index]["id"] == "rebirth", "B → 확인 취소 (포커스 복귀)")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.CONFIRM)
	await tap(JOY_BUTTON_DPAD_UP)
	Sfx.played.clear()
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.ARRIVAL), "환생 → 새 대장간 도착 화면")
	check(gs.location_id() == "harbor" and int(gs.meta["embers"]) == emb and int(gs.meta["rebirths"]) == 1, "항구로 이동 · 불씨 %d" % gs.meta["embers"])
	check(Sfx.played.has("rebirth") and Sfx.played.has("arrive"), "환생·도착 효과음")
	check(Profile.is_done("first_rebirth") and Profile.is_done("reach_harbor"), "도전과제 '다시 태어나다' · '바다 냄새'")
	check(main.has_save, "환생해도 진행은 저장")
	await tap(JOY_BUTTON_A)
	var n_up := Balance.UPGRADE_IDS.size()
	check(await wait_screen(S.REBIRTH) and main.menu_index == n_up, "영구 강화 화면 ('새 삶 시작'에 포커스)")
	# 패드로 카드 고르기 (5열 × 2줄)
	await tap(JOY_BUTTON_DPAD_UP)
	check(main.menu_index == n_up - Main.REBIRTH_COLS + Main.REBIRTH_COLS / 2, "↑ → 둘째 줄 가운데 (%d)" % main.menu_index)
	await tap(JOY_BUTTON_DPAD_UP)
	check(main.menu_index == Main.REBIRTH_COLS / 2, "↑ → 첫 줄 (%d)" % main.menu_index)
	while main.menu_index > 0:
		await tap(JOY_BUTTON_DPAD_LEFT)
	var e0 := int(gs.meta["embers"])
	var uc0 := gs.upgrade_cost("steady_hand")
	await tap(JOY_BUTTON_A)
	check(gs.upgrade_level("steady_hand") == 1 and int(gs.meta["embers"]) == e0 - uc0, "A → 단단한 손 1단계 (불씨 −%d)" % uc0)
	check(main.message.contains(Loc.t("up.steady_hand")), "구매 알림 (%s)" % main.message)
	await tap(JOY_BUTTON_DPAD_DOWN)
	for i in range(3):
		await tap(JOY_BUTTON_DPAD_RIGHT)
	check(Balance.UPGRADE_IDS[main.menu_index] == "relic_pouch", "↓ → → → 유물 주머니")
	await tap(JOY_BUTTON_A)
	check(main.message_kind == "warn" and gs.upgrade_level("relic_pouch") == 0, "왕성 강화는 잠김 → 안내만")
	# 마우스로 카드 클릭
	gs.meta["embers"] = int(gs.meta["embers"]) + 200
	await wait_grace()
	var pm := Balance.UPGRADE_IDS.find("power_master")
	await mouse_click(await region_center("menu", pm))
	check(gs.upgrade_level("power_master") == 1, "마우스 클릭 → 강타 숙련 (항구에서 열림)")
	await tap(JOY_BUTTON_DPAD_DOWN)
	check(main.menu_index == n_up, "↓ → 새 삶 시작")
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.ORDER_SELECT), "새 삶 시작 → 의뢰 선택")
	check(gs.gold == Balance.START_GOLD and gs.order_number == 0 and gs.tools.is_empty() and gs.location_id() == "harbor", "항구에서 새 삶: 금화·유물·주문 처음부터")
	check(float(gs.mods()["reward_mul"]) > 1.0 and float(gs.mods()["power_break_mul"]) < Balance.POWER_BREAK_MUL, "항구 혜택·강화가 규칙에 반영")

	# ── 저장하고 타이틀로 → 처음부터(취소) → 이어하기 ──
	var saved_gold := gs.gold
	var saved_meta := {"embers": gs.meta["embers"], "location": gs.meta["location"], "rebirths": gs.meta["rebirths"], "upgrades": gs.meta["upgrades"].duplicate()}
	await tap(JOY_BUTTON_B)
	check(await wait_screen(S.PAUSE), "B → 일시 정지")
	await pad_to("title")
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.TITLE), "저장하고 타이틀로")
	check(main.has_save and main.menu_items()[0]["id"] == "continue" and item_index("new_game") == 1, "타이틀: 이어하기 · 처음부터")
	await pad_to("new_game")
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.CONFIRM) and main.confirm_kind == "new_game" and main.menu_index == 1, "처음부터 확인 (기본 '아니오')")
	await tap(JOY_BUTTON_B)
	check(await wait_screen(S.TITLE) and main.menu_items()[main.menu_index]["id"] == "new_game", "B → 취소 (포커스 복귀)")
	await pad_to("continue")
	main.state = GameState.new()                       # 메모리의 상태를 지워도
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.ORDER_SELECT), "이어하기 → 의뢰 선택 화면")
	gs = main.state
	var got_meta := {"embers": gs.meta["embers"], "location": gs.meta["location"], "rebirths": gs.meta["rebirths"], "upgrades": gs.meta["upgrades"]}
	check(gs.gold == saved_gold and got_meta == saved_meta, "이어하기로 삶·불씨·강화·장소 복원")

	# ── 패드 연결 끊김 ──
	await tap(JOY_BUTTON_A)
	await wait_screen(S.FORGE)
	main.active_joy = 0
	var cnt: int = main.strike_counter
	var t_before := gs.play_time
	Input.joy_connection_changed.emit(0, false)
	await frames(5)
	check(main.disconnected and get_tree().paused, "패드 끊김 → 일시 정지 + 안내")
	await tap(JOY_BUTTON_Y)
	await frames(20)
	check(main.disconnected and main.strike_counter == cnt, "끊긴 동안 다른 입력은 무시")
	check(absf(gs.play_time - t_before) < 0.0001, "끊긴 동안 플레이 시간 정지")
	Input.joy_connection_changed.emit(0, true)
	await frames(5)
	check(main.reconnected and main.disconnected, "재연결 감지 → 계속 안내")
	await tap(JOY_BUTTON_A)
	await frames(5)
	check(not main.disconnected and not get_tree().paused and main.strike_counter == cnt, "A로 재개 (재개 입력은 타격으로 안 쓰임)")
	Input.joy_connection_changed.emit(0, false)
	await frames(5)
	await tap_key(KEY_ENTER)
	await frames(5)
	check(not main.disconnected, "패드가 없어도 키보드 Enter로 재개")

	# ── 파산 → 강제 환생 ──
	await wait_grace()
	gs.gold = 0
	gs.fever_left = 0
	gs.stats["gold_earned"] = 250 * 25
	var reb0 := int(gs.meta["rebirths"])
	var emb0 := int(gs.meta["embers"])
	var full := gs.rebirth_embers(false)
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.GAMEOVER), "타격할 금화가 없고 납품도 못 하면 파산 → 강제 환생")
	var lr: Dictionary = gs.meta["last_rebirth"]
	check(int(gs.meta["rebirths"]) == reb0 + 1 and lr["forced"] and int(lr["earned"]) < full and int(gs.meta["embers"]) == emb0 + int(lr["earned"]), "파산 환생: 불씨 %d (정상 %d)" % [lr["earned"], full])
	check(Profile.is_done("bankrupt") and main.has_save, "도전과제 '빈털터리' · 진행은 저장 유지")
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.REBIRTH), "파산 → 영구 강화")
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.ORDER_SELECT) and main.state.gold == Balance.START_GOLD and main.state.location_id() == "harbor", "새 삶 시작 (항구 유지)")

	# ── 설정: 효과음 볼륨·언어 ──
	await tap(JOY_BUTTON_B)
	await wait_screen(S.PAUSE)
	await pad_to("settings")
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.SETTINGS), "일시 정지 → 설정")
	var v0: int = Settings.sfx_volume
	await tap(JOY_BUTTON_DPAD_LEFT)
	check(Settings.sfx_volume == maxi(0, v0 - 1), "← 효과음 볼륨 감소 (%d → %d)" % [v0, Settings.sfx_volume])
	var db_low := Settings.bus_volume_db("SFX")
	await tap(JOY_BUTTON_DPAD_RIGHT)
	await tap(JOY_BUTTON_DPAD_RIGHT)
	check(Settings.bus_volume_db("SFX") > db_low, "버스 볼륨에 반영")
	for i in range(12):
		await tap(JOY_BUTTON_DPAD_LEFT)
	check(Settings.sfx_volume == 0 and AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")), "0%이면 음소거")
	for i in range(v0):
		await tap(JOY_BUTTON_DPAD_RIGHT)
	check(Settings.sfx_volume == v0, "볼륨 복구 %d" % v0)
	await pad_to("language")
	await tap(JOY_BUTTON_DPAD_RIGHT)
	check(Settings.language == "en" and Loc.lang == "en", "언어 → English")
	check(main.menu_items()[item_index("back")]["label"] == "Back" and Loc.t("btn.strike") == "Strike", "영어 문구로 바뀜")
	await frames(3)
	await tap(JOY_BUTTON_A)
	check(Settings.language == "ko" and main.menu_items()[item_index("back")]["label"] == "돌아가기", "A로 언어 순환 → 한국어")
	await tap(JOY_BUTTON_B)
	check(await wait_screen(S.PAUSE) and main.menu_items()[main.menu_index]["id"] == "settings", "B → 일시 정지(설정 항목에 포커스)")
	await tap(JOY_BUTTON_B)
	check(await wait_screen(S.ORDER_SELECT), "B → 게임으로 복귀")

	# ── 도전과제·조작법 화면 ──
	await tap(JOY_BUTTON_B)
	await wait_screen(S.PAUSE)
	await pad_to("achievements")
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.ACHIEVEMENTS), "일시 정지 → 도전과제")
	await tap(JOY_BUTTON_DPAD_RIGHT)
	check(main.ach_page == 1, "→ 다음 페이지")
	await wait_grace()
	await frames(2)
	for r in main.hud.regions:
		if r["kind"] == "page" and int(r["dir"]) == 2:
			await mouse_click((r["rect"] as Rect2).get_center())
			break
	check(main.ach_page == 3, "마우스로 4쪽 탭 클릭 (%d)" % main.ach_page)
	await tap(JOY_BUTTON_B)
	check(await wait_screen(S.PAUSE), "B → 일시 정지")
	await pad_to("howto")
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.HOWTO) and main.howto_page == 0, "조작법 1쪽")
	for i in range(4):
		await tap(JOY_BUTTON_DPAD_RIGHT)
	check(main.howto_page == Main.HOWTO_PAGES - 1, "조작법 마지막 쪽 (%d)" % (main.howto_page + 1))
	await tap(JOY_BUTTON_B)
	await wait_screen(S.PAUSE)

	# ── 마우스만으로 메뉴 ──
	await wait_grace()
	await mouse_click(await region_center("menu", item_index("title")))
	check(await wait_screen(S.TITLE), "마우스 클릭: 저장하고 타이틀로")
	var cpos := await region_center("menu", item_index("new_game"))
	mouse_move(cpos)
	await frames(3)
	check(main.menu_index == item_index("new_game"), "마우스 가리키기로 메뉴 선택")
	await wait_grace()
	await mouse_click(cpos)
	check(await wait_screen(S.CONFIRM), "처음부터 → 확인")
	await wait_grace()
	await mouse_click(Vector2(640, 400), MOUSE_BUTTON_RIGHT)
	check(await wait_screen(S.TITLE), "우클릭 → 확인 취소")
	await wait_grace()
	await mouse_click(await region_center("menu", item_index("settings")))
	check(await wait_screen(S.SETTINGS), "마우스 클릭 → 설정")
	await wait_grace()
	await mouse_click(Vector2(640, 400), MOUSE_BUTTON_RIGHT)
	check(await wait_screen(S.TITLE), "우클릭 → 뒤로")
	await wait_grace()
	await mouse_click(await region_center("menu", item_index("new_game")))
	await wait_screen(S.CONFIRM)
	await wait_grace()
	await mouse_click(await region_center("menu", 0))
	check(await wait_screen(S.ORDER_SELECT) and main.state.order_number == 0 and main.state.location_id() == "village"
		and int(main.state.meta["embers"]) == 0 and int(main.state.meta["rebirths"]) == 0, "마우스: 예 → 처음부터 (마을 · 불씨 0)")
	await wait_grace()
	await mouse_click(await region_center("menu", 0))
	check(await wait_screen(S.FORGE), "마우스 클릭 → 의뢰 받기 → 대장간")
	await wait_grace()
	var c4: int = main.strike_counter
	var sp := await region_center("forge", 0)
	main.test_speed = 1.0
	await mouse_click(sp)
	var second_in_busy: bool = main.busy
	await mouse_click(sp)
	await wait_idle()
	main.test_speed = 8.0
	check(second_in_busy and main.strike_counter == c4 + 1, "마우스 빠른 더블 클릭 → 타격 1회")


# ─── 화면 캡처 투어 ───────────────────────────────────────────
func _capture_tour() -> void:
	var S := Main.Screen
	await frames(30)
	await shot("title")
	await pad_to("howto")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.HOWTO)
	await frames(10)
	for i in range(Main.HOWTO_PAGES):
		await shot("howto_%d" % (i + 1))
		await tap(JOY_BUTTON_DPAD_RIGHT)
		await frames(5)
	await tap(JOY_BUTTON_B)
	await wait_screen(S.TITLE)
	await pad_to("settings")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.SETTINGS)
	await frames(5)
	await shot("settings")
	await tap(JOY_BUTTON_B)
	await wait_screen(S.TITLE)
	# 도전과제 몇 개를 달성한 상태로 화면 확인
	for id in ["first_delivery", "first_fever", "level10", "first_break", "streak10", "coin_win", "first_rebirth"]:
		Profile.achievements[id] = 1
	Profile.life["strikes"] = 640
	Profile.life["deliveries"] = 23
	await pad_to("achievements")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.ACHIEVEMENTS)
	await frames(10)
	await shot("achievements_1")
	await tap(JOY_BUTTON_DPAD_RIGHT)
	await tap(JOY_BUTTON_DPAD_RIGHT)
	await tap(JOY_BUTTON_DPAD_RIGHT)
	await frames(5)
	await shot("achievements_4")
	await tap(JOY_BUTTON_B)
	await wait_screen(S.TITLE)
	await pad_to("start")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.ORDER_SELECT)
	await frames(20)
	await shot("select_first")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.FORGE)
	await get_tree().create_timer(1.3).timeout   # 처음 안내(어둡게+화살표)가 다 뜬 뒤
	await shot("forge_start")
	var gs := main.state
	# 망치질 연출: 두드리는 중 → 결과
	await wait_grace()
	main.debug_next_roll = 0
	await tap(JOY_BUTTON_A)
	await get_tree().create_timer(0.3).timeout
	await shot("strike_tapping")
	await wait_reveal(0.35)
	await shot("result_great")
	await wait_idle()
	await wait_grace()
	main.debug_next_roll = 999
	await tap(JOY_BUTTON_A)
	await wait_reveal(0.3)
	await shot("result_hold")
	await wait_idle()
	await get_tree().create_timer(1.3).timeout
	await shot("forge_tip")
	await forge_until_deliverable(0, true)
	await tap(JOY_BUTTON_Y)
	await wait_screen(S.ORDER_DONE)
	await get_tree().create_timer(1.2).timeout
	await shot("order_done")
	# 첫 납품 뒤 목표 화면
	gs.meta["goals_seen"] = true
	main._open_sub(S.GOALS)
	await frames(10)
	await shot("goals")
	await tap(JOY_BUTTON_B)
	await frames(5)
	# 이벤트 4종 + 도박 연출
	gs.phase = "event"
	gs.gold = 900
	main._go(S.EVENT)
	for ev in [{"id": "dice", "bet": 50}, {"id": "fate_coin", "gold": 40}, {"id": "mystery_chest", "cost": 30}, {"id": "wandering_smith", "cost": 60, "levels": 2}]:
		gs.event = ev
		main.menu_index = 0
		await frames(12)
		await shot("event_" + String(ev["id"]))
	gs.event = {"id": "dice", "bet": 50}
	main.menu_index = 0
	await frames(5)
	await tap(JOY_BUTTON_A)
	await get_tree().create_timer(0.6).timeout
	await shot("gamble_rolling")
	while not main.gamble_anim.is_empty() and not main.gamble_anim["done"]:
		await get_tree().process_frame
	await get_tree().create_timer(0.3).timeout
	await shot("gamble_result")
	await wait_screen(S.SHOP)
	await frames(20)
	gs.shop["tools"] = ["phoenix_feather", "gambler_coin", "war_drum"]
	gs.tools = ["twin_anvil"]
	gs.tool_paid = {"twin_anvil": 200}
	gs.gold = 900
	main.menu_index = 0
	await frames(5)
	await shot("shop")
	gs.tools = ["twin_anvil", "glass_hammer", "midas_touch", "first_blow"]
	await tap(JOY_BUTTON_A)
	await frames(10)
	await shot("shop_replace")
	await tap(JOY_BUTTON_B)
	await tap(JOY_BUTTON_DPAD_UP)
	await tap(JOY_BUTTON_A)
	await wait_screen(S.ORDER_SELECT)
	await frames(20)
	await shot("select_two")
	# 중반: 유물 4개를 단 세검 +9, 콤보 3
	await tap(JOY_BUTTON_DPAD_RIGHT)
	await tap(JOY_BUTTON_A)
	await wait_screen(S.FORGE)
	gs.gold = 1400
	gs.level = 9
	gs.guard = 1
	gs.success_streak = 3
	gs.fever_gauge = 9
	gs.tools = ["twin_anvil", "chain_flame", "phoenix_feather", "ward_charm"]
	gs.stars = 3
	gs.stats["gold_earned"] = 3600
	gs.stats["best_level"] = 9
	main._msg("", "")
	main.toasts = []
	await frames(40)
	await shot("forge_relics")
	main.forge_focus = 1
	await frames(10)
	await shot("forge_power_focus")
	main.forge_focus = 0
	await frames(5)
	await _guide_shot("forge_guide", [
		[Rect2(16, 66, 296, 470), Vector2(312, 66)],          # ① 주문·보상·콤보·피버·보너스 목표
		[Rect2(968, 66, 296, 470), Vector2(968, 66)],         # ② 다음 타격 확률·비용·유물
		[Rect2(410, 300, 460, 120), Vector2(410, 300)],       # ③ 모루 위의 검
		[Rect2(218, 560, 844, 92), Vector2(218, 560)],        # ④ 행동 버튼 (망치질 · 강타 · 납품)
		[Rect2(450, 4, 380, 48), Vector2(442, 28)],           # ⑤ 지금 대장간 · 다음 대장간 목표
		[Rect2(872, 4, 402, 48), Vector2(864, 28)],           # ⑥ 환생하면 받을 불씨 · 별 · 금화
	])
	# 강타 대성공 = 대박
	gs.guard = 0
	await wait_grace()
	main.debug_next_roll = 0
	await tap(JOY_BUTTON_X)
	await get_tree().create_timer(0.5).timeout
	await shot("power_windup")
	await wait_reveal(0.45)
	await shot("result_jackpot")
	await wait_idle()
	# 불사조 깃털 부활 / 파괴
	gs.fever_left = 0
	gs.level = 10
	await wait_grace()
	main.debug_next_roll = 999
	await tap(JOY_BUTTON_A)
	await wait_reveal(0.5)
	await shot("result_break_or_revive")
	await wait_idle()
	gs.tools = ["twin_anvil", "chain_flame"]
	if gs.has_sword():
		gs.fever_left = 0
		gs.level = 10
		await wait_grace()
		main.debug_next_roll = 999
		await tap(JOY_BUTTON_A)
		await wait_reveal(0.5)
		await shot("result_break")
		await wait_idle()
	await frames(20)
	await shot("forge_after_break")
	gs.level = int(gs.order["min_level"])
	await frames(10)
	await tap(JOY_BUTTON_Y)
	await wait_screen(S.ORDER_DONE)
	await get_tree().create_timer(1.0).timeout
	await shot("order_done_relics")
	# 피버 타임
	await advance_to_select()
	await tap(JOY_BUTTON_A)
	await wait_screen(S.FORGE)
	gs.level = 6
	gs.fever_left = 0
	gs.fever_gauge = gs.fever_need() - 1
	gs.meta["goal_progress"] = 1
	main._msg("", "")
	main.toasts = []
	await frames(20)
	await shot("fever_almost")
	await wait_grace()
	main.debug_next_roll = success_roll()
	await tap(JOY_BUTTON_A)
	await wait_reveal(0.3)
	await shot("fever_start")
	await wait_idle()
	main.toasts = []
	await frames(50)
	await shot("forge_fever")
	# 목표 단계 달성 → 이동 준비 (마지막 한 자루)
	gs.fever_left = 0
	gs.meta["goal_progress"] = gs.location_goal_count() - 1
	gs.level = gs.location_goal() - 1
	gs.stats["gold_earned"] = 12000
	await wait_grace()
	main.debug_next_roll = success_roll()
	await tap(JOY_BUTTON_A)
	await wait_reveal(0.3)
	await shot("goal_reached")
	await wait_idle()
	main.toasts = []
	await frames(30)
	await shot("forge_move_ready")
	# 일시 정지 → 환생 → 도착 → 영구 강화
	await tap(JOY_BUTTON_B)
	await wait_screen(S.PAUSE)
	await frames(10)
	await shot("pause")
	await pad_to("goals")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.GOALS)
	await frames(10)
	await shot("goals_ready")
	await tap(JOY_BUTTON_B)
	await wait_screen(S.PAUSE)
	await pad_to("rebirth")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.CONFIRM)
	await frames(10)
	await shot("confirm_rebirth")
	await tap(JOY_BUTTON_DPAD_UP)
	await tap(JOY_BUTTON_A)
	await wait_screen(S.ARRIVAL)
	main.toasts = []
	await get_tree().create_timer(1.6).timeout
	await shot("arrival")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.REBIRTH)
	await frames(20)
	await shot("rebirth_upgrades")
	await tap(JOY_BUTTON_DPAD_UP)
	await tap(JOY_BUTTON_DPAD_UP)
	await tap(JOY_BUTTON_DPAD_LEFT)
	await tap(JOY_BUTTON_A)
	await tap(JOY_BUTTON_A)
	await frames(20)
	await shot("rebirth_bought")
	await tap(JOY_BUTTON_B)
	await tap(JOY_BUTTON_A)
	await wait_screen(S.ORDER_SELECT)
	await frames(20)
	await shot("harbor_select")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.FORGE)
	main.toasts = []
	await frames(50)
	await shot("harbor_forge")
	# 도전과제 알림 · 패드 끊김
	main.toasts = [{"id": "reach_harbor", "t": 0.6}]
	await frames(2)
	await shot("toast")
	main.toasts = []
	main.active_joy = 0
	Input.joy_connection_changed.emit(0, false)
	await frames(10)
	await shot("disconnected")
	Input.joy_connection_changed.emit(0, true)
	await frames(10)
	await shot("reconnected")
	await tap(JOY_BUTTON_A)
	await frames(5)
	# 파산 → 강제 환생
	gs.stats["gold_earned"] = 9000
	gs.stats["deliveries"] = 6
	gs.stats["best_level"] = 11
	gs.fever_left = 0
	gs.gold = 0
	main._check_bankrupt()
	main.toasts = []
	await frames(40)
	await shot("gameover_bankrupt")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.REBIRTH)
	# 왕성: 모든 강화가 열린 영구 강화 화면
	gs.meta["location"] = 2
	gs.meta["embers"] = 1234
	gs.meta["upgrades"] = {"steady_hand": 6, "patron": 5, "savings": 3, "keen_eye": 2, "harvest": 4, "fever_heat": 4,
		"power_master": 2, "preheat": 1, "relic_pouch": 1, "instinct": 0}
	main.menu_index = Balance.UPGRADE_IDS.find("relic_pouch")
	main.toasts = []
	await frames(20)
	await shot("rebirth_capital")
	await tap(JOY_BUTTON_B)
	await tap(JOY_BUTTON_A)
	await wait_screen(S.ORDER_SELECT)
	await tap(JOY_BUTTON_A)
	await wait_screen(S.FORGE)
	gs.tools = ["twin_anvil", "chain_flame", "phoenix_feather", "ward_charm", "lucky_horseshoe"]
	gs.level = 12
	gs.stats["best_level"] = 14
	main.toasts = []
	await frames(40)
	await shot("capital_forge")
	await tap(JOY_BUTTON_B)
	await wait_screen(S.PAUSE)
	await pad_to("title")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.TITLE)
	main.toasts = []
	await frames(10)
	await shot("title_after")
	# 키보드·마우스 버튼 표기
	await pad_to("continue")
	await tap_key(KEY_SPACE)
	await wait_screen(S.FORGE)
	await frames(30)
	await shot("forge_keyboard_hints")
	mouse_move(await region_center("forge", 2))
	await frames(20)
	await shot("forge_mouse_hints")


## README용 안내 그림: 화면 위에 번호 배지와 테두리를 겹쳐 찍는다
class GuideOverlay extends Control:
	var items: Array = []

	func _draw() -> void:
		var col := Color(0.25, 0.8, 1.0)
		for i in range(items.size()):
			var r: Rect2 = items[i][0]
			draw_rect(r.grow(2), Color(col.r, col.g, col.b, 0.95), false, 4.0)
		for i in range(items.size()):
			var c: Vector2 = items[i][1]
			draw_circle(c, 19, Color(0.02, 0.02, 0.03, 0.7))
			draw_circle(c, 17, Color(0.05, 0.5, 0.82))
			draw_arc(c, 17, 0, TAU, 32, Color.WHITE, 2.5, true)
			Fonts.text(self, Fonts.bold(), c + Vector2(0, 8), str(i + 1), 22, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER)


func _guide_shot(name: String, items: Array) -> void:
	if capture_dir == "":
		return
	var layer := CanvasLayer.new()
	layer.layer = 100
	var ov := GuideOverlay.new()
	ov.items = items
	ov.size = Vector2(1280, 720)
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ov)
	add_child(layer)
	await frames(4)
	await shot(name)
	layer.queue_free()
	await frames(2)


func _finish() -> void:
	var report := {
		"passed": passed, "failed": failed, "lines": Array(log_lines),
		"seed": main.forced_seed, "godot": Engine.get_version_info()["string"],
		"platform": OS.get_name(), "joypads": Input.get_connected_joypads().map(func(d): return Input.get_joy_name(d)),
	}
	if main.user_args.has("report"):
		var f := FileAccess.open(String(main.user_args["report"]), FileAccess.WRITE)
		if f:
			f.store_string(JSON.stringify(report, "  "))
			f.close()
	for l in log_lines:
		print(l)
	print("AUTOTEST: %d passed, %d failed" % [passed, failed])
	get_tree().paused = false
	get_tree().quit(1 if failed > 0 else 0)
