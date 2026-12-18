extends Control
## ステージメイクの「敵」のボタンで開く小さい一覧が、ほかの物と重ならないことの確認用。
## キーとボタンの操作をプログラムから送って、次のことを自動で調べて OK / NG を出す:
## ・説明の文: 一覧を開いている間は、「敵」のボタンの説明（ツールチップ）が出ない（一覧の色の上に重なるため）。
##   閉じていれば、いつもの説明が出る
## ・操作一覧: 一覧を開いたまま F1 か「？ 操作一覧」を押す → 一覧が閉じて、操作一覧だけが出る
## ・タブ: 床のタブを出しているときに E → 部品のタブにもどって、一覧が見える。
##   一覧を開いたまま床のタブに切りかえる → 一覧が閉じる
## 調べ終わると、そのまま手でさわれる。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
## 本物のセーブを使わないよう、確認用のファイルを使う。
const TEST_SAVE_PATH: String = "user://test_stage_maker_menu_overlap_save.cfg"
## 部品のタブと床のタブの番号（左の欄のタブの並び順）。
const PARTS_PAGE: int = 0
const FLOOR_PAGE: int = 1
const INPUT_FRAMES: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = ["説明の文", "操作一覧", "タブ"]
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


static func _yes(value: bool) -> String:
	return "はい" if value else "いいえ"


func _key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = key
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
	_label.reset_size()
	_panel.size = _label.get_minimum_size() + Vector2(TEXT_MARGIN * 2.0, 4.0)
