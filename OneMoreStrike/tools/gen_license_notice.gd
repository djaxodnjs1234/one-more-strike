## Godot 엔진과 엔진에 포함된 서드파티 라이브러리의 저작권·라이선스 고지를 엔진에서 직접 읽어
## GODOT_COPYRIGHT.txt로 저장한다. (Godot 문서 'Complying with licenses' 권장 사항)
## 실행: godot --headless --path . -s res://tools/gen_license_notice.gd
extends SceneTree


func _init() -> void:
	var out := PackedStringArray()
	var v: Dictionary = Engine.get_version_info()
	out.append("Godot Engine %s — copyright and license notices" % v["string"])
	out.append("이 게임은 Godot Engine으로 만들어졌습니다. 아래는 엔진과 엔진에 포함된 서드파티 구성 요소의 고지입니다.")
	out.append("This game uses the Godot Engine. Below are the notices for the engine and its third-party components.")
	out.append("")
	out.append("=".repeat(72))
	out.append("Godot Engine — MIT License")
	out.append("=".repeat(72))
	out.append(Engine.get_license_text())
	out.append("")
	out.append("=".repeat(72))
	out.append("Third-party components")
	out.append("=".repeat(72))
	for c in Engine.get_copyright_info():
		out.append("")
		out.append("- " + String(c["name"]))
		for p in c["parts"]:
			for cr in p["copyright"]:
				out.append("  Copyright (c) " + String(cr))
			out.append("  License: " + String(p["license"]))
	out.append("")
	out.append("=".repeat(72))
	out.append("License texts")
	out.append("=".repeat(72))
	var lic: Dictionary = Engine.get_license_info()
	var names := lic.keys()
	names.sort()
	for n in names:
		out.append("")
		out.append("----- " + String(n) + " -----")
		out.append(String(lic[n]))
	var f := FileAccess.open("res://GODOT_COPYRIGHT.txt", FileAccess.WRITE)
	f.store_string("\n".join(out) + "\n")
	f.close()
	for c in Engine.get_copyright_info():
		if String(c["name"]).to_lower().contains("freetype"):
			print("FREETYPE: ", c["parts"][0]["copyright"])
	print("components: %d, licenses: %d" % [Engine.get_copyright_info().size(), lic.size()])
	quit(0)
