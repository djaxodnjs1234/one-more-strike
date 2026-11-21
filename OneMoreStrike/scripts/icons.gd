## 도구·도전과제 아이콘 (모두 벡터로 직접 그린다). c = 중심, r = 반지름.
class_name Icons
extends RefCounted

const TOOL_ICON := {
	"precise_hammer": "hammer", "heavy_anvil": "anvil", "master_tongs": "tongs", "bellows": "bellows",
	"frost_stone": "frost", "merchant_scale": "scale", "apron": "apron", "scrap_magnet": "magnet",
	"spirit_bucket": "bucket", "slow_coals": "coals", "lucky_horseshoe": "horseshoe", "chain_flame": "flame",
	"ward_charm": "charm", "gambler_die": "die", "honor_badge": "badge", "crucible": "crucible",
}
const TOOL_COLOR := {
	"precise_hammer": Color(0.95, 0.78, 0.4), "heavy_anvil": Color(0.7, 0.74, 0.8),
	"master_tongs": Color(0.9, 0.62, 0.35), "bellows": Color(1.0, 0.5, 0.25),
	"frost_stone": Color(0.55, 0.8, 1.0), "merchant_scale": Color(1.0, 0.85, 0.4),
	"apron": Color(0.75, 0.5, 0.32), "scrap_magnet": Color(0.95, 0.4, 0.4),
	"spirit_bucket": Color(0.4, 0.75, 1.0), "slow_coals": Color(0.95, 0.45, 0.2),
	"lucky_horseshoe": Color(0.6, 0.95, 0.6), "chain_flame": Color(1.0, 0.62, 0.2),
	"ward_charm": Color(0.55, 0.88, 1.0), "gambler_die": Color(0.95, 0.95, 0.95),
	"honor_badge": Color(1.0, 0.82, 0.3), "crucible": Color(1.0, 0.55, 0.3),
}


static func tool_color(id: String) -> Color:
	return TOOL_COLOR.get(id, Color(0.9, 0.85, 0.8))


## 도구 아이콘: 원형 배지 안에 그림
static func tool(ci: CanvasItem, id: String, c: Vector2, r: float, alpha: float = 1.0, badge: bool = true) -> void:
	var col := tool_color(id)
	col.a = alpha
	if badge:
		ci.draw_circle(c, r, Color(0.13, 0.1, 0.08, alpha))
		ci.draw_arc(c, r, 0, TAU, 32, Color(col.r, col.g, col.b, 0.85 * alpha), maxf(1.5, r * 0.09), true)
	glyph(ci, TOOL_ICON.get(id, "star"), c, r * 0.62, col)


## 도전과제 메달
static func medal(ci: CanvasItem, icon: String, c: Vector2, r: float, done: bool, t: float = 0.0) -> void:
	var rim := Color(1.0, 0.8, 0.35) if done else Color(0.34, 0.3, 0.27)
	var fill := Color(0.32, 0.21, 0.08) if done else Color(0.12, 0.1, 0.09)
	if done:
		for i in range(10):
			var a := i * TAU / 10.0 + t * 0.4
			ci.draw_line(c + Vector2.from_angle(a) * (r + 2), c + Vector2.from_angle(a) * (r + 7), Color(1, 0.82, 0.4, 0.5), 2.0, true)
	ci.draw_circle(c, r, fill)
	ci.draw_arc(c, r, 0, TAU, 32, rim, maxf(2.0, r * 0.1), true)
	glyph(ci, icon, c, r * 0.58, Color(1.0, 0.9, 0.6) if done else Color(0.45, 0.41, 0.37))
	if not done:
		# 자물쇠 표시
		var lc := c + Vector2(r * 0.62, r * 0.55)
		ci.draw_rect(Rect2(lc - Vector2(5, 2), Vector2(10, 8)), Color(0.55, 0.5, 0.45))
		ci.draw_arc(lc + Vector2(0, -2), 3.5, PI, TAU, 8, Color(0.55, 0.5, 0.45), 1.8, true)


static func glyph(ci: CanvasItem, kind: String, c: Vector2, s: float, col: Color) -> void:
	var w := maxf(1.5, s * 0.16)
	match kind:
		"hammer":
			ci.draw_line(c + Vector2(-s * 0.7, s * 0.8), c + Vector2(s * 0.25, -s * 0.15), col, w * 1.2, true)
			var head := PackedVector2Array([c + Vector2(-s * 0.05, -s * 0.85), c + Vector2(s * 0.85, -s * 0.05),
				c + Vector2(s * 0.5, s * 0.3), c + Vector2(-s * 0.4, -s * 0.5)])
			ci.draw_colored_polygon(head, col)
		"anvil":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s, -s * 0.35), c + Vector2(s * 0.85, -s * 0.35),
				c + Vector2(s * 0.6, s * 0.05), c + Vector2(-s * 0.55, s * 0.05)]), col)
			ci.draw_rect(Rect2(c + Vector2(-s * 0.25, 0), Vector2(s * 0.5, s * 0.45)), col)
			ci.draw_rect(Rect2(c + Vector2(-s * 0.6, s * 0.45), Vector2(s * 1.2, s * 0.3)), col)
		"tongs":
			ci.draw_line(c + Vector2(-s * 0.8, s * 0.8), c + Vector2(s * 0.5, -s * 0.5), col, w, true)
			ci.draw_line(c + Vector2(-s * 0.5, s * 0.9), c + Vector2(s * 0.75, -s * 0.2), col, w, true)
			ci.draw_line(c + Vector2(s * 0.5, -s * 0.5), c + Vector2(s * 0.85, -s * 0.85), col, w, true)
			ci.draw_line(c + Vector2(s * 0.75, -s * 0.2), c + Vector2(s * 1.0, -s * 0.5), col, w, true)
		"bellows":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.9, -s * 0.5), c + Vector2(s * 0.3, -s * 0.15),
				c + Vector2(s * 0.3, s * 0.15), c + Vector2(-s * 0.9, s * 0.5)]), col)
			ci.draw_line(c + Vector2(s * 0.3, 0), c + Vector2(s * 0.95, 0), col, w, true)
			ci.draw_line(c + Vector2(-s * 0.9, -s * 0.5), c + Vector2(-s * 0.9, -s * 0.85), col, w, true)
		"frost":
			for i in range(3):
				var a := i * PI / 3.0
				ci.draw_line(c + Vector2.from_angle(a) * s, c - Vector2.from_angle(a) * s, col, w, true)
			ci.draw_circle(c, s * 0.2, col)
		"scale":
			ci.draw_line(c + Vector2(0, -s * 0.8), c + Vector2(0, s * 0.8), col, w, true)
			ci.draw_line(c + Vector2(-s * 0.85, -s * 0.5), c + Vector2(s * 0.85, -s * 0.5), col, w, true)
			ci.draw_arc(c + Vector2(-s * 0.6, -s * 0.05), s * 0.32, 0, PI, 10, col, w, true)
			ci.draw_arc(c + Vector2(s * 0.6, -s * 0.05), s * 0.32, 0, PI, 10, col, w, true)
			ci.draw_line(c + Vector2(-s * 0.45, s * 0.8), c + Vector2(s * 0.45, s * 0.8), col, w, true)
		"apron":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.4, -s * 0.8), c + Vector2(s * 0.4, -s * 0.8),
				c + Vector2(s * 0.45, -s * 0.2), c + Vector2(s * 0.7, s * 0.85), c + Vector2(-s * 0.7, s * 0.85), c + Vector2(-s * 0.45, -s * 0.2)]), col)
			ci.draw_line(c + Vector2(-s * 0.9, -s * 0.25), c + Vector2(s * 0.9, -s * 0.25), col, w * 0.7, true)
		"magnet":
			ci.draw_arc(c + Vector2(0, -s * 0.05), s * 0.6, PI, TAU, 14, col, w * 1.8, true)
			ci.draw_line(c + Vector2(-s * 0.6, -s * 0.05), c + Vector2(-s * 0.6, s * 0.75), col, w * 1.8, true)
			ci.draw_line(c + Vector2(s * 0.6, -s * 0.05), c + Vector2(s * 0.6, s * 0.75), col, w * 1.8, true)
			ci.draw_rect(Rect2(c + Vector2(-s * 0.78, s * 0.5), Vector2(s * 0.36, s * 0.3)), Color(0.85, 0.85, 0.9, col.a))
			ci.draw_rect(Rect2(c + Vector2(s * 0.42, s * 0.5), Vector2(s * 0.36, s * 0.3)), Color(0.85, 0.85, 0.9, col.a))
		"bucket":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.75, -s * 0.35), c + Vector2(s * 0.75, -s * 0.35),
				c + Vector2(s * 0.55, s * 0.85), c + Vector2(-s * 0.55, s * 0.85)]), col)
			ci.draw_arc(c + Vector2(0, -s * 0.35), s * 0.7, PI, TAU, 14, col, w * 0.8, true)
		"coals":
			for p in [Vector2(-0.45, 0.35), Vector2(0.45, 0.35), Vector2(0, -0.25)]:
				ci.draw_circle(c + p * s, s * 0.38, col)
		"horseshoe":
			ci.draw_arc(c + Vector2(0, -s * 0.1), s * 0.65, PI * 0.95, TAU + PI * 0.05, 18, col, w * 2.0, true)
			ci.draw_line(c + Vector2(-s * 0.65, -s * 0.05), c + Vector2(-s * 0.6, s * 0.8), col, w * 2.0, true)
			ci.draw_line(c + Vector2(s * 0.65, -s * 0.05), c + Vector2(s * 0.6, s * 0.8), col, w * 2.0, true)
		"flame":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s), c + Vector2(s * 0.55, -s * 0.1),
				c + Vector2(s * 0.6, s * 0.45), c + Vector2(0, s * 0.95), c + Vector2(-s * 0.6, s * 0.45),
				c + Vector2(-s * 0.4, -s * 0.15), c + Vector2(-s * 0.1, s * 0.05)]), col)
			ci.draw_circle(c + Vector2(0, s * 0.45), s * 0.25, Color(1, 0.95, 0.7, col.a))
		"charm":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.75, -s * 0.75), c + Vector2(s * 0.75, -s * 0.75),
				c + Vector2(s * 0.75, 0), c + Vector2(0, s), c + Vector2(-s * 0.75, 0)]), col)
			ci.draw_circle(c + Vector2(0, -s * 0.15), s * 0.25, Color(0.1, 0.08, 0.06, col.a))
		"die":
			ci.draw_rect(Rect2(c - Vector2(s * 0.75, s * 0.75), Vector2(s * 1.5, s * 1.5)), col)
			for p in [Vector2(-0.4, -0.4), Vector2(0, 0), Vector2(0.4, 0.4)]:
				ci.draw_circle(c + p * s, s * 0.14, Color(0.1, 0.08, 0.06, col.a))
		"badge":
			_star(ci, c + Vector2(0, -s * 0.15), s * 0.75, col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.45, s * 0.35), c + Vector2(-s * 0.1, s * 0.35),
				c + Vector2(-s * 0.35, s), c + Vector2(-s * 0.6, s * 0.8)]), col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.1, s * 0.35), c + Vector2(s * 0.45, s * 0.35),
				c + Vector2(s * 0.6, s * 0.8), c + Vector2(s * 0.35, s)]), col)
		"crucible":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.8, -s * 0.45), c + Vector2(s * 0.8, -s * 0.45),
				c + Vector2(s * 0.5, s * 0.8), c + Vector2(-s * 0.5, s * 0.8)]), col)
			ci.draw_rect(Rect2(c + Vector2(-s * 0.65, -s * 0.45), Vector2(s * 1.3, s * 0.25)), Color(1.0, 0.85, 0.35, col.a))
		"star":
			_star(ci, c, s, col)
		"box":
			ci.draw_rect(Rect2(c - Vector2(s * 0.8, s * 0.55), Vector2(s * 1.6, s * 1.25)), col)
			ci.draw_line(c + Vector2(-s * 0.8, -s * 0.1), c + Vector2(s * 0.8, -s * 0.1), Color(0.1, 0.07, 0.04, col.a), w, true)
			ci.draw_line(c + Vector2(0, -s * 0.55), c + Vector2(0, s * 0.7), Color(0.1, 0.07, 0.04, col.a), w, true)
		"house":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s), c + Vector2(s * 0.9, -s * 0.15), c + Vector2(-s * 0.9, -s * 0.15)]), col)
			ci.draw_rect(Rect2(c + Vector2(-s * 0.65, -s * 0.15), Vector2(s * 1.3, s * 0.95)), col)
			ci.draw_rect(Rect2(c + Vector2(-s * 0.18, s * 0.3), Vector2(s * 0.36, s * 0.5)), Color(0.1, 0.07, 0.04, col.a))
		"anchor":
			ci.draw_line(c + Vector2(0, -s * 0.7), c + Vector2(0, s * 0.85), col, w * 1.3, true)
			ci.draw_arc(c + Vector2(0, s * 0.15), s * 0.7, PI * 0.15, PI * 0.85, 12, col, w * 1.3, true)
			ci.draw_arc(c + Vector2(0, -s * 0.8), s * 0.22, 0, TAU, 12, col, w, true)
			ci.draw_line(c + Vector2(-s * 0.45, -s * 0.35), c + Vector2(s * 0.45, -s * 0.35), col, w, true)
		"crown":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.9, s * 0.6), c + Vector2(-s * 0.9, -s * 0.5),
				c + Vector2(-s * 0.45, 0), c + Vector2(0, -s * 0.8), c + Vector2(s * 0.45, 0), c + Vector2(s * 0.9, -s * 0.5),
				c + Vector2(s * 0.9, s * 0.6)]), col)
		"medal":
			ci.draw_circle(c + Vector2(0, s * 0.2), s * 0.6, col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.5, -s), c + Vector2(-s * 0.1, -s),
				c + Vector2(0, -s * 0.35), c + Vector2(-s * 0.3, -s * 0.3)]), col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(s * 0.1, -s), c + Vector2(s * 0.5, -s),
				c + Vector2(s * 0.3, -s * 0.3), c + Vector2(0, -s * 0.35)]), col)
		"sword":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.15, s * 0.35), c + Vector2(s * 0.75, -s * 0.75),
				c + Vector2(s * 0.95, -s * 0.95), c + Vector2(s * 0.85, -s * 0.65), c + Vector2(-s * 0.05, s * 0.45)]), col)
			ci.draw_line(c + Vector2(-s * 0.45, s * 0.05), c + Vector2(s * 0.15, s * 0.65), col, w * 1.2, true)
			ci.draw_line(c + Vector2(-s * 0.15, s * 0.45), c + Vector2(-s * 0.7, s * 1.0), col, w * 1.4, true)
		"crack":
			ci.draw_polyline(PackedVector2Array([c + Vector2(-s * 0.3, -s), c + Vector2(s * 0.15, -s * 0.3),
				c + Vector2(-s * 0.2, s * 0.1), c + Vector2(s * 0.3, s * 0.95)]), col, w * 1.4, true)
			ci.draw_line(c + Vector2(s * 0.15, -s * 0.3), c + Vector2(s * 0.7, -s * 0.45), col, w, true)
			ci.draw_line(c + Vector2(-s * 0.2, s * 0.1), c + Vector2(-s * 0.75, s * 0.3), col, w, true)
		"shield":
			glyph(ci, "charm", c, s, col)
		"phoenix":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s * 0.2), c + Vector2(s, -s * 0.9),
				c + Vector2(s * 0.6, s * 0.1), c + Vector2(0, s * 0.95), c + Vector2(-s * 0.6, s * 0.1), c + Vector2(-s, -s * 0.9)]), col)
		"up":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -s), c + Vector2(s * 0.8, 0), c + Vector2(s * 0.3, 0),
				c + Vector2(s * 0.3, s * 0.9), c + Vector2(-s * 0.3, s * 0.9), c + Vector2(-s * 0.3, 0), c + Vector2(-s * 0.8, 0)]), col)
		"coin":
			ci.draw_circle(c, s * 0.85, col)
			ci.draw_circle(c, s * 0.6, Color(col.r * 0.8, col.g * 0.7, col.b * 0.4, col.a))
			ci.draw_rect(Rect2(c + Vector2(-s * 0.1, -s * 0.4), Vector2(s * 0.2, s * 0.8)), col)
		"bag":
			ci.draw_circle(c + Vector2(0, s * 0.2), s * 0.75, col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.35, -s * 0.5), c + Vector2(s * 0.35, -s * 0.5),
				c + Vector2(s * 0.55, -s * 0.95), c + Vector2(-s * 0.55, -s * 0.95)]), col)
		"scrap":
			var pts := PackedVector2Array()
			for i in range(7):
				var rr := s * (1.0 if i % 2 == 0 else 0.6)
				pts.append(c + Vector2.from_angle(i * TAU / 7.0 + 0.3) * rr)
			ci.draw_colored_polygon(pts, col)
		"infinity":
			ci.draw_arc(c + Vector2(-s * 0.45, 0), s * 0.42, 0, TAU, 16, col, w * 1.2, true)
			ci.draw_arc(c + Vector2(s * 0.45, 0), s * 0.42, 0, TAU, 16, col, w * 1.2, true)
		"empty":
			ci.draw_arc(c, s * 0.8, 0, TAU, 20, col, w, true)
			ci.draw_line(c + Vector2(-s * 0.55, s * 0.55), c + Vector2(s * 0.55, -s * 0.55), col, w, true)
		"clock":
			ci.draw_arc(c, s * 0.85, 0, TAU, 24, col, w * 1.2, true)
			ci.draw_line(c, c + Vector2(0, -s * 0.55), col, w, true)
			ci.draw_line(c, c + Vector2(s * 0.4, s * 0.15), col, w, true)
		"gem":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 0.85, -s * 0.25), c + Vector2(-s * 0.45, -s * 0.75),
				c + Vector2(s * 0.45, -s * 0.75), c + Vector2(s * 0.85, -s * 0.25), c + Vector2(0, s * 0.9)]), col)
			ci.draw_line(c + Vector2(-s * 0.85, -s * 0.25), c + Vector2(s * 0.85, -s * 0.25), Color(1, 1, 1, 0.5 * col.a), w * 0.6, true)
		_:
			_star(ci, c, s, col)


static func _star(ci: CanvasItem, c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(10):
		var rr := r if i % 2 == 0 else r * 0.45
		pts.append(c + Vector2.from_angle(-PI / 2 + i * PI / 5) * rr)
	ci.draw_colored_polygon(pts, col)


## 별(보너스 목표) 아이콘: filled면 채움, 아니면 테두리
static func star(ci: CanvasItem, c: Vector2, r: float, filled: bool, col: Color = Color(1.0, 0.84, 0.32)) -> void:
	var pts := PackedVector2Array()
	for i in range(10):
		var rr := r if i % 2 == 0 else r * 0.45
		pts.append(c + Vector2.from_angle(-PI / 2 + i * PI / 5) * rr)
	if filled:
		ci.draw_colored_polygon(pts, col)
	var o := pts.duplicate()
	o.append(pts[0])
	ci.draw_polyline(o, col if not filled else col.darkened(0.35), 1.5, true)
