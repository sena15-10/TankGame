extends Node2D
## 段階2の確認用: ステージを読み込んで壁を表示する。
## 1 / 2 / 3 / 4 キーで面を切り替え、E キーでわざと壊れたデータを読ませる。

const STAGE_SCENE: PackedScene = preload("res://scenes/stage.tscn")
const BROKEN_STAGE_TEXT: String = "######\n#.P..#\n######"
const MARKER_COLOR: Color = Color(0.1, 0.1, 0.1)

var _stage: Stage = null
var _markers: Node2D = null
var _label: Label = null


func _ready() -> void:
	_stage = STAGE_SCENE.instantiate() as Stage
	add_child(_stage)
	_markers = Node2D.new()
	add_child(_markers)
	_label = Label.new()
	_label.position = Vector2(8.0, 4.0)
	add_child(_label)
	_show_stage(1)


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	match key_event.physical_keycode:
		KEY_1:
			_show_stage(1)
		KEY_2:
			_show_stage(2)
		KEY_3:
			_show_stage(3)
		KEY_4:
			_show_stage(4)
		KEY_E:
			var broken: StageData = StageLoader.parse(BROKEN_STAGE_TEXT, "壊れたテストデータ")
			_label.text = "壊れたデータ: %s" % ("読み込まなかった (OK)" if broken == null else "読み込んでしまった (NG)")


func _show_stage(stage_number: int) -> void:
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(stage_number))
	if data == null:
		_label.text = "STAGE %d を読み込めません" % stage_number
		return
	_stage.build(data)
	for child: Node in _markers.get_children():
		child.queue_free()
	_add_marker("P", data.player_cell)
	for cell: Vector2i in data.gray_cells:
		_add_marker("g", cell)
	for cell: Vector2i in data.brown_cells:
		_add_marker("b", cell)
	_label.text = "STAGE %d   壁 %d マス / 灰 %d / 茶 %d   [1][2][3][4] 切り替え  [E] 壊れたデータ" % [
			stage_number, data.wall_cells.size(), data.gray_cells.size(), data.brown_cells.size()]
	print(_label.text)


func _add_marker(text: String, cell: Vector2i) -> void:
	var marker: Label = Label.new()
	marker.text = text
	marker.modulate = MARKER_COLOR
	marker.position = StageData.cell_to_position(cell) - Vector2(5.0, 12.0)
	_markers.add_child(marker)
