extends Node
## 应急指挥快捷键与显式选舱输入捕获（挂为主沙盒子节点并置于末位）。
## GUI 按钮命中优先：武装选舱态鼠标位于可见按钮/HUD STOP 控件上时不消费事件，交还正常 GUI。

var _host: Node = null


func setup(host: Node) -> void:
	_host = host


func _input(event: InputEvent) -> void:
	if _host == null or not is_inside_tree():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and bool(_host.call("is_screen_point_over_gui", mb.position)):
			return
	if bool(_host.call("_handle_command_input", event)):
		get_viewport().set_input_as_handled()
