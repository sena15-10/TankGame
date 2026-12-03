extends Node2D
## 段階1の確認用: 定数・画面サイズ・レイヤー名・入力マップを調べて結果を表示する。

const EXPECTED_ACTIONS: Array[StringName] = [
	&"move_up", &"move_down", &"move_left", &"move_right", &"fire", &"place_mine",
]
const EXPECTED_LAYERS: Array[String] = ["wall", "player", "enemy", "bullet", "mine", "hole"]


func _ready() -> void:
	var lines: PackedStringArray = PackedStringArray()
	lines.append(_check("TILE_SIZE = 32", Constants.TILE_SIZE == 32))
	lines.append(_check("STAGE_COLS = 26", Constants.STAGE_COLS == 26))
	lines.append(_check("STAGE_ROWS = 18", Constants.STAGE_ROWS == 18))
	var width: int = ProjectSettings.get_setting("display/window/size/viewport_width")
	var height: int = ProjectSettings.get_setting("display/window/size/viewport_height")
	lines.append(_check("画面サイズ 832x576", width == 832 and height == 576))
	for index: int in EXPECTED_LAYERS.size():
		var setting: String = "layer_names/2d_physics/layer_%d" % (index + 1)
		var layer_name: String = ProjectSettings.get_setting(setting, "")
		lines.append(_check("レイヤー%d = %s" % [index + 1, EXPECTED_LAYERS[index]],
				layer_name == EXPECTED_LAYERS[index]))
	for action: StringName in EXPECTED_ACTIONS:
		lines.append(_check("入力 %s" % action, InputMap.has_action(action)))

	var label: Label = Label.new()
	label.position = Vector2(16.0, 16.0)
	label.text = "\n".join(lines)
	add_child(label)
	print(label.text)


func _check(title: String, passed: bool) -> String:
	return "%s  %s" % ["OK" if passed else "NG", title]
