extends Control
## ステージメイクの、Tab で開く敵の色の大きな一覧の確認用。マウスとキーの操作をプログラムから送って、
## 次のことを自動で調べて OK / NG を出す:
## ・開く: Tab で開く。15 色のボタンがあり、画面いっぱい（下の説明の行はのぞく）に出る。いま選んでいる色が選ばれた見た目。
##   下の説明の行にも Tab が書いてある（知らないと使えないため）
## ・説明: 開いたときは選んでいる色、マウスを乗せた色の説明（名前・性能）が下の欄に出る。
##   まだ使えない色では性能を出さない。速さの目もりは、自機と同じ速さで3つ、動かない色で0
## ・選ぶ: 「茶」をクリック → 茶が選ばれて閉じる。そのあと床をクリック → 茶の敵が置かれる
## ・使えない色: まだ使えない「青」をクリック → 選ばれず、開いたまま。下の行に使えるようになる面が出る
## ・閉じる: もう一度 Tab・Esc（タイトルへはもどらない）・「閉じる」のボタン（部品は置かれない）で閉じる
## ・数字キー: 開いたまま数字キー 3 → 閉じて、穴が選ばれる
## 調べ終わると、そのまま手でさわれる（Tab で開く）。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
## 本物のセーブを使わないよう、確認用のファイル（何も書いていない＝灰と茶だけ使える）を使う。
const TEST_SAVE_PATH: String = "user://test_stage_maker_palette_save.cfg"
const PLACE_CELL: Vector2i = Vector2i(10, 12)
## 一覧が画面のどれだけの幅と高さをおおえば「画面いっぱい」とみなすか。
const MIN_COVER_RATE: float = 0.95
const DETAIL_SCRIPT: GDScript = preload("res://scripts/ui/stage_maker_enemy_detail.gd")
const INPUT_FRAMES: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = ["開く", "説明", "選ぶ", "使えない色", "閉じる", "数字キー"]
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
	_set_check(1, _check_detail())
	_set_check(2, await _check_select())
	_set_check(3, await _check_locked())
	_set_check(4, await _check_close())
	_set_check(5, await _check_number())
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
	var screen: Vector2 = get_viewport_rect().size
	var panel_rect: Rect2 = (_palette.find_child("Detail", true, false) as Control).get_parent_control() \
			.get_parent_control().get_global_rect()
	var full: bool = panel_rect.size.x >= screen.x * MIN_COVER_RATE \
			and panel_rect.end.y >= hint.get_global_rect().position.y - screen.y * (1.0 - MIN_COVER_RATE) \
			and panel_rect.position.y <= screen.y * (1.0 - MIN_COVER_RATE)
	_notes[0] = "Tab → 開く %s、色 %d 個、画面いっぱい %s（%.0f×%.0f px）、最後に選んだ「灰」が選ばれた見た目 %s、説明の行に Tab %s" % [
			_yes(opened), count, _yes(full), panel_rect.size.x, panel_rect.size.y, _yes(gray_pressed),
			_yes(hint_has_tab)]
	return opened and count == Constants.ENEMY_LABELS.size() and full and gray_pressed and hint_has_tab


func _check_detail() -> bool:
	var detail: Control = _palette.find_child("Detail", true, false) as Control
	var stats: Control = detail.find_child("DetailStats", true, false) as Control
	var first_name: String = detail.call("shown_name")
	var detail_inside: bool = Rect2(Vector2.ZERO, get_viewport_rect().size).encloses(detail.get_global_rect()) \
			and detail.get_global_rect().position.y >= _item("graybrown").get_global_rect().end.y
	# マウスを乗せたことにする（本物のマウスを動かすと、置いた場所の確認がずれるため）。
	_item("brown").mouse_entered.emit()
	var brown_name: String = detail.call("shown_name")
	var brown_stats: bool = stats.visible
	_item("blue").mouse_entered.emit()
	var blue_name: String = detail.call("shown_name")
	var blue_stats: bool = stats.visible
	_item("blue").mouse_exited.emit()
	var back_name: String = detail.call("shown_name")
	var player: TankStats = load("res://data/player_stats.tres") as TankStats
	var same: int = DETAIL_SCRIPT.speed_level(player.move_speed, player.move_speed)
	var still: int = DETAIL_SCRIPT.speed_level(0.0, player.move_speed)
	_notes[1] = "開いたとき「%s」、茶に乗せる「%s」性能 %s、まだ使えない青「%s」性能 %s、外れる「%s」、欄が一覧の下で画面の中 %s、目もり 自機 %d・動かない %d" % [
			first_name, brown_name, _yes(brown_stats), blue_name, _yes(blue_stats), back_name,
			_yes(detail_inside), same, still]
	# 読み方の分かりにくい名前には、読み方が付く（例:「灰（はい）」）。
	return first_name.begins_with("灰") and brown_name == "茶" and brown_stats and blue_name == "青" \
			and not blue_stats and back_name.begins_with("灰") and detail_inside and same == 3 and still == 0


func _check_select() -> bool:
	await _click_at(_item("brown").get_global_rect().get_center())
	var selected: String = _maker.selected_enemy
	var closed: bool = not _palette.is_open()
	await _click_at(_maker.cell_to_screen(PLACE_CELL))
	var index: int = _maker.data.enemy_cells.find(PLACE_CELL)
	var placed: String = _maker.data.enemy_types[index] if index >= 0 else "なし"
	_notes[2] = "「茶」→ 選ばれた色 %s・閉じる %s、床をクリック → %s" % [selected, _yes(closed), placed]
	return selected == "brown" and closed and placed == "brown"


func _check_locked() -> bool:
	await _key(KEY_TAB)
	await _click_at(_item("blue").get_global_rect().get_center())
	var hint: StageMakerHint = _maker.get_node("%HintLabel") as StageMakerHint
	var still_open: bool = _palette.is_open()
	var selected: String = _maker.selected_enemy
	_notes[3] = "「青」→ 選ばれた色 %s・開いたまま %s・知らせ「%s」" % [selected, _yes(still_open), hint.problem]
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
	var close_button: Button = _palette.find_child("CloseButton", true, false) as Button
	await _click_at(close_button.get_global_rect().get_center())
	var by_click: bool = not _palette.is_open() and _maker.data.enemy_cells.size() == enemies_before
	_notes[4] = "Tab %s、Esc %s（もどる %d 回）、「閉じる」のボタン %s（敵 %d → %d 台）" % [
			_yes(by_tab), _yes(by_escape), _back_count, _yes(by_click), enemies_before,
			_maker.data.enemy_cells.size()]
	return by_tab and by_escape and by_click


func _check_number() -> bool:
	await _key(KEY_TAB)
	await _key(KEY_3)
	var closed: bool = not _palette.is_open()
	var hole: bool = _maker.selected_part == StageEdit.Part.HOLE and _maker.selected_enemy == StageEdit.NO_ENEMY
	_notes[5] = "数字キー 3 → 閉じる %s・穴が選ばれる %s" % [_yes(closed), _yes(hole)]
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
