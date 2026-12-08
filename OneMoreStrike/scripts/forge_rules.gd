## 강화 규칙(순수 함수 모음). 노드에 의존하지 않아 테스트에서 그대로 호출한다.
##
## 확률은 0.1% 단위 정수(PRECISION=1000)로 다룬다. 화면의 "12.5%"와 판정에 쓰는
## 정수 구간(0~999 중 125칸)이 정확히 같은 값이 되도록 하기 위함이다.
##
## mods(보정값)는 유물·영구 강화·장소 혜택·피버·이벤트에서 GameState.mods()가 만든다. 비어 있으면 보정 없음.
##   break_mul, power_break_mul, great_add(대성공 %p), great_mul(대성공 배율), great_gain, success_gain,
##   reward_mul, combo_mul, strike_cost_mul
class_name ForgeRules
extends RefCounted

const PRECISION := 1000


## 보정 전 확률(% 단위 실수)을 계산한다. power = 강타
static func get_odds_percent(sword_id: String, level: int, mods: Dictionary = {}, power: bool = false) -> Dictionary:
	var lv := clampi(level, 0, Balance.BASE_ODDS.size() - 1)
	var row: Array = Balance.BASE_ODDS[lv]
	var p := {
		"great": float(row[0]), "success": float(row[1]),
		"hold": float(row[2]), "break": float(row[3]),
	}
	if not Balance.SWORDS.has(sword_id):
		push_error("unknown sword: %s" % sword_id)
		sword_id = Balance.SWORD_IDS[0]
	var sw: Dictionary = Balance.SWORDS[sword_id]
	# 검 종류·유물·강타의 파괴 배율. 늘어난 만큼은 유지→성공→대성공 순으로 가져오고, 줄어든 만큼은 유지로 간다.
	var mul := float(sw["break_mul"]) * float(mods.get("break_mul", 1.0))
	if power:
		mul *= float(mods.get("power_break_mul", Balance.POWER_BREAK_MUL))
	_set_break(p, p["break"] * mul, power)
	# 대성공 보정(영구 강화·장소·피버): 늘어난 만큼은 유지→성공 순으로 가져온다
	var g_target: float = (float(p["great"]) + float(mods.get("great_add", 0.0))) * float(mods.get("great_mul", 1.0))
	if g_target > p["great"]:
		p["great"] += _take(p, g_target - p["great"], ["hold", "success"])
	return p


## 새 검 재료값 (주문 요구 단계가 높을수록 비싸다, 5금 단위)
static func blank_cost(sword_id: String, order_level: int) -> int:
	var base := float(Balance.SWORDS[sword_id]["blank_cost"])
	var k := pow(Balance.BLANK_GROWTH, maxi(0, order_level - Balance.BLANK_FREE_LEVEL))
	return maxi(int(base), int(round(base * k / 5.0)) * 5)


## 다음 타격의 확률(0.1% 단위 정수, 합계 항상 1000). 화면 표시와 판정이 모두 이 값을 쓴다.
static func get_odds(sword_id: String, level: int, mods: Dictionary = {}, power: bool = false) -> Dictionary:
	return to_permille(get_odds_percent(sword_id, level, mods, power))


static func _set_break(p: Dictionary, target: float, proportional: bool = false) -> void:
	target = clampf(target, 0.0, Balance.BREAK_CAP)
	var delta: float = target - p["break"]
	if delta > 0.0 and proportional:
		p["break"] += _take_even(p, delta, ["great", "success", "hold"])
	elif delta > 0.0:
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


## 여러 결과에서 지금 크기에 비례해 고르게 가져온다
static func _take_even(p: Dictionary, amount: float, keys: Array) -> float:
	var total := 0.0
	for k in keys:
		total += float(p[k])
	if total <= 0.0:
		return 0.0
	var t := minf(amount, total)
	var keep := (total - t) / total
	for k in keys:
		p[k] = float(p[k]) * keep
	return t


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


## 성공·대성공으로 오르는 단계 (유물·강타 반영)
static func level_gain(outcome: String, mods: Dictionary = {}, power: bool = false) -> int:
	var g := 0
	match outcome:
		"great":
			g = int(mods.get("great_gain", Balance.OUTCOME_LEVEL_GAIN["great"]))
		"success":
			g = int(mods.get("success_gain", Balance.OUTCOME_LEVEL_GAIN["success"]))
	if power:
		g *= Balance.POWER_GAIN_MUL
	return g


static func level_after(level: int, outcome: String, mods: Dictionary = {}, power: bool = false) -> int:
	return mini(Balance.MAX_LEVEL, level + level_gain(outcome, mods, power))


static func strike_cost(sword_id: String, level: int, mods: Dictionary = {}, power: bool = false) -> int:
	var sw: Dictionary = Balance.SWORDS[sword_id]
	var base := float(int(sw["strike_base"]) + level * int(sw["strike_step"]))
	var mul := float(mods.get("strike_cost_mul", 1.0))
	if power:
		mul *= Balance.POWER_COST_MUL
	if is_equal_approx(mul, 1.0):
		return int(base)
	return maxi(1, int(round(base * mul)))


## 판정 전 망치질 횟수: 위험할수록 한 번 더 두드리며 뜸을 들인다
static func suspense_taps(odds: Dictionary, power: bool = false) -> int:
	var b := int(odds.get("break", 0))
	var n := Balance.TAPS_BASE
	if b >= Balance.TAPS_RISKY_BREAK:
		n += 1
	if b >= Balance.TAPS_DANGER_BREAK:
		n += 1
	if power:
		n += 1
	return n


## 주문의 요구 단계 기본 보상 (의뢰 생성용)
static func base_reward(sword_id: String, min_level: int, boss: bool = false) -> int:
	var r := float(Balance.SWORDS[sword_id]["reward_base"]) * pow(Balance.REWARD_GROWTH, min_level)
	if boss:
		r *= Balance.BOSS_REWARD_MUL
	return maxi(10, int(round(r / 10.0)) * 10)


## 콤보 보너스 배율: 1 + min(콤보, 최대) × 10% (연쇄 불꽃이면 ×2)
static func combo_mul(combo: int, mods: Dictionary = {}) -> float:
	var c := mini(maxi(combo, 0), Balance.COMBO_MAX)
	return 1.0 + c * Balance.COMBO_STEP * float(mods.get("combo_mul", 1.0))


## 납품 보상: 기본 보상 × (1+초과 보너스)^(초과 단계) × reward_mul × 콤보
static func reward_for(order: Dictionary, level: int, mods: Dictionary = {}, combo: int = 0) -> int:
	var need: int = order["min_level"]
	if level < need:
		return 0
	var r := float(order["reward"]) * pow(1.0 + Balance.OVER_LEVEL_BONUS, level - need)
	return int(round(r * float(mods.get("reward_mul", 1.0)) * combo_mul(combo, mods)))


static func objective_bonus(order: Dictionary, _mods: Dictionary = {}) -> int:
	return int(round(float(order["reward"]) * Balance.OBJECTIVE_BONUS))


## 파괴 없이(유지로 친다) +0에서 목표 단계까지 가는 기대 타격 수. 일반 타격·무보정 기준.
static func expected_strikes(sword_id: String, target: int) -> float:
	var e := {}
	for l in range(target + 2, -1, -1):
		if l >= target:
			e[l] = 0.0
			continue
		var o := get_odds(sword_id, l)
		var pg: float = o["great"] / 1000.0
		var ps: float = o["success"] / 1000.0
		e[l] = (1.0 + pg * e[l + 2] + ps * e[l + 1]) / maxf(0.01, pg + ps)
	return e[0]


static func format_permille(v: int) -> String:
	return "%d.%d%%" % [v / 10, v % 10]


## 소수점 없는 짧은 % (화면을 간결하게): 12.5% → "13%", 0.4% → "<1%", 0 → "0%"
static func format_short(v: int) -> String:
	if v <= 0:
		return "0%"
	if v < 10:
		return "<1%"
	return "%d%%" % int(round(v / 10.0))
