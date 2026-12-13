extends Control
## ステージメイクの、いちばん上に出す「ステージの名前と保存の有無」の確認用。次のことを自動で調べて OK / NG を出す:
## ・はじめ: 新しいステージは「新しいステージ」と出て、保存していない印はない
## ・変える: 壁を置くと「＊ 保存していない変更があります」が付き、色が黄色になる
## ・保存: 保存できると、付けた名前だけになる（印が消える）
## ・開く: ほかのステージを開くと、その名前になり、印はない。Ctrl+Z で戻すと印が付く
## ・テストプレイ: 遊んでいる間は、面と一緒に隠れる
## 調べ終わると、そのまま手でさわれる。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
const TEST_SAVE_PATH: String = "user://test_stage_maker_title_save.cfg"
const WALL_CELL: Vector2i = Vector2i(8, 5)
const ENEMY_CELL: Vector2i = Vector2i(20, 8)
const INPUT_FRAMES: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = ["はじめ", "変える", "保存", "開く", "テストプレイ"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _maker: StageMaker = null
var _title: StageMakerTitle = null
var _file_menu: StageMakerFileMenu = null
var _panel: ColorRect = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.save_path = TEST_SAVE_PATH
	add_child(_maker)
	_title = _maker.find_child("Title", true, false) as StageMakerTitle
	_file_menu = _maker.get_node("%FileMenu") as StageMakerFileMenu
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	await _wait()
	var first: String = _title.text
	_notes[0] = "「%s」" % first
	_set_check(0, first == StageMakerTitle.NEW_NAME)
	_maker.select_part(StageEdit.Part.WALL)
	await _click(WALL_CELL)
	var changed: String = _title.text
	var yellow: bool = _title.get_theme_color(&"font_color") == StageMakerTitle.UNSAVED_COLOR
	_notes[1] = "壁を置く →「%s」・黄色 %s" % [changed, _yes(yellow)]
	_set_check(1, changed == StageMakerTitle.NEW_NAME + StageMakerTitle.UNSAVED_TEXT and yellow)
	# 保存の窓を使わずに、保存できたときと同じ流れ（名前が決まって、saved が出る）にする。
	_file_menu.current_name = "ためし面"
	_file_menu.saved.emit("ためし面")
	var saved: String = _title.text
	_notes[2] = "保存 →「%s」" % saved
	_set_check(2, saved == "ためし面")
	_file_menu.current_name = "もらった面"
	_file_menu.loaded.emit(StageEdit.make_new(), "もらった面")
	var opened: String = _title.text
	await _click(WALL_CELL)
	_maker.undo()
	var after_undo: String = _title.text
	_notes[3] = "開く →「%s」、壁を置いて Ctrl+Z →「%s」" % [opened, after_undo]
	_set_check(3, opened == "もらった面" and after_undo == "もらった面" + StageMakerTitle.UNSAVED_TEXT)
	StageEdit.place_enemy(_maker.data, "gray", ENEMY_CELL, StageEdit.MAX_ENEMIES)
	var started: bool = _maker.start_test_play()
	await _wait()
	var hidden_in_play: bool = not _title.is_visible_in_tree()
	_maker.get_node("TestPlay").finished.emit(StageTestPlay.Result.QUIT)
	await _wait()
	var back: bool = _title.is_visible_in_tree()
	_notes[4] = "始まる %s・その間は隠れる %s・終わると出る %s" % [_yes(started), _yes(hidden_in_play), _yes(back)]
	_set_check(4, started and hidden_in_play and back)
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	print("名前と保存の有無の確認: " + " / ".join(parts))


static func _yes(value: bool) -> String:
	return "はい" if value else "いいえ"


func _click(cell: Vector2i) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = get_viewport().get_final_transform() * _maker.cell_to_screen(cell)
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = (MOUSE_BUTTON_MASK_LEFT if pressed else 0) as MouseButtonMask
		Input.parse_input_event(event)
		await _wait()


func _wait() -> void:
	for frame: int in INPUT_FRAMES:
		await get_tree().process_frame


func _set_check(index: int, ok: bool) -> void:
	_checks[index] = Check.OK if ok else Check.NG
	_update_label()


func _make_panel() -> void:
	_panel = ColorRect.new()
	_panel.color = PANEL_COLOR
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_label = Label.new()
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_panel.add_child(_label)


func _update_label() -> void:
	var lines: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		lines.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	_label.text = "\n".join(lines)
	_label.reset_size()
	_panel.size = _label.get_minimum_size() + Vector2(TEXT_MARGIN * 2.0, 4.0)
