extends Control
## ステージメイクの土台（仕様書 8-2）の確認用。編集画面を出し、マウスの操作をプログラムから送って、
## 次のことを自動で調べて OK / NG を出す:
## ・はじめ: 新しいステージは、まわりが木の壁で、1P のスタート位置だけが置いてある
## ・置く: 7つの部品（木の壁・赤い壁・穴・1P〜4P）を、左クリックでそれぞれ置ける
## ・消す: 右クリックで、壁もスタート位置も消える
## ・ドラッグ: 押したまま動かすと、通ったマスに続けて壁が並ぶ（速く動かしても飛ばない）。右ドラッグで続けて消える
## ・置きかえ: 木の壁の上に穴を置くと穴になる。スタート位置を壁の上に置くと、そこは床になる
## ・スタート位置: 同じ番号は1つだけ（置き直すと移る）。壁のドラッグでは消えない
## ・外周: まわりの木の壁は、消せないし、ほかの部品に置きかえられない（外周が開くと、戦車や弾が画面の外へ出るため）
## ・欄の上: 下の部品の欄をクリックしても、ステージには何も置かれない（欄のボタンは部品が選ばれる）
## ・タイトル: タイトルの「ステージメイク」ボタンが押せて、押すと合図が出る。編集画面の Esc で「もどる」の合図が出る
## 調べ終わると、新しいステージの編集画面を手でさわれる（「もどる」を押しても、タイトルへは移らない）。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
## 本物の設定とセーブを使わないよう、確認用のファイルを使う。
const TEST_SETTINGS_PATH: String = "user://test_stage_maker_settings.cfg"
const TEST_SAVE_PATH: String = "user://test_stage_maker_save.cfg"
## 確認に使うマス。どれも、新しいステージでは床（まわりの壁の内側）。
const PART_CELLS: Array[Vector2i] = [
	Vector2i(5, 3), Vector2i(7, 3), Vector2i(9, 3), Vector2i(11, 3), Vector2i(13, 3), Vector2i(15, 3),
	Vector2i(17, 3),
]
## ドラッグを調べる行と、始まり・終わりの列（間は 5 マス）。1回の動きで端から端まで動かす。
const DRAG_ROW: int = 6
const DRAG_FROM_COL: int = 5
const DRAG_TO_COL: int = 9
## 外周を調べる列。
const BORDER_COL: int = 12
## 入力を送ってから、画面が受け取るまでに待つフレーム数。
const INPUT_FRAMES: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = [
	"はじめ", "置く", "消す", "ドラッグ", "置きかえ", "スタート位置", "外周", "欄の上", "タイトル",
]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _maker: StageMaker = null
var _panel: ColorRect = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []
var _back_count: int = 0
var _stage_make_count: int = 0


func _ready() -> void:
	# この確認の画面がクリックを受け取ってしまわないよう、マウスは下の編集画面へ通す。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_new_maker()
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	await _wait()
	_set_check(0, _check_new())
	_set_check(1, await _check_place())
	_set_check(2, await _check_erase())
	_set_check(3, await _check_drag())
	_set_check(4, await _check_replace())
	_set_check(5, await _check_starts())
	_set_check(6, await _check_border())
	_set_check(7, await _check_bar())
	_set_check(8, await _check_title())
	var parts: PackedStringArray = PackedStringArray()
	var failed: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
		if _checks[index] != Check.OK:
			failed.append(CHECK_NAMES[index])
	print("ステージメイクの確認: " + " / ".join(parts))
	# 調べ終わったら、新しいステージを手でさわれるようにする。結果は1行にまとめて、ステージを隠さない
	# （くわしい結果は出力に出ている）。
	_new_maker()
	_label.text = ("ステージメイクの確認: %d 項目すべて OK" % CHECK_NAMES.size() if failed.is_empty()
			else "ステージメイクの確認: NG（%s）" % "・".join(failed))
	_fit_panel()


func _check_new() -> bool:
	var data: StageData = _maker.data
	var border: int = (Constants.STAGE_COLS + Constants.STAGE_ROWS - 2) * 2
	var starts: int = _placed_starts()
	_notes[0] = "木の壁 %d マス（まわり %d マス）・スタート位置 %d つ（1P は %s）" % [
			data.wall_cells.size(), border, starts, str(data.player_cell)]
	return (data.wall_cells.size() == border and data.breakable_cells.is_empty()
			and data.hole_cells.is_empty() and starts == 1
			and data.player_cell == StageEdit.DEFAULT_START and data.player_starts[0] == data.player_cell)


func _check_place() -> bool:
	var placed: int = 0
	for index: int in PART_CELLS.size():
		_maker.select_part(index as StageEdit.Part)
		await _click(PART_CELLS[index], MOUSE_BUTTON_LEFT)
		if StageEdit.part_at(_maker.data, PART_CELLS[index]) == index:
			placed += 1
	_notes[1] = "%d つの部品のうち %d つが置けた" % [PART_CELLS.size(), placed]
	# 1P は置き直したので、player_cell（本編が読む 1P の場所）も新しいマスになっていること。
	return placed == PART_CELLS.size() and _maker.data.player_cell == PART_CELLS[StageEdit.Part.START_1]


func _check_erase() -> bool:
	var erased: int = 0
	for cell: Vector2i in PART_CELLS:
		await _click(cell, MOUSE_BUTTON_RIGHT)
		if StageEdit.part_at(_maker.data, cell) == -1:
			erased += 1
	# 何もないマスを右クリックしても、何も起きないこと。
	var walls_before: int = _maker.data.wall_cells.size()
	await _click(PART_CELLS[0], MOUSE_BUTTON_RIGHT)
	_notes[2] = "%d マスのうち %d マスが消えた・スタート位置 %d つ" % [PART_CELLS.size(), erased, _placed_starts()]
	return (erased == PART_CELLS.size() and _placed_starts() == 0
			and _maker.data.wall_cells.size() == walls_before)


func _check_drag() -> bool:
	var from: Vector2i = Vector2i(DRAG_FROM_COL, DRAG_ROW)
	var to: Vector2i = Vector2i(DRAG_TO_COL, DRAG_ROW)
	_maker.select_part(StageEdit.Part.WALL)
	await _drag(from, to, MOUSE_BUTTON_LEFT)
	var placed: int = _count_row(StageEdit.Part.WALL)
	# ボタンを離したあとは、動かしても置かれないこと。
	await _move(Vector2i(DRAG_TO_COL + 2, DRAG_ROW))
	var after_release: int = _count_row(StageEdit.Part.WALL)
	await _drag(from, to, MOUSE_BUTTON_RIGHT)
	var left: int = _count_row(StageEdit.Part.WALL)
	var cells: int = DRAG_TO_COL - DRAG_FROM_COL + 1
	_notes[3] = "%d マスを1回で動かす → 壁 %d マス、離して動かす → %d マス、右ドラッグ → 残り %d マス" % [
			cells, placed, after_release, left]
	return placed == cells and after_release == cells and left == 0


func _check_replace() -> bool:
	var cell: Vector2i = PART_CELLS[0]
	_maker.select_part(StageEdit.Part.WALL)
	await _click(cell, MOUSE_BUTTON_LEFT)
	_maker.select_part(StageEdit.Part.HOLE)
	await _click(cell, MOUSE_BUTTON_LEFT)
	var data: StageData = _maker.data
	var hole_only: bool = data.hole_cells.has(cell) and not data.wall_cells.has(cell)
	_maker.select_part(StageEdit.Part.START_2)
	await _click(cell, MOUSE_BUTTON_LEFT)
	var start_on_floor: bool = data.player_starts[1] == cell and data.is_floor(cell)
	_notes[4] = "木の壁に穴 → %s、穴に 2P → %s" % [
			"穴だけ" if hole_only else "壁が残った", "床になって 2P" if start_on_floor else "床にならない"]
	await _click(cell, MOUSE_BUTTON_RIGHT)
	return hole_only and start_on_floor


func _check_starts() -> bool:
	var first: Vector2i = Vector2i(DRAG_FROM_COL + 1, DRAG_ROW)
	var second: Vector2i = Vector2i(DRAG_FROM_COL + 3, DRAG_ROW + 2)
	_maker.select_part(StageEdit.Part.START_3)
	await _click(first, MOUSE_BUTTON_LEFT)
	await _click(second, MOUSE_BUTTON_LEFT)
	var data: StageData = _maker.data
	var moved: bool = data.player_starts[2] == second and StageEdit.part_at(data, first) == -1
	# 3P を first に戻してから、その上を壁でドラッグする。3P は残り、ほかのマスは壁になること。
	await _click(first, MOUSE_BUTTON_LEFT)
	_maker.select_part(StageEdit.Part.WALL)
	await _drag(Vector2i(DRAG_FROM_COL, DRAG_ROW), Vector2i(DRAG_TO_COL, DRAG_ROW), MOUSE_BUTTON_LEFT)
	var kept: bool = data.player_starts[2] == first and not data.wall_cells.has(first)
	var walls: int = _count_row(StageEdit.Part.WALL)
	# ほかの番号のスタート位置があるマスには、置けないこと。
	_maker.select_part(StageEdit.Part.START_4)
	await _click(first, MOUSE_BUTTON_LEFT)
	var not_stacked: bool = data.player_starts[2] == first and data.player_starts[3] == StageEdit.NO_CELL
	_notes[5] = "3P を置き直す → %s、壁でドラッグ → 3P は%s・壁 %d マス、3P の上に 4P → %s" % [
			"移る" if moved else "移らない", "残る" if kept else "消えた", walls,
			"置けない" if not_stacked else "重なった"]
	return moved and kept and walls == DRAG_TO_COL - DRAG_FROM_COL and not_stacked


func _check_border() -> bool:
	var data: StageData = _maker.data
	var border: int = (Constants.STAGE_COLS + Constants.STAGE_ROWS - 2) * 2
	# 上・左・右下のかどの3か所で、消す・穴に置きかえる・スタート位置を置く、をためす。
	var cells: Array[Vector2i] = [
		Vector2i(BORDER_COL, 0), Vector2i(0, DRAG_ROW), Vector2i(Constants.STAGE_COLS - 1, Constants.STAGE_ROWS - 1),
	]
	for cell: Vector2i in cells:
		await _click(cell, MOUSE_BUTTON_RIGHT)
		_maker.select_part(StageEdit.Part.HOLE)
		await _click(cell, MOUSE_BUTTON_LEFT)
		_maker.select_part(StageEdit.Part.START_4)
		await _click(cell, MOUSE_BUTTON_LEFT)
	# 外周から内側へ右ドラッグしても、外周の壁は残ること（内側の壁は消える）。
	var inner: Vector2i = Vector2i(BORDER_COL, 1)
	_maker.select_part(StageEdit.Part.WALL)
	await _click(inner, MOUSE_BUTTON_LEFT)
	await _drag(Vector2i(BORDER_COL, 0), inner, MOUSE_BUTTON_RIGHT)
	var kept: int = 0
	for col: int in Constants.STAGE_COLS:
		for row: int in Constants.STAGE_ROWS:
			var cell: Vector2i = Vector2i(col, row)
			if StageEdit.is_border(cell) and StageEdit.part_at(data, cell) == StageEdit.Part.WALL:
				kept += 1
	var inner_erased: bool = StageEdit.part_at(data, inner) == -1
	_notes[6] = "外周 %d マスのうち %d マスが木の壁のまま・内側の壁は%s・4P は%s" % [
			border, kept, "消えた" if inner_erased else "残った",
			"置かれない" if data.player_starts[3] == StageEdit.NO_CELL else "置かれた"]
	return kept == border and inner_erased and data.player_starts[3] == StageEdit.NO_CELL and data.hole_cells.is_empty()


func _check_bar() -> bool:
	var data: StageData = _maker.data
	var before: int = data.wall_cells.size() + data.breakable_cells.size() + data.hole_cells.size()
	_maker.select_part(StageEdit.Part.WALL)
	var button: Button = _maker.find_child("PartButton%d" % int(StageEdit.Part.HOLE), true, false) as Button
	var point: Vector2 = button.get_global_rect().get_center()
	await _send_button(point, MOUSE_BUTTON_LEFT, true)
	await _send_button(point, MOUSE_BUTTON_LEFT, false)
	var after: int = data.wall_cells.size() + data.breakable_cells.size() + data.hole_cells.size()
	var selected: bool = _maker.selected_part == StageEdit.Part.HOLE
	# 数字キーでも選べること。
	await _press_key(KEY_2)
	var by_key: bool = _maker.selected_part == StageEdit.Part.BREAKABLE
	_notes[7] = "欄の「穴」をクリック → 部品 %d → %d マス、選ぶ部品は%s、数字キー 2 → %s" % [
			before, after, "穴になる" if selected else "変わらない", "赤い壁" if by_key else "変わらない"]
	return after == before and selected and by_key


func _check_title() -> bool:
	# 何も変えていない編集画面では、Esc ですぐにもどる（作りかけがあるときの確かめは、
	# tests/test_stage_maker_notice.tscn で調べる）。
	_new_maker()
	await _wait()
	await _press_key(KEY_ESCAPE)
	var back_ok: bool = _back_count == 1
	var title: Title = TITLE_SCENE.instantiate() as Title
	# 押したときに移る先（編集画面のシーン）が本当にあるかは、空にする前の値で調べる。
	var scene_set: bool = ResourceLoader.exists(title.stage_maker_scene_path)
	title.game_scene_path = ""
	title.stage_maker_scene_path = ""
	title.settings_path = TEST_SETTINGS_PATH
	title.save_path = TEST_SAVE_PATH
	add_child(title)
	title.stage_make_selected.connect(func() -> void: _stage_make_count += 1)
	var button: Button = title.find_child("StageMakeButton", true, false) as Button
	var enabled: bool = button != null and not button.disabled and button.focus_mode != Control.FOCUS_NONE
	if button != null:
		button.pressed.emit()
	_notes[8] = "Esc → もどるの合図 %d 回、タイトルのボタン: %s・押すと合図 %d 回・移る先のシーン%s" % [
			_back_count, "押せる" if enabled else "押せない", _stage_make_count,
			"あり" if scene_set else "なし"]
	remove_child(title)
	title.queue_free()
	return back_ok and enabled and _stage_make_count == 1 and scene_set


## 編集画面を新しく作り直す（「もどる」を押しても、タイトルへは移らないようにする）。
func _new_maker() -> void:
	if _maker != null:
		remove_child(_maker)
		_maker.queue_free()
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.back_selected.connect(func() -> void: _back_count += 1)
	add_child(_maker)
	move_child(_maker, 0)


func _placed_starts() -> int:
	return _maker.data.player_starts.size() - _maker.data.player_starts.count(StageEdit.NO_CELL)


## ドラッグを調べる行で、part が置いてあるマスの数。
func _count_row(part: StageEdit.Part) -> int:
	var total: int = 0
	for col: int in range(1, Constants.STAGE_COLS - 1):
		if StageEdit.part_at(_maker.data, Vector2i(col, DRAG_ROW)) == part:
			total += 1
	return total


func _click(cell: Vector2i, button: MouseButton) -> void:
	var point: Vector2 = _maker.cell_to_screen(cell)
	await _send_button(point, button, true)
	await _send_button(point, button, false)


## from で押し、1回の動きで to まで動かして離す（間のマスが飛ばないことを確かめるため、途中は送らない）。
func _drag(from: Vector2i, to: Vector2i, button: MouseButton) -> void:
	await _send_button(_maker.cell_to_screen(from), button, true)
	await _move(to, _mask_of(button))
	await _send_button(_maker.cell_to_screen(to), button, false)


func _move(cell: Vector2i, mask: int = 0) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = _to_window(_maker.cell_to_screen(cell))
	event.global_position = event.position
	event.button_mask = mask as MouseButtonMask
	Input.parse_input_event(event)
	await _wait()


func _send_button(screen_position: Vector2, button: MouseButton, pressed: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = _to_window(screen_position)
	event.global_position = event.position
	event.button_index = button
	event.pressed = pressed
	event.button_mask = (_mask_of(button) if pressed else 0) as MouseButtonMask
	Input.parse_input_event(event)
	await _wait()


func _press_key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		await _wait()


static func _mask_of(button: MouseButton) -> int:
	return MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT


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
	_fit_panel()


## 結果の欄を、文字の大きさに合わせる。
func _fit_panel() -> void:
	_label.reset_size()
	_panel.size = _label.get_minimum_size() + Vector2(TEXT_MARGIN * 2.0, 4.0)
