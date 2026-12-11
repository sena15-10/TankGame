extends Control
## ステージメイクの「保存」と「読み込む」（メニューのボタン）の確認用。
## 編集画面を出し、キーとメニューの操作をプログラムから送って、次のことを自動で調べて OK / NG を出す:
## ・保存できない: 敵がいないときの Ctrl+S は、名前を聞かずに理由を出し、ファイルも作らない
## ・名前をつける: はじめての保存は名前を聞く。保存すると my_stage_01.txt ができ、「保存しました」と出る。
##   保存したあとは、変えていないので Esc ですぐにもどる
## ・上書き: 2回目の保存（メニューから）は名前を聞かず、同じファイルに上書きする（ファイルは増えない）
## ・確かめる: 保存していない変更があるときは、Esc でも Ctrl+O でも確かめの窓が出る。「つづける」で一覧は出ない
## ・読み込む: 保存していない変更があっても、確かめの窓で「読み込む」を選ぶと一覧が出る。
##   一覧に、保存したステージが名前と日時で出る。読めないファイルは灰色で選べず、理由が出る。
##   選んで「開く」と、保存したときと同じステージになり、「読み込みました」と出る
## ・上限より多い: 敵 12 台のステージも開ける（台数は 12/8 と出る）。9 台目からは足せないが、消すのはできる
## ・空のとき: 保存したステージが1つもないときの Ctrl+O は、一覧を出さずに理由を出す
## 本物の保存場所はよごさないよう、確認用のフォルダ（TEST_FOLDER）を使い、終わったら消す。
## 調べ終わると、新しいステージの編集画面を手でさわれる（保存も確認用のフォルダに入る。タイトルへは移らない）。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
const TEST_FOLDER: String = "user://test_stage_maker_save"
const STAGE_NAME: String = "ためし面"
## 確認に使うマス（新しいステージでは床）。
const ENEMY_CELL: Vector2i = Vector2i(20, 8)
const WALL_CELL: Vector2i = Vector2i(12, 6)
const HOLE_CELL: Vector2i = Vector2i(13, 6)
const FULL_ENEMY_ROW: int = 12
const FULL_FIRST_COL: int = 2
const FULL_COL_STEP: int = 2
const EXTRA_CELL: Vector2i = Vector2i(5, 15)
## 入力を送ってから、画面が受け取るまでに待つフレーム数。
const INPUT_FRAMES: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = [
	"保存できない", "名前をつける", "上書き", "確かめる", "読み込む", "上限より多い", "空のとき",
]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _maker: StageMaker = null
var _menu: StageMakerFileMenu = null
var _hint: StageMakerHint = null
var _panel: ColorRect = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []
var _back_count: int = 0


func _ready() -> void:
	# この確認の画面がクリックを受け取ってしまわないよう、マウスは下の編集画面へ通す。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	_clear_folder()
	_set_check(0, await _check_cannot_save())
	_set_check(1, await _check_first_save())
	_set_check(2, await _check_overwrite())
	_set_check(3, await _check_ask())
	_set_check(4, await _check_load())
	_set_check(5, await _check_over_limit())
	_set_check(6, await _check_empty())
	_clear_folder()
	var parts: PackedStringArray = PackedStringArray()
	var failed: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
		if _checks[index] != Check.OK:
			failed.append(CHECK_NAMES[index])
	print("保存と読み込みの確認: " + " / ".join(parts))
	# 調べ終わったら、新しいステージを手でさわれるようにする。結果は1行にまとめて、ステージを隠さない。
	await _new_maker()
	_label.text = ("保存と読み込みの確認: %d 項目すべて OK" % CHECK_NAMES.size() if failed.is_empty()
			else "保存と読み込みの確認: NG（%s）" % "・".join(failed))
	_fit_panel()


func _check_cannot_save() -> bool:
	await _new_maker()
	await _press_key(KEY_S, true)
	var name_dialog: Window = _find_window("NameDialog")
	_notes[0] = "敵 0 台で Ctrl+S → 「%s」、名前の窓 %s、ファイル %d 個" % [_hint.problem,
			"出た" if name_dialog.visible else "出ない", _file_count()]
	return _hint.problem == StageEditProblem.SAVE_NO_ENEMY and not name_dialog.visible and _file_count() == 0


func _check_first_save() -> bool:
	await _new_maker()
	await _place_enemy("blue", ENEMY_CELL)
	await _press_key(KEY_S, true)
	var name_dialog: ConfirmationDialog = _find_window("NameDialog") as ConfirmationDialog
	var name_edit: LineEdit = name_dialog.find_child("NameEdit", true, false) as LineEdit
	var asked: bool = name_dialog.visible and name_edit.text == StageMakerFileMenu.DEFAULT_NAME
	name_edit.text = STAGE_NAME
	name_dialog.get_ok_button().pressed.emit()
	await _wait()
	var file_name: String = _menu.current_path.get_file()
	var noted: bool = _hint.note == "保存しました: %s" % STAGE_NAME
	_back_count = 0
	await _press_key(KEY_ESCAPE)
	var back_dialog: Window = _maker.find_child("BackDialog", true, false) as Window
	_notes[1] = "名前の窓 %s（はじめの名前「%s」）、保存先 %s、知らせ「%s」、保存後の Esc → もどる %d 回（確かめの窓は%s）" % [
			"出た" if name_dialog.visible or asked else "出ない", name_edit.text if not asked else StageMakerFileMenu.DEFAULT_NAME,
			file_name, _hint.note, _back_count, "出た" if back_dialog.visible else "出ない"]
	return (asked and not name_dialog.visible and file_name == "my_stage_01.txt" and _file_count() == 1
			and noted and _back_count == 1 and not back_dialog.visible)


func _check_overwrite() -> bool:
	# 前の確認の続き（同じ編集画面。Esc で back_selected は出たが、title_scene_path が空なので画面は残っている）。
	_maker.select_part(StageEdit.Part.WALL)
	StageEdit.place(_maker.data, StageEdit.Part.WALL, WALL_CELL)
	_menu.get_popup().id_pressed.emit(StageMakerFileMenu.Item.SAVE)
	await _wait()
	var name_dialog: Window = _find_window("NameDialog")
	var parsed: CustomStageFile.Parsed = CustomStageStore.new(TEST_FOLDER).read(_menu.current_path)
	var has_wall: bool = parsed.data != null and parsed.data.wall_cells.has(WALL_CELL)
	_notes[2] = "名前の窓 %s、ファイル %d 個、ファイルに足した壁 %s、知らせ「%s」" % [
			"出た" if name_dialog.visible else "出ない", _file_count(), "あり" if has_wall else "なし", _hint.note]
	return not name_dialog.visible and _file_count() == 1 and has_wall and _hint.note.begins_with("保存しました")


func _check_ask() -> bool:
	await _new_maker()
	await _place_enemy("red", ENEMY_CELL)
	var back_dialog: ConfirmationDialog = _maker.find_child("BackDialog", true, false) as ConfirmationDialog
	var discard_dialog: ConfirmationDialog = _find_window("DiscardDialog") as ConfirmationDialog
	var load_dialog: Window = _find_window("LoadDialog")
	_back_count = 0
	await _press_key(KEY_ESCAPE)
	var back_asked: bool = back_dialog.visible and _back_count == 0
	back_dialog.get_cancel_button().pressed.emit()
	await _wait()
	await _press_key(KEY_O, true)
	var load_asked: bool = discard_dialog.visible and not load_dialog.visible
	var cancel_focused: bool = discard_dialog.get_cancel_button().has_focus()
	discard_dialog.get_cancel_button().pressed.emit()
	await _wait()
	var kept: bool = not load_dialog.visible and _maker.data.enemy_cells.has(ENEMY_CELL)
	_notes[3] = "Esc → 確かめの窓 %s、Ctrl+O → 確かめの窓 %s（はじめは「つづける」%s）、「つづける」→ 一覧 %s・敵 %s" % [
			_shown(back_asked), _shown(load_asked), _yes(cancel_focused), _shown(load_dialog.visible),
			"残る" if kept else "消えた"]
	return back_asked and load_asked and cancel_focused and kept


func _check_load() -> bool:
	# 読めないファイルを1つ置いておく（一覧の 2 行目に出る）。
	var broken: FileAccess = FileAccess.open(TEST_FOLDER.path_join("my_stage_02.txt"), FileAccess.WRITE)
	broken.store_string("name=こわれた\n###\n")
	broken.close()
	await _new_maker()
	# 保存していない変更がある状態で Ctrl+O →「読み込む」で一覧へ進む（読み込んだあとは、変更なしに戻ること）。
	StageEdit.place(_maker.data, StageEdit.Part.HOLE, HOLE_CELL)
	_maker.select_part(StageEdit.Part.HOLE)
	await _click(HOLE_CELL + Vector2i.RIGHT, MOUSE_BUTTON_LEFT)
	await _press_key(KEY_O, true)
	(_find_window("DiscardDialog") as ConfirmationDialog).get_ok_button().pressed.emit()
	await _wait()
	var load_dialog: ConfirmationDialog = _find_window("LoadDialog") as ConfirmationDialog
	var list: ItemList = load_dialog.find_child("StageList", true, false) as ItemList
	var shown: bool = load_dialog.visible and list.item_count == 2
	var first_text: String = list.get_item_text(0) if list.item_count > 0 else ""
	var broken_text: String = list.get_item_text(1) if list.item_count > 1 else ""
	var broken_disabled: bool = list.item_count > 1 and list.is_item_disabled(1)
	# 読めない行は、選ぼうとしても選ばれない（選んでいるのは、はじめに選ばれていた読める行のまま）。
	list.select(1)
	var ignored: bool = list.get_selected_items() == PackedInt32Array([0]) and _maker.data.enemy_cells.is_empty()
	load_dialog.get_ok_button().pressed.emit()
	await _wait()
	var loaded: bool = (_maker.data.enemy_cells.size() == 1 and _maker.data.enemy_cells[0] == ENEMY_CELL
			and _maker.data.enemy_types[0] == "blue" and _maker.data.wall_cells.has(WALL_CELL)
			and _maker.data.hole_cells.is_empty())
	_back_count = 0
	await _press_key(KEY_ESCAPE)
	_notes[4] = "一覧 %d 行（「%s」「%s」）、読めない行は灰色 %s・選べない %s、開いたステージ %s、知らせ「%s」、Esc → もどる %d 回" % [
			list.item_count, first_text, broken_text, _yes(broken_disabled), _yes(ignored),
			"同じ" if loaded else "ちがう", _hint.note, _back_count]
	return (shown and first_text.begins_with(STAGE_NAME) and broken_text.contains("読めません") and broken_disabled
			and ignored and loaded and _hint.note == "読み込みました: %s" % STAGE_NAME and _back_count == 1)


func _check_over_limit() -> bool:
	var data: StageData = StageEdit.make_new()
	var types: Array = Constants.ENEMY_LABELS.keys()
	for index: int in types.size():
		var cell: Vector2i = Vector2i(FULL_FIRST_COL + index * FULL_COL_STEP, FULL_ENEMY_ROW)
		StageEdit.place_enemy(data, types[index], cell, StageEdit.MAX_ENEMIES_FULL)
	_clear_folder()
	CustomStageStore.new(TEST_FOLDER).write(TEST_FOLDER.path_join("my_stage_01.txt"), data, "12 台の面")
	await _new_maker()
	await _press_key(KEY_O, true)
	(_find_window("LoadDialog") as ConfirmationDialog).get_ok_button().pressed.emit()
	await _wait()
	var opened: int = _maker.data.enemy_cells.size()
	var count_text: String = (_maker.find_child("EnemyMenu", true, false) as Button).text
	_maker.select_enemy("gray")
	await _click(EXTRA_CELL, MOUSE_BUTTON_LEFT)
	var not_added: bool = _maker.data.enemy_cells.size() == opened and not _maker.data.enemy_cells.has(EXTRA_CELL)
	var limit_problem: String = _hint.problem
	await _click(data.enemy_cells[0], MOUSE_BUTTON_RIGHT)
	var erased: int = _maker.data.enemy_cells.size()
	_notes[5] = "開いた敵 %d 台（ボタン「%s」）、もう1台 → %s（「%s」）、1台消す → %d 台" % [
			opened, count_text, "足せない" if not_added else "足せた", limit_problem, erased]
	return (opened == StageEdit.MAX_ENEMIES_FULL and count_text.contains("12/8") and not_added
			and limit_problem == StageEditProblem.ENEMY_LIMIT % StageEdit.MAX_ENEMIES and erased == opened - 1)


func _check_empty() -> bool:
	_clear_folder()
	await _new_maker()
	await _press_key(KEY_O, true)
	var load_dialog: Window = _find_window("LoadDialog")
	_notes[6] = "Ctrl+O → 一覧 %s、「%s」" % [_shown(load_dialog.visible), _hint.problem]
	return not load_dialog.visible and _hint.problem == StageMakerFileMenu.NOTHING_SAVED


## 編集画面を新しく作り直す（保存は確認用のフォルダへ。「もどる」でも、タイトルへは移らない）。
func _new_maker() -> void:
	if _maker != null:
		remove_child(_maker)
		_maker.queue_free()
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.back_selected.connect(func() -> void: _back_count += 1)
	_menu = _maker.find_child("FileMenu", true, false) as StageMakerFileMenu
	_menu.folder = TEST_FOLDER
	add_child(_maker)
	# 進み具合に関係なく 12 色を置けるようにする（上限は、はじめの 8 台のまま。色の解放は test_stage_maker_unlock で調べる）。
	_maker.apply_unlocks(StageMakerUnlocks.new(StageMakerUnlocks.EVERY_STAGE, false))
	move_child(_maker, 0)
	_hint = _maker.find_child("HintLabel", true, false) as StageMakerHint
	await _wait()


func _place_enemy(type: String, cell: Vector2i) -> void:
	_maker.select_enemy(type)
	await _click(cell, MOUSE_BUTTON_LEFT)


func _find_window(window_name: String) -> Window:
	return _menu.find_child(window_name, true, false) as Window


func _file_count() -> int:
	return CustomStageStore.new(TEST_FOLDER).list().size()


func _clear_folder() -> void:
	if not DirAccess.dir_exists_absolute(TEST_FOLDER):
		return
	for file_name: String in DirAccess.get_files_at(TEST_FOLDER):
		DirAccess.remove_absolute(TEST_FOLDER.path_join(file_name))
	DirAccess.remove_absolute(TEST_FOLDER)


static func _yes(value: bool) -> String:
	return "はい" if value else "いいえ"


static func _shown(value: bool) -> String:
	return "出た" if value else "出ない"


func _click(cell: Vector2i, button: MouseButton) -> void:
	var point: Vector2 = _maker.cell_to_screen(cell)
	await _send_button(point, button, true)
	await _send_button(point, button, false)


func _send_button(point: Vector2, button: MouseButton, pressed: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	# 送る位置は、ウィンドウの上の位置に直す（画面の大きさが変わっていても、同じマスに届くように）。
	event.position = get_viewport().get_final_transform() * point
	event.global_position = event.position
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	await _wait()


func _press_key(key: Key, ctrl: bool = false) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = key
		event.ctrl_pressed = ctrl
		event.pressed = pressed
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
	_fit_panel()


func _fit_panel() -> void:
	_label.reset_size()
	_panel.size = _label.get_combined_minimum_size() + Vector2(TEXT_MARGIN * 2.0, 4.0)
