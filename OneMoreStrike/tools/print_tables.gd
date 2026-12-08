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
			line += " %s |" % ForgeRules.format_permille(ForgeRules.get_odds(id, lv)["break"])
		print(line)
	print("")
	print("| 검 | 재료 | 타격 비용 | 파괴 배율 | 보상 기준 |")
	print("|---|---|---|---|---|")
	for id in Balance.SWORD_IDS:
		var s: Dictionary = Balance.SWORDS[id]
		print("| %s | %d금 | %d + 단계×%d금 (강타 ×%.1f) | ×%.2f | %d × %.2f^단계 |" % [
			Loc.t("sword." + id), s["blank_cost"], s["strike_base"], s["strike_step"], Balance.POWER_COST_MUL, s["break_mul"], s["reward_base"], Balance.REWARD_GROWTH])
	print("")
	print("| 대장간 | 첫 주문 | 이동 조건 | 나오는 검 | 장터 가격 | 불씨 배율 | 혜택 |")
	print("|---|---|---|---|---|---|---|")
	for i in range(Balance.LOCATIONS.size()):
		var l: Dictionary = Balance.LOCATIONS[i]
		if not l.get("ready", false):
			print("| %s | 준비 중 | | | | | |" % Loc.t("loc." + String(l["id"])))
			continue
		var sw := []
		for s2 in l["swords"]:
			sw.append(Loc.t("sword." + String(s2)))
		print("| %s | +%d (납품마다 +1, 최대 +%d) | +%d 검 %d자루 | %s | ×%.1f | ×%.1f | %s |" % [Loc.t("loc." + String(l["id"])), l["base_level"],
			Balance.ORDER_MAX_LEVEL, l["goal"], l["goal_count"], ", ".join(sw), l["price_mul"], l["ember_mul"], str(l["perks"])])
	print("")
	print("| 영구 강화 | 최대 | 1단계 값 | 값 배율 | 열리는 곳 | 최대 단계 효과 |")
	print("|---|---|---|---|---|---|")
	for id in Balance.UPGRADE_IDS:
		var u: Dictionary = Balance.UPGRADES[id]
		var total := 0
		for lv in range(int(u["max"])):
			total += int(ceil(float(u["cost"]) * pow(float(u["growth"]), lv)))
		print("| %s | %d | %d | ×%.2f | %s | %s (총 %d불씨) |" % [Loc.t("up." + id), u["max"], u["cost"], u["growth"],
			Loc.t("loc." + String(Balance.LOCATIONS[int(u["loc"])]["id"])), Loc.t("up.%s.fx" % id, {"v": str(snappedf(float(u["step"]) * int(u["max"]), 0.01))}), total])
	print("")
	print("| 유물 | 효과 | 기본 가격 | 해금 |")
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
		if u2 != "":
			ul = Loc.t("tool." + u2)
		print("| %s | %s | %s |" % [Loc.t("ach." + String(a["id"])), Loc.t("ach.%s.desc" % a["id"]), ul])
	print("")
	print("예시: 흑요 대검 +10")
	for pw in [false, true]:
		var o := ForgeRules.get_odds("obsidian", 10, {}, pw)
		print("  %s: 대성공 %s 성공 %s 유지 %s 파괴 %s · 비용 %d금" % ["강타" if pw else "망치질",
			ForgeRules.format_permille(o["great"]), ForgeRules.format_permille(o["success"]),
			ForgeRules.format_permille(o["hold"]), ForgeRules.format_permille(o["break"]), ForgeRules.strike_cost("obsidian", 10, {}, pw)])
	quit(0)
