## 게임 전체 상태: 이번 삶(금화·유물·주문·검)과 환생해도 남는 기록(meta: 불씨·영구 강화·대장간).
## 화면과 분리되어 있어 테스트에서 직접 쓰며, to_dict()/from_dict()로 저장·이어하기를 한다.
##
## 진행 단계(phase): select(의뢰 고르기) → blank(새 검이 필요함) → forge(대장간) → done(납품 완료)
##   → [event(이벤트)] → shop(장터) → select … (끝없이 이어진다)
## 환생: 아무 때나 rebirth() → rebirth(영구 강화 고르기) → begin_life() → select …  (파산하면 강제로 환생)
## blank는 잠깐 거쳐 가는 단계다: 화면이 start_sword()를 바로 불러 새 검을 올린다.
class_name GameState
extends RefCounted

const SAVE_VERSION := 4

var seed_value: int = 0
var rng := RandomNumberGenerator.new()       # 타격 판정 전용
var run_rng := RandomNumberGenerator.new()   # 의뢰·장터 진열·이벤트 종류 전용
var luck_rng := RandomNumberGenerator.new()  # 유물 발동·도박 결과 전용 (타격 결과와 섞이지 않게 분리)

var meta: Dictionary = {}       # 환생해도 남는 기록 (fresh_meta 참고)

var phase: String = "select"
var gold: int = 0
var stars: int = 0
var order_number: int = 0       # 이번 삶에서 납품한 주문 수

var order: Dictionary = {}      # 수락한 주문
var offers: Array = []          # 고를 수 있는 의뢰
var shop: Dictionary = {}       # 장터 진열
var event: Dictionary = {}      # 진행 중 이벤트
var last_event: String = ""
var last_delivery: Dictionary = {}

var tools: Array = []           # 장착한 유물 id
var tool_paid: Dictionary = {}  # 유물별 산 값 (되팔기용)
var unlocked_tools: Array = []  # 도전과제로 해금된 유물 (장터에 나올 수 있음)

var sword_id: String = ""       # ""이면 모루 위에 검이 없다
var level: int = 0
var guard: int = 0              # 남은 수호 (파괴 1회를 유지로 바꿈, 수호 부적)
var sword_peak: int = 0
var blade_goal: bool = false    # 이 검이 이미 장소 목표 개수에 들어갔는가 (한 자루는 한 번만 센다)
var success_streak: int = 0     # 콤보: 연속 성공(성공·대성공)
var blade_strikes: int = 0      # 지금 검에 한 타격 수 (첫 망치)
var blade_spent: int = 0        # 지금 검에 쓴 금화 (보험 증서)
var last_outcome: String = ""
var last_start: Dictionary = {} # 마지막으로 새 검을 올린 결과 (화면 표시용, 저장 안 함)

var order_stats: Dictionary = {}
var order_mods: Dictionary = {"reward_mul": 1.0}   # 이번 주문에만 적용 (이벤트)
var next_bonus: Dictionary = {}                     # 다음 주문에 적용될 이벤트 효과
var first_sword_bonus: int = 0  # 이번 주문 첫 검의 추가 시작 단계 (떠돌이 대장장이)
var free_guard: int = 0         # 이번 주문 첫 검의 수호 (수호 부적)
var fever_gauge: int = 0        # 피버 게이지 (가득 차면 피버)
var fever_left: int = 0         # 남은 피버 망치질 수 (0이면 피버 아님)

var bankrupt: bool = false
var history: Array = []         # 타격 결과 기록 (시드 재현 테스트용)
var stats: Dictionary = {}      # 이번 삶 기록
var play_time: float = 0.0      # 이번 삶 플레이 시간


static func fresh_meta() -> Dictionary:
	return {
		"embers": 0, "total_embers": 0, "upgrades": {}, "location": 0, "move_ready": false,
		"rebirths": 0, "legend": 0, "maxed_upgrades": 0, "best_level": 0, "play_time": 0.0, "goal_progress": 0,
		"last_rebirth": {},
	}


## 완전히 새 게임 (불씨·영구 강화·장소까지 처음부터)
func new_game(p_seed: int, p_unlocked: Array = []) -> void:
	seed_value = p_seed
	rng.seed = p_seed
	run_rng.seed = hash(p_seed) ^ 0x5EED5
	luck_rng.seed = hash(p_seed) ^ 0x1C4C
	meta = fresh_meta()
	unlocked_tools = p_unlocked.duplicate()
	history = []
	begin_life(true)


## 새 삶 시작: 금화·유물·주문·검을 처음으로 되돌린다 (meta는 그대로)
func begin_life(force: bool = false) -> bool:
	if not force and phase != "rebirth":
		return false
	gold = Balance.START_GOLD + int(upgrade_value("savings"))
	stars = 0
	order_number = 0
	order = {}
	offers = []
	shop = {}
	event = {}
	last_event = ""
	last_delivery = {}
	tools = []
	tool_paid = {}
	_clear_sword()
	order_stats = _fresh_order_stats()
	order_mods = {"reward_mul": 1.0}
	next_bonus = {}
	first_sword_bonus = 0
	free_guard = 0
	fever_gauge = 0
	fever_left = 0
	bankrupt = false
	play_time = 0.0
	stats = {
		"strikes": 0, "great": 0, "success": 0, "hold": 0, "break": 0,
		"guard_saves": 0, "swords": 0, "best_level": 0,
		"gold_earned": 0, "gold_spent": 0, "deliveries": 0,
		"great_pair": 0, "max_streak": 0, "max_break_level": 0, "comeback": 0,
		"max_over": 0, "max_gold": gold, "stars": 0, "max_tools": 0,
		"objectives_done": 0, "objectives_total": 0, "tools_bought": 0, "events": 0,
		"power_strikes": 0, "power_great": 0, "max_gain": 0, "relic_procs": 0,
		"coin_win": 0, "lottery_win": 0, "phoenix_saves": 0, "dice_win": 0,
		"fevers": 0, "fever_strikes": 0, "fever_power_great": 0,
	}
	offers = Campaign.make_offers(self)
	phase = "select"
	return true


func _clear_sword() -> void:
	sword_id = ""
	level = 0
	guard = 0
	sword_peak = 0
	blade_goal = false
	success_streak = 0
	blade_strikes = 0
	blade_spent = 0
	last_outcome = ""


func _fresh_order_stats() -> Dictionary:
	return {"strikes": 0, "breaks": 0, "greats": 0, "max_streak": 0, "power_strikes": 0, "power_greats": 0}


func has_sword() -> bool:
	return sword_id != ""


func has_order() -> bool:
	return not order.is_empty()


func current_order() -> Dictionary:
	return order


func order_sword_id() -> String:
	return String(order.get("sword", "iron"))


## 맨 처음 삶의 첫 주문 (도움말을 띄운다)
func is_tutorial() -> bool:
	return int(meta.get("rebirths", 0)) == 0 and int(meta.get("location", 0)) == 0 and order_number == 0


func has_tool(id: String) -> bool:
	return id in tools


func location_index() -> int:
	return int(meta.get("location", 0))


func location_id() -> String:
	return String(Campaign.location(location_index())["id"])


func location_goal() -> int:
	return int(Campaign.location(location_index())["goal"])


func life_number() -> int:
	return int(meta.get("rebirths", 0)) + 1


# ─── 영구 강화 ───────────────────────────────────────────────
func upgrade_level(id: String) -> int:
	return int((meta.get("upgrades", {}) as Dictionary).get(id, 0))


## 지금 단계의 효과 크기 (단계 × step)
func upgrade_value(id: String) -> float:
	return upgrade_level(id) * float(Balance.UPGRADES[id]["step"])


func upgrade_unlocked(id: String) -> bool:
	return location_index() >= int(Balance.UPGRADES[id]["loc"])


func upgrade_maxed(id: String) -> bool:
	return upgrade_level(id) >= int(Balance.UPGRADES[id]["max"])


## 다음 단계 값 (불씨)
func upgrade_cost(id: String) -> int:
	var u: Dictionary = Balance.UPGRADES[id]
	return int(ceil(float(u["cost"]) * pow(float(u["growth"]), upgrade_level(id)) - 1e-6))


func upgrade_block(id: String) -> String:
	if not upgrade_unlocked(id):
		return Loc.t("block.upgrade_locked", {"place": Loc.t("loc." + String(Campaign.location(int(Balance.UPGRADES[id]["loc"]))["id"]))})
	if upgrade_maxed(id):
		return Loc.t("block.upgrade_max")
	if int(meta["embers"]) < upgrade_cost(id):
		return Loc.t("block.no_embers")
	return ""


func buy_upgrade(id: String) -> Dictionary:
	var reason := upgrade_block(id)
	if reason != "":
		return {"ok": false, "reason": reason}
	var cost := upgrade_cost(id)
	meta["embers"] = int(meta["embers"]) - cost
	var ups: Dictionary = meta["upgrades"]
	ups[id] = upgrade_level(id) + 1
	var maxed := 0
	for uid in Balance.UPGRADE_IDS:
		if upgrade_maxed(uid):
			maxed += 1
	meta["maxed_upgrades"] = maxed
	return {"ok": true, "id": id, "cost": cost, "level": upgrade_level(id)}


func max_tools() -> int:
	return Balance.MAX_TOOLS + upgrade_level("relic_pouch")


## 도박 승률 보너스 (도박사의 직감)
func gamble_bonus() -> float:
	return upgrade_value("instinct")


# ─── 피버 ────────────────────────────────────────────────────
func fever_need() -> int:
	return maxi(5, Balance.FEVER_NEED - upgrade_level("fever_heat"))


func fever_length() -> int:
	return Balance.FEVER_STRIKES + upgrade_level("fever_heat")


func in_fever() -> bool:
	return fever_left > 0


# ─── 보정값: 유물 + 영구 강화 + 장소 혜택 + 피버 + 이번 주문 이벤트 효과 ─────────
func mods() -> Dictionary:
	var m := {
		"break_mul": 1.0, "power_break_mul": Balance.POWER_BREAK_MUL - upgrade_value("power_master"),
		"great_add": upgrade_value("keen_eye"), "great_mul": 1.0,
		"great_gain": int(Balance.OUTCOME_LEVEL_GAIN["great"]), "success_gain": int(Balance.OUTCOME_LEVEL_GAIN["success"]),
		"reward_mul": 1.0 + upgrade_value("patron"), "combo_mul": 1.0, "strike_cost_mul": 1.0,
	}
	m["break_mul"] = pow(1.0 - float(Balance.UPGRADES["steady_hand"]["step"]), upgrade_level("steady_hand"))
	var perks: Dictionary = Campaign.location(location_index()).get("perks", {})
	m["break_mul"] = float(m["break_mul"]) * float(perks.get("break_mul", 1.0))
	m["reward_mul"] = float(m["reward_mul"]) * float(perks.get("reward_mul", 1.0))
	m["great_add"] = float(m["great_add"]) + float(perks.get("great_add", 0.0))
	for id in tools:
		var t: Dictionary = Balance.TOOLS[id]
		if t.has("break_mul"):
			m["break_mul"] = float(m["break_mul"]) * float(t["break_mul"])
		if t.has("reward_mul"):
			m["reward_mul"] = float(m["reward_mul"]) * float(t["reward_mul"])
		if t.has("combo_mul"):
			m["combo_mul"] = float(m["combo_mul"]) * float(t["combo_mul"])
		if t.has("power_break_mul"):
			m["power_break_mul"] = minf(float(m["power_break_mul"]), float(t["power_break_mul"]))
		if t.has("great_gain"):
			m["great_gain"] = maxi(int(m["great_gain"]), int(t["great_gain"]))
		if t.has("success_gain"):
			m["success_gain"] = maxi(int(m["success_gain"]), int(t["success_gain"]))
	if in_fever():
		m["break_mul"] = float(m["break_mul"]) * Balance.FEVER_BREAK_MUL
		m["great_mul"] = Balance.FEVER_GREAT_MUL
		m["strike_cost_mul"] = 0.0
	m["reward_mul"] = float(m["reward_mul"]) * float(order_mods.get("reward_mul", 1.0))
	return m


# ─── 확률·비용 (화면과 판정 공용) ─────────────────────────────────
func next_odds(power: bool = false) -> Dictionary:
	if not has_sword():
		return {}
	return ForgeRules.get_odds(sword_id, level, mods(), power)


func strike_cost(power: bool = false) -> int:
	if not has_sword() or in_fever():
		return 0
	return ForgeRules.strike_cost(sword_id, level, mods(), power)


func gain_for(outcome: String, power: bool = false) -> int:
	return ForgeRules.level_gain(outcome, mods(), power)


func combo() -> int:
	return mini(success_streak, Balance.COMBO_MAX)


func combo_mul() -> float:
	return ForgeRules.combo_mul(success_streak, mods())


func _spend(cost: int) -> void:
	gold -= cost
	stats["gold_spent"] += cost


func strike_block_reason(power: bool = false) -> String:
	if not has_sword():
		return Loc.t("block.no_sword")
	if level >= Balance.MAX_LEVEL:
		return Loc.t("block.max_level")
	if gold < strike_cost(power):
		return Loc.t("block.no_gold")
	return ""


func can_strike(power: bool = false) -> bool:
	return phase == "forge" and strike_block_reason(power) == ""


## 타격. power=true면 강타. forced_roll(0~999)을 주면 그 값으로 판정한다(테스트용).
func strike(power: bool = false, forced_roll: int = -1) -> Dictionary:
	if not can_strike(power):
		return {"ok": false, "reason": strike_block_reason(power)}
	var m := mods()
	var fever_now := in_fever()
	var odds := ForgeRules.get_odds(sword_id, level, m, power)   # 화면이 보여 주던 바로 그 확률
	var cost := strike_cost(power)
	_spend(cost)
	blade_spent += cost
	var roll := forced_roll if forced_roll >= 0 else rng.randi_range(0, ForgeRules.PRECISION - 1)
	var outcome := ForgeRules.pick_outcome(odds, roll)
	var from := level
	var procs: Array = []
	var result := {
		"ok": true, "outcome": outcome, "effective": outcome, "roll": roll, "odds": odds, "cost": cost,
		"power": power, "from": from, "to": from, "gain": 0, "guarded": false, "revived": false,
		"procs": procs, "gold_gain": 0, "refund": 0, "sword_id": sword_id, "streak": 0,
		"taps": 1 if fever_now else ForgeRules.suspense_taps(odds, power),
		"fever": fever_now, "fever_start": false, "fever_end": false, "goal": "",
	}
	stats["strikes"] += 1
	order_stats["strikes"] += 1
	if power:
		stats["power_strikes"] += 1
		order_stats["power_strikes"] += 1
	var eff := outcome
	# 첫 망치: 새 검의 첫 타격은 성공 이상
	if blade_strikes == 0 and has_tool("first_blow") and eff in ["hold", "break"]:
		eff = "success"
		procs.append("first_blow")
	blade_strikes += 1
	if eff == "break":
		if has_tool("war_drum") and success_streak >= int(Balance.TOOLS["war_drum"]["streak_shield"]):
			eff = "hold"
			procs.append("war_drum")
		elif guard > 0:
			guard -= 1
			eff = "hold"
			result["guarded"] = true
			stats["guard_saves"] += 1
			procs.append("ward_charm")
		elif has_tool("phoenix_feather") and luck_rng.randf() < float(Balance.TOOLS["phoenix_feather"]["revive_chance"]):
			eff = "revive"
			result["revived"] = true
			level = maxi(0, level - int(Balance.TOOLS["phoenix_feather"]["revive_drop"]))
			stats["phoenix_saves"] += 1
			procs.append("phoenix_feather")
	if eff == "hold" and not result["guarded"] and not ("war_drum" in procs) and has_tool("lucky_horseshoe") \
			and luck_rng.randf() < float(Balance.TOOLS["lucky_horseshoe"]["hold_to_success"]):
		eff = "success"
		procs.append("lucky_horseshoe")
	match eff:
		"break":
			stats["max_break_level"] = maxi(int(stats["max_break_level"]), level)
			order_stats["breaks"] += 1
			if has_tool("insurance"):
				var refund := int(round(blade_spent * float(Balance.TOOLS["insurance"]["refund"])))
				gold += refund
				result["refund"] = refund
				procs.append("insurance")
			_clear_sword()
			phase = "blank"
		"revive", "hold":
			success_streak = 0
		"success", "great":
			var gain := ForgeRules.level_gain(eff, m, power)
			level = mini(Balance.MAX_LEVEL, level + gain)
			result["gain"] = gain
			stats["max_gain"] = maxi(int(stats["max_gain"]), gain)
			sword_peak = maxi(sword_peak, level)
			stats["best_level"] = maxi(stats["best_level"], level)
			success_streak += 1
			stats["max_streak"] = maxi(int(stats["max_streak"]), success_streak)
			order_stats["max_streak"] = maxi(int(order_stats["max_streak"]), success_streak)
			if eff == "great":
				order_stats["greats"] += 1
				if last_outcome == "great":
					stats["great_pair"] = 1
				if power:
					stats["power_great"] += 1
					order_stats["power_greats"] += 1
					if fever_now:
						stats["fever_power_great"] += 1
				if has_tool("midas_touch"):
					var g := maxi(1, int(round(float(order.get("reward", 0)) * float(Balance.TOOLS["midas_touch"]["great_gold"]))))
					gold += g
					stats["gold_earned"] += g
					result["gold_gain"] = g
					procs.append("midas_touch")
	if eff in Balance.OUTCOMES:
		stats[eff] += 1
	if has_sword():
		last_outcome = eff
	# 피버: 피버 중이면 1회 소모, 아니면 게이지를 채운다
	if fever_now:
		fever_left -= 1
		stats["fever_strikes"] += 1
		result["fever_end"] = fever_left == 0
	else:
		fever_gauge += Balance.FEVER_POWER_FILL if power else 1
		if fever_gauge >= fever_need():
			fever_gauge = 0
			fever_left = fever_length()
			stats["fevers"] += 1
			result["fever_start"] = true
	result["goal"] = _check_goal()
	stats["relic_procs"] += procs.size()
	result["effective"] = eff
	result["streak"] = success_streak
	result["to"] = level
	stats["max_gold"] = maxi(int(stats["max_gold"]), gold)
	history.append("%s:%d" % [outcome, roll])
	_update_bankrupt()
	return result


func deliver_block_reason() -> String:
	if not has_sword():
		return Loc.t("block.nothing_to_deliver")
	if sword_id != order_sword_id():
		return Loc.t("block.wrong_sword")
	var need: int = order["min_level"]
	if level < need:
		return Loc.t("block.need_level", {"lv": need, "n": need - level})
	return ""


func can_deliver() -> bool:
	return phase == "forge" and deliver_block_reason() == ""


func current_reward() -> int:
	return ForgeRules.reward_for(order, level, mods(), success_streak) if has_sword() else 0


## 다음 타격이 성공해 lv가 되었을 때의 보상 (콤보 +1 포함)
func reward_at(lv: int) -> int:
	return ForgeRules.reward_for(order, lv, mods(), success_streak + 1)


func objective_bonus() -> int:
	return ForgeRules.objective_bonus(order, mods())


func deliver() -> Dictionary:
	if not can_deliver():
		return {"ok": false, "reason": deliver_block_reason()}
	var m := mods()
	var cmb := success_streak
	var reward := ForgeRules.reward_for(order, level, m, cmb)
	var before_luck := reward
	var procs: Array = []
	var coin := ""
	if has_tool("gambler_coin"):
		var t: Dictionary = Balance.TOOLS["gambler_coin"]
		var win := luck_rng.randf() < 0.5 + gamble_bonus()
		coin = "win" if win else "lose"
		reward = int(round(reward * float(t["coin_win"] if win else t["coin_lose"])))
		if win:
			stats["coin_win"] = 1
		procs.append("gambler_coin")
	var lottery := false
	if has_tool("lottery_ticket"):
		var t2: Dictionary = Balance.TOOLS["lottery_ticket"]
		if luck_rng.randf() < float(t2["lottery_chance"]):
			lottery = true
			reward = int(round(reward * float(t2["lottery_mul"])))
			stats["lottery_win"] = 1
			procs.append("lottery_ticket")
	var per_obj := ForgeRules.objective_bonus(order, m)
	var obj_results: Array = []
	var bonus := 0
	var got := 0
	for obj in order.get("objectives", []):
		var ok := Objectives.achieved(obj, self)
		obj_results.append({"obj": obj, "ok": ok, "gold": per_obj if ok else 0})
		if ok:
			bonus += per_obj
			got += 1
	var over := level - int(order["min_level"])
	var result := {
		"ok": true, "reward": reward, "reward_before_luck": before_luck, "bonus": bonus, "stars": got,
		"objectives": obj_results, "level": level, "order": order.duplicate(true), "order_number": order_number,
		"sword_id": sword_id, "over": over, "reward_mul": float(m["reward_mul"]), "combo": mini(cmb, Balance.COMBO_MAX),
		"combo_mul": ForgeRules.combo_mul(cmb, m), "coin": coin, "lottery": lottery, "procs": procs,
	}
	gold += reward + bonus
	stars += got
	stats["gold_earned"] += reward + bonus
	stats["deliveries"] += 1
	stats["stars"] = stars
	stats["objectives_done"] += got
	stats["objectives_total"] += obj_results.size()
	stats["max_over"] = maxi(int(stats["max_over"]), over)
	stats["comeback"] = maxi(int(stats["comeback"]), int(order_stats["breaks"]))
	stats["max_gold"] = maxi(int(stats["max_gold"]), gold)
	stats["relic_procs"] += procs.size()
	_clear_sword()
	order_number += 1
	last_delivery = result
	order_mods = {"reward_mul": 1.0}
	phase = "done"
	bankrupt = false
	return result


## 납품 완료 화면 다음: 이벤트 / 장터
func advance_from_done() -> void:
	if phase != "done":
		return
	_after_order()


func _after_order() -> void:
	if run_rng.randf() < Balance.EVENT_CHANCE:
		event = Campaign.pick_event(self)
		stats["events"] += 1
		phase = "event"
	else:
		_open_shop()


# ─── 이벤트 ──────────────────────────────────────────────────
func event_cost(opt: int) -> int:
	if opt != 0 or event.is_empty():
		return 0
	match String(event["id"]):
		"dice":
			return int(event["bet"])
		"mystery_chest", "wandering_smith":
			return int(event["cost"])
	return 0


func event_option_block(opt: int) -> String:
	if event.is_empty():
		return "-"
	var cost := event_cost(opt)
	if cost > 0 and gold - cost < Balance.SHOP_MIN_RESERVE:
		return Loc.t("block.reserve", {"g": Loc.gold(Balance.SHOP_MIN_RESERVE)})
	if opt == 0 and event["id"] == "mystery_chest":
		if tools.size() >= max_tools():
			return Loc.t("block.tools_full")
		if Campaign.available_tools(self).is_empty():
			return Loc.t("block.no_more_tools")
	return ""


## 이벤트 선택. 돌려주는 값: {ok, id, opt, win(도박 결과, 해당할 때), tool, gold}
func choose_event(opt: int) -> Dictionary:
	if phase != "event" or event_option_block(opt) != "":
		return {"ok": false}
	var id: String = event["id"]
	var r := {"ok": true, "id": id, "opt": opt, "paid": event_cost(opt)}
	match id:
		"dice":
			if opt == 0:
				var bet := int(event["bet"])
				var win := luck_rng.randf() < float(Balance.EVENTS["dice"]["chance"]) + gamble_bonus()
				gold += bet if win else -bet
				stats["gold_spent"] += 0 if win else bet
				r["win"] = win
				r["gold"] = bet
				if win:
					stats["dice_win"] = 1
		"fate_coin":
			if opt == 0:
				gold += int(event["gold"])
				r["gold"] = int(event["gold"])
			else:
				var win2 := luck_rng.randf() < 0.5 + gamble_bonus()
				var e: Dictionary = Balance.EVENTS["fate_coin"]
				next_bonus["reward_mul"] = float(e["win"] if win2 else e["lose"])
				r["win"] = win2
				if win2:
					stats["coin_win"] = 1
		"mystery_chest":
			if opt == 0:
				_spend(int(event["cost"]))
				var win3 := luck_rng.randf() < float(Balance.EVENTS["mystery_chest"]["chance"]) + gamble_bonus()
				r["win"] = win3
				if win3:
					var pool := Campaign.available_tools(self)
					var tid: String = pool[luck_rng.randi_range(0, pool.size() - 1)]
					_add_tool(tid, 0)
					r["tool"] = tid
		"wandering_smith":
			if opt == 0:
				_spend(int(event["cost"]))
				next_bonus["levels"] = int(event["levels"])
	stats["max_gold"] = maxi(int(stats["max_gold"]), gold)
	last_event = id
	event = {}
	_open_shop()
	return r


# ─── 장터 ────────────────────────────────────────────────────
func _open_shop() -> void:
	var mul := Campaign.price_mul(self)
	shop = {
		"tools": Campaign.shop_stock(self),
		"reroll_cost": int(round(Balance.SHOP_REROLL_BASE * mul)),
		"mystery_price": Campaign.mystery_price(self),
		"mystery_left": 1,
	}
	phase = "shop"


func tool_price(id: String) -> int:
	return Campaign.tool_price(self, id)


func tool_refund(index: int) -> int:
	if index < 0 or index >= tools.size():
		return 0
	return int(round(float(tool_paid.get(tools[index], 0)) * Balance.TOOL_SELL_RATE))


## 유물 구매가 불가능한 이유 ("" = 가능). replace_index >= 0이면 그 칸의 유물을 되팔고 산다.
func buy_tool_block(id: String, replace_index: int = -1) -> String:
	if phase != "shop" or not (id in shop.get("tools", [])):
		return "-"
	if has_tool(id):
		return Loc.t("block.owned")
	var refund := tool_refund(replace_index) if replace_index >= 0 else 0
	if gold + refund - tool_price(id) < Balance.SHOP_MIN_RESERVE:
		return Loc.t("block.reserve", {"g": Loc.gold(Balance.SHOP_MIN_RESERVE)})
	if replace_index < 0 and tools.size() >= max_tools():
		return Loc.t("block.tools_full")
	return ""


func buy_tool(id: String, replace_index: int = -1) -> Dictionary:
	var reason := buy_tool_block(id, replace_index)
	if reason != "":
		return {"ok": false, "reason": reason}
	var price := tool_price(id)
	var sold_id := ""
	var refund := 0
	if replace_index >= 0 and replace_index < tools.size():
		refund = tool_refund(replace_index)
		sold_id = tools[replace_index]
		tools.remove_at(replace_index)
		tool_paid.erase(sold_id)
		gold += refund
	_spend(price)
	_add_tool(id, price)
	(shop["tools"] as Array).erase(id)
	stats["tools_bought"] += 1
	return {"ok": true, "id": id, "price": price, "sold": sold_id, "refund": refund}


func _add_tool(id: String, paid: int) -> void:
	if has_tool(id):
		return
	tools.append(id)
	tool_paid[id] = paid
	stats["max_tools"] = maxi(int(stats["max_tools"]), tools.size())


func mystery_block() -> String:
	if phase != "shop":
		return "-"
	if int(shop.get("mystery_left", 0)) <= 0:
		return Loc.t("block.sold_out")
	if tools.size() >= max_tools():
		return Loc.t("block.tools_full")
	if Campaign.available_tools(self).is_empty():
		return Loc.t("block.no_more_tools")
	if gold - int(shop["mystery_price"]) < Balance.SHOP_MIN_RESERVE:
		return Loc.t("block.reserve", {"g": Loc.gold(Balance.SHOP_MIN_RESERVE)})
	return ""


## 수상한 꾸러미: 값을 치르면 장터에 없는 것까지 포함해 무작위 유물 1개
func buy_mystery() -> Dictionary:
	if mystery_block() != "":
		return {"ok": false, "reason": mystery_block()}
	var price := int(shop["mystery_price"])
	_spend(price)
	var pool := Campaign.available_tools(self)
	var id: String = pool[luck_rng.randi_range(0, pool.size() - 1)]
	_add_tool(id, price)
	(shop["tools"] as Array).erase(id)
	shop["mystery_left"] = 0
	stats["tools_bought"] += 1
	return {"ok": true, "id": id, "price": price}


func reroll_block() -> String:
	if phase != "shop":
		return "-"
	if gold - int(shop["reroll_cost"]) < Balance.SHOP_MIN_RESERVE:
		return Loc.t("block.reserve", {"g": Loc.gold(Balance.SHOP_MIN_RESERVE)})
	if Campaign.available_tools(self).is_empty():
		return Loc.t("block.no_more_tools")
	return ""


func reroll_shop() -> Dictionary:
	if reroll_block() != "":
		return {"ok": false}
	var cost := int(shop["reroll_cost"])
	_spend(cost)
	shop["tools"] = Campaign.shop_stock(self)
	shop["reroll_cost"] = cost + int(round(Balance.SHOP_REROLL_STEP * Campaign.price_mul(self)))
	return {"ok": true, "cost": cost}


func leave_shop() -> void:
	if phase != "shop":
		return
	shop = {}
	offers = Campaign.make_offers(self)
	phase = "select"


# ─── 의뢰 선택 ───────────────────────────────────────────────
## 의뢰를 받으면 곧바로 새 검을 올린다 (금화가 모자라면 파산)
func accept_offer(i: int) -> bool:
	if phase != "select" or i < 0 or i >= offers.size():
		return false
	order = offers[i].duplicate(true)
	offers = []
	order_stats = _fresh_order_stats()
	order_mods = {"reward_mul": float(next_bonus.get("reward_mul", 1.0))}
	first_sword_bonus = int(next_bonus.get("levels", 0))
	next_bonus = {}
	free_guard = int(Balance.TOOLS["ward_charm"]["free_guard"]) if has_tool("ward_charm") else 0
	phase = "blank"
	_update_bankrupt()
	if not bankrupt:
		start_sword()
	return true


# ─── 새 검 ───────────────────────────────────────────────────
func blank_gold_cost() -> int:
	return ForgeRules.blank_cost(order_sword_id(), int(order.get("min_level", 0)))


func blank_block_reason() -> String:
	if phase != "blank":
		return "-"
	if has_sword():
		return Loc.t("block.has_sword")
	if gold < blank_gold_cost():
		return Loc.t("block.no_gold")
	return ""


func can_start_sword() -> bool:
	return blank_block_reason() == ""


## 새 검의 시작 단계: 떠돌이 대장장이(이번 주문 첫 검) + 예열된 쇠(영구 강화)
func start_level() -> int:
	return mini(first_sword_bonus + upgrade_level("preheat"), Balance.MAX_LEVEL - 1)


func start_sword() -> Dictionary:
	if not can_start_sword():
		return {"ok": false, "reason": blank_block_reason()}
	var cost := blank_gold_cost()
	_spend(cost)
	var bonus_lv := first_sword_bonus
	sword_id = order_sword_id()
	level = start_level()
	first_sword_bonus = 0
	sword_peak = level
	blade_goal = false
	guard = free_guard
	var free := free_guard
	free_guard = 0
	success_streak = 0
	blade_strikes = 0
	blade_spent = cost
	last_outcome = ""
	stats["swords"] += 1
	stats["best_level"] = maxi(stats["best_level"], level)
	phase = "forge"
	_check_goal()
	_update_bankrupt()
	last_start = {"ok": true, "cost": cost, "level": level, "bonus_levels": bonus_lv, "free_guard": free}
	return last_start


## 파산: 더 이상 아무것도 할 수 없는 상태 (납품도, 타격도, 새 검도 불가) → 강제로 환생한다
func _update_bankrupt() -> void:
	if phase == "forge" and has_sword():
		bankrupt = not can_strike(false) and not can_deliver()
	elif phase == "blank":
		bankrupt = gold < blank_gold_cost()
	else:
		bankrupt = false


# ─── 장소 목표 ───────────────────────────────────────────────
## 목표 단계 검을 goal_count자루 만들면(환생해도 개수는 남는다): 다음 장소가 있으면 이동 준비("move"),
## 마지막 장소면 전설("legend"). 아직 모자라면 "count". 한 자루는 한 번만 센다.
func _check_goal() -> String:
	meta["best_level"] = maxi(int(meta.get("best_level", 0)), level)
	if not has_sword() or level < location_goal() or blade_goal or goal_done():
		return ""
	blade_goal = true
	meta["goal_progress"] = int(meta.get("goal_progress", 0)) + 1
	if goal_progress() < location_goal_count():
		return "count"
	if Campaign.next_ready(location_index()):
		meta["move_ready"] = true
		return "move"
	meta["legend"] = 1
	return "legend"


func location_goal_count() -> int:
	return int(Campaign.loc_of(self).get("goal_count", 1))


func goal_progress() -> int:
	return mini(int(meta.get("goal_progress", 0)), location_goal_count())


## 이 장소의 목표를 이미 다 채웠는가 (이동 준비 완료 또는 전설)
func goal_done() -> bool:
	if Campaign.next_ready(location_index()):
		return bool(meta.get("move_ready", false))
	return int(meta.get("legend", 0)) == 1


func can_move() -> bool:
	return bool(meta.get("move_ready", false)) and Campaign.next_ready(location_index())


# ─── 환생 ────────────────────────────────────────────────────
## 지금 환생하면 받는 불씨 (파산이면 줄어든다)
func rebirth_embers(by_bankrupt: bool = false) -> int:
	var earned := float(stats.get("gold_earned", 0))
	var e := sqrt(maxf(earned, 0.0) / Balance.EMBER_DIV)
	e *= float(Campaign.location(location_index())["ember_mul"]) * (1.0 + upgrade_value("harvest"))
	if by_bankrupt:
		e *= Balance.EMBER_BANKRUPT_MUL
	return int(floor(e + 1e-6))


## 장소를 옮길 때 덤으로 받는 불씨
func move_bonus() -> int:
	if not can_move():
		return 0
	return int(Campaign.location(location_index() + 1).get("move_bonus", 0))


func rebirth_block() -> String:
	if not (phase in ["select", "blank", "forge", "done", "event", "shop"]):
		return "-"
	if rebirth_embers() + move_bonus() <= 0:
		return Loc.t("block.no_rebirth")
	return ""


## 환생: 불씨를 받고(목표를 이뤘으면 다음 장소로 옮기고) 영구 강화 고르기 단계로 간다.
## forced = 파산으로 인한 환생 (불씨가 줄어든다, 불씨가 0이어도 할 수 있다)
func rebirth(forced: bool = false) -> Dictionary:
	if not forced and rebirth_block() != "":
		return {"ok": false, "reason": rebirth_block()}
	var earned := rebirth_embers(forced)
	var from_loc := location_index()
	var moved := can_move()
	var bonus := move_bonus()
	if moved:
		meta["location"] = from_loc + 1
		meta["move_ready"] = false
		meta["goal_progress"] = 0
	meta["embers"] = int(meta["embers"]) + earned + bonus
	meta["total_embers"] = int(meta.get("total_embers", 0)) + earned + bonus
	meta["rebirths"] = int(meta["rebirths"]) + 1
	meta["play_time"] = float(meta.get("play_time", 0.0)) + play_time
	var r := {
		"ok": true, "earned": earned, "bonus": bonus, "moved": moved, "forced": forced,
		"from": from_loc, "to": location_index(), "life": life_number() - 1,
		"gold_earned": int(stats.get("gold_earned", 0)), "deliveries": int(stats.get("deliveries", 0)),
		"best_level": int(stats.get("best_level", 0)), "time": play_time,
	}
	meta["last_rebirth"] = r
	_clear_sword()
	order = {}
	offers = []
	shop = {}
	event = {}
	bankrupt = false
	phase = "rebirth"
	return r


# ─── 저장 / 이어하기 ─────────────────────────────────────────
const _SAVE_KEYS := [
	"seed_value", "meta", "phase", "gold", "stars", "order_number",
	"order", "offers", "shop", "event", "last_event", "last_delivery", "tools", "tool_paid",
	"unlocked_tools", "sword_id", "level", "guard", "sword_peak", "blade_goal", "success_streak", "blade_strikes",
	"blade_spent", "last_outcome", "order_stats", "order_mods", "next_bonus", "first_sword_bonus", "free_guard",
	"fever_gauge", "fever_left", "bankrupt", "history", "stats", "play_time",
]


func to_dict() -> Dictionary:
	var d := {"save_version": SAVE_VERSION, "game_version": Balance.VERSION,
		"rng_seed": rng.seed, "rng_state": rng.state, "run_rng_seed": run_rng.seed, "run_rng_state": run_rng.state,
		"luck_rng_seed": luck_rng.seed, "luck_rng_state": luck_rng.state}
	for k in _SAVE_KEYS:
		var v = get(k)
		d[k] = v.duplicate(true) if (v is Dictionary or v is Array) else v
	return d


func from_dict(d: Dictionary) -> bool:
	if int(d.get("save_version", 0)) != SAVE_VERSION:
		return false
	for k in _SAVE_KEYS:
		if d.has(k):
			var v = d[k]
			set(k, v.duplicate(true) if (v is Dictionary or v is Array) else v)
	rng.seed = int(d["rng_seed"])
	rng.state = int(d["rng_state"])
	run_rng.seed = int(d["run_rng_seed"])
	run_rng.state = int(d["run_rng_state"])
	luck_rng.seed = int(d["luck_rng_seed"])
	luck_rng.state = int(d["luck_rng_state"])
	# 저장된 판에 더 이상 없는 유물·영구 강화가 있으면 뺀다 (버전 차이 대비)
	tools = tools.filter(func(t): return Balance.TOOLS.has(t))
	var base := fresh_meta()
	base.merge(meta, true)
	meta = base
	var ups: Dictionary = meta["upgrades"]
	for k in ups.keys():
		if not Balance.UPGRADES.has(k):
			ups.erase(k)
	return true
