extends Control
## ステージメイクの「消す」ボタンと「操作一覧」の確認用。編集画面を出し、次のことを自動で調べて OK / NG を出す:
## ・消す: X キーで「消す」が選ばれ（ボタンが押した見た目・下の段の説明が変わる）、左クリックで壁が消える。Ctrl+Z で戻る
## ・ボタンで消す: 左の欄の「消す」を押しても選ばれ、押したまま動かすと続けて消える。1 キーで木の壁にもどると、左クリックで置ける
## ・一覧を開く: F1 で操作一覧が開き、全部のキー（1・2・3、X、4〜7、E、Tab、Enter、Ctrl+Z・Y・S・O、Esc、F1）が書いてある
## ・開いている間: ステージをクリックしても置かれず、一覧が閉じるだけ。Esc は一覧を閉じるだけで、タイトルへはもどらない
## ・下のボタン: 下の段の「？ 操作一覧」で開き、F1 で閉じる。ボタンは下の段に収まる
## 調べ終わると、そのまま手でさわれる。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
const TEST_SAVE_PATH: String = "user://test_stage_maker_help_save.cfg"
const CHECK_NAMES: Array[String] = ["消す", "ボタンで消す", "一覧を開く", "開いている間", "下のボタン"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]
## 一覧に書いてあるはずのキー。
const KEYS: Array[String] = ["1・2・3", "X", "4〜7", "E", "Tab", "Enter", "Ctrl+Z", "Ctrl+Y", "Ctrl+S", "Ctrl+O",
		"Esc", "F1"]
## 確認に使うマス（新しいステージでは床）。
const WALL_CELL: Vector2i = Vector2i(10, 6)
const ROW_CELLS: Array[Vector2i] = [Vector2i(12, 4), Vector2i(13, 4), Vector2i(14, 4)]
const INPUT_FRAMES: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)

var _maker: StageMaker = null
var _panel: ColorRect = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []
var _back_count: int = 0


func _ready() -> void:
	# この確認用シーンがマウスを受け取ってしまうと、ステージにクリックが届かないので、受け取らない。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.save_path = TEST_SAVE_PATH
	add_child(_maker)
	_maker.back_selected.connect(func() -> void: _back_count += 1)
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	await _wait()
	_set_check(0, await _check_key_eraser())
	_set_check(1, await _check_button_eraser())
	_set_check(2, await _check_help_open())
	_set_check(3, await _check_help_blocks())
	_set_check(4, await _check_help_button())
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	print("消すと操作一覧の確認: " + " / ".join(parts))


func _check_key_eraser() -> bool:
	_maker.select_part(StageEdit.Part.WALL)
	await _click_cell(WALL_CELL)
	var placed: bool = _maker.data.wall_cells.has(WALL_CELL)
	await _press_key(KEY_X)
	var selected: bool = _maker.eraser_selected and (_find("EraserButton") as Button).button_pressed
	var guide: bool = (_find("HintLabel") as Label).text == StageMaker.ERASER_GUIDE
	await _click_cell(WALL_CELL)
	var erased: bool = not _maker.data.wall_cells.has(WALL_CELL)
	_maker.undo()
	var back: bool = _maker.data.wall_cells.has(WALL_CELL)
	_notes[0] = "壁を置く %s、X → 選ばれる %s・説明 %s、左クリック → 消える %s、戻す → 壁 %s" % [
			_yes(placed), _yes(selected), _yes(guide), _yes(erased), _yes(back)]
	return placed and selected and guide and erased and back


func _check_button_eraser() -> bool:
	_maker.select_part(StageEdit.Part.WALL)
	for cell: Vector2i in ROW_CELLS:
		StageEdit.place(_maker.data, StageEdit.Part.WALL, cell)
	_maker._refresh()
	await _click_control(_find("EraserButton"))
	var selected: bool = _maker.eraser_selected
	await _drag(ROW_CELLS[0], ROW_CELLS[-1])
	var left: int = 0
	for cell: Vector2i in ROW_CELLS:
		if _maker.data.wall_cells.has(cell):
			left += 1
	await _press_key(KEY_1)
	var wall_again: bool = not _maker.eraser_selected and _maker.selected_part == StageEdit.Part.WALL
	await _click_cell(ROW_CELLS[0])
	var placed: bool = _maker.data.wall_cells.has(ROW_CELLS[0])
	_notes[1] = "ボタン → 選ばれる %s、ドラッグ → 残りの壁 %d マス、1 → 木の壁 %s・置ける %s" % [
			_yes(selected), left, _yes(wall_again), _yes(placed)]
	return selected and left == 0 and wall_again and placed


func _check_help_open() -> bool:
	var help: StageMakerHelp = _maker.find_child("Help", true, false) as StageMakerHelp
	await _press_key(KEY_F1)
	var opened: bool = help.visible
	var texts: PackedStringArray = PackedStringArray()
	for label: Node in help.find_children("*", "Label", true, false):
		texts.append((label as Label).text)
	var missing: PackedStringArray = PackedStringArray()
	for key: String in KEYS:
		if not texts.has(key):
			missing.append(key)
	var fits: bool = get_viewport_rect().encloses((help.find_child("HelpPanel", true, false) as Control).get_global_rect())
	_notes[2] = "F1 → 開く %s、書いていないキー「%s」、画面に収まる %s" % [
			_yes(opened), "・".join(missing), _yes(fits)]
	return opened and missing.is_empty() and fits


func _check_help_blocks() -> bool:
	var help: StageMakerHelp = _maker.find_child("Help", true, false) as StageMakerHelp
	var walls: int = _maker.data.wall_cells.size()
	await _click_cell(WALL_CELL)
	var closed_by_click: bool = not help.visible
	var not_placed: bool = _maker.data.wall_cells.size() == walls
	await _press_key(KEY_F1)
	await _press_key(KEY_ESCAPE)
	var closed_by_escape: bool = not help.visible
	_notes[3] = "クリック → 閉じる %s・置かれない %s、Esc → 閉じる %s・もどる %d 回" % [
			_yes(closed_by_click), _yes(not_placed), _yes(closed_by_escape), _back_count]
	return closed_by_click and not_placed and closed_by_escape and _back_count == 0


func _check_help_button() -> bool:
	var help: StageMakerHelp = _maker.find_child("Help", true, false) as StageMakerHelp
	var button: Control = _find("HelpButton")
	var inside: bool = _find("BottomBar").get_global_rect().encloses(button.get_global_rect())
	await _click_control(button)
	var opened: bool = help.visible
	await _press_key(KEY_F1)
	var closed: bool = not help.visible
	_notes[4] = "下の段に収まる %s、押す → 開く %s、F1 → 閉じる %s" % [_yes(inside), _yes(opened), _yes(closed)]
	return inside and opened and closed


func _drag(from: Vector2i, to: Vector2i) -> void:
	var start: Vector2 = _maker.cell_to_screen(from)
	var end: Vector2 = _maker.cell_to_screen(to)
	await _move_to(start)
	await _send_button(start, true)
	await _move_to(end, MOUSE_BUTTON_MASK_LEFT)
	await _send_button(end, false)


func _press_key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = key
		event.keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		await _wait()


func _find(node_name: String) -> Control:
	return _maker.find_child(node_name, true, false) as Control


func _move_to(screen_position: Vector2, mask: int = 0) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = _to_window(screen_position)
	motion.global_position = motion.position
	motion.button_mask = mask as MouseButtonMask
	Input.parse_input_event(motion)
	await _wait()


func _click_cell(cell: Vector2i) -> void:
	await _click_at(_maker.cell_to_screen(cell))


func _click_control(control: Control) -> void:
	await _click_at(control.get_global_rect().get_center())


func _click_at(screen_position: Vector2) -> void:
	await _move_to(screen_position)
	await _send_button(screen_position, true)
	await _send_button(screen_position, false)


func _send_button(screen_position: Vector2, pressed: bool) -> void:
	var button: InputEventMouseButton = InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = pressed
	button.button_mask = (MOUSE_BUTTON_MASK_LEFT if pressed else 0) as MouseButtonMask
	button.position = _to_window(screen_position)
	button.global_position = button.position
	Input.parse_input_event(button)
	await _wait()


## 画面（832×576）の上の位置を、ウィンドウの上の位置に直す（ウィンドウは画面を拡大して出しているため）。
func _to_window(screen_position: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * screen_position


func _wait() -> void:
	for frame: int in INPUT_FRAMES:
		await get_tree().process_frame


static func _yes(value: bool) -> String:
	return "はい" if value else "いいえ"


func _set_check(index: int, ok: bool) -> void:
	_checks[index] = Check.OK if ok else Check.NG
	_update_label()


func _make_panel() -> void:
	_panel = ColorRect.new()
	_panel.color = PANEL_COLOR
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.position = Vector2(110.0, 44.0)
	add_child(_panel)
	_label = Label.new()
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override(&"font_size", FONT_SIZE)
	_panel.add_child(_label)


func _update_label() -> void:
	var lines: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		lines.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	_label.text = "\n".join(lines)
	_label.reset_size()
	_panel.size = _label.get_minimum_size() + Vector2(TEXT_MARGIN * 2.0, 4.0)
