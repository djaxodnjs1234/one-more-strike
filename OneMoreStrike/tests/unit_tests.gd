## 규칙 단위 테스트.
## 실행: godot --headless --path . -s res://tests/unit_tests.gd
extends SceneTree

var _passed := 0
var _failed := 0
var _current := ""


func _init() -> void:
	var tests := [
		"test_odds_sum_and_range",
		"test_tool_mods_keep_odds_valid",
		"test_zero_break_levels",
		"test_heat_zone_boundaries",
		"test_heat_effects_direction",
		"test_tool_effects_direction",
		"test_pick_outcome_boundaries",
		"test_zero_probability_never_drawn",
		"test_display_matches_judgement",
		"test_roll_distribution",
		"test_seed_reproducible",
		"test_save_load_roundtrip",
		"test_costs_and_rewards",
		"test_max_level_clamp",
		"test_break_and_retry",
		"test_guard_blocks_break",
		"test_preforge_and_scrap",
		"test_auto_sell_scrap",
		"test_bankrupt_detection",
		"test_campaign_structure",
		"test_offers_and_objectives",
		"test_objective_status",
		"test_shop_rules",
		"test_events",
		"test_full_campaign_by_rules",
		"test_endless_mode",
		"test_achievement_data",
		"test_localization_complete",
		"test_permille_format",
	]
	for t in tests:
		_current = t
		call(t)
	print("")
	print("UNIT TESTS: %d passed, %d failed" % [_passed, _failed])
	quit(1 if _failed > 0 else 0)


func check(cond: bool, msg: String) -> void:
	if cond:
		_passed += 1
	else:
		_failed += 1
		printerr("  FAIL [%s] %s" % [_current, msg])


## 주문을 정해 바로 대장간 단계로 들어간 상태를 만든다 (테스트 편의)
func _forge_state(seed_v: int, sword: String, min_level: int, gold: int = 100000) -> GameState:
	var gs := GameState.new()
	gs.new_game(seed_v)
	gs.offers = [{"id": "t", "client": "baker", "sword": sword, "min_level": min_level,
		"reward": ForgeRules.base_reward(sword, min_level), "objectives": [], "boss": false, "final": false, "tutorial": false, "chapter": 0}]
	gs.accept_offer(0)
	gs.gold = gold
	return gs


# ─────────────────────────────────────────────────────────────
func test_odds_sum_and_range() -> void:
	var cases := 0
	var bad := 0
	for id in Balance.SWORD_IDS:
		for lv in range(Balance.MAX_LEVEL):
			for ht in range(Balance.HEAT_MAX + 1):
				var o := ForgeRules.get_odds(id, lv, ht)
				if not _valid(o):
					bad += 1
				cases += 1
	check(bad == 0, "확률 합계/범위 위반 %d건 (총 %d 조합)" % [bad, cases])
	check(cases == Balance.SWORD_IDS.size() * Balance.MAX_LEVEL * (Balance.HEAT_MAX + 1), "조합 수 %d" % cases)
	var o2 := ForgeRules.get_odds("iron", -5, -20)
	var o3 := ForgeRules.get_odds("iron", 999, 999)
	check(_sum(o2) == 1000 and _sum(o3) == 1000, "범위 밖 입력 클램프")


func _valid(o: Dictionary) -> bool:
	var s := 0
	for k in Balance.OUTCOMES:
		s += int(o[k])
		if o[k] < 0 or o[k] > ForgeRules.PRECISION:
			return false
	return s == ForgeRules.PRECISION and o["break"] <= int(Balance.BREAK_CAP * 10)


## 도구 조합(무작위 300가지 + 전부 장착)과 연속 기록 보정을 넣어도 합계 1000·범위·0% 보존
func test_tool_mods_keep_odds_valid() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	var bad := 0
	var zero_break_violations := 0
	var combos := 0
	for c in range(301):
		var gs := GameState.new()
		gs.new_game(c)
		if c == 300:
			gs.tools = Balance.TOOL_IDS.duplicate()
		else:
			for id in Balance.TOOL_IDS:
				if rng.randf() < 0.3:
					gs.tools.append(id)
		gs.success_streak = rng.randi_range(0, 12)
		gs.hold_chain = rng.randi_range(0, 5)
		gs.order_mods = {"reward_mul": 1.25, "strike_mul": 0.5}
		var m := gs.mods()
		for id in Balance.SWORD_IDS:
			for lv in range(0, Balance.MAX_LEVEL, 3):
				for ht in [0, 24, 25, 50, 64, 65, 80, 100]:
					var o := ForgeRules.get_odds(id, lv, ht, m)
					combos += 1
					if not _valid(o):
						bad += 1
					if int(Balance.BASE_ODDS[lv][3]) == 0 and o["break"] != 0:
						zero_break_violations += 1
	check(bad == 0, "도구 보정 후 확률 위반 %d건 / %d" % [bad, combos])
	check(zero_break_violations == 0, "연습 구간 파괴 0%%는 어떤 도구로도 생기지 않음 (%d)" % zero_break_violations)


func test_zero_break_levels() -> void:
	for id in Balance.SWORD_IDS:
		for lv in range(_safe_levels()):
			for ht in range(Balance.HEAT_MAX + 1):
				var o := ForgeRules.get_odds(id, lv, ht)
				if o["break"] != 0:
					check(false, "%s +%d 열%d 파괴 %d" % [id, lv, ht, o["break"]])
					return
	check(_safe_levels() >= 3, "연습 구간 +0~+%d 파괴 0%%" % (_safe_levels() - 1))
	check(ForgeRules.get_odds("iron", _safe_levels(), 40)["break"] > 0, "연습 구간 다음부터 파괴 확률 존재")
	check(int(Balance.FIXED_ORDERS["tutorial"]["min_level"]) <= _safe_levels(), "연습 의뢰 요구 단계가 연습 구간 안")


func test_heat_zone_boundaries() -> void:
	check(ForgeRules.heat_zone(0) == "cold", "열 0 냉각")
	check(ForgeRules.heat_zone(24) == "cold", "열 24 냉각")
	check(ForgeRules.heat_zone(25) == "warm", "열 25 적온")
	check(ForgeRules.heat_zone(64) == "warm", "열 64 적온")
	check(ForgeRules.heat_zone(65) == "hot", "열 65 과열")
	check(ForgeRules.heat_zone(100) == "hot", "열 100 과열")
	check(ForgeRules.get_odds("rapier", 6, 25) == ForgeRules.get_odds("rapier", 6, 64), "적온 양끝 동일")
	check(ForgeRules.get_odds("rapier", 6, 24) != ForgeRules.get_odds("rapier", 6, 25), "냉각/적온 경계 차이")
	check(ForgeRules.get_odds("rapier", 6, 64) != ForgeRules.get_odds("rapier", 6, 65), "적온/과열 경계 차이")
	check(is_equal_approx(ForgeRules.hot_t(65), 0.0) and is_equal_approx(ForgeRules.hot_t(100), 1.0), "과열 진행도 0~1")
	check(ForgeRules.heat_after_strike("iron", 95) == 100, "열 상한 100")
	check(ForgeRules.heat_after_quench(10) == 0, "열 하한 0")


func test_heat_effects_direction() -> void:
	var warm := ForgeRules.get_odds("obsidian", 7, 50)
	var cold := ForgeRules.get_odds("obsidian", 7, 10)
	var hot := ForgeRules.get_odds("obsidian", 7, 90)
	check(cold["success"] < warm["success"] and cold["hold"] > warm["hold"], "냉각: 성공↓ 유지↑")
	check(cold["break"] == warm["break"], "냉각: 파괴 변화 없음")
	check(hot["great"] > warm["great"] and hot["break"] > warm["break"], "과열: 대성공↑ 파괴↑")
	var hot65 := ForgeRules.get_odds("obsidian", 7, 65)
	check(hot["break"] > hot65["break"], "과열이 심할수록 파괴↑")
	check(ForgeRules.get_odds("iron", 8, 50)["break"] < ForgeRules.get_odds("obsidian", 8, 50)["break"], "무쇠 < 흑요 파괴")


func _mods_with(tools: Array, streak: int = 0, holds: int = 0) -> Dictionary:
	var gs := GameState.new()
	gs.new_game(1)
	gs.tools = tools
	gs.success_streak = streak
	gs.hold_chain = holds
	return gs.mods()


func test_tool_effects_direction() -> void:
	var base := ForgeRules.get_odds("rapier", 9, 50)
	check(ForgeRules.get_odds("rapier", 9, 50, _mods_with(["precise_hammer"]))["great"] == base["great"] + 20, "정밀 망치: 대성공 +2.0%p")
	check(ForgeRules.get_odds("rapier", 9, 50, _mods_with(["heavy_anvil"]))["break"] < base["break"], "묵직한 모루: 파괴↓")
	var tongs := ForgeRules.get_odds("rapier", 9, 50, _mods_with(["master_tongs"]))
	check(tongs["success"] == base["success"] + 40 and tongs["hold"] == base["hold"] - 40, "장인의 집게: 적온 성공 +4%p (유지에서)")
	check(ForgeRules.get_odds("rapier", 9, 10, _mods_with(["master_tongs"])) == ForgeRules.get_odds("rapier", 9, 10), "장인의 집게: 냉각에서는 효과 없음")
	check(ForgeRules.get_odds("rapier", 9, 90, _mods_with(["bellows"]))["great"] > ForgeRules.get_odds("rapier", 9, 90)["great"], "용의 풀무: 과열 대성공↑")
	check(ForgeRules.get_odds("rapier", 9, 10, _mods_with(["frost_stone"]))["success"] > ForgeRules.get_odds("rapier", 9, 10)["success"], "서리 숫돌: 냉각 불이익↓")
	var gam := ForgeRules.get_odds("rapier", 9, 50, _mods_with(["gambler_die"]))
	check(gam["great"] > base["great"] and gam["break"] > base["break"], "도박사의 주사위: 대성공↑ 파괴↑")
	var ch0 := ForgeRules.get_odds("rapier", 9, 50, _mods_with(["chain_flame"], 0))
	var ch3 := ForgeRules.get_odds("rapier", 9, 50, _mods_with(["chain_flame"], 3))
	var ch20 := ForgeRules.get_odds("rapier", 9, 50, _mods_with(["chain_flame"], 20))
	check(ch0 == base and ch3["great"] == base["great"] + 30 and ch20["great"] == base["great"] + 60, "연쇄 불꽃: 연속 성공당 +1%p, 최대 +6%p")
	var hs := ForgeRules.get_odds("rapier", 9, 50, _mods_with(["lucky_horseshoe"], 0, 2))
	check(hs["success"] == base["success"] + 100, "행운의 편자: 유지 2번 → 성공 +10%p")
	var m := _mods_with(["apron", "slow_coals", "spirit_bucket", "scrap_magnet", "merchant_scale", "crucible", "honor_badge"])
	check(ForgeRules.strike_cost("obsidian", 10, m) == int(round((4 + 20) * 0.8)), "가죽 앞치마: 타격 비용 -20%")
	check(ForgeRules.heat_after_strike("rapier", 40, m) == 40 + 18 - 4, "느린 숯: 열 상승 -4")
	check(ForgeRules.heat_after_quench(80, m) == 80 - 55, "정령의 물통: 담금질 -55")
	check(ForgeRules.scrap_from_break("rapier", 8, m) == int(floor((3 + 12) * 1.5)), "고철 자석: 고철 ×1.5")
	var order := {"reward": 1000, "min_level": 5}
	check(ForgeRules.reward_for(order, 5, m) == 1150, "상인의 저울: 보상 +15%")
	check(ForgeRules.objective_bonus(order, m) == 600, "명예의 휘장: 목표 보너스 ×2")
	check(ForgeRules.melt_cost("obsidian", m) == 4 and ForgeRules.max_preforge(m) == 5, "재활용 도가니: 녹여넣기 -1, 최대 +5")


func test_pick_outcome_boundaries() -> void:
	var o := {"great": 100, "success": 500, "hold": 250, "break": 150}
	check(ForgeRules.pick_outcome(o, 0) == "great", "roll 0")
	check(ForgeRules.pick_outcome(o, 99) == "great", "roll 99 (대성공 마지막 칸)")
	check(ForgeRules.pick_outcome(o, 100) == "success", "roll 100 (성공 첫 칸)")
	check(ForgeRules.pick_outcome(o, 599) == "success", "roll 599")
	check(ForgeRules.pick_outcome(o, 600) == "hold", "roll 600")
	check(ForgeRules.pick_outcome(o, 849) == "hold", "roll 849")
	check(ForgeRules.pick_outcome(o, 850) == "break", "roll 850")
	check(ForgeRules.pick_outcome(o, 999) == "break", "roll 999")
	check(ForgeRules.outcome_range(o, "hold") == Vector2i(600, 850), "구간 계산")


func test_zero_probability_never_drawn() -> void:
	var o := ForgeRules.get_odds("iron", 0, 90, _mods_with(["gambler_die", "precise_hammer"]))
	var seen := {}
	for r in range(ForgeRules.PRECISION):
		seen[ForgeRules.pick_outcome(o, r)] = true
	check(not seen.has("break"), "0% 결과는 어떤 난수에서도 나오지 않음")
	for k in Balance.OUTCOMES:
		if o[k] > 0:
			check(seen.has(k), "%s 구간 존재" % k)


func test_display_matches_judgement() -> void:
	# 화면은 next_odds()를 표시한다. strike()가 기록한 판정 확률이 그 값과 같아야 한다 (도구·연속 기록 포함).
	var gs := _forge_state(7, "rapier", 20)
	gs.tools = ["chain_flame", "lucky_horseshoe", "master_tongs", "gambler_die"]
	gs.start_sword(0, false)
	var mismatches := 0
	for i in range(400):
		if not gs.has_sword():
			gs.start_sword(0, false)
		if gs.heat >= 65 and gs.level >= 3:
			gs.quench()
		var shown := gs.next_odds()
		var cost := gs.strike_cost()
		var r := gs.strike()
		if r["odds"] != shown or r["cost"] != cost:
			mismatches += 1
		if ForgeRules.pick_outcome(shown, r["roll"]) != r["outcome"]:
			mismatches += 1
		if gs.has_sword() and gs.level >= Balance.MAX_LEVEL - 1:
			gs.level = 3
	check(mismatches == 0, "표시 확률·비용 = 판정 확률·비용 (불일치 %d)" % mismatches)


func test_roll_distribution() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var o := ForgeRules.get_odds("rapier", 6, 70)
	var counts := {"great": 0, "success": 0, "hold": 0, "break": 0}
	var n := 200000
	for i in range(n):
		counts[ForgeRules.pick_outcome(o, rng.randi_range(0, 999))] += 1
	for k in Balance.OUTCOMES:
		var expected := float(o[k]) / 1000.0
		var got := float(counts[k]) / n
		check(absf(got - expected) < 0.006, "%s 기대 %.3f 실제 %.3f" % [k, expected, got])


## 간단한 자동 플레이어: 납품 가능하면 납품, 과열이면 담금질, 장터에서는 살 수 있는 첫 도구를 산다
func _auto_step(gs: GameState) -> void:
	match gs.phase:
		"select":
			gs.accept_offer(0)
		"blank":
			gs.start_sword(gs.max_affordable_preforge(false), false)
		"forge":
			if gs.can_deliver():
				gs.deliver()
			elif ForgeRules.heat_zone(gs.heat) == "hot" and gs.level >= 3:
				gs.quench()
			else:
				gs.strike()
		"done":
			gs.advance_from_done()
		"chapter":
			gs.advance_from_chapter()
		"event":
			if gs.event_option_block(0) == "":
				gs.choose_event(0)
			else:
				gs.choose_event(1)
		"shop":
			for id in gs.shop["tools"].duplicate():
				if gs.buy_tool_block(id) == "":
					gs.buy_tool(id)
					break
			gs.leave_shop()


func _scripted_run(seed_v: int, steps: int = 400) -> GameState:
	var gs := GameState.new()
	gs.new_game(seed_v)
	gs.gold = 5000
	for i in range(steps):
		if gs.finished or gs.bankrupt:
			break
		_auto_step(gs)
	return gs


func test_seed_reproducible() -> void:
	var a := _scripted_run(424242)
	var b := _scripted_run(424242)
	var c := _scripted_run(9999)
	check(a.history == b.history, "같은 시드 → 같은 결과 순서")
	check(a.gold == b.gold and a.scrap == b.scrap and a.order_number == b.order_number and a.tools == b.tools, "같은 시드 → 같은 최종 상태 (의뢰·장터 포함)")
	check(a.history != c.history, "다른 시드 → 다른 결과")
	check(a.history.size() > 40, "충분한 타격 수 (%d)" % a.history.size())


## 저장 → 불러오기 → 이어서 진행한 결과가 끊김 없이 진행한 결과와 완전히 같아야 한다
func test_save_load_roundtrip() -> void:
	var a := GameState.new()
	a.new_game(31337)
	a.gold = 5000
	var b := GameState.new()
	b.new_game(31337)
	b.gold = 5000
	var mid_ok := true
	for i in range(500):
		if a.finished or a.bankrupt:
			break
		if i % 37 == 0:
			var text := var_to_str(b.to_dict())
			var fresh := GameState.new()
			mid_ok = mid_ok and fresh.from_dict(str_to_var(text))
			b = fresh
		_auto_step(a)
		_auto_step(b)
	check(mid_ok, "저장 데이터 불러오기 성공")
	check(a.history == b.history, "저장·불러오기를 반복해도 같은 결과 순서 (%d타)" % a.history.size())
	check(a.to_dict() == b.to_dict(), "최종 상태 전체 일치")
	var bad := GameState.new()
	check(not bad.from_dict({"save_version": 999}), "다른 저장 버전은 거부")
	check(RunSave._parse("") == null and RunSave._parse("   ") == null, "빈 저장 파일 처리")


func test_costs_and_rewards() -> void:
	var iron: Dictionary = Balance.SWORDS["iron"]
	var obs: Dictionary = Balance.SWORDS["obsidian"]
	check(ForgeRules.strike_cost("iron", 0) == iron["strike_base"], "무쇠 +0 타격 비용")
	check(ForgeRules.strike_cost("obsidian", 5) == obs["strike_base"] + 5 * obs["strike_step"], "흑요 +5 타격 비용")
	var order := {"reward": 340, "min_level": 8}
	check(ForgeRules.reward_for(order, 7) == 0, "미달 보상 0")
	check(ForgeRules.reward_for(order, 8) == 340, "최소 단계 = 기본 보상")
	check(ForgeRules.reward_for(order, 10) == int(round(340 * 1.3 * 1.3)), "초과 2단계 복리")
	check(ForgeRules.base_reward("iron", 4) == 100, "무쇠 +4 기본 보상 100")
	check(ForgeRules.base_reward("obsidian", 14, true) > ForgeRules.base_reward("obsidian", 14), "큰 의뢰 보상 가산")
	var rap: Dictionary = Balance.SWORDS["rapier"]
	check(ForgeRules.scrap_from_break("rapier", 5) == rap["scrap_base"] + int(floor(5 * rap["scrap_per_level"])), "세검 +5 파괴 고철")
	var e := ForgeRules.expected_strikes("rapier", 8)
	check(e > 8.0 and e < 30.0, "+8까지 기대 타격 수 %.1f" % e)


func test_max_level_clamp() -> void:
	var mx := Balance.MAX_LEVEL
	check(ForgeRules.level_after(mx - 1, "great") == mx, "최고 단계 직전 대성공 → 최고 단계 (넘지 않음)")
	check(ForgeRules.level_after(mx, "success") == mx, "상한 유지")
	var gs := _forge_state(1, "iron", 4)
	gs.start_sword(0, false)
	gs.level = Balance.MAX_LEVEL
	check(not gs.can_strike(), "최고 단계에서는 타격 불가")
	check(gs.strike_block_reason() != "", "이유 표시")


func test_break_and_retry() -> void:
	var gs := _forge_state(5, "rapier", 8, 1000)
	check(gs.start_sword(0, false)["ok"], "새 검 시작")
	gs.level = 6
	gs.heat = 50
	var odds := gs.next_odds()
	var r := gs.strike(999)                 # 마지막 칸 = 파괴
	check(r["outcome"] == "break" and not r["guarded"], "파괴 판정")
	check(not gs.has_sword() and gs.phase == "blank", "파괴 후 모루가 비고 새 검 단계")
	check(r["scrap_gain"] == ForgeRules.scrap_from_break("rapier", 6), "고철 획득량")
	check(gs.scrap == r["scrap_gain"], "고철 보유")
	check(gs.stats["break"] == 1 and gs.order_stats["breaks"] == 1, "파괴 통계")
	check(odds["break"] > 0, "파괴 확률 존재")
	check(not gs.bankrupt, "파괴 후에도 파산 아님")
	check(gs.can_start_sword(0, false), "재도전 가능")
	var res := gs.start_sword(1, false)
	check(res["ok"] and gs.level == 1 and gs.sword_id == "rapier", "고철로 +1 시작")
	check(gs.order_stats["scrap_used"] == ForgeRules.melt_cost("rapier"), "고철 사용 기록")
	check(gs.heat == Balance.HEAT_START, "새 검 열 초기화")


func test_guard_blocks_break() -> void:
	var gs := _forge_state(5, "iron", 4, 1000)
	gs.scrap = Balance.GUARD_SCRAP_COST
	check(gs.start_sword(0, true)["ok"], "받침쇠 장착")
	check(gs.guard == 1 and gs.scrap == 0, "받침쇠 1회, 고철 차감")
	gs.level = 8
	var r := gs.strike(999)
	check(r["outcome"] == "break" and r["guarded"], "받침쇠가 파괴를 막음")
	check(gs.has_sword() and gs.level == 8 and gs.guard == 0, "검·단계 유지, 받침쇠 소모")
	check(gs.stats["break"] == 0 and gs.stats["guard_saves"] == 1 and gs.order_stats["breaks"] == 0, "통계")
	var r2 := gs.strike(999)
	check(r2["outcome"] == "break" and not r2["guarded"] and not gs.has_sword(), "두 번째는 파괴")
	# 수호 부적: 주문마다 첫 검에 무료 받침쇠
	var g2 := GameState.new()
	g2.new_game(3)
	g2.tools = ["ward_charm"]
	g2.accept_offer(0)
	g2.start_sword(0, false)
	check(g2.guard == 1 and g2.scrap == 0, "수호 부적: 무료 받침쇠 1개")
	g2.level = 8
	g2.strike(999)
	g2.strike(999)
	g2.start_sword(0, false)
	check(g2.guard == 0, "수호 부적은 주문마다 첫 검만")


func test_preforge_and_scrap() -> void:
	var gs := _forge_state(3, "iron", 6)
	gs.scrap = 5
	check(gs.max_affordable_preforge(false) == 1, "고철 5 → 무쇠 +1까지")
	check(not gs.can_start_sword(2, false), "고철 부족 시 +2 불가")
	check(not gs.can_start_sword(0, true), "받침쇠 6 필요")
	gs.scrap = 100
	check(gs.max_affordable_preforge(false) == Balance.MAX_PREFORGE, "상한 +%d" % Balance.MAX_PREFORGE)
	check(not gs.can_start_sword(Balance.MAX_PREFORGE + 1, false), "상한 초과 불가")
	var before := gs.scrap
	gs.start_sword(3, true)
	check(gs.scrap == before - 3 * 3 - Balance.GUARD_SCRAP_COST and gs.level == 3 and gs.guard == 1, "녹여넣기+받침쇠 고철 사용")


func test_auto_sell_scrap() -> void:
	var gs := _forge_state(3, "iron", 4, 2)
	gs.scrap = 10
	check(gs.scrap_to_sell_for(15) == int(ceil(13.0 / Balance.SCRAP_SELL_PRICE)), "13금 부족 → 고철 자동 매각 수")
	var blank := gs.blank_gold_cost()
	var need := int(ceil(float(blank - 2) / Balance.SCRAP_SELL_PRICE))
	var r := gs.start_sword(0, false)
	check(r["ok"] and r["scrap_sold"] == need and gs.scrap == 10 - need, "자동 매각 후 시작")
	check(gs.gold == 2 + need * Balance.SCRAP_SELL_PRICE - blank and gs.gold >= 0, "남은 금화")
	gs.gold = 0
	gs.scrap = 0
	check(not gs.can_strike(), "돈·고철 없으면 타격 불가")


func test_bankrupt_detection() -> void:
	var gs := _forge_state(3, "iron", 4, 0)
	gs.scrap = 0
	gs._update_bankrupt()
	check(gs.bankrupt, "검 없음 + 돈 없음 = 파산")
	gs.gold = gs.blank_gold_cost()
	gs._update_bankrupt()
	check(not gs.bankrupt, "새 검 살 돈 있음")
	gs.start_sword(0, false)
	check(gs.gold == 0 and gs.bankrupt, "검은 있지만 타격·납품 불가 = 파산")
	gs.level = int(gs.order["min_level"])
	gs._update_bankrupt()
	check(not gs.bankrupt, "납품 가능하면 파산 아님")
	gs.phase = "shop"
	gs.gold = 0
	gs._update_bankrupt()
	check(not gs.bankrupt, "장터·의뢰 선택 중에는 파산 판정 안 함")


func test_campaign_structure() -> void:
	check(Campaign.chapter_count() == 3 and Campaign.total_orders() == 12, "3장 × 주문 4개 = 12")
	for c in range(Campaign.chapter_count()):
		var slots: Array = Balance.CHAPTERS[c]["slots"]
		check(slots.back().has("fixed"), "%d장의 마지막은 고정 큰 의뢰" % (c + 1))
		var fx: Dictionary = Balance.FIXED_ORDERS[slots.back()["fixed"]]
		check(fx.get("boss", false) and (fx["objectives"] as Array).size() == 2, "%d장 큰 의뢰: 목표 2개" % (c + 1))
	check(Balance.FIXED_ORDERS["boss_capital"].get("final", false), "3장 큰 의뢰 = 마지막 의뢰")
	check(Balance.CHAPTERS[0]["slots"][0].get("fixed", "") == "tutorial", "첫 의뢰는 연습")
	# 요구 단계가 장마다 오른다
	var prev_max := 0
	for c in range(Campaign.chapter_count()):
		var mx := 0
		for s in Balance.CHAPTERS[c]["slots"]:
			var lv := int(Balance.FIXED_ORDERS[s["fixed"]]["min_level"]) if s.has("fixed") else int(s["levels"][1])
			mx = maxi(mx, lv)
		check(mx > prev_max, "%d장 최고 요구 단계 +%d" % [c + 1, mx])
		prev_max = mx
	var gs := GameState.new()
	gs.new_game(9)
	check(gs.phase == "select" and gs.offers.size() == 1 and gs.offers[0]["tutorial"], "새 판은 연습 의뢰 하나로 시작")
	check(gs.campaign_progress() == Vector2i(1, 12), "진행 표시 1/12")


func test_offers_and_objectives() -> void:
	var bad := 0
	var dup_types := 0
	var checked := 0
	for sd in range(200):
		var gs := GameState.new()
		gs.new_game(sd)
		gs.chapter_index = sd % 3
		gs.slot_index = 1 + (sd % 2)
		var offers := Campaign.make_offers(gs)
		var slot: Dictionary = Balance.CHAPTERS[gs.chapter_index]["slots"][gs.slot_index]
		if offers.size() != 2:
			bad += 1
			continue
		var a: Dictionary = offers[0]
		var b: Dictionary = offers[1]
		if a["client"] == b["client"]:
			bad += 1
		if int(a["min_level"]) < int(slot["levels"][0]) or int(b["min_level"]) > maxi(int(slot["levels"][1]), int(slot["levels"][0]) + 1):
			bad += 1
		if int(b["min_level"]) <= int(a["min_level"]):
			bad += 1
		if not (a["sword"] in slot["swords"]) or not (b["sword"] in slot["swords"]):
			bad += 1
		if a["objectives"][0]["type"] == b["objectives"][0]["type"]:
			dup_types += 1
		for o in offers:
			checked += 1
			for obj in o["objectives"]:
				var r: Dictionary = Balance.OBJECTIVE_TYPES[obj["type"]]
				if int(o["min_level"]) < int(r["min"]) or int(o["min_level"]) > int(r["max"]):
					bad += 1
				if not Loc.has("obj." + String(obj["type"])):
					bad += 1
	check(bad == 0, "의뢰 후보 규칙 위반 %d건 (%d개 검사)" % [bad, checked])
	check(dup_types == 0, "두 의뢰의 보너스 목표 종류는 서로 다름 (%d)" % dup_types)
	var o := Campaign._objective("strikes_max", "rapier", 9)
	check(int(o["n"]) > ForgeRules.expected_strikes("rapier", 9), "타격 n회 이내 목표는 기대 타격 수보다 여유 있음 (%d)" % o["n"])


func test_objective_status() -> void:
	var gs := _forge_state(4, "iron", 6)
	gs.order["objectives"] = [{"type": "no_break"}, {"type": "greats", "n": 1}, {"type": "strikes_max", "n": 3},
		{"type": "no_quench"}, {"type": "over", "n": 1}, {"type": "no_hot"}, {"type": "streak", "n": 2}, {"type": "no_scrap"}]
	gs.start_sword(0, false)
	var st := func(i: int) -> String: return Objectives.status(gs.order["objectives"][i], gs)["state"]
	check(st.call(0) == "ok" and st.call(1) == "pending" and st.call(2) == "ok" and st.call(4) == "pending", "시작 상태")
	gs.strike(0)                         # 대성공 (+0 → +2)
	check(st.call(1) == "done", "대성공 1회 달성")
	gs.strike(150)                       # 성공 → 연속 2
	check(st.call(6) == "done", "연속 성공 2회 달성")
	gs.heat = 90
	gs.strike(500)
	check(st.call(5) == "fail", "과열 타격 → 실패")
	gs.strike(500)
	check(st.call(2) == "fail", "타격 4회 → '3회 이내' 실패")
	gs.quench()
	check(st.call(3) == "fail", "담금질 → 실패")
	gs.level = 7
	check(st.call(4) == "ok", "요구 +6보다 +1 높음 → 달성 가능")
	var d := gs.deliver()
	check(d["ok"] and d["stars"] == 5, "납품 시 달성 목표 5개 (%d)" % d["stars"])
	check(d["bonus"] == 5 * ForgeRules.objective_bonus(d["order"]), "목표 보너스 금화")
	check(gs.stars == 5 and gs.stats["objectives_total"] == 8, "별·목표 통계")
	# 파괴·고철 사용
	var g2 := _forge_state(4, "iron", 6)
	g2.order["objectives"] = [{"type": "no_break"}, {"type": "no_scrap"}]
	g2.scrap = 10
	g2.start_sword(1, false)
	check(Objectives.status(g2.order["objectives"][1], g2)["state"] == "fail", "녹여넣기 → '고철 쓰지 않기' 실패")
	g2.level = 8
	g2.strike(999)
	check(Objectives.status(g2.order["objectives"][0], g2)["state"] == "fail", "파괴 → '파괴 없이' 실패")


func test_shop_rules() -> void:
	var gs := GameState.new()
	gs.new_game(11)
	gs.gold = 2000
	gs._open_shop()
	var stock: Array = gs.shop["tools"]
	check(stock.size() == Balance.SHOP_TOOL_COUNT, "도구 3개 진열")
	for id in stock:
		check(Balance.TOOLS[id]["unlock"] == "", "해금 전에는 기본 도구만 (%s)" % id)
	var id0: String = stock[0]
	var price := gs.tool_price(id0)
	var r := gs.buy_tool(id0)
	check(r["ok"] and gs.has_tool(id0) and gs.gold == 2000 - price, "도구 구매")
	check(not (id0 in gs.shop["tools"]), "산 도구는 진열에서 빠짐")
	check(gs.buy_tool_block(id0) != "", "이미 가진 도구는 다시 못 삼")
	# 최소 보유 금화
	gs.gold = Balance.SHOP_MIN_RESERVE + 5
	if gs.shop["tools"].size() > 0:
		check(gs.buy_tool_block(gs.shop["tools"][0]) == Loc.t("block.reserve", {"g": Loc.gold(Balance.SHOP_MIN_RESERVE)}), "금화 하한 아래로는 구매 불가")
	# 가득 찬 도구함 → 교체
	gs.gold = 5000
	gs.tools = ["precise_hammer", "heavy_anvil", "master_tongs", "bellows"]
	gs.tool_paid = {"precise_hammer": 160, "heavy_anvil": 240, "master_tongs": 180, "bellows": 150}
	gs.shop["tools"] = ["apron"]
	check(gs.buy_tool_block("apron") == Loc.t("block.tools_full"), "도구함 가득")
	var r2 := gs.buy_tool("apron", 1)
	check(r2["ok"] and r2["sold"] == "heavy_anvil" and r2["refund"] == 120 and gs.tools.size() == 4 and gs.has_tool("apron"), "교체 시 절반 환불")
	# 다시 진열·고철 꾸러미
	var g0 := gs.gold
	var cost: int = gs.shop["reroll_cost"]
	check(gs.reroll_shop()["ok"] and gs.gold == g0 - cost and int(gs.shop["reroll_cost"]) > cost, "다시 진열 비용 증가")
	var s0 := gs.scrap
	check(gs.buy_scrap_bundle()["ok"] and gs.scrap == s0 + Balance.SCRAP_BUNDLE_SCRAP, "고철 꾸러미")
	gs.buy_scrap_bundle()
	check(not gs.buy_scrap_bundle()["ok"], "고철 꾸러미는 장터마다 2개까지")
	# 해금 도구
	var g3 := GameState.new()
	g3.new_game(5, "campaign", ["chain_flame"])
	var pool := Campaign.available_tools(g3)
	check("chain_flame" in pool and not ("gambler_die" in pool), "해금한 도구만 장터에 등장")
	# 장 가격 배율
	var p1 := g3.tool_price("heavy_anvil")
	g3.chapter_index = 2
	check(g3.tool_price("heavy_anvil") > p1, "3장 장터는 더 비쌈")


func test_events() -> void:
	var seen := {}
	for sd in range(80):
		var gs := GameState.new()
		gs.new_game(sd)
		gs.gold = 3000
		gs.phase = "event"
		gs.event = Campaign.pick_event(gs)
		seen[gs.event["id"]] = true
		var id: String = gs.event["id"]
		var before_gold := gs.gold
		var before_scrap := gs.scrap
		var r := gs.choose_event(0)
		check(r["ok"] and gs.phase == "shop" and gs.event.is_empty(), "이벤트 선택 후 장터 (%s)" % id)
		match id:
			"wandering_smith":
				check(gs.gold < before_gold and int(gs.next_bonus["levels"]) == 2, "떠돌이 대장장이: 금화 지불, 다음 검 +2")
				gs.leave_shop()
				gs.accept_offer(0)
				gs.start_sword(0, false)
				check(gs.level == 2, "다음 주문 첫 검 +2 시작")
			"meteor":
				check(gs.scrap == before_scrap + 10, "별똥별: 고철 +10")
			"festival":
				gs.leave_shop()
				gs.accept_offer(0)
				check(gs.mods()["reward_mul"] > 1.2, "축제: 다음 주문 보상 +25%")
			"apprentice":
				gs.leave_shop()
				gs.accept_offer(0)
				check(gs.mods()["strike_cost_mul"] < 0.6, "견습생: 다음 주문 타격 비용 절반")
			"old_chest":
				check(gs.tools.size() == 1, "낡은 상자: 도구 1개")
	check(seen.size() == Balance.EVENT_IDS.size(), "이벤트 %d종이 모두 나옴" % seen.size())
	var g := GameState.new()
	g.new_game(1)
	g.phase = "event"
	g.event = {"id": "wandering_smith", "cost": 500, "levels": 2}
	g.gold = 100
	check(g.event_option_block(0) != "" and not g.choose_event(0)["ok"], "돈이 모자라면 유료 선택 불가")
	check(g.choose_event(1)["ok"] and g.gold == 100, "거절은 항상 가능")


func test_full_campaign_by_rules() -> void:
	# 규칙만으로 처음부터 끝까지 진행 (연습 주문은 실패할 수 없어야 한다)
	var first_order_fail := 0
	var wins := 0
	var phases_ok := true
	for s in range(200):
		var gs := GameState.new()
		gs.new_game(1000 + s)
		var guard_loop := 0
		while not gs.finished and not gs.bankrupt and guard_loop < 20000:
			guard_loop += 1
			if gs.phase == "finished":
				break
			_auto_step(gs)
			if not (gs.phase in ["select", "blank", "forge", "done", "chapter", "event", "shop", "finished"]):
				phases_ok = false
		if gs.order_number == 0 and not gs.finished:
			first_order_fail += 1
		if gs.finished:
			wins += 1
			check(gs.order_number == Campaign.total_orders() and gs.stats["chapters_cleared"] == 3, "엔딩 시 12주문·3장 완료")
			check(gs.stats["campaign_clear"] == 1, "캠페인 클리어 기록")
	check(phases_ok, "진행 단계 값이 항상 정상")
	check(first_order_fail == 0, "첫 주문 실패 %d회" % first_order_fail)
	check(wins > 0, "끝까지 갈 수 있음 (%d/200)" % wins)


func test_endless_mode() -> void:
	var gs := GameState.new()
	gs.new_game(21, "endless")
	check(gs.gold == Balance.ENDLESS_START_GOLD and gs.offers.size() == 2, "무한 단조 시작")
	check(int(gs.offers[0]["min_level"]) == Balance.ENDLESS_BASE_LEVEL, "첫 주문 +%d" % Balance.ENDLESS_BASE_LEVEL)
	gs.order_number = Balance.ENDLESS_BOSS_EVERY - 1
	var boss := Campaign.make_offers(gs)
	check(boss.size() == 1 and boss[0]["boss"] and (boss[0]["objectives"] as Array).size() == 2, "5번째 주문은 큰 의뢰")
	gs.order_number = 200
	check(int(Campaign.make_offers(gs)[0]["min_level"]) <= Balance.ENDLESS_MAX_LEVEL, "요구 단계 상한")
	var g2 := GameState.new()
	g2.new_game(22, "endless")
	g2.gold = 100000
	for i in range(3000):
		if g2.bankrupt or g2.order_number >= 6:
			break
		_auto_step(g2)
	check(g2.order_number >= 6 and not g2.finished and g2.stats["endless_orders"] == g2.order_number, "무한 단조는 끝나지 않고 주문 수를 기록 (%d)" % g2.order_number)


func test_achievement_data() -> void:
	var ids := {}
	var keys := {}
	var gs := GameState.new()
	gs.new_game(1)
	for k in gs.stats:
		keys[k] = true
	var life_keys := ["strikes", "deliveries", "guard_saves", "great", "bankrupts", "campaign_clears", "runs", "tools_owned"]
	for a in Balance.ACHIEVEMENTS:
		check(not ids.has(a["id"]), "도전과제 id 중복 없음 (%s)" % a["id"])
		ids[a["id"]] = true
		if a["src"] == "run":
			check(keys.has(a["stat"]), "판 기록 키 존재 (%s)" % a["stat"])
		else:
			check(a["stat"] in life_keys, "누적 기록 키 존재 (%s)" % a["stat"])
		var u: String = a.get("unlock", "")
		check(u == "" or u == "endless" or Balance.TOOLS.has(u), "해금 대상 존재 (%s)" % u)
	for id in Balance.TOOL_IDS:
		var u2: String = Balance.TOOLS[id]["unlock"]
		check(u2 == "" or ids.has(u2), "도구 해금 도전과제 존재 (%s)" % id)
	check(Balance.TOOL_IDS.size() == Balance.TOOLS.size(), "도구 목록 일치")
	var all_tools: int = 0
	for a in Balance.ACHIEVEMENTS:
		if a["id"] == "all_tools":
			all_tools = a["n"]
	check(all_tools == Balance.TOOL_IDS.size(), "'도구 수집가'는 전체 도구 수")


## 모든 문장에 한국어·영어가 있고, {자리표시자}가 같으며, 코드에서 쓰는 키가 모두 있는지
func test_localization_complete() -> void:
	var re := RegEx.new()
	re.compile("\\{([a-z_0-9]+)\\}")
	var bad_pairs := 0
	for k in Loc.S:
		var e: Array = Loc.S[k]
		if e.size() != 2 or String(e[0]) == "" or String(e[1]) == "":
			bad_pairs += 1
			printerr("    missing language: " + k)
			continue
		var a := {}
		var b := {}
		for m in re.search_all(e[0]):
			a[m.get_string(1)] = true
		for m in re.search_all(e[1]):
			b[m.get_string(1)] = true
		if a.keys().size() != b.keys().size() or not a.keys().all(func(x): return b.has(x)):
			bad_pairs += 1
			printerr("    placeholder mismatch: " + k)
	check(bad_pairs == 0, "두 언어·자리표시자 일치 (문제 %d건, 전체 %d개)" % [bad_pairs, Loc.S.size()])
	# 데이터에서 만들어지는 키
	var needed: Array = ["game.title", "game.subtitle"]
	for id in Balance.SWORD_IDS:
		needed.append_array(["sword." + id, "sword.%s.desc" % id])
	for id in Balance.TOOL_IDS:
		needed.append_array(["tool." + id, "tool.%s.short" % id, "tool.%s.desc" % id])
	for a in Balance.ACHIEVEMENTS:
		needed.append_array(["ach." + String(a["id"]), "ach.%s.desc" % a["id"]])
	for t in Balance.OBJECTIVE_TYPES:
		needed.append("obj." + t)
	for c in Balance.CHAPTERS:
		needed.append_array(["chapter." + String(c["id"]), "chapter.%s.short" % c["id"], "chapter.%s.story" % c["id"]])
		for cl in c["clients"]:
			needed.append_array(["client." + cl, "client.%s.line" % cl])
	for f in Balance.FIXED_ORDERS.values():
		needed.append_array(["client." + String(f["client"]), "client.%s.line" % f["client"]])
	for e in Balance.EVENT_IDS:
		for suf in ["title", "desc", "opt0", "opt1", "sub0", "sub1", "done0", "done1"]:
			needed.append("event.%s.%s" % [e, suf])
	for g in Balance.GRADES:
		needed.append_array(["grade." + String(g["grade"]), "ending." + String(g["grade"])])
	for i in range(SwordArt.TIER_COUNT):
		needed.append("tier.%d" % i)
	for k in Balance.OUTCOMES:
		needed.append_array(["outcome." + k, "effect." + k, "howto.out_" + k])
	for z in ["cold", "warm", "hot"]:
		needed.append("zone." + z)
	for d in ["keyboard", "mouse", "xbox", "ps", "nintendo", "generic"]:
		needed.append("device." + d)
	var missing: Array = []
	for k in needed:
		if not Loc.has(k):
			missing.append(k)
	# 코드 안의 Loc.t("...") 리터럴 키
	var lit := RegEx.new()
	lit.compile("Loc\\.t\\(\"([a-z_0-9.]+)\"")
	for path in ["res://scripts/main.gd", "res://scripts/hud.gd", "res://scripts/game_state.gd", "res://scripts/forge_view.gd",
			"res://scripts/ui_kit.gd", "res://scripts/forge_rules.gd", "res://scripts/objectives.gd", "res://scripts/settings.gd",
			"res://scripts/sword_art.gd", "res://scripts/loc.gd"]:
		var src := FileAccess.get_file_as_string(path)
		for m in lit.search_all(src):
			var key := m.get_string(1)
			if not key.ends_with(".") and not key.ends_with("_") and not Loc.has(key) and not (key in missing):
				missing.append(key)
	for k in missing:
		printerr("    missing key: " + k)
	check(missing.is_empty(), "필요한 문장 키 누락 %d개" % missing.size())
	Loc.lang = "en"
	check(Loc.t("menu.campaign") == "New Campaign" and Loc.gold(1234) == "1,234g", "영어 전환")
	Loc.lang = "ko"
	check(Loc.t("menu.campaign") == "새 캠페인" and Loc.gold(1234) == "1,234금", "한국어 전환")
	check(Loc.t("order.min_level", {"lv": 7}) == "+7 이상", "자리표시자 치환")


func test_permille_format() -> void:
	check(ForgeRules.format_permille(125) == "12.5%", "12.5%")
	check(ForgeRules.format_permille(0) == "0.0%", "0.0%")
	check(ForgeRules.format_permille(1000) == "100.0%", "100.0%")


## 파괴 확률이 0인 연습 구간의 길이 (BASE_ODDS 앞쪽에서 break가 0인 행 수)
func _safe_levels() -> int:
	var n := 0
	for row in Balance.BASE_ODDS:
		if int(row[3]) != 0:
			break
		n += 1
	return n


func _sum(o: Dictionary) -> int:
	var s := 0
	for k in Balance.OUTCOMES:
		s += int(o[k])
	return s
