class_name FocusChain
extends RefCounted
## キーで選ぶ順をつなぐ（スペシャルの画面）。何もつながないと、端から後ろのタイトル画面のボタンへ、選択が移ってしまうため、
## 端まで行ったら反対の端へもどす。


## 上下（と Tab）で、上から順に回す。
static func column(controls: Array[Control]) -> void:
	for index: int in controls.size():
		link(controls[index], controls[posmod(index - 1, controls.size())], controls[(index + 1) % controls.size()])


## 左右で、左から順に回す。
static func row(controls: Array[Control]) -> void:
	for index: int in controls.size():
		var control: Control = controls[index]
		control.focus_neighbor_left = control.get_path_to(controls[posmod(index - 1, controls.size())])
		control.focus_neighbor_right = control.get_path_to(controls[(index + 1) % controls.size()])


static func link(control: Control, above: Control, below: Control) -> void:
	control.focus_neighbor_top = control.get_path_to(above)
	control.focus_previous = control.get_path_to(above)
	control.focus_neighbor_bottom = control.get_path_to(below)
	control.focus_next = control.get_path_to(below)
