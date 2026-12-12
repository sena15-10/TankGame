extends Control
## ステージメイクの「元に戻す（Ctrl+Z）」「やり直す（Ctrl+Y・Ctrl+Shift+Z）」の確認用。
## マウスとキーの操作をプログラムから送って、次のことを自動で調べて OK / NG を出す:
## ・ドラッグ1回分: 5マスのドラッグで置いた壁は、Ctrl+Z 1回でまとめて消え、Ctrl+Y 1回でまとめて戻る
## ・いろいろな部品: 敵を置く・1P を動かす・赤い壁を消す を、Ctrl+Z 3回で順に戻せる。Ctrl+Shift+Z でもやり直せる
## ・変わらない操作: 何も変わらないクリック（外周を消そうとする・同じ壁の上に壁）は、記録しない
## ・やり直しが消える: 元に戻したあとに新しく置くと、やり直せなくなる（知らせが出る）
## ・戻せないとき: これより前がないときの Ctrl+Z で、知らせが出て、ステージは変わらない
## ・開き直す: ほかのステージを開くと、前のステージへは戻れない
## 調べ終わると、そのまま手でさわれる（Ctrl+Z・Ctrl+Y をためせる）。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
const TEST_SAVE_PATH: String = "user://test_stage_maker_undo_save.cfg"
## ドラッグする行と列（間は 5 マス）。どれも新しいステージでは床。
const DRAG_ROW: int = 6
const DRAG_FROM_COL: int = 5
const DRAG_TO_COL: int = 9
const ENEMY_CELL: Vector2i = Vector2i(15, 4)
const START_CELL: Vector2i = Vector2i(4, 12)
const BREAKABLE_CELL: Vector2i = Vector2i(12, 10)
const BORDER_CELL: Vector2i = Vector2i(0, 5)
const INPUT_FRAMES: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = [
	"ドラッグ1回分", "いろいろな部品", "変わらない操作", "やり直しが消える", "戻せないとき", "開き直す",
]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _maker: StageMaker = null
var _hint: StageMakerHint = null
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
	_hint = _maker.get_node("%HintLabel") as StageMakerHint
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	await _wait()
	_set_check(0, await _check_drag())
	_set_check(1, await _check_parts())
	_set_check(2, await _check_no_change())
	_set_check(3, await _check_redo_cleared())
	_set_check(4, await _check_nothing())
	_set_check(5, await _check_open())
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	print("元に戻すの確認: " + " / ".join(parts))


func _check_drag() -> bool:
	_maker.select_part(StageEdit.Part.WALL)
	await _drag(Vector2i(DRAG_FROM_COL, DRAG_ROW), Vector2i(DRAG_TO_COL, DRAG_ROW))
	var placed: int = _count_row()
	await _ctrl_key(KEY_Z)
	var after_undo: int = _count_row()
	var undo_note: String = _hint.note
	await _ctrl_key(KEY_Y)
	var after_redo: int = _count_row()
	_notes[0] = "置く %d マス → Ctrl+Z %d マス（「%s」）→ Ctrl+Y %d マス" % [placed, after_undo, undo_note, after_redo]
	var cells: int = DRAG_TO_COL - DRAG_FROM_COL + 1
	return placed == cells and after_undo == 0 and after_redo == cells


func _check_parts() -> bool:
	_maker.select_part(StageEdit.Part.BREAKABLE)
	await _click(BREAKABLE_CELL, MOUSE_BUTTON_LEFT)
	var before: String = _describe()
	_maker.select_enemy("gray")
	await _click(ENEMY_CELL, MOUSE_BUTTON_LEFT)
	_maker.select_part(StageEdit.Part.START_1)
	await _click(START_CELL, MOUSE_BUTTON_LEFT)
	await _click(BREAKABLE_CELL, MOUSE_BUTTON_RIGHT)
	var changed: String = _describe()
	for step: int in 3:
		await _ctrl_key(KEY_Z)
	var back: String = _describe()
	await _ctrl_key(KEY_Z, true)
	var one_redo: bool = _maker.data.enemy_cells.has(ENEMY_CELL) and _maker.data.player_cell != START_CELL
	_notes[1] = "変える前 %s → 変えたあと %s → Ctrl+Z 3回 %s、Ctrl+Shift+Z で敵だけ戻る %s" % [
			before, changed, back, _yes(one_redo)]
	return back == before and changed != before and one_redo


func _check_no_change() -> bool:
	# いまの状態を「戻る先」にしないよう、まず確かな操作を1つ記録してから、変わらない操作をする。
	_maker.select_part(StageEdit.Part.HOLE)
	await _click(Vector2i(20, 12), MOUSE_BUTTON_LEFT)
	await _click(BORDER_CELL, MOUSE_BUTTON_RIGHT)
	await _click(Vector2i(20, 12), MOUSE_BUTTON_LEFT)
	# 変わらない操作が記録されていなければ、Ctrl+Z 1回で穴が消える。
	await _ctrl_key(KEY_Z)
	var hole_gone: bool = not _maker.data.hole_cells.has(Vector2i(20, 12))
	_notes[2] = "外周を消す・同じ穴の上に穴 → Ctrl+Z 1回で穴が消える %s" % _yes(hole_gone)
	return hole_gone


func _check_redo_cleared() -> bool:
	_maker.select_part(StageEdit.Part.WALL)
	await _click(Vector2i(18, 3), MOUSE_BUTTON_LEFT)
	await _ctrl_key(KEY_Z)
	await _click(Vector2i(19, 3), MOUSE_BUTTON_LEFT)
	await _ctrl_key(KEY_Y)
	var problem: String = _hint.problem
	var ok: bool = (not _maker.data.wall_cells.has(Vector2i(18, 3)) and _maker.data.wall_cells.has(Vector2i(19, 3))
			and not problem.is_empty())
	_notes[3] = "元に戻して別の所に置く → Ctrl+Y「%s」、戻した壁は無いまま %s" % [
			problem, _yes(not _maker.data.wall_cells.has(Vector2i(18, 3)))]
	return ok


func _check_nothing() -> bool:
	# 全部戻しきる（記録は 100 回までなので、それより多くは押さない）。
	for step: int in StageEditHistory.MAX_STEPS:
		_maker.undo()
	var before: String = _describe()
	await _ctrl_key(KEY_Z)
	var problem: String = _hint.problem
	_notes[4] = "全部戻したあとの Ctrl+Z →「%s」、ステージはそのまま %s" % [problem, _yes(_describe() == before)]
	return not problem.is_empty() and _describe() == before


func _check_open() -> bool:
	_maker.select_part(StageEdit.Part.WALL)
	await _click(Vector2i(10, 14), MOUSE_BUTTON_LEFT)
	_maker._on_loaded(StageEdit.make_new(), "ためし")
	await _ctrl_key(KEY_Z)
	var still_new: bool = not _maker.data.wall_cells.has(Vector2i(10, 14))
	var problem: String = _hint.problem
	_notes[5] = "壁を置いてから開き直す → Ctrl+Z「%s」・開いたステージのまま %s" % [problem, _yes(still_new)]
	return still_new and not problem.is_empty()


## 部品と敵の数・1P の場所を1行にする（前とあとを比べるため）。
func _describe() -> String:
	var data: StageData = _maker.data
	return "壁%d 赤%d 穴%d 敵%d 1P%s" % [data.wall_cells.size(), data.breakable_cells.size(),
			data.hole_cells.size(), data.enemy_cells.size(), str(data.player_cell)]


func _count_row() -> int:
	var count: int = 0
	for col: int in range(DRAG_FROM_COL, DRAG_TO_COL + 1):
		if _maker.data.wall_cells.has(Vector2i(col, DRAG_ROW)):
			count += 1
	return count


static func _yes(value: bool) -> String:
	return "はい" if value else "いいえ"


func _click(cell: Vector2i, button: MouseButton) -> void:
	await _send_button(_maker.cell_to_screen(cell), button, true)
	await _send_button(_maker.cell_to_screen(cell), button, false)


func _drag(from: Vector2i, to: Vector2i) -> void:
	await _send_button(_maker.cell_to_screen(from), MOUSE_BUTTON_LEFT, true)
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = _to_window(_maker.cell_to_screen(to))
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(event)
	await _wait()
	await _send_button(_maker.cell_to_screen(to), MOUSE_BUTTON_LEFT, false)


func _send_button(screen_position: Vector2, button: MouseButton, pressed: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = _to_window(screen_position)
	event.global_position = event.position
	event.button_index = button
	event.pressed = pressed
	var mask: int = MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT
	event.button_mask = (mask if pressed else 0) as MouseButtonMask
	Input.parse_input_event(event)
	await _wait()


func _ctrl_key(key: Key, shift: bool = false) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = key
		event.ctrl_pressed = true
		event.shift_pressed = shift
		event.pressed = pressed
		Input.parse_input_event(event)
		await _wait()


func _to_window(screen_position: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * screen_position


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
