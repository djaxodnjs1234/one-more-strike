## 유물 아이콘 만들기: assets/relics_src/<id>.svg (game-icons.net, CC BY 3.0, 흰 실루엣)을
## 색 그라데이션 + 입체 테두리 + 검은 외곽선 + 그림자를 입힌 PNG(assets/relics/<id>.png)로 굽는다.
## 색은 Icons.TOOL_COLOR를 쓴다. 실행: godot --headless --path . -s res://tools/gen_relic_icons.gd
extends SceneTree

const SIZE := 160          # 결과 크기 (px)
const PAD := 14            # 외곽선·그림자가 들어갈 여백
const OUTLINE := 5         # 검은 외곽선 두께
const BEVEL := 3           # 밝은/어두운 테두리 두께
const SHADOW := Vector2i(3, 5)


func _init() -> void:
	var src := ProjectSettings.globalize_path("res://assets/relics_src/")
	var dst := ProjectSettings.globalize_path("res://assets/relics/")
	DirAccess.make_dir_recursive_absolute(dst)
	var n := 0
	for id in Balance.TOOL_IDS:
		var svg := FileAccess.get_file_as_string(src + id + ".svg")
		if svg == "":
			push_error("없음: " + id)
			continue
		var img := Image.new()
		var inner := SIZE - PAD * 2
		var err := img.load_svg_from_string(svg, inner / 512.0)
		if err != OK:
			push_error("SVG 읽기 실패: " + id)
			continue
		img.convert(Image.FORMAT_RGBA8)
		var out := _style(img, Icons.tool_color(id))
		out.save_png(dst + id + ".png")
		n += 1
	print("유물 아이콘 %d개 저장" % n)
	quit()


## 실루엣(알파) → 그림 한 장
func _style(src: Image, base: Color) -> Image:
	var w := SIZE
	var mask := PackedFloat32Array()
	mask.resize(w * w)
	for y in range(src.get_height()):
		for x in range(src.get_width()):
			mask[(y + PAD) * w + x + PAD] = src.get_pixel(x, y).a
	var outline := _dilate(mask, w, OUTLINE)
	var out := Image.create(w, w, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var ink := Color(0.07, 0.045, 0.035)
	var top := base.lightened(0.5)
	var bottom := base.darkened(0.38)
	for y in range(w):
		for x in range(w):
			# 그림자 (오른쪽 아래로 밀린 외곽선)
			var sx := x - SHADOW.x
			var sy := y - SHADOW.y
			var sh := 0.0
			if sx >= 0 and sy >= 0 and sx < w and sy < w:
				sh = outline[sy * w + sx] * 0.45
			var c := Color(0, 0, 0, sh)
			# 외곽선
			var o := outline[y * w + x]
			if o > 0.0:
				c = _over(c, Color(ink.r, ink.g, ink.b, o))
			# 몸통: 위는 밝고 아래는 어두운 그라데이션 + 왼쪽 위 밝은 테, 오른쪽 아래 어두운 테
			var m := mask[y * w + x]
			if m > 0.0:
				var k := clampf(float(y - PAD) / float(w - PAD * 2), 0.0, 1.0)
				var body := top.lerp(base, clampf(k * 1.6, 0.0, 1.0)).lerp(bottom, clampf((k - 0.55) * 2.2, 0.0, 1.0))
				var lit := 1.0 - _at(mask, w, x - BEVEL, y - BEVEL)
				var dark := 1.0 - _at(mask, w, x + BEVEL, y + BEVEL)
				body = body.lerp(Color(1, 0.97, 0.9), lit * 0.55)
				body = body.lerp(ink, dark * 0.45)
				c = _over(c, Color(body.r, body.g, body.b, m))
			out.set_pixel(x, y, c)
	return out


func _at(mask: PackedFloat32Array, w: int, x: int, y: int) -> float:
	if x < 0 or y < 0 or x >= w or y >= w:
		return 0.0
	return mask[y * w + x]


## 원형으로 r픽셀 넓힌다 (가장자리는 부드럽게)
func _dilate(mask: PackedFloat32Array, w: int, r: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(w * w)
	var offs: Array = []
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var d := sqrt(float(dx * dx + dy * dy))
			if d <= r + 0.5:
				offs.append(Vector3(dx, dy, clampf(r + 0.5 - d, 0.0, 1.0)))
	for y in range(w):
		for x in range(w):
			var best := 0.0
			for o: Vector3 in offs:
				var v: float = _at(mask, w, x + int(o.x), y + int(o.y)) * o.z
				if v > best:
					best = v
					if best >= 1.0:
						break
			out[y * w + x] = best
	return out


func _over(dst: Color, src: Color) -> Color:
	var a := src.a + dst.a * (1.0 - src.a)
	if a <= 0.0:
		return Color(0, 0, 0, 0)
	var rgb := (Color(src.r, src.g, src.b) * src.a + Color(dst.r, dst.g, dst.b) * dst.a * (1.0 - src.a)) / a
	return Color(rgb.r, rgb.g, rgb.b, a)
