## 입력 액션 등록. 게임패드·키보드를 같은 액션 이름으로 묶는다. (마우스는 main.gd에서 직접 처리)
class_name InputSetup
extends RefCounted

const STICK_DEADZONE := 0.5
const ALL_DEVICES := -1

# 키는 물리 키 위치(physical_keycode)로 등록해 한/영 입력 상태와 무관하게 동작한다.
const ACTIONS := {
	"confirm": {"keys": [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER], "buttons": [JOY_BUTTON_A]},
	"back": {"keys": [KEY_ESCAPE, KEY_BACKSPACE], "buttons": [JOY_BUTTON_B]},
	"quench": {"keys": [KEY_Q], "buttons": [JOY_BUTTON_X]},
	"deliver": {"keys": [KEY_E], "buttons": [JOY_BUTTON_Y]},
	"pause": {"keys": [KEY_P], "buttons": [JOY_BUTTON_START]},
	"nav_left": {"keys": [KEY_LEFT, KEY_A], "buttons": [JOY_BUTTON_DPAD_LEFT], "axis": [JOY_AXIS_LEFT_X, -1.0]},
	"nav_right": {"keys": [KEY_RIGHT, KEY_D], "buttons": [JOY_BUTTON_DPAD_RIGHT], "axis": [JOY_AXIS_LEFT_X, 1.0]},
	"nav_up": {"keys": [KEY_UP, KEY_W], "buttons": [JOY_BUTTON_DPAD_UP], "axis": [JOY_AXIS_LEFT_Y, -1.0]},
	"nav_down": {"keys": [KEY_DOWN, KEY_S], "buttons": [JOY_BUTTON_DPAD_DOWN], "axis": [JOY_AXIS_LEFT_Y, 1.0]},
}


static func setup() -> void:
	for action in ACTIONS:
		if InputMap.has_action(action):
			InputMap.erase_action(action)
		InputMap.add_action(action, STICK_DEADZONE)
		var spec: Dictionary = ACTIONS[action]
		for k in spec["keys"]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
		for b in spec["buttons"]:
			var jb := InputEventJoypadButton.new()
			jb.button_index = b
			jb.device = ALL_DEVICES
			InputMap.action_add_event(action, jb)
		if spec.has("axis"):
			var jm := InputEventJoypadMotion.new()
			jm.axis = spec["axis"][0]
			jm.axis_value = spec["axis"][1]
			jm.device = ALL_DEVICES
			InputMap.action_add_event(action, jm)


## 패드 이름·제조사로 버튼 표기 스타일을 고른다: xbox / ps / nintendo / generic
static func pad_style(device: int) -> String:
	var name := Input.get_joy_name(device).to_lower()
	var info: Dictionary = Input.get_joy_info(device)
	var vendor := int(info.get("vendor_id", 0))
	if vendor == 0x054C or name.contains("playstation") or name.contains("dualsense") \
			or name.contains("dualshock") or name.contains("ps4") or name.contains("ps5") \
			or name.contains("sony"):
		return "ps"
	if vendor == 0x045E or name.contains("xbox") or name.contains("xinput") or name.contains("microsoft"):
		return "xbox"
	if vendor == 0x057E or name.contains("nintendo") or name.contains("switch") or name.contains("joy-con") \
			or name.contains("pro controller"):
		return "nintendo"
	return "generic"
