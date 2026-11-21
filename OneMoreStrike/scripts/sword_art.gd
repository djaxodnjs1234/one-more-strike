## 검 3종의 벡터 그래픽. 단계가 4씩 오를 때마다 장식이 늘고, 열에 따라 칼날이 달아오른다.
## 원점 = 코등이(가드) 중심, 칼끝은 +x 방향.
class_name SwordArt
extends RefCounted

const BLADE := {
	"iron": Color(0.60, 0.62, 0.66),
	"rapier": Color(0.74, 0.83, 0.94),
	"obsidian": Color(0.17, 0.13, 0.23),
}
const EDGE := {
	"iron": Color(0.88, 0.90, 0.94),
	"rapier": Color(0.96, 0.99, 1.0),
	"obsidian": Color(0.70, 0.50, 1.0),
}
const RUNE := {
	"iron": Color(1.0, 0.74, 0.32),
	"rapier": Color(0.55, 0.92, 1.0),
	"obsidian": Color(0.86, 0.5, 1.0),
}
const GRIP := {
	"iron": Color(0.32, 0.2, 0.12),
	"rapier": Color(0.55, 0.58, 0.66),
	"obsidian": Color(0.12, 0.08, 0.1),
}
const GUARD := {
	"iron": Color(0.42, 0.40, 0.38),
	"rapier": Color(0.80, 0.82, 0.88),
	"obsidian": Color(0.26, 0.2, 0.32),
}
const HOT := Color(1.0, 0.46, 0.12)
const GOLD := Color(1.0, 0.82, 0.36)
const TIER_COUNT := 6               # 외형 단계 수 (이름은 Loc "tier.N")

static var _blade_cache: Dictionary = {}
static var _aura_cache: Dictionary = {}


static func tier(level: int) -> int:
	return clampi(level / 4, 0, TIER_COUNT - 1)


static func tier_name(level: int) -> String:
	return Loc.t("tier.%d" % tier(level))


static func blade_points(type: String) -> PackedVector2Array:
	if _blade_cache.has(type):
		return _blade_cache[type]
	var pts := PackedVector2Array()
	match type:
		"rapier":
			pts = PackedVector2Array([Vector2(-6, -5), Vector2(292, -3), Vector2(322, 0), Vector2(292, 3), Vector2(-6, 5)])
		"obsidian":
			pts = PackedVector2Array([
				Vector2(-6, -20), Vector2(50, -23), Vector2(100, -19), Vector2(150, -24), Vector2(200, -19),
				Vector2(248, -22), Vector2(276, -12), Vector2(306, 0), Vector2(276, 12), Vector2(248, 22),
				Vector2(200, 19), Vector2(150, 24), Vector2(100, 19), Vector2(50, 23), Vector2(-6, 20)])
		_:
			pts = PackedVector2Array([Vector2(-6, -13), Vector2(254, -13), Vector2(292, 0), Vector2(254, 13), Vector2(-6, 13)])
	_blade_cache[type] = pts
	return pts


static func aura_points(type: String, grow: float) -> PackedVector2Array:
	var key := "%s_%d" % [type, int(grow)]
	if _aura_cache.has(key):
		return _aura_cache[key]
	var res: Array = Geometry2D.offset_polygon(blade_points(type), grow, Geometry2D.JOIN_ROUND)
	var p: PackedVector2Array = res[0] if res.size() > 0 else blade_points(type)
	_aura_cache[key] = p
	return p


## 파괴 연출용 파편 (칼날을 x 구간별로 잘라 낸 다각형들)
static func shard_polygons(type: String) -> Array:
	var blade := blade_points(type)
	var cuts := [-10.0, 60.0, 120.0, 175.0, 235.0, 340.0]
	var out: Array = []
	for i in range(cuts.size() - 1):
		var a: float = cuts[i]
		var b: float = cuts[i + 1]
		var j := 9.0 if i % 2 == 0 else -9.0
		var box := PackedVector2Array([Vector2(a + j, -40), Vector2(b - j, -40), Vector2(b + j, 40), Vector2(a - j, 40)])
		var parts: Array = Geometry2D.intersect_polygons(blade, box)
		for p in parts:
			out.append(p)
	return out


static func blade_color(type: String, heat: float) -> Color:
	var base: Color = BLADE.get(type, BLADE["iron"])
	var h := clampf((heat - 15.0) / 85.0, 0.0, 1.0)
	return base.lerp(HOT, h * h * 0.78)


## 검 본체를 그린다.
static func draw(ci: CanvasItem, pos: Vector2, rot: float, scl: float, type: String, level: int,
		heat: float, alpha: float = 1.0, time: float = 0.0, show_blade: bool = true) -> void:
	ci.draw_set_transform(pos, rot, Vector2(scl, scl))
	var t := tier(level)
	var a := alpha
	var grip_c: Color = GRIP[type]
	var guard_c: Color = GUARD[type]
	if t >= 4:
		guard_c = guard_c.lerp(GOLD, 0.55)
	# 손잡이 + 감은 끈
	match type:
		"rapier":
			ci.draw_rect(Rect2(-78, -5, 64, 10), _al(grip_c, a))
			for i in range(8):
				ci.draw_line(Vector2(-76 + i * 8, -5), Vector2(-71 + i * 8, 5), _al(grip_c.lightened(0.35), a), 1.5)
			ci.draw_circle(Vector2(-84, 0), 8, _al(guard_c, a))
			ci.draw_circle(Vector2(-84, 0), 3.5, _al(RUNE[type] if t >= 3 else guard_c.darkened(0.3), a))
		"obsidian":
			ci.draw_rect(Rect2(-96, -9, 74, 18), _al(grip_c, a))
			for i in range(7):
				ci.draw_line(Vector2(-94 + i * 10, -9), Vector2(-87 + i * 10, 9), _al(Color(0.3, 0.2, 0.3), a), 2.0)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(-114, 0), Vector2(-102, -11), Vector2(-92, 0), Vector2(-102, 11)]), _al(guard_c.lightened(0.15), a))
		_:
			ci.draw_rect(Rect2(-86, -7, 70, 14), _al(grip_c, a))
			for i in range(7):
				ci.draw_line(Vector2(-84 + i * 10, -7), Vector2(-78 + i * 10, 7), _al(grip_c.lightened(0.25), a), 2.0)
			ci.draw_circle(Vector2(-93, 0), 10, _al(guard_c, a))
			ci.draw_circle(Vector2(-93, 0), 4, _al(guard_c.lightened(0.3), a))
	# 칼날
	if show_blade:
		var blade := blade_points(type)
		var bc := blade_color(type, heat)
		ci.draw_colored_polygon(blade, _al(bc, a))
		# 위쪽 면 하이라이트 (빛 받는 면)
		var hi := PackedVector2Array()
		for p in blade:
			if p.y <= 0.0:
				hi.append(p)
		hi.append(Vector2(-6, 0))
		if hi.size() >= 3:
			ci.draw_colored_polygon(hi, _al(bc.lightened(0.18 if type != "obsidian" else 0.12), a))
		# 홈(풀러)
		var tip_x: float = blade[blade.size() / 2].x
		if type != "rapier":
			ci.draw_line(Vector2(4, 0), Vector2(tip_x * 0.78, 0), _al(bc.darkened(0.35), a), 3.0)
		# 날 선
		var edge_c: Color = EDGE[type]
		if t >= 4:
			edge_c = edge_c.lerp(GOLD, 0.6)
		var edge_w := 1.5 + t * 0.4
		var outline := blade.duplicate()
		outline.append(blade[0])
		ci.draw_polyline(outline, _al(edge_c, a * (0.55 + 0.09 * t)), edge_w, true)
		# 단계 장식: +4 칼집 눈금, +8 룬, +12 보석
		if t >= 1:
			for i in range(3 + t):
				var x := 26.0 + i * (tip_x * 0.6 / (3 + t))
				ci.draw_line(Vector2(x, -4), Vector2(x + 5, 4), _al(edge_c, a * 0.45), 1.2)
		if t >= 2:
			var rc: Color = RUNE[type]
			var pulse := 0.65 + 0.35 * sin(time * 3.0)
			for i in range(4 + t):
				var x := 34.0 + i * (tip_x * 0.62 / (4 + t))
				var d := 3.0 + t * 0.4
				ci.draw_colored_polygon(PackedVector2Array([Vector2(x, -d), Vector2(x + d, 0), Vector2(x, d), Vector2(x - d, 0)]), _al(rc, a * pulse))
		if heat > 55.0:
			var hc := Color(1.0, 0.85, 0.5, clampf((heat - 55.0) / 45.0, 0.0, 1.0) * 0.55 * a)
			ci.draw_line(Vector2(10, 0), Vector2(tip_x * 0.85, 0), hc, 4.0)
	# 코등이
	match type:
		"rapier":
			ci.draw_arc(Vector2(-6, 0), 22, -PI * 0.55, PI * 0.55, 18, _al(guard_c, a), 4.0, true)
			ci.draw_rect(Rect2(-12, -24, 8, 48), _al(guard_c, a))
			# 초승달 문양
			ci.draw_circle(Vector2(-8, -27), 6, _al(guard_c.lightened(0.2), a))
			ci.draw_circle(Vector2(-5, -29), 5, _al(Color(0.1, 0.1, 0.14), a))
		"obsidian":
			var wing := PackedVector2Array([Vector2(-22, -48), Vector2(-4, -22), Vector2(-4, 22), Vector2(-22, 48), Vector2(-12, 0)])
			ci.draw_colored_polygon(wing, _al(guard_c, a))
			ci.draw_polyline(PackedVector2Array([Vector2(-22, -48), Vector2(-4, -22), Vector2(-4, 22), Vector2(-22, 48)]), _al(EDGE[type], a * 0.6), 1.5, true)
		_:
			ci.draw_rect(Rect2(-16, -34, 12, 68), _al(guard_c, a))
			ci.draw_circle(Vector2(-10, -34), 7, _al(guard_c, a))
			ci.draw_circle(Vector2(-10, 34), 7, _al(guard_c, a))
	if t >= 3:
		var gem: Color = RUNE[type].lerp(Color.WHITE, 0.2)
		ci.draw_circle(Vector2(-10, 0), 6.5, _al(Color(0.1, 0.08, 0.08), a))
		ci.draw_circle(Vector2(-10, 0), 5, _al(gem, a))
		ci.draw_circle(Vector2(-11.5, -1.5), 1.8, _al(Color.WHITE, a * 0.9))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 가산 혼합 레이어에 그릴 빛: 열기 + 단계 오라
static func draw_glow(ci: CanvasItem, pos: Vector2, rot: float, scl: float, type: String, level: int,
		heat: float, alpha: float = 1.0, time: float = 0.0) -> void:
	ci.draw_set_transform(pos, rot, Vector2(scl, scl))
	var t := tier(level)
	var h := clampf((heat - 35.0) / 65.0, 0.0, 1.0)
	if h > 0.0:
		ci.draw_colored_polygon(aura_points(type, 6), Color(1.0, 0.38, 0.08, 0.22 * h * alpha))
		ci.draw_colored_polygon(aura_points(type, 14), Color(1.0, 0.3, 0.05, 0.10 * h * alpha))
	if t >= 3:
		var rc: Color = RUNE[type]
		if t >= 5:
			rc = rc.lerp(GOLD, 0.6)
		var pulse := 0.7 + 0.3 * sin(time * 2.4)
		var k := (t - 2) * 0.07 * pulse * alpha
		ci.draw_colored_polygon(aura_points(type, 8), Color(rc.r, rc.g, rc.b, k))
		ci.draw_colored_polygon(aura_points(type, 18), Color(rc.r, rc.g, rc.b, k * 0.5))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _al(c: Color, a: float) -> Color:
	return Color(c.r, c.g, c.b, c.a * a)
