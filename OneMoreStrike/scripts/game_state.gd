## 한 판의 진행 상태와 행동(의뢰 선택·새 검·타격·담금질·납품·장터·이벤트).
## 화면과 분리되어 있어 테스트에서 직접 쓰며, to_dict()/from_dict()로 저장·이어하기를 한다.
##
## 진행 단계(phase): select(의뢰 고르기) → blank(새 검) → forge(대장간) → done(납품 완료)
##   → [chapter(장 완료)] → [event(이벤트)] → shop(장터) → select … → finished(엔딩) / bankrupt(파산)
class_name GameState
extends RefCounted

const SAVE_VERSION := 2

var mode: String = "campaign"   # campaign / endless
var seed_value: int = 0
var rng := RandomNumberGenerator.new()       # 타격 판정 전용
var run_rng := RandomNumberGenerator.new()   # 의뢰·장터·이벤트 전용 (타격 결과와 섞이지 않게 분리)

var phase: String = "select"
var gold: int = 0
var scrap: int = 0
var stars: int = 0
var chapter_index: int = 0
var slot_index: int = 0
var order_number: int = 0       # 지금까지 납품한 주문 수

var order: Dictionary = {}      # 수락한 주문
var offers: Array = []          # 고를 수 있는 의뢰
var shop: Dictionary = {}       # 장터 진열
var event: Dictionary = {}      # 진행 중 이벤트
var last_event: String = ""
var last_delivery: Dictionary = {}
var recent_clients: Array = []

var tools: Array = []           # 장착한 도구 id
var tool_paid: Dictionary = {}  # 도구별 산 값 (되팔기용)
var unlocked_tools: Array = []  # 도전과제로 해금된 도구 (장터에 나올 수 있음)

var sword_id: String = ""       # ""이면 모루 위에 검이 없다
var level: int = 0
var heat: int = 0
var guard: int = 0              # 남은 받침쇠 (파괴 1회를 유지로 바꿈)
var sword_peak: int = 0
var sword_preforge: int = 0     # 이 검을 고철로 몇 단계부터 시작했는지
var success_streak: int = 0     # 연속 성공(성공·대성공)
var hold_chain: int = 0         # 연속 유지 (행운의 편자)
var last_outcome: String = ""

var order_stats: Dictionary = {}
var order_mods: Dictionary = {"reward_mul": 1.0, "strike_mul": 1.0}   # 이번 주문에만 적용 (이벤트)
var next_bonus: Dictionary = {}                                         # 다음 주문에 적용될 이벤트 효과
var first_sword_bonus: int = 0  # 이번 주문 첫 검의 추가 시작 단계 (떠돌이 대장장이)
var free_guard: int = 0         # 이번 주문 첫 검의 무료 받침쇠 (수호 부적)
var chapter_obj_done: int = 0
var chapter_obj_total: int = 0

var finished: bool = false      # 캠페인 마지막 주문 납품 완료
var bankrupt: bool = false
var history: Array = []         # 타격 결과 기록 (시드 재현 테스트용)
var stats: Dictionary = {}
var play_time: float = 0.0


func new_game(p_seed: int, p_mode: String = "campaign", p_unlocked: Array = []) -> void:
	mode = p_mode
	seed_value = p_seed
	rng.seed = p_seed
	run_rng.seed = hash(p_seed) ^ 0x5EED5
	gold = Balance.ENDLESS_START_GOLD if mode == "endless" else Balance.START_GOLD
	scrap = Balance.START_SCRAP
	stars = 0
	chapter_index = 0
	slot_index = 0
	order_number = 0
	order = {}
	offers = []
	shop = {}
	event = {}
	last_event = ""
	last_delivery = {}
	recent_clients = []
	tools = []
	tool_paid = {}
	unlocked_tools = p_unlocked.duplicate()
	_clear_sword()
	order_stats = _fresh_order_stats()
	order_mods = {"reward_mul": 1.0, "strike_mul": 1.0}
	next_bonus = {}
	first_sword_bonus = 0
	free_guard = 0
	chapter_obj_done = 0
	chapter_obj_total = 0
	finished = false
	bankrupt = false
	history = []
	play_time = 0.0
	stats = {
		"strikes": 0, "great": 0, "success": 0, "hold": 0, "break": 0,
		"guard_saves": 0, "quenches": 0, "swords": 0, "best_level": 0,
		"gold_earned": 0, "gold_spent": 0, "scrap_earned": 0, "scrap_sold": 0,
		"deliveries": 0, "chapters_cleared": 0, "campaign_clear": 0, "grade_s": 0,
		"great_pair": 0, "max_streak": 0, "max_break_level": 0, "comeback": 0,
		"no_quench_level": 0, "hot_great": 0, "max_over": 0, "max_gold": gold,
		"perfect_chapters": 0, "stars": 0, "max_tools": 0, "max_scrap": 0,
		"preforge_max_delivered": 0, "endless_orders": 0, "fast_clear": 0, "flawless": 0,
		"objectives_done": 0, "objectives_total": 0, "tools_bought": 0, "events": 0,
	}
	offers = Campaign.make_offers(self)
	phase = "select"


func _clear_sword() -> void:
	sword_id = ""
	level = 0
	heat = 0
	guard = 0
	sword_peak = 0
	sword_preforge = 0
	success_streak = 0
	hold_chain = 0
	last_outcome = ""


func _fresh_order_stats() -> Dictionary:
	return {"strikes": 0, "breaks": 0, "quenches": 0, "greats": 0, "max_streak": 0,
		"hot_strikes": 0, "scrap_used": 0}


func has_sword() -> bool:
	return sword_id != ""


func has_order() -> bool:
	return not order.is_empty()


func current_order() -> Dictionary:
	return order


func order_sword_id() -> String:
	return String(order.get("sword", "iron"))


func is_tutorial() -> bool:
	return bool(order.get("tutorial", false))


func has_tool(id: String) -> bool:
	return id in tools


func chapter_id() -> String:
	if mode == "endless":
		return "endless"
	return String(Balance.CHAPTERS[clampi(chapter_index, 0, Campaign.chapter_count() - 1)]["id"])


# ─── 보정값: 도구 + 연속 기록 + 이번 주문 이벤트 효과 ──────────────────────
func mods() -> Dictionary:
	var m := {
		"break_mul": 1.0, "great_add": 0.0, "warm_success_add": 0.0, "hot_great_scale": 1.0,
		"cold_scale": 1.0, "success_add": 0.0, "strike_cost_mul": 1.0, "heat_gain_add": 0,
		"quench_add": 0, "scrap_mul": 1.0, "reward_mul": 1.0, "objective_mul": 1.0,
		"melt_discount": 0, "preforge_add": 0,
	}
	for id in tools:
		var t: Dictionary = Balance.TOOLS[id]
		for k in t:
			match k:
				"break_mul", "hot_great_scale", "cold_scale", "strike_cost_mul", "scrap_mul", "reward_mul", "objective_mul":
					m[k] = float(m[k]) * float(t[k])
				"great_add", "warm_success_add":
					m[k] = float(m[k]) + float(t[k])
				"heat_gain_add", "quench_add", "melt_discount", "preforge_add":
					m[k] = int(m[k]) + int(t[k])
	if has_tool("lucky_horseshoe"):
		var t: Dictionary = Balance.TOOLS["lucky_horseshoe"]
		m["success_add"] = float(m["success_add"]) + minf(hold_chain * float(t["hold_success_add"]), float(t["hold_cap"]))
	if has_tool("chain_flame"):
		var t2: Dictionary = Balance.TOOLS["chain_flame"]
		m["great_add"] = float(m["great_add"]) + minf(success_streak * float(t2["streak_great_add"]), float(t2["streak_cap"]))
	if mode == "endless":
		m["break_mul"] = float(m["break_mul"]) * endless_pressure()
	m["strike_cost_mul"] = float(m["strike_cost_mul"]) * float(order_mods.get("strike_mul", 1.0))
	m["reward_mul"] = float(m["reward_mul"]) * float(order_mods.get("reward_mul", 1.0))
	return m


## 무한 단조 압박: 납품한 주문이 쌓일수록 파괴 확률 배율이 커진다
func endless_pressure() -> float:
	if mode != "endless":
		return 1.0
	return minf(1.0 + Balance.ENDLESS_BREAK_GROWTH * order_number, Balance.ENDLESS_BREAK_CAP)


# ─── 확률·비용 (화면과 판정 공용) ─────────────────────────────────
func next_odds() -> Dictionary:
	if not has_sword():
		return {}
	return ForgeRules.get_odds(sword_id, level, heat, mods())


## 도구가 없을 때의 확률 (보정 차이 표시용)
func base_odds() -> Dictionary:
	if not has_sword():
		return {}
	return ForgeRules.get_odds(sword_id, level, heat)


func strike_cost() -> int:
	return ForgeRules.strike_cost(sword_id, level, mods()) if has_sword() else 0


## 금화가 부족할 때 자동으로 팔아야 하는 고철 수 (-1이면 팔아도 부족)
func scrap_to_sell_for(cost: int, reserved_scrap: int = 0) -> int:
	if gold >= cost:
		return 0
	var need := int(ceil(float(cost - gold) / Balance.SCRAP_SELL_PRICE))
	if need <= scrap - reserved_scrap:
		return need
	return -1


func _pay(cost: int, reserved_scrap: int = 0) -> int:
	var sell := scrap_to_sell_for(cost, reserved_scrap)
	assert(sell >= 0)
	if sell > 0:
		scrap -= sell
		gold += sell * Balance.SCRAP_SELL_PRICE
		stats["scrap_sold"] += sell
	gold -= cost
	stats["gold_spent"] += cost
	return sell


func _spend(cost: int) -> void:
	gold -= cost
	stats["gold_spent"] += cost


func strike_block_reason() -> String:
	if not has_sword():
		return Loc.t("block.no_sword")
	if level >= Balance.MAX_LEVEL:
		return Loc.t("block.max_level")
	if scrap_to_sell_for(strike_cost()) < 0:
		return Loc.t("block.no_gold")
	return ""


func can_strike() -> bool:
	return phase == "forge" and strike_block_reason() == ""


## 타격. forced_roll(0~999)을 주면 그 값으로 판정한다(테스트용).
func strike(forced_roll: int = -1) -> Dictionary:
	if not can_strike():
		return {"ok": false, "reason": strike_block_reason()}
	var m := mods()
	var odds := ForgeRules.get_odds(sword_id, level, heat, m)   # 화면이 보여 주던 바로 그 확률
	var cost := ForgeRules.strike_cost(sword_id, level, m)
	var heat_before := heat
	var zone_before := ForgeRules.heat_zone(heat)
	var sold := _pay(cost)
	var roll := forced_roll if forced_roll >= 0 else rng.randi_range(0, ForgeRules.PRECISION - 1)
	var outcome := ForgeRules.pick_outcome(odds, roll)
	var from := level
	var result := {
		"ok": true, "outcome": outcome, "roll": roll, "odds": odds, "cost": cost,
		"scrap_sold": sold, "from": from, "to": from, "heat_before": heat_before,
		"guarded": false, "scrap_gain": 0, "sword_id": sword_id, "streak": 0,
	}
	stats["strikes"] += 1
	order_stats["strikes"] += 1
	if zone_before == "hot":
		order_stats["hot_strikes"] += 1
	heat = ForgeRules.heat_after_strike(sword_id, heat, m)
	var effective := outcome
	if outcome == "break" and guard > 0:
		guard -= 1
		result["guarded"] = true
		effective = "hold"
		stats["guard_saves"] += 1
	elif outcome == "break":
		var gain := ForgeRules.scrap_from_break(sword_id, level, m)
		scrap += gain
		result["scrap_gain"] = gain
		stats["scrap_earned"] += gain
		stats["max_break_level"] = maxi(int(stats["max_break_level"]), level)
		order_stats["breaks"] += 1
		_clear_sword()
		phase = "blank"
	else:
		level = ForgeRules.level_after(level, outcome)
		sword_peak = maxi(sword_peak, level)
		stats["best_level"] = maxi(stats["best_level"], level)
	# 연속 기록
	if effective == "great" or effective == "success":
		success_streak += 1
		hold_chain = 0
		stats["max_streak"] = maxi(int(stats["max_streak"]), success_streak)
		order_stats["max_streak"] = maxi(int(order_stats["max_streak"]), success_streak)
		if effective == "great":
			order_stats["greats"] += 1
			if last_outcome == "great":
				stats["great_pair"] = 1
			if heat_before >= 90:
				stats["hot_great"] = 1
	elif effective == "hold":
		success_streak = 0
		hold_chain += 1
	if has_sword():
		last_outcome = effective
	result["streak"] = success_streak
	result["to"] = level
	result["heat_after"] = heat
	if not result["guarded"]:
		stats[outcome] += 1
	stats["max_scrap"] = maxi(int(stats["max_scrap"]), scrap)
	history.append("%s:%d" % [outcome, roll])
	_update_bankrupt()
	return result


func can_quench() -> bool:
	return phase == "forge" and has_sword() and heat > 0


func quench() -> Dictionary:
	if not can_quench():
		return {"ok": false}
	var before := heat
	heat = ForgeRules.heat_after_quench(heat, mods())
	stats["quenches"] += 1
	order_stats["quenches"] += 1
	return {"ok": true, "from": before, "to": heat}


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
	return ForgeRules.reward_for(order, level, mods()) if has_sword() else 0


func reward_at(lv: int) -> int:
	return ForgeRules.reward_for(order, lv, mods())


func objective_bonus() -> int:
	return ForgeRules.objective_bonus(order, mods())


func deliver() -> Dictionary:
	if not can_deliver():
		return {"ok": false, "reason": deliver_block_reason()}
	var m := mods()
	var reward := ForgeRules.reward_for(order, level, m)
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
		"ok": true, "reward": reward, "bonus": bonus, "stars": got, "objectives": obj_results,
		"level": level, "order": order.duplicate(true), "order_number": order_number,
		"sword_id": sword_id, "over": over, "reward_mul": float(m["reward_mul"]),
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
	if int(order_stats["quenches"]) == 0:
		stats["no_quench_level"] = maxi(int(stats["no_quench_level"]), level)
	if sword_preforge >= ForgeRules.max_preforge(m):
		stats["preforge_max_delivered"] = 1
	stats["max_gold"] = maxi(int(stats["max_gold"]), gold)
	chapter_obj_done += got
	chapter_obj_total += obj_results.size()
	recent_clients.append(order["client"])
	while recent_clients.size() > 4:
		recent_clients.pop_front()
	_clear_sword()
	order_number += 1
	if mode == "endless":
		stats["endless_orders"] = order_number
	else:
		slot_index += 1
		if order.get("boss", false):
			stats["chapters_cleared"] += 1
			if chapter_obj_total > 0 and chapter_obj_done == chapter_obj_total:
				stats["perfect_chapters"] += 1
			result["chapter_done"] = true
			result["chapter_stars"] = chapter_obj_done
			result["chapter_stars_total"] = chapter_obj_total
	if order.get("final", false):
		finished = true
		stats["campaign_clear"] = 1
		if ForgeRules.grade_for(gold)["grade"] == "S":
			stats["grade_s"] = 1
		if play_time <= Balance.FAST_CLEAR_SECONDS:
			stats["fast_clear"] = 1
		if int(stats["break"]) == 0:
			stats["flawless"] = 1
	result["final"] = finished
	last_delivery = result
	order_mods = {"reward_mul": 1.0, "strike_mul": 1.0}
	phase = "done"
	bankrupt = false
	return result


## 납품 완료 화면 다음: 엔딩 / 장 완료 / 이벤트 / 장터
func advance_from_done() -> void:
	if phase != "done":
		return
	if finished:
		phase = "finished"
		return
	if last_delivery.get("chapter_done", false):
		phase = "chapter"
		return
	_after_order()


func advance_from_chapter() -> void:
	if phase != "chapter":
		return
	chapter_index = mini(chapter_index + 1, Campaign.chapter_count() - 1)
	slot_index = 0
	chapter_obj_done = 0
	chapter_obj_total = 0
	_after_order()


func _after_order() -> void:
	if run_rng.randf() < Balance.EVENT_CHANCE:
		event = Campaign.pick_event(self)
		stats["events"] += 1
		phase = "event"
	else:
		_open_shop()


# ─── 이벤트 ──────────────────────────────────────────────────
func event_option_block(opt: int) -> String:
	if event.is_empty():
		return "-"
	var id: String = event["id"]
	if opt == 0 and id in ["wandering_smith", "apprentice"]:
		if gold - int(event["cost"]) < Balance.SHOP_MIN_RESERVE:
			return Loc.t("block.reserve", {"g": Loc.gold(Balance.SHOP_MIN_RESERVE)})
	if opt == 0 and id == "old_chest" and tools.size() >= Balance.MAX_TOOLS:
		return Loc.t("block.tools_full")
	return ""


func choose_event(opt: int) -> Dictionary:
	if phase != "event" or event_option_block(opt) != "":
		return {"ok": false}
	var id: String = event["id"]
	match id:
		"wandering_smith":
			if opt == 0:
				_spend(int(event["cost"]))
				next_bonus["levels"] = int(event["levels"])
		"meteor":
			if opt == 0:
				scrap += int(event["scrap"])
			else:
				gold += int(event["gold"])
		"festival":
			if opt == 0:
				next_bonus["reward_mul"] = float(event["reward_mul"])
			else:
				gold += int(event["gold"])
		"apprentice":
			if opt == 0:
				_spend(int(event["cost"]))
				next_bonus["strike_mul"] = float(event["strike_mul"])
		"old_chest":
			if opt == 0:
				_add_tool(String(event["tool"]), 0)
			else:
				scrap += int(event["scrap"])
	stats["max_scrap"] = maxi(int(stats["max_scrap"]), scrap)
	stats["max_gold"] = maxi(int(stats["max_gold"]), gold)
	last_event = id
	var r := {"ok": true, "id": id, "opt": opt}
	event = {}
	_open_shop()
	return r


# ─── 장터 ────────────────────────────────────────────────────
func _open_shop() -> void:
	var mul := Campaign.price_mul(self)
	shop = {
		"tools": Campaign.shop_stock(self),
		"reroll_cost": int(round(Balance.SHOP_REROLL_BASE * mul)),
		"scrap_price": int(round(Balance.SCRAP_BUNDLE_PRICE * mul)),
		"scrap_left": 2,
	}
	phase = "shop"


func tool_price(id: String) -> int:
	return Campaign.tool_price(self, id)


func tool_refund(index: int) -> int:
	if index < 0 or index >= tools.size():
		return 0
	return int(round(float(tool_paid.get(tools[index], 0)) * Balance.TOOL_SELL_RATE))


## 도구 구매가 불가능한 이유 ("" = 가능). replace_index >= 0이면 그 칸의 도구를 되팔고 산다.
func buy_tool_block(id: String, replace_index: int = -1) -> String:
	if phase != "shop" or not (id in shop.get("tools", [])):
		return "-"
	if has_tool(id):
		return Loc.t("block.owned")
	var refund := tool_refund(replace_index) if replace_index >= 0 else 0
	if gold + refund - tool_price(id) < Balance.SHOP_MIN_RESERVE:
		return Loc.t("block.reserve", {"g": Loc.gold(Balance.SHOP_MIN_RESERVE)})
	if replace_index < 0 and tools.size() >= Balance.MAX_TOOLS:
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


func scrap_bundle_block() -> String:
	if phase != "shop":
		return "-"
	if int(shop["scrap_left"]) <= 0:
		return Loc.t("block.sold_out")
	if gold - int(shop["scrap_price"]) < Balance.SHOP_MIN_RESERVE:
		return Loc.t("block.reserve", {"g": Loc.gold(Balance.SHOP_MIN_RESERVE)})
	return ""


func buy_scrap_bundle() -> Dictionary:
	if scrap_bundle_block() != "":
		return {"ok": false}
	_spend(int(shop["scrap_price"]))
	scrap += Balance.SCRAP_BUNDLE_SCRAP
	shop["scrap_left"] = int(shop["scrap_left"]) - 1
	stats["max_scrap"] = maxi(int(stats["max_scrap"]), scrap)
	return {"ok": true}


func leave_shop() -> void:
	if phase != "shop":
		return
	shop = {}
	offers = Campaign.make_offers(self)
	phase = "select"


# ─── 의뢰 선택 ───────────────────────────────────────────────
func accept_offer(i: int) -> bool:
	if phase != "select" or i < 0 or i >= offers.size():
		return false
	order = offers[i].duplicate(true)
	offers = []
	order_stats = _fresh_order_stats()
	order_mods = {"reward_mul": float(next_bonus.get("reward_mul", 1.0)), "strike_mul": float(next_bonus.get("strike_mul", 1.0))}
	first_sword_bonus = int(next_bonus.get("levels", 0))
	next_bonus = {}
	free_guard = int(Balance.TOOLS["ward_charm"]["free_guard"]) if has_tool("ward_charm") else 0
	phase = "blank"
	_update_bankrupt()
	return true


# ─── 새 검 준비 ──────────────────────────────────────────────
func blank_scrap_cost(preforge: int, use_guard: bool) -> int:
	return ForgeRules.preforge_scrap_cost(order_sword_id(), preforge, mods()) \
		+ (Balance.GUARD_SCRAP_COST if use_guard else 0)


func blank_gold_cost() -> int:
	return int(Balance.SWORDS[order_sword_id()]["blank_cost"])


func max_preforge() -> int:
	return ForgeRules.max_preforge(mods())


func blank_block_reason(preforge: int, use_guard: bool) -> String:
	if phase != "blank":
		return "-"
	if has_sword():
		return Loc.t("block.has_sword")
	if preforge < 0 or preforge > max_preforge():
		return Loc.t("block.preforge_range")
	var sc := blank_scrap_cost(preforge, use_guard)
	if sc > scrap:
		return Loc.t("block.no_scrap")
	if scrap_to_sell_for(blank_gold_cost(), sc) < 0:
		return Loc.t("block.no_gold")
	return ""


func can_start_sword(preforge: int = 0, use_guard: bool = false) -> bool:
	return blank_block_reason(preforge, use_guard) == ""


## 최대로 올릴 수 있는 시작 단계(고철 기준)
func max_affordable_preforge(use_guard: bool) -> int:
	var best := 0
	for p in range(max_preforge() + 1):
		if can_start_sword(p, use_guard):
			best = p
	return best


func start_level_for(preforge: int) -> int:
	return mini(preforge + first_sword_bonus, Balance.MAX_LEVEL - 1)


func start_sword(preforge: int = 0, use_guard: bool = false) -> Dictionary:
	if not can_start_sword(preforge, use_guard):
		return {"ok": false, "reason": blank_block_reason(preforge, use_guard)}
	var sc := blank_scrap_cost(preforge, use_guard)
	scrap -= sc
	order_stats["scrap_used"] += sc
	var sold := _pay(blank_gold_cost())
	var bonus_lv := first_sword_bonus
	sword_id = order_sword_id()
	level = start_level_for(preforge)
	first_sword_bonus = 0
	sword_peak = level
	sword_preforge = preforge
	heat = Balance.HEAT_START
	guard = (1 if use_guard else 0) + free_guard
	var free := free_guard
	free_guard = 0
	success_streak = 0
	hold_chain = 0
	last_outcome = ""
	stats["swords"] += 1
	stats["best_level"] = maxi(stats["best_level"], level)
	phase = "forge"
	_update_bankrupt()
	return {"ok": true, "scrap_used": sc, "scrap_sold": sold, "level": level, "bonus_levels": bonus_lv, "free_guard": free}


## 파산: 더 이상 아무것도 할 수 없는 상태 (납품도, 타격도, 새 검도 불가)
func _update_bankrupt() -> void:
	if finished:
		bankrupt = false
		return
	if phase == "forge" and has_sword():
		bankrupt = not can_strike() and not can_deliver()
	elif phase == "blank":
		bankrupt = not can_start_sword(0, false)
	else:
		bankrupt = false


func grade() -> Dictionary:
	return ForgeRules.grade_for(gold)


func campaign_progress() -> Vector2i:
	## (지금 몇 번째 주문인지(1부터), 전체 주문 수)
	if mode == "endless":
		return Vector2i(order_number + 1, 0)
	var before := 0
	for c in range(chapter_index):
		before += Campaign.orders_per_chapter(c)
	return Vector2i(mini(before + slot_index + 1, Campaign.total_orders()), Campaign.total_orders())


# ─── 저장 / 이어하기 ─────────────────────────────────────────
const _SAVE_KEYS := [
	"mode", "seed_value", "phase", "gold", "scrap", "stars", "chapter_index", "slot_index", "order_number",
	"order", "offers", "shop", "event", "last_event", "last_delivery", "recent_clients", "tools", "tool_paid",
	"unlocked_tools", "sword_id", "level", "heat", "guard", "sword_peak", "sword_preforge", "success_streak",
	"hold_chain", "last_outcome", "order_stats", "order_mods", "next_bonus", "first_sword_bonus", "free_guard",
	"chapter_obj_done", "chapter_obj_total", "finished", "bankrupt", "history", "stats", "play_time",
]


func to_dict() -> Dictionary:
	var d := {"save_version": SAVE_VERSION, "game_version": Balance.VERSION,
		"rng_seed": rng.seed, "rng_state": rng.state, "run_rng_seed": run_rng.seed, "run_rng_state": run_rng.state}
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
	return true
