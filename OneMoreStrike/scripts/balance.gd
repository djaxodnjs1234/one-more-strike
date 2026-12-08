## 한 번 더 망치질 — 모든 게임 수치를 모아 둔 파일.
##
## 강화 확률, 검 종류, 강타·콤보·피버, 주문, 대장간 7곳, 환생·영구 강화, 보너스 목표, 유물, 장터, 이벤트, 도전과제의 수치는 전부 여기서만 바꾼다.
## 화면에 보이는 글자(이름·설명)는 scripts/loc.gd에 있다.
class_name Balance
extends RefCounted

const VERSION := "1.4.0"

# ─── 기본 경제 ────────────────────────────────────────────────
const START_GOLD := 200
const MAX_LEVEL := 20                 # +20이 최고 단계 (더 이상 타격 불가)

# ─── 결과 종류 (판정 순서이기도 하다: 난수가 이 순서대로 구간에 떨어진다) ───
const OUTCOMES := ["great", "success", "hold", "break"]
const OUTCOME_LEVEL_GAIN := {"great": 2, "success": 1, "hold": 0, "break": 0}

# ─── 단계별 기본 확률(%) : [대성공, 성공, 유지, 파괴] ─────────────────
# 행 번호 = 타격 직전의 현재 단계. +0~+3은 파괴 0%.
const BASE_ODDS := [
	[10, 80, 10, 0],  # +0
	[10, 75, 15, 0],  # +1
	[9, 70, 21, 0],   # +2
	[8, 65, 27, 0],   # +3
	[7, 58, 33, 2],   # +4
	[7, 52, 38, 3],   # +5
	[6, 48, 41, 5],   # +6
	[6, 44, 43, 7],   # +7
	[5, 40, 46, 9],   # +8
	[5, 36, 48, 11],  # +9
	[4, 33, 50, 13],  # +10
	[4, 30, 50, 16],  # +11
	[4, 28, 49, 19],  # +12
	[3, 26, 48, 23],  # +13
	[3, 24, 45, 28],  # +14
	[3, 22, 42, 33],  # +15
	[2, 21, 39, 38],  # +16
	[2, 19, 36, 43],  # +17
	[2, 17, 32, 49],  # +18
	[2, 15, 28, 55],  # +19
]
const BREAK_CAP := 85.0               # 어떤 보정을 받아도 파괴 확률은 85%를 넘지 않는다

# ─── 강타 (도박 타격) ──────────────────────────────────────────
# 성공·대성공으로 오르는 단계가 2배, 대신 파괴 확률 2배·비용 1.5배.
const POWER_GAIN_MUL := 2
const POWER_BREAK_MUL := 2.0
const POWER_COST_MUL := 1.5
# 강타로 늘어난 파괴 확률은 대성공·성공·유지에서 비율대로 고르게 가져온다 (성공 확률도 함께 줄어든다)

# ─── 콤보 (연속 성공) ─────────────────────────────────────────
# 성공·대성공마다 콤보 +1, 유지·파괴가 나오면 0. 납품 보상 = 콤보 × 10% 추가 (최대 5콤보 = +50%).
const COMBO_STEP := 0.10
const COMBO_MAX := 5

# ─── 타격 연출 (판정 전 망치질 횟수) ─────────────────────────────
# 파괴 확률이 높을수록 한 번 더 두드리며 뜸을 들인다.
const TAPS_BASE := 2
const TAPS_RISKY_BREAK := 150         # 파괴 15% 이상이면 +1번
const TAPS_DANGER_BREAK := 350        # 파괴 35% 이상이면 +1번 더
# 처음 하는 사람이 따라올 수 있게: 첫 삶에서는 망치질 연출을 아주 느리게 시작해
# INTRO_SLOW_STRIKES번 칠 때까지 점점 보통 속도(1.0)로 빨라진다. 설정의 '빠른 연출'을 켜면 생략.
const INTRO_SLOW_SPEED := 0.4         # 맨 처음 망치질 속도 (1.0 = 보통)
const INTRO_SLOW_STRIKES := 60        # 이만큼 치면 보통 속도

# ─── 검 3종 ──────────────────────────────────────────────────
const SWORD_IDS := ["iron", "rapier", "obsidian"]
const SWORDS := {
	"iron": {
		"blank_cost": 12,          # 새 검 재료값
		"strike_base": 2,          # 타격 비용 = strike_base + 현재 단계 × strike_step
		"strike_step": 1,
		"break_mul": 0.85,         # 기본 파괴 확률 배율
		"reward_base": 35.0,       # 주문 보상 = reward_base × REWARD_GROWTH^요구 단계
	},
	"rapier": {
		"blank_cost": 30,
		"strike_base": 3,
		"strike_step": 1,
		"break_mul": 1.0,
		"reward_base": 45.0,
	},
	"obsidian": {
		"blank_cost": 60,
		"strike_base": 4,
		"strike_step": 2,
		"break_mul": 1.05,
		"reward_base": 80.0,
	},
}

# ─── 새 검 재료값 ─────────────────────────────────────────────
# 높은 단계 주문일수록 좋은 재료가 든다: 재료값 = blank_cost × BLANK_GROWTH^(요구 단계 − BLANK_FREE_LEVEL)
# (부서진 검을 다시 만드는 값이 커져, 높은 단계에서 무작정 다시 두드리기가 어려워진다)
const BLANK_GROWTH := 1.2
const BLANK_FREE_LEVEL := 5

# ─── 주문 보상 ────────────────────────────────────────────────
const OVER_LEVEL_BONUS := 0.30        # 요구 단계를 넘긴 단계마다 보상 +30% (복리)
const REWARD_GROWTH := 1.20           # 요구 단계 +1마다 기본 보상 ×1.27
const BOSS_REWARD_MUL := 1.5          # 큰 의뢰는 보상 50% 더
const OBJECTIVE_BONUS := 0.30         # 보너스 목표 1개 달성 = 기본 보상의 30% 추가 + 별 1개

# ─── 주문 (장 없이 끝없이 이어진다) ───────────────────────────────
# 요구 단계 = 장소의 시작 단계 + (납품한 주문 수 ÷ level_every). 갈수록 어려워져 언젠가 버거워진다 → 환생.
# 의뢰는 늘 2개: 안정(요구 단계 그대로) / 고수익(+1단계). BOSS_EVERY번째마다 고수익 쪽이 '큰 의뢰'(+2단계, 목표 2개, 보상 ×1.5).
const BOSS_EVERY := 5
const ORDER_MAX_LEVEL := 18

# ─── 피버 타임 ───────────────────────────────────────────────
# 망치질할 때마다 게이지가 1칸(강타는 2칸) 찬다. 가득 차면 다음 FEVER_STRIKES번의 망치질이 피버.
# 피버 중에는 비용 0 · 파괴 확률 ×0.5 · 대성공 확률 ×2. 피버 중에는 게이지가 차지 않는다.
const FEVER_NEED := 20
const FEVER_STRIKES := 3
const FEVER_POWER_FILL := 2
const FEVER_BREAK_MUL := 0.75
const FEVER_GREAT_MUL := 2.0

# ─── 대장간 7곳 ──────────────────────────────────────────────
# goal · goal_count: 이 장소에서 goal 단계 검을 goal_count자루 만들면 다음 장소로 옮길 수 있다 (다음 환생 때 이동).
#   개수는 환생해도 남는다. 마지막 장소(왕성)의 목표는 '전설'.
# perks: 이 장소에 있는 동안 늘 적용되는 혜택. ember_mul: 환생 때 받는 불씨 배율.
# move_bonus: 이 장소로 처음 옮길 때 덤으로 받는 불씨. ready=false는 '준비 중'(추후 업데이트).
const LOCATIONS := [
	{
		"id": "village", "ready": true, "base_level": 3, "level_every": 1,
		"swords": ["iron", "rapier"], "price_mul": 1.0, "event_scale": 0,
		"ember_mul": 1.0, "goal": 17, "goal_count": 4, "move_bonus": 0, "perks": {},
	},
	{
		"id": "harbor", "ready": true, "base_level": 4, "level_every": 1,
		"swords": ["iron", "rapier", "obsidian"], "price_mul": 1.6, "event_scale": 1,
		"ember_mul": 2.5, "goal": 19, "goal_count": 3, "move_bonus": 15,
		"perks": {"great_add": 1.0, "reward_mul": 1.25},
	},
	{
		"id": "capital", "ready": true, "base_level": 5, "level_every": 1,
		"swords": ["rapier", "obsidian"], "price_mul": 2.4, "event_scale": 2,
		"ember_mul": 6.0, "goal": 20, "goal_count": 3, "move_bonus": 40,
		"perks": {"great_add": 1.0, "reward_mul": 1.5, "break_mul": 0.9},
	},
	{"id": "volcano", "ready": false},
	{"id": "glacier", "ready": false},
	{"id": "sky", "ready": false},
	{"id": "divine", "ready": false},
]

# ─── 환생 · 불씨 ─────────────────────────────────────────────
# 환생하면 금화·유물·주문이 처음으로 돌아가고, 이번 삶에서 번 금화만큼 불씨를 받는다.
# 불씨 = ⌊ √(번 금화 ÷ EMBER_DIV) × 장소 배율 × (1 + 불씨 수확) ⌋. 파산으로 끝나면 EMBER_BANKRUPT_MUL만큼만.
const EMBER_DIV := 180.0
const EMBER_BANKRUPT_MUL := 0.7

# ─── 영구 강화 (불씨로 산다, 환생해도 남는다) ──────────────────────
# cost: 1단계 값, growth: 단계마다 값 배율 → n단계 값 = ⌈cost × growth^(n−1)⌉
# loc: 이 장소에 도착해야 열린다 (0 = 처음부터)
const UPGRADE_IDS := [
	"steady_hand", "patron", "savings", "keen_eye", "harvest", "fever_heat",
	"power_master", "preheat", "relic_pouch", "instinct",
]
const UPGRADES := {
	"steady_hand": {"max": 10, "cost": 3, "growth": 1.5, "loc": 0, "step": 0.05},   # 파괴 확률 −5%씩 (곱)
	"patron": {"max": 10, "cost": 2, "growth": 1.45, "loc": 0, "step": 0.15},       # 납품 보상 +15%씩
	"savings": {"max": 8, "cost": 2, "growth": 1.55, "loc": 0, "step": 150},        # 시작 금화 +150씩
	"keen_eye": {"max": 6, "cost": 4, "growth": 1.6, "loc": 0, "step": 0.5},        # 대성공 확률 +0.5%p씩
	"harvest": {"max": 10, "cost": 5, "growth": 1.55, "loc": 0, "step": 0.2},       # 불씨 +20%씩
	"fever_heat": {"max": 3, "cost": 6, "growth": 2.0, "loc": 0, "step": 1},        # 피버 게이지 −1칸, 피버 +1회씩
	"power_master": {"max": 4, "cost": 20, "growth": 1.7, "loc": 1, "step": 0.15},  # 강타 파괴 ×2 → 단계마다 −0.15
	"preheat": {"max": 3, "cost": 30, "growth": 2.0, "loc": 1, "step": 1},          # 새 검이 +1씩 높게 시작
	"relic_pouch": {"max": 2, "cost": 120, "growth": 2.5, "loc": 2, "step": 1},     # 유물 칸 +1씩
	"instinct": {"max": 4, "cost": 60, "growth": 1.7, "loc": 2, "step": 0.05},      # 도박 승률 +5%p씩
}

# ─── 보너스 목표 (선택 과제: 달성하면 별 + 추가 금화) ──────────────────
# 주문마다 1개(큰 의뢰는 2개). 종류별로 나올 수 있는 요구 단계 범위가 있다.
const OBJECTIVE_TYPES := {
	"no_break": {"min": 0, "max": 20},        # 이 주문에서 검이 한 번도 부서지지 않기
	"greats": {"min": 5, "max": 20},          # 대성공 n회 이상
	"strikes_max": {"min": 5, "max": 13},     # 타격 n회 이내로 납품 (부서진 검의 타격 포함)
	"over": {"min": 5, "max": 13},            # 요구 단계보다 n 높게 납품
	"streak": {"min": 5, "max": 20},          # 연속 성공(성공·대성공) n회
	"power_great": {"min": 5, "max": 20},     # 강타로 대성공 1회
	"no_power": {"min": 5, "max": 12},        # 강타 없이 납품
}
const STRIKES_MAX_SLACK := 1.0            # 타격 n회 이내 목표: 파괴 없는 기대 타격 수 × 1.0 + 3
const STRIKES_MAX_EXTRA := 3

# ─── 유물 (장터에서 사서 장착하는 영구 효과, 최대 4개) ───────────────────
# 확률을 바꾸는 효과(break_mul)는 확률표에 그대로 반영된다.
# 나머지는 판정 뒤에 '발동'하는 효과로, 발동하면 화면에 유물 이름이 뜬다.
# unlock: 이 도전과제를 달성해야 장터에 나온다 (""이면 처음부터)
const MAX_TOOLS := 4                  # 기본 유물 칸 (영구 강화 '유물 주머니'로 늘어난다)
const TOOL_IDS := [
	"heavy_anvil", "merchant_scale", "twin_anvil", "glass_hammer", "phoenix_feather",
	"war_drum", "lucky_horseshoe", "midas_touch", "gambler_coin", "first_blow",
	"chain_flame", "amplifier_rune", "ward_charm", "cursed_scabbard", "lottery_ticket", "insurance",
]
const TOOLS := {
	"heavy_anvil": {"price": 250, "break_mul": 0.75, "unlock": ""},                 # 파괴 확률 ×0.75
	"merchant_scale": {"price": 230, "reward_mul": 1.25, "unlock": ""},             # 납품 보상 +25%
	"twin_anvil": {"price": 230, "great_gain": 3, "unlock": ""},                    # 대성공 +3단계 (보통 +2)
	"glass_hammer": {"price": 180, "success_gain": 2, "break_mul": 2.0, "unlock": ""},  # 성공 +2단계, 파괴 ×2
	"phoenix_feather": {"price": 280, "revive_chance": 0.5, "revive_drop": 2, "unlock": ""},  # 파괴 시 50%로 −2단계로 부활
	"war_drum": {"price": 210, "streak_shield": 3, "unlock": ""},                   # 3연속 성공 뒤 다음 파괴를 유지로
	"lucky_horseshoe": {"price": 180, "hold_to_success": 0.35, "unlock": ""},       # 유지가 35%로 성공으로
	"midas_touch": {"price": 170, "great_gold": 0.25, "unlock": ""},                # 대성공마다 기본 보상의 25% 금화
	"gambler_coin": {"price": 140, "coin_win": 2.0, "coin_lose": 0.5, "unlock": ""},    # 납품 보상 ×2 또는 ×0.5
	"first_blow": {"price": 160, "first_safe": 2, "unlock": ""},                    # 새 검의 처음 2타는 성공 이상
	"chain_flame": {"price": 210, "combo_mul": 2.0, "unlock": "streak10"},          # 콤보 보너스 2배
	"amplifier_rune": {"price": 230, "power_break_mul": 1.3, "unlock": "power_great"},  # 강타 파괴 ×2 → ×1.3
	"ward_charm": {"price": 300, "free_guard": 1, "unlock": "first_break"},         # 주문마다 파괴 1회 막기
	"cursed_scabbard": {"price": 170, "reward_mul": 1.8, "break_mul": 1.3, "unlock": "break_high"},  # 보상 +80%, 파괴 ×1.3
	"lottery_ticket": {"price": 110, "lottery_chance": 0.15, "lottery_mul": 5.0, "unlock": "stars10"},  # 납품 때 15%로 보상 ×5
	"insurance": {"price": 160, "refund": 0.6, "unlock": "bankrupt"},               # 검이 부서지면 쓴 금화의 60% 환급
}

# ─── 장터 (주문 사이마다 열림) ───────────────────────────────────
const SHOP_TOOL_COUNT := 3
const SHOP_REROLL_BASE := 20          # 다시 진열 비용 (× 장소 가격 배율), 할 때마다 +REROLL_STEP
const SHOP_REROLL_STEP := 15
const TOOL_SELL_RATE := 0.5           # 유물을 바꿀 때 기존 유물은 산 값의 절반으로 되판다
const SHOP_MIN_RESERVE := 40          # 장터에서 써도 남겨야 하는 금화 (다음 검 재료비)

# ─── 이벤트 (주문 사이에 가끔 생기는 선택) ─────────────────────────────
# 값 배열은 [마을, 항구, 왕성]
const EVENT_CHANCE := 0.45
const EVENT_IDS := ["dice", "fate_coin", "mystery_chest", "wandering_smith"]
const EVENTS := {
	"dice": {"bet": [50, 120, 260], "chance": 0.5},                        # 판돈을 걸면 50%로 두 배, 50%로 잃음
	"fate_coin": {"gold": [40, 90, 200], "win": 2.0, "lose": 0.5},          # 금화 받기 또는 동전: 다음 주문 보상 ×2/×0.5
	"mystery_chest": {"cost": [30, 70, 150], "chance": 0.6},                # 열면 60%로 무작위 유물, 40%로 꽝
	"wandering_smith": {"cost": [60, 150, 320], "levels": 2},              # 금화를 내면 다음 첫 검이 +2에서 시작
}

# ─── 도전과제 ─────────────────────────────────────────────────
# src: run(이번 삶 기록) / life(모든 삶 누적) / meta(환생·장소 기록). stat이 n 이상이면 달성. unlock: 해금되는 유물
# id는 추후 Steam 도전과제와 연결할 수 있도록 영문 고정값으로 둔다.
const ACHIEVEMENTS := [
	{"id": "first_delivery", "src": "run", "stat": "deliveries", "n": 1, "icon": "box"},
	{"id": "orders30", "src": "run", "stat": "deliveries", "n": 30, "icon": "box"},
	{"id": "level10", "src": "run", "stat": "best_level", "n": 10, "icon": "sword"},
	{"id": "level15", "src": "run", "stat": "best_level", "n": 15, "icon": "sword"},
	{"id": "level20", "src": "run", "stat": "best_level", "n": 20, "icon": "sword"},
	{"id": "first_fever", "src": "run", "stat": "fevers", "n": 1, "icon": "flame"},
	{"id": "fever_jackpot", "src": "run", "stat": "fever_power_great", "n": 1, "icon": "bolt"},
	{"id": "first_rebirth", "src": "meta", "stat": "rebirths", "n": 1, "icon": "phoenix"},
	{"id": "rebirth10", "src": "meta", "stat": "rebirths", "n": 10, "icon": "phoenix"},
	{"id": "reach_harbor", "src": "meta", "stat": "location", "n": 1, "icon": "anchor"},
	{"id": "reach_capital", "src": "meta", "stat": "location", "n": 2, "icon": "crown"},
	{"id": "legend", "src": "meta", "stat": "legend", "n": 1, "icon": "medal"},
	{"id": "upgrade_max", "src": "meta", "stat": "maxed_upgrades", "n": 1, "icon": "up"},
	{"id": "great_pair", "src": "run", "stat": "great_pair", "n": 1, "icon": "star"},
	{"id": "streak10", "src": "run", "stat": "max_streak", "n": 10, "icon": "flame", "unlock": "chain_flame"},
	{"id": "first_break", "src": "run", "stat": "break", "n": 1, "icon": "crack", "unlock": "ward_charm"},
	{"id": "break_high", "src": "run", "stat": "max_break_level", "n": 12, "icon": "crack", "unlock": "cursed_scabbard"},
	{"id": "power_great", "src": "run", "stat": "power_great", "n": 1, "icon": "bolt", "unlock": "amplifier_rune"},
	{"id": "jackpot", "src": "run", "stat": "max_gain", "n": 6, "icon": "star"},
	{"id": "comeback", "src": "run", "stat": "comeback", "n": 3, "icon": "phoenix"},
	{"id": "over3", "src": "run", "stat": "max_over", "n": 3, "icon": "up"},
	{"id": "over5", "src": "run", "stat": "max_over", "n": 5, "icon": "up"},
	{"id": "rich", "src": "run", "stat": "max_gold", "n": 10000, "icon": "coin"},
	{"id": "stars10", "src": "run", "stat": "stars", "n": 10, "icon": "star", "unlock": "lottery_ticket"},
	{"id": "full_kit", "src": "run", "stat": "max_tools", "n": 4, "icon": "bag"},
	{"id": "all_tools", "src": "life", "stat": "tools_owned", "n": 16, "icon": "bag"},
	{"id": "strikes1000", "src": "life", "stat": "strikes", "n": 1000, "icon": "hammer"},
	{"id": "regular", "src": "life", "stat": "deliveries", "n": 100, "icon": "box"},
	{"id": "bankrupt", "src": "life", "stat": "bankrupts", "n": 1, "icon": "empty", "unlock": "insurance"},
	{"id": "coin_win", "src": "run", "stat": "coin_win", "n": 1, "icon": "coin"},
	{"id": "lottery_win", "src": "run", "stat": "lottery_win", "n": 1, "icon": "ticket"},
	{"id": "phoenix", "src": "run", "stat": "phoenix_saves", "n": 1, "icon": "phoenix"},
	{"id": "dice_win", "src": "run", "stat": "dice_win", "n": 1, "icon": "die"},
]
