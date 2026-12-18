extends Control
## ステージメイクの「敵」のボタンで開く小さい一覧が、ほかの物と重ならないことの確認用。
## キーとボタンの操作をプログラムから送って、次のことを自動で調べて OK / NG を出す:
## ・説明の文: 一覧を開いている間は、「敵」のボタンの説明（ツールチップ）が出ない（一覧の色の上に重なるため）。
##   閉じていれば、いつもの説明が出る
## ・操作一覧: 一覧を開いたまま F1 か「？ 操作一覧」を押す → 一覧が閉じて、操作一覧だけが出る
## ・タブ: 床のタブを出しているときに E → 部品のタブにもどって、一覧が見える。
##   一覧を開いたまま床のタブに切りかえる → 一覧が閉じる
## ・ドラッグ: 木の壁を置きながら E → ドラッグが終わる（それまでの壁は残り、閉じたあと動かしても置かれない）。
##   「消す」で四角く消している途中に E → 何も消さずに取りやめ、赤い四角も消える
## 調べ終わると、そのまま手でさわれる。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
## 本物のセーブを使わないよう、確認用のファイルを使う。
const TEST_SAVE_PATH: String = "user://test_stage_maker_menu_overlap_save.cfg"
## 部品のタブと床のタブの番号（左の欄のタブの並び順）。
const PARTS_PAGE: int = 0
## ドラッグで壁を置くマス（押す・動かす・一覧を閉じたあと動かす先）と、四角く消す範囲のはじめと終わり。
const DRAG_FROM: Vector2i = Vector2i(5, 5)
const DRAG_TO: Vector2i = Vector2i(8, 5)
const DRAG_AFTER: Vector2i = Vector2i(8, 9)
const RECT_FROM: Vector2i = Vector2i(5, 5)
const RECT_TO: Vector2i = Vector2i(6, 5)
const FLOOR_PAGE: int = 1
const INPUT_FRAMES: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = ["説明の文", "操作一覧", "タブ", "ドラッグ"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _maker: StageMaker = null
var _menu: StageMakerEnemyMenu = null
var _side: StageMakerSidePanel = null
var _help: Control = null
var _panel: ColorRect = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.save_path = TEST_SAVE_PATH
	add_child(_maker)
	_menu = _maker.get_node("%EnemyMenu") as StageMakerEnemyMenu
	_side = _maker.get_node("%Side") as StageMakerSidePanel
	_help = _maker.get_node("Help") as Control
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	await _wait()
	_set_check(0, await _check_tooltip())
	_set_check(1, await _check_help())
	_set_check(2, await _check_tabs())
	_set_check(3, await _check_drag())
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	print("敵の小さい一覧の重なりの確認: " + " / ".join(parts))


func _check_tooltip() -> bool:
	var closed_text: String = _menu.get_tooltip(Vector2.ZERO)
	await _key(KEY_E)
	var opened: bool = _menu.is_open()
	var open_text: String = _menu.get_tooltip(Vector2.ZERO)
	await _key(KEY_ESCAPE)
	_notes[0] = "閉じているとき「%s」、開いているとき「%s」（開いた %s）" % [closed_text, open_text, _yes(opened)]
	return opened and open_text.is_empty() and not closed_text.is_empty()


func _check_help() -> bool:
	await _key(KEY_E)
	var opened: bool = _menu.is_open()
	await _key(KEY_F1)
	var by_key: bool = not _menu.is_open() and _help.visible
	await _key(KEY_F1)
	await _key(KEY_E)
	(_maker.get_node("%HelpButton") as Button).pressed.emit()
	await _wait()
	var by_button: bool = not _menu.is_open() and _help.visible
	await _key(KEY_ESCAPE)
	var help_closed: bool = not _help.visible
	_notes[1] = "開いた %s、F1 → 一覧が閉じて操作一覧が出る %s、ボタン → %s、Esc で操作一覧を閉じる %s" % [
			_yes(opened), _yes(by_key), _yes(by_button), _yes(help_closed)]
	return opened and by_key and by_button and help_closed


func _check_tabs() -> bool:
	_side.show_page(FLOOR_PAGE)
	await _wait()
	await _key(KEY_E)
	var back_to_parts: bool = _side.current_page() == PARTS_PAGE
	var seen: bool = _menu.is_open() and _menu.is_visible_in_tree()
	_side.show_page(FLOOR_PAGE)
	await _wait()
	var closed: bool = not _menu.is_open()
	_side.show_page(PARTS_PAGE)
	_notes[2] = "床のタブで E → 部品のタブにもどる %s・一覧が見える %s、開いたまま床のタブへ → 閉じる %s" % [
			_yes(back_to_parts), _yes(seen), _yes(closed)]
	return back_to_parts and seen and closed


func _check_drag() -> bool:
	_maker.select_part(StageEdit.Part.WALL)
	var walls_before: int = _maker.data.wall_cells.size()
	# E で一覧を開くと敵の色が選ばれるので、ドラッグが続いていると、閉じたあとに敵が置かれる。
	var enemies_before: int = _maker.data.enemy_cells.size()
	await _mouse_button(DRAG_FROM, true)
	await _mouse_move(DRAG_TO)
	await _key(KEY_E)
	var opened: bool = _menu.is_open()
	await _mouse_button(DRAG_TO, false)
	await _key(KEY_ESCAPE)
	var placed: int = _maker.data.wall_cells.size() - walls_before
	await _mouse_move(DRAG_AFTER)
	var after_move: int = _maker.data.wall_cells.size() - walls_before
	var enemies_added: int = _maker.data.enemy_cells.size() - enemies_before
	var overlay: StageMakerOverlay = _maker.get_node("View/Overlay") as StageMakerOverlay
	_maker.select_eraser()
	await _mouse_button(RECT_FROM, true)
	await _mouse_move(RECT_TO)
	var rect_shown: bool = overlay.erase_rect.has_area()
	await _key(KEY_E)
	await _mouse_button(RECT_TO, false)
	await _key(KEY_ESCAPE)
	await _mouse_move(DRAG_AFTER)
	var rect_gone: bool = not overlay.erase_rect.has_area()
	var kept: bool = _maker.data.wall_cells.size() - walls_before == placed
	_maker.select_part(StageEdit.Part.WALL)
	_notes[3] = "ドラッグ中に E → 開く %s・置いた壁 %d 個・閉じて動かしたあと %d 個・増えた敵 %d 台、四角消しの途中に E → 赤い四角 %s → 消える %s・壁が残る %s" % [
			_yes(opened), placed, after_move, enemies_added, _yes(rect_shown), _yes(rect_gone), _yes(kept)]
	return opened and placed == DRAG_TO.x - DRAG_FROM.x + 1 and after_move == placed and enemies_added == 0 \
			and rect_shown \
			and rect_gone and kept


static func _yes(value: bool) -> String:
	return "はい" if value else "いいえ"


func _key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		await _wait()


func _mouse_button(cell: Vector2i, pressed: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = _to_window(_maker.cell_to_screen(cell))
	event.global_position = event.position
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	event.button_mask = (MOUSE_BUTTON_MASK_LEFT if pressed else 0) as MouseButtonMask
	Input.parse_input_event(event)
	await _wait()


## マウスを cell まで動かす（左ボタンを押したまま、の印を付ける）。
func _mouse_move(cell: Vector2i) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = _to_window(_maker.cell_to_screen(cell))
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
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
