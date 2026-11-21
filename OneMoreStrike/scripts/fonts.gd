## 게임에 포함된 글꼴(SIL OFL): Noto Sans KR(본문), Black Han Sans(제목).
## 시스템 글꼴에 의존하지 않으므로 어느 Mac(추후 Windows)에서도 같은 모양으로 보인다.
class_name Fonts
extends RefCounted

static var _cache: Dictionary = {}


static func body() -> Font:
	return _load_font("body")


static func bold() -> Font:
	return _load_font("bold")


static func title() -> Font:
	return _load_font("title")


static func clear_cache() -> void:
	_cache.clear()


static func _load_font(kind: String) -> Font:
	if _cache.has(kind):
		return _cache[kind]
	var noto: FontFile = load("res://fonts/NotoSansKR-Variable.ttf")
	var f: Font
	if kind == "title":
		var bhs: FontFile = load("res://fonts/BlackHanSans-Regular.ttf")
		var tv := FontVariation.new()
		tv.base_font = bhs
		tv.fallbacks = [noto]
		f = tv
	else:
		var v := FontVariation.new()
		v.base_font = noto
		# 가변 글꼴 축은 정수 태그로 지정해야 적용된다 ("wght" 문자열 키는 무시되어 가장 얇은 100으로 그려짐)
		var wght := TextServerManager.get_primary_interface().name_to_tag("wght")
		v.variation_opentype = {wght: 470 if kind == "body" else 760}
		f = v
	_cache[kind] = f
	return f


## 외곽선 포함 텍스트. align이 CENTER면 pos.x를 중심으로 본다.
static func text(ci: CanvasItem, font: Font, pos: Vector2, s: String, size: int, color: Color,
		align: int = HORIZONTAL_ALIGNMENT_LEFT, outline: int = 0, outline_color: Color = Color(0, 0, 0, 0.85)) -> void:
	var x := pos.x
	var w := -1.0
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		x -= 1200.0
		w = 2400.0
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		x -= 2400.0
		w = 2400.0
	if outline > 0:
		ci.draw_string_outline(font, Vector2(x, pos.y), s, align, w, size, outline, outline_color)
	ci.draw_string(font, Vector2(x, pos.y), s, align, w, size, color)


static func width(font: Font, s: String, size: int) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## 줄바꿈 텍스트 (\n 및 자동 줄바꿈). max_lines > 0이면 그 줄 수까지만 그리고 마지막 줄 끝을 …로 줄인다.
static func para(ci: CanvasItem, font: Font, pos: Vector2, s: String, size: int, color: Color, w: float,
		align: int = HORIZONTAL_ALIGNMENT_LEFT, line_gap: float = 6.0, max_lines: int = 0) -> float:
	var y := pos.y
	var all := PackedStringArray()
	for raw_line in s.split("\n"):
		all.append_array(_wrap(font, raw_line, size, w))
	if max_lines > 0 and all.size() > max_lines:
		all.resize(max_lines)
		var last := all[max_lines - 1]
		while last.length() > 1 and width(font, last + "…", size) > w:
			last = last.substr(0, last.length() - 1)
		all[max_lines - 1] = last + "…"
	for ln in all:
		ci.draw_string(font, Vector2(pos.x, y), ln, align, w, size, color)
		y += size + line_gap
	return y


## 줄바꿈했을 때의 줄 수
static func line_count(font: Font, s: String, size: int, w: float) -> int:
	var n := 0
	for raw_line in s.split("\n"):
		n += _wrap(font, raw_line, size, w).size()
	return n


static func _wrap(font: Font, s: String, size: int, w: float) -> PackedStringArray:
	var out := PackedStringArray()
	if width(font, s, size) <= w:
		out.append(s)
		return out
	var words := s.split(" ")
	var cur := ""
	for word in words:
		var trial := word if cur == "" else cur + " " + word
		if width(font, trial, size) <= w or cur == "":
			cur = trial
		else:
			out.append(cur)
			cur = word
	if cur != "":
		out.append(cur)
	return out
