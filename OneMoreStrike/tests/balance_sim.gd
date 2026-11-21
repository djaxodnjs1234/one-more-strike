## 밸런스 시뮬레이터: 플레이 성향 4가지로 캠페인을 수천 판 돌려 승률·타격 수·예상 플레이 시간·금화 분포를 본다.
## 실행: godot --headless --path . -s res://tests/balance_sim.gd   (판 수: -- --runs=2000)
extends SceneTree

# 예상 시간 추정용(초): 사람이 확률을 보고 고민하는 시간까지 포함한 행동당 평균 시간
const T_STRIKE := 3.2
const T_QUENCH := 1.3
const T_BLANK := 5.0
const T_SELECT := 14.0
const T_DONE := 6.0
const T_SHOP := 16.0
const T_EVENT := 9.0
const T_CHAPTER := 10.0

const DEFENSIVE := ["heavy_anvil", "master_tongs", "slow_coals", "apron", "merchant_scale", "spirit_bucket",
	"precise_hammer", "frost_stone", "scrap_magnet", "bellows", "ward_charm", "lucky_horseshoe", "chain_flame",
	"honor_badge", "crucible", "gambler_die"]

var runs := 2000
var base_tools := false


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if String(a).begins_with("--runs="):
			runs = int(String(a).split("=")[1])
		if String(a) == "--base-tools":
			base_tools = true
	print("도구 풀: %s" % ("기본 도구만 (첫 판)" if base_tools else "전체 해금 (숙련자)"))
	for policy in (["careful", "balanced", "greedy"] if base_tools else ["careful", "balanced", "greedy", "reckless"]):
		_run(policy)
	if not base_tools:
		_endless()
	quit(0)


func _run(policy: String) -> void:
	var wins := 0
	var fail_at := {}
	var grades := {"S": 0, "A": 0, "B": 0, "C": 0}
	var win_times: Array = []
	var all_times: Array = []
	var win_golds: Array = []
	var win_strikes := 0
	var stars_sum := 0
	var obj_stats := {}
	var tools_sum := 0
	for i in range(runs):
		var gs := GameState.new()
		gs.new_game(777000 + i, "campaign", [] if base_tools else Balance.TOOL_IDS.duplicate())
		var t := 0.0
		var loop := 0
		while not gs.finished and not gs.bankrupt and loop < 40000:
			loop += 1
			t += _step(gs, policy, obj_stats)
		all_times.append(t)
		stars_sum += gs.stars
		tools_sum += gs.tools.size()
		if gs.finished:
			wins += 1
			win_times.append(t)
			win_golds.append(gs.gold)
			win_strikes += int(gs.stats["strikes"])
			grades[gs.grade()["grade"]] += 1
		else:
			var k := gs.order_number + 1
			fail_at[k] = int(fail_at.get(k, 0)) + 1
	var n := float(runs)
	print("── %s (%d판) ──" % [policy, runs])
	print("  승률 %.1f%%   실패한 주문 번호 분포 %s" % [wins / n * 100.0, str(fail_at)])
	all_times.sort()
	print("  한 판 예상 시간(실패 포함) 중앙값 %.1f분" % [all_times[runs / 2] / 60.0])
	print("  평균 별 %.1f개 · 평균 도구 %.1f개" % [stars_sum / n, tools_sum / n])
	if wins > 0:
		win_times.sort()
		win_golds.sort()
		print("  이긴 판: 평균 타격 %.0f, 예상 시간 중앙값 %.1f분 (10%%~90%%: %.1f~%.1f분)" % [
			float(win_strikes) / wins, win_times[wins / 2] / 60.0, win_times[wins / 10] / 60.0, win_times[wins * 9 / 10] / 60.0])
		print("  이긴 판 금화 분위 25/50/75/90%%: %d / %d / %d / %d   등급 %s" % [
			win_golds[wins / 4], win_golds[wins / 2], win_golds[wins * 3 / 4], win_golds[wins * 9 / 10], str(grades)])
	var line := "  보너스 목표 달성률:"
	for k in obj_stats:
		var v: Vector2i = obj_stats[k]
		line += " %s %.0f%%(%d)" % [k, 100.0 * v.x / maxi(1, v.y), v.y]
	print(line)


func _endless() -> void:
	var orders: Array = []
	for i in range(runs / 4):
		var gs := GameState.new()
		gs.new_game(888000 + i, "endless", Balance.TOOL_IDS.duplicate())
		var loop := 0
		while not gs.bankrupt and loop < 60000 and gs.order_number < 80:
			loop += 1
			_step(gs, "balanced", {})
		orders.append(gs.order_number)
	orders.sort()
	print("── 무한 단조 (균형형, %d판) ── 납품 주문 수 25/50/75/90%%: %d / %d / %d / %d" % [
		orders.size(), orders[orders.size() / 4], orders[orders.size() / 2], orders[orders.size() * 3 / 4], orders[orders.size() * 9 / 10]])


## 한 행동을 하고 걸린 시간(초)을 돌려준다
func _step(gs: GameState, policy: String, obj_stats: Dictionary) -> float:
	match gs.phase:
		"select":
			var pick := 0
			if gs.offers.size() > 1:
				match policy:
					"careful":
						pick = 0
					"balanced":
						pick = 1 if gs.gold >= _bold_threshold(gs) else 0
					_:
						pick = 1
			gs.accept_offer(pick)
			return T_SELECT
		"blank":
			var use_guard := policy != "reckless" and int(gs.order["min_level"]) >= 9 \
				and gs.scrap >= Balance.GUARD_SCRAP_COST + 4
			if _has_obj(gs, "no_scrap") and policy == "careful":
				use_guard = false
			var pf := gs.max_affordable_preforge(use_guard)
			if _has_obj(gs, "no_scrap") and policy == "careful" and gs.can_start_sword(0, false):
				pf = 0
			if not gs.can_start_sword(pf, use_guard):
				use_guard = false
				pf = gs.max_affordable_preforge(false)
			gs.start_sword(pf, use_guard)
			return T_BLANK
		"forge":
			if gs.can_deliver() and _should_deliver(gs, policy):
				var objs: Array = gs.order.get("objectives", [])
				var res := gs.deliver()
				for r in res["objectives"]:
					var k: String = r["obj"]["type"]
					var v: Vector2i = obj_stats.get(k, Vector2i.ZERO)
					obj_stats[k] = v + Vector2i(1 if r["ok"] else 0, 1)
				return T_STRIKE
			var zone := ForgeRules.heat_zone(gs.heat)
			var risky: bool = gs.next_odds()["break"] > 0
			if policy != "reckless" and zone == "hot" and risky and gs.can_quench():
				gs.quench()
				return T_QUENCH
			if policy == "reckless" and gs.heat >= 95 and risky and gs.can_quench():
				gs.quench()
				return T_QUENCH
			if zone == "cold" and policy != "reckless" and not risky:
				pass
			if gs.can_strike():
				gs.strike()
			elif gs.can_deliver():
				gs.deliver()
			else:
				gs._update_bankrupt()
			return T_STRIKE
		"done":
			gs.advance_from_done()
			return T_DONE
		"chapter":
			gs.advance_from_chapter()
			return T_CHAPTER
		"event":
			var opt := 0
			if gs.event_option_block(0) != "":
				opt = 1
			elif gs.event["id"] in ["wandering_smith", "apprentice"] and policy == "reckless":
				opt = 1
			gs.choose_event(opt)
			return T_EVENT
		"shop":
			if policy != "reckless":
				var budget := gs.gold - _keep_gold(gs, policy)
				for id in DEFENSIVE:
					if id in gs.shop["tools"] and gs.buy_tool_block(id) == "" and gs.tool_price(id) <= budget:
						gs.buy_tool(id)
						budget = gs.gold - _keep_gold(gs, policy)
				if gs.scrap < 6 and gs.scrap_bundle_block() == "" and int(gs.shop["scrap_price"]) <= budget and policy != "careful":
					gs.buy_scrap_bundle()
			gs.leave_shop()
			return T_SHOP
	return 0.0


func _has_obj(gs: GameState, t: String) -> bool:
	for o in gs.order.get("objectives", []):
		if o["type"] == t:
			return true
	return false


## 장터에서 남겨 둘 금화: 다음 주문을 감당할 만큼
func _keep_gold(gs: GameState, policy: String) -> int:
	var base := 180 + 160 * gs.chapter_index
	if policy == "careful":
		base = int(base * 1.6)
	return base


func _bold_threshold(gs: GameState) -> int:
	return [250, 700, 1600][clampi(gs.chapter_index, 0, 2)] if gs.mode == "campaign" else 1500


func _should_deliver(gs: GameState, policy: String) -> bool:
	var over: int = gs.level - int(gs.order["min_level"])
	var brk: int = gs.next_odds()["break"]
	if not gs.can_strike():
		return true
	# 보너스 목표 '목표보다 +n'이 있으면 그만큼은 올린다 (조심형 제외)
	var need_over := 0
	for o in gs.order.get("objectives", []):
		if o["type"] == "over":
			need_over = int(o["n"])
	match policy:
		"careful":
			return true
		"balanced":
			return over >= maxi(1, need_over) or brk > 150
		"greedy":
			return over >= 2 or brk > 280
		_:
			return over >= 3 or gs.level >= Balance.MAX_LEVEL
	return true
