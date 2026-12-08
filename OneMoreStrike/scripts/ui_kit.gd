## HUD 공용 그리기 도구: 색, 패널, 글자, 메뉴, 아이콘, 장치별 버튼 그림, 마우스 영역 등록.
## Hud(hud.gd)가 이 클래스를 상속해 화면별 내용을 그린다.
class_name UiKit
extends Control

const C_PANEL := Color(0.065, 0.05, 0.045, 0.93)
const C_BORDER := Color(0.36, 0.25, 0.16)
const C_TEXT := Color(0.95, 0.91, 0.85)
const C_MUTED := Color(0.68, 0.62, 0.56)
const C_DIM := Color(0.45, 0.41, 0.37)
const C_ACCENT := Color(1.0, 0.72, 0.3)
const C_GOOD := Color(0.56, 0.93, 0.62)
const C_BAD := Color(1.0, 0.45, 0.38)
const C_STAR := Color(1.0, 0.84, 0.32)
const C_COLD := Color(0.36, 0.6, 0.95)
const C_WARM := Color(0.92, 0.66, 0.24)
const C_HOT := Color(0.96, 0.3, 0.18)
const OUT_COL := {
	"great": Color(1.0, 0.82, 0.3), "success": Color(0.42, 0.84, 0.56),
	"hold": Color(0.6, 0.65, 0.74), "break": Color(0.95, 0.32, 0.28),
}

var main: Main = null
var regions: Array = []
var t := 0.0
var _sb := StyleBoxFlat.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS   # 줄여 그리는 그림(유물·나무 틀)이 깨끗하게


func region_at(pos: Vector2) -> Dictionary:
	for i in range(regions.size() - 1, -1, -1):
		var r: Dictionary = regions[i]
		if (r["rect"] as Rect2).has_point(pos):
			return r
	return {}


func _reg(rect: Rect2, kind: String, index: int, dir: int = 0) -> void:
	regions.append({"rect": rect, "kind": kind, "index": index, "dir": dir})


# ─── 기본 도형·글자 ───────────────────────────────────────────
func _panel(r: Rect2, fill: Color = C_PANEL, border: Color = C_BORDER, radius: int = 10, bw: int = 2) -> void:
	_sb.bg_color = fill
	_sb.border_color = border
	_sb.set_border_width_all(bw)
	_sb.set_corner_radius_all(radius)
	_sb.anti_aliasing = true
	draw_style_box(_sb, r)


# ─── 나무 틀 (Kenney "UI Pack - Adventure", CC0) ──────────────────
# 텍스처는 2배 크기(128px)라 절반으로 줄여 그린다. 틀 가운데는 비어 있어 아래 채움색이 보인다.
const FRAME_TEX := {
	"metal": ["res://assets/ui/panel_border_brown.png", 40],         # 모서리에 쇠 장식
	"wood": ["res://assets/ui/panel_border_brown_detail.png", 30],   # 나무만
}
const FRAME_SCALE := 0.5
const TINT_WOOD := Color(0.62, 0.52, 0.44)      # 평소: 어두운 나무
const TINT_FOCUS := Color(1.45, 1.3, 1.05)      # 고른 것: 밝은 금빛 나무
const TINT_DIM := Color(0.46, 0.41, 0.38)
const TINT_STAR := Color(1.4, 1.45, 0.95)
const TINT_BAD := Color(1.25, 0.62, 0.52)
const TINT_GOOD := Color(0.85, 1.3, 0.85)
var _frames := {}


## 나무 틀만 그린다 (채움은 따로)
func _wood(r: Rect2, kind: String = "wood", tint: Color = TINT_WOOD) -> void:
	var m: int = FRAME_TEX[kind][1]
	if r.size.x < m * FRAME_SCALE * 2.0 or r.size.y < m * FRAME_SCALE * 2.0:
		return
	var sb: StyleBoxTexture = _frames.get(kind)
	if sb == null:
		sb = StyleBoxTexture.new()
		sb.texture = load(FRAME_TEX[kind][0])
		sb.set_texture_margin_all(m)
		sb.draw_center = false
		_frames[kind] = sb
	sb.modulate_color = tint
	var rr := r.grow(2) if kind == "metal" else r     # 쇠 장식 틀은 바깥에 빈 여백이 있다
	draw_set_transform(rr.position, 0.0, Vector2(FRAME_SCALE, FRAME_SCALE))
	draw_style_box(sb, Rect2(Vector2.ZERO, rr.size / FRAME_SCALE))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## 채움 + 나무 틀
func _framed(r: Rect2, fill: Color = C_PANEL, kind: String = "wood", tint: Color = TINT_WOOD) -> void:
	_panel(r.grow(-3), fill, Color(0, 0, 0, 0), 6, 0)
	_wood(r, kind, tint)


func _txt(pos: Vector2, s: String, size: int, color: Color = C_TEXT, align: int = HORIZONTAL_ALIGNMENT_LEFT,
		font: Font = null, outline: int = 0) -> void:
	Fonts.text(self, font if font else Fonts.body(), pos, s, size, color, align, outline)


func _bold(pos: Vector2, s: String, size: int, color: Color = C_TEXT, align: int = HORIZONTAL_ALIGNMENT_LEFT, outline: int = 0) -> void:
	Fonts.text(self, Fonts.bold(), pos, s, size, color, align, outline)


func _ttl(pos: Vector2, s: String, size: int, color: Color = C_ACCENT, align: int = HORIZONTAL_ALIGNMENT_LEFT, outline: int = 0) -> void:
	Fonts.text(self, Fonts.title(), pos, s, size, color, align, outline)


## 폭에 맞게 글자 크기를 줄인다 (영어처럼 길어지는 번역 대비)
func _fit(font: Font, s: String, size: int, max_w: float, min_size: int = 10) -> int:
	var sz := size
	while sz > min_size and Fonts.width(font, s, sz) > max_w:
		sz -= 1
	return sz


func _txt_fit(pos: Vector2, s: String, size: int, max_w: float, color: Color = C_TEXT, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	_txt(pos, s, _fit(Fonts.body(), s, size, max_w), color, align)


func _bold_fit(pos: Vector2, s: String, size: int, max_w: float, color: Color = C_TEXT, align: int = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	_bold(pos, s, _fit(Fonts.bold(), s, size, max_w), color, align)


func _ttl_fit(pos: Vector2, s: String, size: int, max_w: float, color: Color = C_ACCENT, align: int = HORIZONTAL_ALIGNMENT_LEFT, outline: int = 0) -> void:
	_ttl(pos, s, _fit(Fonts.title(), s, size, max_w), color, align, outline)


func _n(v: int) -> String:
	return Loc.num(v)


func _g(v: int) -> String:
	return Loc.gold(v)


func _dim(alpha: float = 0.6) -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.01, 0.008, 0.008, alpha))


func _divider(x0: float, x1: float, y: float) -> void:
	draw_line(Vector2(x0, y), Vector2(x1, y), Color(C_BORDER.r, C_BORDER.g, C_BORDER.b, 0.7), 1.0)


func _modal(r: Rect2, dim_alpha: float = 0.6) -> void:
	_dim(dim_alpha)
	_panel(r.grow(6), Color(0, 0, 0, 0.4), Color(0, 0, 0, 0), 16, 0)
	_framed(r, Color(0.075, 0.057, 0.05, 0.98), "metal")


func _arrow(c: Vector2, d: int, col: Color) -> void:
	var s := 7.0
	draw_colored_polygon(PackedVector2Array([c + Vector2(s * d, 0), c + Vector2(-s * d, -s), c + Vector2(-s * d, s)]), col)


func _play_triangle(c: Vector2, col: Color) -> void:
	var bob := sin(t * 6.0) * 2.0
	draw_colored_polygon(PackedVector2Array([c + Vector2(6 + bob, 0), c + Vector2(-5 + bob, -7), c + Vector2(-5 + bob, 7)]), col)


func _focus_box(r: Rect2, focused: bool, enabled: bool = true, radius: int = 8) -> void:
	if focused:
		_framed(r, Color(0.22, 0.14, 0.08, 0.95), "wood", TINT_FOCUS if enabled else TINT_DIM.lightened(0.3))
	else:
		_framed(r, Color(0.08, 0.06, 0.05, 0.85), "wood", TINT_WOOD.darkened(0.1))


## 세로 메뉴. 조절 항목은 ◀ ▶ 영역도 등록한다.
func _menu_list(items: Array, cx: float, y: float, w: float, h: float, label_size: int = 22) -> void:
	for i in range(items.size()):
		var it: Dictionary = items[i]
		var r := Rect2(cx - w * 0.5, y + i * h, w, h - 8)
		var focused: bool = i == main.menu_index
		var enabled: bool = it.get("enabled", true)
		_focus_box(r, focused, enabled)
		if focused:
			_play_triangle(Vector2(r.position.x + 18, r.get_center().y), C_ACCENT)
		var col := C_TEXT if enabled else C_DIM
		if it.has("value"):
			_bold_fit(Vector2(r.position.x + 38, r.get_center().y + 8), it["label"], label_size - 2, w - 230, col)
			_draw_value(r, it, focused)
		else:
			var lbl: String = it["label"]
			_bold_fit(Vector2(r.get_center().x, r.get_center().y + 8), lbl, label_size, w - 60, col, HORIZONTAL_ALIGNMENT_CENTER)
			if it.get("locked", false):
				_lock_icon(Vector2(r.end.x - 26, r.get_center().y), C_DIM)
		_reg(r, "menu", i)
		if it.get("adjust", false):
			_reg(Rect2(r.end.x - 170, r.position.y, 40, r.size.y), "adjust", i, -1)
			_reg(Rect2(r.end.x - 40, r.position.y, 40, r.size.y), "adjust", i, 1)


func _draw_value(r: Rect2, it: Dictionary, focused: bool) -> void:
	var vx := r.end.x - 85
	var cy := r.get_center().y
	var acol := C_ACCENT if focused else C_DIM
	_arrow(Vector2(r.end.x - 150, cy), -1, acol)
	_arrow(Vector2(r.end.x - 20, cy), 1, acol)
	if it.has("bar"):
		var v: int = it["bar"]
		for k in range(10):
			var cell := Rect2(vx - 50 + k * 10, cy - 8, 8, 16)
			draw_rect(cell, C_ACCENT if k < v else Color(0.25, 0.2, 0.16))
		_txt(Vector2(r.end.x - 166, cy + 6), it["value"], 15, C_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		_bold_fit(Vector2(vx, cy + 8), it["value"], 20, 100, C_TEXT if it.get("enabled", true) else C_DIM, HORIZONTAL_ALIGNMENT_CENTER)


func _menu_horizontal(items: Array, cx: float, y: float, w: float, h: float) -> void:
	var total := items.size() * w + (items.size() - 1) * 20.0
	for i in range(items.size()):
		var r := Rect2(cx - total * 0.5 + i * (w + 20), y, w, h)
		var focused: bool = i == main.menu_index
		_focus_box(r, focused)
		_bold_fit(Vector2(r.get_center().x, r.get_center().y + 8), items[i]["label"], 21, w - 24, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		_reg(r, "menu", i)


func _lock_icon(c: Vector2, col: Color) -> void:
	draw_rect(Rect2(c - Vector2(7, 2), Vector2(14, 11)), col)
	draw_arc(c + Vector2(0, -2), 5.0, PI, TAU, 10, col, 2.2, true)


func _coin_icon(c: Vector2, r: float) -> void:
	draw_circle(c, r, Color(0.85, 0.62, 0.18))
	draw_circle(c, r * 0.72, Color(1.0, 0.82, 0.36))
	draw_rect(Rect2(c + Vector2(-1.5, -r * 0.45), Vector2(3, r * 0.9)), Color(0.8, 0.56, 0.15))


func _scrap_icon(c: Vector2, r: float) -> void:
	var pts := PackedVector2Array()
	for i in range(7):
		var rr := r * (1.0 if i % 2 == 0 else 0.62)
		pts.append(c + Vector2.from_angle(i * TAU / 7.0 + 0.3) * rr)
	draw_colored_polygon(pts, Color(0.55, 0.57, 0.6))
	draw_circle(c, r * 0.3, Color(0.3, 0.3, 0.33))


## 보너스 목표 상태 아이콘: done/ok = 채운 별, pending = 빈 별, fail = X
func _obj_icon(c: Vector2, state: String, r: float = 8.0) -> void:
	match state:
		"done", "ok":
			Icons.star(self, c, r, true, C_STAR if state == "done" else C_STAR.lerp(C_GOOD, 0.35))
		"fail":
			draw_line(c + Vector2(-r * 0.7, -r * 0.7), c + Vector2(r * 0.7, r * 0.7), C_BAD, 2.5, true)
			draw_line(c + Vector2(r * 0.7, -r * 0.7), c + Vector2(-r * 0.7, r * 0.7), C_BAD, 2.5, true)
		_:
			Icons.star(self, c, r, false, C_DIM.lightened(0.25))


func _obj_color(state: String) -> Color:
	match state:
		"done":
			return C_STAR
		"ok":
			return C_GOOD
		"fail":
			return C_BAD.lerp(C_DIM, 0.3)
	return C_MUTED


# ─── 장치별 버튼 그림 ─────────────────────────────────────────
func _is_pad() -> bool:
	return main.device_style in ["xbox", "ps", "nintendo", "generic"]


func _glyph_width(action: String) -> float:
	if action == "":
		return 0.0
	if _is_pad():
		if action == "pause":
			return 46.0
		return 28.0
	if main.device_style == "mouse" and action in ["confirm", "back", "nav_h", "nav_v"]:
		return 22.0
	var lbl := _key_label(action)
	return maxf(28.0, Fonts.width(Fonts.bold(), lbl, 13) + 16.0)


func _key_label(action: String) -> String:
	return {"confirm": "Space", "back": "Esc", "power": "Q", "deliver": "E", "pause": "P", "nav_h": "← →", "nav_v": "↑ ↓"}.get(action, action)


## 버튼 그림: 마지막 입력 장치에 맞춘다. (Xbox 글자·색 / PS 도형 / Nintendo 글자 / 일반 패드 위치 / 키캡 / 마우스)
func _glyph(c: Vector2, action: String, small: bool) -> void:
	var r := 12.0 if small else 13.0
	var style: String = main.device_style
	if _is_pad():
		if action in ["nav_h", "nav_v"]:
			_dpad(c, action == "nav_h", r)
			return
		if action == "pause":
			_panel(Rect2(c - Vector2(22, 11), Vector2(44, 22)), Color(0.2, 0.2, 0.22), Color(0.5, 0.5, 0.55), 11, 1)
			draw_line(c + Vector2(-7, -4), c + Vector2(7, -4), C_TEXT, 2.0)
			draw_line(c + Vector2(-7, 0), c + Vector2(7, 0), C_TEXT, 2.0)
			draw_line(c + Vector2(-7, 4), c + Vector2(7, 4), C_TEXT, 2.0)
			return
		draw_circle(c, r + 1.5, Color(0, 0, 0, 0.6))
		draw_circle(c, r, Color(0.16, 0.16, 0.18))
		match style:
			"xbox":
				var xl := {"confirm": ["A", Color(0.45, 0.85, 0.35)], "back": ["B", Color(0.95, 0.35, 0.3)], "power": ["X", Color(0.35, 0.6, 1.0)], "deliver": ["Y", Color(1.0, 0.85, 0.25)]}
				if xl.has(action):
					_bold(c + Vector2(0, 6), xl[action][0], 16, xl[action][1], HORIZONTAL_ALIGNMENT_CENTER)
			"ps":
				var s := r * 0.48
				match action:
					"confirm":
						var bc := Color(0.5, 0.7, 1.0)
						draw_line(c + Vector2(-s, -s), c + Vector2(s, s), bc, 2.5, true)
						draw_line(c + Vector2(s, -s), c + Vector2(-s, s), bc, 2.5, true)
					"back":
						draw_arc(c, s * 1.1, 0, TAU, 20, Color(1.0, 0.4, 0.4), 2.5, true)
					"power":
						draw_rect(Rect2(c - Vector2(s, s), Vector2(s * 2, s * 2)), Color(1.0, 0.5, 0.85), false, 2.5)
					"deliver":
						draw_polyline(PackedVector2Array([c + Vector2(0, -s * 1.2), c + Vector2(s * 1.1, s * 0.8), c + Vector2(-s * 1.1, s * 0.8), c + Vector2(0, -s * 1.2)]), Color(0.4, 0.9, 0.7), 2.5, true)
			"nintendo":
				var nl := {"confirm": "B", "back": "A", "power": "Y", "deliver": "X"}
				if nl.has(action):
					_bold(c + Vector2(0, 6), nl[action], 16, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
			_:
				# 일반 패드: 네 버튼 중 위치를 표시 (아래=선택, 오른쪽=뒤로, 왼쪽, 위)
				var pos := {"confirm": Vector2(0, 1), "back": Vector2(1, 0), "power": Vector2(-1, 0), "deliver": Vector2(0, -1)}
				for k in pos:
					var p: Vector2 = c + pos[k] * r * 0.52
					draw_circle(p, r * 0.26, C_TEXT if k == action else Color(0.4, 0.4, 0.45))
		return
	if style == "mouse" and action in ["confirm", "back", "nav_h", "nav_v"]:
		_mouse_icon(c, action)
		return
	var lbl := _key_label(action)
	var w := _glyph_width(action)
	var kr := Rect2(c.x - w * 0.5, c.y - 13, w, 26)
	_panel(kr, Color(0.85, 0.82, 0.76), Color(0.4, 0.37, 0.33), 5, 1)
	draw_rect(Rect2(kr.position.x + 2, kr.end.y - 5, kr.size.x - 4, 3), Color(0.6, 0.57, 0.52))
	_bold(Vector2(c.x, c.y + 5), lbl, 13, Color(0.12, 0.1, 0.08), HORIZONTAL_ALIGNMENT_CENTER)


func _dpad(c: Vector2, horizontal: bool, r: float) -> void:
	var a := r * 0.38
	var b := r * 1.05
	var base := Color(0.3, 0.3, 0.33)
	draw_rect(Rect2(c.x - a, c.y - b, a * 2, b * 2), base)
	draw_rect(Rect2(c.x - b, c.y - a, b * 2, a * 2), base)
	var hi := C_TEXT
	if horizontal:
		draw_rect(Rect2(c.x - b, c.y - a, a * 1.6, a * 2), hi)
		draw_rect(Rect2(c.x + b - a * 1.6, c.y - a, a * 1.6, a * 2), hi)
	else:
		draw_rect(Rect2(c.x - a, c.y - b, a * 2, a * 1.6), hi)
		draw_rect(Rect2(c.x - a, c.y + b - a * 1.6, a * 2, a * 1.6), hi)


func _mouse_icon(c: Vector2, action: String) -> void:
	var body := Rect2(c - Vector2(9, 12), Vector2(18, 24))
	_panel(body, Color(0.85, 0.82, 0.76), Color(0.35, 0.33, 0.3), 8, 1)
	draw_line(Vector2(c.x, body.position.y + 1), Vector2(c.x, c.y - 2), Color(0.35, 0.33, 0.3), 1.0)
	draw_line(Vector2(body.position.x + 1, c.y - 2), Vector2(body.end.x - 1, c.y - 2), Color(0.35, 0.33, 0.3), 1.0)
	if action == "confirm":
		draw_rect(Rect2(body.position.x + 2, body.position.y + 2, 6, 8), C_ACCENT)
	elif action == "back":
		draw_rect(Rect2(c.x + 1, body.position.y + 2, 6, 8), C_ACCENT)
	else:
		draw_circle(Vector2(c.x, c.y + 5), 2.5, Color(0.3, 0.3, 0.3))


func _pad_icon(c: Vector2, col: Color, scl: float) -> void:
	var w := 34.0 * scl
	var h := 20.0 * scl
	_panel(Rect2(c - Vector2(w * 0.5, h * 0.5), Vector2(w, h)), Color(col.r, col.g, col.b, 0.25), col, int(9 * scl), 2)
	draw_circle(c + Vector2(-w * 0.22, 0), 2.5 * scl, col)
	draw_circle(c + Vector2(w * 0.22, -2 * scl), 1.8 * scl, col)
	draw_circle(c + Vector2(w * 0.3, 2 * scl), 1.8 * scl, col)


func _fmt_time(sec: float) -> String:
	var s := int(sec)
	return Loc.t("fmt.time", {"m": s / 60, "s": "%02d" % (s % 60)})
