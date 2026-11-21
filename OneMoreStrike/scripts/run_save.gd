## 진행 중인 판 저장·이어하기. 상태를 Godot 변수 텍스트(var_to_str)로 저장해 64비트 난수 상태까지 정확히 보존한다.
## 자동 테스트 중(persist=false)에는 디스크 대신 메모리에 저장한다.
class_name RunSave
extends RefCounted

const PATH := "user://run_save.txt"

static var _memory := ""


static func save(gs: GameState, persist: bool) -> void:
	var text := var_to_str(gs.to_dict())
	if not persist:
		_memory = text
		return
	var tmp := PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_warning("run save failed: %d" % FileAccess.get_open_error())
		return
	f.store_string(text)
	f.close()
	DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(PATH))


static func _read(persist: bool) -> String:
	if not persist:
		return _memory
	if not FileAccess.file_exists(PATH):
		return ""
	return FileAccess.get_file_as_string(PATH)


static func exists(persist: bool) -> bool:
	var d = _parse(_read(persist))
	return d is Dictionary and int(d.get("save_version", 0)) == GameState.SAVE_VERSION


static func peek(persist: bool) -> Dictionary:
	var d = _parse(_read(persist))
	return d if d is Dictionary else {}


static func load_into(gs: GameState, persist: bool) -> bool:
	var d = _parse(_read(persist))
	if not (d is Dictionary):
		return false
	return gs.from_dict(d)


static func clear(persist: bool) -> void:
	_memory = ""
	if persist and FileAccess.file_exists(PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))


static func _parse(text: String) -> Variant:
	if text.strip_edges() == "":
		return null
	return str_to_var(text)
