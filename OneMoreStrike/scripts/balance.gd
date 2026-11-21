## 한 번 더 망치질 — 모든 게임 수치를 모아 둔 파일.
##
## 강화 확률, 검 종류, 캠페인·주문, 보너스 목표, 도구, 장터, 이벤트, 도전과제의 수치는 전부 여기서만 바꾼다.
## 화면에 보이는 글자(이름·설명)는 scripts/loc.gd에 있다.
## 화면 표시(확률표)와 실제 판정이 모두 이 데이터를 ForgeRules를 통해 읽는다.
class_name Balance
extends RefCounted

const VERSION := "1.1.0"

# ─── 기본 경제 ────────────────────────────────────────────────
const START_GOLD := 200
const START_SCRAP := 0
const MAX_LEVEL := 20                 # +20이 최고 단계 (더 이상 타격 불가)

# ─── 결과 종류 (판정 순서이기도 하다: 난수가 이 순서대로 구간에 떨어진다) ───
const OUTCOMES := ["great", "success", "hold", "break"]
const OUTCOME_LEVEL_GAIN := {"great": 2, "success": 1, "hold": 0, "break": 0}

# ─── 단계별 기본 확률(%) : [대성공, 성공, 유지, 파괴] ─────────────────
# 행 번호 = 타격 직전의 현재 단계. +0~+3은 파괴 0% (첫 주문 연습 구간).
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

# ─── 열 ──────────────────────────────────────────────────────
const HEAT_MAX := 100
const HEAT_START := 40                # 화로에서 막 꺼낸 새 검의 열
const HEAT_COLD_BELOW := 25           # 0~24 : 냉각
const HEAT_HOT_FROM := 65             # 65~100 : 과열  (25~64 : 적온)
const QUENCH_DROP := 35               # 담금질 1회에 내려가는 열
# 냉각: 성공의 40%와 대성공의 50%가 유지로 바뀐다 (식은 쇠는 잘 펴지지 않는다)
const COLD_SUCCESS_TO_HOLD := 0.40
const COLD_GREAT_KEEP := 0.50
# 과열: 열 65→100에 따라 대성공 +3%p→+8%p(성공에서 가져옴), 파괴 ×1.25→×2.0
const HOT_GREAT_BONUS := [3.0, 8.0]
const HOT_BREAK_MUL := [1.25, 2.0]

# ─── 검 3종 ──────────────────────────────────────────────────
const SWORD_IDS := ["iron", "rapier", "obsidian"]
const SWORDS := {
	"iron": {
		"blank_cost": 12,          # 새 검 재료값
		"strike_base": 2,          # 타격 비용 = strike_base + 현재 단계 × strike_step
		"strike_step": 1,
		"heat_gain": 14,           # 타격 1회당 오르는 열
		"break_mul": 0.85,         # 기본 파괴 확률 배율
		"scrap_base": 2,           # 파괴 시 고철 = scrap_base + floor(단계 × scrap_per_level)
		"scrap_per_level": 1.0,
		"melt_cost": 3,            # 고철 녹여넣기: 시작 단계 +1당 고철
		"reward_base": 35.0,       # 주문 보상 = reward_base × REWARD_GROWTH^요구 단계
	},
	"rapier": {
		"blank_cost": 30,
		"strike_base": 3,
		"strike_step": 1,
		"heat_gain": 18,
		"break_mul": 1.0,
		"scrap_base": 3,
		"scrap_per_level": 1.5,
		"melt_cost": 4,
		"reward_base": 45.0,
	},
	"obsidian": {
		"blank_cost": 60,
		"strike_base": 4,
		"strike_step": 2,
		"heat_gain": 22,
		"break_mul": 1.05,
		"scrap_base": 4,
		"scrap_per_level": 2.0,
		"melt_cost": 5,
		"reward_base": 80.0,
	},
}

# ─── 고철 투자 ────────────────────────────────────────────────
const MAX_PREFORGE := 4               # 고철로 올릴 수 있는 최대 시작 단계
const GUARD_SCRAP_COST := 6           # 받침쇠(파괴 1회 방지) 가격
const SCRAP_SELL_PRICE := 3           # 금화가 모자랄 때 고철 1개를 자동으로 파는 값

# ─── 주문 보상 ────────────────────────────────────────────────
const OVER_LEVEL_BONUS := 0.30        # 요구 단계를 넘긴 단계마다 보상 +30% (복리)
const REWARD_GROWTH := 1.3            # 요구 단계 +1마다 기본 보상 ×1.3
const BOSS_REWARD_MUL := 1.25         # 장(章) 마지막 의뢰는 보상 25% 더
const OBJECTIVE_BONUS := 0.30         # 보너스 목표 1개 달성 = 기본 보상의 30% 추가 + 별 1개

# ─── 캠페인: 3장 × 주문 4개 ─────────────────────────────────────
# slot: fixed(고정 의뢰) 또는 levels(요구 단계 범위)·swords(나올 수 있는 검)
# 고정 의뢰가 아닌 칸에서는 의뢰 2개 중 하나를 고른다. (낮은 단계 = 안정, 높은 단계 = 고수익)
const CHAPTERS := [
	{
		"id": "village",
		"slots": [
			{"fixed": "tutorial"},
			{"levels": [5, 7], "swords": ["iron", "rapier"]},
			{"levels": [6, 8], "swords": ["iron", "rapier"]},
			{"fixed": "boss_village"},
		],
		"clients": ["baker", "hunter", "farmer", "bard", "watch", "herbalist"],
		"price_mul": 1.0,
		"event_scale": 0,
	},
	{
		"id": "harbor",
		"slots": [
			{"levels": [8, 10], "swords": ["iron", "rapier", "obsidian"]},
			{"levels": [9, 11], "swords": ["iron", "rapier", "obsidian"]},
			{"levels": [10, 11], "swords": ["rapier", "obsidian"]},
			{"fixed": "boss_harbor"},
		],
		"clients": ["sailor", "trader", "fisher", "skipper", "miner", "mercenary"],
		"price_mul": 1.7,
		"event_scale": 1,
	},
	{
		"id": "capital",
		"slots": [
			{"levels": [11, 12], "swords": ["iron", "rapier", "obsidian"]},
			{"levels": [12, 13], "swords": ["rapier", "obsidian"]},
			{"levels": [12, 14], "swords": ["iron", "rapier", "obsidian"]},
			{"fixed": "boss_capital"},
		],
		"clients": ["knight", "duelist", "scholar", "countess", "general", "collector"],
		"price_mul": 2.6,
		"event_scale": 2,
	},
]

const FIXED_ORDERS := {
	"tutorial": {
		"client": "doyun", "sword": "iron", "min_level": 4, "reward": 100,
		"objectives": [{"type": "no_break"}], "tutorial": true,
	},
	"boss_village": {
		"client": "bram", "sword": "iron", "min_level": 9,
		"objectives": [{"type": "greats", "n": 1}, {"type": "no_scrap"}], "boss": true,
	},
	"boss_harbor": {
		"client": "isora", "sword": "rapier", "min_level": 12,
		"objectives": [{"type": "no_break"}, {"type": "streak", "n": 4}], "boss": true,
	},
	"boss_capital": {
		"client": "elden", "sword": "obsidian", "min_level": 15,
		"objectives": [{"type": "no_hot"}, {"type": "over", "n": 1}], "boss": true, "final": true,
	},
}

# ─── 무한 단조 (캠페인 클리어 후 열림) ──────────────────────────────
const ENDLESS_START_GOLD := 700
const ENDLESS_BASE_LEVEL := 8         # 첫 주문 요구 단계
const ENDLESS_LEVEL_EVERY := 2        # 주문 2개마다 요구 단계 +1
const ENDLESS_MAX_LEVEL := 19
const ENDLESS_BOSS_EVERY := 5         # 5번째 주문마다 큰 의뢰(+1단계, 목표 2개, 보상 ×1.25)
const ENDLESS_PRICE_MUL := 2.2
# 압박: 납품한 주문 1개마다 파괴 확률 배율 +3% (최대 ×1.9). 확률표에 그대로 반영된다.
const ENDLESS_BREAK_GROWTH := 0.03
const ENDLESS_BREAK_CAP := 1.9
const ENDLESS_CLIENTS := [
	"baker", "hunter", "farmer", "bard", "watch", "herbalist", "sailor", "trader", "fisher",
	"skipper", "miner", "mercenary", "knight", "duelist", "scholar", "countess", "general", "collector",
]

# ─── 보너스 목표 (선택 과제: 달성하면 별 + 추가 금화) ──────────────────
# 주문마다 1개(장 마지막 의뢰는 2개). 종류별로 나올 수 있는 요구 단계 범위가 있다.
const OBJECTIVE_TYPES := {
	"no_break": {"min": 0, "max": 20},        # 이 주문에서 검이 한 번도 부서지지 않기 (받침쇠로 막은 것은 괜찮음)
	"greats": {"min": 5, "max": 20},          # 대성공 n회 이상
	"strikes_max": {"min": 5, "max": 13},     # 타격 n회 이내로 납품 (부서진 검의 타격 포함)
	"no_quench": {"min": 5, "max": 7},        # 담금질 없이 납품
	"over": {"min": 5, "max": 13},            # 요구 단계보다 n 높게 납품
	"no_hot": {"min": 5, "max": 20},          # 과열 상태에서 한 번도 타격하지 않기
	"streak": {"min": 5, "max": 20},          # 연속 성공(성공·대성공) n회
	"no_scrap": {"min": 5, "max": 20},        # 고철을 쓰지 않기 (녹여넣기·받침쇠 없이)
}
const STRIKES_MAX_SLACK := 1.0            # 타격 n회 이내 목표: 파괴 없는 기대 타격 수 × 1.0 + 3
const STRIKES_MAX_EXTRA := 3

# ─── 도구 (장터에서 사서 장착하는 영구 효과, 최대 4개) ───────────────────
# 확률을 바꾸는 효과는 모두 ForgeRules.get_odds에 들어가므로 화면의 확률표에 그대로 반영된다.
# unlock: 이 도전과제를 달성해야 장터에 나온다 (""이면 처음부터)
const MAX_TOOLS := 4
const TOOL_IDS := [
	"precise_hammer", "heavy_anvil", "master_tongs", "bellows", "frost_stone",
	"merchant_scale", "apron", "scrap_magnet", "spirit_bucket", "slow_coals",
	"lucky_horseshoe", "chain_flame", "ward_charm", "gambler_die", "honor_badge", "crucible",
]
const TOOLS := {
	"precise_hammer": {"price": 160, "great_add": 2.0, "unlock": ""},
	"heavy_anvil": {"price": 240, "break_mul": 0.85, "unlock": ""},
	"master_tongs": {"price": 180, "warm_success_add": 4.0, "unlock": ""},
	"bellows": {"price": 150, "hot_great_scale": 1.6, "unlock": ""},
	"frost_stone": {"price": 120, "cold_scale": 0.5, "unlock": ""},
	"merchant_scale": {"price": 220, "reward_mul": 1.15, "unlock": ""},
	"apron": {"price": 150, "strike_cost_mul": 0.8, "unlock": ""},
	"scrap_magnet": {"price": 110, "scrap_mul": 1.5, "unlock": ""},
	"spirit_bucket": {"price": 100, "quench_add": 20, "unlock": ""},
	"slow_coals": {"price": 120, "heat_gain_add": -4, "unlock": ""},
	"lucky_horseshoe": {"price": 180, "hold_success_add": 5.0, "hold_cap": 15.0, "unlock": "first_break"},
	"chain_flame": {"price": 200, "streak_great_add": 1.0, "streak_cap": 6.0, "unlock": "streak10"},
	"ward_charm": {"price": 260, "free_guard": 1, "unlock": "guard_save"},
	"gambler_die": {"price": 140, "great_add": 6.0, "break_mul": 1.2, "unlock": "break_high"},
	"honor_badge": {"price": 160, "objective_mul": 2.0, "unlock": "stars10"},
	"crucible": {"price": 150, "melt_discount": 1, "preforge_add": 1, "unlock": "scrap50"},
}

# ─── 장터 (주문 사이마다 열림) ───────────────────────────────────
const SHOP_TOOL_COUNT := 3
const SHOP_REROLL_BASE := 20          # 다시 진열 비용 (× 장 가격 배율), 할 때마다 +REROLL_STEP
const SHOP_REROLL_STEP := 15
const SCRAP_BUNDLE_SCRAP := 8
const SCRAP_BUNDLE_PRICE := 40        # (× 장 가격 배율)
const TOOL_SELL_RATE := 0.5           # 도구를 바꿀 때 기존 도구는 산 값의 절반으로 되판다
const SHOP_MIN_RESERVE := 40          # 장터에서 써도 남겨야 하는 금화 (다음 검 재료비)

# ─── 이벤트 (주문 사이에 가끔 생기는 선택) ─────────────────────────────
# 값 배열은 [1장, 2장, 3장·무한]
const EVENT_CHANCE := 0.4
const EVENT_IDS := ["wandering_smith", "meteor", "festival", "apprentice", "old_chest"]
const EVENTS := {
	"wandering_smith": {"cost": [60, 150, 320], "levels": 2},      # 금화를 내면 다음 첫 검이 +2에서 시작
	"meteor": {"scrap": 10, "gold": [45, 100, 220]},               # 고철 받기 또는 팔아서 금화
	"festival": {"reward_mul": 1.25, "gold": [40, 90, 200]},       # 다음 주문 보상 +25% 또는 즉시 금화
	"apprentice": {"cost": [40, 110, 240], "strike_mul": 0.5},     # 금화를 내면 다음 주문 타격 비용 절반
	"old_chest": {"scrap": 6},                                     # 무작위 도구 1개 또는 고철
}

# ─── 결과 등급 (캠페인 엔딩 시 보유 금화 기준) ─────────────────────────
const GRADES := [
	{"min_gold": 22000, "grade": "S"},
	{"min_gold": 15000, "grade": "A"},
	{"min_gold": 9000, "grade": "B"},
	{"min_gold": 0, "grade": "C"},
]
const FAST_CLEAR_SECONDS := 1800      # 30분 이내 캠페인 클리어 도전과제

# ─── 도전과제 ─────────────────────────────────────────────────
# src: run(이번 판 기록) / life(모든 판 누적). stat이 n 이상이면 달성. unlock: 해금되는 도구 또는 모드
# id는 추후 Steam 도전과제와 연결할 수 있도록 영문 고정값으로 둔다.
const ACHIEVEMENTS := [
	{"id": "first_delivery", "src": "run", "stat": "deliveries", "n": 1, "icon": "box"},
	{"id": "chapter1", "src": "run", "stat": "chapters_cleared", "n": 1, "icon": "house"},
	{"id": "chapter2", "src": "run", "stat": "chapters_cleared", "n": 2, "icon": "anchor"},
	{"id": "campaign", "src": "run", "stat": "campaign_clear", "n": 1, "icon": "crown", "unlock": "endless"},
	{"id": "grade_s", "src": "run", "stat": "grade_s", "n": 1, "icon": "medal"},
	{"id": "level10", "src": "run", "stat": "best_level", "n": 10, "icon": "sword"},
	{"id": "level15", "src": "run", "stat": "best_level", "n": 15, "icon": "sword"},
	{"id": "level20", "src": "run", "stat": "best_level", "n": 20, "icon": "sword"},
	{"id": "great_pair", "src": "run", "stat": "great_pair", "n": 1, "icon": "star"},
	{"id": "streak10", "src": "run", "stat": "max_streak", "n": 10, "icon": "flame", "unlock": "chain_flame"},
	{"id": "first_break", "src": "run", "stat": "break", "n": 1, "icon": "crack", "unlock": "lucky_horseshoe"},
	{"id": "break_high", "src": "run", "stat": "max_break_level", "n": 12, "icon": "crack", "unlock": "gambler_die"},
	{"id": "guard_save", "src": "run", "stat": "guard_saves", "n": 1, "icon": "shield", "unlock": "ward_charm"},
	{"id": "guard_master", "src": "life", "stat": "guard_saves", "n": 10, "icon": "shield"},
	{"id": "comeback", "src": "run", "stat": "comeback", "n": 3, "icon": "phoenix"},
	{"id": "hot_heart", "src": "run", "stat": "no_quench_level", "n": 8, "icon": "flame"},
	{"id": "hot_great", "src": "run", "stat": "hot_great", "n": 1, "icon": "flame"},
	{"id": "over3", "src": "run", "stat": "max_over", "n": 3, "icon": "up"},
	{"id": "over5", "src": "run", "stat": "max_over", "n": 5, "icon": "up"},
	{"id": "rich", "src": "run", "stat": "max_gold", "n": 10000, "icon": "coin"},
	{"id": "perfect_chapter", "src": "run", "stat": "perfect_chapters", "n": 1, "icon": "star"},
	{"id": "stars10", "src": "run", "stat": "stars", "n": 10, "icon": "star", "unlock": "honor_badge"},
	{"id": "full_kit", "src": "run", "stat": "max_tools", "n": 4, "icon": "bag"},
	{"id": "all_tools", "src": "life", "stat": "tools_owned", "n": 16, "icon": "bag"},
	{"id": "scrap50", "src": "run", "stat": "max_scrap", "n": 50, "icon": "scrap", "unlock": "crucible"},
	{"id": "melted_blade", "src": "run", "stat": "preforge_max_delivered", "n": 1, "icon": "scrap"},
	{"id": "strikes1000", "src": "life", "stat": "strikes", "n": 1000, "icon": "hammer"},
	{"id": "regular", "src": "life", "stat": "deliveries", "n": 50, "icon": "box"},
	{"id": "endless10", "src": "run", "stat": "endless_orders", "n": 10, "icon": "infinity"},
	{"id": "bankrupt", "src": "life", "stat": "bankrupts", "n": 1, "icon": "empty"},
	{"id": "fast_clear", "src": "run", "stat": "fast_clear", "n": 1, "icon": "clock"},
	{"id": "flawless", "src": "run", "stat": "flawless", "n": 1, "icon": "gem"},
]
