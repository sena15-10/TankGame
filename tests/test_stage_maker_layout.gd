extends Control
## ステージメイクの画面の配置（上の段・左の欄・下の段）の確認用。編集画面を出し、次のことを自動で調べて OK / NG を出す:
## ・重ならない: 上の段・左の欄・下の段が画面に収まり、ステージ（内側の 24×16 マス）のどのマスにも重ならない
## ・ボタン: 上の段のボタン（メニュー・保存・戻す・やり直す・テストプレイ）が画面に収まり、たがいに重ならない。
##   左の欄の部品のボタン 7 個と「敵」のボタンが、欄の中に縦に並び、たがいに重ならない。どのボタンにもマウスを乗せたときの説明がある
## ・説明: 選んだ部品に合わせて、下の段の説明が変わる（赤い壁 → 「赤い壁 を置く」、茶の敵 → 「茶の敵 を置く」）
## ・マスの番号: マウスをマスに乗せると、下の段に「マス (x, y)」が出て、ステージの外に出ると消える
## ・上の段のボタン: 「戻す」で置いた壁が消え、「やり直す」で戻る。「保存」は敵がいないと保存せずに理由を出す
## 調べ終わると、そのまま手でさわれる。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
const TEST_SAVE_PATH: String = "user://test_stage_maker_layout_save.cfg"
const CHECK_NAMES: Array[String] = ["重ならない", "ボタン", "説明", "マスの番号", "上の段のボタン"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]
## 確認に使うマス（新しいステージでは床）。
const TEST_CELL: Vector2i = Vector2i(10, 6)
const INPUT_FRAMES: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)

var _maker: StageMaker = null
var _panel: ColorRect = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []


func _ready() -> void:
	# この確認用シーンがマウスを受け取ってしまうと、ステージにクリックが届かないので、受け取らない。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.save_path = TEST_SAVE_PATH
	add_child(_maker)
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	await get_tree().process_frame
	await get_tree().process_frame
	_set_check(0, _check_no_overlap())
	_set_check(1, _check_buttons())
	_set_check(2, _check_guide())
	_set_check(3, await _check_cell_label())
	_set_check(4, await _check_top_buttons())
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	print("ステージメイクの配置の確認: " + " / ".join(parts))


func _check_no_overlap() -> bool:
	var screen: Rect2 = get_viewport_rect()
	var bars: Array[Control] = [_find("TopBar"), _find("Side"), _find("BottomBar")]
	var inside: int = 0
	var covered: int = 0
	for bar: Control in bars:
		var rect: Rect2 = bar.get_global_rect()
		if screen.encloses(rect):
			inside += 1
		# 内側のマスの四すみと中心が、欄の下にかくれていないか。
		for y: int in range(1, Constants.STAGE_ROWS - 1):
			for x: int in range(1, Constants.STAGE_COLS - 1):
				var center: Vector2 = _maker.cell_to_screen(Vector2i(x, y))
				var half: float = float(Constants.TILE_SIZE) * 0.5 * _view_scale()
				for corner: Vector2 in [center, center + Vector2(-half, -half) * 0.9, center + Vector2(half, half) * 0.9]:
					if rect.has_point(corner):
						covered += 1
	_notes[0] = "画面に収まる欄 %d / %d、欄にかくれる内側のマスの点 %d 個" % [inside, bars.size(), covered]
	return inside == bars.size() and covered == 0


func _check_buttons() -> bool:
	var screen: Rect2 = get_viewport_rect()
	var top: Array[Control] = []
	for button_name: String in ["FileMenu", "SaveButton", "UndoButton", "RedoButton", "TestPlayButton"]:
		top.append(_find(button_name))
	var side_buttons: Array[Control] = []
	for index: int in StageMaker.PART_LABELS.size():
		side_buttons.append(_find("PartButton%d" % index))
	side_buttons.append(_find("EnemyMenu"))
	var side_rect: Rect2 = _find("Side").get_global_rect()
	var top_ok: bool = _all_inside(top, screen) and not _any_overlap(top)
	var side_inside: int = 0
	for button: Control in side_buttons:
		if side_rect.encloses(button.get_global_rect()):
			side_inside += 1
	var side_ok: bool = side_inside == side_buttons.size() and not _any_overlap(side_buttons)
	var with_tip: int = 0
	for button: Control in top + side_buttons:
		if not button.tooltip_text.is_empty():
			with_tip += 1
	_notes[1] = "上の段 %s、左の欄に収まる %d / %d 個・重なり %s、説明のあるボタン %d / %d 個" % [
			_yes(top_ok), side_inside, side_buttons.size(), _yes(_any_overlap(side_buttons)), with_tip,
			top.size() + side_buttons.size()]
	return top_ok and side_ok and with_tip == top.size() + side_buttons.size()


func _check_guide() -> bool:
	var hint: StageMakerHint = _find("HintLabel") as StageMakerHint
	_maker.select_part(StageEdit.Part.BREAKABLE)
	var red: String = hint.text
	_maker.select_enemy("brown")
	var brown: String = hint.text
	_maker.select_part(StageEdit.Part.WALL)
	var wall: String = hint.text
	_notes[2] = "赤い壁「%s」、茶の敵「%s」、木の壁「%s」" % [red, brown, wall]
	return red.contains("赤い壁 を置く") and brown.contains("茶の敵 を置く") and wall.contains("木の壁 を置く")


func _check_cell_label() -> bool:
	var cell_label: Label = _find("CellLabel") as Label
	await _move_to(_maker.cell_to_screen(TEST_CELL))
	var on_cell: String = cell_label.text
	await _move_to(_find("PartButton0").get_global_rect().get_center())
	var outside: String = cell_label.text
	_notes[3] = "マスの上「%s」、左の欄の上「%s」" % [on_cell, outside]
	return on_cell == StageMakerMouse.CELL_TEXT % [TEST_CELL.x, TEST_CELL.y] and outside.is_empty()


func _check_top_buttons() -> bool:
	_maker.select_part(StageEdit.Part.WALL)
	await _click_cell(TEST_CELL)
	var placed: bool = _maker.data.wall_cells.has(TEST_CELL)
	await _click_control(_find("UndoButton"))
	var undone: bool = not _maker.data.wall_cells.has(TEST_CELL)
	await _click_control(_find("RedoButton"))
	var redone: bool = _maker.data.wall_cells.has(TEST_CELL)
	await _click_control(_find("SaveButton"))
	var hint: StageMakerHint = _find("HintLabel") as StageMakerHint
	var refused: bool = hint.problem == StageEditProblem.SAVE_NO_ENEMY
	_notes[4] = "置く %s、戻す %s、やり直す %s、敵なしで保存 →「%s」" % [
			_yes(placed), _yes(undone), _yes(redone), hint.problem]
	return placed and undone and redone and refused


func _view_scale() -> float:
	return (_maker.get_node("View") as Node2D).scale.x


func _find(node_name: String) -> Control:
	return _maker.find_child(node_name, true, false) as Control


static func _all_inside(controls: Array[Control], area: Rect2) -> bool:
	for control: Control in controls:
		if not area.encloses(control.get_global_rect()):
			return false
	return true


static func _any_overlap(controls: Array[Control]) -> bool:
	for a: int in controls.size():
		for b: int in range(a + 1, controls.size()):
			if controls[a].get_global_rect().intersects(controls[b].get_global_rect()):
				return true
	return false


func _move_to(screen_position: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = _to_window(screen_position)
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	await _wait()


func _click_cell(cell: Vector2i) -> void:
	await _click_at(_maker.cell_to_screen(cell))


func _click_control(control: Control) -> void:
	await _click_at(control.get_global_rect().get_center())


func _click_at(screen_position: Vector2) -> void:
	await _move_to(screen_position)
	for pressed: bool in [true, false]:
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
