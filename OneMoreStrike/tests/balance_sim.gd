## 밸런스 시뮬레이터 (v1.3 환생 루프).
## 가상의 플레이어가 처음부터 여러 번의 삶을 돌며 환생 → 영구 강화 → 장소 이동을 한다.
## 첫 환생·항구·왕성·전설까지 걸리는 (예상) 시간과 삶 수, 삶마다 받는 불씨를 본다.
## 실행: godot --headless --path . -s res://tests/balance_sim.gd -- --players=200 [--hours=10] [--policy=balanced]
extends SceneTree

# 예상 시간 추정용(초): 사람이 확률을 보고 고민하는 시간까지 포함한 행동당 평균 시간
const T_STRIKE := 3.4          # 망치질 연출(약 1.5초) + 고민
const T_FEVER_STRIKE := 1.6    # 피버 중엔 빠르게 친다 (연출 1.6배속 + 고민 없음)
const T_SELECT := 10.0
const T_DONE := 4.0
const T_SHOP := 12.0
const T_EVENT := 7.0
const T_REBIRTH := 25.0        # 환생 확인 + 영구 강화 고르기

## 장터에서 사는 순서 (앞쪽일수록 먼저)
const PRIORITY := ["heavy_anvil", "phoenix_feather", "war_drum", "ward_charm", "first_blow", "twin_anvil", "merchant_scale",
	"lucky_horseshoe", "chain_flame", "insurance", "amplifier_rune", "midas_touch", "gambler_coin", "lottery_ticket",
	"glass_hammer", "cursed_scabbard"]
## 영구 강화를 고를 때의 가중치 (값 × 비용이 가장 작은 것부터 산다)
const UP_WEIGHT := {"steady_hand": 1.0, "patron": 1.0, "harvest": 1.1, "savings": 1.4, "keen_eye": 1.2,
	"fever_heat": 1.5, "power_master": 1.0, "preheat": 1.2, "relic_pouch": 0.9, "instinct": 2.5}

var players := 200
var max_hours := 10.0
var policy := "balanced"
var verbose := false
var no_shop := false
var no_power := false


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		var s := String(a)
		if s.begins_with("--players="):
			players = int(s.split("=")[1])
		elif s.begins_with("--hours="):
			max_hours = float(s.split("=")[1])
		elif s.begins_with("--policy="):
			policy = s.split("=")[1]
		elif s == "--verbose":
			verbose = true
		elif s == "--no-shop":
			no_shop = true
		elif s == "--no-power":
			no_power = true
	print("플레이어 %d명 · 성향 %s · 최대 %.0f시간" % [players, policy, max_hours])
	_meta_run()
	quit(0)


func _meta_run() -> void:
	var t_first: Array = []         # 첫 환생까지 (분)
	var ember_first: Array = []     # 첫 환생 불씨
	var t_loc := {1: [], 2: []}     # 항구·왕성 도착까지 (분)
	var lives_loc := {1: [], 2: []}
	var t_legend: Array = []
	var life_min := {0: [], 1: [], 2: []}      # 장소별 삶 길이 (분)
	var life_emb := {0: [], 1: [], 2: []}      # 장소별 삶 한 번의 불씨
	var life_orders := {0: [], 1: [], 2: []}
	var life_best := {0: [], 1: [], 2: []}
	var bankrupt_lives := 0
	var all_lives := 0
	var fevers := 0
	var strikes := 0
	var up_at_harbor: Array = []
	for p in range(players):
		var gs := GameState.new()
		gs.new_game(555000 + p)
		var t := 0.0
		var life_t := 0.0
		var peak := 0
		var loop := 0
		var reached := {}
		while t < max_hours * 3600.0 and loop < 2000000:
			loop += 1
			if gs.phase == "rebirth":
				_buy_upgrades(gs)
				gs.begin_life()
				t += T_REBIRTH
				life_t = 0.0
				peak = 0
				continue
			var dt := _step(gs)
			t += dt
			life_t += dt
			peak = maxi(peak, gs.gold)
			if int(gs.meta.get("legend", 0)) == 1 and not reached.has("legend"):
				reached["legend"] = true
				t_legend.append(t / 60.0)
			if _want_rebirth(gs, peak):
				var li := gs.location_index()
				var r := gs.rebirth(gs.bankrupt)
				if not r["ok"]:
					continue
				all_lives += 1
				if r["forced"]:
					bankrupt_lives += 1
				var got := int(r["earned"]) + int(r["bonus"])
				life_min[li].append(life_t / 60.0)
				life_emb[li].append(int(r["earned"]))
				life_orders[li].append(int(r["deliveries"]))
				life_best[li].append(int(r["best_level"]))
				fevers += int(gs.stats.get("fevers", 0))
				strikes += int(gs.stats.get("strikes", 0))
				if int(gs.meta["rebirths"]) == 1:
					t_first.append(t / 60.0)
					ember_first.append(got)
				if r["moved"]:
					var to := int(r["to"])
					t_loc[to].append(t / 60.0)
					lives_loc[to].append(int(gs.meta["rebirths"]))
					if to == 1:
						up_at_harbor.append(_up_summary(gs))
					if verbose:
						print("  #%d → %s  %.0f분 · %d번째 환생 · 불씨 합 %d · %s" % [p, Campaign.location(to)["id"], t / 60.0, gs.meta["rebirths"], gs.meta["total_embers"], _up_summary(gs)])
			if reached.has("legend"):
				break
	print("")
	print("── 첫 환생 ──")
	print("  시간(분) %s" % _q(t_first))
	print("  받은 불씨 %s" % _q(ember_first))
	for li in [1, 2]:
		var name: String = Campaign.location(li)["id"]
		print("── %s 도착 (%d/%d명) ──" % [name, t_loc[li].size(), players])
		if not t_loc[li].is_empty():
			print("  시간(분) %s" % _q(t_loc[li]))
			print("  환생 횟수 %s" % _q(lives_loc[li]))
	print("── 전설(+20 @왕성) (%d/%d명) ──" % [t_legend.size(), players])
	if not t_legend.is_empty():
		print("  시간(분) %s" % _q(t_legend))
	for li in [0, 1, 2]:
		if life_min[li].is_empty():
			continue
		print("── 삶 한 번 @%s (%d번) ──" % [Campaign.location(li)["id"], life_min[li].size()])
		print("  길이(분) %s" % _q(life_min[li]))
		print("  불씨 %s" % _q(life_emb[li]))
		print("  납품 %s · 최고 단계 %s" % [_q(life_orders[li]), _q(life_best[li])])
	print("── 기타 ──")
	print("  파산으로 끝난 삶 %.0f%% · 삶당 피버 %.1f번 · 피버 간격 %.0f타" % [
		100.0 * bankrupt_lives / maxi(1, all_lives), float(fevers) / maxi(1, all_lives), float(strikes) / maxi(1, fevers)])
	if not up_at_harbor.is_empty():
		print("  항구 도착 때 강화 예: %s" % up_at_harbor[up_at_harbor.size() / 2])


func _q(a: Array) -> String:
	if a.is_empty():
		return "-"
	var s := a.duplicate()
	s.sort()
	var n := s.size()
	var f := func(v) -> String: return ("%.0f" % v) if (v is float) else str(v)
	return "10%%:%s  25%%:%s  중앙:%s  75%%:%s  90%%:%s" % [f.call(s[n / 10]), f.call(s[n / 4]), f.call(s[n / 2]), f.call(s[n * 3 / 4]), f.call(s[n * 9 / 10])]


func _up_summary(gs: GameState) -> String:
	var parts: PackedStringArray = []
	for id in Balance.UPGRADE_IDS:
		var lv := gs.upgrade_level(id)
		if lv > 0:
			parts.append("%s%d" % [id.substr(0, 5), lv])
	return " ".join(parts)


## 영구 강화: (비용 × 가중치)가 가장 작은 것부터 살 수 있을 때까지
func _buy_upgrades(gs: GameState) -> void:
	for guard in range(100):
		var best := ""
		var best_v := INF
		for id in Balance.UPGRADE_IDS:
			if gs.upgrade_block(id) != "":
				continue
			var v := float(gs.upgrade_cost(id)) * float(UP_WEIGHT[id]) * (1.0 + 0.08 * gs.upgrade_level(id))
			if v < best_v:
				best_v = v
				best = id
		if best == "":
			return
		gs.buy_upgrade(best)


## 환생할까: 파산 · 다음 장소로 갈 수 있음 · 힘들어짐(금화가 최고치의 절반 아래로, 6주문 이후)
func _want_rebirth(gs: GameState, peak: int) -> bool:
	if gs.bankrupt:
		return true
	if gs.phase != "select":
		return false
	if gs.can_move():
		return true
	if gs.rebirth_block() != "":
		return false
	return gs.order_number >= 6 and gs.gold < peak * 0.5


## 한 행동을 하고 걸린 시간(초)을 돌려준다
func _step(gs: GameState) -> float:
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
			gs.start_sword()
			if not gs.has_sword():
				gs._update_bankrupt()
			return 0.0
		"forge":
			var fever := gs.in_fever()
			var dt := T_FEVER_STRIKE if fever else T_STRIKE
			if gs.can_deliver() and _should_deliver(gs):
				gs.deliver()
				return dt
			var pw := _use_power(gs)
			if gs.can_strike(pw):
				gs.strike(pw)
			elif gs.can_strike(false):
				gs.strike(false)
			elif gs.can_deliver():
				gs.deliver()
			else:
				gs._update_bankrupt()
			if not gs.has_sword() and gs.phase == "blank":
				gs.start_sword()
				if not gs.has_sword():
					gs._update_bankrupt()
			return dt
		"done":
			gs.advance_from_done()
			return T_DONE
		"event":
			var id: String = gs.event["id"]
			var opt := 0
			match id:
				"dice":
					opt = 1 if policy == "careful" or gs.gold < int(gs.event["bet"]) * 3 else 0
				"fate_coin":
					opt = 1 if policy in ["greedy"] else 0
				"mystery_chest", "wandering_smith":
					opt = 0 if gs.gold - int(gs.event["cost"]) >= _keep_gold(gs) else 1
			if gs.event_option_block(opt) != "":
				opt = 1 - opt
			gs.choose_event(opt)
			return T_EVENT
		"shop":
			var budget := gs.gold - _keep_gold(gs)
			if no_shop:
				budget = -1
			for id in PRIORITY:
				if id in gs.shop["tools"] and gs.buy_tool_block(id) == "" and gs.tool_price(id) <= budget:
					gs.buy_tool(id)
					budget = gs.gold - _keep_gold(gs)
			gs.leave_shop()
			return T_SHOP
	return 0.0


## 강타: 파괴 확률이 감당할 만할 때만 (피버 중엔 더 과감하게)
func _use_power(gs: GameState) -> bool:
	if no_power or _has_obj(gs, "no_power"):
		return false
	var need: int = _target(gs) - gs.level
	if need <= 1 and not _has_obj(gs, "power_great"):
		return false
	var brk: int = gs.next_odds(true)["break"]
	var lim := {"careful": 0, "balanced": 120, "greedy": 250}.get(policy, 120) as int
	if gs.in_fever():
		lim += 80
	return brk <= lim


func _has_obj(gs: GameState, t: String) -> bool:
	for o in gs.order.get("objectives", []):
		if o["type"] == t:
			return true
	return false


## 장소 목표에 가까우면 그 단계까지 올려 본다 (금화 여유가 있을 때)
func _target(gs: GameState) -> int:
	var need := int(gs.order["min_level"])
	var goal := gs.location_goal()
	var goal_open := not gs.goal_done()
	if goal_open and goal - need <= 3 and gs.gold > gs.strike_cost() * 25:
		return goal
	return need


func _keep_gold(gs: GameState) -> int:
	return 120 + 22 * Campaign.order_level(gs) + 120 * gs.location_index()


func _bold_threshold(gs: GameState) -> int:
	return 250 + 70 * Campaign.order_level(gs) * (1 + gs.location_index())


func _should_deliver(gs: GameState) -> bool:
	if not gs.can_strike():
		return true
	if gs.level < _target(gs):
		return false
	var over: int = gs.level - int(gs.order["min_level"])
	var brk: int = gs.next_odds()["break"]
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
	return true
