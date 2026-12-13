extends Control
## ステージメイクの見やすさの確認用。編集画面を出し、次のことを自動で調べて OK / NG を出す:
## ・マス目: 床のマスどうしの間には線を引き、壁との間・ステージの外には引かない
## ・下見: 選んだ部品（木の壁・赤い壁・穴・1P・茶の敵。茶ははじめから使える色）の色が、マウスの位置の下見の色になる。スタート位置は丸
## ・消す印: 右ボタンを押している間だけ、マウスの位置が赤い×になる
## ・選んだボタン: 選んでいる部品のボタンだけが、黄色の太い枠になる。部品のボタンには色の四角が付く
## ・欄の帯: 上の段・左の欄・下の段（Bar）が出ていて、テストプレイの間は隠れて、終わると戻る
## ・禁止の印: 置けないマス（1P の上に赤い壁・まわりの壁に穴・上限の台数で敵）と、消せないマス（まわりの壁）に
##   マウスを乗せると、クリックする前から「禁止」の印になる。置けるマスでは出ない
## ・欄に移る: マウスがステージから下の欄に移ると、マスの下見と印が消える
## 調べ終わると、そのまま手でさわれる（部品を選んでマウスを動かすと下見が出る。右ボタンを押すと赤い×）。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
## 本物のセーブを使わないよう、確認用のファイルを使う。
const TEST_SAVE_PATH: String = "user://test_stage_maker_visibility_save.cfg"
## 確認に使うマス。どれも新しいステージでは床（まわりの壁の内側）。
const FLOOR_CELL: Vector2i = Vector2i(5, 5)
const WALL_CELL: Vector2i = Vector2i(6, 5)
const HOVER_CELL: Vector2i = Vector2i(10, 4)
## 1P のそばに置く敵のマス（テストプレイを始めるのに敵が1台いるため）。
const ENEMY_CELL: Vector2i = Vector2i(20, 8)
const INPUT_FRAMES: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = ["マス目", "下見", "消す印", "選んだボタン", "欄の帯", "禁止の印", "欄に移る"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _maker: StageMaker = null
var _overlay: StageMakerOverlay = null
var _panel: ColorRect = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []


func _ready() -> void:
	# この確認の画面がクリックを受け取ってしまわないよう、マウスは下の編集画面へ通す。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.save_path = TEST_SAVE_PATH
	add_child(_maker)
	_overlay = _maker.get_node("View/Overlay") as StageMakerOverlay
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	await _wait()
	_set_check(0, _check_grid())
	_set_check(1, await _check_preview())
	_set_check(2, await _check_erase_mark())
	_set_check(3, _check_buttons())
	_set_check(4, await _check_bar_back())
	_set_check(5, await _check_blocked())
	_set_check(6, await _check_leave_to_bar())
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	print("ステージメイクの見やすさの確認: " + " / ".join(parts))


func _check_grid() -> bool:
	_maker.select_part(StageEdit.Part.WALL)
	StageEdit.place(_maker.data, StageEdit.Part.WALL, WALL_CELL)
	_overlay.show_data(_maker.data)
	var between_floor: bool = _overlay.is_grid_line(FLOOR_CELL, FLOOR_CELL + Vector2i.UP)
	var next_to_wall: bool = _overlay.is_grid_line(FLOOR_CELL, WALL_CELL)
	var outside: bool = _overlay.is_grid_line(Vector2i(0, 0), Vector2i(-1, 0))
	StageEdit.erase(_maker.data, WALL_CELL)
	_overlay.show_data(_maker.data)
	_notes[0] = "床と床 %s、床と壁 %s、ステージの外 %s" % [_yes(between_floor), _yes(next_to_wall), _yes(outside)]
	return between_floor and not next_to_wall and not outside


func _check_preview() -> bool:
	await _move(HOVER_CELL)
	var ok: int = 0
	var checked: int = 0
	for part: StageEdit.Part in [StageEdit.Part.WALL, StageEdit.Part.BREAKABLE, StageEdit.Part.HOLE,
			StageEdit.Part.START_1]:
		_maker.select_part(part)
		checked += 1
		var round_ok: bool = _overlay.preview_round == (part == StageEdit.Part.START_1)
		if _overlay.preview_color == StageMakerStyle.PART_COLORS[int(part)] and round_ok:
			ok += 1
	_maker.select_enemy("brown")
	checked += 1
	if _overlay.preview_color == StageMakerOverlay.enemy_color("brown") and not _overlay.preview_round:
		ok += 1
	_maker.select_part(StageEdit.Part.WALL)
	_notes[1] = "%d 種類のうち %d 種類が正しい色・形、マウスのマス %s" % [checked, ok, str(_overlay.hover_cell)]
	return ok == checked and _overlay.hover_cell == HOVER_CELL


func _check_erase_mark() -> bool:
	var before: bool = _overlay.erasing
	await _send_button(_maker.cell_to_screen(HOVER_CELL), MOUSE_BUTTON_RIGHT, true)
	var during: bool = _overlay.erasing
	await _send_button(_maker.cell_to_screen(HOVER_CELL), MOUSE_BUTTON_RIGHT, false)
	var after: bool = _overlay.erasing
	_notes[2] = "押す前 %s、押している間 %s、離したあと %s" % [_yes(before), _yes(during), _yes(after)]
	return not before and during and not after


func _check_buttons() -> bool:
	_maker.select_part(StageEdit.Part.HOLE)
	var parts: Node = _maker.get_node("%Parts")
	var yellow: int = 0
	var yellow_is_hole: bool = false
	var with_swatch: int = 0
	for index: int in parts.get_child_count():
		var button: Button = parts.get_child(index) as Button
		if button.icon != null:
			with_swatch += 1
		var box: StyleBoxFlat = button.get_theme_stylebox(&"pressed") as StyleBoxFlat
		if button.button_pressed and box != null and box.border_color == StageMakerStyle.SELECTED_EDGE_COLOR:
			yellow += 1
			yellow_is_hole = index == int(StageEdit.Part.HOLE)
	_maker.select_part(StageEdit.Part.WALL)
	_notes[3] = "黄色の枠 %d 個（穴 %s）、色の四角 %d / %d 個" % [
			yellow, _yes(yellow_is_hole), with_swatch, parts.get_child_count()]
	return yellow == 1 and yellow_is_hole and with_swatch == parts.get_child_count()


func _check_bar_back() -> bool:
	var bar_back: Control = _maker.get_node("Bar") as Control
	var shown: bool = bar_back.visible
	_maker.select_enemy("gray")
	StageEdit.place_enemy(_maker.data, "gray", ENEMY_CELL, StageEdit.MAX_ENEMIES)
	var started: bool = _maker.start_test_play()
	await _wait()
	var hidden_in_play: bool = not bar_back.visible
	# テストプレイを終わらせて、編集に戻す。
	_maker.get_node("TestPlay").finished.emit(StageTestPlay.Result.CLEAR)
	await _wait()
	var back: bool = bar_back.visible
	StageEdit.erase(_maker.data, ENEMY_CELL)
	_maker.select_part(StageEdit.Part.WALL)
	_notes[4] = "はじめ %s、テストプレイ %s・その間は隠れる %s、終わると戻る %s" % [
			_yes(shown), _yes(started), _yes(hidden_in_play), _yes(back)]
	return shown and started and hidden_in_play and back


func _check_blocked() -> bool:
	var start_cell: Vector2i = _maker.data.player_cell
	var border_cell: Vector2i = Vector2i(0, 5)
	# 1P の上に赤い壁 → 禁止。となりの床 → 出ない。
	_maker.select_part(StageEdit.Part.BREAKABLE)
	await _move(start_cell)
	var on_start: bool = _overlay.blocked
	await _move(FLOOR_CELL)
	var on_floor: bool = _overlay.blocked
	# まわりの壁に穴 → 禁止。まわりの壁に木の壁 → 何も変わらないだけなので出ない。
	_maker.select_part(StageEdit.Part.HOLE)
	await _move(border_cell)
	var hole_on_border: bool = _overlay.blocked
	_maker.select_part(StageEdit.Part.WALL)
	var wall_on_border: bool = _overlay.blocked
	# まわりの壁を右クリックで消そうとする → 押している間は禁止。
	await _send_button(_maker.cell_to_screen(border_cell), MOUSE_BUTTON_RIGHT, true)
	var erase_border: bool = _overlay.blocked
	await _send_button(_maker.cell_to_screen(border_cell), MOUSE_BUTTON_RIGHT, false)
	# 上限まで敵を置くと、次のマスは禁止になる（置いた敵は消して元にもどす）。
	_maker.select_enemy("gray")
	var added: Array[Vector2i] = []
	var cell: Vector2i = Vector2i(14, 2)
	while _maker.data.enemy_cells.size() < _maker.max_enemies:
		StageEdit.place_enemy(_maker.data, "gray", cell, _maker.max_enemies)
		added.append(cell)
		cell += Vector2i.RIGHT
	_overlay.show_data(_maker.data)
	await _move(FLOOR_CELL)
	var over_limit: bool = _overlay.blocked
	for placed: Vector2i in added:
		StageEdit.erase(_maker.data, placed)
	_maker.select_part(StageEdit.Part.WALL)
	_notes[5] = "1P に赤い壁 %s、床 %s、外周に穴 %s、外周に木の壁 %s、外周を消す %s、上限で敵 %s" % [
			_yes(on_start), _yes(on_floor), _yes(hole_on_border), _yes(wall_on_border), _yes(erase_border),
			_yes(over_limit)]
	return on_start and not on_floor and hole_on_border and not wall_on_border and erase_border and over_limit


func _check_leave_to_bar() -> bool:
	_maker.select_part(StageEdit.Part.HOLE)
	await _move(Vector2i(0, 5))
	var before: bool = _overlay.hover_cell != StageEdit.NO_CELL
	var part_button: Button = _maker.get_node("%Parts").get_child(0) as Button
	await _move_to_screen(part_button.get_global_rect().get_center())
	var cleared: bool = _overlay.hover_cell == StageEdit.NO_CELL and not _overlay.blocked
	_maker.select_part(StageEdit.Part.WALL)
	_notes[6] = "ステージの上 %s → 欄のボタンへ動かすと消える %s" % [_yes(before), _yes(cleared)]
	return before and cleared


static func _yes(value: bool) -> String:
	return "はい" if value else "いいえ"


func _move(cell: Vector2i) -> void:
	await _move_to_screen(_maker.cell_to_screen(cell))


func _move_to_screen(screen_position: Vector2) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = _to_window(screen_position)
	event.global_position = event.position
	Input.parse_input_event(event)
	await _wait()


func _send_button(screen_position: Vector2, button: MouseButton, pressed: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = _to_window(screen_position)
	event.global_position = event.position
	event.button_index = button
	event.pressed = pressed
	event.button_mask = (MOUSE_BUTTON_MASK_RIGHT if pressed else 0) as MouseButtonMask
	Input.parse_input_event(event)
	await _wait()


## マウスの操作はウィンドウの座標で送るので、画面の引きのばし（ウィンドウの大きさとの比）を掛けて直す。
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
