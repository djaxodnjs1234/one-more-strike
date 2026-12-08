## 진행 데이터 생성: 대장간(장소) 정보, 의뢰 후보, 장터 진열, 이벤트. 모두 GameState.run_rng(시드 고정)를 쓴다.
## 장(章)은 없다. 주문은 끝없이 이어지고, 납품할수록 요구 단계가 올라간다.
class_name Campaign
extends RefCounted


# ─── 대장간 ──────────────────────────────────────────────────
static func location_count() -> int:
	return Balance.LOCATIONS.size()


static func location(i: int) -> Dictionary:
	return Balance.LOCATIONS[clampi(i, 0, location_count() - 1)]


static func location_ready(i: int) -> bool:
	return i >= 0 and i < location_count() and bool(Balance.LOCATIONS[i].get("ready", false))


## 이 장소에서 다음 장소로 옮길 수 있는가 (다음 장소가 만들어져 있어야 한다)
static func next_ready(i: int) -> bool:
	return location_ready(i + 1)


static func loc_of(gs: GameState) -> Dictionary:
	return location(int(gs.meta.get("location", 0)))


## 장터·이벤트 가격 배율
static func price_mul(gs: GameState) -> float:
	return float(loc_of(gs)["price_mul"])


static func event_scale(gs: GameState) -> int:
	return int(loc_of(gs)["event_scale"])


static func tool_price(gs: GameState, tool_id: String) -> int:
	return int(round(float(Balance.TOOLS[tool_id]["price"]) * price_mul(gs) / 10.0)) * 10




# ─── 의뢰 후보 ───────────────────────────────────────────────
## 지금 주문 번호의 요구 단계 (안정 의뢰 기준)
static func order_level(gs: GameState) -> int:
	var loc := loc_of(gs)
	var lv := int(loc["base_level"]) + gs.order_number / int(loc["level_every"])
	return mini(lv, Balance.ORDER_MAX_LEVEL)


static func is_boss_turn(gs: GameState) -> bool:
	return (gs.order_number + 1) % Balance.BOSS_EVERY == 0


static func make_offers(gs: GameState) -> Array:
	var swords: Array = loc_of(gs)["swords"]
	var lv := order_level(gs)
	# 안정 의뢰: 싼 검이 나오기 쉽다 / 고수익 의뢰: 남은 검 중에서
	var safe_sword: String = swords[gs.run_rng.randi_range(0, maxi(0, swords.size() - 2))]
	var bold_pool := swords.duplicate()
	if bold_pool.size() > 1:
		bold_pool.erase(safe_sword)
	var bold_sword: String = bold_pool[gs.run_rng.randi_range(0, bold_pool.size() - 1)]
	var a := _make_order(gs, 0, safe_sword, lv, false, 1, [])
	var b: Dictionary
	if is_boss_turn(gs):
		b = _make_order(gs, 1, bold_sword, mini(lv + 2, Balance.ORDER_MAX_LEVEL), true, 2, [])
	else:
		b = _make_order(gs, 1, bold_sword, mini(lv + 1, Balance.ORDER_MAX_LEVEL), false, 1, [a["objectives"][0]["type"]])
	return [a, b]


static func _make_order(gs: GameState, idx: int, sword: String, level: int, boss: bool,
		obj_count: int, exclude: Array) -> Dictionary:
	return {
		"id": "o%d_%d" % [gs.order_number, idx],
		"sword": sword, "min_level": level,
		"reward": ForgeRules.base_reward(sword, level, boss),
		"objectives": pick_objectives(gs, sword, level, obj_count, exclude),
		"boss": boss,
	}


static func pick_objectives(gs: GameState, sword: String, level: int, count: int, exclude: Array) -> Array:
	var pool: Array = []
	for t in Balance.OBJECTIVE_TYPES:
		var r: Dictionary = Balance.OBJECTIVE_TYPES[t]
		if level >= int(r["min"]) and level <= int(r["max"]) and not (t in exclude):
			pool.append(t)
	if pool.is_empty() and not exclude.is_empty():
		return pick_objectives(gs, sword, level, count, [])     # 고를 게 없으면 겹쳐도 된다
	var out: Array = []
	for i in range(count):
		if pool.is_empty():
			break
		var t: String = pool[gs.run_rng.randi_range(0, pool.size() - 1)]
		pool.erase(t)
		out.append(_objective(t, sword, level))
	return out


static func _objective(t: String, sword: String, level: int) -> Dictionary:
	match t:
		"greats":
			return {"type": t, "n": 1 if level <= 11 else 2}
		"strikes_max":
			var e := ForgeRules.expected_strikes(sword, level)
			return {"type": t, "n": int(ceil(e * Balance.STRIKES_MAX_SLACK)) + Balance.STRIKES_MAX_EXTRA}
		"over":
			return {"type": t, "n": 1}
		"streak":
			return {"type": t, "n": 3 if level <= 8 else 4}
	return {"type": t}


# ─── 장터 ────────────────────────────────────────────────────
static func available_tools(gs: GameState) -> Array:
	var out: Array = []
	for id in Balance.TOOL_IDS:
		if id in gs.tools:
			continue
		var unlock: String = Balance.TOOLS[id]["unlock"]
		if unlock == "" or id in gs.unlocked_tools:
			out.append(id)
	return out


static func shop_stock(gs: GameState) -> Array:
	var pool := available_tools(gs)
	var out: Array = []
	for i in range(Balance.SHOP_TOOL_COUNT):
		if pool.is_empty():
			break
		var id: String = pool[gs.run_rng.randi_range(0, pool.size() - 1)]
		pool.erase(id)
		out.append(id)
	return out


# ─── 이벤트 ──────────────────────────────────────────────────
static func pick_event(gs: GameState) -> Dictionary:
	var pool: Array = Balance.EVENT_IDS.duplicate()
	pool.erase(gs.last_event)
	if available_tools(gs).is_empty() or gs.tools.size() >= gs.max_tools():
		pool.erase("mystery_chest")
	var id: String = pool[gs.run_rng.randi_range(0, pool.size() - 1)]
	var e: Dictionary = Balance.EVENTS[id]
	var sc := event_scale(gs)
	var ev := {"id": id}
	match id:
		"dice":
			ev["bet"] = e["bet"][sc]
		"fate_coin":
			ev["gold"] = e["gold"][sc]
		"mystery_chest":
			ev["cost"] = e["cost"][sc]
		"wandering_smith":
			ev["cost"] = e["cost"][sc]
			ev["levels"] = e["levels"]
	return ev


## 유물 효과 한 줄 (숫자는 Balance에서 계산)
static func tool_short(id: String) -> String:
	var t: Dictionary = Balance.TOOLS[id]
	var a := {}
	match id:
		"heavy_anvil": a = {"v": _pct(1.0 - float(t["break_mul"]))}
		"merchant_scale": a = {"v": _pct(float(t["reward_mul"]) - 1.0)}
		"twin_anvil": a = {"v": int(t["great_gain"])}
		"glass_hammer": a = {"v": int(t["success_gain"]), "m": _xn(t["break_mul"])}
		"phoenix_feather": a = {"v": _pct(t["revive_chance"]), "d": int(t["revive_drop"])}
		"war_drum": a = {"n": int(t["streak_shield"])}
		"lucky_horseshoe": a = {"v": _pct(t["hold_to_success"])}
		"midas_touch": a = {"v": _pct(t["great_gold"])}
		"gambler_coin": a = {"w": _xn(t["coin_win"]), "l": _xn(t["coin_lose"])}
		"first_blow": a = {"n": int(t["first_safe"])}
		"chain_flame": a = {"m": _xn(t["combo_mul"])}
		"amplifier_rune": a = {"a": _xn(Balance.POWER_BREAK_MUL), "b": _xn(t["power_break_mul"])}
		"ward_charm": a = {"n": int(t["free_guard"])}
		"cursed_scabbard": a = {"v": _pct(float(t["reward_mul"]) - 1.0), "b": _pct(float(t["break_mul"]) - 1.0)}
		"lottery_ticket": a = {"v": _pct(t["lottery_chance"]), "m": _xn(t["lottery_mul"])}
		"insurance": a = {"v": _pct(t["refund"])}
	return Loc.t("tool.%s.short" % id, a)


static func _pct(v: float) -> int:
	return int(round(v * 100.0))


static func _xn(v: float) -> String:
	if is_equal_approx(v, round(v)):
		return str(int(round(v)))
	return String.num(v, 2)
