
class_name HazardLeak
extends Interactable
## 破洞漏水：刷在甲板地面格上，靠近长按修复。

## 深蓝警示色：与浅青舷窗明确区分。
const COLOR: Color = Color(0.12, 0.28, 0.80)


func get_kind() -> StringName:
	return &"leak"


func get_display_name() -> String:
	return "破洞漏水"


func get_color() -> Color:
	return COLOR
