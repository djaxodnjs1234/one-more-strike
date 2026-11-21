## 화면 UI 전부(패널·버튼·메뉴·버튼 표기)를 직접 그린다.
## 그리면서 마우스 영역(regions)을 등록해 main.gd가 마우스 가리키기/클릭을 처리한다.
class_name Hud
extends UiKit

const LEFT := Rect2(16, 66, 296, 482)
const RIGHT := Rect2(968, 66, 296, 482)
const HEAT := Rect2(440, 484, 420, 16)
const HEAT_PANEL := Rect2(330, 452, 546, 72)
const MSG_Y := 543.0
const BTN_Y := 562.0
const BTN_W := 268.0
const BTN_H := 88.0
const BTN_GAP := 18.0

var _disp_gold := 0.0
var _disp_scrap := 0.0


func _process(delta: float) -> void:
	t += delta
	if main:
		var gs: GameState = main.state
		if main._is_title_backdrop():
			_disp_gold = gs.gold
			_disp_scrap = gs.scrap
		_disp_gold = move_toward(_disp_gold, gs.gold, maxf(4.0, absf(gs.gold - _disp_gold) * 6.0) * delta)
		_disp_scrap = move_toward(_disp_scrap, gs.scrap, maxf(4.0, absf(gs.scrap - _disp_scrap) * 6.0) * delta)


# ─── 메인 그리기 ──────────────────────────────────────────────
func _draw() -> void:
	regions.clear()
	if main == null:
		return
	var sc: int = main.screen
	var S := Main.Screen
	if main._is_title_backdrop():
		_draw_title_base(sc == S.TITLE)
	else:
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
		S.BLANK:
			_draw_blank()
		S.PAUSE:
			_draw_pause()
		S.CONFIRM:
			_draw_confirm()
		S.ORDER_DONE:
			_draw_order_done()
		S.CHAPTER_CLEAR:
			_draw_chapter_clear()
		S.EVENT:
			_draw_event()
		S.SHOP:
			_draw_shop()
		S.ENDING:
			_draw_ending()
		S.GAMEOVER:
			_draw_gameover()
	if sc != S.FORGE and main.message_screen == sc and main.message_kind in ["warn", "info"] and main.message_time < 3.0:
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
	# 이어하기 정보
	if main.has_save and main.menu_index == 0:
		var d := RunSave.peek(Settings.persist)
		if not d.is_empty():
			var mode_lbl := Loc.t("mode.endless") if d.get("mode", "") == "endless" else Loc.t("mode.campaign")
			var info := Loc.t("title.save_info", {"mode": mode_lbl, "n": int(d.get("order_number", 0)) + 1,
				"gold": _g(int(d.get("gold", 0))), "time": _fmt_time(float(d.get("play_time", 0.0)))})
			_txt(Vector2(cx, 250 + items.size() * h + 14), info, 14, C_GOOD, HORIZONTAL_ALIGNMENT_CENTER)
	# 기록·패드 상태
	var rec := Loc.t("title.no_record")
	var r: Dictionary = Profile.records
	if int(r["best_gold"]) > 0:
		rec = Loc.t("title.record", {"gold": _g(int(r["best_gold"])), "grade": r["best_grade"],
			"clears": Profile.life["campaign_clears"], "runs": Profile.life["runs"]})
	elif int(Profile.life["runs"]) > 0:
		rec = Loc.t("title.record_none", {"runs": Profile.life["runs"]})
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
	_draw_heat_gauge()
	if main.screen == Main.Screen.FORGE:
		_draw_message()
		_draw_tip()
	_draw_action_bar()


func chapter_label(gs: GameState) -> String:
	if gs.mode == "endless":
		return Loc.t("chapter.endless")
	return Loc.t("chapter." + gs.chapter_id())


func _draw_top_bar() -> void:
	var gs: GameState = main.state
	draw_rect(Rect2(0, 0, 1280, 54), Color(0.03, 0.022, 0.02, 0.94))
	draw_line(Vector2(0, 54), Vector2(1280, 54), Color(0.4, 0.26, 0.14, 0.8), 2.0)
	_ttl_fit(Vector2(22, 38), Loc.t("game.title"), 26, 300, C_ACCENT)
	var prog := gs.campaign_progress()
	if gs.mode == "endless":
		_bold(Vector2(640, 24), chapter_label(gs), 15, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		_txt(Vector2(640, 44), Loc.t("top.endless_order", {"n": prog.x, "best": Profile.records["endless_best"], "p": "%.2f" % gs.endless_pressure()}), 13, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_bold(Vector2(640, 22), chapter_label(gs), 14, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		# 주문 진행: 장마다 묶어 표시
		var total := prog.y
		var x := 640.0 - (total * 20.0 + (Campaign.chapter_count() - 1) * 14.0) * 0.5 + 10.0
		var idx := 0
		for c in range(Campaign.chapter_count()):
			for s in range(Campaign.orders_per_chapter(c)):
				var p := Vector2(x, 40)
				var done := idx < gs.order_number
				var cur := idx == gs.order_number and not gs.finished
				var boss := s == Campaign.orders_per_chapter(c) - 1
				var rr := 6.5 if boss else 5.5
				if done:
					draw_circle(p, rr, C_ACCENT)
				elif cur:
					draw_arc(p, rr + sin(t * 4.0), 0, TAU, 20, C_ACCENT, 2.5, true)
				else:
					draw_arc(p, rr - 0.5, 0, TAU, 16, C_DIM, 1.5, true)
				if boss:
					draw_line(p + Vector2(-3, -rr - 4), p + Vector2(3, -rr - 4), C_ACCENT if done or cur else C_DIM, 2.0)
				x += 20.0
				idx += 1
			x += 14.0
	# 별·금화·고철
	Icons.star(self, Vector2(866, 28), 10, true, C_STAR)
	_txt(Vector2(882, 20), Loc.t("top.stars"), 12, C_MUTED)
	_bold(Vector2(882, 44), str(gs.stars), 22, C_STAR)
	_coin_icon(Vector2(986, 28), 11)
	_txt(Vector2(1004, 20), Loc.t("top.gold"), 12, C_MUTED)
	_bold(Vector2(1004, 44), _n(int(round(_disp_gold))), 22, Color(1.0, 0.88, 0.5))
	_scrap_icon(Vector2(1156, 28), 11)
	_txt(Vector2(1174, 20), Loc.t("top.scrap"), 12, C_MUTED)
	_bold(Vector2(1174, 44), _n(int(round(_disp_scrap))), 22, Color(0.8, 0.82, 0.86))


func _order_line(o: Dictionary) -> String:
	return Loc.t("client.%s.line" % o["client"], {"lv": o["min_level"], "sword": Loc.t("sword." + String(o["sword"]))})


func _draw_order_panel() -> void:
	var gs: GameState = main.state
	var r := LEFT
	_panel(r)
	var x := r.position.x + 18
	var xr := r.end.x - 18
	var y := r.position.y
	var prog := gs.campaign_progress()
	_txt(Vector2(x, y + 28), Loc.t("order.current"), 14, C_MUTED)
	if gs.mode != "endless":
		_txt(Vector2(xr, y + 28), "%d / %d" % [prog.x, prog.y], 14, C_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	var o := gs.order
	if o.is_empty() or gs.phase == "select":
		_txt(Vector2(x, y + 62), Loc.t("order.choosing"), 16, C_DIM)
		return
	if not (gs.phase in ["blank", "forge"]):
		_txt(Vector2(x, y + 62), Loc.t("order.between"), 16, C_DIM)
		return
	_bold_fit(Vector2(x, y + 58), Loc.t("client." + String(o["client"])), 21, r.size.x - 36)
	Fonts.para(self, Fonts.body(), Vector2(x, y + 82), _order_line(o), 13, C_MUTED, r.size.x - 36, HORIZONTAL_ALIGNMENT_LEFT, 4.0, 3)
	# 요구 조건 상자
	var box := Rect2(x - 4, y + 132, r.size.x - 28, 58)
	_panel(box, Color(0.14, 0.1, 0.07, 0.9), Color(0.45, 0.3, 0.16), 6, 1)
	var sid: String = o["sword"]
	SwordArt.draw(self, Vector2(box.position.x + 30, box.get_center().y + 6), deg_to_rad(-28), 0.15, sid, int(o["min_level"]), 30.0)
	_bold_fit(Vector2(box.position.x + 96, box.position.y + 24), Loc.t("sword." + sid), 17, box.size.x - 104)
	_ttl(Vector2(box.position.x + 96, box.position.y + 50), Loc.t("order.min_level", {"lv": o["min_level"]}), 22, C_ACCENT)
	# 보상
	var ry := y + 220
	_txt(Vector2(x, ry), Loc.t("order.base_reward"), 14, C_MUTED)
	_bold(Vector2(xr, ry), _g(int(o["reward"])), 16, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	_txt(Vector2(x, ry + 26), Loc.t("order.now"), 14, C_MUTED)
	if gs.can_deliver():
		_bold(Vector2(xr, ry + 26), _g(gs.current_reward()), 18, C_GOOD, HORIZONTAL_ALIGNMENT_RIGHT)
	elif gs.has_sword():
		_bold(Vector2(xr, ry + 26), Loc.t("order.short", {"n": int(o["min_level"]) - gs.level}), 15, C_BAD, HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		_bold(Vector2(xr, ry + 26), Loc.t("order.no_sword"), 15, C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	_txt(Vector2(x, ry + 52), Loc.t("order.next"), 14, C_MUTED)
	var nxt := gs.reward_at(gs.level + 1) if gs.has_sword() else 0
	_bold(Vector2(xr, ry + 52), _g(nxt) if nxt > 0 else "—", 16, C_ACCENT if nxt > 0 else C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	var note := Loc.t("order.over_note", {"pct": int(Balance.OVER_LEVEL_BONUS * 100)})
	var rm: float = gs.mods()["reward_mul"]
	if rm > 1.001:
		note = Loc.t("order.reward_mul", {"pct": int(round((rm - 1.0) * 100))})
	_txt_fit(Vector2(x, ry + 72), note, 12, r.size.x - 36, C_DIM if rm <= 1.001 else C_GOOD)
	_divider(x, xr, ry + 86)
	# 보너스 목표
	var oy := ry + 108
	_bold(Vector2(x, oy), Loc.t("order.objectives"), 14, C_STAR)
	_txt(Vector2(xr, oy), Loc.t("order.obj_bonus", {"g": _g(gs.objective_bonus())}), 12, C_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	var objs: Array = o.get("objectives", [])
	for i in range(objs.size()):
		var st := Objectives.status(objs[i], gs)
		var yy := oy + 24 + i * 22
		_obj_icon(Vector2(x + 8, yy - 5), st["state"], 7.5)
		_txt_fit(Vector2(x + 22, yy), Objectives.label(objs[i]), 13, r.size.x - 110, _obj_color(st["state"]).lerp(C_TEXT, 0.3))
		if st["progress"] != "":
			_txt(Vector2(xr, yy), st["progress"], 12, _obj_color(st["state"]), HORIZONTAL_ALIGNMENT_RIGHT)
	_divider(x, xr, y + 404)
	# 모루 위의 검
	var sy := y + 426
	_txt(Vector2(x, sy), Loc.t("order.on_anvil"), 13, C_MUTED)
	if gs.has_sword():
		_bold_fit(Vector2(x, sy + 24), "%s %s" % [Loc.t("tier.%d" % SwordArt.tier(gs.level)), Loc.t("sword." + gs.sword_id)], 14, 190)
		_ttl(Vector2(xr, sy + 32), "+%d" % gs.level, 40, C_ACCENT, HORIZONTAL_ALIGNMENT_RIGHT)
		var z := ForgeRules.heat_zone(gs.heat)
		var extra := ""
		if gs.guard > 0:
			extra = "  ·  " + Loc.t("order.guard_n", {"n": gs.guard})
		_txt_fit(Vector2(x, sy + 46), Loc.t("order.heat_line", {"heat": gs.heat, "zone": ForgeRules.heat_zone_name(z)}) + extra, 13, 200, _zone_col(z))
	else:
		_txt(Vector2(x, sy + 26), Loc.t("order.empty"), 15, C_DIM)


func _zone_col(z: String) -> Color:
	return {"cold": C_COLD, "warm": C_WARM, "hot": C_HOT}.get(z, C_TEXT).lerp(C_TEXT, 0.25)


func _current_odds() -> Dictionary:
	var gs: GameState = main.state
	if main.busy and main.last_strike.has("odds"):
		return main.last_strike["odds"]
	if gs.has_sword():
		return gs.next_odds()
	return {}


func _draw_odds_panel() -> void:
	var gs: GameState = main.state
	var r := RIGHT
	_panel(r)
	var x := r.position.x + 18
	var xr := r.end.x - 18
	var y := r.position.y
	var odds := _current_odds()
	var judging: bool = main.busy and main.last_strike.has("odds")
	_bold(Vector2(x, y + 30), Loc.t("odds.judging") if judging else Loc.t("odds.title"), 19, C_ACCENT if judging else C_TEXT)
	_draw_tools_list(Rect2(r.position.x, y + 408, r.size.x, 74))
	if odds.is_empty():
		_txt(Vector2(x, y + 60), Loc.t("odds.empty"), 15, C_DIM)
		return
	var lvl: int = int(main.last_strike["from"]) if judging else gs.level
	var heat: int = int(main.last_strike["heat_before"]) if judging else gs.heat
	var z := ForgeRules.heat_zone(heat)
	_txt_fit(Vector2(x, y + 54), Loc.t("odds.sub", {"lv": lvl, "heat": heat, "zone": ForgeRules.heat_zone_name(z)}), 13, r.size.x - 36, C_MUTED)
	# 누적 막대: [대성공][성공][유지][파괴] — 0~999 난수가 떨어지는 구간 그대로
	var bar := Rect2(x, y + 68, r.size.x - 36, 28)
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
	# 판정 바늘
	if main.last_strike.has("roll") and (judging or main.message_kind in ["great", "success", "hold", "break", "guarded"]):
		var roll: int = main.last_strike["roll"]
		var prog := clampf(main.strike_anim_t / 0.26, 0.0, 1.0) if judging else 1.0
		prog = 1.0 - pow(1.0 - prog, 3.0)
		if judging:
			var nx := bar.position.x + bar.size.x * (roll + 0.5) / ForgeRules.PRECISION * prog
			draw_line(Vector2(nx, bar.position.y - 6), Vector2(nx, bar.end.y + 4), Color.WHITE, 2.5)
			draw_colored_polygon(PackedVector2Array([Vector2(nx, bar.position.y - 2), Vector2(nx - 7, bar.position.y - 12), Vector2(nx + 7, bar.position.y - 12)]), Color.WHITE)
			if prog >= 1.0:
				_txt(Vector2(x, y + 116), Loc.t("odds.roll", {"roll": roll, "max": ForgeRules.PRECISION}), 13, C_TEXT)
		else:
			_txt(Vector2(x, y + 116), Loc.t("odds.last_roll", {"roll": roll, "outcome": Loc.t("outcome." + String(main.last_strike["outcome"]))}), 13, C_DIM)
	# 결과별 행 (도구 보정이 있으면 차이를 작게 표시)
	var base := {} if judging else gs.base_odds()
	var ry := y + 128
	var hl := ""
	if judging and main.strike_anim_t >= 0.27:
		hl = main.last_strike["outcome"]
	for k in Balance.OUTCOMES:
		var row := Rect2(r.position.x + 8, ry, r.size.x - 16, 44)
		if k == hl:
			_panel(row, Color(OUT_COL[k].r, OUT_COL[k].g, OUT_COL[k].b, 0.2), OUT_COL[k], 6, 2)
		ForgeView.outcome_icon(self, k, Vector2(x + 12, ry + 22), 11, OUT_COL[k])
		_bold(Vector2(x + 32, ry + 21), Loc.t("outcome." + k), 18)
		var eff := Loc.t("effect." + k)
		if k == "break" and gs.guard > 0 and not judging:
			eff = Loc.t("effect.break_guard")
		_txt_fit(Vector2(x + 32, ry + 38), eff, 12, 150, C_MUTED)
		var pc: int = odds[k]
		_bold(Vector2(xr, ry + 27), ForgeRules.format_permille(pc), 22, C_TEXT if pc > 0 else C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
		if not base.is_empty() and int(base[k]) != pc:
			var dlt := pc - int(base[k])
			var good: bool = (dlt > 0) == (k in ["great", "success"])
			_txt(Vector2(xr, ry + 41), Loc.t("odds.tool_delta", {"d": ("+" if dlt > 0 else "-") + ForgeRules.format_permille(absi(dlt)).trim_suffix("%")}), 11,
				C_GOOD if good else C_BAD, HORIZONTAL_ALIGNMENT_RIGHT)
		ry += 46
	_divider(x, xr, y + 318)
	# 열 보정·비용·받침쇠
	var m := gs.mods()
	var line := Loc.t("odds.zone_warm")
	match z:
		"cold":
			var cs: float = m["cold_scale"]
			line = Loc.t("odds.zone_cold", {"s": int(Balance.COLD_SUCCESS_TO_HOLD * 100 * cs), "g": int((1.0 - Balance.COLD_GREAT_KEEP) * 100 * cs)})
		"hot":
			line = Loc.t("odds.zone_hot", {"g": "%.1f" % ForgeRules.hot_great_bonus(heat, m), "b": "%.2f" % ForgeRules.hot_break_mul(heat)})
	_txt_fit(Vector2(x, y + 342), line, 13, r.size.x - 36, _zone_col(z))
	if gs.has_sword():
		var cost := gs.strike_cost()
		_txt(Vector2(x, y + 370), Loc.t("odds.cost"), 15, C_MUTED)
		var sell := gs.scrap_to_sell_for(cost)
		var ctext := _g(cost)
		if sell > 0:
			ctext += Loc.t("odds.sell", {"n": sell})
		_bold(Vector2(xr, y + 370), ctext, 17 if sell <= 0 else 14, C_TEXT if sell >= 0 else C_BAD, HORIZONTAL_ALIGNMENT_RIGHT)
		_txt(Vector2(x, y + 394), Loc.t("odds.guard"), 15, C_MUTED)
		_bold(Vector2(xr, y + 394), Loc.t("odds.guard_n", {"n": gs.guard}) if gs.guard > 0 else Loc.t("odds.none"), 15, C_GOOD if gs.guard > 0 else C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_tools_list(r: Rect2) -> void:
	var gs: GameState = main.state
	var x := r.position.x + 18
	_divider(x, r.end.x - 18, r.position.y)
	_txt(Vector2(x, r.position.y + 20), Loc.t("tools.header", {"n": gs.tools.size(), "max": Balance.MAX_TOOLS}), 13, C_MUTED)
	if gs.tools.is_empty():
		_txt(Vector2(x, r.position.y + 44), Loc.t("tools.none"), 12, C_DIM)
		return
	for i in range(gs.tools.size()):
		var col := i % 2
		var row := i / 2
		var px := x + col * 134
		var py := r.position.y + 42 + row * 22
		Icons.tool(self, gs.tools[i], Vector2(px + 8, py - 5), 9)
		_txt_fit(Vector2(px + 22, py), Loc.t("tool." + String(gs.tools[i])), 12, 106, C_TEXT)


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


func _draw_heat_gauge() -> void:
	var gs: GameState = main.state
	var r := HEAT
	var u := r.size.x / float(Balance.HEAT_MAX)
	var cold_w := Balance.HEAT_COLD_BELOW * u
	var hot_x := r.position.x + Balance.HEAT_HOT_FROM * u
	_panel(HEAT_PANEL, Color(0.05, 0.04, 0.035, 0.86), Color(0.25, 0.18, 0.12), 8, 1)
	var segs := [
		[Rect2(r.position.x, r.position.y, cold_w, r.size.y), C_COLD, Loc.t("heat.cold", {"n": Balance.HEAT_COLD_BELOW - 1})],
		[Rect2(r.position.x + cold_w, r.position.y, hot_x - r.position.x - cold_w, r.size.y), C_WARM, Loc.t("heat.warm")],
		[Rect2(hot_x, r.position.y, r.end.x - hot_x, r.size.y), C_HOT, Loc.t("heat.hot", {"n": Balance.HEAT_HOT_FROM})],
	]
	for i in range(3):
		var sr: Rect2 = segs[i][0]
		var sc: Color = segs[i][1]
		draw_rect(sr, sc.darkened(0.35))
		_txt(Vector2(sr.get_center().x, r.position.y - 8), segs[i][2], 12, sc.lerp(C_TEXT, 0.35), HORIZONTAL_ALIGNMENT_CENTER)
		if i == 0:
			var xx := sr.position.x + 5
			while xx < sr.end.x:
				draw_circle(Vector2(xx, sr.get_center().y), 1.5, Color(1, 1, 1, 0.35))
				xx += 8
		elif i == 2:
			var xx := sr.position.x + 3
			while xx < sr.end.x - 3:
				draw_line(Vector2(xx, sr.end.y - 1), Vector2(xx + 6, sr.position.y + 1), Color(0, 0, 0, 0.35), 2.0)
				xx += 7
	draw_rect(r, Color(0, 0, 0, 0.7), false, 1.5)
	if not gs.has_sword():
		_txt(Vector2(HEAT_PANEL.position.x + 14, r.end.y), Loc.t("heat.none"), 17, C_DIM)
		return
	var z := ForgeRules.heat_zone(gs.heat)
	_bold(Vector2(HEAT_PANEL.position.x + 14, r.end.y), Loc.t("heat.value", {"n": gs.heat}), 19, _zone_col(z))
	var mx := r.position.x + gs.heat * u
	draw_colored_polygon(PackedVector2Array([Vector2(mx, r.position.y + 2), Vector2(mx - 8, r.position.y - 9), Vector2(mx + 8, r.position.y - 9)]), Color.WHITE)
	draw_line(Vector2(mx, r.position.y), Vector2(mx, r.end.y), Color.WHITE, 2.0)
	if gs.can_strike():
		var after := ForgeRules.heat_after_strike(gs.sword_id, gs.heat, gs.mods())
		var ax := r.position.x + after * u
		draw_polyline(PackedVector2Array([Vector2(ax, r.end.y - 1), Vector2(ax - 6, r.end.y + 9), Vector2(ax + 6, r.end.y + 9), Vector2(ax, r.end.y - 1)]), Color(1, 1, 1, 0.75), 1.5, true)
		_txt(Vector2(clampf(ax, r.position.x + 20, r.end.x - 20), r.end.y + 21), Loc.t("heat.after", {"n": after}), 11, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)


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
		"quench":
			return Color(0.65, 0.85, 1.0)
		"info":
			return C_TEXT
	return C_TEXT


func _draw_message() -> void:
	var m: String = main.message
	if m == "":
		return
	var kind: String = main.message_kind
	var age: float = main.message_time
	var col := _msg_color(kind)
	var a := 1.0 if age < 5.0 else maxf(0.55, 1.0 - (age - 5.0) * 0.2)
	var x := 640.0
	if kind == "warn":
		x += sin(age * 40.0) * 5.0 * exp(-age * 5.0)
	var size := _fit(Fonts.bold(), m, 18, 620)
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


func _draw_action_bar() -> void:
	var gs: GameState = main.state
	var in_forge: bool = main.screen == Main.Screen.FORGE
	var x0 := 640.0 - (BTN_W * 3 + BTN_GAP * 2) * 0.5
	var specs := []
	# 타격
	var s_sub := ""
	var s_ok := gs.can_strike()
	if s_ok:
		var sell := gs.scrap_to_sell_for(gs.strike_cost())
		s_sub = Loc.t("btn.strike_cost", {"g": _g(gs.strike_cost())}) + (Loc.t("btn.sell", {"n": sell}) if sell > 0 else "")
	else:
		s_sub = gs.strike_block_reason() if gs.has_sword() else Loc.t("btn.prepare")
	specs.append({"title": Loc.t("btn.strike"), "sub": s_sub, "ok": s_ok, "action": "confirm"})
	# 담금질
	var q_ok := gs.can_quench()
	var q_sub := Loc.t("btn.quench_cold")
	if q_ok:
		var to := ForgeRules.heat_after_quench(gs.heat, gs.mods())
		q_sub = Loc.t("btn.quench_sub", {"from": gs.heat, "to": to, "zone": ForgeRules.heat_zone_name(ForgeRules.heat_zone(to))})
	elif not gs.has_sword():
		q_sub = Loc.t("btn.no_sword")
	specs.append({"title": Loc.t("btn.quench"), "sub": q_sub, "ok": q_ok, "action": "quench"})
	# 납품
	var d_ok := gs.can_deliver()
	var d_sub := Loc.t("btn.deliver_need", {"lv": gs.order.get("min_level", 0)})
	if d_ok:
		d_sub = Loc.t("btn.deliver_sub", {"g": _g(gs.current_reward())})
	specs.append({"title": Loc.t("btn.deliver"), "sub": d_sub, "ok": d_ok, "action": "deliver"})
	for i in range(3):
		var sp: Dictionary = specs[i]
		var r := Rect2(x0 + i * (BTN_W + BTN_GAP), BTN_Y, BTN_W, BTN_H)
		var focused: bool = in_forge and main.forge_focus == i
		var ok: bool = sp["ok"]
		if focused:
			var pulse := 0.85 + 0.15 * sin(t * 5.0)
			_panel(r.grow(2), Color(0.24, 0.15, 0.08, 0.97), Color(C_ACCENT.r, C_ACCENT.g, C_ACCENT.b, pulse), 12, 4)
			_play_triangle(Vector2(r.position.x + 13, r.position.y + 32), C_ACCENT)
		else:
			_panel(r, Color(0.08, 0.06, 0.05, 0.9), Color(0.3, 0.21, 0.13), 12, 2)
		if main.busy:
			draw_rect(r, Color(0, 0, 0, 0.25))
		var tcol := C_TEXT if ok else C_DIM
		_ttl_fit(Vector2(r.position.x + 32, r.position.y + 44), sp["title"], 32, BTN_W - 90, C_ACCENT if (focused and ok) else tcol)
		_txt_fit(Vector2(r.position.x + 32, r.position.y + 72), sp["sub"], 14, BTN_W - 44, C_MUTED if ok else Color(C_BAD.r, C_BAD.g, C_BAD.b, 0.85))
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
	if o.get("tutorial", false):
		return Loc.t("tag.tutorial")
	if o.get("final", false):
		return Loc.t("tag.final")
	if o.get("boss", false):
		return Loc.t("tag.boss")
	if count == 1:
		return Loc.t("tag.single")
	return Loc.t("tag.safe") if i == 0 else Loc.t("tag.bold")


func _draw_order_select() -> void:
	var gs: GameState = main.state
	_dim(0.72)
	var offers: Array = gs.offers
	_ttl(Vector2(640, 104), Loc.t("select.title"), 36, C_ACCENT, HORIZONTAL_ALIGNMENT_CENTER, 6)
	var prog := gs.campaign_progress()
	var sub := chapter_label(gs)
	if gs.mode != "endless":
		sub += "   ·   " + Loc.t("select.progress", {"n": prog.x, "total": prog.y})
	_txt(Vector2(640, 132), sub, 15, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	var n := offers.size()
	var cw := 440.0 if n > 1 else 560.0
	var gap := 24.0
	var x0 := 640.0 - (n * cw + (n - 1) * gap) * 0.5
	for i in range(n):
		_offer_card(Rect2(x0 + i * (cw + gap), 150, cw, 432), offers[i], i, n)
	if gs.order_number == 0 and gs.mode == "campaign":
		_txt(Vector2(640, 606), Loc.t("select.hint_first"), 14, C_GOOD, HORIZONTAL_ALIGNMENT_CENTER)
	elif n > 1:
		_txt(Vector2(640, 606), Loc.t("select.hint"), 14, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)


func _offer_card(r: Rect2, o: Dictionary, i: int, count: int) -> void:
	var gs: GameState = main.state
	var focused: bool = main.menu_index == i
	var special: bool = o.get("boss", false) or o.get("final", false)
	if focused:
		_panel(r.grow(3), Color(0.2, 0.13, 0.07, 0.98), C_ACCENT, 14, 4)
	else:
		_panel(r, Color(0.075, 0.057, 0.05, 0.97), C_STAR.darkened(0.45) if special else C_BORDER.lightened(0.1), 14, 2)
	_reg(r, "menu", i)
	var x := r.position.x + 28
	var xr := r.end.x - 28
	var y := r.position.y
	var tag := _offer_tag(o, i, count)
	_bold(Vector2(x, y + 32), tag, 14, C_STAR if special else (C_GOOD if i == 0 else C_ACCENT))
	if focused:
		_play_triangle(Vector2(x - 12, y + 27), C_ACCENT)
	_ttl_fit(Vector2(x, y + 72), Loc.t("client." + String(o["client"])), 30, r.size.x - 56, C_TEXT)
	Fonts.para(self, Fonts.body(), Vector2(x, y + 102), "“" + _order_line(o) + "”", 15, C_MUTED, r.size.x - 56, HORIZONTAL_ALIGNMENT_LEFT, 5.0, 3)
	_divider(x, xr, y + 168)
	var sid: String = o["sword"]
	SwordArt.draw(self, Vector2(x + 30, y + 214), 0.0, 0.34, sid, int(o["min_level"]), 30.0, 1.0, t)
	_bold_fit(Vector2(x + 150, y + 206), Loc.t("sword." + sid), 19, r.size.x - 190)
	_ttl(Vector2(x + 150, y + 240), Loc.t("order.min_level", {"lv": o["min_level"]}), 28, C_ACCENT)
	var ry := y + 284
	_txt(Vector2(x, ry), Loc.t("order.base_reward"), 15, C_MUTED)
	_bold(Vector2(xr, ry), _g(int(o["reward"])), 19, Color(1.0, 0.88, 0.5), HORIZONTAL_ALIGNMENT_RIGHT)
	var risk: int = ForgeRules.get_odds(sid, int(o["min_level"]) - 1, 45, gs.mods())["break"]
	_txt(Vector2(x, ry + 26), Loc.t("select.risk", {"lv": int(o["min_level"]) - 1}), 14, C_MUTED)
	_bold(Vector2(xr, ry + 26), ForgeRules.format_permille(risk), 16, C_BAD.lerp(C_TEXT, 0.3) if risk > 0 else C_GOOD, HORIZONTAL_ALIGNMENT_RIGHT)
	_txt(Vector2(x, ry + 50), Loc.t("select.costs", {"blank": _g(int(Balance.SWORDS[sid]["blank_cost"])),
		"strike": _g(ForgeRules.strike_cost(sid, int(o["min_level"]) - 1, gs.mods()))}), 13, C_DIM)
	_divider(x, xr, ry + 62)
	var oy := ry + 86
	_bold(Vector2(x, oy), Loc.t("order.objectives"), 15, C_STAR)
	_txt(Vector2(xr, oy), Loc.t("order.obj_bonus", {"g": _g(ForgeRules.objective_bonus(o, gs.mods()))}), 13, C_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	var objs: Array = o.get("objectives", [])
	for k in range(objs.size()):
		var yy := oy + 25 + k * 23
		Icons.star(self, Vector2(x + 8, yy - 5), 7.5, false, C_STAR)
		_txt_fit(Vector2(x + 24, yy), Objectives.label(objs[k]), 15, r.size.x - 80, C_TEXT)


# ─── 새 검 준비 ──────────────────────────────────────────────
func _draw_blank() -> void:
	var gs: GameState = main.state
	var sid := gs.order_sword_id()
	var sw: Dictionary = Balance.SWORDS[sid]
	var m := gs.mods()
	var r := Rect2(320, 92, 640, 470)
	_modal(r, 0.5)
	var x := r.position.x + 32
	var xr := r.end.x - 32
	var y := r.position.y
	_ttl(Vector2(x, y + 48), Loc.t("blank.title"), 34, C_ACCENT)
	_txt(Vector2(xr, y + 44), Loc.t("blank.have", {"g": _g(gs.gold), "s": gs.scrap}), 15, C_MUTED, HORIZONTAL_ALIGNMENT_RIGHT)
	var start_lv := gs.start_level_for(main.blank_preforge)
	SwordArt.draw(self, Vector2(x + 90, y + 104), 0.0, 0.46, sid, start_lv, 40.0, 1.0, t)
	_bold_fit(Vector2(x + 270, y + 96), Loc.t("sword." + sid), 21, 300)
	_txt_fit(Vector2(x + 270, y + 120), Loc.t("blank.stats1", {"blank": sw["blank_cost"], "base": ForgeRules.strike_cost(sid, 0, m), "step": sw["strike_step"]}), 13, 300, C_MUTED)
	_txt_fit(Vector2(x + 270, y + 140), Loc.t("blank.stats2", {"heat": ForgeRules.heat_gain(sid, m), "mul": "%.2f" % sw["break_mul"]}), 13, 300, C_MUTED)
	Fonts.para(self, Fonts.body(), Vector2(x, y + 178), Loc.t("sword.%s.desc" % sid), 14, C_MUTED, r.size.x - 64)
	var items: Array = main.menu_items()
	for i in range(items.size()):
		var it: Dictionary = items[i]
		var row := Rect2(x, y + 200 + i * 66, r.size.x - 64, 58)
		var focused: bool = main.menu_index == i
		var enabled: bool = it.get("enabled", true)
		if focused:
			_panel(row, Color(0.22, 0.14, 0.08, 0.95), C_ACCENT, 8, 3)
			_play_triangle(Vector2(row.position.x + 16, row.get_center().y), C_ACCENT)
		else:
			_panel(row, Color(0.1, 0.075, 0.06, 0.9), Color(0.26, 0.18, 0.12), 8, 1)
		_reg(row, "menu", i)
		if it["id"] == "start":
			var label := Loc.t("blank.start_full", {"g": _g(int(sw["blank_cost"])), "lv": start_lv})
			_ttl_fit(Vector2(row.get_center().x, row.get_center().y + 11), label, 26, row.size.x - 50, C_ACCENT if enabled else C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
			continue
		var col := C_TEXT if enabled else C_DIM
		_bold_fit(Vector2(row.position.x + 36, row.position.y + 26), it["label"], 18, 360, col)
		_txt_fit(Vector2(row.position.x + 36, row.position.y + 47), it["note"], 13, 360, C_MUTED)
		var cy := row.get_center().y
		var acol := C_ACCENT if focused and enabled else C_DIM
		_arrow(Vector2(row.end.x - 130, cy), -1, acol)
		_arrow(Vector2(row.end.x - 24, cy), 1, acol)
		_bold(Vector2(row.end.x - 77, cy + 9), it["value"], 22, col, HORIZONTAL_ALIGNMENT_CENTER)
		_reg(Rect2(row.end.x - 150, row.position.y, 44, row.size.y), "adjust", i, -1)
		_reg(Rect2(row.end.x - 46, row.position.y, 44, row.size.y), "adjust", i, 1)
	# 요약·보너스
	var pf: int = main.blank_preforge
	var gd: bool = main.blank_guard
	var sc := gs.blank_scrap_cost(pf, gd)
	var sell := gs.scrap_to_sell_for(gs.blank_gold_cost(), sc)
	var sy := y + 416
	var summary := Loc.t("blank.use", {"g": gs.blank_gold_cost(), "s": sc})
	if sell > 0:
		summary += Loc.t("blank.use_sell", {"n": sell})
	_txt_fit(Vector2(x, sy), summary, 14, 360, C_MUTED)
	var reason := gs.blank_block_reason(pf, gd)
	if reason != "":
		_bold(Vector2(xr, sy), reason, 14, C_BAD, HORIZONTAL_ALIGNMENT_RIGHT)
	elif gs.scrap > 0 and pf == 0 and not gd:
		_txt(Vector2(xr, sy), Loc.t("blank.scrap_hint"), 13, C_GOOD, HORIZONTAL_ALIGNMENT_RIGHT)
	var notes: Array = []
	if gs.first_sword_bonus > 0:
		notes.append([Loc.t("blank.bonus_levels", {"n": gs.first_sword_bonus}), C_GOOD])
	if gs.free_guard > 0:
		notes.append([Loc.t("blank.free_guard"), C_GOOD])
	if sc > 0:
		for obj in gs.order.get("objectives", []):
			if obj["type"] == "no_scrap" and Objectives.status(obj, gs)["state"] != "fail":
				notes.append([Loc.t("blank.warn_no_scrap"), C_BAD])
	for i in range(notes.size()):
		_txt_fit(Vector2(x, sy + 24 + i * 20), notes[i][0], 13, r.size.x - 64, notes[i][1])


# ─── 장터 ────────────────────────────────────────────────────
func _draw_shop() -> void:
	var gs: GameState = main.state
	var r := Rect2(110, 62, 1060, 596)
	_modal(r, 0.6)
	var x := r.position.x + 32
	var y := r.position.y
	_ttl(Vector2(x, y + 50), Loc.t("shop.title"), 36, C_ACCENT)
	_txt(Vector2(x + 200, y + 46), Loc.t("shop.sub"), 14, C_MUTED)
	_txt(Vector2(r.end.x - 32, y + 46), Loc.t("blank.have", {"g": _g(gs.gold), "s": gs.scrap}), 15, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	_divider(x, r.end.x - 32, y + 70)
	var items: Array = main.menu_items()
	var replacing: bool = main.shop_replace_id != ""
	var lx := x
	var lw := 500.0
	var focus_it: Dictionary = items[clampi(main.menu_index, 0, items.size() - 1)] if items.size() > 0 else {}
	if replacing:
		_bold(Vector2(lx, y + 100), Loc.t("shop.replace_title", {"tool": Loc.t("tool." + main.shop_replace_id)}), 18, C_ACCENT)
		_txt(Vector2(lx, y + 124), Loc.t("shop.replace_sub", {"pct": int(Balance.TOOL_SELL_RATE * 100)}), 14, C_MUTED)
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
				_txt_fit(Vector2(row.position.x + 86, ry + 49), Loc.t("tool.%s.short" % tid), 13, 290, C_MUTED)
				var price := _g(gs.tool_price(tid)) if it["id"] == "tool" else "+" + _g(gs.tool_refund(int(it["index"])))
				_bold(Vector2(row.end.x - 18, ry + 39), price, 19, Color(1.0, 0.88, 0.5) if enabled else C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
			"scrap":
				_scrap_icon(Vector2(row.position.x + 52, row.get_center().y), 17)
				_bold(Vector2(row.position.x + 86, ry + 27), Loc.t("shop.scrap", {"n": Balance.SCRAP_BUNDLE_SCRAP}), 18, col)
				_txt(Vector2(row.position.x + 86, ry + 49), Loc.t("shop.scrap_left", {"n": gs.shop.get("scrap_left", 0)}), 13, C_MUTED)
				_bold(Vector2(row.end.x - 18, ry + 39), _g(int(gs.shop.get("scrap_price", 0))), 19, Color(1.0, 0.88, 0.5) if enabled else C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
			"reroll":
				_reroll_icon(Vector2(row.position.x + 52, row.get_center().y), col)
				_bold(Vector2(row.position.x + 86, ry + 27), Loc.t("shop.reroll"), 18, col)
				_txt(Vector2(row.position.x + 86, ry + 49), Loc.t("shop.reroll_sub"), 13, C_MUTED)
				_bold(Vector2(row.end.x - 18, ry + 39), _g(int(gs.shop.get("reroll_cost", 0))), 19, Color(1.0, 0.88, 0.5) if enabled else C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
			"leave", "cancel_replace":
				_ttl(Vector2(row.get_center().x, row.get_center().y + 11), it["label"], 26, C_ACCENT if focused else C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	if not replacing and gs.shop.get("tools", []).is_empty():
		_txt(Vector2(lx + 20, y + 120), Loc.t("shop.sold_out"), 15, C_DIM)
	# 오른쪽: 자세한 설명 + 보유 도구
	var px := r.position.x + 560
	var pw := r.end.x - 32 - px
	var card := Rect2(px, y + 88, pw, 250)
	_panel(card, Color(0.1, 0.075, 0.06, 0.95), Color(0.3, 0.21, 0.13), 10, 1)
	var cx := card.position.x + 24
	var fid := String(focus_it.get("id", ""))
	if fid in ["tool", "slot"]:
		var tid: String = focus_it["tool"]
		Icons.tool(self, tid, Vector2(cx + 34, card.position.y + 50), 34)
		_ttl_fit(Vector2(cx + 84, card.position.y + 50), Loc.t("tool." + tid), 28, pw - 120, C_TEXT)
		var rarity := Loc.t("shop.unlocked_tool") if String(Balance.TOOLS[tid]["unlock"]) != "" else Loc.t("shop.basic_tool")
		_txt(Vector2(cx + 84, card.position.y + 74), rarity, 13, C_STAR if String(Balance.TOOLS[tid]["unlock"]) != "" else C_DIM)
		Fonts.para(self, Fonts.body(), Vector2(cx, card.position.y + 118), Loc.t("tool.%s.desc" % tid), 16, C_TEXT, pw - 48)
		if fid == "tool":
			var block := gs.buy_tool_block(tid)
			var line := Loc.t("shop.after_buy", {"g": _g(gs.gold - gs.tool_price(tid))})
			var lc := C_MUTED
			if block == Loc.t("block.tools_full"):
				line = Loc.t("shop.full_hint")
				lc = C_ACCENT
			elif block != "":
				line = block
				lc = C_BAD
			_txt_fit(Vector2(cx, card.end.y - 22), line, 14, pw - 48, lc)
		else:
			_txt_fit(Vector2(cx, card.end.y - 22), Loc.t("shop.sell_line", {"g": _g(gs.tool_refund(int(focus_it["index"])))}), 14, pw - 48, C_ACCENT)
	elif fid == "scrap":
		_scrap_icon(Vector2(cx + 34, card.position.y + 50), 28)
		_ttl(Vector2(cx + 84, card.position.y + 60), Loc.t("shop.scrap", {"n": Balance.SCRAP_BUNDLE_SCRAP}), 28, C_TEXT)
		Fonts.para(self, Fonts.body(), Vector2(cx, card.position.y + 118), Loc.t("shop.scrap_desc", {"guard": Balance.GUARD_SCRAP_COST}), 16, C_TEXT, pw - 48)
	elif fid == "reroll":
		_reroll_icon(Vector2(cx + 34, card.position.y + 50), C_TEXT)
		_ttl(Vector2(cx + 84, card.position.y + 60), Loc.t("shop.reroll"), 28, C_TEXT)
		Fonts.para(self, Fonts.body(), Vector2(cx, card.position.y + 118), Loc.t("shop.reroll_desc"), 16, C_TEXT, pw - 48)
	else:
		_ttl(Vector2(cx, card.position.y + 60), Loc.t("shop.leave_title"), 28, C_TEXT)
		Fonts.para(self, Fonts.body(), Vector2(cx, card.position.y + 104), Loc.t("shop.leave_desc"), 16, C_MUTED, pw - 48)
	# 보유 도구 칸
	var ty := y + 366
	_bold(Vector2(px, ty), Loc.t("tools.header", {"n": gs.tools.size(), "max": Balance.MAX_TOOLS}), 16, C_TEXT)
	for i in range(Balance.MAX_TOOLS):
		var sr := Rect2(px + (i % 2) * (pw * 0.5 + 4), ty + 14 + (i / 2) * 58, pw * 0.5 - 4, 50)
		var hl: bool = replacing and main.menu_index == i
		_panel(sr, Color(0.09, 0.07, 0.06, 0.9), C_ACCENT if hl else Color(0.25, 0.18, 0.12), 8, 2 if hl else 1)
		if i < gs.tools.size():
			var tid2: String = gs.tools[i]
			Icons.tool(self, tid2, Vector2(sr.position.x + 26, sr.get_center().y), 16)
			_bold_fit(Vector2(sr.position.x + 50, sr.position.y + 22), Loc.t("tool." + tid2), 14, sr.size.x - 58)
			_txt_fit(Vector2(sr.position.x + 50, sr.position.y + 40), Loc.t("tool.%s.short" % tid2), 11, sr.size.x - 58, C_MUTED)
		else:
			_txt(Vector2(sr.get_center().x, sr.get_center().y + 5), Loc.t("tools.empty_slot"), 13, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	if gs.order_number == 1 and gs.mode == "campaign":
		_txt_fit(Vector2(x, r.end.y - 52), Loc.t("shop.hint_first"), 14, r.size.x - 64, C_GOOD)


func _reroll_icon(c: Vector2, col: Color) -> void:
	draw_arc(c, 14, -PI * 0.15, PI * 1.35, 20, col, 3.0, true)
	var tip := c + Vector2.from_angle(-PI * 0.15) * 14
	draw_colored_polygon(PackedVector2Array([tip + Vector2(-6, -6), tip + Vector2(7, -2), tip + Vector2(-1, 8)]), col)


# ─── 이벤트 ──────────────────────────────────────────────────
func _draw_event() -> void:
	var gs: GameState = main.state
	if gs.event.is_empty():
		return
	var id: String = gs.event["id"]
	var ea: Dictionary = main.event_args()
	var r := Rect2(320, 96, 640, 486)
	_modal(r, 0.6)
	var x := r.position.x + 36
	var y := r.position.y
	_bold(Vector2(x, y + 40), Loc.t("event.header"), 16, C_ACCENT)
	_ttl_fit(Vector2(x, y + 90), Loc.t("event.%s.title" % id), 38, r.size.x - 72, C_TEXT)
	var ly := Fonts.para(self, Fonts.body(), Vector2(x, y + 130), Loc.t("event.%s.desc" % id, ea), 17, C_MUTED, r.size.x - 72)
	if id == "old_chest":
		Icons.tool(self, String(gs.event["tool"]), Vector2(x + 26, ly + 22), 22)
		_bold(Vector2(x + 60, ly + 18), ea["tool"], 17, C_TEXT)
		_txt_fit(Vector2(x + 60, ly + 40), ea["tool_desc"], 13, r.size.x - 110, C_MUTED)
	var items: Array = main.menu_items()
	for i in range(items.size()):
		var it: Dictionary = items[i]
		var row := Rect2(x, r.end.y - 186 + i * 82, r.size.x - 72, 72)
		var focused: bool = main.menu_index == i
		var enabled: bool = it.get("enabled", true)
		_focus_box(row, focused, enabled)
		if focused:
			_play_triangle(Vector2(row.position.x + 16, row.get_center().y), C_ACCENT)
		_reg(row, "menu", i)
		_bold_fit(Vector2(row.position.x + 38, row.position.y + 30), it["label"], 19, row.size.x - 60, C_TEXT if enabled else C_DIM)
		var sub: String = it.get("sub", "")
		var block := gs.event_option_block(i)
		if block != "":
			sub = block
		_txt_fit(Vector2(row.position.x + 38, row.position.y + 54), sub, 14, row.size.x - 60, C_MUTED if block == "" else C_BAD)


# ─── 일시 정지·확인 ───────────────────────────────────────────
func _draw_pause() -> void:
	var r := Rect2(440, 90, 400, 500)
	_modal(r)
	_ttl(Vector2(r.get_center().x, r.position.y + 62), Loc.t("pause.title"), 40, C_ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	_menu_list(main.menu_items(), r.get_center().x, r.position.y + 92, 320, 62)
	_txt(Vector2(r.get_center().x, r.end.y - 18), Loc.t("pause.autosave"), 13, C_DIM, HORIZONTAL_ALIGNMENT_CENTER)


func _draw_confirm() -> void:
	var r := Rect2(400, 220, 480, 270)
	_modal(r, 0.7)
	var what := Loc.t("confirm." + String(main.confirm_kind))
	_bold_fit(Vector2(r.get_center().x, r.position.y + 52), what, 24, r.size.x - 40, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_txt_fit(Vector2(r.get_center().x, r.position.y + 82), Loc.t("confirm.lose"), 15, r.size.x - 40, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_menu_list(main.menu_items(), r.get_center().x, r.position.y + 106, 240, 64)


# ─── 납품 완료 ───────────────────────────────────────────────
func _draw_order_done() -> void:
	var gs: GameState = main.state
	var d: Dictionary = gs.last_delivery
	if d.is_empty():
		return
	var o: Dictionary = d["order"]
	var r := Rect2(340, 66, 600, 540)
	_modal(r, 0.5)
	var cx := r.get_center().x
	var x := r.position.x + 40
	var xr := r.end.x - 40
	var y := r.position.y
	var pop := 1.0 + 0.25 * exp(-main.message_time * 6.0)
	_ttl(Vector2(cx, y + 64), Loc.t("done.title"), int(44 * pop), C_GOOD, HORIZONTAL_ALIGNMENT_CENTER, 8)
	_txt_fit(Vector2(cx, y + 98), Loc.t("done.line", {"client": Loc.t("client." + String(o["client"])), "sword": Loc.t("sword." + String(d["sword_id"])), "lv": d["level"]}), 16, r.size.x - 60, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	var total: int = int(d["reward"]) + int(d["bonus"])
	_coin_icon(Vector2(cx - 150, y + 150), 20)
	_ttl(Vector2(cx + 10, y + 172), "+" + _g(total), 58, Color(1.0, 0.86, 0.42), HORIZONTAL_ALIGNMENT_CENTER, 8)
	# 내역
	var ry := y + 214
	var over: int = d["over"]
	var calc := Loc.t("done.reward_base", {"g": _g(int(o["reward"]))})
	if over > 0:
		calc += "  ×  %.2f" % pow(1.0 + Balance.OVER_LEVEL_BONUS, over) + Loc.t("done.over", {"n": over})
	if float(d.get("reward_mul", 1.0)) > 1.001:
		calc += "  ×  %.2f" % float(d["reward_mul"])
	_txt_fit(Vector2(x, ry), calc, 14, r.size.x - 190, C_MUTED)
	_bold(Vector2(xr, ry), _g(int(d["reward"])), 16, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	_divider(x, xr, ry + 14)
	_bold(Vector2(x, ry + 40), Loc.t("order.objectives"), 15, C_STAR)
	var objs: Array = d["objectives"]
	for i in range(objs.size()):
		var res: Dictionary = objs[i]
		var yy := ry + 66 + i * 26
		var anim_on: bool = main.message_time > 0.35 + i * 0.25
		var st := "done" if res["ok"] else "fail"
		if anim_on:
			_obj_icon(Vector2(x + 9, yy - 5), st, 9.0)
		_txt_fit(Vector2(x + 26, yy), Objectives.label(res["obj"]), 15, r.size.x - 220, C_TEXT if res["ok"] else C_DIM)
		if anim_on:
			_bold(Vector2(xr, yy), ("+" + _g(int(res["gold"])) + "  ★") if res["ok"] else Loc.t("done.missed"), 15, C_STAR if res["ok"] else C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	var by := ry + 70 + maxi(1, objs.size()) * 26
	_divider(x, xr, by)
	_txt(Vector2(cx, by + 30), Loc.t("done.totals", {"g": _g(gs.gold), "s": gs.scrap, "stars": gs.stars}), 17, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	var next_line := ""
	if gs.finished:
		next_line = Loc.t("done.all_done")
	elif d.get("chapter_done", false):
		next_line = Loc.t("done.chapter_done", {"chapter": Loc.t("chapter." + gs.chapter_id())})
	else:
		next_line = Loc.t("done.next_info")
	_txt_fit(Vector2(cx, by + 58), next_line, 15, r.size.x - 60, C_ACCENT if gs.finished or d.get("chapter_done", false) else C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_menu_list(main.menu_items(), cx, r.end.y - 78, 280, 60)


# ─── 장 완료 ─────────────────────────────────────────────────
func _draw_chapter_clear() -> void:
	var gs: GameState = main.state
	var d: Dictionary = gs.last_delivery
	_dim(0.6)
	var r := Rect2(250, 80, 780, 520)
	_panel(r, Color(0.07, 0.052, 0.045, 0.97), C_STAR.darkened(0.3), 16, 2)
	var cx := r.get_center().x
	var y := r.position.y
	var cid := gs.chapter_id()
	_bold(Vector2(cx, y + 48), Loc.t("chapter.cleared_header", {"n": gs.chapter_index + 1}), 18, C_ACCENT, HORIZONTAL_ALIGNMENT_CENTER)
	var pop := 1.0 + 0.2 * exp(-main.message_time * 5.0)
	_ttl_fit(Vector2(cx, y + 110), Loc.t("chapter.%s.short" % cid), int(56 * pop), r.size.x - 80, C_STAR, HORIZONTAL_ALIGNMENT_CENTER, 10)
	Fonts.para(self, Fonts.body(), Vector2(r.position.x + 70, y + 160), Loc.t("chapter.%s.story" % cid), 17, C_MUTED, r.size.x - 140, HORIZONTAL_ALIGNMENT_CENTER)
	# 별
	var got := int(d.get("chapter_stars", 0))
	var tot := int(d.get("chapter_stars_total", 0))
	var sw := 36.0
	var sx := cx - (tot - 1) * sw * 0.5
	for i in range(tot):
		var on: bool = i < got and main.message_time > 0.4 + i * 0.15
		Icons.star(self, Vector2(sx + i * sw, y + 300), 15, on, C_STAR if on else C_DIM)
	_bold(Vector2(cx, y + 344), Loc.t("chapter.stars", {"n": got, "total": tot}), 18, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	if tot > 0 and got == tot:
		_bold(Vector2(cx, y + 372), Loc.t("chapter.perfect"), 16, C_STAR, HORIZONTAL_ALIGNMENT_CENTER)
	var nxt := gs.chapter_index + 1
	if nxt < Campaign.chapter_count():
		var nid: String = Balance.CHAPTERS[nxt]["id"]
		_txt_fit(Vector2(cx, y + 410), Loc.t("chapter.next_info", {"chapter": Loc.t("chapter." + nid)}), 16, r.size.x - 80, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_menu_list(main.menu_items(), cx, r.end.y - 84, 300, 62)


# ─── 엔딩 ────────────────────────────────────────────────────
func _draw_ending() -> void:
	var gs: GameState = main.state
	var g := gs.grade()
	_dim(0.55)
	var r := Rect2(200, 60, 880, 596)
	_panel(r, Color(0.07, 0.052, 0.045, 0.97), C_ACCENT.darkened(0.3), 16, 2)
	var x := r.position.x + 40
	var y := r.position.y
	_bold(Vector2(x, y + 44), Loc.t("ending.header"), 18, C_ACCENT)
	# 등급 메달
	var mc := Vector2(r.end.x - 120, y + 118)
	var pulse := 1.0 + 0.04 * sin(t * 3.0)
	draw_circle(mc, 72 * pulse, Color(0.3, 0.2, 0.08))
	draw_arc(mc, 72 * pulse, 0, TAU, 48, C_ACCENT, 4.0, true)
	for i in range(16):
		var a := i * TAU / 16.0 + t * 0.3
		draw_line(mc + Vector2.from_angle(a) * 78, mc + Vector2.from_angle(a) * 90, Color(C_ACCENT.r, C_ACCENT.g, C_ACCENT.b, 0.6), 3.0)
	_ttl(mc + Vector2(0, 34), g["grade"], 96, Color(1.0, 0.88, 0.45), HORIZONTAL_ALIGNMENT_CENTER, 8)
	_ttl_fit(Vector2(x, y + 102), Loc.t("grade.%s" % g["grade"]), 44, 560, C_TEXT)
	Fonts.para(self, Fonts.body(), Vector2(x, y + 142), Loc.t("ending.%s" % g["grade"]), 17, C_MUTED, 570)
	if main.new_record:
		_panel(Rect2(r.end.x - 196, y + 206, 152, 32), Color(0.35, 0.22, 0.05), C_ACCENT, 16, 2)
		_bold(Vector2(r.end.x - 120, y + 228), Loc.t("ending.best"), 16, Color(1, 0.9, 0.5), HORIZONTAL_ALIGNMENT_CENTER)
	_divider(x, r.end.x - 40, y + 256)
	var st: Dictionary = gs.stats
	var rows := [
		[Loc.t("stat.gold"), _g(gs.gold)], [Loc.t("stat.stars"), "%d / %d" % [gs.stars, st["objectives_total"]]],
		[Loc.t("stat.strikes"), Loc.t("unit.times", {"n": st["strikes"]})], [Loc.t("stat.great"), Loc.t("unit.times", {"n": st["great"]})],
		[Loc.t("stat.break"), Loc.t("unit.times", {"n": st["break"]})], [Loc.t("stat.guard"), Loc.t("unit.times", {"n": st["guard_saves"]})],
		[Loc.t("stat.best_level"), "+%d" % st["best_level"]], [Loc.t("stat.streak"), Loc.t("unit.times", {"n": st["max_streak"]})],
		[Loc.t("stat.tools"), "%d" % gs.tools.size()], [Loc.t("stat.time"), _fmt_time(gs.play_time)],
	]
	for i in range(rows.size()):
		var col := i % 2
		var rr := i / 2
		var px := x + col * 410
		var py := y + 290 + rr * 32
		_txt(Vector2(px, py), rows[i][0], 16, C_MUTED)
		_bold(Vector2(px + 350, py), rows[i][1], 18, C_TEXT, HORIZONTAL_ALIGNMENT_RIGHT)
	var ay := y + 290 + 5 * 32 + 6
	var ach: Array = main.run_achievements
	_txt_fit(Vector2(x, ay), Loc.t("ending.ach", {"n": ach.size(), "done": Profile.done_count(), "total": Balance.ACHIEVEMENTS.size()}), 14, r.size.x - 80, C_STAR)
	_txt(Vector2(x, ay + 24), Loc.t("ending.seed", {"seed": gs.seed_value}), 12, C_DIM)
	_menu_horizontal(main.menu_items(), r.get_center().x, r.end.y - 76, 220, 56)


func _draw_gameover() -> void:
	var gs: GameState = main.state
	_dim(0.65)
	var r := Rect2(330, 92, 620, 520)
	_panel(r, Color(0.07, 0.045, 0.04, 0.97), C_BAD.darkened(0.35), 16, 2)
	var cx := r.get_center().x
	var y := r.position.y
	var st: Dictionary = gs.stats
	ForgeView.outcome_icon(self, "break", Vector2(cx, y + 64), 26, C_BAD)
	if gs.mode == "endless":
		_ttl(Vector2(cx, y + 150), Loc.t("over.endless_title"), 52, C_ACCENT, HORIZONTAL_ALIGNMENT_CENTER, 8)
		_txt(Vector2(cx, y + 190), Loc.t("over.endless_sub"), 17, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		_ttl(Vector2(cx, y + 250), Loc.t("over.endless_score", {"n": gs.order_number}), 40, C_STAR, HORIZONTAL_ALIGNMENT_CENTER, 6)
		_txt(Vector2(cx, y + 284), Loc.t("over.endless_best", {"n": Profile.records["endless_best"]}), 16, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	else:
		_ttl(Vector2(cx, y + 150), Loc.t("over.title"), 60, C_BAD, HORIZONTAL_ALIGNMENT_CENTER, 8)
		_txt_fit(Vector2(cx, y + 190), Loc.t("over.sub"), 17, r.size.x - 40, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		var prog := gs.campaign_progress()
		_txt_fit(Vector2(cx, y + 226), Loc.t("over.reached", {"n": prog.x, "total": prog.y, "chapter": chapter_label(gs)}), 16, r.size.x - 40, C_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
	_txt_fit(Vector2(cx, y + 318), Loc.t("over.stats", {"strikes": st["strikes"], "great": st["great"], "brk": st["break"], "lv": st["best_level"], "stars": gs.stars, "time": _fmt_time(gs.play_time)}), 15, r.size.x - 40, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
	_txt_fit(Vector2(cx, y + 348), Loc.t("over.tip"), 14, r.size.x - 40, C_GOOD, HORIZONTAL_ALIGNMENT_CENTER)
	_menu_list(main.menu_items(), cx, y + 378, 320, 62)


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
		_panel(card, Color(0.13, 0.095, 0.06, 0.95) if done else Color(0.08, 0.065, 0.055, 0.9), C_STAR.darkened(0.25) if done else Color(0.24, 0.18, 0.13), 10, 2 if done else 1)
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
			var ul := Loc.t("ach.unlock_mode") if unlock == "endless" else Loc.t("ach.unlock_tool", {"tool": Loc.t("tool." + unlock)})
			_txt_fit(Vector2(card.end.x - 14, bottom_y), ul, 12, 200, C_STAR if done else C_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
	_menu_list(main.menu_items(), r.get_center().x, r.end.y - 62, 240, 54, 20)


func _draw_howto() -> void:
	var r := Rect2(90, 46, 1100, 612)
	_modal(r, 0.6)
	var x := r.position.x + 40
	var y := r.position.y
	var page: int = main.howto_page
	_ttl(Vector2(x, y + 54), Loc.t("menu.howto"), 32, C_ACCENT)
	var titles := [Loc.t("howto.tab0"), Loc.t("howto.tab1"), Loc.t("howto.tab2"), Loc.t("howto.tab3"), Loc.t("howto.tab4")]
	var tabs: Array = []
	for i in range(titles.size()):
		tabs.append("%d. %s" % [i + 1, titles[i]])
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
				[Loc.t("howto.r_select"), Loc.t("howto.p_select"), "Space · Enter", Loc.t("howto.m_select")],
				[Loc.t("howto.r_back"), Loc.t("howto.p_back"), "Esc · Backspace", Loc.t("howto.m_back")],
				[Loc.t("howto.r_move"), Loc.t("howto.p_move"), Loc.t("howto.k_move"), Loc.t("howto.m_move")],
				[Loc.t("btn.quench"), Loc.t("howto.p_quench"), "Q", Loc.t("howto.m_quench")],
				[Loc.t("btn.deliver"), Loc.t("howto.p_deliver"), "E", Loc.t("howto.m_deliver")],
				[Loc.t("howto.r_pause"), "Start · Menu  /  Options", "P · Esc", Loc.t("howto.m_back")],
				[Loc.t("howto.r_adjust"), Loc.t("howto.p_adjust"), "← →", Loc.t("howto.m_adjust")],
				[Loc.t("howto.r_full"), Loc.t("howto.p_full"), "F11 · ⌃⌘F", Loc.t("howto.p_full")],
			]
			for ri in range(rows.size()):
				var ry := cy + 38 + ri * 36
				if ri % 2 == 0:
					draw_rect(Rect2(x - 12, ry - 24, r.size.x - 56, 34), Color(1, 1, 1, 0.03))
				for ci in range(4):
					var f := Fonts.bold() if ci == 0 else Fonts.body()
					var size := _fit(f, rows[ri][ci], 16, (cols[ci + 1] - cols[ci] - 12) if ci < 3 else 300.0)
					Fonts.text(self, f, Vector2(cols[ci], ry), rows[ri][ci], size, C_TEXT if ci == 0 else C_MUTED)
			var ny := cy + 38 + rows.size() * 36 + 4
			for i in range(3):
				_txt_fit(Vector2(x, ny + i * 26), Loc.t("howto.note%d" % i), 15, r.size.x - 80, C_GOOD)
		1:
			for i in range(4):
				var k: String = Balance.OUTCOMES[i]
				var ry := cy + i * 44
				ForgeView.outcome_icon(self, k, Vector2(x + 12, ry - 6), 12, OUT_COL[k])
				_bold(Vector2(x + 36, ry), Loc.t("outcome." + k), 19)
				_txt_fit(Vector2(x + 130, ry), Loc.t("howto.out_" + k), 15, 470, C_MUTED)
			var hy := cy + 194
			_bold_fit(Vector2(x, hy), Loc.t("howto.heat", {"n": Balance.QUENCH_DROP}), 17, 600, C_TEXT)
			_txt_fit(Vector2(x, hy + 30), Loc.t("howto.cold", {"max": Balance.HEAT_COLD_BELOW - 1, "s": int(Balance.COLD_SUCCESS_TO_HOLD * 100), "g": int((1.0 - Balance.COLD_GREAT_KEEP) * 100)}), 15, 600, C_COLD.lerp(C_TEXT, 0.3))
			_txt_fit(Vector2(x, hy + 56), Loc.t("howto.warm", {"min": Balance.HEAT_COLD_BELOW, "max": Balance.HEAT_HOT_FROM - 1}), 15, 600, C_WARM.lerp(C_TEXT, 0.3))
			_txt_fit(Vector2(x, hy + 82), Loc.t("howto.hot", {"min": Balance.HEAT_HOT_FROM, "g0": int(Balance.HOT_GREAT_BONUS[0]), "g1": int(Balance.HOT_GREAT_BONUS[1]), "b0": "%.2f" % Balance.HOT_BREAK_MUL[0], "b1": "%.2f" % Balance.HOT_BREAK_MUL[1]}), 15, 600, C_HOT.lerp(C_TEXT, 0.3))
			_txt_fit(Vector2(x, hy + 116), Loc.t("howto.odds1"), 15, 600, C_GOOD)
			_txt_fit(Vector2(x, hy + 140), Loc.t("howto.odds2"), 15, 600, C_GOOD)
			_txt_fit(Vector2(x, hy + 164), Loc.t("howto.odds3"), 15, 600, C_GOOD)
			# 단계별 기본 확률 그래프
			var gx := x + 650
			var gy := cy - 10
			_bold_fit(Vector2(gx, gy), Loc.t("howto.chart"), 14, 370, C_ACCENT)
			var gw := 360.0
			var gh := 240.0
			var top := gy + 16
			var n := Balance.BASE_ODDS.size()
			var bw := gw / n
			for lv in range(n):
				var o := ForgeRules.get_odds("iron", lv, 45)
				var by := top + gh
				for k in Balance.OUTCOMES:
					var hh: float = gh * float(o[k]) / ForgeRules.PRECISION
					draw_rect(Rect2(gx + lv * bw + 1, by - hh, bw - 2, hh), OUT_COL[k].darkened(0.1))
					by -= hh
				if lv % 4 == 0:
					_txt(Vector2(gx + lv * bw + bw * 0.5, top + gh + 16), "+%d" % lv, 11, C_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
			_txt_fit(Vector2(gx, top + gh + 36), Loc.t("howto.chart_legend"), 12, 370, C_DIM)
		2:
			var lines := [
				["howto.camp_t", "howto.camp_d"], ["howto.choose_t", "howto.choose_d"], ["howto.obj_t", "howto.obj_d"],
				["howto.shop_t", "howto.shop_d"], ["howto.tool_t", "howto.tool_d"], ["howto.event_t", "howto.event_d"],
				["howto.ach_t", "howto.ach_d"], ["howto.endless_t", "howto.endless_d"],
			]
			var args := {"orders": Campaign.total_orders(), "chapters": Campaign.chapter_count(), "max": Balance.MAX_TOOLS,
				"pct": int(Balance.OBJECTIVE_BONUS * 100), "reserve": _g(Balance.SHOP_MIN_RESERVE)}
			for i in range(lines.size()):
				var ry := cy + i * 54
				_bold_fit(Vector2(x, ry), Loc.t(lines[i][0]), 17, 200, C_ACCENT)
				Fonts.para(self, Fonts.body(), Vector2(x + 220, ry), Loc.t(lines[i][1], args), 15, C_MUTED, r.size.x - 300, HORIZONTAL_ALIGNMENT_LEFT, 4.0, 2)
		3:
			var lines2 := [
				["howto.risk_t", "howto.risk_d"], ["howto.cost_t", "howto.cost_d"], ["howto.scrap_t", "howto.scrap_d"],
				["howto.melt_t", "howto.melt_d"], ["howto.guard_t", "howto.guard_d"], ["howto.sell_t", "howto.sell_d"],
				["howto.bankrupt_t", "howto.bankrupt_d"], ["howto.save_t", "howto.save_d"],
			]
			var args2 := {"pct": int(Balance.OVER_LEVEL_BONUS * 100), "max": Balance.MAX_PREFORGE, "guard": Balance.GUARD_SCRAP_COST,
				"sell": Balance.SCRAP_SELL_PRICE}
			for i in range(lines2.size()):
				var ry := cy + i * 50
				_bold_fit(Vector2(x, ry), Loc.t(lines2[i][0]), 17, 200, C_ACCENT if not Loc.t(lines2[i][0]).begins_with(" ") else C_TEXT)
				_txt_fit(Vector2(x + 220, ry), Loc.t(lines2[i][1], args2), 15, r.size.x - 300, C_MUTED)
			var gy2 := cy + lines2.size() * 50 + 4
			var gtxt := Loc.t("howto.grades")
			for g in Balance.GRADES:
				if int(g["min_gold"]) > 0:
					gtxt += Loc.t("howto.grade_row", {"g": g["grade"], "gold": _g(int(g["min_gold"]))})
				else:
					gtxt += Loc.t("howto.grade_rest", {"g": g["grade"]})
			_bold_fit(Vector2(x, gy2), gtxt, 16, r.size.x - 80, C_TEXT)
		4:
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
	_panel(r, Color(0.13, 0.09, 0.04, 0.97), C_STAR, 12, 2)
	Icons.medal(self, a.get("icon", "star"), Vector2(r.position.x + 40, r.get_center().y), 24, true, t)
	_bold(Vector2(r.position.x + 78, r.position.y + 28), Loc.t("toast.title"), 14, C_STAR)
	_bold_fit(Vector2(r.position.x + 78, r.position.y + 52), Loc.t("ach." + id), 19, w - 96)
	var unlock: String = a.get("unlock", "")
	if unlock != "":
		var ul := Loc.t("ach.unlock_mode") if unlock == "endless" else Loc.t("ach.unlock_tool", {"tool": Loc.t("tool." + unlock)})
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
				return [["", Loc.t("hint.striking")]]
			return [["nav_h", Loc.t("hint.choose_action")], ["confirm", Loc.t("hint.run")], ["quench", Loc.t("btn.quench")], ["deliver", Loc.t("btn.deliver")], ["back", Loc.t("hint.menu")]]
		S.BLANK:
			return [["nav_v", Loc.t("hint.move")], ["nav_h", Loc.t("hint.adjust")], ["confirm", Loc.t("hint.select")], ["back", Loc.t("hint.menu")]]
		S.SETTINGS:
			return [["nav_v", Loc.t("hint.move")], ["nav_h", Loc.t("hint.adjust")], ["confirm", Loc.t("hint.select")], ["back", Loc.t("hint.back")]]
		S.HOWTO, S.ACHIEVEMENTS:
			return [["nav_h", Loc.t("hint.page")], ["confirm", Loc.t("menu.back")], ["back", Loc.t("hint.back")]]
		S.ORDER_SELECT:
			if main.state.offers.size() > 1:
				return [["nav_h", Loc.t("hint.choose_order")], ["confirm", Loc.t("select.take")], ["back", Loc.t("hint.menu")]]
			return [["confirm", Loc.t("select.take")], ["back", Loc.t("hint.menu")]]
		S.ORDER_DONE, S.CHAPTER_CLEAR:
			return [["confirm", Loc.t("hint.continue")], ["back", Loc.t("hint.menu")]]
		S.EVENT:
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
	_panel(r, Color(0.08, 0.06, 0.05, 0.98), C_BAD if not main.reconnected else C_GOOD, 16, 3)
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
