
class_name HazardLeak
extends Interactable
## 破洞漏水：刷在甲板地面格上，靠近长按修复。

const COLOR: Color = Color(0.20, 0.55, 0.95)


func get_kind() -> StringName:
	return &"leak"


func get_display_name() -> String:
	return "破洞漏水"


func get_color() -> Color:
	return COLOR
