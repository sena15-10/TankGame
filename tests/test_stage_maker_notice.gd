extends Control
## ステージメイクの「置けない理由の知らせ」と「もどる前の確かめ」の確認用。
## 編集画面を出し、マウスとキーの操作をプログラムから送って、次のことを自動で調べて OK / NG を出す:
## ・上限の知らせ: 敵を上限まで置いたあとにクリックすると、下の行に「敵は 8 台までです」と出る
## ・外周の知らせ: まわりの壁を消そうとする・穴や敵を置こうとすると「まわりの壁は変えられません」と出る。
##   まわりの壁に木の壁を置くときは、出ない（もう置いてあるのと同じため）
## ・重なりの知らせ: スタート位置の上に壁や敵、敵の上に壁を置こうとすると、理由が出る
## ・知らせない: 床に置けたとき、同じものをもう一度置いたとき、何もないマスを消したときは、何も出ない
## ・消える: 理由は、次に置けたときと、しばらくたったときに消えて、操作の説明に戻る
## ・すぐもどる: 何も変えていないときは、Esc ですぐにもどる
## ・確かめる: 作りかけがあるときは、Esc やメニューの「タイトルへもどる」で確かめの窓が出て、まだもどらない。
##   「つづける」ならステージはそのまま残り、「消してもどる」でもどる
## 調べ終わると、新しいステージの編集画面を手でさわれる（「タイトルへもどる」を選んでも、タイトルへは移らない）。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
## 確認に使うマス（新しいステージでは床）。敵は ENEMY_ROW に、1マスおきに並べる。
const ENEMY_ROW: int = 4
const FIRST_COL: int = 3
const COL_STEP: int = 2
const FLOOR_CELL: Vector2i = Vector2i(12, 10)
const EMPTY_CELL: Vector2i = Vector2i(14, 12)
const BORDER_CELL: Vector2i = Vector2i(12, 0)
## 理由が出ている時間を、確認のために短くした値（秒）と、それが消えるのを待つ時間（秒）。
const SHORT_PROBLEM_SECONDS: float = 0.2
const PROBLEM_WAIT_SECONDS: float = 0.5
## 入力を送ってから、画面が受け取るまでに待つフレーム数。
const INPUT_FRAMES: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = [
	"上限の知らせ", "外周の知らせ", "重なりの知らせ", "知らせない", "消える", "すぐもどる", "確かめる",
]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _maker: StageMaker = null
var _hint: StageMakerHint = null
var _dialog: ConfirmationDialog = null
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
	_set_check(0, await _check_limit())
	_set_check(1, await _check_border())
	_set_check(2, await _check_overlap())
	_set_check(3, await _check_silent())
	_set_check(4, await _check_clear())
	_set_check(5, await _check_back_at_once())
	_set_check(6, await _check_back_ask())
	var parts: PackedStringArray = PackedStringArray()
	var failed: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
		if _checks[index] != Check.OK:
			failed.append(CHECK_NAMES[index])
	print("知らせと確かめの確認: " + " / ".join(parts))
	# 調べ終わったら、新しいステージを手でさわれるようにする。結果は1行にまとめて、ステージを隠さない。
	await _new_maker()
	_label.text = ("知らせと確かめの確認: %d 項目すべて OK" % CHECK_NAMES.size() if failed.is_empty()
			else "知らせと確かめの確認: NG（%s）" % "・".join(failed))
	_fit_panel()


func _check_limit() -> bool:
	await _new_maker()
	var limit: int = _maker.max_enemies
	_maker.select_enemy("gray")
	for index: int in limit:
		await _click(_enemy_cell(index), MOUSE_BUTTON_LEFT)
	var before: String = _hint.problem
	await _click(_enemy_cell(limit), MOUSE_BUTTON_LEFT)
	var over: String = _hint.problem
	var over_text: String = _hint.text
	# 上限でも、敵のいるマスの色の置きかえはできるので、理由は出ない（前の理由も消える）。
	_maker.select_enemy("red")
	await _click(_enemy_cell(0), MOUSE_BUTTON_LEFT)
	var recolor: String = _hint.problem
	_notes[0] = "%d 台まで置く →「%s」、次の1台 →「%s」（画面の文字も同じ: %s）、色の置きかえ →「%s」" % [
			limit, before, over, _yes(over_text == over),
			recolor]
	return before.is_empty() and over == StageEditProblem.ENEMY_LIMIT % limit and recolor.is_empty()


func _check_border() -> bool:
	await _new_maker()
	var results: PackedStringArray = PackedStringArray()
	await _click(BORDER_CELL, MOUSE_BUTTON_RIGHT)
	results.append(_hint.problem)
	var shown_text: String = _hint.text
	_hint.clear_problem()
	_maker.select_part(StageEdit.Part.HOLE)
	await _click(BORDER_CELL, MOUSE_BUTTON_LEFT)
	results.append(_hint.problem)
	_hint.clear_problem()
	_maker.select_enemy("blue")
	await _click(BORDER_CELL, MOUSE_BUTTON_LEFT)
	results.append(_hint.problem)
	_hint.clear_problem()
	_maker.select_part(StageEdit.Part.WALL)
	await _click(BORDER_CELL, MOUSE_BUTTON_LEFT)
	var wall_on_border: String = _hint.problem
	var all_border: bool = results.count(StageEditProblem.BORDER) == results.size()
	_notes[1] = "消す・穴・敵 →「%s」、画面の文字「%s」、木の壁を置く →「%s」" % [
			"」「".join(results), shown_text, wall_on_border]
	return all_border and shown_text == StageEditProblem.BORDER and wall_on_border.is_empty()


func _check_overlap() -> bool:
	await _new_maker()
	var start_cell: Vector2i = _maker.data.player_cell
	_maker.select_part(StageEdit.Part.WALL)
	await _click(start_cell, MOUSE_BUTTON_LEFT)
	var wall_on_start: String = _hint.problem
	_hint.clear_problem()
	_maker.select_enemy("gray")
	await _click(start_cell, MOUSE_BUTTON_LEFT)
	var enemy_on_start: String = _hint.problem
	_hint.clear_problem()
	await _click(FLOOR_CELL, MOUSE_BUTTON_LEFT)
	_maker.select_part(StageEdit.Part.HOLE)
	await _click(FLOOR_CELL, MOUSE_BUTTON_LEFT)
	var hole_on_enemy: String = _hint.problem
	_hint.clear_problem()
	_maker.select_part(StageEdit.Part.START_2)
	await _click(FLOOR_CELL, MOUSE_BUTTON_LEFT)
	var start_on_enemy: String = _hint.problem
	_notes[2] = "1P に壁 →「%s」、1P に敵 →「%s」、敵に穴 →「%s」、敵に 2P →「%s」" % [
			wall_on_start, enemy_on_start, hole_on_enemy, start_on_enemy]
	return (wall_on_start == StageEditProblem.ON_START and enemy_on_start == StageEditProblem.ON_START
			and hole_on_enemy == StageEditProblem.ON_ENEMY and start_on_enemy == StageEditProblem.ON_ENEMY)


func _check_silent() -> bool:
	await _new_maker()
	var shown: PackedStringArray = PackedStringArray()
	_maker.select_part(StageEdit.Part.WALL)
	await _click(FLOOR_CELL, MOUSE_BUTTON_LEFT)
	shown.append(_hint.problem)
	await _click(FLOOR_CELL, MOUSE_BUTTON_LEFT)
	shown.append(_hint.problem)
	await _click(EMPTY_CELL, MOUSE_BUTTON_RIGHT)
	shown.append(_hint.problem)
	_maker.select_part(StageEdit.Part.START_1)
	await _click(_maker.data.player_cell, MOUSE_BUTTON_LEFT)
	shown.append(_hint.problem)
	var silent: int = shown.count("")
	_notes[3] = "置けた・同じ壁をもう一度・何もないマスを消す・同じ場所に 1P → 4 回のうち %d 回は何も出ない" % silent
	return silent == shown.size()


func _check_clear() -> bool:
	await _new_maker()
	var hint_text: String = _hint.text
	await _click(BORDER_CELL, MOUSE_BUTTON_RIGHT)
	var shown: bool = _hint.text == StageEditProblem.BORDER
	# 次に置けたら、古い理由はすぐ消える。
	_maker.select_part(StageEdit.Part.WALL)
	await _click(FLOOR_CELL, MOUSE_BUTTON_LEFT)
	var cleared_by_place: bool = _hint.problem.is_empty() and _hint.text == hint_text
	# 何もしなくても、しばらくたつと消える。
	await _click(BORDER_CELL, MOUSE_BUTTON_RIGHT)
	var shown_again: bool = _hint.text == StageEditProblem.BORDER
	await get_tree().create_timer(PROBLEM_WAIT_SECONDS).timeout
	var cleared_by_time: bool = _hint.problem.is_empty() and _hint.text == hint_text
	_notes[4] = "理由が出る: %s、置けたら消える: %s、%.1f 秒たつと消える: %s" % [
			_yes(shown and shown_again), _yes(cleared_by_place), SHORT_PROBLEM_SECONDS, _yes(cleared_by_time)]
	return shown and shown_again and cleared_by_place and cleared_by_time


func _check_back_at_once() -> bool:
	await _new_maker()
	_back_count = 0
	await _press_key(KEY_ESCAPE)
	var by_key: int = _back_count
	# 置けなかっただけ（何も変わっていない）なら、確かめずにもどる。
	await _click(BORDER_CELL, MOUSE_BUTTON_RIGHT)
	await _press_back_button()
	_notes[5] = "何も変えずに Esc → もどる %d 回（確かめの窓は%s）、置けなかっただけで「もどる」→ 合わせて %d 回" % [
			by_key, "出ない" if not _dialog.visible else "出た", _back_count]
	return by_key == 1 and _back_count == 2 and not _dialog.visible


func _check_back_ask() -> bool:
	await _new_maker()
	_back_count = 0
	_maker.select_part(StageEdit.Part.WALL)
	await _click(FLOOR_CELL, MOUSE_BUTTON_LEFT)
	await _press_key(KEY_ESCAPE)
	# 窓が出たとき、はじめに選ばれているのは「つづける」（Enter をうっかり押しても消えないように）。
	var asked: bool = _dialog.visible and _back_count == 0 and _dialog.get_cancel_button().has_focus()
	# 「つづける」: もどらず、ステージはそのまま残る。
	_dialog.get_cancel_button().pressed.emit()
	await _wait()
	var kept: bool = (not _dialog.visible and _back_count == 0
			and StageEdit.part_at(_maker.data, FLOOR_CELL) == StageEdit.Part.WALL)
	# 「もどる」ボタンでも確かめる。「消してもどる」で、もどる。
	await _press_back_button()
	var asked_again: bool = _dialog.visible and _back_count == 0
	_dialog.get_ok_button().pressed.emit()
	await _wait()
	_notes[6] = "壁を置いて Esc → 確かめの窓が%s、「つづける」→ %s、「もどる」ボタン → 窓が%s、「消してもどる」→ もどる %d 回" % [
			"出る" if asked else "出ない", "壁は残る" if kept else "残らない",
			"出る" if asked_again else "出ない", _back_count]
	return asked and kept and asked_again and _back_count == 1


## 編集画面を新しく作り直す（「もどる」でも、タイトルへは移らないようにする）。欄が並び終わるまで待つ。
func _new_maker() -> void:
	if _maker != null:
		remove_child(_maker)
		_maker.queue_free()
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.back_selected.connect(func() -> void: _back_count += 1)
	add_child(_maker)
	# 進み具合に関係なく 12 色を置けるようにする（上限は、はじめの 8 台のまま。色の解放は test_stage_maker_unlock で調べる）。
	_maker.apply_unlocks(StageMakerUnlocks.new(StageMakerUnlocks.EVERY_STAGE, false))
	move_child(_maker, 0)
	_hint = _maker.find_child("HintLabel", true, false) as StageMakerHint
	_hint.problem_seconds = SHORT_PROBLEM_SECONDS if _checks.count(Check.WAITING) > 0 else _hint.problem_seconds
	_dialog = _maker.find_child("BackDialog", true, false) as ConfirmationDialog
	await _wait()


func _enemy_cell(index: int) -> Vector2i:
	return Vector2i(FIRST_COL + index * COL_STEP, ENEMY_ROW)


## メニューの「タイトルへもどる」を選ぶ（メニューの中の項目は、窓の外から押せないので、選ばれた合図を送る）。
func _press_back_button() -> void:
	var menu: StageMakerFileMenu = _maker.find_child("FileMenu", true, false) as StageMakerFileMenu
	menu.get_popup().id_pressed.emit(StageMakerFileMenu.Item.BACK)
	await _wait()


static func _yes(value: bool) -> String:
	return "はい" if value else "いいえ"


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
