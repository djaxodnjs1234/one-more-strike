## 대장간 장면: 벽·화로·작업대·모루·검·망치·불꽃·결과 연출.
## 레이어: 배경(this) → 화로 빛(가산) → 본체(Fore) → 불꽃·빛(가산 Add) → 결과 문구(Top)
class_name ForgeView
extends Node2D

signal strike_finished
signal impact

const ANVIL_TOP := 372.0
const SWORD_POS := Vector2(520, 360)
const IMPACT := Vector2(690, 350)
const HAMMER_PIVOT := Vector2(930, 470)
const HAMMER_LEN := 270.0
const A_REST := deg_to_rad(-115.0)
const A_WIND := deg_to_rad(-98.0)
const A_HIT := deg_to_rad(-147.0)
const FURNACE_C := Vector2(640, 236)
const BUCKET := Vector2(372, 404)
const TITLE_SWORD := Vector2(330, 372)
const TITLE_ROT := -0.21
const TITLE_SCALE := 1.22
const DURATIONS := {"great": 1.15, "success": 0.62, "hold": 0.56, "break": 1.3, "guarded": 1.05}

var main: Node = null
var title_mode := false
var time := 0.0

var _fore: Node2D
var _add: Node2D
var _top: Node2D
var _glow_tex: GradientTexture2D
var _bricks: Array = []
var _planks: Array = []
var _coals: Array = []

var particles: Array = []
var shards: Array = []
var puffs: Array = []
var popups: Array = []
var rings: Array = []

var shake := 0.0
var flash := 0.0
var flash_color := Color.WHITE
var vis_heat := 40.0
var sword_alpha := 1.0
var sword_offset := Vector2.ZERO
var sword_hidden := false
var _drawn_type := "iron"
var _drawn_level := 0

var _anim_active := false
var _anim_t := 0.0
var _anim_dur := 0.6
var _anim_speed := 1.0
var _anim_result: Dictionary = {}
var _impact_done := false
var _reveal_done := false
var _intro_t := -1.0
var _deliver_t := -1.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 90210
	_glow_tex = _make_radial()
	_build_backdrop()
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_fore = Node2D.new()
	_fore.name = "Fore"
	add_child(_fore)
	_fore.draw.connect(_draw_fore)
	_add = Node2D.new()
	_add.name = "Add"
	_add.material = add_mat
	add_child(_add)
	_add.draw.connect(_draw_add)
	_top = Node2D.new()
	_top.name = "Top"
	add_child(_top)
	_top.draw.connect(_draw_top)


func _make_radial() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.42))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 256
	t.height = 256
	return t


func _build_backdrop() -> void:
	var y := 0.0
	var row := 0
	while y < 440.0:
		var h := 44.0 + _rng.randf_range(-3, 3)
		var x := -60.0 if row % 2 == 0 else -10.0
		while x < 1300.0:
			var w := _rng.randf_range(84, 140)
			var shade := _rng.randf_range(-0.018, 0.018)
			_bricks.append({"r": Rect2(x + 2, y + 2, w - 4, h - 4), "s": shade})
			x += w
		y += h
		row += 1
	for i in range(4):
		_planks.append({"y": 432.0 + i * 74.0, "s": _rng.randf_range(-0.02, 0.02), "grain": _rng.randi()})
	for i in range(14):
		_coals.append(Vector2(_rng.randf_range(566, 714), _rng.randf_range(296, 316)))


func reset() -> void:
	particles.clear()
	shards.clear()
	puffs.clear()
	popups.clear()
	rings.clear()
	shake = 0.0
	flash = 0.0
	_anim_active = false
	_intro_t = -1.0
	_deliver_t = -1.0
	sword_hidden = false
	sword_alpha = 1.0
	sword_offset = Vector2.ZERO


func is_animating() -> bool:
	return _anim_active


# ─── 외부에서 호출하는 연출 ─────────────────────────────────────
func play_strike(result: Dictionary, speed: float) -> void:
	_anim_result = result
	_anim_speed = maxf(speed, 0.1)
	var key: String = "guarded" if result.get("guarded", false) else String(result["outcome"])
	_anim_dur = DURATIONS.get(key, 0.6)
	_anim_t = 0.0
	_anim_active = true
	_impact_done = false
	_reveal_done = false
	_drawn_type = result.get("sword_id", _drawn_type)
	_drawn_level = int(result.get("from", 0))


func play_quench(from_heat: int, to_heat: int) -> void:
	for i in range(16):
		puffs.append({
			"p": SWORD_POS + Vector2(_rng.randf_range(0, 280), _rng.randf_range(-12, 6)),
			"v": Vector2(_rng.randf_range(-12, 12), _rng.randf_range(-70, -38)),
			"life": 0.0, "max": _rng.randf_range(0.9, 1.6), "r": _rng.randf_range(10, 22),
		})
	for i in range(8):
		puffs.append({
			"p": BUCKET + Vector2(_rng.randf_range(-30, 30), -18),
			"v": Vector2(_rng.randf_range(-8, 8), _rng.randf_range(-50, -30)),
			"life": 0.0, "max": _rng.randf_range(0.8, 1.3), "r": _rng.randf_range(8, 16),
		})
	_popup(Loc.t("pop.quench", {"from": from_heat, "to": to_heat}), "", "quench", 1.0)


func play_new_sword() -> void:
	_intro_t = 0.0
	sword_hidden = false
	vis_heat = 40.0


func play_deliver() -> void:
	_deliver_t = 0.0
	for i in range(36):
		var ang := _rng.randf_range(-PI * 0.95, -PI * 0.05)
		particles.append(_spark(SWORD_POS + Vector2(140, -10), Vector2.from_angle(ang) * _rng.randf_range(160, 420),
			Color(1.0, 0.82, 0.3), _rng.randf_range(0.7, 1.3), _rng.randf_range(3, 6), "coin"))


func popup_text(text: String, sub: String, kind: String, dur: float = 1.2) -> void:
	_popup(text, sub, kind, dur)


# ─── 갱신 ────────────────────────────────────────────────────
func _process(delta: float) -> void:
	time += delta
	var gs: GameState = main.state if main else null
	var target_heat := 40.0
	if gs and gs.has_sword():
		target_heat = gs.heat
		if not _anim_active:
			_drawn_type = gs.sword_id
			_drawn_level = gs.level
	elif gs and not gs.has_sword() and not _anim_active:
		sword_hidden = true
	if gs and gs.has_sword() and not _anim_active:
		sword_hidden = false
	vis_heat = lerpf(vis_heat, target_heat, clampf(delta * 3.0, 0.0, 1.0))

	if _anim_active:
		_step_anim(delta * _anim_speed)
	if _intro_t >= 0.0:
		_intro_t += delta * 2.6
		if _intro_t >= 1.0:
			_intro_t = -1.0
	if _deliver_t >= 0.0:
		_deliver_t += delta * 1.6
		if _deliver_t >= 1.0:
			_deliver_t = -1.0

	# 화로에서 피어오르는 불티
	if _rng.randf() < delta * (9.0 if title_mode else 5.0):
		var p := FURNACE_C + Vector2(_rng.randf_range(-70, 70), 70)
		particles.append(_spark(p, Vector2(_rng.randf_range(-18, 18), _rng.randf_range(-90, -40)),
			Color(1.0, 0.55, 0.2), _rng.randf_range(1.2, 2.6), _rng.randf_range(1.2, 2.4), "ember"))
	_step_particles(delta)

	shake = maxf(0.0, shake - delta * 28.0)
	flash = maxf(0.0, flash - delta * 2.6)
	var shake_on: bool = Settings.screen_shake if Settings else true
	if shake > 0.0 and shake_on:
		position = Vector2(_rng.randf_range(-shake, shake), _rng.randf_range(-shake, shake))
	else:
		position = Vector2.ZERO
	queue_redraw()
	_fore.queue_redraw()
	_add.queue_redraw()
	_top.queue_redraw()


func _step_anim(dt: float) -> void:
	_anim_t += dt
	var r := _anim_result
	if not _impact_done and _anim_t >= 0.2:
		_impact_done = true
		_on_impact()
	if not _reveal_done and _anim_t >= 0.27:
		_reveal_done = true
		_on_reveal(r)
	if _anim_t >= _anim_dur:
		_anim_active = false
		strike_finished.emit()


func _on_impact() -> void:
	Sfx.play("strike", 0.0, -3.0)
	if main:
		main.rumble("strike")
	shake = 7.0
	flash = 0.25
	flash_color = Color(1.0, 0.8, 0.5)
	for i in range(18):
		var ang := _rng.randf_range(-PI * 0.95, -PI * 0.05)
		particles.append(_spark(IMPACT, Vector2.from_angle(ang) * _rng.randf_range(150, 430),
			Color(1.0, 0.7, 0.3), _rng.randf_range(0.25, 0.6), _rng.randf_range(1.5, 3.0), "spark"))
	impact.emit()


func _on_reveal(r: Dictionary) -> void:
	var outcome: String = r["outcome"]
	var guarded: bool = r.get("guarded", false)
	_drawn_level = int(r["to"]) if outcome != "break" or guarded else int(r["from"])
	if main:
		main.rumble("guard" if guarded else outcome)
	if guarded:
		Sfx.play("guard")
		shake = 10.0
		flash = 0.6
		flash_color = Color(0.5, 0.85, 1.0)
		rings.append({"p": IMPACT, "t": 0.0, "max": 0.7, "c": Color(0.5, 0.85, 1.0), "r": 160.0})
		for i in range(20):
			var ang := _rng.randf_range(0, TAU)
			particles.append(_spark(IMPACT + Vector2(0, 20), Vector2.from_angle(ang) * _rng.randf_range(80, 260),
				Color(0.6, 0.85, 1.0), _rng.randf_range(0.4, 0.9), _rng.randf_range(2, 4), "spark"))
		_popup(Loc.t("pop.guarded"), Loc.t("pop.guarded_sub", {"lv": r["to"]}), "guarded", 1.0)
		return
	match outcome:
		"great":
			Sfx.play_great(int(r["to"]))
			shake = 9.0
			flash = 1.0
			flash_color = Color(1.0, 0.9, 0.55)
			rings.append({"p": IMPACT, "t": 0.0, "max": 0.9, "c": Color(1.0, 0.85, 0.4), "r": 260.0})
			rings.append({"p": IMPACT, "t": -0.12, "max": 0.9, "c": Color(1.0, 1.0, 0.85), "r": 180.0})
			for i in range(70):
				var ang := _rng.randf_range(-PI, 0.1)
				var col := Color(1.0, 0.9, 0.45) if i % 3 else Color(1, 1, 0.92)
				particles.append(_spark(IMPACT, Vector2.from_angle(ang) * _rng.randf_range(200, 620),
					col, _rng.randf_range(0.5, 1.3), _rng.randf_range(2.0, 4.5), "star" if i % 5 == 0 else "spark"))
			_popup(Loc.t("pop.great"), "+%d → +%d" % [r["from"], r["to"]], "great", 1.1)
		"success":
			Sfx.play_success(int(r["to"]))
			for i in range(14):
				var ang := _rng.randf_range(-PI * 0.9, -PI * 0.1)
				particles.append(_spark(IMPACT, Vector2.from_angle(ang) * _rng.randf_range(120, 330),
					Color(1.0, 0.8, 0.45), _rng.randf_range(0.3, 0.7), _rng.randf_range(1.5, 3.0), "spark"))
			_popup(Loc.t("pop.success"), "+%d → +%d" % [r["from"], r["to"]], "success", 0.62)
		"hold":
			Sfx.play("hold", 0.05)
			shake = 3.0
			for i in range(10):
				var ang := _rng.randf_range(-PI * 0.8, -PI * 0.2)
				particles.append(_spark(IMPACT + Vector2(0, 6), Vector2.from_angle(ang) * _rng.randf_range(40, 120),
					Color(0.55, 0.52, 0.5), _rng.randf_range(0.4, 0.8), _rng.randf_range(2.0, 3.5), "dust"))
			_popup(Loc.t("pop.hold"), Loc.t("pop.hold_sub", {"lv": r["to"]}), "hold", 0.56)
		"break":
			Sfx.play("break")
			shake = 16.0
			flash = 0.9
			flash_color = Color(1.0, 0.25, 0.15)
			sword_hidden = true
			rings.append({"p": IMPACT, "t": 0.0, "max": 0.6, "c": Color(1.0, 0.3, 0.2), "r": 200.0})
			var bc := SwordArt.blade_color(_drawn_type, vis_heat)
			for poly in SwordArt.shard_polygons(_drawn_type):
				var c := Vector2.ZERO
				for p in poly:
					c += p
				c /= float(maxi(1, poly.size()))
				var local := PackedVector2Array()
				for p in poly:
					local.append(p - c)
				shards.append({
					"poly": local, "p": SWORD_POS + c, "v": Vector2(_rng.randf_range(-260, 260), _rng.randf_range(-420, -160)),
					"rot": 0.0, "spin": _rng.randf_range(-9, 9), "life": 0.0, "max": 1.25, "c": bc,
				})
			for i in range(46):
				var ang := _rng.randf_range(-PI, 0.0)
				particles.append(_spark(IMPACT, Vector2.from_angle(ang) * _rng.randf_range(160, 520),
					Color(1.0, 0.35, 0.2) if i % 2 else Color(0.85, 0.85, 0.9), _rng.randf_range(0.4, 1.0),
					_rng.randf_range(1.5, 3.5), "spark"))
			_popup(Loc.t("pop.break"), Loc.t("pop.break_sub", {"n": r.get("scrap_gain", 0)}), "break", 1.3)


func _spark(p: Vector2, v: Vector2, c: Color, life: float, size: float, kind: String) -> Dictionary:
	return {"p": p, "v": v, "c": c, "life": 0.0, "max": life, "s": size, "k": kind}


func _step_particles(delta: float) -> void:
	var keep: Array = []
	for pt in particles:
		pt["life"] += delta
		if pt["life"] >= pt["max"]:
			continue
		var kind: String = pt["k"]
		var g := 620.0 if kind in ["spark", "star", "coin"] else (-6.0 if kind == "ember" else 90.0)
		var v: Vector2 = pt["v"]
		var pos: Vector2 = pt["p"]
		v.y += g * delta
		if kind == "ember":
			v.x += sin(time * 3.0 + pos.y * 0.05) * 20.0 * delta
		pt["v"] = v
		pt["p"] = pos + v * delta
		keep.append(pt)
	particles = keep
	if particles.size() > 600:
		particles = particles.slice(particles.size() - 600)
	var ks: Array = []
	for s in shards:
		s["life"] += delta
		if s["life"] < s["max"]:
			s["v"] += Vector2(0, 900.0 * delta)
			s["p"] += s["v"] * delta
			s["rot"] += s["spin"] * delta
			ks.append(s)
	shards = ks
	var kp: Array = []
	for f in puffs:
		f["life"] += delta
		if f["life"] < f["max"]:
			f["p"] += f["v"] * delta
			kp.append(f)
	puffs = kp
	var kpop: Array = []
	for pp in popups:
		pp["t"] += delta * (_anim_speed if _anim_active else 1.0)
		if pp["t"] < pp["dur"] + 0.5:
			kpop.append(pp)
	popups = kpop
	var kr: Array = []
	for r in rings:
		r["t"] += delta
		if r["t"] < r["max"]:
			kr.append(r)
	rings = kr


func _popup(text: String, sub: String, kind: String, dur: float) -> void:
	popups = popups.filter(func(p): return p["kind"] == "quench" and kind != "quench")
	popups.append({"text": text, "sub": sub, "kind": kind, "t": 0.0, "dur": dur})


# ─── 그리기: 배경 ─────────────────────────────────────────────
func _draw() -> void:
	var flick := 0.85 + 0.1 * sin(time * 7.3) + 0.06 * sin(time * 13.1 + 1.0)
	# 벽
	draw_rect(Rect2(-40, -40, 1360, 520), Color(0.055, 0.044, 0.04))
	for b in _bricks:
		var r: Rect2 = b["r"]
		var d := r.get_center().distance_to(FURNACE_C)
		var lit := clampf(1.0 - d / 640.0, 0.0, 1.0) * 0.07 * flick
		draw_rect(r, Color(0.085 + b["s"] + lit, 0.068 + b["s"] + lit * 0.55, 0.062 + b["s"] + lit * 0.25))
	# 화로 (뒤쪽 가운데)
	var fr := Rect2(500, 92, 280, 250)
	draw_rect(fr.grow(10), Color(0.07, 0.055, 0.05))
	draw_rect(fr, Color(0.14, 0.115, 0.1))
	for i in range(5):
		draw_rect(Rect2(fr.position.x + i * 56 + 2, fr.position.y + 2, 52, 22), Color(0.17, 0.14, 0.12))
	var mouth := PackedVector2Array()
	mouth.append(Vector2(556, 330))
	for i in range(17):
		var a := PI + i * PI / 16.0
		mouth.append(Vector2(640, 214) + Vector2(cos(a) * 84, sin(a) * 84))
	mouth.append(Vector2(724, 330))
	draw_colored_polygon(mouth, Color(0.03, 0.018, 0.012))
	if not title_mode and main and main.state:
		_draw_decor(main.state.chapter_id())
	# 불꽃 (안쪽)
	for layer in range(3):
		var col: Color = [Color(0.75, 0.2, 0.05), Color(1.0, 0.5, 0.12), Color(1.0, 0.82, 0.4)][layer]
		var pts := PackedVector2Array()
		var base_y := 320.0
		var hgt: float = [100.0, 72.0, 44.0][layer] * flick
		var w: float = [76.0, 58.0, 36.0][layer]
		pts.append(Vector2(640 - w, base_y))
		for i in range(9):
			var fx := 640.0 - w + i * (w * 2.0 / 8.0)
			var wob := sin(time * (5.0 + layer) + i * 1.7) * 10.0
			var peak := hgt * (0.55 + 0.45 * absf(sin(i * 1.3 + time * 2.0 + layer)))
			pts.append(Vector2(fx + wob * 0.3, base_y - peak))
		pts.append(Vector2(640 + w, base_y))
		draw_colored_polygon(pts, col)
	for c in _coals:
		var glow := 0.6 + 0.4 * sin(time * 4.0 + c.x * 0.3)
		draw_circle(c, 9, Color(0.5 * glow + 0.3, 0.12 * glow + 0.05, 0.02))
	draw_rect(Rect2(540, 322, 200, 20), Color(0.11, 0.09, 0.08))
	# 작업대
	draw_rect(Rect2(-40, 428, 1360, 340), Color(0.12, 0.075, 0.05))
	for pl in _planks:
		var py: float = pl["y"]
		draw_rect(Rect2(-40, py, 1360, 70), Color(0.15 + pl["s"], 0.094 + pl["s"] * 0.6, 0.06))
		draw_line(Vector2(-40, py), Vector2(1320, py), Color(0.06, 0.035, 0.02), 3.0)
		var gr := RandomNumberGenerator.new()
		gr.seed = pl["grain"]
		for i in range(10):
			var gy := py + gr.randf_range(10, 60)
			var gx := gr.randf_range(-40, 1200)
			draw_line(Vector2(gx, gy), Vector2(gx + gr.randf_range(80, 260), gy + gr.randf_range(-2, 2)), Color(0.11, 0.07, 0.045), 1.5)
	draw_line(Vector2(-40, 428), Vector2(1320, 428), Color(0.3, 0.18, 0.1), 2.0)
	# 담금질 물통 (타이틀에서는 큰 검이 그 자리를 차지한다)
	if not title_mode:
		_draw_bucket()


## 장(章)마다 벽 장식을 바꾼다: 마을(편자·공구걸이) / 항구(닻·둥근 창) / 왕도(왕실 깃발) / 무한(별 깃발)
func _draw_decor(chapter: String) -> void:
	match chapter:
		"village":
			# 나무 간판과 편자
			draw_line(Vector2(380, 92), Vector2(380, 118), Color(0.25, 0.2, 0.16), 2.0)
			draw_line(Vector2(440, 92), Vector2(440, 118), Color(0.25, 0.2, 0.16), 2.0)
			draw_rect(Rect2(362, 118, 96, 52), Color(0.3, 0.19, 0.11))
			draw_rect(Rect2(366, 122, 88, 44), Color(0.36, 0.23, 0.13))
			Icons.glyph(self, "horseshoe", Vector2(410, 144), 16, Color(0.62, 0.6, 0.58))
			# 공구걸이
			draw_rect(Rect2(836, 96, 112, 10), Color(0.3, 0.19, 0.11))
			for i in range(3):
				var px := 854.0 + i * 38.0
				draw_line(Vector2(px, 106), Vector2(px, 118), Color(0.45, 0.45, 0.48), 2.0)
			Icons.glyph(self, "tongs", Vector2(854, 146), 22, Color(0.42, 0.42, 0.46))
			Icons.glyph(self, "hammer", Vector2(892, 138), 18, Color(0.45, 0.42, 0.4))
			Icons.glyph(self, "tongs", Vector2(930, 148), 20, Color(0.4, 0.4, 0.44))
		"harbor":
			# 닻과 밧줄
			Icons.glyph(self, "anchor", Vector2(410, 170), 44, Color(0.36, 0.38, 0.42))
			draw_arc(Vector2(410, 258), 24, PI, TAU, 16, Color(0.55, 0.45, 0.3), 4.0, true)
			# 둥근 창으로 보이는 바다
			var wc := Vector2(892, 136)
			draw_circle(wc, 46, Color(0.32, 0.3, 0.3))
			draw_circle(wc, 38, Color(0.08, 0.14, 0.24))
			draw_rect(Rect2(wc.x - 38, wc.y + 4, 76, 3), Color(0.15, 0.28, 0.42))
			for i in range(3):
				var wy := wc.y + 12 + i * 8
				draw_line(Vector2(wc.x - 30 + i * 4, wy), Vector2(wc.x + 30 - i * 4, wy), Color(0.2, 0.36, 0.55, 0.8), 2.0)
			draw_arc(wc, 38, 0, TAU, 32, Color(0.5, 0.42, 0.3), 4.0, true)
		"capital", "endless":
			var cloth := Color(0.45, 0.08, 0.1) if chapter == "capital" else Color(0.14, 0.12, 0.35)
			for bx in [410.0, 880.0]:
				draw_rect(Rect2(bx - 46, 82, 92, 6), Color(0.55, 0.42, 0.2))
				var flag := PackedVector2Array([Vector2(bx - 38, 88), Vector2(bx + 38, 88), Vector2(bx + 38, 250),
					Vector2(bx, 228), Vector2(bx - 38, 250)])
				draw_colored_polygon(flag, cloth)
				draw_polyline(PackedVector2Array([Vector2(bx - 38, 88), Vector2(bx - 38, 250), Vector2(bx, 228),
					Vector2(bx + 38, 250), Vector2(bx + 38, 88)]), Color(0.75, 0.58, 0.25), 2.0, true)
				Icons.glyph(self, "crown" if chapter == "capital" else "star", Vector2(bx, 150), 22, Color(0.85, 0.66, 0.28))


func _draw_bucket() -> void:
	var b := BUCKET
	var body := PackedVector2Array([b + Vector2(-42, -20), b + Vector2(42, -20), b + Vector2(35, 38), b + Vector2(-35, 38)])
	draw_colored_polygon(body, Color(0.24, 0.15, 0.09))
	for i in range(4):
		var x := -31 + i * 21
		draw_line(b + Vector2(x, -18), b + Vector2(x * 0.85, 36), Color(0.17, 0.1, 0.06), 2.0)
	draw_rect(Rect2(b + Vector2(-42, -6), Vector2(84, 5)), Color(0.32, 0.32, 0.34))
	draw_rect(Rect2(b + Vector2(-38, 22), Vector2(76, 5)), Color(0.32, 0.32, 0.34))
	var water := PackedVector2Array()
	for i in range(20):
		var a := i * TAU / 20.0
		water.append(b + Vector2(0, -20) + Vector2(cos(a) * 40, sin(a) * 8))
	draw_colored_polygon(water, Color(0.1, 0.2, 0.28))
	draw_arc(b + Vector2(0, -20), 40, PI * 1.1, PI * 1.6, 8, Color(0.35, 0.55, 0.7, 0.6), 2.0)


# ─── 그리기: 본체 ─────────────────────────────────────────────
func _draw_fore() -> void:
	var ci := _fore
	if title_mode:
		var bob := sin(time * 1.4) * 6.0
		SwordArt.draw(ci, TITLE_SWORD + Vector2(0, bob), TITLE_ROT, TITLE_SCALE, "obsidian", 13, 30.0, 1.0, time)
		return
	_draw_anvil(ci)
	# 검
	if not sword_hidden:
		var pos := SWORD_POS + sword_offset
		var a := 1.0
		if _intro_t >= 0.0:
			var e := 1.0 - pow(1.0 - _intro_t, 3.0)
			pos = Vector2(640, 250).lerp(SWORD_POS, e)
			a = clampf(_intro_t * 2.0, 0.0, 1.0)
		if _deliver_t >= 0.0:
			pos += Vector2(0, -160.0 * _deliver_t)
			a = 1.0 - _deliver_t
		SwordArt.draw(ci, pos, 0.0, 1.0, _drawn_type, _drawn_level, vis_heat, a, time)
	# 파편
	for s in shards:
		var k: float = 1.0 - s["life"] / s["max"]
		ci.draw_set_transform(s["p"], s["rot"], Vector2.ONE)
		var c: Color = s["c"]
		ci.draw_colored_polygon(s["poly"], Color(c.r, c.g, c.b, k))
		var outline: PackedVector2Array = s["poly"].duplicate()
		outline.append(s["poly"][0])
		ci.draw_polyline(outline, Color(1, 0.6, 0.4, k * 0.8), 1.5, true)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 망치
	_draw_hammer(ci)
	# 김
	for f in puffs:
		var k: float = f["life"] / f["max"]
		ci.draw_circle(f["p"], f["r"] * (0.6 + k * 1.4), Color(0.85, 0.88, 0.92, 0.28 * (1.0 - k)))


func _draw_anvil(ci: CanvasItem) -> void:
	var steel := Color(0.19, 0.19, 0.22)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(540, 432), Vector2(740, 432), Vector2(766, 468), Vector2(514, 468)]), steel.darkened(0.25))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(566, 388), Vector2(714, 388), Vector2(694, 434), Vector2(586, 434)]), steel.darkened(0.1))
	ci.draw_colored_polygon(PackedVector2Array([Vector2(426, 376), Vector2(500, 368), Vector2(800, 368), Vector2(812, 380),
		Vector2(800, 392), Vector2(500, 392), Vector2(470, 386)]), steel)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(500, 368), Vector2(800, 368), Vector2(808, 374), Vector2(496, 374)]), Color(0.45, 0.45, 0.5))
	ci.draw_line(Vector2(426, 376), Vector2(500, 368), Color(0.42, 0.42, 0.47), 2.0, true)
	# 모루 윗면의 열기 반사
	var h := clampf((vis_heat - 40.0) / 60.0, 0.0, 1.0)
	if h > 0.0 and not sword_hidden:
		ci.draw_rect(Rect2(500, 368, 300, 5), Color(1.0, 0.45, 0.15, 0.35 * h))


func _hammer_angle() -> float:
	if not _anim_active:
		return A_REST + sin(time * 1.6) * 0.015
	var t := _anim_t
	if t < 0.12:
		return lerp_angle(A_REST, A_WIND, _ease_out(t / 0.12))
	if t < 0.2:
		return lerp_angle(A_WIND, A_HIT, pow((t - 0.12) / 0.08, 2.0))
	if t < 0.5:
		return lerp_angle(A_HIT, A_REST, _ease_out((t - 0.2) / 0.3))
	return A_REST


func _ease_out(x: float) -> float:
	return 1.0 - pow(1.0 - clampf(x, 0.0, 1.0), 3.0)


func _draw_hammer(ci: CanvasItem) -> void:
	var ang := _hammer_angle()
	ci.draw_set_transform(HAMMER_PIVOT, ang, Vector2.ONE)
	ci.draw_rect(Rect2(-20, -7, HAMMER_LEN - 10, 14), Color(0.36, 0.22, 0.12))
	ci.draw_line(Vector2(-20, -4), Vector2(HAMMER_LEN - 30, -4), Color(0.5, 0.33, 0.18), 2.0)
	ci.draw_rect(Rect2(HAMMER_LEN - 26, -34, 52, 68), Color(0.25, 0.25, 0.28))
	ci.draw_rect(Rect2(HAMMER_LEN - 26, -34, 52, 10), Color(0.42, 0.42, 0.47))
	ci.draw_rect(Rect2(HAMMER_LEN - 26, 26, 52, 8), Color(0.15, 0.15, 0.17))
	ci.draw_rect(Rect2(HAMMER_LEN - 30, -10, 8, 20), Color(0.2, 0.2, 0.22))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ─── 그리기: 가산 레이어(빛) ────────────────────────────────────
func _draw_add() -> void:
	var ci := _add
	var flick := 0.85 + 0.1 * sin(time * 7.3) + 0.06 * sin(time * 13.1 + 1.0)
	ci.draw_texture_rect(_glow_tex, Rect2(FURNACE_C - Vector2(430, 380), Vector2(860, 760)), false, Color(1.0, 0.45, 0.15, 0.30 * flick))
	ci.draw_texture_rect(_glow_tex, Rect2(FURNACE_C + Vector2(-150, -60), Vector2(300, 260)), false, Color(1.0, 0.6, 0.25, 0.35 * flick))
	if title_mode:
		var bob := sin(time * 1.4) * 6.0
		SwordArt.draw_glow(ci, TITLE_SWORD + Vector2(0, bob), TITLE_ROT, TITLE_SCALE, "obsidian", 13, 30.0, 1.0, time)
	elif not sword_hidden:
		var pos := SWORD_POS + sword_offset
		if _deliver_t >= 0.0:
			pos += Vector2(0, -160.0 * _deliver_t)
		SwordArt.draw_glow(ci, pos, 0.0, 1.0, _drawn_type, _drawn_level, vis_heat, 1.0, time)
		var h := clampf((vis_heat - 45.0) / 55.0, 0.0, 1.0)
		if h > 0.0:
			ci.draw_texture_rect(_glow_tex, Rect2(SWORD_POS + Vector2(-40, -110), Vector2(400, 220)), false, Color(1.0, 0.4, 0.1, 0.25 * h))
	for pt in particles:
		var k: float = 1.0 - pt["life"] / pt["max"]
		var c: Color = pt["c"]
		var p: Vector2 = pt["p"]
		match pt["k"]:
			"spark":
				var v: Vector2 = pt["v"]
				ci.draw_line(p, p - v * 0.03, Color(c.r, c.g, c.b, k), pt["s"] * 0.8, true)
			"star":
				var s: float = pt["s"] * 2.2 * k
				ci.draw_line(p - Vector2(s, 0), p + Vector2(s, 0), Color(c.r, c.g, c.b, k), 2.0)
				ci.draw_line(p - Vector2(0, s), p + Vector2(0, s), Color(c.r, c.g, c.b, k), 2.0)
			"dust":
				ci.draw_circle(p, pt["s"] * (1.0 + (1.0 - k)), Color(c.r * 0.5, c.g * 0.5, c.b * 0.5, k * 0.5))
			"coin":
				ci.draw_circle(p, pt["s"], Color(c.r, c.g, c.b, k))
			_:
				ci.draw_circle(p, pt["s"] * k + 0.5, Color(c.r, c.g, c.b, k * 0.9))
	for r in rings:
		var t: float = r["t"] / r["max"]
		if t < 0.0:
			continue
		var c: Color = r["c"]
		ci.draw_arc(r["p"], 20.0 + r["r"] * _ease_out(t), 0, TAU, 48, Color(c.r, c.g, c.b, (1.0 - t) * 0.9), 6.0 * (1.0 - t) + 1.0, true)
	if flash > 0.0:
		ci.draw_texture_rect(_glow_tex, Rect2(IMPACT - Vector2(320, 260), Vector2(640, 520)), false,
			Color(flash_color.r, flash_color.g, flash_color.b, flash * 0.8))


# ─── 그리기: 결과 문구 (색 + 모양 + 움직임으로 구별) ─────────────────
func _draw_top() -> void:
	var ci := _top
	for pp in popups:
		var t: float = pp["t"]
		var dur: float = pp["dur"]
		var fade := clampf((dur + 0.5 - t) / 0.5, 0.0, 1.0) * clampf(t / 0.06, 0.0, 1.0)
		var kind: String = pp["kind"]
		var center := Vector2(640, 214)
		var size := 58
		var col := Color.WHITE
		var scl := 1.0
		match kind:
			"great":
				size = 72
				col = Color(1.0, 0.86, 0.35)
				scl = 1.0 + 0.6 * exp(-t * 9.0) * cos(t * 26.0)
				_draw_star_burst(ci, center + Vector2(0, -22), t, fade)
			"success":
				size = 58
				col = Color(0.72, 1.0, 0.8)
				center.y -= 26.0 * _ease_out(t / 0.5)
			"hold":
				size = 52
				col = Color(0.78, 0.8, 0.86)
				center.x += sin(t * 30.0) * 6.0 * exp(-t * 5.0)
			"break":
				size = 74
				col = Color(1.0, 0.38, 0.3)
				center += Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 9.0 * exp(-t * 3.0)
			"guarded":
				size = 56
				col = Color(0.6, 0.9, 1.0)
				scl = 1.0 + 0.25 * exp(-t * 8.0)
			"quench":
				size = 28
				col = Color(0.65, 0.85, 1.0)
				center = SWORD_POS + Vector2(150, -70 - 30.0 * t)
		var fs := int(size * scl)
		_draw_outcome_icon(ci, kind, center + Vector2(-Fonts.width(Fonts.title(), pp["text"], fs) * 0.5 - 40, -fs * 0.34), fs * 0.42, col, fade, t)
		Fonts.text(ci, Fonts.title(), center, pp["text"], fs, Color(col.r, col.g, col.b, fade),
			HORIZONTAL_ALIGNMENT_CENTER, 10, Color(0.05, 0.03, 0.02, 0.9 * fade))
		if pp["sub"] != "":
			Fonts.text(ci, Fonts.bold(), center + Vector2(0, 40), pp["sub"], 24, Color(1, 1, 1, 0.95 * fade),
				HORIZONTAL_ALIGNMENT_CENTER, 6, Color(0.05, 0.03, 0.02, 0.85 * fade))


func _draw_star_burst(ci: CanvasItem, c: Vector2, t: float, fade: float) -> void:
	for i in range(12):
		var a := i * TAU / 12.0 + t * 0.8
		var r0 := 70.0 + 30.0 * _ease_out(t * 2.0)
		var r1 := r0 + 60.0
		ci.draw_line(c + Vector2.from_angle(a) * r0, c + Vector2.from_angle(a) * r1, Color(1.0, 0.9, 0.5, 0.55 * fade), 4.0, true)


## 결과마다 다른 모양: 대성공=별, 성공=위 화살표, 유지=가로줄, 파괴=금 간 X, 받침쇠=방패, 담금질=물방울
static func outcome_icon(ci: CanvasItem, kind: String, c: Vector2, r: float, col: Color, alpha: float = 1.0) -> void:
	var cc := Color(col.r, col.g, col.b, alpha)
	var dark := Color(0.05, 0.03, 0.02, 0.9 * alpha)
	match kind:
		"great":
			var pts := PackedVector2Array()
			for i in range(10):
				var rr := r if i % 2 == 0 else r * 0.45
				pts.append(c + Vector2.from_angle(-PI / 2 + i * PI / 5) * rr)
			var o := pts.duplicate()
			o.append(pts[0])
			ci.draw_polyline(o, dark, 5.0, true)
			ci.draw_colored_polygon(pts, cc)
		"success":
			var tri := PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.9, r * 0.6), c + Vector2(-r * 0.9, r * 0.6)])
			var o2 := tri.duplicate()
			o2.append(tri[0])
			ci.draw_polyline(o2, dark, 5.0, true)
			ci.draw_colored_polygon(tri, cc)
		"hold":
			ci.draw_rect(Rect2(c + Vector2(-r, -r * 0.28), Vector2(r * 2, r * 0.56)), dark)
			ci.draw_rect(Rect2(c + Vector2(-r + 2, -r * 0.28 + 2), Vector2(r * 2 - 4, r * 0.56 - 4)), cc)
		"break":
			ci.draw_line(c + Vector2(-r, -r), c + Vector2(r, r), dark, 9.0, true)
			ci.draw_line(c + Vector2(r, -r), c + Vector2(-r, r), dark, 9.0, true)
			ci.draw_line(c + Vector2(-r, -r), c + Vector2(r, r), cc, 5.0, true)
			ci.draw_line(c + Vector2(r, -r), c + Vector2(-r, r), cc, 5.0, true)
		"guarded":
			var sh := PackedVector2Array([c + Vector2(-r * 0.8, -r * 0.8), c + Vector2(r * 0.8, -r * 0.8), c + Vector2(r * 0.8, 0), c + Vector2(0, r), c + Vector2(-r * 0.8, 0)])
			ci.draw_colored_polygon(sh, cc)
			var o3 := sh.duplicate()
			o3.append(sh[0])
			ci.draw_polyline(o3, dark, 3.0, true)
		"quench":
			ci.draw_circle(c + Vector2(0, r * 0.25), r * 0.6, cc)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 0.9), c + Vector2(r * 0.55, r * 0.1), c + Vector2(-r * 0.55, r * 0.1)]), cc)


func _draw_outcome_icon(ci: CanvasItem, kind: String, c: Vector2, r: float, col: Color, alpha: float, _t: float) -> void:
	if kind == "quench":
		return
	outcome_icon(ci, kind, c, r, col, alpha)
