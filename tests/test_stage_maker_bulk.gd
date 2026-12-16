extends Control
## ステージメイクの「壁を選ぶ」「全部消す」「四角く消す」「元のステージを借りる」の確認用。編集画面を出し、
## 次のことを自動で調べて OK / NG を出す:
## ・壁: 「壁」のタブで黒い壁を押すと、床は木の板のまま壁だけ黒くなる。床をコンクリートにしてからふつうの壁を選ぶと、
##   壁はふつうのまま。ファイルに「wall 名前」の行が書かれて読み直せる。壁の行のないファイルは床に合わせる。Ctrl+Z で戻る
## ・全部消す: ボタンで確かめの窓が出る。「やめる」では消えない。「全部消す」で、まわりの壁・1P・床だけが残る。Ctrl+Z で戻る
## ・四角く消す: 「消す」を選んで (3,3) から (7,7) へ左ドラッグすると、5×5 マスの中だけが消える。Ctrl+Z 1回で戻る
## ・借りる: 着いた面までしか選べない。23面を借りると、23面と同じ壁・敵・床で、名前は「23面のアレンジ」、保存先はまだない。
##   保存すると自作ステージのフォルダに新しいファイルができ、本編の stages/stage_23.json は変わらない
## 調べ終わると、そのまま手でさわれる。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
const TEST_SAVE_PATH: String = "user://test_stage_maker_bulk_save.cfg"
const TEST_FOLDER: String = "user://test_stage_maker_bulk_stages"
const CHECK_NAMES: Array[String] = ["壁", "全部消す", "四角く消す", "借りる"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]
const CONCRETE: int = 4
const BORROW_STAGE: int = 23
const RECT_FROM: Vector2i = Vector2i(3, 3)
const RECT_TO: Vector2i = Vector2i(7, 7)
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
	_remove_test_files()
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.save_path = TEST_SAVE_PATH
	add_child(_maker)
	(_maker.find_child("FileMenu", true, false) as StageMakerFileMenu).folder = TEST_FOLDER
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	await _wait()
	_set_check(0, await _check_wall())
	_set_check(1, await _check_clear_all())
	_set_check(2, await _check_rect())
	_set_check(3, await _check_borrow())
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	print("壁・まとめて消す・借りるの確認: " + " / ".join(parts))


func _check_wall() -> bool:
	var wall_tab: Button = _find("Tab2") as Button
	if wall_tab == null or wall_tab.text != "壁":
		_notes[0] = "「壁」のタブが見つからない"
		return false
	await _click_control(wall_tab)
	var shown: bool = _find("WallPage").visible
	await _click_control(_find("WallButton%d" % WallDarkStyle.WALL_DARK))
	var dark_on_wood: bool = (_maker.data.wall_style == WallDarkStyle.WALL_DARK and _maker.floor_area() == 0
			and _stage_is_dark())
	_maker.undo()
	var undone: bool = _maker.data.wall_style == StageData.NO_WALL_STYLE and not _stage_is_dark()
	_maker.select_floor(CONCRETE)
	var follows_floor: bool = _stage_is_dark() and (_find("WallButton1") as Button).button_pressed
	_maker.select_wall(WallDarkStyle.WALL_NORMAL)
	var normal_on_concrete: bool = not _stage_is_dark()
	var data: StageData = StageEdit.make_new()
	data.floor_area = 1
	data.wall_style = WallDarkStyle.WALL_DARK
	var text: String = CustomStageFile.to_text(data, "畳と黒")
	var read: CustomStageFile.Parsed = CustomStageFile.parse(text)
	var read_back: bool = (text.contains("wall dark") and read.data != null
			and read.data.wall_style == WallDarkStyle.WALL_DARK and read.data.floor_area == 1)
	data.wall_style = StageData.NO_WALL_STYLE
	var old_text: String = CustomStageFile.to_text(data, "畳だけ")
	var old_read: CustomStageFile.Parsed = CustomStageFile.parse(old_text)
	var old_ok: bool = (not old_text.contains("wall") and old_read.data != null
			and old_read.data.wall_style == StageData.NO_WALL_STYLE)
	var bad: CustomStageFile.Parsed = CustomStageFile.parse(old_text + "wall gold\n")
	_notes[0] = "タブ %s、木の板の床で黒い壁 %s、戻す %s、コンクリートで黒（壁を選ぶ前） %s、コンクリートでふつうの壁 %s、ファイル %s、壁の行なし %s、知らない壁 →「%s」" % [
			_yes(shown), _yes(dark_on_wood), _yes(undone), _yes(follows_floor), _yes(normal_on_concrete),
			_yes(read_back), _yes(old_ok), bad.error]
	await _click_control(_find("Tab0"))
	return (shown and dark_on_wood and undone and follows_floor and normal_on_concrete and read_back and old_ok
			and bad.data == null)


func _check_clear_all() -> bool:
	_maker.select_part(StageEdit.Part.HOLE)
	await _click(Vector2i(10, 5), MOUSE_BUTTON_LEFT)
	_maker.select_part(StageEdit.Part.START_2)
	await _click(Vector2i(4, 4), MOUSE_BUTTON_LEFT)
	_maker.select_enemy("gray")
	await _click(Vector2i(20, 8), MOUSE_BUTTON_LEFT)
	_maker.select_part(StageEdit.Part.WALL)
	await _click(Vector2i(12, 12), MOUSE_BUTTON_LEFT)
	var before_walls: int = _maker.data.wall_cells.size()
	var floor_before: int = _maker.floor_area()
	var start_1: Vector2i = _maker.data.player_starts[0]
	await _click_control(_find("ClearAllButton"))
	var dialog: ConfirmationDialog = _maker.find_child("ClearDialog", true, false) as ConfirmationDialog
	var asked: bool = dialog != null and dialog.visible
	if dialog != null:
		dialog.get_cancel_button().pressed.emit()
	await _wait()
	var kept: bool = _maker.data.enemy_cells.size() == 1 and _maker.data.wall_cells.size() == before_walls
	_maker.ask_clear_all()
	dialog.get_ok_button().pressed.emit()
	await _wait()
	var data: StageData = _maker.data
	var cleared: bool = (data.wall_cells.size() == 84 and data.hole_cells.is_empty() and data.enemy_cells.is_empty()
			and data.player_starts[1] == StageEdit.NO_CELL and data.player_starts[0] == start_1
			and _maker.floor_area() == floor_before)
	_maker.undo()
	var undone: bool = _maker.data.enemy_cells.size() == 1 and _maker.data.wall_cells.size() == before_walls
	_notes[1] = "確かめの窓 %s、やめる → 残る %s、全部消す → まわり・1P・床だけ %s（壁 %d マス）、戻す %s" % [
			_yes(asked), _yes(kept), _yes(cleared), data.wall_cells.size(), _yes(undone)]
	return asked and kept and cleared and undone


func _check_rect() -> bool:
	_maker.clear_all()
	_maker.select_part(StageEdit.Part.WALL)
	# 消す範囲の中に 5×5 の壁、外に 1 マスの壁を置く。
	for y: int in range(RECT_FROM.y, RECT_TO.y + 1):
		for x: int in range(RECT_FROM.x, RECT_TO.x + 1):
			StageEdit.place(_maker.data, StageEdit.Part.WALL, Vector2i(x, y))
	StageEdit.place(_maker.data, StageEdit.Part.WALL, Vector2i(9, 9))
	var placed: int = _maker.data.wall_cells.size()
	_maker.select_eraser()
	await _send_button(_maker.cell_to_screen(RECT_FROM), MOUSE_BUTTON_LEFT, true)
	await _send_motion(_maker.cell_to_screen(RECT_TO))
	var overlay: StageMakerOverlay = _maker.find_child("Overlay", true, false) as StageMakerOverlay
	var shown_rect: Rect2i = overlay.erase_rect
	var not_yet: bool = _maker.data.wall_cells.size() == placed
	await _send_button(_maker.cell_to_screen(RECT_TO), MOUSE_BUTTON_LEFT, false)
	var left: int = _maker.data.wall_cells.size()
	var outside_kept: bool = _maker.data.wall_cells.has(Vector2i(9, 9))
	_maker.undo()
	var undone: bool = _maker.data.wall_cells.size() == placed
	_notes[2] = "ドラッグ中の赤い四角 %s（離す前は消えない %s）、離す → 壁 %d → %d マス、外の壁は残る %s、戻す1回 %s" % [
			str(shown_rect), _yes(not_yet), placed, left, _yes(outside_kept), _yes(undone)]
	return (shown_rect == Rect2i(RECT_FROM, RECT_TO - RECT_FROM + Vector2i.ONE) and not_yet
			and left == placed - 25 and outside_kept and undone and overlay.erase_rect == Rect2i())


func _check_borrow() -> bool:
	var original_text: String = FileAccess.get_file_as_string(StageLoader.stage_path(BORROW_STAGE))
	var menu: StageMakerFileMenu = _maker.find_child("FileMenu", true, false) as StageMakerFileMenu
	_maker.apply_unlocks(StageMakerUnlocks.new(BORROW_STAGE))
	# 保存していない変更があるので、先に確かめの窓が出る。ここでは確かめをとばして一覧を開く。
	menu.ask_borrow(false, BORROW_STAGE)
	await _wait()
	var dialog: StageBorrowDialog = menu.borrow_dialog()
	var listed: bool = (dialog.visible and dialog.item_count() == StageLoader.count_stages()
			and not dialog.is_item_locked(BORROW_STAGE - 1) and dialog.is_item_locked(BORROW_STAGE))
	dialog.select_item(BORROW_STAGE - 1)
	dialog.get_ok_button().pressed.emit()
	await _wait()
	var original: StageData = StageLoader.load_stage(StageLoader.stage_path(BORROW_STAGE))
	var data: StageData = _maker.data
	var same: bool = (data.wall_cells.size() == original.wall_cells.size()
			and data.breakable_cells.size() == original.breakable_cells.size()
			and data.hole_cells.size() == original.hole_cells.size() and data.enemy_cells == original.enemy_cells
			and data.player_starts[0] == original.player_starts[0] and data.player_starts.size() == 4
			and data.floor_area == FloorPainter.area_of(BORROW_STAGE))
	var named: bool = menu.current_name == "23面のアレンジ" and menu.current_path.is_empty()
	_maker.save_stage()
	await _wait()
	var name_dialog: ConfirmationDialog = menu.find_child("NameDialog", true, false) as ConfirmationDialog
	var name_asked: bool = name_dialog.visible
	name_dialog.get_ok_button().pressed.emit()
	await _wait()
	var saved_to_folder: bool = menu.current_path.begins_with(TEST_FOLDER)
	var untouched: bool = FileAccess.get_file_as_string(StageLoader.stage_path(BORROW_STAGE)) == original_text
	_notes[3] = "一覧 %s（23面まで選べる）、同じ地形・敵・床 %s、名前「%s」・保存先なし %s、保存で名前を聞く %s、自作ステージに保存 %s、元の面は同じ %s" % [
			_yes(listed), _yes(same), menu.current_name, _yes(named), _yes(name_asked), _yes(saved_to_folder),
			_yes(untouched)]
	return listed and same and named and name_asked and saved_to_folder and untouched


func _stage_is_dark() -> bool:
	return _maker.find_child("Stage", true, false).get("_dark_walls")


func _find(node_name: String) -> Control:
	return _maker.find_child(node_name, true, false) as Control


func _click(cell: Vector2i, button: MouseButton) -> void:
	var point: Vector2 = _maker.cell_to_screen(cell)
	await _send_button(point, button, true)
	await _send_button(point, button, false)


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


func _send_motion(screen_position: Vector2) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = _to_window(screen_position)
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(event)
	await _wait()


func _click_control(control: Control) -> void:
	var point: Vector2 = get_viewport().get_final_transform() * control.get_global_rect().get_center()
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = (MOUSE_BUTTON_MASK_LEFT if pressed else 0) as MouseButtonMask
		event.position = point
		event.global_position = point
		Input.parse_input_event(event)
		await _wait()


## マウスの操作はウィンドウの座標で送るので、画面の引きのばし（ウィンドウの大きさとの比）を掛けて直す。
func _to_window(screen_position: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * screen_position


func _wait() -> void:
	for frame: int in INPUT_FRAMES:
		await get_tree().process_frame


## 前に動かしたときの自作ステージを消す（保存先のファイルの数で確かめないが、たまらないように）。
func _remove_test_files() -> void:
	var dir: DirAccess = DirAccess.open(TEST_FOLDER)
	if dir == null:
		return
	for file_name: String in dir.get_files():
		dir.remove(file_name)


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
		lines.append("%s: %s" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]]])
	_label.text = "\n".join(lines)
	_label.reset_size()
	_panel.size = _label.size + Vector2(TEXT_MARGIN * 2.0, 4.0)
