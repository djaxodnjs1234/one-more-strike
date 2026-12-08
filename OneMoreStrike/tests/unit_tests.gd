## 규칙 단위 테스트.
## 실행: godot --headless --path . -s res://tests/unit_tests.gd
extends SceneTree

var _passed := 0
var _failed := 0
var _current := ""


func _init() -> void:
	var tests := [
		"test_odds_sum_and_range",
		"test_zero_break_levels",
		"test_power_strike",
		"test_suspense_taps",
		"test_intro_slow_hammer",
		"test_tool_effects_direction",
		"test_pick_outcome_boundaries",
		"test_zero_probability_never_drawn",
		"test_display_matches_judgement",
		"test_roll_distribution",
		"test_seed_reproducible",
		"test_save_load_roundtrip",
		"test_costs_and_rewards",
		"test_combo",
		"test_max_level_clamp",
		"test_break_and_retry",
		"test_ward_charm",
		"test_relic_procs",
		"test_relic_luck",
		"test_bankrupt_detection",
		"test_locations_and_orders",
		"test_offers_and_objectives",
		"test_objective_status",
		"test_shop_rules",
		"test_events",
		"test_fever",
		"test_upgrades",
		"test_rebirth_and_move",
		"test_meta_loop_by_rules",
		"test_achievement_data",
		"test_assets_exist",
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


## 주문을 정해 바로 대장간 단계로 들어간 상태를 만든다 (의뢰를 받으면 새 검이 자동으로 올라간다)
func _forge_state(seed_v: int, sword: String, min_level: int, gold: int = 100000) -> GameState:
	var gs := GameState.new()
	gs.new_game(seed_v)
	gs.offers = [{"id": "t", "sword": sword, "min_level": min_level,
		"reward": ForgeRules.base_reward(sword, min_level), "objectives": [], "boss": false}]
	gs.gold = 100000                 # 새 검 값을 낼 수 있게 (높은 단계 주문은 재료값이 비싸다)
	gs.accept_offer(0)
	gs.gold = gold
	return gs


func _mods_with(tools: Array) -> Dictionary:
	var gs := GameState.new()
	gs.new_game(1)
	gs.tools = tools.duplicate()
	return gs.mods()


func _roll_for(gs: GameState, outcome: String, power: bool = false) -> int:
	return ForgeRules.outcome_range(gs.next_odds(power), outcome).x


# ─────────────────────────────────────────────────────────────
func test_odds_sum_and_range() -> void:
	var mod_sets := [{}, _mods_with(["heavy_anvil"]), _mods_with(["glass_hammer", "cursed_scabbard"]),
		_mods_with(["amplifier_rune", "twin_anvil"]), _mods_with(Balance.TOOL_IDS)]
	var cases := 0
	var bad := 0
	for id in Balance.SWORD_IDS:
		for lv in range(Balance.MAX_LEVEL):
			for pw in [false, true]:
				for m in mod_sets:
					var o := ForgeRules.get_odds(id, lv, m, pw)
					if not _valid(o):
						bad += 1
					cases += 1
	check(bad == 0, "확률 합계/범위 위반 %d건 (총 %d 조합)" % [bad, cases])


func _valid(o: Dictionary) -> bool:
	for k in Balance.OUTCOMES:
		if int(o[k]) < 0:
			return false
	return _sum(o) == ForgeRules.PRECISION and int(o["break"]) <= int(Balance.BREAK_CAP * 10)


func test_zero_break_levels() -> void:
	var safe := _safe_levels()
	check(safe == 4, "+0~+3은 파괴 0%% (%d단계)" % safe)
	var worst := _mods_with(["glass_hammer", "cursed_scabbard"])
	for id in Balance.SWORD_IDS:
		for lv in range(safe):
			check(int(ForgeRules.get_odds(id, lv, worst, true)["break"]) == 0, "%s +%d: 강타·유리 망치·저주받은 칼집이어도 파괴 0" % [id, lv])


func test_power_strike() -> void:
	check(ForgeRules.level_gain("success", {}, true) == 2 and ForgeRules.level_gain("great", {}, true) == 4, "강타: 성공 +2, 대성공 +4")
	check(ForgeRules.level_gain("hold", {}, true) == 0 and ForgeRules.level_gain("break", {}, true) == 0, "강타: 유지·파괴는 0")
	check(ForgeRules.level_gain("great", _mods_with(["twin_anvil"]), true) == 2 * int(Balance.TOOLS["twin_anvil"]["great_gain"]), "쌍둥이 모루 + 강타 대성공 = 2배")
	var n := ForgeRules.get_odds("rapier", 8)
	var p := ForgeRules.get_odds("rapier", 8, {}, true)
	check(absi(int(p["break"]) - 2 * int(n["break"])) <= 2, "강타 파괴 ≈ 2배 (%d → %d)" % [n["break"], p["break"]])
	check(int(p["great"]) <= int(n["great"]) and int(p["success"]) <= int(n["success"]), "늘어난 파괴만큼 다른 결과가 줄어듦")
	# 강타로 늘어난 파괴는 유지에서만이 아니라 성공·대성공에서도 비율대로 가져온다 (그래야 강타가 공짜 이득이 아니다)
	var rest_n := float(n["great"] + n["success"] + n["hold"])
	var rest_p := float(p["great"] + p["success"] + p["hold"])
	check(absf(float(p["success"]) / rest_p - float(n["success"]) / rest_n) < 0.01 and int(p["success"]) < int(n["success"]), "강타: 성공·대성공·유지가 같은 비율로 줄어듦")
	var hi_n := ForgeRules.get_odds("rapier", 15)
	var hi_p := ForgeRules.get_odds("rapier", 15, {}, true)
	var gain_n := float(hi_n["success"] + 2 * hi_n["great"])
	var gain_p := 2.0 * float(hi_p["success"] + 2 * hi_p["great"])
	check(float(hi_p["break"]) / gain_p > 1.5 * float(hi_n["break"]) / gain_n, "높은 단계에서 강타는 단계당 파괴 위험이 훨씬 큼 (도박)")
	var amp := ForgeRules.get_odds("rapier", 8, _mods_with(["amplifier_rune"]), true)
	check(int(amp["break"]) < int(p["break"]) and int(amp["break"]) > int(n["break"]), "증폭 룬: 강타 파괴 증가 완화")
	check(ForgeRules.strike_cost("rapier", 8, {}, true) == int(round((3 + 8) * Balance.POWER_COST_MUL)), "강타 비용 ×1.5")
	var top := ForgeRules.get_odds("obsidian", 19, _mods_with(["cursed_scabbard", "glass_hammer"]), true)
	check(int(top["break"]) == int(Balance.BREAK_CAP * 10), "파괴 상한 85%")
	# 실제 타격
	var gs := _forge_state(2, "iron", 10)
	gs.level = 3
	var r := gs.strike(true, _roll_for(gs, "success", true))
	check(r["power"] and r["effective"] == "success" and gs.level == 5, "강타 성공 +3 → +5")
	check(gs.stats["power_strikes"] == 1 and gs.order_stats["power_strikes"] == 1, "강타 기록")
	r = gs.strike(true, 0)
	check(r["effective"] == "great" and gs.level == 9 and gs.stats["power_great"] == 1 and gs.stats["max_gain"] == 4, "강타 대성공 +4")


func test_intro_slow_hammer() -> void:
	var gs := GameState.new()
	gs.new_game(11)
	check(is_equal_approx(gs.intro_anim_mul(), Balance.INTRO_SLOW_SPEED), "첫 삶 첫 망치질: 아주 느리게 (×%.2f)" % gs.intro_anim_mul())
	var prev := gs.intro_anim_mul()
	var rising := true
	for n in range(1, Balance.INTRO_SLOW_STRIKES + 1):
		gs.stats["strikes"] = n
		var m := gs.intro_anim_mul()
		if m < prev - 0.0001:
			rising = false
		prev = m
	check(rising, "칠수록 점점 빨라진다")
	check(is_equal_approx(gs.intro_anim_mul(), 1.0), "%d번 치면 보통 속도" % Balance.INTRO_SLOW_STRIKES)
	gs.stats["strikes"] = Balance.INTRO_SLOW_STRIKES * 3
	check(is_equal_approx(gs.intro_anim_mul(), 1.0), "그 뒤로는 계속 보통 속도")
	gs.stats["strikes"] = 0
	gs.meta["rebirths"] = 1
	check(is_equal_approx(gs.intro_anim_mul(), 1.0), "환생한 뒤에는 처음부터 보통 속도")


func test_suspense_taps() -> void:
	var safe := ForgeRules.get_odds("iron", 1)
	check(ForgeRules.suspense_taps(safe) == Balance.TAPS_BASE, "안전 구간: 기본 망치질 %d번" % Balance.TAPS_BASE)
	check(ForgeRules.suspense_taps(safe, true) == Balance.TAPS_BASE + 1, "강타는 한 번 더")
	var risky := {"great": 50, "success": 300, "hold": 450, "break": 200}
	var danger := {"great": 20, "success": 180, "hold": 300, "break": 500}
	check(ForgeRules.suspense_taps(risky) == Balance.TAPS_BASE + 1, "파괴 20%: +1번")
	check(ForgeRules.suspense_taps(danger) == Balance.TAPS_BASE + 2, "파괴 50%: +2번")
	var gs := _forge_state(3, "rapier", 15)
	gs.level = 16
	var r := gs.strike(true)
	check(int(r["taps"]) == ForgeRules.suspense_taps(r["odds"], true), "타격 결과에 망치질 횟수 기록")


func test_tool_effects_direction() -> void:
	var base := ForgeRules.get_odds("rapier", 10)
	var anvil := ForgeRules.get_odds("rapier", 10, _mods_with(["heavy_anvil"]))
	check(int(anvil["break"]) < int(base["break"]) and int(anvil["hold"]) > int(base["hold"]), "묵직한 모루: 파괴↓ (줄어든 만큼 유지↑)")
	var cursed := _mods_with(["cursed_scabbard"])
	check(int(ForgeRules.get_odds("rapier", 10, cursed)["break"]) > int(base["break"]) and is_equal_approx(cursed["reward_mul"], float(Balance.TOOLS["cursed_scabbard"]["reward_mul"])), "저주받은 칼집: 파괴↑ 보상↑")
	var glass := _mods_with(["glass_hammer"])
	check(int(glass["success_gain"]) == 2 and int(ForgeRules.get_odds("rapier", 10, glass)["break"]) > int(base["break"]), "유리 망치: 성공 +2, 파괴↑")
	check(int(_mods_with(["twin_anvil"])["great_gain"]) == int(Balance.TOOLS["twin_anvil"]["great_gain"]) and int(Balance.TOOLS["twin_anvil"]["great_gain"]) > 2, "쌍둥이 모루: 대성공이 더 오른다")
	check(is_equal_approx(_mods_with(["merchant_scale", "cursed_scabbard"])["reward_mul"], float(Balance.TOOLS["merchant_scale"]["reward_mul"]) * float(Balance.TOOLS["cursed_scabbard"]["reward_mul"])), "보상 배율은 곱해짐")
	check(is_equal_approx(ForgeRules.combo_mul(5, _mods_with(["chain_flame"])), 2.0) and is_equal_approx(ForgeRules.combo_mul(5), 1.5), "연쇄 불꽃: 콤보 보너스 2배")
	check(is_equal_approx(_mods_with(["amplifier_rune"])["power_break_mul"], float(Balance.TOOLS["amplifier_rune"]["power_break_mul"])) and float(Balance.TOOLS["amplifier_rune"]["power_break_mul"]) < Balance.POWER_BREAK_MUL, "증폭 룬: 강타 파괴가 덜 오른다")
	var all := _mods_with(Balance.TOOL_IDS)
	check(_valid(ForgeRules.get_odds("obsidian", 18, all, true)), "모든 유물 장착 + 강타도 확률 정상")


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
	var o := ForgeRules.get_odds("iron", 0, _mods_with(["glass_hammer", "cursed_scabbard"]), true)
	var seen := {}
	for r in range(ForgeRules.PRECISION):
		seen[ForgeRules.pick_outcome(o, r)] = true
	check(not seen.has("break"), "0% 결과는 어떤 난수에서도 나오지 않음")
	for k in Balance.OUTCOMES:
		if o[k] > 0:
			check(seen.has(k), "%s 구간 존재" % k)


func test_display_matches_judgement() -> void:
	# 화면은 next_odds(power)를 표시한다. strike()가 기록한 판정 확률·비용이 그 값과 같아야 한다 (유물·강타 포함).
	var gs := _forge_state(7, "rapier", 20)
	gs.tools = ["chain_flame", "lucky_horseshoe", "glass_hammer", "amplifier_rune"]
	var mismatches := 0
	for i in range(400):
		if not gs.has_sword():
			gs.start_sword()
		var pw := i % 3 == 0
		var shown := gs.next_odds(pw)
		var cost := gs.strike_cost(pw)
		var r := gs.strike(pw)
		if r["odds"] != shown or r["cost"] != cost:
			mismatches += 1
		if ForgeRules.pick_outcome(shown, r["roll"]) != r["outcome"]:
			mismatches += 1
		if gs.has_sword() and gs.level >= Balance.MAX_LEVEL - 4:
			gs.level = 3
	check(mismatches == 0, "표시 확률·비용 = 판정 확률·비용 (불일치 %d)" % mismatches)


func test_roll_distribution() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var o := ForgeRules.get_odds("rapier", 6)
	var counts := {"great": 0, "success": 0, "hold": 0, "break": 0}
	var n := 200000
	for i in range(n):
		counts[ForgeRules.pick_outcome(o, rng.randi_range(0, 999))] += 1
	for k in Balance.OUTCOMES:
		var expected := float(o[k]) / 1000.0
		var got := float(counts[k]) / n
		check(absf(got - expected) < 0.006, "%s 기대 %.3f 실제 %.3f" % [k, expected, got])


## 간단한 자동 플레이어: 납품 가능하면 납품, 아니면 타격. 장터에서는 살 수 있는 첫 유물을 산다
func _auto_step(gs: GameState) -> void:
	match gs.phase:
		"select":
			gs.accept_offer(0)
		"blank":
			gs.start_sword()
		"forge":
			if gs.can_deliver():
				gs.deliver()
			else:
				gs.strike(gs.level <= 2 and gs.can_strike(true))
		"done":
			gs.advance_from_done()
		"rebirth":
			gs.begin_life()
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
		if gs.bankrupt:
			break
		_auto_step(gs)
	return gs


func test_seed_reproducible() -> void:
	var a := _scripted_run(424242)
	var b := _scripted_run(424242)
	var c := _scripted_run(9999)
	check(a.history == b.history, "같은 시드 → 같은 결과 순서")
	check(a.gold == b.gold and a.order_number == b.order_number and a.tools == b.tools, "같은 시드 → 같은 최종 상태 (의뢰·장터·유물 발동 포함)")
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
	a.meta["embers"] = 300
	b.meta["embers"] = 300
	for i in range(500):
		if a.bankrupt:
			break
		if i == 120:
			# 중간에 환생 → 영구 강화 → 새 삶 (메타 진행도 저장·불러오기에 들어가야 한다)
			for g in [a, b]:
				g.rebirth(true)
				g.buy_upgrade("steady_hand")
				g.buy_upgrade("fever_heat")
				g.begin_life()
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
	check(int(a.meta["rebirths"]) == 1 and a.upgrade_level("steady_hand") == 1, "환생·강화 기록이 저장됨")
	var bad := GameState.new()
	check(not bad.from_dict({"save_version": 3}), "예전 저장 버전(v1.2)은 거부")
	var d0 := a.to_dict()
	d0["meta"]["upgrades"]["old_upgrade"] = 3
	var g0 := GameState.new()
	check(g0.from_dict(d0) and not g0.meta["upgrades"].has("old_upgrade"), "없어진 영구 강화 id는 불러올 때 빠짐")
	check(RunSave._parse("") == null and RunSave._parse("   ") == null, "빈 저장 파일 처리")
	var d := a.to_dict()
	d["tools"] = ["heavy_anvil", "quench_master_old"]
	var g := GameState.new()
	check(g.from_dict(d) and g.tools == ["heavy_anvil"], "없어진 유물 id는 불러올 때 빠짐")


func test_costs_and_rewards() -> void:
	var iron: Dictionary = Balance.SWORDS["iron"]
	var obs: Dictionary = Balance.SWORDS["obsidian"]
	check(ForgeRules.strike_cost("iron", 0) == iron["strike_base"], "무쇠 +0 타격 비용")
	check(ForgeRules.strike_cost("obsidian", 5) == obs["strike_base"] + 5 * obs["strike_step"], "흑요 +5 타격 비용")
	var order := {"reward": 340, "min_level": 8}
	check(ForgeRules.reward_for(order, 7) == 0, "미달 보상 0")
	check(ForgeRules.reward_for(order, 8) == 340, "최소 단계 = 기본 보상")
	check(ForgeRules.reward_for(order, 10) == int(round(340 * 1.3 * 1.3)), "초과 2단계 복리")
	check(ForgeRules.reward_for(order, 8, {}, 3) == int(round(340 * 1.3)), "콤보 3 = +30%")
	check(ForgeRules.reward_for(order, 8, {}, 9) == ForgeRules.reward_for(order, 8, {}, 5), "콤보 보너스 상한 5")
	check(ForgeRules.blank_cost("iron", 3) == int(iron["blank_cost"]) and ForgeRules.blank_cost("iron", 15) > ForgeRules.blank_cost("iron", 10) * 2, "새 검 값은 높은 단계 주문일수록 비쌈 (+15: %d)" % ForgeRules.blank_cost("iron", 15))
	var iron4 := int(round(float(iron["reward_base"]) * pow(Balance.REWARD_GROWTH, 4) / 10.0)) * 10
	check(ForgeRules.base_reward("iron", 4) == iron4, "무쇠 +4 기본 보상 %d (10금 단위)" % iron4)
	check(ForgeRules.base_reward("obsidian", 14, true) > ForgeRules.base_reward("obsidian", 14), "큰 의뢰 보상 가산")
	var e := ForgeRules.expected_strikes("rapier", 8)
	check(e > 8.0 and e < 30.0, "+8까지 기대 타격 수 %.1f" % e)


func test_combo() -> void:
	var gs := _forge_state(2, "iron", 15)
	for i in range(3):
		gs.strike(false, _roll_for(gs, "success"))
	check(gs.success_streak == 3 and gs.combo() == 3 and is_equal_approx(gs.combo_mul(), 1.3), "3연속 성공 = 콤보 3 (+30%)")
	gs.strike(false, _roll_for(gs, "hold"))
	check(gs.success_streak == 0, "유지가 나오면 콤보 0")
	for i in range(7):
		gs.strike(false, _roll_for(gs, "success"))
	check(gs.combo() == Balance.COMBO_MAX and is_equal_approx(gs.combo_mul(), 1.5), "콤보 상한 5 (+50%)")
	check(gs.stats["max_streak"] == 7, "최고 연속 기록")
	gs.level = 15
	var expect := ForgeRules.reward_for(gs.order, 15, gs.mods(), gs.success_streak)
	var d := gs.deliver()
	check(d["ok"] and d["combo"] == 5 and d["reward"] == expect, "납품 보상에 콤보 반영 (%d)" % d["reward"])
	check(gs.success_streak == 0, "납품 뒤 콤보 초기화")


func test_max_level_clamp() -> void:
	var mx := Balance.MAX_LEVEL
	check(ForgeRules.level_after(mx - 1, "great") == mx, "최고 단계 직전 대성공 → 최고 단계 (넘지 않음)")
	check(ForgeRules.level_after(mx - 1, "great", {}, true) == mx, "강타 대성공도 최고 단계에서 멈춤")
	check(ForgeRules.level_after(mx, "success") == mx, "상한 유지")
	var gs := _forge_state(1, "iron", 4)
	gs.level = Balance.MAX_LEVEL
	check(not gs.can_strike() and not gs.can_strike(true), "최고 단계에서는 타격·강타 불가")
	check(gs.strike_block_reason() != "", "이유 표시")


func test_break_and_retry() -> void:
	var gs := _forge_state(5, "rapier", 8, 1000)
	check(gs.has_sword() and gs.phase == "forge" and gs.level == 0, "의뢰를 받으면 새 검이 바로 올라감")
	gs.level = 6
	var odds := gs.next_odds()
	var r := gs.strike(false, 999)                 # 마지막 칸 = 파괴
	check(r["outcome"] == "break" and r["effective"] == "break" and not r["guarded"], "파괴 판정")
	check(not gs.has_sword() and gs.phase == "blank", "파괴 후 모루가 비고 새 검 단계")
	check(gs.stats["break"] == 1 and gs.order_stats["breaks"] == 1 and gs.stats["max_break_level"] == 6, "파괴 통계")
	check(odds["break"] > 0, "파괴 확률 존재")
	check(not gs.bankrupt and gs.can_start_sword(), "파괴 후에도 재도전 가능")
	var g0 := gs.gold
	var res := gs.start_sword()
	check(res["ok"] and gs.level == 0 and gs.sword_id == "rapier" and gs.gold == g0 - gs.blank_gold_cost(), "새 검 +0, 재료값 차감")


func test_ward_charm() -> void:
	var g2 := GameState.new()
	g2.new_game(3)
	g2.tools = ["ward_charm"]
	g2.accept_offer(0)
	check(g2.guard == 1, "수호 부적: 주문 첫 검에 수호 1회")
	g2.gold = 1000
	g2.level = 8
	var r := g2.strike(false, 999)
	check(r["outcome"] == "break" and r["guarded"] and r["effective"] == "hold" and "ward_charm" in r["procs"], "수호가 파괴를 막음")
	check(g2.has_sword() and g2.level == 8 and g2.guard == 0, "검·단계 유지, 수호 소모")
	check(g2.stats["break"] == 0 and g2.stats["guard_saves"] == 1 and g2.order_stats["breaks"] == 0, "통계")
	var r2 := g2.strike(false, 999)
	check(r2["effective"] == "break" and not g2.has_sword(), "두 번째는 파괴")
	g2.start_sword()
	check(g2.guard == 0, "수호 부적은 주문마다 첫 검만")


func test_relic_procs() -> void:
	# 첫 망치: 새 검의 첫 타격은 성공 이상
	var gs := _forge_state(1, "iron", 10)
	gs.tools = ["first_blow"]
	var r := gs.strike(false, 999)
	check(r["outcome"] == "hold" and r["effective"] == "success" and "first_blow" in r["procs"] and gs.level == 1, "첫 망치: 유지 → 성공")
	var safe := int(Balance.TOOLS["first_blow"]["first_safe"])
	for k in range(1, safe):
		r = gs.strike(false, 999)
		check(r["effective"] == "success" and "first_blow" in r["procs"], "첫 망치: %d타째도 성공" % (k + 1))
	r = gs.strike(false, 999)
	check(r["effective"] == "hold" and r["procs"].is_empty(), "첫 망치는 처음 %d타만" % safe)
	gs.level = 8
	gs.strike(false, 999)
	gs.start_sword()
	r = gs.strike(true, 999)
	check(r["effective"] == "success" and gs.level == 2, "새 검 첫 강타 + 첫 망치 = +2")
	# 전쟁 북: 3연속 성공 중 파괴 → 유지
	var g2 := _forge_state(2, "rapier", 15)
	g2.tools = ["war_drum"]
	g2.level = 8
	g2.success_streak = 3
	r = g2.strike(false, 999)
	check(r["effective"] == "hold" and "war_drum" in r["procs"] and g2.has_sword() and g2.success_streak == 0, "전쟁 북: 파괴 무효, 콤보는 끊김")
	r = g2.strike(false, 999)
	check(r["effective"] == "break", "콤보가 끊긴 뒤에는 파괴")
	# 미다스의 손: 대성공마다 금화
	var g3 := _forge_state(3, "iron", 10, 500)
	g3.tools = ["midas_touch"]
	g3.level = 5
	var cost := g3.strike_cost()
	r = g3.strike(false, 0)
	var expect := int(round(float(g3.order["reward"]) * float(Balance.TOOLS["midas_touch"]["great_gold"])))
	check(r["effective"] == "great" and r["gold_gain"] == expect and g3.gold == 500 - cost + expect, "미다스의 손 +%d" % expect)
	# 보험 증서: 파괴 시 그 검에 쓴 금화의 절반
	var g4 := _forge_state(4, "obsidian", 12, 2000)
	g4.tools = ["insurance"]
	g4.strike(false, _roll_for(g4, "success"))
	g4.level = 10
	var spent := g4.blade_spent + g4.strike_cost()
	r = g4.strike(false, 999)
	check(r["effective"] == "break" and r["refund"] == int(round(spent * float(Balance.TOOLS["insurance"]["refund"]))) and "insurance" in r["procs"], "보험 증서 환급 %d" % r["refund"])
	# 유리 망치 / 쌍둥이 모루 + 강타
	var g5 := _forge_state(5, "iron", 15)
	g5.tools = ["glass_hammer"]
	g5.level = 5
	g5.strike(false, _roll_for(g5, "success"))
	check(g5.level == 7, "유리 망치: 성공 +2")
	g5.tools = ["twin_anvil"]
	g5.level = 3
	r = g5.strike(true, 0)
	var jack := 2 * int(Balance.TOOLS["twin_anvil"]["great_gain"])
	check(g5.level == 3 + jack and g5.stats["max_gain"] == jack, "쌍둥이 모루 + 강타 대성공 = +%d (대박)" % jack)


## 확률로 발동하는 유물: 시드마다 결과가 다르지만 비율이 설정값 근처여야 한다
func test_relic_luck() -> void:
	# 불사조 깃털 50%
	var gs := _forge_state(11, "rapier", 19, 10000000)
	gs.tools = ["phoenix_feather"]
	var revives := 0
	var n := 600
	for i in range(n):
		if not gs.has_sword():
			gs.start_sword()
		gs.level = 10
		var r := gs.strike(false, 999)
		if r["revived"]:
			revives += 1
			if gs.level != 8 or not gs.has_sword():
				revives -= 1000
	check(absf(revives / float(n) - float(Balance.TOOLS["phoenix_feather"]["revive_chance"])) < 0.07, "불사조 깃털 부활 %.2f (≈%.2f, −2단계)" % [revives / float(n), float(Balance.TOOLS["phoenix_feather"]["revive_chance"])])
	# 행운의 편자 30%
	var g2 := _forge_state(12, "iron", 19, 10000000)
	g2.tools = ["lucky_horseshoe"]
	var conv := 0
	for i in range(n):
		g2.level = 5
		var r2 := g2.strike(false, _roll_for(g2, "hold"))
		if r2["effective"] == "success":
			conv += 1
	check(absf(conv / float(n) - float(Balance.TOOLS["lucky_horseshoe"]["hold_to_success"])) < 0.06, "행운의 편자 유지→성공 %.2f" % (conv / float(n)))
	# 도박꾼의 동전 ×2/×0.5, 복권 10% ×5
	var wins := 0
	var lot := 0
	var bad := 0
	var m := 400
	for sd in range(m):
		var g := _forge_state(100 + sd, "iron", 4)
		g.tools = ["gambler_coin", "lottery_ticket"]
		g.level = 4
		var base := g.current_reward()
		var d := g.deliver()
		var expect := base * (2.0 if d["coin"] == "win" else 0.5) * (5.0 if d["lottery"] else 1.0)
		if absf(d["reward"] - expect) > 3.0:
			bad += 1
		if d["coin"] == "win":
			wins += 1
		if d["lottery"]:
			lot += 1
	check(bad == 0, "동전·복권 보상 계산 (오류 %d)" % bad)
	check(absf(wins / float(m) - 0.5) < 0.08, "동전 앞면 %.2f (≈0.5)" % (wins / float(m)))
	check(absf(lot / float(m) - float(Balance.TOOLS["lottery_ticket"]["lottery_chance"])) < 0.05, "복권 당첨 %.2f" % (lot / float(m)))


func test_bankrupt_detection() -> void:
	var gs := _forge_state(3, "iron", 4, 0)
	gs._update_bankrupt()
	check(gs.bankrupt, "검은 있지만 타격·납품 불가 = 파산")
	gs.level = 4
	gs._update_bankrupt()
	check(not gs.bankrupt, "납품 가능하면 파산 아님")
	gs._clear_sword()
	gs.phase = "blank"
	gs._update_bankrupt()
	check(gs.bankrupt, "검 없음 + 새 검 살 돈 없음 = 파산")
	gs.gold = gs.blank_gold_cost()
	gs._update_bankrupt()
	check(not gs.bankrupt, "새 검 살 돈 있음")
	gs.phase = "shop"
	gs.gold = 0
	gs._update_bankrupt()
	check(not gs.bankrupt, "장터·의뢰 선택 중에는 파산 판정 안 함")
	var g2 := GameState.new()
	g2.new_game(4)
	g2.gold = 5
	check(g2.accept_offer(0) and g2.bankrupt and not g2.has_sword(), "의뢰를 받았는데 새 검 값이 없으면 파산")


func test_locations_and_orders() -> void:
	check(Campaign.location_count() == 7, "대장간 7곳")
	var ready := 0
	var prev_goal := 0
	var prev_ember := 0.0
	for i in range(Campaign.location_count()):
		var l := Campaign.location(i)
		check(Loc.has("loc." + String(l["id"])), "장소 이름 (%s)" % l["id"])
		if not Campaign.location_ready(i):
			continue
		ready += 1
		check(i == ready - 1, "만들어진 장소는 앞에서부터 이어짐")
		check(int(l["goal"]) > prev_goal and int(l["goal"]) <= Balance.MAX_LEVEL, "목표 단계가 갈수록 높음 (+%d)" % l["goal"])
		check(int(l.get("goal_count", 0)) >= 1, "목표 개수 (%d자루)" % int(l.get("goal_count", 0)))
		check(float(l["ember_mul"]) > prev_ember, "불씨 배율이 갈수록 큼 (×%.1f)" % l["ember_mul"])
		for sw in l["swords"]:
			check(Balance.SWORDS.has(sw), "장소의 검 존재 (%s)" % sw)
		prev_goal = int(l["goal"])
		prev_ember = float(l["ember_mul"])
	check(ready == 3, "3곳만 만들어짐, 나머지는 준비 중 (%d)" % ready)
	check(Campaign.next_ready(0) and Campaign.next_ready(1) and not Campaign.next_ready(2), "마을→항구→왕성까지 이동")
	check(int(Campaign.location(0)["goal"]) >= 15 and int(Campaign.location(0)["goal_count"]) >= 2, "마을→항구 조건은 +%d 검 %d자루 (빡세게)" % [Campaign.location(0)["goal"], Campaign.location(0)["goal_count"]])
	var gs := GameState.new()
	gs.new_game(9)
	check(gs.phase == "select" and gs.offers.size() == 2 and gs.location_index() == 0, "새 게임: 마을에서 의뢰 2개")
	check(gs.is_tutorial() and int(gs.offers[0]["min_level"]) <= _safe_levels(), "첫 의뢰는 파괴 없는 구간 (+%d)" % gs.offers[0]["min_level"])
	# 납품할수록 요구 단계가 오르고 상한에서 멈춘다
	var prev := 0
	var rising := true
	for n in range(0, 80, 2):
		gs.order_number = n
		var lv := Campaign.order_level(gs)
		if lv < prev:
			rising = false
		prev = lv
	check(rising and prev == Balance.ORDER_MAX_LEVEL, "요구 단계는 오르기만 하고 상한 +%d" % prev)
	gs.order_number = Balance.BOSS_EVERY - 1
	var boss := Campaign.make_offers(gs)
	check(boss[1]["boss"] and (boss[1]["objectives"] as Array).size() == 2 and not boss[0]["boss"], "%d번째 주문마다 큰 의뢰" % Balance.BOSS_EVERY)
	gs.order_number = 0
	gs.meta["location"] = 2
	check(Campaign.order_level(gs) > int(Campaign.location(0)["base_level"]), "왕성은 첫 요구 단계부터 높음")


func test_offers_and_objectives() -> void:
	var bad := 0
	var dup_types := 0
	var checked := 0
	for sd in range(300):
		var gs := GameState.new()
		gs.new_game(sd)
		gs.meta["location"] = sd % 3
		gs.order_number = (sd * 7) % 40
		var offers := Campaign.make_offers(gs)
		var swords: Array = Campaign.location(sd % 3)["swords"]
		if offers.size() != 2:
			bad += 1
			continue
		var a: Dictionary = offers[0]
		var b: Dictionary = offers[1]
		if int(a["min_level"]) != Campaign.order_level(gs):
			bad += 1
		if int(b["min_level"]) <= int(a["min_level"]) and int(a["min_level"]) < Balance.ORDER_MAX_LEVEL:
			bad += 1
		if not (a["sword"] in swords) or not (b["sword"] in swords):
			bad += 1
		if a["objectives"].is_empty() or b["objectives"].is_empty():
			bad += 1
		elif not b["boss"] and int(a["min_level"]) >= 5 and a["objectives"][0]["type"] == b["objectives"][0]["type"]:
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
		{"type": "over", "n": 1}, {"type": "streak", "n": 2}, {"type": "power_great"}, {"type": "no_power"}]
	var st := func(i: int) -> String: return Objectives.status(gs.order["objectives"][i], gs)["state"]
	check(st.call(0) == "ok" and st.call(1) == "pending" and st.call(2) == "ok" and st.call(3) == "pending"
		and st.call(5) == "pending" and st.call(6) == "ok", "시작 상태")
	gs.strike(false, 0)                         # 대성공 (+0 → +2)
	check(st.call(1) == "done", "대성공 1회 달성")
	gs.strike(false, _roll_for(gs, "success"))  # 연속 2
	check(st.call(4) == "done", "연속 성공 2회 달성")
	gs.strike(true, 0)                          # 강타 대성공 (+3 → +7)
	check(gs.level == 7 and st.call(5) == "done" and st.call(6) == "fail", "강타 대성공 달성 · '강타 없이' 실패")
	gs.strike(false, _roll_for(gs, "hold"))
	check(st.call(2) == "fail", "타격 4회 → '3회 이내' 실패")
	check(st.call(3) == "ok", "요구 +6보다 +1 높음 → 달성 가능")
	var d := gs.deliver()
	check(d["ok"] and d["stars"] == 5, "납품 시 달성 목표 5개 (%d)" % d["stars"])
	check(d["bonus"] == 5 * ForgeRules.objective_bonus(d["order"]), "목표 보너스 금화")
	check(gs.stars == 5 and gs.stats["objectives_total"] == 7, "별·목표 통계")
	var g2 := _forge_state(4, "iron", 6)
	g2.order["objectives"] = [{"type": "no_break"}]
	g2.level = 8
	g2.strike(false, 999)
	check(Objectives.status(g2.order["objectives"][0], g2)["state"] == "fail", "파괴 → '파괴 없이' 실패")


func test_shop_rules() -> void:
	var gs := GameState.new()
	gs.new_game(11)
	gs.gold = 2000
	gs._open_shop()
	var stock: Array = gs.shop["tools"]
	check(stock.size() == Balance.SHOP_TOOL_COUNT, "유물 3개 진열")
	for id in stock:
		check(Balance.TOOLS[id]["unlock"] == "", "해금 전에는 기본 유물만 (%s)" % id)
	var id0: String = stock[0]
	var price := gs.tool_price(id0)
	var r := gs.buy_tool(id0)
	check(r["ok"] and gs.has_tool(id0) and gs.gold == 2000 - price, "유물 구매")
	check(not (id0 in gs.shop["tools"]), "산 유물은 진열에서 빠짐")
	check(gs.buy_tool_block(id0) != "", "이미 가진 유물은 다시 못 삼")
	check(not gs.shop.has("mystery_left") and not gs.has_method("buy_mystery"), "수상한 꾸러미는 없다")
	# 최소 보유 금화
	gs.gold = Balance.SHOP_MIN_RESERVE + 5
	if gs.shop["tools"].size() > 0:
		check(gs.buy_tool_block(gs.shop["tools"][0]) == Loc.t("block.reserve", {"g": Loc.gold(Balance.SHOP_MIN_RESERVE)}), "금화 하한 아래로는 구매 불가")
	# 가득 찬 유물 칸 → 교체
	gs.gold = 5000
	gs.tools = ["heavy_anvil", "merchant_scale", "twin_anvil", "glass_hammer"]
	gs.tool_paid = {"heavy_anvil": 220, "merchant_scale": 200, "twin_anvil": 200, "glass_hammer": 160}
	gs.shop["tools"] = ["war_drum"]
	check(gs.buy_tool_block("war_drum") == Loc.t("block.tools_full"), "유물 칸 가득")
	var r2 := gs.buy_tool("war_drum", 1)
	check(r2["ok"] and r2["sold"] == "merchant_scale" and r2["refund"] == 100 and gs.tools.size() == 4 and gs.has_tool("war_drum"), "교체 시 절반 환불")
	# 다시 진열
	var g1 := gs.gold
	var cost: int = gs.shop["reroll_cost"]
	check(gs.reroll_shop()["ok"] and gs.gold == g1 - cost and int(gs.shop["reroll_cost"]) > cost, "다시 진열 비용 증가")
	# 해금 유물
	var g3 := GameState.new()
	g3.new_game(5, ["chain_flame"])
	var pool := Campaign.available_tools(g3)
	check("chain_flame" in pool and not ("lottery_ticket" in pool), "해금한 유물만 장터에 등장")
	var p1 := g3.tool_price("heavy_anvil")
	g3.meta["location"] = 2
	check(g3.tool_price("heavy_anvil") > p1, "왕성 장터는 더 비쌈")
	# 유물 주머니: 칸이 늘어난다
	g3.meta["location"] = 2
	g3.meta["upgrades"] = {"relic_pouch": 2}
	check(g3.max_tools() == Balance.MAX_TOOLS + 2, "유물 주머니 2단계 → %d칸" % g3.max_tools())


func test_events() -> void:
	var seen := {}
	var dice_n := 0
	var dice_w := 0
	for sd in range(300):
		var gs := GameState.new()
		gs.new_game(sd)
		gs.gold = 3000
		gs.phase = "event"
		gs.event = Campaign.pick_event(gs)
		var id: String = gs.event["id"]
		seen[id] = true
		var ev := gs.event.duplicate()
		var before := gs.gold
		var r := gs.choose_event(0)
		check(r["ok"] and gs.phase == "shop" and gs.event.is_empty(), "이벤트 선택 후 장터 (%s)" % id)
		match id:
			"dice":
				dice_n += 1
				var bet := int(ev["bet"])
				check(gs.gold == before + (bet if r["win"] else -bet), "주사위: 판돈만큼 얻거나 잃음")
				if r["win"]:
					dice_w += 1
			"fate_coin":
				check(gs.gold == before + int(ev["gold"]), "운명의 동전: 금화 받기")
			"mystery_chest":
				check(gs.gold == before - int(ev["cost"]), "수상한 상자: 값 지불")
				check(gs.tools.size() == (1 if r["win"] else 0), "수상한 상자: 이기면 유물 1개")
			"wandering_smith":
				check(gs.gold < before and int(gs.next_bonus["levels"]) == 2, "떠돌이 대장장이: 금화 지불, 다음 검 +2")
				gs.leave_shop()
				gs.accept_offer(0)
				check(gs.level == 2, "다음 주문 첫 검 +2 시작")
	check(seen.size() == Balance.EVENT_IDS.size(), "이벤트 %d종이 모두 나옴" % seen.size())
	check(dice_n > 30 and absf(dice_w / float(dice_n) - 0.5) < 0.15, "주사위 승률 %d/%d" % [dice_w, dice_n])
	# 운명의 동전 던지기 → 다음 주문 보상 배율
	var flips := {}
	for sd in range(40):
		var g := GameState.new()
		g.new_game(sd)
		g.phase = "event"
		g.event = {"id": "fate_coin", "gold": 40}
		var fr := g.choose_event(1)
		var mul := float(g.next_bonus["reward_mul"])
		flips[mul] = true
		check(is_equal_approx(mul, 2.0 if fr["win"] else 0.5), "동전 결과와 배율 일치")
		g.leave_shop()
		g.accept_offer(0)
		check(is_equal_approx(float(g.mods()["reward_mul"]), mul) and g.next_bonus.is_empty(), "다음 주문 보상에 배율 적용")
	check(flips.size() == 2, "앞면·뒷면 모두 나옴")
	var g2 := GameState.new()
	g2.new_game(1)
	g2.phase = "event"
	g2.event = {"id": "wandering_smith", "cost": 500, "levels": 2}
	g2.gold = 100
	check(g2.event_option_block(0) != "" and not g2.choose_event(0)["ok"], "돈이 모자라면 유료 선택 불가")
	check(g2.choose_event(1)["ok"] and g2.gold == 100, "거절은 항상 가능")


func test_fever() -> void:
	var gs := _forge_state(7, "iron", 18)
	gs.level = 10
	var need := gs.fever_need()
	check(need == Balance.FEVER_NEED and gs.fever_length() == Balance.FEVER_STRIKES, "피버 기본값 %d타 → %d번" % [need, gs.fever_length()])
	var normal := gs.next_odds()
	var cost0 := gs.strike_cost()
	var started := false
	for i in range(need):
		check(not gs.in_fever(), "게이지가 차기 전엔 피버 아님")
		var r := gs.strike(false, _roll_for(gs, "hold"))
		started = r.get("fever_start", false)
	check(started and gs.in_fever() and gs.fever_left == gs.fever_length(), "%d번째 망치질에 피버 시작" % need)
	check(gs.fever_gauge == 0 and gs.stats["fevers"] == 1, "피버 기록·게이지 비움")
	check(gs.strike_cost() == 0 and gs.strike_cost(true) == 0 and cost0 > 0, "피버 중엔 망치질 공짜")
	var fo := gs.next_odds()
	check(fo["break"] < normal["break"] and fo["great"] > normal["great"], "피버: 파괴↓ 대성공↑ (%d→%d, %d→%d)" % [normal["break"], fo["break"], normal["great"], fo["great"]])
	check(_sum(fo) == 1000, "피버 확률 합계 1000")
	var g0 := gs.gold
	var ended := false
	var n := 0
	while gs.in_fever() and n < 20:
		n += 1
		var r2 := gs.strike(false, _roll_for(gs, "hold"))
		ended = r2.get("fever_end", false)
	check(n == gs.fever_length() and ended and gs.gold == g0, "피버는 %d번 공짜로 치고 끝남" % n)
	# 강타는 게이지를 2칸 채운다
	var g2 := _forge_state(8, "iron", 18)
	g2.strike(true, _roll_for(g2, "hold", true))
	check(g2.fever_gauge == Balance.FEVER_POWER_FILL, "강타 = 게이지 %d칸" % Balance.FEVER_POWER_FILL)
	# 풀무 강화: 더 빨리, 더 길게
	g2.meta["upgrades"] = {"fever_heat": 3}
	check(g2.fever_need() == Balance.FEVER_NEED - 3 and g2.fever_length() == Balance.FEVER_STRIKES + 3, "풀무 3단계")


func test_upgrades() -> void:
	check(Balance.UPGRADE_IDS.size() == 10 and Balance.UPGRADES.size() == 10, "영구 강화 10종")
	var per_loc := {}
	for id in Balance.UPGRADE_IDS:
		var u: Dictionary = Balance.UPGRADES[id]
		per_loc[int(u["loc"])] = int(per_loc.get(int(u["loc"]), 0)) + 1
		check(Loc.has("up." + id) and Loc.has("up.%s.fx" % id), "강화 문장 (%s)" % id)
		check(int(u["max"]) >= 2 and int(u["cost"]) >= 1 and float(u["growth"]) > 1.0, "강화 수치 (%s)" % id)
	check(per_loc == {0: 6, 1: 2, 2: 2}, "마을 6 · 항구 2 · 왕성 2개 (%s)" % str(per_loc))
	var gs := GameState.new()
	gs.new_game(3)
	check(gs.upgrade_block("steady_hand") == Loc.t("block.no_embers"), "불씨가 없으면 못 삼")
	check(gs.upgrade_block("power_master") != "" and not gs.upgrade_unlocked("power_master"), "항구 강화는 마을에서 잠김")
	gs.meta["embers"] = 100000
	var c0 := gs.upgrade_cost("patron")
	var r := gs.buy_upgrade("patron")
	check(r["ok"] and gs.upgrade_level("patron") == 1 and int(gs.meta["embers"]) == 100000 - c0, "강화 구매")
	check(gs.upgrade_cost("patron") > c0, "다음 단계는 더 비쌈 (%d → %d)" % [c0, gs.upgrade_cost("patron")])
	for i in range(30):
		gs.buy_upgrade("patron")
	check(gs.upgrade_maxed("patron") and gs.upgrade_block("patron") == Loc.t("block.upgrade_max"), "최대 단계에서 멈춤")
	check(int(gs.meta["maxed_upgrades"]) == 1, "최대 강화 수 기록")
	# 효과가 실제 규칙에 들어가는지
	var base := GameState.new()
	base.new_game(3)
	var m0 := base.mods()
	base.meta["upgrades"] = {"steady_hand": 4, "patron": 2, "keen_eye": 3, "savings": 2, "preheat": 2}
	var m1 := base.mods()
	check(float(m1["break_mul"]) < float(m0["break_mul"]), "단단한 손 → 파괴↓")
	check(float(m1["reward_mul"]) > float(m0["reward_mul"]), "단골 손님 → 보상↑")
	check(float(m1["great_add"]) > float(m0["great_add"]), "장인의 눈 → 대성공↑")
	check(base.start_level() == 2, "예열 2 → 새 검 +2")
	base.meta["upgrades"]["power_master"] = 2
	check(float(base.mods()["power_break_mul"]) < float(m0["power_break_mul"]), "강타 숙련 → 강타 파괴↓")
	base.meta["upgrades"]["instinct"] = 2
	check(is_equal_approx(base.gamble_bonus(), 0.1), "도박사의 감 2 → 승률 +10%p")
	base.meta["upgrades"]["harvest"] = 5
	base.stats["gold_earned"] = int(Balance.EMBER_DIV * 100)
	check(base.rebirth_embers() == int(floor(10.0 * 2.0)), "불씨 수확 5 → 불씨 ×2 (%d)" % base.rebirth_embers())
	base.meta["embers"] = 0
	base.rebirth(true)
	check(base.begin_life() and base.gold == Balance.START_GOLD + 300, "비상금 2 → 시작 금화 +300 (%d)" % base.gold)


func test_rebirth_and_move() -> void:
	var gs := GameState.new()
	gs.new_game(12)
	check(gs.rebirth_block() == Loc.t("block.no_rebirth"), "번 금화가 없으면 환생 불가")
	check(not gs.begin_life(), "환생 단계가 아니면 새 삶 시작 불가")
	gs.stats["gold_earned"] = int(Balance.EMBER_DIV * 16)
	check(gs.rebirth_embers() == 4 and gs.rebirth_embers(true) == int(floor(4 * Balance.EMBER_BANKRUPT_MUL)), "불씨 = √(번 금화/%d), 파산이면 ×%.1f" % [Balance.EMBER_DIV, Balance.EMBER_BANKRUPT_MUL])
	gs.gold = 999
	gs.tools = ["heavy_anvil"]
	var r := gs.rebirth()
	check(r["ok"] and r["earned"] == 4 and not r["moved"] and gs.phase == "rebirth", "환생 → 영구 강화 단계")
	check(int(gs.meta["embers"]) == 4 and int(gs.meta["rebirths"]) == 1 and gs.life_number() == 2, "불씨·환생 수")
	check(gs.begin_life() and gs.gold == Balance.START_GOLD and gs.tools.is_empty() and gs.order_number == 0 and gs.phase == "select", "새 삶: 금화·유물·주문 처음부터")
	check(int(gs.meta["embers"]) == 4 and gs.stats["gold_earned"] == 0, "불씨는 남고 삶 기록은 새로")
	# 목표 단계 검을 정해진 개수만큼 만들면 이동 준비 → 환생하면 다음 장소
	var goal := gs.location_goal()
	var need := gs.location_goal_count()
	gs.accept_offer(0)
	gs.gold = 100000
	gs.level = goal - 1
	var r1 := gs.strike(false, _roll_for(gs, "success"))
	check(r1["goal"] == "count" and gs.goal_progress() == 1 and not gs.can_move(), "+%d 첫 자루 → 1/%d" % [goal, need])
	gs.strike(false, _roll_for(gs, "hold"))
	gs.level = goal - 1
	var r1b := gs.strike(false, _roll_for(gs, "success"))
	check(r1b["goal"] == "" and gs.goal_progress() == 1, "같은 검은 한 번만 셈")
	# 환생해도 개수는 남는다
	gs.stats["gold_earned"] = int(Balance.EMBER_DIV * 4)
	gs.rebirth()
	gs.begin_life()
	check(gs.goal_progress() == 1 and gs.location_index() == 0, "환생해도 목표 개수 유지 (%d/%d)" % [gs.goal_progress(), need])
	gs.accept_offer(0)
	gs.gold = 100000
	var last := {}
	for k in range(need - 1):
		gs.level = goal - 1
		last = gs.strike(false, _roll_for(gs, "success"))
		gs._clear_sword()
		gs.phase = "blank"
		gs.start_sword()
	check(last["goal"] == "move" and gs.can_move() and gs.goal_progress() == need, "%d자루 다 만들면 이동 준비" % need)
	check(int(gs.meta["best_level"]) >= goal, "최고 단계 기록")
	var lv_before := Campaign.order_level(gs)
	var r2 := gs.rebirth()
	check(r2["moved"] and gs.location_index() == 1 and r2["bonus"] == int(Campaign.location(1)["move_bonus"]), "환생하면 항구로 이동 + 도착 선물")
	check(gs.goal_progress() == 0, "새 장소에서 목표 개수는 0부터")
	gs.begin_life()
	check(gs.location_id() == "harbor" and Campaign.order_level(gs) >= lv_before, "항구에서 새 삶")
	check(float(gs.mods()["reward_mul"]) >= 1.25 and float(gs.mods()["great_add"]) >= 1.0, "항구 혜택: 보상·대성공")
	check(gs.upgrade_unlocked("power_master") and not gs.upgrade_unlocked("instinct"), "항구 강화 열림")
	gs.stats["gold_earned"] = int(Balance.EMBER_DIV * 16)
	check(gs.rebirth_embers() == int(floor(4 * float(Campaign.location(1)["ember_mul"]))), "항구 불씨 배율")
	# 마지막(왕성)에서 목표 = 전설
	gs.meta["location"] = 2
	gs.meta["goal_progress"] = gs.location_goal_count() - 1
	gs.accept_offer(0)
	gs.gold = 100000
	gs.level = Balance.MAX_LEVEL - 1
	var rl := gs.strike(false, _roll_for(gs, "success"))
	check(rl["goal"] == "legend" and int(gs.meta["legend"]) == 1 and not gs.can_move(), "왕성 +%d 검 %d자루 = 전설, 더 갈 곳은 준비 중" % [gs.location_goal(), gs.location_goal_count()])
	# 파산 → 강제 환생
	var g3 := _forge_state(13, "iron", 6, 0)
	g3.stats["gold_earned"] = int(Balance.EMBER_DIV * 9)
	g3._update_bankrupt()
	var r3 := g3.rebirth(true)
	check(g3.bankrupt == false and r3["forced"] and r3["earned"] == int(floor(3 * Balance.EMBER_BANKRUPT_MUL)) and g3.phase == "rebirth", "파산 환생은 불씨가 줄어듦")


## 규칙만으로 여러 삶을 돈다: 힘들면 환생, 불씨로 강화, 목표 달성하면 이동
func test_meta_loop_by_rules() -> void:
	var phases_ok := true
	var first_order_fail := 0
	var moved := 0
	var embers_total := 0
	for s in range(40):
		var gs := GameState.new()
		gs.new_game(2000 + s)
		var lives := 0
		var steps := 0
		var peak := 0
		while lives < 6 and steps < 40000:
			steps += 1
			if gs.phase == "rebirth":
				for id in Balance.UPGRADE_IDS:
					while gs.upgrade_block(id) == "":
						gs.buy_upgrade(id)
				gs.begin_life()
				peak = 0
				continue
			_auto_step(gs)
			peak = maxi(peak, gs.gold)
			if lives == 0 and gs.order_number == 0 and gs.bankrupt:
				first_order_fail += 1
			if not (gs.phase in ["select", "blank", "forge", "done", "event", "shop", "rebirth"]):
				phases_ok = false
			var tired := gs.order_number >= 6 and gs.gold < peak * 0.5 and gs.phase == "select"
			if gs.bankrupt or tired or gs.can_move() and gs.phase == "select":
				var r := gs.rebirth(gs.bankrupt)
				if r["ok"]:
					lives += 1
					embers_total += int(r["earned"]) + int(r["bonus"])
		if gs.location_index() > 0:
			moved += 1
	check(phases_ok, "진행 단계 값이 항상 정상")
	check(first_order_fail == 0, "첫 주문 실패 %d회" % first_order_fail)
	check(embers_total > 0, "환생으로 불씨를 모음 (%d)" % embers_total)
	print("    (메타 루프: 40명 중 %d명이 6번의 삶 안에 다음 대장간으로 이동)" % moved)


func test_achievement_data() -> void:
	var ids := {}
	var keys := {}
	var gs := GameState.new()
	gs.new_game(1)
	for k in gs.stats:
		keys[k] = true
	var life_keys := ["strikes", "deliveries", "guard_saves", "great", "bankrupts", "runs", "tools_owned"]
	var meta_keys := GameState.fresh_meta()
	for a in Balance.ACHIEVEMENTS:
		check(not ids.has(a["id"]), "도전과제 id 중복 없음 (%s)" % a["id"])
		ids[a["id"]] = true
		match String(a["src"]):
			"run":
				check(keys.has(a["stat"]), "삶 기록 키 존재 (%s)" % a["stat"])
			"meta":
				check(meta_keys.has(a["stat"]), "환생 기록 키 존재 (%s)" % a["stat"])
			_:
				check(a["stat"] in life_keys, "누적 기록 키 존재 (%s)" % a["stat"])
		var u: String = a.get("unlock", "")
		check(u == "" or Balance.TOOLS.has(u), "해금 대상 존재 (%s)" % u)
	check(Balance.ACHIEVEMENTS.size() == 33, "도전과제 33개 (%d)" % Balance.ACHIEVEMENTS.size())
	for id in Balance.TOOL_IDS:
		var u2: String = Balance.TOOLS[id]["unlock"]
		check(u2 == "" or ids.has(u2), "유물 해금 도전과제 존재 (%s)" % id)
		check(ResourceLoader.exists("res://assets/relics/%s.png" % id) and Icons.TOOL_COLOR.has(id), "유물 아이콘 그림·색 (%s)" % id)
		for lang in ["ko", "en"]:
			var prev := Loc.lang
			Loc.lang = lang
			var fx := Campaign.tool_short(id)
			Loc.lang = prev
			check(fx != "" and not ("{" in fx) and fx.length() <= 30, "유물 효과 한 줄: 숫자가 다 채워지고 짧다 (%s/%s: %s)" % [id, lang, fx])
	check(Balance.TOOL_IDS.size() == Balance.TOOLS.size() and Balance.TOOL_IDS.size() == 16, "유물 16종")
	var all_tools: int = 0
	for a in Balance.ACHIEVEMENTS:
		if a["id"] == "all_tools":
			all_tools = a["n"]
	check(all_tools == Balance.TOOL_IDS.size(), "'유물 수집가'는 전체 유물 수")


## 효과음 파일이 모두 있는지
func test_assets_exist() -> void:
	# sfx.gd는 자동 로드(Settings)에 기대므로 여기서는 글자로 읽어 목록만 뽑는다
	var src := FileAccess.get_file_as_string("res://scripts/sfx.gd")
	var block := src.substr(src.find("const NAMES := ["), src.find("]", src.find("const NAMES := [")) - src.find("const NAMES := ["))
	var re := RegEx.new()
	re.compile("\"([a-z_0-9]+)\"")
	var names: Array = []
	for m in re.search_all(block):
		names.append(m.get_string(1))
	check(names.size() > 20, "효과음 목록 읽기 (%d)" % names.size())
	var missing: Array = []
	for n in names:
		if not FileAccess.file_exists("res://audio/%s.wav" % n):
			missing.append(n)
	for lv in range(1, Balance.MAX_LEVEL + 1):
		if not FileAccess.file_exists("res://audio/success_%02d.wav" % lv):
			missing.append("success_%02d" % lv)
	check(missing.is_empty(), "효과음 파일 누락: %s" % str(missing))
	check(not FileAccess.file_exists("res://audio/quench.wav"), "담금질 소리는 지움")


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
		needed.append("sword." + id)
	for id in Balance.TOOL_IDS:
		needed.append_array(["tool." + id, "tool.%s.short" % id])
	for a in Balance.ACHIEVEMENTS:
		needed.append_array(["ach." + String(a["id"]), "ach.%s.desc" % a["id"]])
	for t in Balance.OBJECTIVE_TYPES:
		needed.append("obj." + t)
	for l in Balance.LOCATIONS:
		needed.append("loc." + String(l["id"]))
	for id in Balance.UPGRADE_IDS:
		needed.append_array(["up." + id, "up.%s.fx" % id])
	for k in ["new_game", "rebirth"]:
		needed.append("confirm." + k)
	needed.append("confirm.new_game_sub")
	for e in Balance.EVENT_IDS:
		for suf in ["title", "line", "opt0", "opt1", "sub0", "sub1"]:
			needed.append("event.%s.%s" % [e, suf])
	needed.append_array(["event.dice.win", "event.dice.lose", "event.dice.done1",
		"event.fate_coin.win", "event.fate_coin.lose", "event.fate_coin.done0",
		"event.mystery_chest.win", "event.mystery_chest.lose", "event.mystery_chest.done1",
		"event.wandering_smith.done0", "event.wandering_smith.done1"])
	for i in range(SwordArt.TIER_COUNT):
		needed.append("tier.%d" % i)
	for k in Balance.OUTCOMES:
		needed.append_array(["outcome." + k, "howto.out_" + k, "pop." + k])
	var howto_pages := 4   # main.gd의 HOWTO_PAGES (main.gd는 자동 로드에 기대므로 직접 불러오지 않는다)
	check(FileAccess.get_file_as_string("res://scripts/main.gd").contains("const HOWTO_PAGES := %d" % howto_pages), "조작법 쪽 수")
	for i in range(howto_pages):
		needed.append("howto.tab%d" % i)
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
	# 이야기·담금질 문장은 남기지 않는다
	var leftovers: Array = []
	for k in Loc.S:
		if k.begins_with("client.") or k.ends_with(".story") or k.begins_with("heat.") or k.begins_with("zone.") or "quench" in k or "scrap" in k \
				or k.begins_with("chapter.") or k.begins_with("grade.") or k.begins_with("ending.") or k.begins_with("mode.") or "endless" in k:
			leftovers.append(k)
	check(leftovers.is_empty(), "지운 기능의 문장이 남아 있음: %s" % str(leftovers))
	Loc.lang = "en"
	check(Loc.t("menu.rebirth", {"n": 3}) == "Rebirth  (+3 Embers)" and Loc.gold(1234) == "1,234g", "영어 전환")
	Loc.lang = "ko"
	check(Loc.t("menu.rebirth", {"n": 3}) == "환생  (불씨 +3)" and Loc.gold(1234) == "1,234금", "한국어 전환")
	check(Loc.t("order.min_level", {"lv": 7}) == "+7 이상", "자리표시자 치환")


func test_permille_format() -> void:
	check(ForgeRules.format_permille(125) == "12.5%", "12.5%")
	check(ForgeRules.format_permille(0) == "0.0%", "0.0%")
	check(ForgeRules.format_permille(1000) == "100.0%", "100.0%")


## 파괴 확률이 0인 연습 구간의 길이 (BASE_ODDS 앞쪽에서 break가 0인 행 수)
	check(ForgeRules.format_short(125) == "13%" and ForgeRules.format_short(4) == "<1%" and ForgeRules.format_short(0) == "0%", "짧은 % 표기")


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
