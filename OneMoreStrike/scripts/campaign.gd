## 캠페인 진행 데이터 생성: 의뢰 후보, 장터 진열, 이벤트. 모두 GameState.run_rng(시드 고정)를 쓴다.
class_name Campaign
extends RefCounted


static func chapter_count() -> int:
	return Balance.CHAPTERS.size()


static func orders_per_chapter(ch: int) -> int:
	return (Balance.CHAPTERS[clampi(ch, 0, chapter_count() - 1)]["slots"] as Array).size()


static func total_orders() -> int:
	var n := 0
	for c in Balance.CHAPTERS:
		n += (c["slots"] as Array).size()
	return n


## 장터·이벤트 가격 배율
static func price_mul(gs: GameState) -> float:
	if gs.mode == "endless":
		return Balance.ENDLESS_PRICE_MUL
	return float(Balance.CHAPTERS[clampi(gs.chapter_index, 0, chapter_count() - 1)]["price_mul"])


static func event_scale(gs: GameState) -> int:
	if gs.mode == "endless":
		return 2
	return int(Balance.CHAPTERS[clampi(gs.chapter_index, 0, chapter_count() - 1)]["event_scale"])


static func tool_price(gs: GameState, tool_id: String) -> int:
	return int(round(float(Balance.TOOLS[tool_id]["price"]) * price_mul(gs) / 10.0)) * 10


# ─── 의뢰 후보 ───────────────────────────────────────────────
static func make_offers(gs: GameState) -> Array:
	if gs.mode == "endless":
		return _endless_offers(gs)
	var ch: Dictionary = Balance.CHAPTERS[gs.chapter_index]
	var slot: Dictionary = ch["slots"][gs.slot_index]
	if slot.has("fixed"):
		return [_fixed_order(gs, String(slot["fixed"]))]
	var lv: Array = slot["levels"]
	var swords: Array = slot["swords"]
	var clients := _pick_clients(gs, ch["clients"], 2)
	# 안정 의뢰: 낮은 단계, 싼 검이 나오기 쉽다 / 고수익 의뢰: 높은 단계
	var safe_sword: String = swords[gs.run_rng.randi_range(0, maxi(0, swords.size() - 2))]
	var bold_pool := swords.duplicate()
	if bold_pool.size() > 1:
		bold_pool.erase(safe_sword)
	var bold_sword: String = bold_pool[gs.run_rng.randi_range(0, bold_pool.size() - 1)]
	var safe_lv := int(lv[0])
	var bold_lv := maxi(int(lv[1]), safe_lv + 1)
	var a := _make_order(gs, clients[0], safe_sword, safe_lv, false, 1, [])
	var b := _make_order(gs, clients[1], bold_sword, bold_lv, false, 1, [a["objectives"][0]["type"]])
	return [a, b]


static func _fixed_order(gs: GameState, key: String) -> Dictionary:
	var f: Dictionary = Balance.FIXED_ORDERS[key]
	var o := {
		"id": "%s_%d" % [key, gs.order_number],
		"client": f["client"], "sword": f["sword"], "min_level": f["min_level"],
		"reward": f.get("reward", ForgeRules.base_reward(f["sword"], f["min_level"], f.get("boss", false))),
		"objectives": (f["objectives"] as Array).duplicate(true),
		"boss": f.get("boss", false), "final": f.get("final", false), "tutorial": f.get("tutorial", false),
		"chapter": gs.chapter_index,
	}
	return o


static func _endless_offers(gs: GameState) -> Array:
	var n := gs.order_number
	var base := mini(Balance.ENDLESS_BASE_LEVEL + n / Balance.ENDLESS_LEVEL_EVERY, Balance.ENDLESS_MAX_LEVEL)
	var boss := (n + 1) % Balance.ENDLESS_BOSS_EVERY == 0
	var clients := _pick_clients(gs, Balance.ENDLESS_CLIENTS, 2)
	if boss:
		var s: String = Balance.SWORD_IDS[gs.run_rng.randi_range(0, Balance.SWORD_IDS.size() - 1)]
		return [_make_order(gs, clients[0], s, mini(base + 1, Balance.ENDLESS_MAX_LEVEL), true, 2, [])]
	var s1: String = Balance.SWORD_IDS[gs.run_rng.randi_range(0, 1)]
	var s2: String = Balance.SWORD_IDS[gs.run_rng.randi_range(1, 2)]
	var a := _make_order(gs, clients[0], s1, base, false, 1, [])
	var b := _make_order(gs, clients[1], s2, mini(base + 1, Balance.ENDLESS_MAX_LEVEL), false, 1, [a["objectives"][0]["type"]])
	return [a, b]


static func _make_order(gs: GameState, client: String, sword: String, level: int, boss: bool,
		obj_count: int, exclude: Array) -> Dictionary:
	return {
		"id": "o%d_%s" % [gs.order_number, client],
		"client": client, "sword": sword, "min_level": level,
		"reward": ForgeRules.base_reward(sword, level, boss),
		"objectives": pick_objectives(gs, sword, level, obj_count, exclude),
		"boss": boss, "final": false, "tutorial": false, "chapter": gs.chapter_index,
	}


static func pick_objectives(gs: GameState, sword: String, level: int, count: int, exclude: Array) -> Array:
	var pool: Array = []
	for t in Balance.OBJECTIVE_TYPES:
		var r: Dictionary = Balance.OBJECTIVE_TYPES[t]
		if level >= int(r["min"]) and level <= int(r["max"]) and not (t in exclude):
			pool.append(t)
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


static func _pick_clients(gs: GameState, pool_in: Array, count: int) -> Array:
	var pool: Array = []
	for c in pool_in:
		if not (c in gs.recent_clients):
			pool.append(c)
	if pool.size() < count:
		pool = pool_in.duplicate()
	var out: Array = []
	for i in range(count):
		var c: String = pool[gs.run_rng.randi_range(0, pool.size() - 1)]
		pool.erase(c)
		out.append(c)
	return out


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
	if available_tools(gs).is_empty() or gs.tools.size() >= Balance.MAX_TOOLS:
		pool.erase("old_chest")
	var id: String = pool[gs.run_rng.randi_range(0, pool.size() - 1)]
	var e: Dictionary = Balance.EVENTS[id]
	var sc := event_scale(gs)
	var ev := {"id": id}
	match id:
		"wandering_smith":
			ev["cost"] = e["cost"][sc]
			ev["levels"] = e["levels"]
		"meteor":
			ev["scrap"] = e["scrap"]
			ev["gold"] = e["gold"][sc]
		"festival":
			ev["reward_mul"] = e["reward_mul"]
			ev["gold"] = e["gold"][sc]
		"apprentice":
			ev["cost"] = e["cost"][sc]
			ev["strike_mul"] = e["strike_mul"]
		"old_chest":
			var pool2 := available_tools(gs)
			ev["tool"] = pool2[gs.run_rng.randi_range(0, pool2.size() - 1)]
			ev["scrap"] = e["scrap"]
	return ev
