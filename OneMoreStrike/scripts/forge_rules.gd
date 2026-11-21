## 강화 규칙(순수 함수 모음). 노드에 의존하지 않아 테스트에서 그대로 호출한다.
##
## 확률은 0.1% 단위 정수(PRECISION=1000)로 다룬다. 화면의 "12.5%"와 판정에 쓰는
## 정수 구간(0~999 중 125칸)이 정확히 같은 값이 되도록 하기 위함이다.
##
## mods(보정값)는 장착한 도구·연속 기록에서 GameState.mods()가 만든다. 비어 있으면 보정 없음.
##   break_mul, great_add, warm_success_add, hot_great_scale, cold_scale, success_add,
##   strike_cost_mul, heat_gain_add, quench_add, scrap_mul, reward_mul, melt_discount, preforge_add
class_name ForgeRules
extends RefCounted

const PRECISION := 1000


static func heat_zone(heat: int) -> String:
	if heat < Balance.HEAT_COLD_BELOW:
		return "cold"
	if heat >= Balance.HEAT_HOT_FROM:
		return "hot"
	return "warm"


static func heat_zone_name(zone: String) -> String:
	return Loc.t("zone." + zone)


## 과열 구간 안에서의 진행도 0.0(열 65) ~ 1.0(열 100)
static func hot_t(heat: int) -> float:
	var span := float(Balance.HEAT_MAX - Balance.HEAT_HOT_FROM)
	return clampf(float(heat - Balance.HEAT_HOT_FROM) / span, 0.0, 1.0)


static func hot_great_bonus(heat: int, mods: Dictionary = {}) -> float:
	return lerpf(Balance.HOT_GREAT_BONUS[0], Balance.HOT_GREAT_BONUS[1], hot_t(heat)) \
		* float(mods.get("hot_great_scale", 1.0))


static func hot_break_mul(heat: int) -> float:
	return lerpf(Balance.HOT_BREAK_MUL[0], Balance.HOT_BREAK_MUL[1], hot_t(heat))


## 보정 전 확률(% 단위 실수)을 계산한다.
static func get_odds_percent(sword_id: String, level: int, heat: int, mods: Dictionary = {}) -> Dictionary:
	var lv := clampi(level, 0, Balance.BASE_ODDS.size() - 1)
	var ht := clampi(heat, 0, Balance.HEAT_MAX)
	var row: Array = Balance.BASE_ODDS[lv]
	var p := {
		"great": float(row[0]), "success": float(row[1]),
		"hold": float(row[2]), "break": float(row[3]),
	}
	if not Balance.SWORDS.has(sword_id):
		push_error("unknown sword: %s" % sword_id)
		sword_id = Balance.SWORD_IDS[0]
	var sw: Dictionary = Balance.SWORDS[sword_id]
	# 1) 검 종류·도구의 파괴 배율. 늘어난 만큼은 유지→성공→대성공 순으로 가져오고, 줄어든 만큼은 유지로 간다.
	_set_break(p, p["break"] * float(sw["break_mul"]) * float(mods.get("break_mul", 1.0)))
	# 2) 열 보정
	var success_add := float(mods.get("success_add", 0.0))
	match heat_zone(ht):
		"cold":
			var scale := float(mods.get("cold_scale", 1.0))
			var s_move: float = p["success"] * Balance.COLD_SUCCESS_TO_HOLD * scale
			var g_move: float = p["great"] * (1.0 - Balance.COLD_GREAT_KEEP) * scale
			p["success"] -= s_move
			p["great"] -= g_move
			p["hold"] += s_move + g_move
		"warm":
			success_add += float(mods.get("warm_success_add", 0.0))
		"hot":
			var bonus := _take(p, hot_great_bonus(ht, mods), ["success", "hold"])
			p["great"] += bonus
			_set_break(p, p["break"] * hot_break_mul(ht))
	# 3) 도구: 대성공 +%p (성공→유지에서), 성공 +%p (유지에서)
	var great_add := float(mods.get("great_add", 0.0))
	if great_add > 0.0:
		p["great"] += _take(p, great_add, ["success", "hold"])
	if success_add > 0.0:
		p["success"] += _take(p, success_add, ["hold"])
	return p


## 다음 타격의 확률(0.1% 단위 정수, 합계 항상 1000). 화면 표시와 판정이 모두 이 값을 쓴다.
static func get_odds(sword_id: String, level: int, heat: int, mods: Dictionary = {}) -> Dictionary:
	return to_permille(get_odds_percent(sword_id, level, heat, mods))


static func _set_break(p: Dictionary, target: float) -> void:
	target = clampf(target, 0.0, Balance.BREAK_CAP)
	var delta: float = target - p["break"]
	if delta > 0.0:
		p["break"] += _take(p, delta, ["hold", "success", "great"])
	elif delta < 0.0:
		p["break"] += delta
		p["hold"] -= delta


static func _take(p: Dictionary, amount: float, keys: Array) -> float:
	var remaining := amount
	for k in keys:
		var t := minf(p[k], remaining)
		p[k] -= t
		remaining -= t
		if remaining <= 0.0:
			break
	return amount - remaining


## % 실수 → 0.1% 정수. 최대 잉여 방식으로 합계를 정확히 1000에 맞춘다.
## 원래 0%였던 결과에는 절대 잉여를 배분하지 않는다(파괴 0%는 진짜 0).
static func to_permille(p: Dictionary) -> Dictionary:
	var total := 0.0
	for k in Balance.OUTCOMES:
		total += maxf(float(p[k]), 0.0)
	var raw := {}
	var out := {}
	var sum := 0
	for k in Balance.OUTCOMES:
		raw[k] = maxf(float(p[k]), 0.0) / total * PRECISION
		out[k] = int(floor(raw[k] + 1e-7))
		sum += out[k]
	var keys: Array = []
	for k in Balance.OUTCOMES:
		if raw[k] > 0.0:
			keys.append(k)
	keys.sort_custom(func(a, b):
		var fa: float = raw[a] - out[a]
		var fb: float = raw[b] - out[b]
		if absf(fa - fb) < 1e-9:
			return Balance.OUTCOMES.find(a) < Balance.OUTCOMES.find(b)
		return fa > fb)
	var rem := PRECISION - sum
	var i := 0
	while rem > 0 and keys.size() > 0:
		out[keys[i % keys.size()]] += 1
		rem -= 1
		i += 1
	while rem < 0:  # 부동소수 오차로 넘친 경우 가장 큰 값에서 뺀다
		var big: String = Balance.OUTCOMES[0]
		for k in Balance.OUTCOMES:
			if out[k] > out[big]:
				big = k
		out[big] -= 1
		rem += 1
	return out


## 0 ≤ roll < 1000 인 정수 난수를 결과로 바꾼다. 구간: [대성공][성공][유지][파괴]
static func pick_outcome(odds: Dictionary, roll: int) -> String:
	var acc := 0
	for k in Balance.OUTCOMES:
		acc += int(odds[k])
		if roll < acc:
			return k
	# 합계가 1000이면 도달하지 않는다. 안전장치로 확률이 있는 마지막 결과를 돌려준다.
	for j in range(Balance.OUTCOMES.size() - 1, -1, -1):
		if int(odds[Balance.OUTCOMES[j]]) > 0:
			return Balance.OUTCOMES[j]
	return "hold"


## 결과 구간의 시작 위치(바늘 표시용)
static func outcome_range(odds: Dictionary, outcome: String) -> Vector2i:
	var acc := 0
	for k in Balance.OUTCOMES:
		if k == outcome:
			return Vector2i(acc, acc + int(odds[k]))
		acc += int(odds[k])
	return Vector2i(0, 0)


static func strike_cost(sword_id: String, level: int, mods: Dictionary = {}) -> int:
	var sw: Dictionary = Balance.SWORDS[sword_id]
	var base := int(sw["strike_base"]) + level * int(sw["strike_step"])
	var mul := float(mods.get("strike_cost_mul", 1.0))
	if is_equal_approx(mul, 1.0):
		return base
	return maxi(1, int(round(base * mul)))


static func heat_gain(sword_id: String, mods: Dictionary = {}) -> int:
	return maxi(1, int(Balance.SWORDS[sword_id]["heat_gain"]) + int(mods.get("heat_gain_add", 0)))


static func heat_after_strike(sword_id: String, heat: int, mods: Dictionary = {}) -> int:
	return mini(Balance.HEAT_MAX, heat + heat_gain(sword_id, mods))


static func quench_drop(mods: Dictionary = {}) -> int:
	return Balance.QUENCH_DROP + int(mods.get("quench_add", 0))


static func heat_after_quench(heat: int, mods: Dictionary = {}) -> int:
	return maxi(0, heat - quench_drop(mods))


static func level_after(level: int, outcome: String) -> int:
	return mini(Balance.MAX_LEVEL, level + int(Balance.OUTCOME_LEVEL_GAIN[outcome]))


static func scrap_from_break(sword_id: String, level: int, mods: Dictionary = {}) -> int:
	var sw: Dictionary = Balance.SWORDS[sword_id]
	var base := int(sw["scrap_base"]) + int(floor(level * float(sw["scrap_per_level"])))
	return int(floor(base * float(mods.get("scrap_mul", 1.0))))


## 주문의 요구 단계 기본 보상 (의뢰 생성용)
static func base_reward(sword_id: String, min_level: int, boss: bool = false) -> int:
	var r := float(Balance.SWORDS[sword_id]["reward_base"]) * pow(Balance.REWARD_GROWTH, min_level)
	if boss:
		r *= Balance.BOSS_REWARD_MUL
	return maxi(10, int(round(r / 10.0)) * 10)


## 납품 보상: 기본 보상 × (1+초과 보너스)^(초과 단계) × reward_mul
static func reward_for(order: Dictionary, level: int, mods: Dictionary = {}) -> int:
	var need: int = order["min_level"]
	if level < need:
		return 0
	var r := float(order["reward"]) * pow(1.0 + Balance.OVER_LEVEL_BONUS, level - need)
	return int(round(r * float(mods.get("reward_mul", 1.0))))


static func objective_bonus(order: Dictionary, mods: Dictionary = {}) -> int:
	return int(round(float(order["reward"]) * Balance.OBJECTIVE_BONUS * float(mods.get("objective_mul", 1.0))))


static func melt_cost(sword_id: String, mods: Dictionary = {}) -> int:
	return maxi(1, int(Balance.SWORDS[sword_id]["melt_cost"]) - int(mods.get("melt_discount", 0)))


static func max_preforge(mods: Dictionary = {}) -> int:
	return Balance.MAX_PREFORGE + int(mods.get("preforge_add", 0))


static func preforge_scrap_cost(sword_id: String, levels: int, mods: Dictionary = {}) -> int:
	return levels * melt_cost(sword_id, mods)


## 파괴 없이(유지로 친다) +0에서 목표 단계까지 가는 기대 타격 수. 적온·무보정 기준.
static func expected_strikes(sword_id: String, target: int) -> float:
	var e := {}
	for l in range(target + 2, -1, -1):
		if l >= target:
			e[l] = 0.0
			continue
		var o := get_odds(sword_id, l, 45)
		var pg: float = o["great"] / 1000.0
		var ps: float = o["success"] / 1000.0
		e[l] = (1.0 + pg * e[l + 2] + ps * e[l + 1]) / maxf(0.01, pg + ps)
	return e[0]


static func grade_for(gold: int) -> Dictionary:
	for g in Balance.GRADES:
		if gold >= int(g["min_gold"]):
			return g
	return Balance.GRADES.back()


static func format_permille(v: int) -> String:
	return "%d.%d%%" % [v / 10, v % 10]
