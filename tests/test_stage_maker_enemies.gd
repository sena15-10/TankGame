extends Control
## ステージメイクで敵を置く機能（仕様書 8-2）の確認用。編集画面を出し、マウスの操作をプログラムから送って、
## 次のことを自動で調べて OK / NG を出す:
## ・置く: 12色の敵を、左クリックでそれぞれ置ける（置いた順に、本編と同じ StageData に入る）
## ・消す: 右クリックで消える
## ・色の置きかえ: 青の上に赤を置くと赤になり、台数は変わらない
## ・上限: はじめの上限（8台）の次は置けない。1台消すと、また置ける。ドラッグでも上限で止まる。
##   上限を 12 台にすると 12 台まで置けて、13 台目は置けない
## ・重ならない: スタート位置のマスに敵は置けない。敵のマスにスタート位置は置けない。外周の壁の上にも置けない
## ・壁で消えない: 壁のドラッグで敵は残る。敵を壁のマスに置くと、そこは床になる
## ・欄と台数: 「敵」のボタンで開く一覧から敵が選べる。部品を選ぶと敵の選択は外れる。台数の表示が合っていて、上限で赤くなる
## 調べ終わると、新しいステージの編集画面を手でさわれる（上限は 8 台。「もどる」を押しても、タイトルへは移らない）。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
## 確認に使うマス。敵を並べる行（新しいステージでは床）と、始まりの列。1マスおきに並べる。
const ROW: int = 4
const SECOND_ROW: int = 10
const FIRST_COL: int = 2
const COL_STEP: int = 2
## ドラッグを調べる行と、始まり・終わりの列（間は 10 マスで、はじめの上限の 8 台より多い）。
const DRAG_ROW: int = 13
const DRAG_FROM_COL: int = 5
const DRAG_TO_COL: int = 14
## 入力を送ってから、画面が受け取るまでに待つフレーム数。
const INPUT_FRAMES: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = ["置く", "消す", "色の置きかえ", "上限", "重ならない", "壁で消えない", "欄と台数"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _maker: StageMaker = null
var _panel: ColorRect = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []
var _types: Array[String] = []


func _ready() -> void:
	# この確認の画面がクリックを受け取ってしまわないよう、マウスは下の編集画面へ通す。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 置けるのは上限の 12 台までなので、前から 12 色を使う（13 色目のピンクからは、この確認では置かない）。
	_types.assign(Constants.ENEMY_LABELS.keys().slice(0, StageEdit.MAX_ENEMIES_FULL))
	_new_maker(StageEdit.MAX_ENEMIES_FULL)
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	await _wait()
	_set_check(0, await _check_place())
	_set_check(1, await _check_erase())
	_set_check(2, await _check_recolor())
	_set_check(3, await _check_limit())
	_set_check(4, await _check_overlap())
	_set_check(5, await _check_walls())
	_set_check(6, await _check_bar())
	var parts: PackedStringArray = PackedStringArray()
	var failed: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
		if _checks[index] != Check.OK:
			failed.append(CHECK_NAMES[index])
	print("敵を置く確認: " + " / ".join(parts))
	# 調べ終わったら、新しいステージを手でさわれるようにする。結果は1行にまとめて、ステージを隠さない。
	_new_maker(StageEdit.MAX_ENEMIES)
	_label.text = ("敵を置く確認: %d 項目すべて OK" % CHECK_NAMES.size() if failed.is_empty()
			else "敵を置く確認: NG（%s）" % "・".join(failed))
	_fit_panel()


## 12色を1台ずつ置く（上限 12 台の編集画面で）。
func _check_place() -> bool:
	var placed: int = 0
	for index: int in _types.size():
		_maker.select_enemy(_types[index])
		await _click(_type_cell(index), MOUSE_BUTTON_LEFT)
		if StageEdit.enemy_at(_maker.data, _type_cell(index)) == _types[index]:
			placed += 1
	var data: StageData = _maker.data
	var in_order: bool = data.enemy_types == _types and data.enemy_cells.size() == _types.size()
	_notes[0] = "%d 色のうち %d 色が置けた・StageData の並びは%s" % [
			_types.size(), placed, "置いた順" if in_order else "合わない"]
	return placed == _types.size() and in_order


## _check_place で置いた 12 台を、右クリックで消す。
func _check_erase() -> bool:
	var erased: int = 0
	for index: int in _types.size():
		await _click(_type_cell(index), MOUSE_BUTTON_RIGHT)
		if StageEdit.enemy_at(_maker.data, _type_cell(index)) == StageEdit.NO_ENEMY:
			erased += 1
	var data: StageData = _maker.data
	_notes[1] = "%d 台のうち %d 台が消えた・残り %d 台" % [_types.size(), erased, data.enemy_cells.size()]
	return erased == _types.size() and data.enemy_cells.is_empty() and data.enemy_types.is_empty()


func _check_recolor() -> bool:
	_new_maker(StageEdit.MAX_ENEMIES)
	var cell: Vector2i = _type_cell(0)
	_maker.select_enemy("blue")
	await _click(cell, MOUSE_BUTTON_LEFT)
	_maker.select_enemy("red")
	await _click(cell, MOUSE_BUTTON_LEFT)
	var type: String = StageEdit.enemy_at(_maker.data, cell)
	var count: int = _maker.data.enemy_cells.size()
	_notes[2] = "青の上に赤 → %s・%d 台" % [Constants.ENEMY_LABELS.get(type, "なし"), count]
	return type == "red" and count == 1


func _check_limit() -> bool:
	_new_maker(StageEdit.MAX_ENEMIES)
	var base: int = StageEdit.MAX_ENEMIES
	_maker.select_enemy("gray")
	for index: int in base + 1:
		await _click(_type_cell(index), MOUSE_BUTTON_LEFT)
	var at_limit: int = _maker.data.enemy_cells.size()
	# 上限のときも、色の置きかえはできること（台数は増えないため）。
	_maker.select_enemy("brown")
	await _click(_type_cell(0), MOUSE_BUTTON_LEFT)
	var recolored: bool = StageEdit.enemy_at(_maker.data, _type_cell(0)) == "brown"
	await _click(_type_cell(0), MOUSE_BUTTON_RIGHT)
	await _click(_type_cell(base), MOUSE_BUTTON_LEFT)
	var after_erase: int = _maker.data.enemy_cells.size()
	var refilled: bool = StageEdit.enemy_at(_maker.data, _type_cell(base)) == "brown"
	# ドラッグ: 10 マスを通っても、上限の台数で止まる。
	_new_maker(StageEdit.MAX_ENEMIES)
	_maker.select_enemy("gray")
	await _drag(Vector2i(DRAG_FROM_COL, DRAG_ROW), Vector2i(DRAG_TO_COL, DRAG_ROW), MOUSE_BUTTON_LEFT)
	var dragged: int = _maker.data.enemy_cells.size()
	# 上限を 12 台にすると、12 台まで置けて、13 台目は置けない。
	var full: int = StageEdit.MAX_ENEMIES_FULL
	_new_maker(full)
	_maker.select_enemy("gray")
	for index: int in full + 1:
		await _click(_type_cell(index), MOUSE_BUTTON_LEFT)
	var at_full: int = _maker.data.enemy_cells.size()
	_notes[3] = "%d 台置く → %d 台（色の置きかえは%s）、1台消して置く → %d 台、%d マスをドラッグ → %d 台、上限 %d で %d 台置く → %d 台" % [
			base + 1, at_limit, "できる" if recolored else "できない", after_erase,
			DRAG_TO_COL - DRAG_FROM_COL + 1, dragged, full, full + 1, at_full]
	return (at_limit == base and recolored and after_erase == base and refilled and dragged == base
			and at_full == full)


func _check_overlap() -> bool:
	_new_maker(StageEdit.MAX_ENEMIES)
	var data: StageData = _maker.data
	var start_cell: Vector2i = data.player_cell
	_maker.select_enemy("gray")
	await _click(start_cell, MOUSE_BUTTON_LEFT)
	var enemy_on_start: bool = not data.enemy_cells.is_empty()
	var enemy_cell: Vector2i = _type_cell(0)
	await _click(enemy_cell, MOUSE_BUTTON_LEFT)
	_maker.select_part(StageEdit.Part.START_2)
	await _click(enemy_cell, MOUSE_BUTTON_LEFT)
	var start_on_enemy: bool = data.player_starts[1] == enemy_cell
	var kept: bool = StageEdit.enemy_at(data, enemy_cell) == "gray" and data.player_cell == start_cell
	# まわり（外周）の壁の上には、敵を置けないこと（外周が開くと、戦車や弾が画面の外へ出るため）。
	var border_cell: Vector2i = Vector2i(FIRST_COL, 0)
	_maker.select_enemy("gray")
	await _click(border_cell, MOUSE_BUTTON_LEFT)
	var on_border: bool = data.enemy_cells.has(border_cell) or not data.wall_cells.has(border_cell)
	_notes[4] = "1P のマスに敵 → %s、敵のマスに 2P → %s、外周の壁に敵 → %s" % [
			"置けた" if enemy_on_start else "置けない", "置けた" if start_on_enemy else "置けない",
			"置けた" if on_border else "置けない"]
	return not enemy_on_start and not start_on_enemy and kept and not on_border


func _check_walls() -> bool:
	_new_maker(StageEdit.MAX_ENEMIES)
	var data: StageData = _maker.data
	var enemy_cell: Vector2i = Vector2i(DRAG_FROM_COL + 2, DRAG_ROW)
	_maker.select_enemy("blue")
	await _click(enemy_cell, MOUSE_BUTTON_LEFT)
	_maker.select_part(StageEdit.Part.WALL)
	await _drag(Vector2i(DRAG_FROM_COL, DRAG_ROW), Vector2i(DRAG_TO_COL, DRAG_ROW), MOUSE_BUTTON_LEFT)
	var kept: bool = StageEdit.enemy_at(data, enemy_cell) == "blue" and data.is_floor(enemy_cell)
	var walls: int = 0
	for col: int in range(DRAG_FROM_COL, DRAG_TO_COL + 1):
		if data.wall_cells.has(Vector2i(col, DRAG_ROW)):
			walls += 1
	# 壁になったマスに敵を置くと、そこは床になる。
	var wall_cell: Vector2i = Vector2i(DRAG_FROM_COL, DRAG_ROW)
	_maker.select_enemy("red")
	await _click(wall_cell, MOUSE_BUTTON_LEFT)
	var on_floor: bool = StageEdit.enemy_at(data, wall_cell) == "red" and data.is_floor(wall_cell)
	_notes[5] = "壁でドラッグ → 敵は%s・壁 %d マス、壁のマスに敵 → %s" % [
			"残る" if kept else "消えた", walls, "床になって敵" if on_floor else "置けない"]
	return kept and walls == DRAG_TO_COL - DRAG_FROM_COL and on_floor


func _check_bar() -> bool:
	_new_maker(StageEdit.MAX_ENEMIES)
	# 作り直した直後は、欄のボタンの位置がまだ決まっていないので、並べ終わるのを待ってからクリックする。
	await _wait()
	var menu: StageMakerEnemyMenu = _maker.find_child("EnemyMenu", true, false) as StageMakerEnemyMenu
	var texts: PackedStringArray = PackedStringArray([menu.text])
	# 「敵」のボタンで一覧を開き、一覧の「青」を押す。
	await _click_control(menu)
	var button: Button = _maker.find_child("EnemyButton_blue", true, false) as Button
	await _click_control(button)
	var picked: bool = _maker.selected_enemy == "blue" and menu.button_pressed and not menu.is_open()
	var nothing_placed: bool = _maker.data.enemy_cells.is_empty()
	await _click(_type_cell(0), MOUSE_BUTTON_LEFT)
	var placed_blue: bool = StageEdit.enemy_at(_maker.data, _type_cell(0)) == "blue"
	texts.append(menu.text)
	var normal_color: Color = menu.get_theme_color(&"font_color")
	for index: int in range(1, StageEdit.MAX_ENEMIES):
		await _click(_type_cell(index), MOUSE_BUTTON_LEFT)
	texts.append(menu.text)
	var full_color: Color = menu.get_theme_color(&"font_color")
	# 壁などの部品を選ぶと、敵の選択は外れること。
	_maker.select_part(StageEdit.Part.WALL)
	var cleared: bool = _maker.selected_enemy == StageEdit.NO_ENEMY and not menu.button_pressed
	var expected: PackedStringArray = PackedStringArray([
			"敵 0/%d" % StageEdit.MAX_ENEMIES, "敵 1/%d" % StageEdit.MAX_ENEMIES,
			"敵 %d/%d" % [StageEdit.MAX_ENEMIES, StageEdit.MAX_ENEMIES]])
	_notes[6] = "「敵」→ 一覧の「青」→ %s、台数の表示 %s、上限で色が%s、部品を選ぶ → 敵の選択は%s" % [
			"青が置けた" if picked and placed_blue else "選べない", "「%s」" % "」「".join(texts),
			"変わる" if full_color != normal_color else "変わらない", "外れる" if cleared else "残る"]
	return (picked and nothing_placed and placed_blue and texts == expected
			and full_color == StageMakerEnemyMenu.COUNT_FULL_COLOR
			and normal_color == StageMakerEnemyMenu.COUNT_COLOR and cleared)


## control の真ん中を左クリックする。
func _click_control(control: Control) -> void:
	var point: Vector2 = control.get_global_rect().get_center()
	await _send_button(point, MOUSE_BUTTON_LEFT, true)
	await _send_button(point, MOUSE_BUTTON_LEFT, false)


## 編集画面を新しく作り直す（「もどる」を押しても、タイトルへは移らないようにする）。
func _new_maker(limit: int) -> void:
	if _maker != null:
		remove_child(_maker)
		_maker.queue_free()
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	add_child(_maker)
	# 進み具合に関係なく 12 色を置けるようにする（色の解放は test_stage_maker_unlock で調べる）。
	# 上限は、開いたときに進み具合から決め直されるので、そのあとで limit にする。
	_maker.apply_unlocks(StageMakerUnlocks.new(StageMakerUnlocks.EVERY_STAGE, false))
	_maker.max_enemies = limit
	move_child(_maker, 0)


## index 番目の確認に使うマス。1行に 12 マスぶん並べ、13 番目からは下の行に並べる。
func _type_cell(index: int) -> Vector2i:
	var per_row: int = _types.size()
	return Vector2i(FIRST_COL + (index % per_row) * COL_STEP, ROW if index < per_row else SECOND_ROW)


func _click(cell: Vector2i, button: MouseButton) -> void:
	var point: Vector2 = _maker.cell_to_screen(cell)
	await _send_button(point, button, true)
	await _send_button(point, button, false)


## from で押し、1回の動きで to まで動かして離す。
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
