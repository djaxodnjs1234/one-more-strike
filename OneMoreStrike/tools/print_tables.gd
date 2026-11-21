## README용 표 출력: 게임이 실제로 쓰는 데이터·계산 결과를 그대로 마크다운으로 찍는다.
## 실행: godot --headless --path . -s res://tools/print_tables.gd
extends SceneTree


func _init() -> void:
	Loc.lang = "ko"
	print("| 현재 단계 | 대성공 | 성공 | 유지 | 파괴(기본) | 파괴: 무쇠 ×%.2f | 파괴: 세검 ×%.2f | 파괴: 흑요 ×%.2f |" % [
		Balance.SWORDS["iron"]["break_mul"], Balance.SWORDS["rapier"]["break_mul"], Balance.SWORDS["obsidian"]["break_mul"]])
	print("|---|---|---|---|---|---|---|---|")
	for lv in range(Balance.BASE_ODDS.size()):
		var row: Array = Balance.BASE_ODDS[lv]
		var line := "| +%d | %d%% | %d%% | %d%% | %d%% |" % [lv, row[0], row[1], row[2], row[3]]
		for id in Balance.SWORD_IDS:
			line += " %s |" % ForgeRules.format_permille(ForgeRules.get_odds(id, lv, 45)["break"])
		print(line)
	print("")
	print("| 검 | 재료 | 타격 비용 | 열/타격 | 파괴 배율 | 파괴 시 고철 | 녹여넣기 | 보상 기준 |")
	print("|---|---|---|---|---|---|---|---|")
	for id in Balance.SWORD_IDS:
		var s: Dictionary = Balance.SWORDS[id]
		print("| %s | %d금 | %d + 단계×%d금 | +%d | ×%.2f | %d + 단계×%.1f | 고철 %d / +1단계 | %d × 1.3^단계 |" % [
			Loc.t("sword." + id), s["blank_cost"], s["strike_base"], s["strike_step"], s["heat_gain"], s["break_mul"],
			s["scrap_base"], s["scrap_per_level"], s["melt_cost"], s["reward_base"]])
	print("")
	print("| 장 | 주문 | 요구 단계 (안정 / 고수익) | 나오는 검 | 장터 가격 |")
	print("|---|---|---|---|---|")
	for c in range(Balance.CHAPTERS.size()):
		var ch: Dictionary = Balance.CHAPTERS[c]
		for i in range(ch["slots"].size()):
			var sl: Dictionary = ch["slots"][i]
			if sl.has("fixed"):
				var f: Dictionary = Balance.FIXED_ORDERS[sl["fixed"]]
				var rw: int = f.get("reward", ForgeRules.base_reward(f["sword"], f["min_level"], f.get("boss", false)))
				var objs := []
				for o in f["objectives"]:
					objs.append(Objectives.label(o))
				print("| %s | %d | **고정: %s +%d** (보상 %d금, 목표: %s) | %s | ×%.1f |" % [Loc.t("chapter.%s.short" % ch["id"]), i + 1,
					Loc.t("client." + String(f["client"])), f["min_level"], rw, ", ".join(objs), Loc.t("sword." + String(f["sword"])), ch["price_mul"]])
			else:
				var sw := []
				for s2 in sl["swords"]:
					sw.append(Loc.t("sword." + String(s2)))
				print("| %s | %d | +%d / +%d | %s | ×%.1f |" % [Loc.t("chapter.%s.short" % ch["id"]), i + 1, sl["levels"][0],
					maxi(int(sl["levels"][1]), int(sl["levels"][0]) + 1), ", ".join(sw), ch["price_mul"]])
	print("")
	print("| 도구 | 효과 | 기본 가격 | 해금 |")
	print("|---|---|---|---|")
	for id in Balance.TOOL_IDS:
		var t: Dictionary = Balance.TOOLS[id]
		var u: String = t["unlock"]
		print("| %s | %s | %d금 | %s |" % [Loc.t("tool." + id), Loc.t("tool.%s.desc" % id), t["price"], "처음부터" if u == "" else "도전과제 「%s」" % Loc.t("ach." + u)])
	print("")
	print("| 도전과제 | 조건 | 해금 |")
	print("|---|---|---|")
	for a in Balance.ACHIEVEMENTS:
		var u2: String = a.get("unlock", "")
		var ul := ""
		if u2 == "endless":
			ul = "무한 단조"
		elif u2 != "":
			ul = Loc.t("tool." + u2)
		print("| %s | %s | %s |" % [Loc.t("ach." + String(a["id"])), Loc.t("ach.%s.desc" % a["id"]), ul])
	print("")
	print("예시: 흑요 대검 +10")
	for h in [10, 45, 65, 82, 100]:
		var o := ForgeRules.get_odds("obsidian", 10, h)
		print("  열 %3d (%s): 대성공 %s 성공 %s 유지 %s 파괴 %s" % [h, ForgeRules.heat_zone_name(ForgeRules.heat_zone(h)),
			ForgeRules.format_permille(o["great"]), ForgeRules.format_permille(o["success"]),
			ForgeRules.format_permille(o["hold"]), ForgeRules.format_permille(o["break"])])
	quit(0)
