
class_name HazardWindow
extends Interactable
## 撞窗威胁：刷在左右最外圈的舷窗格上，靠近长按修复。

const COLOR: Color = Color(0.95, 0.45, 0.15)


func get_kind() -> StringName:
	return &"window_threat"


func get_display_name() -> String:
	return "撞窗威胁"


func get_color() -> Color:
	return COLOR
