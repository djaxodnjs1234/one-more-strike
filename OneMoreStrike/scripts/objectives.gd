## 보너스 목표(선택 과제) 판정. 주문마다 1~2개, 달성하면 별 1개 + 기본 보상의 30% 추가 금화.
## 상태: done(이미 달성·확정) / ok(지금 납품하면 달성) / pending(아직) / fail(이번 주문에서는 불가능)
class_name Objectives
extends RefCounted


static func label(obj: Dictionary) -> String:
	return Loc.t("obj." + String(obj["type"]), {"n": int(obj.get("n", 0))})


static func status(obj: Dictionary, gs: GameState) -> Dictionary:
	var os: Dictionary = gs.order_stats
	var n := int(obj.get("n", 0))
	match String(obj["type"]):
		"no_break":
			return _s("fail" if int(os.get("breaks", 0)) > 0 else "ok")
		"greats":
			var g := int(os.get("greats", 0))
			return _s("done" if g >= n else "pending", "%d/%d" % [mini(g, n), n])
		"strikes_max":
			var s := int(os.get("strikes", 0))
			return _s("fail" if s > n else "ok", "%d/%d" % [s, n])
		"no_quench":
			return _s("fail" if int(os.get("quenches", 0)) > 0 else "ok")
		"over":
			var need := int(gs.order.get("min_level", 0)) + n
			var cur := gs.level if gs.has_sword() else 0
			return _s("ok" if gs.has_sword() and cur >= need else "pending", "+%d/+%d" % [cur, need])
		"no_hot":
			return _s("fail" if int(os.get("hot_strikes", 0)) > 0 else "ok")
		"streak":
			var best := int(os.get("max_streak", 0))
			var cur := int(gs.success_streak)
			return _s("done" if best >= n else "pending", "%d/%d" % [mini(maxi(best, cur), n), n])
		"no_scrap":
			return _s("fail" if int(os.get("scrap_used", 0)) > 0 else "ok")
	return _s("pending")


static func achieved(obj: Dictionary, gs: GameState) -> bool:
	return status(obj, gs)["state"] in ["done", "ok"]


static func _s(state: String, progress: String = "") -> Dictionary:
	return {"state": state, "progress": progress}
