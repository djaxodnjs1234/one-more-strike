## 화면 UI 전부(패널·버튼·메뉴·버튼 표기)를 직접 그린다.
## 그리면서 마우스 영역(regions)을 등록해 main.gd가 마우스 가리키기/클릭을 처리한다.
## 글은 최소한으로: 숫자·아이콘·색으로 먼저 보여 주고, 설명은 장터·조작법에만 둔다.
class_name Hud
extends UiKit

const LEFT := Rect2(16, 66, 296, 470)
const EMBER_COL := Color(1.0, 0.55, 0.25)
const FEVER_COL := Color(0.5, 0.85, 1.0)
const LOC_ICON := {"village": "house", "harbor": "anchor", "capital": "crown", "volcano": "flame",
	"glacier": "frost", "sky": "star", "divine": "gem"}
const UP_ICON := {"steady_hand": "shield", "patron": "coin", "savings": "bag", "keen_eye": "star",
	"harvest": "flame", "fever_heat": "bellows", "power_master": "bolt", "preheat": "crucible",
	"relic_pouch": "gem", "instinct": "die"}
const UP_COL := {"steady_hand": Color(0.6, 0.85, 1.0), "patron": Color(1.0, 0.85, 0.4), "savings": Color(0.85, 0.75, 0.5),
	"keen_eye": Color(1.0, 0.9, 0.45), "harvest": Color(1.0, 0.55, 0.25), "fever_heat": Color(0.5, 0.85, 1.0),
	"power_master": Color(1.0, 0.5, 0.3), "preheat": Color(1.0, 0.65, 0.35), "relic_pouch": Color(0.75, 0.55, 1.0),
	"instinct": Color(0.6, 0.95, 0.6)}
const RIGHT := Rect2(968, 66, 296, 470)
const MSG_Y := 543.0
const BTN_Y := 562.0
const BTN_W := 268.0
const BTN_H := 88.0
const BTN_GAP := 18.0

var _disp_gold := 0.0
var _coach_key := ""
var _coach_t := 0.0
const COACH_DELAY := 0.55      # 결과를 먼저 보여 주고 안내를 띄운다
const COACH_FADE := 0.35


func _process(delta: float) -> void:
	t += delta
	_coach_t += delta
	if main:
		var gs: GameState = main.view_state()
		if main._is_title_backdrop():
			_disp_gold = gs.gold
		_disp_gold = move_toward(_disp_gold, gs.gold, maxf(4.0, absf(gs.gold - _disp_gold) * 6.0) * delta)


# ─── 메인 그리기 ──────────────────────────────────────────────
func _draw() -> void:
	regions.clear()
	if main == null:
		return
	var sc: int = main.screen
	var S := Main.Screen
	if main._is_title_backdrop():
		_draw_title_base(sc == S.TITLE)
	elif not (sc in [S.REBIRTH, S.ARRIVAL, S.GAMEOVER]):
		_draw_forge_hud()
	match sc:
		S.SETTINGS:
			_draw_settings()
		S.HOWTO:
			_draw_howto()
		S.ACHIEVEMENTS:
			_draw_achievements()
		S.ORDER_SELECT:
			_draw_order_select()
		S.PAUSE:
			_draw_pause()
		S.CONFIRM:
			_draw_confirm()
		S.ORDER_DONE:
			_draw_order_done()
		S.EVENT:
			_draw_event()
		S.SHOP:
			_draw_shop()
		S.GAMEOVER:
			_draw_gameover()
		S.REBIRTH:
			_draw_rebirth()
		S.ARRIVAL:
			_draw_arrival()
		S.GOALS:
			_draw_goals()
	if sc != S.FORGE and main.message_screen == sc and main.message_kind in ["warn", "info", "great", "break"] and main.message_time < 3.0:
		_draw_floating_message()
	_draw_hint_bar()
	_draw_toasts()
	if main.disconnected:
		_draw_disconnect()


# ─── 타이틀 ──────────────────────────────────────────────────
func _draw_title_base(with_menu: bool) -> void:
	# 왼쪽 검 그림 위로 오른쪽을 어둡게 해 글자를 읽기 쉽게
	for i in range(24):
		var a := 0.03 * i
		draw_rect(Rect2(700 + i * 24, 0, 24, 672), Color(0.02, 0.015, 0.012, minf(a, 0.62)))
	if not with_menu:
		return
	var cx := 960.0
	_ttl_fit(Vector2(cx, 150), Loc.t("game.title"), 80, 560, C_ACCENT, HORIZONTAL_ALIGNMENT_CENTER, 12)
	_bold(Vector2(cx, 190), Loc.t("game.subtitle"), 17, Color(1, 0.86, 0.6, 0.85), HORIZONTAL_ALIGNMENT_CENTER)
	_txt(Vector2(cx, 226), Loc.t("game.tagline"), 19, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	var items: Array = main.menu_items()
	var h := 48.0 if items.size() >= 7 else 52.0
	_menu_list(items, cx, 250, 340, h, 21)
	# 이어하기 정보: 장소 · 몇 번째 삶 · 불씨
	if main.has_save and main.menu_index == 0:
		var d := RunSave.peek(Settings.persist)
		if not d.is_empty():
			var md: Dictionary = d.get("meta", {})
			var lid := String(Campaign.location(int(md.get("location", 0)))["id"])
			var info := Loc.t("title.save_info", {"place": Loc.t("loc." + lid), "life": int(md.get("rebirths", 0)) + 1,
				"embers": _n(int(md.get("embers", 0)))})
			_txt(Vector2(cx, 250 + items.size() * h + 14), info, 14, C_GOOD, HORIZONTAL_ALIGNMENT_CENTER)
	# 기록·패드 상태
	var rec := Loc.t("title.no_record")
	var r: Dictionary = Profile.records
	if int(r.get("best_level", 0)) > 0:
		rec = Loc.t("title.record", {"lv": int(r["best_level"]), "n": int(r.get("rebirths", 0))})
	rec += "   ·   " + Loc.t("title.ach_count", {"n": Profile.done_count(), "total": Balance.ACHIEVEMENTS.size()})
	_txt(Vector2(cx, 618), rec, 14, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	var pads := Input.get_connected_joypads()
	var pad_txt := Loc.t("title.no_pad")
	var pad_col := C_DIM
	if pads.size() > 0:
		pad_txt = Loc.t("title.pad", {"name": Input.get_joy_name(pads[0])})
		pad_col = C_GOOD
	_pad_icon(Vector2(cx - Fonts.width(Fonts.body(), pad_txt, 14) * 0.5 - 22, 638), pad_col, 0.75)
	_txt(Vector2(cx, 644), pad_txt, 14, pad_col, HORIZONTAL_ALIGNMENT_CENTER)
	_txt(Vector2(1262, 664), "v" + Balance.VERSION, 12, C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	_txt(Vector2(18, 664), Loc.t("title.credits"), 12, C_DIM)


# ─── 대장간 HUD ───────────────────────────────────────────────
func _draw_forge_hud() -> void:
	_draw_top_bar()
	_draw_order_panel()
	_draw_odds_panel()
	if main.screen == Main.Screen.FORGE:
		if not _coach_on():
			_draw_message()
		_draw_tip()
	_draw_action_bar()
	if main.screen == Main.Screen.FORGE:
		_draw_coach()


func place_name(i: int) -> String:
	return Loc.t("loc." + String(Campaign.location(i)["id"]))


func _draw_top_bar() -> void:
	var gs: GameState = main.view_state()
	draw_rect(Rect2(0, 0, 1280, 54), Color(0.03, 0.022, 0.02, 0.94))
	draw_line(Vector2(0, 54), Vector2(1280, 54), Color(0.4, 0.26, 0.14, 0.8), 2.0)
	_ttl_fit(Vector2(22, 38), Loc.t("game.title"), 26, 300, C_ACCENT)
	# 가운데: 지금 대장간 + 다음 대장간 목표
	var li := gs.location_index()
	Icons.glyph(self, LOC_ICON.get(gs.location_id(), "house"), Vector2(640 - Fonts.width(Fonts.bold(), place_name(li), 15) * 0.5 - 16, 17), 9, C_ACCENT)
	_bold(Vector2(640, 23), place_name(li), 15, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	var goal_txt := ""
	var goal_col := C_MUTED
	if gs.can_move():
		goal_txt = Loc.t("top.move_ready", {"place": place_name(li + 1)})
		goal_col = C_GOOD.lerp(Color.WHITE, 0.2 + 0.2 * sin(t * 4.0))
	elif Campaign.next_ready(li):
		goal_txt = Loc.t("top.goal", {"lv": gs.location_goal(), "n": gs.location_goal_count(), "have": gs.goal_progress(), "place": place_name(li + 1)})
	elif int(gs.meta.get("legend", 0)) == 0:
		goal_txt = Loc.t("top.goal_legend", {"lv": gs.location_goal(), "best": int(gs.stats.get("best_level", 0))})
	else:
		goal_txt = Loc.t("top.legend")
		goal_col = C_STAR
	_txt_fit(Vector2(640, 45), goal_txt, 13, 380, goal_col, HORIZONTAL_ALIGNMENT_CENTER)
	# 오른쪽: 환생하면 받을 불씨 · 별 · 금화
	var emb := gs.rebirth_embers() + gs.move_bonus()
	Icons.glyph(self, "flame", Vector2(894, 27), 10, EMBER_COL)
	_bold(Vector2(910, 36), "+%d" % emb, 20, EMBER_COL)
	Icons.star(self, Vector2(1010, 28), 11, true, C_STAR)
	_bold(Vector2(1028, 37), str(gs.stars), 24, C_STAR)
	_coin_icon(Vector2(1090, 28), 12)
	_bold(Vector2(1110, 37), _n(int(round(_disp_gold))), 24, Color(1.0, 0.88, 0.5))


func _draw_order_panel() -> void:
	var gs: GameState = main.view_state()
	var r := LEFT
	_framed(r, C_PANEL, "metal")
	var x := r.position.x + 18
	var xr := r.end.x - 18
	var y := r.position.y
	var o := gs.order
	_txt(Vector2(x, y + 28), Loc.t("order.n", {"n": gs.order_number + 1}), 14, C_MUTED)
	if o.is_empty() or not (gs.phase in ["blank", "forge"]):
		return
	if o.get("boss", false):
		_bold(Vector2(xr, y + 28), Loc.t("tag.boss"), 14, C_STAR, HORIZONTAL_ALIGNMENT_RIGHT)
	# 목표: 검 + 요구 단계
	var sid: String = o["sword"]
	SwordArt.draw(self, Vector2(x + 30, y + 88), deg_to_rad(-28), 0.17, sid, int(o["min_level"]), 30.0)
	_bold_fit(Vector2(x + 100, y + 64), Loc.t("sword." + sid), 16, r.size.x - 120, C_MUTED)
	_ttl_fit(Vector2(x + 100, y + 100), Loc.t("order.min_level", {"lv": o["min_level"]}), 34, xr - x - 100, C_ACCENT)
	_divider(x, xr, y + 124)
	# 보상: 지금 납품하면 / 한 번 더 성공하면
	var ry := y + 156
	if gs.can_deliver():
		_txt(Vector2(x, ry), Loc.t("order.now"), 15, C_MUTED)
		_ttl(Vector2(xr, ry + 4), _g(gs.current_reward()), 30, C_GOOD, HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		_txt(Vector2(x, ry), Loc.t("order.base_reward"), 15, C_MUTED)
		_ttl(Vector2(xr, ry + 4), _g(int(o["reward"])), 26, C_DIM.lerp(C_TEXT, 0.5), HORIZONTAL_ALIGNMENT_RIGHT)
	if gs.has_sword() and gs.level + 1 >= int(o["min_level"]) and gs.level < Balance.MAX_LEVEL:
		_txt(Vector2(x, ry + 30), Loc.t("order.next"), 14, C_MUTED)
		_bold(Vector2(xr, ry + 30), _g(gs.reward_at(gs.level + 1)), 17, C_ACCENT, HORIZONTAL_ALIGNMENT_RIGHT)
	var omul := float(gs.order_mods.get("reward_mul", 1.0))
	if not is_equal_approx(omul, 1.0):
		_bold(Vector2(x, ry + 54), Loc.t("order.fate", {"m": _mul_text(omul)}), 14, C_GOOD if omul > 1.0 else C_BAD)
	# 콤보 · 피버
	var cy := y + 232
	_draw_combo(Vector2(x, cy), xr)
	_draw_fever(Vector2(x, cy + 28), xr)
	_divider(x, xr, cy + 46)
	# 보너스 목표
	var oy := cy + 72
	var objs: Array = o.get("objectives", [])
	_bold(Vector2(x, oy), Loc.t("order.objectives"), 14, C_STAR)
	_txt(Vector2(xr, oy), "+" + _g(gs.objective_bonus()), 13, C_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	for i in range(objs.size()):
		var st := Objectives.status(objs[i], gs)
		var yy := oy + 26 + i * 24
		_obj_icon(Vector2(x + 8, yy - 5), st["state"], 8.0)
		_txt_fit(Vector2(x + 24, yy), Objectives.label(objs[i]), 14, r.size.x - 110, _obj_color(st["state"]).lerp(C_TEXT, 0.3))
		if st["progress"] != "":
			_txt(Vector2(xr, yy), st["progress"], 13, _obj_color(st["state"]), HORIZONTAL_ALIGNMENT_RIGHT)
	# 모루 위의 검
	var sy := r.end.y - 62
	_divider(x, xr, sy - 18)
	if gs.has_sword():
		if gs.guard > 0:
			_draw_shield(Vector2(x + 10, sy + 30), 9, Color(0.6, 0.88, 1.0))
			_bold(Vector2(x + 26, sy + 36), "×%d" % gs.guard, 14, Color(0.6, 0.88, 1.0))
		var pop := 1.0 + 0.3 * exp(-main.message_time * 7.0) if main.message_kind in ["great", "success"] else 1.0
		_ttl(Vector2(xr, sy + 40), "+%d" % gs.level, int(50 * pop), C_ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, 4)
	else:
		_txt(Vector2(x, sy + 20), Loc.t("order.empty"), 15, C_DIM)


func _mul_text(m: float) -> String:
	if is_equal_approx(m, round(m)):
		return "×%d" % int(round(m))
	return "×%s" % String.num(m, 2).trim_suffix("0")


## 콤보: 불꽃 5칸 + 보너스 %
func _draw_combo(p: Vector2, xr: float) -> void:
	var gs: GameState = main.view_state()
	var c := gs.combo()
	var hot := c > 0
	_bold(Vector2(p.x, p.y), Loc.t("order.combo"), 14, C_ACCENT if hot else C_MUTED)
	var x0 := p.x + 64
	for i in range(Balance.COMBO_MAX):
		var on := i < c
		var cc := Vector2(x0 + i * 22, p.y - 6)
		var col := Color(1.0, 0.55 + 0.08 * i, 0.2) if on else Color(0.3, 0.24, 0.2)
		var s := 8.5 * (1.0 + (0.12 * sin(t * 9.0 + i) if on else 0.0))
		Icons.glyph(self, "flame", cc, s, col)
	var pct := int(round((gs.combo_mul() - 1.0) * 100))
	_bold(Vector2(xr, p.y), "+%d%%" % pct if pct > 0 else "—", 16, C_ACCENT if hot else C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)


## 피버: 게이지(칸) — 피버 중이면 남은 횟수를 크게
func _draw_fever(p: Vector2, xr: float) -> void:
	var gs: GameState = main.view_state()
	if gs.in_fever():
		var pulse := 0.75 + 0.25 * sin(t * 10.0)
		_bold(Vector2(p.x, p.y), Loc.t("order.fever"), 14, FEVER_COL.lerp(Color.WHITE, 0.3 * pulse))
		var x0 := p.x + 64
		for i in range(gs.fever_length()):
			var on := i < gs.fever_left
			Icons.glyph(self, "flame", Vector2(x0 + i * 18, p.y - 6), 7.5 * (1.0 + (0.15 * sin(t * 12.0 + i) if on else 0.0)),
				FEVER_COL if on else Color(0.2, 0.25, 0.3))
		_bold(Vector2(xr, p.y), Loc.t("fever.left", {"n": gs.fever_left}), 15, FEVER_COL, HORIZONTAL_ALIGNMENT_RIGHT)
		return
	_bold(Vector2(p.x, p.y), Loc.t("order.fever"), 14, C_MUTED)
	var need := gs.fever_need()
	var bx := p.x + 64
	var bw := xr - bx - 46
	var k := clampf(float(gs.fever_gauge) / need, 0.0, 1.0)
	draw_rect(Rect2(bx, p.y - 11, bw, 9), Color(0.14, 0.16, 0.2))
	draw_rect(Rect2(bx, p.y - 11, bw * k, 9), FEVER_COL.darkened(0.25 - 0.25 * k))
	for i in range(1, need):
		var sx := bx + bw * i / float(need)
		draw_line(Vector2(sx, p.y - 11), Vector2(sx, p.y - 2), Color(0.05, 0.05, 0.07, 0.8), 1.0)
	_txt(Vector2(xr, p.y), "%d/%d" % [gs.fever_gauge, need], 13, C_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_shield(c: Vector2, r: float, col: Color) -> void:
	Icons.glyph(self, "charm", c, r, col)


## 지금 보여 줄 확률: 판정 중이면 그 타격의 확률, 아니면 고른 버튼(타격/강타)의 다음 확률
func _odds_view() -> Dictionary:
	var gs: GameState = main.view_state()
	if main.busy and main.last_strike.has("odds"):
		return {"odds": main.last_strike["odds"], "power": bool(main.last_strike["power"]), "level": int(main.last_strike["from"]), "judging": true}
	if not gs.has_sword():
		return {}
	var power: bool = main.screen == Main.Screen.FORGE and main.forge_focus == 1
	return {"odds": gs.next_odds(power), "power": power, "level": gs.level, "judging": false}


func _draw_odds_panel() -> void:
	var gs: GameState = main.view_state()
	var r := RIGHT
	_framed(r, C_PANEL, "metal")
	var x := r.position.x + 18
	var xr := r.end.x - 18
	var y := r.position.y
	_draw_relics(Rect2(r.position.x, r.end.y - 126, r.size.x, 126))
	var v := _odds_view()
	if v.is_empty():
		_bold(Vector2(x, y + 30), Loc.t("odds.title"), 19, C_TEXT)
		return
	var odds: Dictionary = v["odds"]
	var power: bool = v["power"]
	var judging: bool = v["judging"]
	var fv: ForgeView = main.forge_view
	var title := Loc.t("odds.power") if power else Loc.t("odds.title")
	var tcol := Color(1.0, 0.5, 0.3) if power else C_TEXT
	if gs.in_fever() and not judging:
		title = Loc.t("odds.fever_power") if power else Loc.t("odds.fever")
		tcol = FEVER_COL
	_bold(Vector2(x, y + 30), title, 20, tcol)
	_txt(Vector2(xr, y + 30), "+%d" % int(v["level"]), 18, C_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	# 누적 막대: [대성공][성공][유지][파괴] — 0~999 난수가 떨어지는 구간 그대로
	var shake_y := fv.tap_pulse() * 3.0 if judging else 0.0
	var bar := Rect2(x, y + 50 + shake_y, r.size.x - 36, 30)
	var bx := bar.position.x
	for k in Balance.OUTCOMES:
		var w: float = bar.size.x * float(odds[k]) / ForgeRules.PRECISION
		if w <= 0.0:
			continue
		var seg := Rect2(bx, bar.position.y, w, bar.size.y)
		draw_rect(seg, OUT_COL[k].darkened(0.15))
		_pattern(seg, k)
		bx += w
	draw_rect(bar, Color(0, 0, 0, 0.6), false, 1.5)
	# 판정 바늘: 망치질마다 흔들리다가 마지막 한 방에 멈춘다
	var hl := ""
	if judging:
		var nv := fv.needle()
		if nv >= 0.0:
			var nx := bar.position.x + bar.size.x * clampf(nv, 0.0, 999.0) / ForgeRules.PRECISION
			var landed := fv.revealed()
			var ncol: Color = Color.WHITE if not landed else (OUT_COL[String(main.last_strike["outcome"])] as Color).lightened(0.4)
			draw_line(Vector2(nx, bar.position.y - 6), Vector2(nx, bar.end.y + 4), ncol, 3.0)
			draw_colored_polygon(PackedVector2Array([Vector2(nx, bar.position.y - 2), Vector2(nx - 8, bar.position.y - 13), Vector2(nx + 8, bar.position.y - 13)]), ncol)
			if landed:
				hl = main.last_strike["outcome"]
	# 결과별 행: 아이콘 · 이름 · 오르는 단계 · 확률
	var ry := y + 96
	for k in Balance.OUTCOMES:
		var row := Rect2(r.position.x + 8, ry, r.size.x - 16, 44)
		if k == hl:
			_panel(row, Color(OUT_COL[k].r, OUT_COL[k].g, OUT_COL[k].b, 0.22), OUT_COL[k], 6, 2)
		ForgeView.outcome_icon(self, k, Vector2(x + 12, ry + 22), 11, OUT_COL[k])
		_bold(Vector2(x + 32, ry + 29), Loc.t("outcome." + k), 18)
		var tag := ""
		var tag_col := C_GOOD
		match k:
			"great", "success":
				tag = "+%d" % gs.gain_for(k, power)
				tag_col = OUT_COL[k] if not power else Color(1.0, 0.6, 0.35)
			"break":
				if gs.guard > 0 and not judging:
					tag = Loc.t("odds.guarded")
					tag_col = Color(0.6, 0.88, 1.0)
		if tag != "":
			_bold(Vector2(x + 132, ry + 29), tag, 16, tag_col)
		var pc: int = odds[k]
		_bold(Vector2(xr, ry + 30), ForgeRules.format_short(pc), 22, C_TEXT if pc > 0 else C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
		ry += 46
	# 비용
	if gs.has_sword():
		var cy := y + 300
		_divider(x, xr, cy - 18)
		_txt(Vector2(x, cy + 4), Loc.t("odds.cost"), 15, C_MUTED)
		var cost: int = int(main.last_strike["cost"]) if judging else gs.strike_cost(power)
		if cost == 0 and gs.has_sword():
			_bold(Vector2(xr, cy + 4), Loc.t("odds.free"), 18, FEVER_COL, HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			_bold(Vector2(xr, cy + 4), _g(cost), 18, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT)


## 장착한 유물: 아이콘 + 이름 + 효과 한 줄. 방금 발동한 유물은 빛난다.
func _draw_relics(r: Rect2) -> void:
	var gs: GameState = main.view_state()
	var x := r.position.x + 18
	var fv: ForgeView = main.forge_view
	_divider(x, r.end.x - 18, r.position.y)
	_txt(Vector2(x, r.position.y + 22), Loc.t("tools.header", {"n": gs.tools.size(), "max": gs.max_tools()}), 13, C_MUTED)
	if gs.tools.is_empty():
		_txt(Vector2(x, r.position.y + 50), Loc.t("tools.none"), 13, C_DIM)
		return
	var row_h := 22.0 if gs.tools.size() <= 4 else 88.0 / gs.tools.size()
	for i in range(gs.tools.size()):
		var id: String = gs.tools[i]
		var py := r.position.y + 48 + i * row_h
		var f := fv.relic_flash(id)
		if f > 0.0:
			var col := Icons.tool_color(id)
			draw_rect(Rect2(x - 6, py - 15, r.size.x - 24, 21), Color(col.r, col.g, col.b, 0.3 * f))
		Icons.tool(self, id, Vector2(x + 8, py - 5), 10)
		var xr := r.end.x - 18
		var name := Loc.t("tool." + id)
		var fs := 13 if gs.tools.size() <= 4 else 11
		var nsz := _fit(Fonts.bold(), name, fs, 120.0)
		_bold(Vector2(x + 24, py), name, nsz, C_TEXT.lerp(Icons.tool_color(id), f))
		var room := xr - (x + 24) - Fonts.width(Fonts.bold(), name, nsz) - 10.0
		_txt_fit(Vector2(xr, py), Campaign.tool_short(id), fs - 1, room, C_MUTED.lerp(C_TEXT, f), HORIZONTAL_ALIGNMENT_RIGHT)


## 색에만 의존하지 않도록 결과마다 다른 무늬를 넣는다.
func _pattern(seg: Rect2, k: String) -> void:
	var c := Color(0, 0, 0, 0.28)
	match k:
		"great":
			var xx := seg.position.x + 5
			while xx < seg.end.x - 2:
				draw_circle(Vector2(xx, seg.get_center().y), 2.0, Color(1, 1, 1, 0.55))
				xx += 9
		"success":
			var xx := seg.position.x + 4
			while xx < seg.end.x:
				draw_line(Vector2(xx, seg.end.y - 2), Vector2(minf(xx + 8, seg.end.x), seg.position.y + 2), c, 2.0)
				xx += 8
		"break":
			var xx := seg.position.x + 6
			while xx < seg.end.x - 4:
				var cy := seg.get_center().y
				draw_line(Vector2(xx - 4, cy - 4), Vector2(xx + 4, cy + 4), c, 2.0)
				draw_line(Vector2(xx + 4, cy - 4), Vector2(xx - 4, cy + 4), c, 2.0)
				xx += 12


func _msg_color(kind: String) -> Color:
	match kind:
		"great":
			return OUT_COL["great"]
		"success":
			return C_GOOD
		"hold":
			return OUT_COL["hold"].lightened(0.2)
		"break":
			return C_BAD
		"guarded":
			return Color(0.6, 0.88, 1.0)
		"warn":
			return Color(1.0, 0.6, 0.45)
		"info":
			return C_TEXT
	return C_TEXT


func _draw_message() -> void:
	var m: String = main.message
	if m == "" or main.busy:
		return
	var kind: String = main.message_kind
	var age: float = main.message_time
	var col := _msg_color(kind)
	var a := 1.0 if age < 5.0 else maxf(0.55, 1.0 - (age - 5.0) * 0.2)
	var x := 640.0
	if kind == "warn":
		x += sin(age * 40.0) * 5.0 * exp(-age * 5.0)
	var size := _fit(Fonts.bold(), m, 20, 600)
	var w := Fonts.width(Fonts.bold(), m, size)
	if kind in ["great", "success", "hold", "break", "guarded"]:
		ForgeView.outcome_icon(self, kind, Vector2(x - w * 0.5 - 18, MSG_Y - 7), 9, col, a)
	elif kind == "warn":
		_txt(Vector2(x - w * 0.5 - 18, MSG_Y), "!", 20, Color(col.r, col.g, col.b, a), HORIZONTAL_ALIGNMENT_CENTER, Fonts.bold())
	_bold(Vector2(x, MSG_Y), m, size, Color(col.r, col.g, col.b, a), HORIZONTAL_ALIGNMENT_CENTER, 4)


## 대장간 밖(장터·이벤트 등)의 안내·경고 문구: 화면 아래쪽에 잠깐 띄운다
func _draw_floating_message() -> void:
	var m: String = main.message
	if m == "":
		return
	var age: float = main.message_time
	var col := _msg_color(main.message_kind)
	var a := clampf((3.0 - age) / 0.6, 0.0, 1.0)
	var size := _fit(Fonts.bold(), m, 17, 900)
	var w := Fonts.width(Fonts.bold(), m, size) + 48
	var r := Rect2(640 - w * 0.5, 622, w, 36)
	_panel(r, Color(0.06, 0.045, 0.04, 0.95 * a), Color(col.r, col.g, col.b, 0.8 * a), 18, 2)
	_bold(Vector2(640, r.position.y + 24), m, size, Color(col.r, col.g, col.b, a), HORIZONTAL_ALIGNMENT_CENTER)


func _draw_tip() -> void:
	var tip: String = main.tutorial_tip()
	if tip == "":
		return
	var size := _fit(Fonts.body(), tip, 15, 900)
	var w := Fonts.width(Fonts.body(), tip, size) + 80
	var r := Rect2(640 - w * 0.5, 64, w, 34)
	_panel(r, Color(0.12, 0.09, 0.04, 0.92), C_ACCENT, 17, 2)
	_bold(Vector2(r.position.x + 18, r.position.y + 23), "TIP", 13, C_ACCENT)
	_txt(Vector2(r.position.x + 56, r.position.y + 23), tip, size, C_TEXT)


## 안내가 떠 있으면 결과 한 줄은 숨긴다 (화살표와 겹치지 않게)
func _coach_on() -> bool:
	var key := String(main.coach_step().get("target", ""))
	return key != "" and key == _coach_key and _coach_t > COACH_DELAY


## 처음 하는 사람 안내: 화면을 어둡게 하고 눌러야 할 곳만 밝힌 뒤, 화살표 + 버튼 그림 + 짧은 글
func _draw_coach() -> void:
	var c: Dictionary = main.coach_step()
	var key := String(c.get("target", ""))
	if key != _coach_key:
		_coach_key = key
		_coach_t = 0.0
	if key == "":
		return
	var a := clampf((_coach_t - COACH_DELAY) / COACH_FADE, 0.0, 1.0)
	if a <= 0.0:
		return
	var hole := _coach_rect(key).grow(8)
	var dim := Color(0, 0, 0, 0.62 * a)
	draw_rect(Rect2(0, 0, 1280, hole.position.y), dim)
	draw_rect(Rect2(0, hole.end.y, 1280, 720 - hole.end.y), dim)
	draw_rect(Rect2(0, hole.position.y, hole.position.x, hole.size.y), dim)
	draw_rect(Rect2(hole.end.x, hole.position.y, 1280 - hole.end.x, hole.size.y), dim)
	var pulse := 0.55 + 0.45 * sin(t * 5.0)
	_panel(hole, Color(0, 0, 0, 0), Color(C_ACCENT.r, C_ACCENT.g, C_ACCENT.b, pulse * a), 16, 4)
	# 글 상자: 버튼이면 위에, 확률 칸이면 왼쪽에
	var text := String(c.get("text", ""))
	var action := String(c.get("action", ""))
	if action != "" and main.device_style == "mouse":
		action = "confirm"          # 마우스는 클릭 그림
	var gw := (_glyph_width(action) + 12.0) if action != "" else 0.0
	var size := 24
	var w := Fonts.width(Fonts.bold(), text, size) + gw + 44
	var bob := sin(t * 6.0) * 7.0
	var box: Rect2
	var tip: Vector2
	var dir: Vector2
	if key == "odds":
		box = Rect2(hole.position.x - 70 - w, hole.position.y + 120, w, 54)
		tip = Vector2(hole.position.x - 8 + bob, box.get_center().y)
		dir = Vector2.RIGHT
	else:
		box = Rect2(clampf(hole.get_center().x - w * 0.5, 16, 1264 - w), hole.position.y - 122, w, 54)
		tip = Vector2(hole.get_center().x, hole.position.y - 8 + bob)
		dir = Vector2.DOWN
	_panel(box, Color(0.16, 0.1, 0.05, 0.97 * a), Color(C_ACCENT.r, C_ACCENT.g, C_ACCENT.b, a), 27, 3)
	var x := box.position.x + 22
	if action != "":
		_glyph(Vector2(x + gw * 0.5 - 6, box.get_center().y), action, false)
		x += gw
	_bold(Vector2(x, box.get_center().y + 9), text, size, Color(1, 0.95, 0.85, a))
	# 화살표 (끝이 대상 쪽)
	var side := Vector2(-dir.y, dir.x)
	var base := tip - dir * 26.0
	var col := Color(C_ACCENT.r, C_ACCENT.g, C_ACCENT.b, a)
	draw_colored_polygon(PackedVector2Array([tip, base + side * 15.0, base - side * 15.0]), col)
	draw_line(base, base - dir * 30.0, col, 9.0, true)


func _coach_rect(key: String) -> Rect2:
	var x0 := 640.0 - (BTN_W * 3 + BTN_GAP * 2) * 0.5
	match key:
		"strike":
			return Rect2(x0, BTN_Y, BTN_W, BTN_H)
		"power":
			return Rect2(x0 + (BTN_W + BTN_GAP), BTN_Y, BTN_W, BTN_H)
		"deliver":
			return Rect2(x0 + 2 * (BTN_W + BTN_GAP), BTN_Y, BTN_W, BTN_H)
		"odds":
			return Rect2(RIGHT.position.x, RIGHT.position.y, RIGHT.size.x, RIGHT.size.y - 126)
	return Rect2()


func _draw_action_bar() -> void:
	var gs: GameState = main.view_state()
	var in_forge: bool = main.screen == Main.Screen.FORGE
	var x0 := 640.0 - (BTN_W * 3 + BTN_GAP * 2) * 0.5
	var specs := []
	# 망치질
	var s_ok := gs.can_strike(false)
	var s_sub := ("−" + _g(gs.strike_cost(false))) if s_ok else (gs.strike_block_reason(false) if gs.has_sword() else "")
	if s_ok and gs.in_fever():
		s_sub = Loc.t("odds.free")
	specs.append({"title": Loc.t("btn.strike"), "sub": s_sub, "ok": s_ok, "action": "confirm"})
	# 강타
	var p_ok := gs.can_strike(true)
	var p_sub := gs.strike_block_reason(true) if gs.has_sword() else ""
	if p_ok:
		var pb := float(gs.mods()["power_break_mul"])
		var pcost := ("−" + _g(gs.strike_cost(true))) if not gs.in_fever() else Loc.t("odds.free")   # 비용 칸 (자리표시자 {g})
		p_sub = Loc.t("btn.power_sub", {"g": pcost, "b": _mul_text(snappedf(pb, 0.01))})
	specs.append({"title": Loc.t("btn.power"), "sub": p_sub, "ok": p_ok, "action": "power", "power": true})
	# 납품
	var d_ok := gs.can_deliver()
	var d_sub := Loc.t("btn.deliver_need", {"lv": gs.order.get("min_level", 0)})
	if d_ok:
		d_sub = "+" + _g(gs.current_reward())
	specs.append({"title": Loc.t("btn.deliver"), "sub": d_sub, "ok": d_ok, "action": "deliver"})
	for i in range(3):
		var sp: Dictionary = specs[i]
		var r := Rect2(x0 + i * (BTN_W + BTN_GAP), BTN_Y, BTN_W, BTN_H)
		var focused: bool = in_forge and main.forge_focus == i
		var ok: bool = sp["ok"]
		var accent := Color(1.0, 0.45, 0.25) if sp.get("power", false) else C_ACCENT
		if focused:
			var pulse := 0.85 + 0.15 * sin(t * 5.0)
			_framed(r.grow(2), Color(0.24, 0.15, 0.08, 0.97), "wood", TINT_FOCUS * Color(1, 1, 1, pulse) if not sp.get("power", false) else Color(1.6, 1.0, 0.8, pulse))
			_play_triangle(Vector2(r.position.x + 13, r.position.y + 32), accent)
		else:
			_framed(r, Color(0.08, 0.06, 0.05, 0.9), "wood")
		if main.busy:
			draw_rect(r, Color(0, 0, 0, 0.25))
		var tcol := C_TEXT if ok else C_DIM
		_ttl_fit(Vector2(r.position.x + 32, r.position.y + 46), sp["title"], 34, BTN_W - 90, accent if (focused and ok) else tcol)
		_txt_fit(Vector2(r.position.x + 32, r.position.y + 74), sp["sub"], 15, BTN_W - 44, C_MUTED if ok else Color(C_BAD.r, C_BAD.g, C_BAD.b, 0.85))
		# 오른쪽 위 버튼 표기: 포커스된 버튼은 확인 버튼, 나머지는 단축키
		var glyph_action := "confirm" if focused else String(sp["action"])
		if i == 0 and not focused:
			glyph_action = ""
		if glyph_action != "":
			var gw := _glyph_width(glyph_action)
			_glyph(Vector2(r.end.x - 14 - gw * 0.5, r.position.y + 24), glyph_action, true)
		if in_forge:
			_reg(r, "forge", i)


# ─── 의뢰 선택 ───────────────────────────────────────────────
func _offer_tag(o: Dictionary, i: int, count: int) -> String:
	if o.get("boss", false):
		return Loc.t("tag.boss")
	if count == 1:
		return Loc.t("tag.single")
	return Loc.t("tag.safe") if i == 0 else Loc.t("tag.bold")


func _draw_order_select() -> void:
	var gs: GameState = main.view_state()
	_dim(0.72)
	var offers: Array = gs.offers
	_ttl(Vector2(640, 110), Loc.t("select.title"), 38, C_ACCENT, HORIZONTAL_ALIGNMENT_CENTER, 6)
	var n := offers.size()
	var cw := 400.0
	var gap := 28.0
	var x0 := 640.0 - (n * cw + (n - 1) * gap) * 0.5
	for i in range(n):
		_offer_card(Rect2(x0 + i * (cw + gap), 150, cw, 400), offers[i], i, n)


func _offer_card(r: Rect2, o: Dictionary, i: int, count: int) -> void:
	var gs: GameState = main.view_state()
	var focused: bool = main.menu_index == i
	var special: bool = o.get("boss", false)
	if focused:
		_framed(r.grow(3), Color(0.2, 0.13, 0.07, 0.98), "metal", TINT_FOCUS)
	else:
		_framed(r, Color(0.075, 0.057, 0.05, 0.97), "metal", TINT_STAR * 0.8 if special else TINT_WOOD)
	_reg(r, "menu", i)
	var x := r.position.x + 28
	var xr := r.end.x - 28
	var y := r.position.y
	_bold(Vector2(x, y + 34), _offer_tag(o, i, count), 16, C_STAR if special else (C_GOOD if i == 0 else C_ACCENT))
	if focused:
		_play_triangle(Vector2(x - 12, y + 29), C_ACCENT)
	var sid: String = o["sword"]
	SwordArt.draw(self, Vector2(x + 26, y + 104), 0.0, 0.3, sid, int(o["min_level"]), 30.0, 1.0, t)
	_bold_fit(Vector2(x + 140, y + 84), Loc.t("sword." + sid), 18, r.size.x - 180, C_MUTED)
	_ttl_fit(Vector2(x + 140, y + 124), Loc.t("order.min_level", {"lv": o["min_level"]}), 36, xr - x - 140, C_ACCENT)
	_divider(x, xr, y + 160)
	# 보상 (크게)
	_coin_icon(Vector2(x + 14, y + 200), 14)
	_ttl(Vector2(x + 38, y + 214), _g(int(o["reward"])), 38, Color(1.0, 0.88, 0.5))
	# 마지막 고비의 파괴 확률
	var risk: int = ForgeRules.get_odds(sid, int(o["min_level"]) - 1, gs.mods())["break"]
	_txt(Vector2(x, y + 248), Loc.t("select.risk", {"lv": int(o["min_level"]) - 1}), 15, C_MUTED)
	_bold(Vector2(xr, y + 248), ForgeRules.format_short(risk), 18, C_BAD.lerp(C_TEXT, 0.3) if risk > 0 else C_GOOD, HORIZONTAL_ALIGNMENT_RIGHT)
	# 부서지면 다시 사야 하는 새 검 값 (높은 단계 주문일수록 비싸다)
	_txt(Vector2(x, y + 274), Loc.t("select.blank"), 15, C_MUTED)
	_bold(Vector2(xr, y + 274), _g(ForgeRules.blank_cost(sid, int(o["min_level"]))), 16, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	_divider(x, xr, y + 290)
	var objs: Array = o.get("objectives", [])
	for k in range(objs.size()):
		var yy := y + 320 + k * 28
		Icons.star(self, Vector2(x + 8, yy - 5), 8.5, false, C_STAR)
		_txt_fit(Vector2(x + 26, yy), Objectives.label(objs[k]), 16, r.size.x - 80, C_TEXT)


# ─── 장터 ────────────────────────────────────────────────────
func _draw_shop() -> void:
	var gs: GameState = main.view_state()
	var r := Rect2(110, 62, 1060, 596)
	_modal(r, 0.6)
	var x := r.position.x + 32
	var y := r.position.y
	_ttl(Vector2(x, y + 50), Loc.t("shop.title"), 36, C_ACCENT)
	_coin_icon(Vector2(r.end.x - 150, y + 40), 12)
	_bold(Vector2(r.end.x - 32, y + 48), _g(gs.gold), 22, Color(1.0, 0.88, 0.5), HORIZONTAL_ALIGNMENT_RIGHT)
	_divider(x, r.end.x - 32, y + 70)
	var items: Array = main.menu_items()
	var replacing: bool = main.shop_replace_id != ""
	var lx := x
	var lw := 500.0
	var focus_it: Dictionary = items[clampi(main.menu_index, 0, items.size() - 1)] if items.size() > 0 else {}
	if replacing:
		_bold(Vector2(lx, y + 100), Loc.t("shop.replace_title", {"tool": Loc.t("tool." + main.shop_replace_id)}), 18, C_ACCENT)
		_txt(Vector2(lx, y + 124), Loc.t("shop.replace_sub", {"pct": int(Balance.TOOL_SELL_RATE * 100)}), 14, C_MUTED)
	var gold_col := Color(1.0, 0.88, 0.5)
	for i in range(items.size()):
		var it: Dictionary = items[i]
		var ry := (y + 146 if replacing else y + 88) + i * 72
		var row := Rect2(lx, ry, lw, 64)
		var focused: bool = main.menu_index == i
		var enabled: bool = it.get("enabled", true)
		_focus_box(row, focused, enabled)
		if focused:
			_play_triangle(Vector2(row.position.x + 14, row.get_center().y), C_ACCENT)
		_reg(row, "menu", i)
		var col := C_TEXT if enabled else C_DIM
		match it["id"]:
			"tool", "slot":
				var tid: String = it["tool"]
				Icons.tool(self, tid, Vector2(row.position.x + 52, row.get_center().y), 21, 1.0 if enabled else 0.5)
				_bold_fit(Vector2(row.position.x + 86, ry + 27), Loc.t("tool." + tid), 18, 270, col)
				_txt_fit(Vector2(row.position.x + 86, ry + 49), Campaign.tool_short(tid), 13, 290, C_MUTED)
				var price := _g(gs.tool_price(tid)) if it["id"] == "tool" else "+" + _g(gs.tool_refund(int(it["index"])))
				_bold(Vector2(row.end.x - 18, ry + 39), price, 19, gold_col if enabled else C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
			"reroll":
				_reroll_icon(Vector2(row.position.x + 52, row.get_center().y), col)
				_bold(Vector2(row.position.x + 86, ry + 39), Loc.t("shop.reroll"), 18, col)
				_bold(Vector2(row.end.x - 18, ry + 39), _g(int(gs.shop.get("reroll_cost", 0))), 19, gold_col if enabled else C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
			"leave", "cancel_replace":
				_ttl(Vector2(row.get_center().x, row.get_center().y + 11), it["label"], 26, C_ACCENT if focused else C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	if not replacing and gs.shop.get("tools", []).is_empty():
		_txt(Vector2(lx + 20, y + 120), Loc.t("shop.sold_out"), 15, C_DIM)
	# 오른쪽: 고른 항목 설명 + 장착한 유물
	var px := r.position.x + 560
	var pw := r.end.x - 32 - px
	var card := Rect2(px, y + 88, pw, 176)
	_framed(card, Color(0.1, 0.075, 0.06, 0.95), "wood")
	var cx := card.position.x + 24
	var fid := String(focus_it.get("id", ""))
	if fid in ["tool", "slot"]:
		var tid: String = focus_it["tool"]
		Icons.tool(self, tid, Vector2(cx + 46, card.position.y + 72), 46)
		_ttl_fit(Vector2(cx + 112, card.position.y + 66), Loc.t("tool." + tid), 30, pw - 150, Icons.tool_color(tid).lerp(C_TEXT, 0.4))
		_bold_fit(Vector2(cx + 112, card.position.y + 104), Campaign.tool_short(tid), 22, pw - 150, C_GOOD)
		if String(Balance.TOOLS[tid]["unlock"]) != "":
			_txt(Vector2(card.end.x - 20, card.position.y + 30), Loc.t("shop.unlocked_tool"), 13, C_STAR, HORIZONTAL_ALIGNMENT_RIGHT)
		if fid == "tool":
			var block := gs.buy_tool_block(tid)
			if block == Loc.t("block.tools_full"):
				_txt_fit(Vector2(cx, card.end.y - 22), Loc.t("shop.full_hint"), 14, pw - 48, C_ACCENT)
			elif block != "":
				_txt_fit(Vector2(cx, card.end.y - 22), block, 14, pw - 48, C_BAD)
		else:
			_txt_fit(Vector2(cx, card.end.y - 22), Loc.t("shop.sell_line", {"g": _g(gs.tool_refund(int(focus_it["index"])))}), 14, pw - 48, C_ACCENT)
	elif fid == "reroll":
		_reroll_icon(Vector2(cx + 34, card.position.y + 50), C_TEXT)
		_ttl(Vector2(cx + 84, card.position.y + 60), Loc.t("shop.reroll"), 30, C_TEXT)
		Fonts.para(self, Fonts.body(), Vector2(cx, card.position.y + 124), Loc.t("shop.reroll_desc"), 18, C_TEXT, pw - 48)
	else:
		_ttl(Vector2(cx, card.position.y + 60), Loc.t("shop.leave_title"), 30, C_TEXT)
	# 장착한 유물 칸
	var ty := y + 300
	_bold(Vector2(px, ty), Loc.t("tools.header", {"n": gs.tools.size(), "max": gs.max_tools()}), 16, C_TEXT)
	for i in range(gs.max_tools()):
		var sr := Rect2(px + (i % 2) * (pw * 0.5 + 4), ty + 14 + (i / 2) * 58, pw * 0.5 - 4, 50)
		var hl: bool = replacing and main.menu_index == i
		_framed(sr, Color(0.09, 0.07, 0.06, 0.9), "wood", TINT_FOCUS if hl else TINT_WOOD.darkened(0.15))
		if i < gs.tools.size():
			var tid2: String = gs.tools[i]
			Icons.tool(self, tid2, Vector2(sr.position.x + 26, sr.get_center().y), 16)
			_bold_fit(Vector2(sr.position.x + 50, sr.position.y + 22), Loc.t("tool." + tid2), 14, sr.size.x - 58)
			_txt_fit(Vector2(sr.position.x + 50, sr.position.y + 40), Campaign.tool_short(tid2), 11, sr.size.x - 58, C_MUTED)
		else:
			_txt(Vector2(sr.get_center().x, sr.get_center().y + 5), Loc.t("tools.empty_slot"), 13, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)


func _reroll_icon(c: Vector2, col: Color) -> void:
	draw_arc(c, 14, -PI * 0.15, PI * 1.35, 20, col, 3.0, true)
	var tip := c + Vector2.from_angle(-PI * 0.15) * 14
	draw_colored_polygon(PackedVector2Array([tip + Vector2(-6, -6), tip + Vector2(7, -2), tip + Vector2(-1, 8)]), col)


# ─── 이벤트 ──────────────────────────────────────────────────
const EVENT_ICON := {"dice": "die", "fate_coin": "coin", "mystery_chest": "box", "wandering_smith": "hammer"}


func _draw_event() -> void:
	var gs: GameState = main.view_state()
	var ga: Dictionary = main.gamble_anim
	var ev: Dictionary = ga["ev"] if not ga.is_empty() else gs.event
	if ev.is_empty():
		return
	var id: String = ev["id"]
	var ea: Dictionary = main.event_args(ev)
	var r := Rect2(340, 100, 600, 480)
	_modal(r, 0.6)
	var cx := r.get_center().x
	var x := r.position.x + 36
	var y := r.position.y
	_bold(Vector2(cx, y + 40), Loc.t("event.header"), 15, C_ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	_ttl_fit(Vector2(cx, y + 88), Loc.t("event.%s.title" % id), 40, r.size.x - 72, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	if not ga.is_empty():
		_draw_gamble(Rect2(r.position.x, y + 110, r.size.x, r.size.y - 110), id, ga)
		return
	Icons.glyph(self, EVENT_ICON.get(id, "star"), Vector2(cx, y + 150), 34, C_ACCENT)
	_txt_fit(Vector2(cx, y + 218), Loc.t("event.%s.line" % id, ea), 18, r.size.x - 72, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	var items: Array = main.menu_items()
	for i in range(items.size()):
		var it: Dictionary = items[i]
		var row := Rect2(x, y + 250 + i * 98, r.size.x - 72, 86)
		var focused: bool = main.menu_index == i
		var enabled: bool = it.get("enabled", true)
		_focus_box(row, focused, enabled)
		if focused:
			_play_triangle(Vector2(row.position.x + 16, row.get_center().y), C_ACCENT)
		_reg(row, "menu", i)
		_ttl_fit(Vector2(row.position.x + 38, row.position.y + 38), it["label"], 26, row.size.x - 60, (C_ACCENT if focused else C_TEXT) if enabled else C_DIM)
		var sub: String = it.get("sub", "")
		var block := gs.event_option_block(i)
		if block != "":
			sub = block
		_txt_fit(Vector2(row.position.x + 38, row.position.y + 66), sub, 15, row.size.x - 60, C_MUTED if block == "" else C_BAD)


## 도박 연출: 주사위·동전·상자를 굴리다가 결과를 크게 보여 준다
func _draw_gamble(r: Rect2, id: String, ga: Dictionary) -> void:
	var cx := r.get_center().x
	var cy := r.position.y + 120
	var tt: float = ga["t"]
	var done: bool = ga["done"]
	var res: Dictionary = ga["r"]
	var win: bool = res.get("win", false)
	match id:
		"dice":
			var face := (int(tt * 14.0) % 6) + 1 if not done else (6 if win else 1)
			var rot := 0.0 if done else sin(tt * 23.0) * 0.4
			var bounce := 0.0 if done else absf(sin(tt * 11.0)) * -26.0 * (1.0 - clampf(tt / 1.2, 0.0, 1.0))
			_die(Vector2(cx, cy + bounce), 44, face, rot, C_TEXT if not done else (C_GOOD if win else C_BAD))
		"fate_coin":
			var sx := absf(cos(tt * 18.0)) if not done else 1.0
			var cc := Vector2(cx, cy - (0.0 if done else absf(sin(tt * 5.0)) * 30.0))
			var pts := PackedVector2Array()
			for i in range(28):
				var a := i * TAU / 28.0
				pts.append(cc + Vector2(cos(a) * 46 * maxf(sx, 0.08), sin(a) * 46))
			draw_colored_polygon(pts, Color(0.95, 0.75, 0.25) if (not done or win) else Color(0.55, 0.5, 0.45))
			if sx > 0.5:
				if done and not win:
					draw_line(cc + Vector2(-18, -18), cc + Vector2(18, 18), Color(0.3, 0.25, 0.2), 6.0, true)
					draw_line(cc + Vector2(18, -18), cc + Vector2(-18, 18), Color(0.3, 0.25, 0.2), 6.0, true)
				else:
					Icons.star(self, cc, 24 * sx, true, Color(0.55, 0.33, 0.06))
		"mystery_chest":
			var wob := 0.0 if done else sin(tt * 30.0) * 6.0 * clampf(tt, 0.0, 1.0)
			Icons.glyph(self, "box", Vector2(cx + wob, cy), 48, Color(0.75, 0.55, 0.95))
			if done and win and res.has("tool"):
				Icons.tool(self, String(res["tool"]), Vector2(cx, cy - 70), 26)
	if done:
		var pop := 1.0 + 0.4 * exp(-(tt - Main.GAMBLE_SPIN) * 8.0)
		_ttl(Vector2(cx, cy + 120), Loc.t("event.result_win") if win else Loc.t("event.result_lose"), int(54 * pop), C_GOOD if win else C_BAD, HORIZONTAL_ALIGNMENT_CENTER, 8)
		var sub := ""
		match id:
			"dice":
				sub = ("+" if win else "−") + _g(int(res.get("gold", 0)))
			"fate_coin":
				sub = Loc.t("event.fate_coin.next", {"m": _mul_text(float(Balance.EVENTS["fate_coin"]["win" if win else "lose"]))})
			"mystery_chest":
				sub = Loc.t("tool." + String(res["tool"])) if win and res.has("tool") else Loc.t("event.mystery_chest.empty")
		_bold(Vector2(cx, cy + 166), sub, 24, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)


func _die(c: Vector2, s: float, face: int, rot: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for p in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		pts.append(c + (p * s).rotated(rot))
	draw_colored_polygon(pts, Color(0.95, 0.93, 0.88))
	var o := pts.duplicate()
	o.append(pts[0])
	draw_polyline(o, col, 4.0, true)
	var pips := {
		1: [Vector2(0, 0)], 2: [Vector2(-0.5, -0.5), Vector2(0.5, 0.5)],
		3: [Vector2(-0.5, -0.5), Vector2(0, 0), Vector2(0.5, 0.5)],
		4: [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)],
		5: [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0, 0), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)],
		6: [Vector2(-0.5, -0.55), Vector2(0.5, -0.55), Vector2(-0.5, 0), Vector2(0.5, 0), Vector2(-0.5, 0.55), Vector2(0.5, 0.55)],
	}
	for p in pips[face]:
		draw_circle(c + (p * s).rotated(rot), s * 0.13, Color(0.15, 0.1, 0.08) if face != 1 else C_BAD)


# ─── 일시 정지·확인 ───────────────────────────────────────────
func _draw_pause() -> void:
	var r := Rect2(420, 48, 440, 616)
	_modal(r)
	_ttl(Vector2(r.get_center().x, r.position.y + 62), Loc.t("pause.title"), 40, C_ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	var items: Array = main.menu_items()
	_menu_list(items, r.get_center().x, r.position.y + 92, 360, 62)
	# 환생 항목 옆 불꽃 아이콘
	for i in range(items.size()):
		if items[i].get("rebirth", false):
			var cy := r.position.y + 92 + i * 62 + 27
			var lw := minf(Fonts.width(Fonts.bold(), String(items[i]["label"]), 22), 300.0)
			Icons.glyph(self, "flame", Vector2(r.get_center().x - lw * 0.5 - 18, cy), 10, EMBER_COL if items[i].get("enabled", true) else C_DIM)
	_txt(Vector2(r.get_center().x, r.end.y - 18), Loc.t("pause.autosave"), 13, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_confirm() -> void:
	var gs: GameState = main.state
	var kind := String(main.confirm_kind)
	var cx := 640.0
	if kind == "rebirth":
		var r2 := Rect2(370, 150, 540, 400)
		_modal(r2, 0.7)
		var y2 := r2.position.y
		_ttl(Vector2(cx, y2 + 64), Loc.t("confirm.rebirth"), 38, EMBER_COL, HORIZONTAL_ALIGNMENT_CENTER, 6)
		var n := gs.rebirth_embers() + gs.move_bonus()
		Icons.glyph(self, "flame", Vector2(cx - 70, y2 + 118), 22, EMBER_COL)
		_ttl(Vector2(cx + 20, y2 + 136), "+%d" % n, 52, EMBER_COL.lerp(Color.WHITE, 0.2), HORIZONTAL_ALIGNMENT_CENTER, 6)
		var sub := Loc.t("confirm.rebirth_sub")
		if gs.can_move():
			sub = Loc.t("confirm.rebirth_move", {"place": place_name(gs.location_index() + 1)})
		_txt_fit(Vector2(cx, y2 + 186), sub, 16, r2.size.x - 50, C_GOOD if gs.can_move() else C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		_txt_fit(Vector2(cx, y2 + 212), Loc.t("confirm.rebirth_reset"), 14, r2.size.x - 50, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
		_menu_list(main.menu_items(), cx, y2 + 236, 260, 64)
		return
	var r := Rect2(400, 220, 480, 270)
	_modal(r, 0.7)
	var what := Loc.t("confirm." + kind)
	_bold_fit(Vector2(cx, r.position.y + 52), what, 24, r.size.x - 40, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_txt_fit(Vector2(cx, r.position.y + 82), Loc.t("confirm.%s_sub" % kind), 15, r.size.x - 40, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_menu_list(main.menu_items(), cx, r.position.y + 106, 240, 64)


# ─── 납품 완료 ───────────────────────────────────────────────
func _draw_order_done() -> void:
	var gs: GameState = main.view_state()
	var d: Dictionary = gs.last_delivery
	if d.is_empty():
		return
	var o: Dictionary = d["order"]
	var r := Rect2(360, 70, 560, 530)
	_modal(r, 0.5)
	var cx := r.get_center().x
	var x := r.position.x + 40
	var xr := r.end.x - 40
	var y := r.position.y
	var pop := 1.0 + 0.25 * exp(-main.message_time * 6.0)
	_ttl(Vector2(cx, y + 62), Loc.t("done.title"), int(44 * pop), C_GOOD, HORIZONTAL_ALIGNMENT_CENTER, 8)
	_bold(Vector2(cx, y + 94), "%s +%d" % [Loc.t("sword." + String(d["sword_id"])), int(d["level"])], 18, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	var total: int = int(d["reward"]) + int(d["bonus"])
	_coin_icon(Vector2(cx - 140, y + 146), 20)
	_ttl(Vector2(cx + 10, y + 168), "+" + _g(total), 58, Color(1.0, 0.86, 0.42), HORIZONTAL_ALIGNMENT_CENTER, 8)
	# 계산 내역: 숫자만
	var rows: Array = [[Loc.t("done.base"), _g(int(o["reward"])), C_TEXT]]
	var over: int = d["over"]
	if over > 0:
		rows.append([Loc.t("done.over", {"n": over}), _mul_text(snappedf(pow(1.0 + Balance.OVER_LEVEL_BONUS, over), 0.01)), C_ACCENT])
	if int(d.get("combo", 0)) > 0:
		rows.append([Loc.t("done.combo", {"n": d["combo"]}), _mul_text(snappedf(float(d["combo_mul"]), 0.01)), C_ACCENT])
	if not is_equal_approx(float(d.get("reward_mul", 1.0)), 1.0):
		rows.append([Loc.t("done.mul"), _mul_text(snappedf(float(d["reward_mul"]), 0.01)), C_ACCENT])
	if String(d.get("coin", "")) != "":
		var cw: bool = d["coin"] == "win"
		rows.append([Loc.t("tool.gambler_coin"), _mul_text(float(Balance.TOOLS["gambler_coin"]["coin_win" if cw else "coin_lose"])), C_GOOD if cw else C_BAD])
	if d.get("lottery", false):
		rows.append([Loc.t("tool.lottery_ticket"), _mul_text(float(Balance.TOOLS["lottery_ticket"]["lottery_mul"])), C_STAR])
	var ry := y + 210
	for i in range(rows.size()):
		_txt(Vector2(x, ry + i * 24), rows[i][0], 15, C_MUTED)
		_bold(Vector2(xr, ry + i * 24), rows[i][1], 16, rows[i][2], HORIZONTAL_ALIGNMENT_RIGHT)
	ry += rows.size() * 24 - 8
	_divider(x, xr, ry)
	var objs: Array = d["objectives"]
	for i in range(objs.size()):
		var res: Dictionary = objs[i]
		var yy := ry + 28 + i * 26
		var anim_on: bool = main.message_time > 0.35 + i * 0.25
		if anim_on:
			_obj_icon(Vector2(x + 9, yy - 5), "done" if res["ok"] else "fail", 9.0)
		_txt_fit(Vector2(x + 26, yy), Objectives.label(res["obj"]), 15, r.size.x - 200, C_TEXT if res["ok"] else C_DIM)
		if anim_on and res["ok"]:
			_bold(Vector2(xr, yy), "+" + _g(int(res["gold"])), 15, C_STAR, HORIZONTAL_ALIGNMENT_RIGHT)
	_menu_list(main.menu_items(), cx, r.end.y - 76, 280, 60)


# ─── 파산 (강제 환생) ─────────────────────────────────────────
func _draw_gameover() -> void:
	var gs: GameState = main.state
	var lr: Dictionary = gs.meta.get("last_rebirth", {})
	_dim(0.8)
	var r := Rect2(360, 100, 560, 480)
	_framed(r, Color(0.07, 0.045, 0.04, 0.97), "metal", TINT_BAD)
	var cx := r.get_center().x
	var y := r.position.y
	ForgeView.outcome_icon(self, "break", Vector2(cx, y + 64), 26, C_BAD)
	_ttl(Vector2(cx, y + 150), Loc.t("over.title"), 60, C_BAD, HORIZONTAL_ALIGNMENT_CENTER, 8)
	_txt_fit(Vector2(cx, y + 190), Loc.t("over.sub"), 17, r.size.x - 40, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_life_summary(lr, cx, y + 232, r.size.x - 60)
	Icons.glyph(self, "flame", Vector2(cx - 60, y + 290), 18, EMBER_COL)
	_ttl(Vector2(cx + 20, y + 306), "+%d" % (int(lr.get("earned", 0)) + int(lr.get("bonus", 0))), 44, EMBER_COL, HORIZONTAL_ALIGNMENT_CENTER, 6)
	_txt_fit(Vector2(cx, y + 336), Loc.t("over.penalty", {"pct": int(round(Balance.EMBER_BANKRUPT_MUL * 100))}), 14, r.size.x - 40, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	_menu_list(main.menu_items(), cx, y + 372, 300, 62)


## 지난 삶 한 줄 요약: 주문 · 최고 단계 · 번 금화
func _life_summary(lr: Dictionary, cx: float, y: float, w: float) -> void:
	if lr.is_empty():
		return
	var line := Loc.t("life.summary", {"n": int(lr.get("deliveries", 0)), "lv": int(lr.get("best_level", 0)),
		"gold": _g(int(lr.get("gold_earned", 0)))})
	_txt_fit(Vector2(cx, y), line, 16, w, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)


# ─── 새 대장간 도착 ───────────────────────────────────────────
func _draw_arrival() -> void:
	var gs: GameState = main.state
	var li := gs.location_index()
	var loc := Campaign.location(li)
	_dim(0.82)
	var r := Rect2(300, 70, 680, 540)
	_framed(r, Color(0.07, 0.055, 0.045, 0.98), "metal", TINT_STAR)
	var cx := r.get_center().x
	var y := r.position.y
	var pop := 1.0 + 0.25 * exp(-main.message_time * 5.0)
	_bold(Vector2(cx, y + 46), Loc.t("arrive.header"), 18, C_ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	Icons.glyph(self, LOC_ICON.get(String(loc["id"]), "house"), Vector2(cx, y + 104), 34 * pop, C_STAR)
	_ttl_fit(Vector2(cx, y + 190), place_name(li), int(54 * pop), r.size.x - 60, C_STAR, HORIZONTAL_ALIGNMENT_CENTER, 10)
	_divider(r.position.x + 60, r.end.x - 60, y + 216)
	# 혜택 목록
	var rows := _perk_rows(li)
	var bonus := int(gs.meta.get("last_rebirth", {}).get("bonus", 0))
	if bonus > 0:
		rows.append([Loc.t("perk.bonus", {"n": bonus}), EMBER_COL])
	for i in range(rows.size()):
		var on: bool = main.message_time > 0.3 + i * 0.18
		if on:
			_bold(Vector2(cx, y + 256 + i * 36), rows[i][0], 21, rows[i][1], HORIZONTAL_ALIGNMENT_CENTER)
	_menu_list(main.menu_items(), cx, r.end.y - 82, 300, 62)


## 대장간 li에서 늘 받는 혜택 [[문구, 색], ...]
func _perk_rows(li: int) -> Array:
	var loc := Campaign.location(li)
	var rows: Array = [[Loc.t("perk.ember", {"m": _mul_text(float(loc["ember_mul"]))}), EMBER_COL]]
	var perks: Dictionary = loc.get("perks", {})
	if perks.has("great_add"):
		rows.append([Loc.t("perk.great", {"v": int(perks["great_add"])}), OUT_COL["great"]])
	if perks.has("reward_mul"):
		rows.append([Loc.t("perk.reward", {"v": int(round((float(perks["reward_mul"]) - 1.0) * 100))}), Color(1.0, 0.88, 0.5)])
	if perks.has("break_mul"):
		rows.append([Loc.t("perk.break", {"v": int(round((1.0 - float(perks["break_mul"])) * 100))}), Color(0.6, 0.88, 1.0)])
	if li > 0:
		for sid in loc.get("swords", []):
			if not (sid in Campaign.location(li - 1).get("swords", [])):
				rows.append([Loc.t("perk.sword", {"name": Loc.t("sword." + String(sid))}), C_TEXT])
	var new_ups := 0
	for uid in Balance.UPGRADE_IDS:
		if int(Balance.UPGRADES[uid]["loc"]) == li:
			new_ups += 1
	if new_ups > 0 and li > 0:
		rows.append([Loc.t("perk.upgrades", {"n": new_ups}), C_GOOD])
	return rows


# ─── 목표 (어디까지 가면 무엇을 받나 · 불씨로 무엇을 사나) ─────────────────
func _draw_goals() -> void:
	var gs: GameState = main.state
	var r := Rect2(70, 14, 1140, 650)
	_modal(r, 0.7)
	var x0 := r.position.x + 40
	var xr := r.end.x - 40
	_ttl(Vector2(x0, r.position.y + 58), Loc.t("goals.title"), 38, C_ACCENT)
	# 1) 대장간 길
	_draw_places(gs, Rect2(x0, r.position.y + 78, xr - x0, 92))
	# 2) 다음 목표 카드
	var li := gs.location_index()
	var has_next := Campaign.next_ready(li)
	var target := li + 1 if has_next else li
	var card := Rect2(x0, r.position.y + 182, xr - x0, 180)
	_framed(card, Color(0.13, 0.095, 0.06, 0.97), "metal", TINT_STAR)
	var tid := String(Campaign.location(target)["id"])
	var ic := Vector2(card.position.x + 74, card.position.y + 78)
	draw_circle(ic, 46, Color(0.08, 0.06, 0.05))
	draw_arc(ic, 46, 0, TAU, 40, C_STAR, 3.0, true)
	Icons.glyph(self, LOC_ICON.get(tid, "star") if has_next else "medal", ic, 22, C_STAR)
	var name := place_name(target) if has_next else Loc.t("goals.legend")
	_bold_fit(Vector2(ic.x, card.position.y + 152), name, 19, 150, C_STAR, HORIZONTAL_ALIGNMENT_CENTER)
	# 조건 + 진행 칸
	var mx := card.position.x + 170
	var need := gs.location_goal_count()
	var have := gs.goal_progress()
	_ttl(Vector2(mx, card.position.y + 72), Loc.t("goals.need", {"lv": gs.location_goal(), "n": need}), 34, C_TEXT)
	for k in range(need):
		var pr := Rect2(mx + k * 46, card.position.y + 90, 38, 38)
		var done := k < have
		_panel(pr, C_GOOD.darkened(0.35) if done else Color(0.08, 0.06, 0.05), C_GOOD if done else Color(0.35, 0.27, 0.18), 8, 2)
		if done:
			SwordArt.draw(self, pr.get_center() + Vector2(-14, 10), -0.75, 0.13, gs.sword_id if gs.sword_id != "" else "iron", gs.location_goal(), 20.0, 1.0, t)
	_bold(Vector2(mx + need * 46 + 8, card.position.y + 116), "%d / %d" % [mini(have, need), need], 20, C_GOOD if have >= need else C_MUTED)
	var status := ""
	if not has_next and int(gs.meta.get("legend", 0)) == 1:
		status = Loc.t("goals.legend_done")
	elif gs.can_move():
		status = Loc.t("goals.ready")
	elif has_next:
		status = Loc.t("goals.then")
	_bold(Vector2(mx, card.position.y + 160), status, 17, C_STAR if gs.can_move() else C_MUTED)
	# 가면 받는 것
	if has_next:
		var px := card.position.x + 640
		draw_line(Vector2(px - 24, card.position.y + 22), Vector2(px - 24, card.end.y - 22), Color(0.3, 0.22, 0.15), 1.0)
		_bold(Vector2(px, card.position.y + 40), Loc.t("goals.get"), 17, C_ACCENT)
		var rows := _perk_rows(target)
		var bonus := int(Campaign.location(target).get("move_bonus", 0))
		if bonus > 0:
			rows.append([Loc.t("perk.bonus", {"n": bonus}), EMBER_COL])
		for i in range(rows.size()):
			var col_x := px + (i / 4) * 220
			var room := 210.0 if i < 4 else card.end.x - 22 - col_x
			_bold_fit(Vector2(col_x, card.position.y + 74 + (i % 4) * 30), "· " + String(rows[i][0]), 16, room, rows[i][1])
	# 3) 환생 → 불씨 → 영구 강화
	var by := card.end.y + 14
	var eb := Rect2(x0, by, 260, 190)
	_framed(eb, Color(0.12, 0.07, 0.04, 0.97), "wood", Color(1.3, 0.85, 0.65))
	_ttl(Vector2(eb.get_center().x, eb.position.y + 40), Loc.t("goals.rebirth"), 28, EMBER_COL, HORIZONTAL_ALIGNMENT_CENTER)
	_txt(Vector2(eb.get_center().x, eb.position.y + 66), Loc.t("goals.rebirth_d"), 14, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	Icons.glyph(self, "flame", Vector2(eb.position.x + 56, eb.position.y + 118), 20, EMBER_COL)
	_txt(Vector2(eb.position.x + 92, eb.position.y + 106), Loc.t("goals.now"), 14, C_MUTED)
	_ttl(Vector2(eb.position.x + 92, eb.position.y + 138), "+" + _n(gs.rebirth_embers() + gs.move_bonus()), 30, EMBER_COL)
	_txt(Vector2(eb.position.x + 24, eb.end.y - 22), Loc.t("goals.have"), 14, C_MUTED)
	_bold(Vector2(eb.end.x - 24, eb.end.y - 22), _n(int(gs.meta.get("embers", 0))), 18, EMBER_COL, HORIZONTAL_ALIGNMENT_RIGHT)
	# 화살표
	var ax := eb.end.x + 22
	draw_colored_polygon(PackedVector2Array([Vector2(ax + 14, eb.get_center().y), Vector2(ax, eb.get_center().y - 12), Vector2(ax, eb.get_center().y + 12)]), EMBER_COL)
	# 영구 강화 10종
	var ub := Rect2(ax + 34, by, xr - ax - 34, 190)
	_framed(ub, Color(0.1, 0.075, 0.06, 0.97), "wood")
	_bold(Vector2(ub.position.x + 20, ub.position.y + 30), Loc.t("goals.shop"), 16, C_ACCENT)
	var n := Balance.UPGRADE_IDS.size()
	var cw := (ub.size.x - 40) / 5.0
	for i in range(n):
		var id: String = Balance.UPGRADE_IDS[i]
		var cr := Rect2(ub.position.x + 20 + (i % 5) * cw, ub.position.y + 44 + (i / 5) * 70, cw - 8, 64)
		var unlocked := gs.upgrade_unlocked(id)
		var col: Color = UP_COL.get(id, C_ACCENT) if unlocked else C_DIM
		_panel(cr, Color(0.13, 0.1, 0.075, 0.9) if unlocked else Color(0.07, 0.055, 0.05, 0.9), col.darkened(0.5), 8, 1)
		Icons.glyph(self, UP_ICON.get(id, "star"), Vector2(cr.position.x + 20, cr.position.y + 22), 11, col)
		_bold_fit(Vector2(cr.position.x + 38, cr.position.y + 28), Loc.t("up." + id), 14, cr.size.x - 44, C_TEXT if unlocked else C_DIM)
		var lv := gs.upgrade_level(id)
		var sub := up_effect(id, lv + 1) if (unlocked and lv < int(Balance.UPGRADES[id]["max"])) else (Loc.t("rebirth.max") if unlocked else Loc.t("rebirth.locked", {"place": place_name(int(Balance.UPGRADES[id]["loc"]))}))
		_txt_fit(Vector2(cr.position.x + 12, cr.position.y + 51), sub, 13, cr.size.x - 20, C_GOOD if unlocked else C_DIM)
	_menu_list(main.menu_items(), r.get_center().x, r.end.y - 68, 300, 54)


# ─── 영구 강화 (환생 직후) ───────────────────────────────────────
const UP_CARD := Vector2(214, 156)
const UP_GAP := 12.0


func _up_rect(i: int) -> Rect2:
	var cols := Main.REBIRTH_COLS
	var x0 := 640.0 - (cols * UP_CARD.x + (cols - 1) * UP_GAP) * 0.5
	return Rect2(x0 + (i % cols) * (UP_CARD.x + UP_GAP), 112 + (i / cols) * (UP_CARD.y + UP_GAP), UP_CARD.x, UP_CARD.y)


## 영구 강화 효과 문구: lv단계일 때의 값
func up_effect(id: String, lv: int) -> String:
	var u: Dictionary = Balance.UPGRADES[id]
	var step := float(u["step"])
	var v := ""
	match id:
		"steady_hand":
			v = str(int(round((1.0 - pow(1.0 - step, lv)) * 100)))
		"patron", "harvest":
			v = str(int(round(lv * step * 100)))
		"keen_eye":
			v = String.num(lv * step, 1).trim_suffix(".0")
		"instinct":
			v = str(int(round(lv * step * 100)))
		"power_master":
			v = _mul_text(snappedf(Balance.POWER_BREAK_MUL - lv * step, 0.01)).trim_prefix("×")
		_:
			v = str(int(round(lv * step)))
	return Loc.t("up.%s.fx" % id, {"v": v})


func _draw_rebirth() -> void:
	var gs: GameState = main.state
	_dim(0.86)
	var items: Array = main.menu_items()
	var n := Balance.UPGRADE_IDS.size()
	# 머리: 제목 · 지난 삶 요약 · 가진 불씨
	_ttl(Vector2(76, 62), Loc.t("rebirth.title"), 36, C_ACCENT)
	var lr: Dictionary = gs.meta.get("last_rebirth", {})
	if not lr.is_empty():
		var got := Loc.t("rebirth.got", {"n": int(lr.get("earned", 0)) + int(lr.get("bonus", 0)), "life": int(lr.get("life", 1))})
		_txt_fit(Vector2(76, 92), got, 15, 640, C_MUTED)
	var etxt := _n(int(gs.meta["embers"]))
	Icons.glyph(self, "flame", Vector2(1204 - Fonts.width(Fonts.title(), etxt, 40) - 26, 50), 16, EMBER_COL)
	_ttl(Vector2(1204, 66), etxt, 40, EMBER_COL, HORIZONTAL_ALIGNMENT_RIGHT, 6)
	_txt(Vector2(1204, 90), Loc.t("rebirth.embers"), 13, C_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	# 카드 5열 × 2줄
	for i in range(n):
		var id: String = Balance.UPGRADE_IDS[i]
		var cr := _up_rect(i)
		var focused: bool = main.menu_index == i
		var unlocked := gs.upgrade_unlocked(id)
		var lv := gs.upgrade_level(id)
		var mx := int(Balance.UPGRADES[id]["max"])
		var can: bool = items[i].get("enabled", false)
		var col: Color = UP_COL.get(id, C_ACCENT)
		var tint := TINT_FOCUS if focused else (TINT_WOOD if unlocked else TINT_DIM)
		_framed(cr.grow(2) if focused else cr, Color(0.11, 0.08, 0.06, 0.97) if unlocked else Color(0.06, 0.05, 0.045, 0.95), "wood", tint)
		_reg(cr, "menu", i)
		var x := cr.position.x + 14
		var ic := Vector2(x + 18, cr.position.y + 30)
		Icons.glyph(self, UP_ICON.get(id, "star"), ic, 15, col if unlocked else C_DIM)
		_bold_fit(Vector2(x + 44, cr.position.y + 36), Loc.t("up." + id), 17, cr.size.x - 64, C_TEXT if unlocked else C_DIM)
		if not unlocked:
			var place := place_name(int(Balance.UPGRADES[id]["loc"]))
			_txt_fit(Vector2(cr.get_center().x, cr.position.y + 98), Loc.t("rebirth.locked", {"place": place}), 14, cr.size.x - 24, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
			continue
		# 단계 칸
		var pw := minf(14.0, (cr.size.x - 28) / mx - 3)
		for k in range(mx):
			draw_rect(Rect2(x + k * (pw + 3), cr.position.y + 50, pw, 6), col if k < lv else Color(0.22, 0.18, 0.15))
		# 효과: 지금 → 다음
		var now_txt := up_effect(id, lv) if lv > 0 else "—"
		_txt_fit(Vector2(x, cr.position.y + 82), now_txt, 14, cr.size.x - 28, C_TEXT if lv > 0 else C_DIM)
		if lv < mx:
			_txt_fit(Vector2(x, cr.position.y + 104), "→ " + up_effect(id, lv + 1), 14, cr.size.x - 28, C_GOOD)
			Icons.glyph(self, "flame", Vector2(cr.end.x - 64, cr.end.y - 22), 8, EMBER_COL if can else C_DIM)
			_bold(Vector2(cr.end.x - 14, cr.end.y - 15), _n(gs.upgrade_cost(id)), 18, EMBER_COL if can else C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
		else:
			_bold(Vector2(cr.end.x - 14, cr.end.y - 15), Loc.t("rebirth.max"), 16, C_STAR, HORIZONTAL_ALIGNMENT_RIGHT)
	# 대장간 7곳
	_draw_places(gs, Rect2(76, 452, 1128, 92))
	# 새 삶 시작
	var start := Rect2(640 - 170, 566, 340, 58)
	var sf: bool = main.menu_index == n
	_focus_box(start, sf, true)
	if sf:
		_play_triangle(Vector2(start.position.x + 18, start.get_center().y), C_ACCENT)
	_ttl(Vector2(640, start.get_center().y + 11), Loc.t("rebirth.start"), 28, C_ACCENT if sf else C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_reg(start, "menu", n)


## 대장간 7곳: 지나온 곳 · 지금 · 다음(목표) · 준비 중
func _draw_places(gs: GameState, r: Rect2) -> void:
	var cnt := Campaign.location_count()
	var cur := gs.location_index()
	var step := r.size.x / cnt
	var cy := r.position.y + 30
	draw_line(Vector2(r.position.x + step * 0.5, cy), Vector2(r.end.x - step * 0.5, cy), Color(0.3, 0.22, 0.15), 3.0)
	for i in range(cnt):
		var c := Vector2(r.position.x + step * (i + 0.5), cy)
		var ready := Campaign.location_ready(i)
		var id := String(Campaign.location(i)["id"])
		var col := C_DIM
		if i < cur:
			col = C_ACCENT.darkened(0.2)
		elif i == cur:
			col = C_STAR
		elif ready:
			col = C_TEXT
		draw_circle(c, 22 if i == cur else 18, Color(0.1, 0.075, 0.06))
		draw_arc(c, 22 if i == cur else 18, 0, TAU, 32, col, 3.0 if i == cur else 2.0, true)
		Icons.glyph(self, LOC_ICON.get(id, "star"), c, 10 if i == cur else 8, col)
		_bold_fit(Vector2(c.x, cy + 44), Loc.t("loc." + id), 14 if i == cur else 13, step - 8, col, HORIZONTAL_ALIGNMENT_CENTER)
		var sub := ""
		var sub_col := C_DIM
		if i == cur:
			sub = Loc.t("rebirth.here")
			sub_col = C_STAR
		elif i == cur + 1 and ready:
			sub = Loc.t("rebirth.goal", {"lv": gs.location_goal(), "n": gs.location_goal_count(), "have": gs.goal_progress()})
			sub_col = C_GOOD
		elif not ready:
			sub = Loc.t("rebirth.soon")
		if sub != "":
			_txt_fit(Vector2(c.x, cy + 64), sub, 12, step - 8, sub_col, HORIZONTAL_ALIGNMENT_CENTER)


# ─── 설정·조작법·도전과제 ───────────────────────────────────────
func _draw_settings() -> void:
	var r := Rect2(330, 36, 620, 626)
	_modal(r, 0.55)
	_ttl(Vector2(r.get_center().x, r.position.y + 56), Loc.t("menu.settings"), 40, C_ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	_menu_list(main.menu_items(), r.get_center().x, r.position.y + 82, 540, 64, 22)
	_txt(Vector2(r.get_center().x, r.end.y - 20), Loc.t("set.autosave"), 13, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)


func _page_tabs(r: Rect2, titles: Array, page: int) -> void:
	var n := titles.size()
	var tw := 150.0
	for i in range(n):
		var tr := Rect2(r.end.x - 40 - (n - i) * (tw + 8) + 8, r.position.y + 24, tw, 40)
		var on := i == page
		_panel(tr, Color(0.22, 0.14, 0.08, 0.95) if on else Color(0.09, 0.07, 0.06, 0.9), C_ACCENT if on else Color(0.3, 0.2, 0.13), 8, 2 if on else 1)
		_bold_fit(Vector2(tr.get_center().x, tr.get_center().y + 6), titles[i], 14, tw - 14, C_TEXT if on else C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		_reg(tr, "page", 0, i - page)


func _draw_achievements() -> void:
	var r := Rect2(110, 46, 1060, 612)
	_modal(r, 0.6)
	var x := r.position.x + 40
	var y := r.position.y
	_ttl(Vector2(x, y + 54), Loc.t("menu.achievements"), 34, C_ACCENT)
	_txt(Vector2(x, y + 80), Loc.t("ach.count", {"n": Profile.done_count(), "total": Balance.ACHIEVEMENTS.size()}), 14, C_MUTED)
	var pages: int = main.page_count()
	var titles: Array = []
	for i in range(pages):
		titles.append("%d / %d" % [i + 1, pages])
	_page_tabs(r, titles, main.ach_page)
	var start: int = main.ach_page * Main.ACH_PER_PAGE
	for i in range(Main.ACH_PER_PAGE):
		var ai := start + i
		if ai >= Balance.ACHIEVEMENTS.size():
			break
		var a: Dictionary = Balance.ACHIEVEMENTS[ai]
		var card := Rect2(x - 10 + (i % 2) * 500, y + 98 + (i / 2) * 106, 488, 98)
		var done := Profile.is_done(a["id"])
		_framed(card, Color(0.13, 0.095, 0.06, 0.95) if done else Color(0.08, 0.065, 0.055, 0.9), "wood", TINT_STAR if done else TINT_DIM)
		Icons.medal(self, a["icon"], Vector2(card.position.x + 44, card.get_center().y), 28, done, t)
		_bold_fit(Vector2(card.position.x + 88, card.position.y + 30), Loc.t("ach." + String(a["id"])), 18, 380, C_TEXT if done else C_MUTED)
		Fonts.para(self, Fonts.body(), Vector2(card.position.x + 88, card.position.y + 52), Loc.t("ach.%s.desc" % a["id"]), 13, C_MUTED if done else C_DIM, 380, HORIZONTAL_ALIGNMENT_LEFT, 3.0, 2)
		var n := int(a["n"])
		var bottom_y := card.end.y - 12
		if not done and n > 1:
			var v := mini(int(Profile.value_for(a)), n)
			var bw := 160.0
			draw_rect(Rect2(card.position.x + 88, bottom_y - 8, bw, 7), Color(0.2, 0.16, 0.12))
			draw_rect(Rect2(card.position.x + 88, bottom_y - 8, bw * v / float(n), 7), C_ACCENT.darkened(0.2))
			_txt(Vector2(card.position.x + 256, bottom_y), "%s / %s" % [_n(v), _n(n)], 11, C_DIM)
		var unlock: String = a.get("unlock", "")
		if unlock != "":
			var ul := Loc.t("ach.unlock_tool", {"tool": Loc.t("tool." + unlock)})
			_txt_fit(Vector2(card.end.x - 14, bottom_y), ul, 12, 200, C_STAR if done else C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	_menu_list(main.menu_items(), r.get_center().x, r.end.y - 62, 240, 54, 20)


func _draw_howto() -> void:
	var r := Rect2(90, 46, 1100, 612)
	_modal(r, 0.6)
	var x := r.position.x + 40
	var y := r.position.y
	var page: int = main.howto_page
	_ttl(Vector2(x, y + 54), Loc.t("menu.howto"), 32, C_ACCENT)
	var tabs: Array = []
	for i in range(Main.HOWTO_PAGES):
		tabs.append("%d. %s" % [i + 1, Loc.t("howto.tab%d" % i)])
	_page_tabs(r, tabs, page)
	_divider(x, r.end.x - 40, y + 80)
	var cy := y + 114
	match page:
		0:
			var cols := [x, x + 200, x + 500, x + 730]
			var hdr := [Loc.t("howto.c_action"), Loc.t("howto.c_pad"), Loc.t("howto.c_kb"), Loc.t("howto.c_mouse")]
			for i in range(4):
				_bold(Vector2(cols[i], cy), hdr[i], 15, C_ACCENT)
			var rows := [
				[Loc.t("btn.strike"), Loc.t("howto.p_select"), "Space · Enter", Loc.t("howto.m_select")],
				[Loc.t("btn.power"), Loc.t("howto.p_power"), "Q", Loc.t("howto.m_power")],
				[Loc.t("btn.deliver"), Loc.t("howto.p_deliver"), "E", Loc.t("howto.m_deliver")],
				[Loc.t("howto.r_move"), Loc.t("howto.p_move"), Loc.t("howto.k_move"), Loc.t("howto.m_move")],
				[Loc.t("howto.r_back"), Loc.t("howto.p_back"), "Esc · Backspace", Loc.t("howto.m_back")],
				[Loc.t("howto.r_pause"), "Start · Menu  /  Options", "P · Esc", Loc.t("howto.m_back")],
				[Loc.t("howto.r_full"), Loc.t("howto.p_full"), "F11", Loc.t("howto.p_full")],
			]
			for ri in range(rows.size()):
				var ry := cy + 38 + ri * 38
				if ri % 2 == 0:
					draw_rect(Rect2(x - 12, ry - 25, r.size.x - 56, 36), Color(1, 1, 1, 0.03))
				for ci in range(4):
					var f := Fonts.bold() if ci == 0 else Fonts.body()
					var size := _fit(f, rows[ri][ci], 17, (cols[ci + 1] - cols[ci] - 12) if ci < 3 else 300.0)
					Fonts.text(self, f, Vector2(cols[ci], ry), rows[ri][ci], size, C_TEXT if ci == 0 else C_MUTED)
			_txt_fit(Vector2(x, cy + 38 + rows.size() * 38 + 10), Loc.t("howto.note0"), 16, r.size.x - 80, C_GOOD)
		1:
			for i in range(4):
				var k: String = Balance.OUTCOMES[i]
				var ry := cy + i * 44
				ForgeView.outcome_icon(self, k, Vector2(x + 12, ry - 6), 12, OUT_COL[k])
				_bold(Vector2(x + 36, ry), Loc.t("outcome." + k), 19)
				_txt_fit(Vector2(x + 130, ry), Loc.t("howto.out_" + k), 16, 470, C_MUTED)
			var lines := [["btn.power", "howto.power"], ["order.combo", "howto.combo"], ["howto.over_t", "howto.over"], ["order.fever", "howto.fever"]]
			var args := {"b": _mul_text(Balance.POWER_BREAK_MUL), "c": _mul_text(Balance.POWER_COST_MUL),
				"pct": int(Balance.COMBO_STEP * 100), "max": int(Balance.COMBO_STEP * Balance.COMBO_MAX * 100),
				"over": int(Balance.OVER_LEVEL_BONUS * 100), "need": Balance.FEVER_NEED, "n": Balance.FEVER_STRIKES,
				"fb": int(round((1.0 - Balance.FEVER_BREAK_MUL) * 100))}
			for i in range(lines.size()):
				var ly := cy + 196 + i * 50
				_bold(Vector2(x, ly), Loc.t(lines[i][0]), 18, C_ACCENT)
				Fonts.para(self, Fonts.body(), Vector2(x + 110, ly), Loc.t(lines[i][1], args), 16, C_TEXT, 500, HORIZONTAL_ALIGNMENT_LEFT, 4.0, 2)
			# 단계별 기본 확률 그래프
			var gx := x + 650
			var gy := cy - 10
			_bold_fit(Vector2(gx, gy), Loc.t("howto.chart"), 14, 370, C_ACCENT)
			var gw := 360.0
			var gh := 260.0
			var top := gy + 16
			var n := Balance.BASE_ODDS.size()
			var bw := gw / n
			for lv in range(n):
				var o := ForgeRules.get_odds("rapier", lv)
				var by := top + gh
				for k in Balance.OUTCOMES:
					var hh: float = gh * float(o[k]) / ForgeRules.PRECISION
					draw_rect(Rect2(gx + lv * bw + 1, by - hh, bw - 2, hh), OUT_COL[k].darkened(0.1))
					by -= hh
				if lv % 4 == 0:
					_txt(Vector2(gx + lv * bw + bw * 0.5, top + gh + 16), "+%d" % lv, 11, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		2:
			var lines2 := [
				["howto.orders_t", "howto.orders_d"], ["howto.rebirth_t", "howto.rebirth_d"], ["howto.upgrade_t", "howto.upgrade_d"],
				["howto.place_t", "howto.place_d"], ["howto.obj_t", "howto.obj_d"], ["howto.tool_t", "howto.tool_d"],
				["howto.event_t", "howto.event_d"], ["howto.bankrupt_t", "howto.bankrupt_d"],
			]
			var args2 := {"max": Balance.MAX_TOOLS, "pct": int(Balance.OBJECTIVE_BONUS * 100),
				"goal": int(Campaign.location(0)["goal"]), "n": int(Campaign.location(0)["goal_count"]), "place": place_name(1),
				"bpct": int(round(Balance.EMBER_BANKRUPT_MUL * 100))}
			for i in range(lines2.size()):
				var ry := cy + i * 50
				_bold_fit(Vector2(x, ry), Loc.t(lines2[i][0]), 18, 200, C_ACCENT)
				Fonts.para(self, Fonts.body(), Vector2(x + 220, ry), Loc.t(lines2[i][1], args2), 16, C_MUTED, r.size.x - 300, HORIZONTAL_ALIGNMENT_LEFT, 4.0, 2)
		3:
			_draw_credits(x, cy, r.size.x - 80)
	_menu_list(main.menu_items(), r.get_center().x, r.end.y - 62, 240, 54, 20)


## 크레딧·라이선스 쪽: 엔진에 포함된 서드파티 구성 요소 이름은 엔진에서 직접 읽는다
const CREDIT_KNOWN := ["HarfBuzz", "ENet", "Mbed TLS", "SDL", "zlib", "libpng", "Jolt Physics", "OggVorbis"]


func _credit_components() -> Dictionary:
	var all: Array = []
	for c in Engine.get_copyright_info():
		var n := String(c["name"])
		if n != "Godot Engine":
			all.append(n)
	var shown: Array = []
	for k in CREDIT_KNOWN:
		for n in all:
			if String(n).begins_with(k) and not (k in shown):
				shown.append(k)
	return {"n": all.size(), "names": ", ".join(shown)}


func _draw_credits(x: float, y: float, w: float) -> void:
	var comp := _credit_components()
	var rows := [
		["howto.cr_made_t", "howto.cr_made_d", {}],
		["howto.cr_art_t", "howto.cr_art_d", {}],
		["howto.cr_engine_t", "howto.cr_engine_d", {}],
		["howto.cr_freetype_t", "howto.cr_freetype_d", {}],
		["howto.cr_libs_t", "howto.cr_libs_d", comp],
		["howto.cr_fonts_t", "howto.cr_fonts_d", {}],
		["howto.cr_full_t", "howto.cr_full_d", {}],
		["howto.cr_inspire_t", "howto.cr_inspire_d", {}],
	]
	var yy := y
	for row in rows:
		_bold_fit(Vector2(x, yy), Loc.t(row[0]), 16, 200, C_ACCENT)
		var end_y := Fonts.para(self, Fonts.body(), Vector2(x + 220, yy), Loc.t(row[1], row[2]), 14, C_MUTED, w - 220, HORIZONTAL_ALIGNMENT_LEFT, 4.0, 2)
		yy = maxf(yy + 46, end_y + 12)


# ─── 도전과제 알림 ───────────────────────────────────────────
func _draw_toasts() -> void:
	var toasts: Array = main.toasts
	if toasts.is_empty():
		return
	var tt: float = toasts[0]["t"]
	var slide := clampf(tt / 0.3, 0.0, 1.0)
	var out := clampf((Main.TOAST_TIME - tt) / 0.4, 0.0, 1.0)
	var k := (1.0 - pow(1.0 - slide, 3.0)) * out
	var id: String = toasts[0]["id"]
	var a: Dictionary = {}
	for e in Balance.ACHIEVEMENTS:
		if e["id"] == id:
			a = e
	var w := 380.0
	var r := Rect2(1280 - 16 - w * k, 64, w, 74)
	if main._is_title_backdrop():
		r.position.x = 16.0 + (k - 1.0) * (w + 16.0)    # 타이틀에서는 비어 있는 왼쪽 위에서 나온다
	_framed(r, Color(0.13, 0.09, 0.04, 0.97), "metal", TINT_STAR)
	Icons.medal(self, a.get("icon", "star"), Vector2(r.position.x + 40, r.get_center().y), 24, true, t)
	_bold(Vector2(r.position.x + 78, r.position.y + 28), Loc.t("toast.title"), 14, C_STAR)
	_bold_fit(Vector2(r.position.x + 78, r.position.y + 52), Loc.t("ach." + id), 19, w - 96)
	var unlock: String = a.get("unlock", "")
	if unlock != "":
		var ul := Loc.t("ach.unlock_tool", {"tool": Loc.t("tool." + unlock)})
		_txt_fit(Vector2(r.position.x + 78, r.position.y + 68), ul, 11, w - 96, C_GOOD)
	if toasts.size() > 1:
		_txt(Vector2(r.end.x - 12, r.position.y + 24), "+%d" % (toasts.size() - 1), 12, C_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)


# ─── 하단 버튼 안내 ───────────────────────────────────────────
func _hints() -> Array:
	var S := Main.Screen
	var sc: int = main.screen
	match sc:
		S.FORGE:
			if main.busy:
				return [["confirm", Loc.t("hint.skip")]]
			return [["nav_h", Loc.t("hint.choose_action")], ["confirm", Loc.t("hint.run")], ["power", Loc.t("btn.power")], ["deliver", Loc.t("btn.deliver")], ["back", Loc.t("hint.menu")]]
		S.SETTINGS:
			return [["nav_v", Loc.t("hint.move")], ["nav_h", Loc.t("hint.adjust")], ["confirm", Loc.t("hint.select")], ["back", Loc.t("hint.back")]]
		S.HOWTO, S.ACHIEVEMENTS:
			return [["nav_h", Loc.t("hint.page")], ["confirm", Loc.t("menu.back")], ["back", Loc.t("hint.back")]]
		S.ORDER_SELECT:
			if main.state.offers.size() > 1:
				return [["nav_h", Loc.t("hint.choose_order")], ["confirm", Loc.t("select.take")], ["back", Loc.t("hint.menu")]]
			return [["confirm", Loc.t("select.take")], ["back", Loc.t("hint.menu")]]
		S.ORDER_DONE:
			return [["confirm", Loc.t("hint.continue")], ["back", Loc.t("hint.menu")]]
		S.REBIRTH:
			return [["nav_h", Loc.t("hint.move")], ["confirm", Loc.t("rebirth.buy")]]
		S.ARRIVAL, S.GAMEOVER:
			return [["confirm", Loc.t("hint.continue")]]
		S.EVENT:
			if main.busy:
				return [["", "…"]]
			return [["nav_v", Loc.t("hint.move")], ["confirm", Loc.t("hint.select")], ["back", Loc.t("hint.menu")]]
		S.SHOP:
			if main.shop_replace_id != "":
				return [["nav_v", Loc.t("hint.move")], ["confirm", Loc.t("shop.replace_btn")], ["back", Loc.t("shop.cancel")]]
			return [["nav_v", Loc.t("hint.move")], ["confirm", Loc.t("shop.buy")], ["back", Loc.t("hint.menu")]]
		S.PAUSE, S.CONFIRM:
			return [["nav_v", Loc.t("hint.move")], ["confirm", Loc.t("hint.select")], ["back", Loc.t("hint.back")]]
	return [["nav_v", Loc.t("hint.move")], ["confirm", Loc.t("hint.select")]]


func _draw_hint_bar() -> void:
	draw_rect(Rect2(0, 672, 1280, 48), Color(0.02, 0.015, 0.012, 0.92))
	draw_line(Vector2(0, 672), Vector2(1280, 672), Color(0.3, 0.2, 0.12, 0.8), 1.0)
	if main.disconnected:
		_bold(Vector2(640, 702), Loc.t("hint.disconnected"), 16, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		return
	var hints := _hints()
	var widths: Array = []
	var total := 0.0
	for h in hints:
		var w := _glyph_width(h[0]) + 8.0 + Fonts.width(Fonts.bold(), h[1], 16) + 30.0
		widths.append(w)
		total += w
	var x := 640.0 - total * 0.5
	for i in range(hints.size()):
		var h: Array = hints[i]
		var gw := _glyph_width(h[0])
		if h[0] != "":
			_glyph(Vector2(x + gw * 0.5, 696), h[0], false)
		_bold(Vector2(x + gw + 8, 702), h[1], 16, C_TEXT)
		x += widths[i]
	_txt(Vector2(1262, 702), Loc.t("device." + String(main.device_style)), 13, C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_disconnect() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0, 0, 0, 0.78))
	var r := Rect2(340, 200, 600, 300)
	_framed(r, Color(0.08, 0.06, 0.05, 0.98), "metal", TINT_BAD if not main.reconnected else TINT_GOOD)
	var cx := r.get_center().x
	var y := r.position.y
	var ok: bool = main.reconnected
	_pad_icon(Vector2(cx, y + 64), C_GOOD if ok else C_BAD, 2.0)
	if not ok:
		draw_line(Vector2(cx - 44, y + 34), Vector2(cx + 44, y + 94), C_BAD, 5.0, true)
	_ttl_fit(Vector2(cx, y + 148), Loc.t("pad.reconnected") if ok else Loc.t("pad.lost"), 34, r.size.x - 40, C_GOOD if ok else C_BAD, HORIZONTAL_ALIGNMENT_CENTER)
	if ok:
		_bold_fit(Vector2(cx, y + 196), Loc.t("pad.press", {"btn": main.button_label("confirm")}), 19, r.size.x - 40, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_txt_fit(Vector2(cx, y + 192), Loc.t("pad.paused"), 17, r.size.x - 40, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_txt_fit(Vector2(cx, y + 240), Loc.t("pad.keyboard"), 15, r.size.x - 40, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_txt_fit(Vector2(cx, y + 268), Loc.t("pad.frozen"), 13, r.size.x - 40, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)

