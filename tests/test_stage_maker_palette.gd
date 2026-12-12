extends Control
## ステージメイクの、Tab で開く敵の色の大きな一覧の確認用。マウスとキーの操作をプログラムから送って、
## 次のことを自動で調べて OK / NG を出す:
## ・開く: Tab で開く。12 色のボタンがあり、ステージの上（画面の真ん中）に出る。いま選んでいる色が選ばれた見た目。
##   下の説明の行にも Tab が書いてある（知らないと使えないため）
## ・選ぶ: 「茶」をクリック → 茶が選ばれて閉じる。そのあと床をクリック → 茶の敵が置かれる
## ・使えない色: まだ使えない「青」をクリック → 選ばれず、開いたまま。下の行に使えるようになる面が出る
## ・閉じる: もう一度 Tab・Esc（タイトルへはもどらない）・一覧の外のクリック（部品は置かれない）で閉じる
## ・数字キー: 開いたまま数字キー 3 → 閉じて、穴が選ばれる
## 調べ終わると、そのまま手でさわれる（Tab で開く）。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
## 本物のセーブを使わないよう、確認用のファイル（何も書いていない＝灰と茶だけ使える）を使う。
const TEST_SAVE_PATH: String = "user://test_stage_maker_palette_save.cfg"
const PLACE_CELL: Vector2i = Vector2i(10, 12)
## 一覧の外をクリックする場所（ステージの左上の床。一覧は画面の真ん中に出るので、ここは外）。
const OUTSIDE_CELL: Vector2i = Vector2i(2, 1)
const INPUT_FRAMES: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = ["開く", "選ぶ", "使えない色", "閉じる", "数字キー"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _maker: StageMaker = null
var _palette: StageMakerPalette = null
var _panel: ColorRect = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []
var _back_count: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.save_path = TEST_SAVE_PATH
	_maker.back_selected.connect(func() -> void: _back_count += 1)
	add_child(_maker)
	_palette = _maker.get_node("Palette") as StageMakerPalette
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	await _wait()
	_set_check(0, await _check_open())
	_set_check(1, await _check_select())
	_set_check(2, await _check_locked())
	_set_check(3, await _check_close())
	_set_check(4, await _check_number())
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	print("色の大きな一覧の確認: " + " / ".join(parts))


func _check_open() -> bool:
	_maker.select_part(StageEdit.Part.WALL)
	await _key(KEY_TAB)
	var opened: bool = _palette.is_open()
	var count: int = 0
	var gray_pressed: bool = false
	for type: String in Constants.ENEMY_LABELS:
		var button: Button = _item(type)
		if button != null and button.is_visible_in_tree():
			count += 1
			if type == "gray":
				gray_pressed = button.button_pressed
	var hint: Label = _maker.get_node("%HintLabel") as Label
	var hint_has_tab: bool = hint.text.contains("Tab")
	var center: Vector2 = get_viewport_rect().size * 0.5
	var centered: bool = _item("gray").get_global_rect().position.y < center.y and \
			_item("graybrown").get_global_rect().end.y > center.y
	_notes[0] = "Tab → 開く %s、色 %d 個、真ん中 %s、最後に選んだ「灰」が選ばれた見た目 %s、説明の行に Tab %s" % [
			_yes(opened), count, _yes(centered), _yes(gray_pressed), _yes(hint_has_tab)]
	return opened and count == Constants.ENEMY_LABELS.size() and centered and gray_pressed and hint_has_tab


func _check_select() -> bool:
	await _click_at(_item("brown").get_global_rect().get_center())
	var selected: String = _maker.selected_enemy
	var closed: bool = not _palette.is_open()
	await _click_at(_maker.cell_to_screen(PLACE_CELL))
	var index: int = _maker.data.enemy_cells.find(PLACE_CELL)
	var placed: String = _maker.data.enemy_types[index] if index >= 0 else "なし"
	_notes[1] = "「茶」→ 選ばれた色 %s・閉じる %s、床をクリック → %s" % [selected, _yes(closed), placed]
	return selected == "brown" and closed and placed == "brown"


func _check_locked() -> bool:
	await _key(KEY_TAB)
	await _click_at(_item("blue").get_global_rect().get_center())
	var hint: StageMakerHint = _maker.get_node("%HintLabel") as StageMakerHint
	var still_open: bool = _palette.is_open()
	var selected: String = _maker.selected_enemy
	_notes[2] = "「青」→ 選ばれた色 %s・開いたまま %s・知らせ「%s」" % [selected, _yes(still_open), hint.problem]
	return selected == "brown" and still_open and not hint.problem.is_empty()


func _check_close() -> bool:
	# いまは開いている。Tab で閉じる。
	await _key(KEY_TAB)
	var by_tab: bool = not _palette.is_open()
	await _key(KEY_TAB)
	await _key(KEY_ESCAPE)
	var by_escape: bool = not _palette.is_open() and _back_count == 0
	await _key(KEY_TAB)
	var enemies_before: int = _maker.data.enemy_cells.size()
	await _click_at(_maker.cell_to_screen(OUTSIDE_CELL))
	var by_click: bool = not _palette.is_open() and _maker.data.enemy_cells.size() == enemies_before
	_notes[3] = "Tab %s、Esc %s（もどる %d 回）、外のクリック %s（敵 %d → %d 台）" % [
			_yes(by_tab), _yes(by_escape), _back_count, _yes(by_click), enemies_before,
			_maker.data.enemy_cells.size()]
	return by_tab and by_escape and by_click


func _check_number() -> bool:
	await _key(KEY_TAB)
	await _key(KEY_3)
	var closed: bool = not _palette.is_open()
	var hole: bool = _maker.selected_part == StageEdit.Part.HOLE and _maker.selected_enemy == StageEdit.NO_ENEMY
	_notes[4] = "数字キー 3 → 閉じる %s・穴が選ばれる %s" % [_yes(closed), _yes(hole)]
	return closed and hole


func _item(type: String) -> Button:
	return _palette.find_child("PaletteButton_%s" % type, true, false) as Button


static func _yes(value: bool) -> String:
	return "はい" if value else "いいえ"


func _click_at(screen_position: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = _to_window(screen_position)
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = (MOUSE_BUTTON_MASK_LEFT if pressed else 0) as MouseButtonMask
		Input.parse_input_event(event)
		await _wait()


func _key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = key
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
