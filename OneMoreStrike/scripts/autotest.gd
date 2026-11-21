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


## 현재 주문을 납품 가능할 때까지 강화한다. sure=true면 판정값을 성공 구간(100)으로 지정해 빨리 진행한다.
func forge_until_deliverable(extra: int = 0, sure: bool = false, limit: int = 4000) -> void:
	var n := 0
	while n < limit:
		n += 1
		if main.screen == Main.Screen.BLANK:
			await tap(JOY_BUTTON_A)
			await frames(3)
			continue
		if main.screen != Main.Screen.FORGE:
			return
		var gs := main.state
		var need: int = int(gs.order["min_level"]) + extra
		if gs.can_deliver() and (gs.level >= need or not gs.can_strike()):
			return
		if ForgeRules.heat_zone(gs.heat) == "hot" and gs.next_odds()["break"] > 0 and not sure:
			await tap(JOY_BUTTON_X)
			continue
		await strike_pad(100 if sure else -1)


## 납품 완료 → (장 완료) → (이벤트) → 장터 → 의뢰 선택까지 패드로 넘어간다
func advance_to_select() -> void:
	var S := Main.Screen
	var guard := 0
	while main.screen != S.ORDER_SELECT and guard < 30:
		guard += 1
		match main.screen:
			S.ORDER_DONE, S.CHAPTER_CLEAR:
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
	await tap(JOY_BUTTON_A)                          # 의뢰 받기
	await wait_screen(Main.Screen.BLANK)
	await tap(JOY_BUTTON_A)                          # 단조 시작
	await wait_screen(Main.Screen.FORGE)
	await forge_until_deliverable(0, sure)
	await tap(JOY_BUTTON_Y)
	await wait_screen(Main.Screen.ORDER_DONE)


# ─── 전체 흐름 ───────────────────────────────────────────────
func _full_flow() -> void:
	var S := Main.Screen
	await frames(10)
	check(main.screen == S.TITLE, "시작 화면은 타이틀")
	check(main.menu_items()[0]["id"] == "campaign" and not main.has_save, "저장 없음 → 첫 항목은 새 캠페인")
	var endless_item: Dictionary = main.menu_items()[item_index("endless")]
	check(endless_item["locked"] and not endless_item["enabled"], "무한 단조는 처음엔 잠김")
	await pad_to("endless")
	await tap(JOY_BUTTON_A)
	check(main.screen == S.TITLE and main.message_kind == "warn", "잠긴 무한 단조 선택 → 안내만")
	await pad_to("campaign")

	# ── 타이틀 → 새 캠페인 (패드 A) ──
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.ORDER_SELECT), "패드 A: 새 캠페인 → 의뢰 선택")
	var gs := main.state
	check(gs.gold == Balance.START_GOLD and gs.order_number == 0 and gs.offers.size() == 1 and gs.offers[0]["tutorial"], "첫 의뢰는 연습 의뢰 하나")
	check(main.device_style != "keyboard" and main.device_style != "mouse", "패드 입력 후 버튼 표기가 패드로 전환 (%s)" % main.device_style)
	check(main.has_save, "새 판 시작 즉시 자동 저장")
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.BLANK), "의뢰 받기 → 새 검 준비")
	check(main.menu_index == 2, "새 검 화면 기본 선택 = 단조 시작")
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.FORGE), "단조 시작 → 대장간")
	check(gs.has_sword() and gs.sword_id == "iron" and gs.level == 0, "무쇠 장검 +0 준비")
	var start_gold := gs.gold

	# ── 스틱·십자키로 행동 고르기 ──
	axis(JOY_AXIS_LEFT_X, 1.0)
	await frames(4)
	check(main.forge_focus == 1, "왼쪽 스틱 → 담금질 선택")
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
	var c1: int = main.strike_counter
	main.test_speed = 1.0
	main.debug_next_roll = 950
	var during_busy := 0
	for i in range(6):
		pad(JOY_BUTTON_A, true)
		await frames(1)
		pad(JOY_BUTTON_A, false)
		await frames(1)
		if main.busy:
			during_busy += 1
	await wait_idle()
	main.test_speed = 8.0
	check(during_busy >= 5 and main.strike_counter == c1 + 1, "연출 중 연타 6회 → 타격 1회 (%d, 연출 중 입력 %d)" % [main.strike_counter - c1, during_busy])

	# ── 키보드 ──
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

	# ── 담금질 (X) ──
	var h0 := gs.heat
	await tap(JOY_BUTTON_X)
	check(gs.heat == maxi(0, h0 - Balance.QUENCH_DROP), "X 담금질: 열 %d → %d" % [h0, gs.heat])

	# ── 마우스 ──
	var qpos := await region_center("forge", 1)
	mouse_move(qpos)
	await frames(3)
	check(main.forge_focus == 1 and main.device_style == "mouse", "마우스를 올리면 담금질 버튼 선택")
	var spos := await region_center("forge", 0)
	var c3: int = main.strike_counter
	main.debug_next_roll = 950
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

	# ── 첫 주문 완료 ──
	await forge_until_deliverable()
	check(gs.stats["break"] == 0, "연습 주문에서 파괴 없음")
	var reward := gs.current_reward()
	var bonus := gs.objective_bonus()
	var g_before := gs.gold
	await tap(JOY_BUTTON_Y)
	check(await wait_screen(S.ORDER_DONE), "Y 납품 → 납품 완료 화면")
	check(gs.gold == g_before + reward + bonus and gs.stars == 1, "보상 %d + 목표 보너스 %d, 별 1개" % [reward, bonus])
	check(Profile.is_done("first_delivery") and "first_delivery" in main.run_achievements, "도전과제 '첫 납품' 달성")
	check(main.toasts.any(func(x): return x["id"] == "first_delivery"), "도전과제 알림 대기열에 '첫 납품' (%d개)" % main.toasts.size())
	check(main.menu_items()[0]["id"] == "next", "납품 완료 → 계속")

	# ── 이벤트(있으면) → 장터 ──
	await tap(JOY_BUTTON_A)
	await frames(5)
	if main.screen == S.EVENT:
		check(main.menu_items().size() == 2, "이벤트 선택지 2개 (%s)" % gs.event["id"])
		await tap(JOY_BUTTON_DPAD_DOWN)
		check(main.menu_index == 1, "십자키로 이벤트 선택지 이동")
		await tap(JOY_BUTTON_A)
	check(await wait_screen(S.SHOP), "장터 열림")
	check(main.menu_items().size() == gs.shop["tools"].size() + 3, "장터 항목: 도구 + 고철·다시 진열·나가기")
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
	check(gs.has_tool(tid) and gs.gold == gold_b - gs.tool_price(tid), "패드로 도구 구매 (%s)" % tid)
	check(Sfx.played.has("buy"), "구매 효과음")
	# 도구함이 가득 찼을 때 교체 (패드)
	gs.gold += 100000
	gs.tools = ["precise_hammer", "heavy_anvil", "master_tongs", "bellows"]
	for t2 in gs.tools:
		gs.tool_paid[t2] = 100
	gs.shop["tools"] = ["apron", "slow_coals"]
	main.menu_index = 0
	await frames(3)
	await tap(JOY_BUTTON_A)
	check(main.shop_replace_id == "apron" and main.menu_items().size() == 5, "가득 찬 도구함 → 교체할 칸 고르기")
	await tap(JOY_BUTTON_B)
	check(main.shop_replace_id == "" and main.screen == S.SHOP, "B → 교체 취소")
	await tap(JOY_BUTTON_A)
	await tap(JOY_BUTTON_DPAD_DOWN)
	await tap(JOY_BUTTON_A)
	check(gs.has_tool("apron") and not gs.has_tool("heavy_anvil") and gs.tools.size() == 4, "두 번째 칸(묵직한 모루)을 가죽 앞치마로 교체")
	# 마우스로 고철 꾸러미 사고 장터 나가기
	var scrap_b := gs.scrap
	await wait_grace()
	await mouse_click(await region_center("menu", item_index("scrap")))
	check(gs.scrap == scrap_b + Balance.SCRAP_BUNDLE_SCRAP, "마우스 클릭으로 고철 꾸러미 구매")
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
	check(await wait_screen(S.BLANK) and gs.order["client"] == pick["client"] and int(gs.order["min_level"]) == int(pick["min_level"]), "고른 의뢰 수락 (%s +%d)" % [pick["client"], pick["min_level"]])
	await tap(JOY_BUTTON_A)
	await wait_screen(S.FORGE)
	check(gs.next_odds() == ForgeRules.get_odds(gs.sword_id, gs.level, gs.heat, gs.mods()), "도구 보정이 들어간 확률을 표시")
	await forge_until_deliverable(0, true)
	await tap(JOY_BUTTON_Y)
	check(await wait_screen(S.ORDER_DONE), "주문 2 납품")

	# ── 파괴 → 재도전 (주문 3) ──
	await advance_to_select()
	await tap(JOY_BUTTON_A)
	await wait_screen(S.BLANK)
	await tap(JOY_BUTTON_A)
	await wait_screen(S.FORGE)
	while gs.next_odds()["break"] == 0:
		await strike_pad(100)
	var breaks_before: int = gs.stats["break"]
	await strike_pad(999)
	check(gs.stats["break"] == breaks_before + 1, "파괴 판정 (판정값 999)")
	check(await wait_screen(S.BLANK), "파괴 후 새 검 준비 화면")
	check(not gs.has_sword() and gs.scrap > 0, "파괴 → 고철 %d 보유" % gs.scrap)
	await tap(JOY_BUTTON_DPAD_UP)
	await tap(JOY_BUTTON_DPAD_UP)
	check(main.menu_index == 0, "십자키 ↑ ↑ → 녹여넣기 행")
	var scrap_before := gs.scrap
	await tap(JOY_BUTTON_DPAD_RIGHT)
	check(main.blank_preforge == 1, "십자키 → 시작 단계 +1")
	await tap(JOY_BUTTON_DPAD_DOWN)
	await tap(JOY_BUTTON_DPAD_DOWN)
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.FORGE), "재도전 검 시작")
	check(gs.level == 1 and gs.scrap == scrap_before - ForgeRules.melt_cost(gs.sword_id, gs.mods()), "고철 투자로 +1부터 시작")
	await forge_until_deliverable(0, true)
	await tap(JOY_BUTTON_Y)
	await wait_screen(S.ORDER_DONE)

	# ── 나머지 주문 (판정값을 성공 구간으로 지정해 빠르게) ──
	var chapter_screens := 0
	for oi in range(3, Campaign.total_orders()):
		await advance_to_select()
		check(main.screen == S.ORDER_SELECT and gs.order_number == oi, "주문 %d 의뢰 선택" % (oi + 1))
		await play_order(true)
		check(main.screen == S.ORDER_DONE, "주문 %d 납품" % (oi + 1))
		if gs.last_delivery.get("chapter_done", false) and not gs.finished:
			await tap(JOY_BUTTON_A)
			if await wait_screen(S.CHAPTER_CLEAR, 200):
				chapter_screens += 1
	check(chapter_screens == 2, "1·2장 완료 화면 (%d)" % chapter_screens)
	check(gs.chapter_index == 2 and gs.stats["chapters_cleared"] == 3, "3장까지 완료")
	check(gs.finished, "마지막 의뢰 납품 → 캠페인 완료")
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.ENDING), "엔딩")
	check(Profile.is_done("campaign") and Profile.endless_unlocked(), "도전과제 '대관식의 검' → 무한 단조 해금")
	check(int(Profile.life["campaign_clears"]) == 1 and int(Profile.records["best_gold"]) == gs.gold, "클리어 기록 저장")
	check(not main.has_save, "엔딩 후 진행 저장 삭제")
	check(Sfx.played.has("ending"), "엔딩 효과음")

	# ── 엔딩 → 무한 단조 ──
	check(item_index("endless") == 1, "엔딩 메뉴에 무한 단조")
	await tap(JOY_BUTTON_DPAD_RIGHT)
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.ORDER_SELECT), "무한 단조 시작")
	gs = main.state
	check(gs.mode == "endless" and gs.gold == Balance.ENDLESS_START_GOLD and gs.offers.size() == 2, "무한 단조 초기 상태")
	await play_order(true)
	check(gs.order_number == 1 and gs.stats["endless_orders"] == 1, "무한 단조 주문 1 납품")
	await advance_to_select()

	# ── 저장하고 타이틀로 → 이어하기 ──
	var saved_gold := gs.gold
	var saved_hist := gs.history.duplicate()
	await tap(JOY_BUTTON_B)
	check(await wait_screen(S.PAUSE), "B → 일시 정지")
	await pad_to("title")
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.TITLE), "저장하고 타이틀로")
	check(main.has_save and main.menu_items()[0]["id"] == "continue", "타이틀 첫 항목 = 이어하기")
	main.state = GameState.new()                       # 메모리의 판을 지워도
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.ORDER_SELECT), "이어하기 → 의뢰 선택 화면")
	gs = main.state
	check(gs.mode == "endless" and gs.gold == saved_gold and gs.history == saved_hist and gs.order_number == 1, "이어하기로 같은 판 복원")

	# ── 새 판 확인 대화상자 ──
	await tap(JOY_BUTTON_B)
	await wait_screen(S.PAUSE)
	await pad_to("restart")
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.CONFIRM) and main.menu_index == 1, "확인 대화상자 (기본 '아니오')")
	await tap(JOY_BUTTON_B)
	check(await wait_screen(S.PAUSE) and main.menu_items()[main.menu_index]["id"] == "restart", "B → 확인 취소 (포커스 복귀)")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.CONFIRM)
	await tap(JOY_BUTTON_DPAD_UP)
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.ORDER_SELECT) and main.state.order_number == 0 and main.state.mode == "endless", "예 → 같은 모드로 새 판")
	gs = main.state

	# ── 패드 연결 끊김 ──
	await tap(JOY_BUTTON_A)
	await wait_screen(S.BLANK)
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

	# ── 파산 → 바로 새 판 ──
	await wait_grace()
	gs.gold = 0
	gs.scrap = 0
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.GAMEOVER), "금화·고철이 없으면 파산 화면")
	check(Profile.is_done("bankrupt") and not main.has_save, "도전과제 '빈털터리' · 진행 저장 삭제")
	await tap(JOY_BUTTON_A)
	check(await wait_screen(S.ORDER_SELECT) and main.state.gold == Balance.ENDLESS_START_GOLD, "파산 → 바로 새 판")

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
	var cpos := await region_center("menu", item_index("campaign"))
	mouse_move(cpos)
	await frames(3)
	check(main.menu_index == item_index("campaign"), "마우스 가리키기로 메뉴 선택")
	await wait_grace()
	await mouse_click(cpos)
	check(await wait_screen(S.CONFIRM), "진행 중인 판이 있으면 새 캠페인 확인")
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
	await mouse_click(await region_center("menu", item_index("campaign")))
	await wait_screen(S.CONFIRM)
	await wait_grace()
	await mouse_click(await region_center("menu", 0))
	check(await wait_screen(S.ORDER_SELECT) and main.state.mode == "campaign" and main.state.order_number == 0, "마우스: 예 → 새 캠페인")
	await wait_grace()
	await mouse_click(await region_center("menu", 0))
	check(await wait_screen(S.BLANK), "마우스 클릭 → 의뢰 받기")
	await wait_grace()
	await mouse_click(await region_center("menu", 2))
	check(await wait_screen(S.FORGE), "마우스 클릭 → 단조 시작")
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
	for id in ["first_delivery", "chapter1", "level10", "first_break", "guard_save", "streak10"]:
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
	await pad_to("campaign")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.ORDER_SELECT)
	await frames(20)
	await shot("select_tutorial")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.BLANK)
	await frames(10)
	await shot("blank")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.FORGE)
	await frames(60)
	await shot("forge_start")
	var gs := main.state
	await wait_grace()
	main.debug_next_roll = 0
	await tap(JOY_BUTTON_A)
	await get_tree().create_timer(0.42).timeout
	await shot("result_great")
	await wait_idle()
	main.debug_next_roll = 999
	await tap(JOY_BUTTON_A)
	await get_tree().create_timer(0.36).timeout
	await shot("result_hold")
	await wait_idle()
	await frames(30)
	await shot("forge_tip")
	await forge_until_deliverable(0, true)
	await tap(JOY_BUTTON_Y)
	await wait_screen(S.ORDER_DONE)
	await get_tree().create_timer(1.2).timeout
	await shot("order_done")
	# 이벤트
	gs.phase = "event"
	gs.gold = 900
	gs.event = {"id": "old_chest", "tool": "lucky_horseshoe", "scrap": 6}
	main._go(S.EVENT)
	await frames(20)
	await shot("event_chest")
	gs.event = {"id": "wandering_smith", "cost": 60, "levels": 2}
	await frames(5)
	await shot("event_smith")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.SHOP)
	await frames(20)
	gs.shop["tools"] = ["precise_hammer", "heavy_anvil", "chain_flame"]
	gs.tools = ["apron"]
	gs.tool_paid = {"apron": 150}
	await frames(5)
	await shot("shop")
	gs.tools = ["apron", "slow_coals", "master_tongs", "scrap_magnet"]
	await tap(JOY_BUTTON_A)
	await frames(10)
	await shot("shop_replace")
	await tap(JOY_BUTTON_B)
	await tap(JOY_BUTTON_DPAD_UP)
	await tap(JOY_BUTTON_A)
	await wait_screen(S.ORDER_SELECT)
	await frames(20)
	await shot("select_two")
	# 중반: 도구 4개를 단 세검 +9 과열
	await tap(JOY_BUTTON_DPAD_RIGHT)
	await tap(JOY_BUTTON_A)
	await wait_screen(S.BLANK)
	await frames(10)
	await shot("blank_bonus")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.FORGE)
	gs.gold = 1400
	gs.scrap = 14
	gs.level = 9
	gs.heat = 82
	gs.guard = 1
	gs.success_streak = 3
	gs.tools = ["precise_hammer", "chain_flame", "heavy_anvil", "master_tongs"]
	gs.stars = 3
	main._msg("", "")
	main.toasts = []
	await frames(40)
	await shot("forge_tools_hot")
	await _guide_shot("forge_guide", [
		[Rect2(16, 66, 296, 482), Vector2(312, 66)],          # ① 주문·보상·보너스 목표·모루 위의 검
		[Rect2(968, 66, 296, 482), Vector2(968, 66)],         # ② 다음 타격 확률·비용·도구
		[Rect2(410, 318, 460, 90), Vector2(410, 318)],        # ③ 모루 위의 검
		[Rect2(330, 452, 546, 72), Vector2(330, 452)],        # ④ 열 게이지
		[Rect2(218, 560, 844, 92), Vector2(218, 560)],        # ⑤ 행동 버튼
		[Rect2(500, 4, 280, 48), Vector2(492, 28)],           # ⑥ 장·주문 진행
		[Rect2(850, 4, 424, 48), Vector2(842, 28)],           # ⑦ 별·금화·고철
	])
	gs.guard = 0
	main.debug_next_roll = 999
	await tap(JOY_BUTTON_A)
	await get_tree().create_timer(0.5).timeout
	await shot("result_break")
	await wait_idle()
	await wait_screen(S.BLANK)
	await frames(15)
	await shot("blank_after_break")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.FORGE)
	gs.level = int(gs.order["min_level"])
	gs.heat = 50
	await frames(20)
	await tap(JOY_BUTTON_Y)
	await wait_screen(S.ORDER_DONE)
	# 장 완료 화면
	gs.last_delivery["chapter_done"] = true
	gs.last_delivery["chapter_stars"] = 4
	gs.last_delivery["chapter_stars_total"] = 5
	gs.phase = "chapter"
	main.message_time = 0.0
	main._go(S.CHAPTER_CLEAR)
	await get_tree().create_timer(1.2).timeout
	await shot("chapter_clear")
	# 도전과제 알림
	main.toasts = [{"id": "streak10", "t": 0.5}]
	gs.phase = "forge"
	main._go(S.FORGE)
	await frames(10)
	main.toasts = [{"id": "streak10", "t": 0.6}]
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
	# 엔딩
	gs.finished = true
	gs.gold = 16800
	gs.stars = 14
	gs.stats["objectives_total"] = 15
	gs.stats["strikes"] = 412
	gs.stats["great"] = 21
	gs.stats["break"] = 9
	gs.stats["best_level"] = 17
	gs.stats["max_streak"] = 8
	gs.play_time = 1832.0
	main.run_achievements = ["first_delivery", "chapter1", "chapter2", "campaign"]
	gs.stats["campaign_clear"] = 1
	Profile.achievements["campaign"] = 1
	main._enter_ending()
	main.toasts = []
	await frames(40)
	await shot("ending")
	await tap(JOY_BUTTON_DPAD_RIGHT)
	await tap(JOY_BUTTON_A)
	await wait_screen(S.ORDER_SELECT)
	await frames(10)
	await shot("endless_select")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.BLANK)
	await tap(JOY_BUTTON_A)
	await wait_screen(S.FORGE)
	main.state.order_number = 7
	main.toasts = []
	await frames(20)
	await shot("endless_forge")
	await tap(JOY_BUTTON_B)
	await wait_screen(S.PAUSE)
	await frames(10)
	await shot("pause")
	await tap(JOY_BUTTON_B)
	main.state.gold = 0
	main.state.scrap = 0
	main._check_bankrupt()
	await frames(30)
	await shot("gameover_endless")
	await tap(JOY_BUTTON_B)
	await pad_to("title")
	await tap(JOY_BUTTON_A)
	await wait_screen(S.TITLE)
	main.toasts = []
	await frames(10)
	await shot("title_after")
	# 캠페인 파산 + 키보드·마우스 버튼 표기
	await pad_to("campaign")
	await tap_key(KEY_SPACE)
	await wait_screen(S.ORDER_SELECT)
	await tap_key(KEY_SPACE)
	await wait_screen(S.BLANK)
	await tap_key(KEY_SPACE)
	await wait_screen(S.FORGE)
	await frames(30)
	await shot("forge_keyboard_hints")
	mouse_move(await region_center("forge", 2))
	await frames(20)
	await shot("forge_mouse_hints")
	main.state.gold = 0
	main.state.scrap = 0
	main._check_bankrupt()
	await frames(30)
	await shot("gameover_campaign")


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
