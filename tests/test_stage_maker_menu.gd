extends Control
## ステージメイクの「敵」のボタンと、押すと開く敵の色の一覧の確認用。
## 編集画面を出し、マウスとキーの操作をプログラムから送って、次のことを自動で調べて OK / NG を出す:
## ・隠れている: はじめは一覧が出ていない。欄は1行で、ステージの下の端より下にある
## ・開く: 「敵」のボタンで一覧が開く。12色が並び、画面からはみ出さず、欄のすぐ上に出る。E キーでも開く
## ・選ぶと閉じる: 一覧の色を押すと閉じて、その色が置けるようになる。「敵」のボタンの絵も、その色になる
## ・外をクリック: 開いている間にステージをクリックすると、一覧が閉じるだけで、何も置かれない。次のクリックで置ける
## ・Esc: 開いている間の Esc は、一覧が閉じるだけで、タイトルへはもどらない（確かめの窓も出ない）
## ・部品を選ぶ: 開いている間に数字キーで部品を選ぶと、一覧は閉じて、その部品が選ばれる
## ・もう一度押す: 開いている間に「敵」のボタンをもう一度押すと、閉じる。最後に選んだ色が選ばれたままになる
## 調べ終わると、新しいステージの編集画面を手でさわれる（「もどる」を押しても、タイトルへは移らない）。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
## 確認に使うマス（新しいステージでは床）。FAR_CELL は、開いた一覧に隠れない上のほうのマス。
const FAR_CELL: Vector2i = Vector2i(6, 3)
const NEXT_CELL: Vector2i = Vector2i(8, 3)
## 入力を送ってから、画面が受け取るまでに待つフレーム数。
const INPUT_FRAMES: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = [
	"隠れている", "開く", "選ぶと閉じる", "外をクリック", "Esc", "部品を選ぶ", "もう一度押す",
]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _maker: StageMaker = null
var _menu: StageMakerEnemyMenu = null
var _list: Control = null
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
	_set_check(0, await _check_hidden())
	_set_check(1, await _check_open())
	_set_check(2, await _check_pick())
	_set_check(3, await _check_outside())
	_set_check(4, await _check_escape())
	_set_check(5, await _check_part())
	_set_check(6, await _check_toggle())
	var parts: PackedStringArray = PackedStringArray()
	var failed: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
		if _checks[index] != Check.OK:
			failed.append(CHECK_NAMES[index])
	print("敵の一覧の確認: " + " / ".join(parts))
	# 調べ終わったら、新しいステージを手でさわれるようにする。結果は1行にまとめて、ステージを隠さない。
	await _new_maker()
	_label.text = ("敵の一覧の確認: %d 項目すべて OK" % CHECK_NAMES.size() if failed.is_empty()
			else "敵の一覧の確認: NG（%s）" % "・".join(failed))
	_fit_panel()


func _check_hidden() -> bool:
	await _new_maker()
	var not_shown: bool = not _menu.is_open() and not _list.is_visible_in_tree()
	# 欄は、ステージの下の端（いちばん下の段のマスの下）より下にあること（ステージに重ならない）。
	var stage_bottom: float = _maker.cell_to_screen(Vector2i(0, Constants.STAGE_ROWS - 1)).y
	var menu_top: float = _menu.get_global_rect().position.y
	var row: Control = _menu.get_parent() as Control
	var screen: Rect2 = get_viewport_rect()
	var fits: bool = screen.encloses(row.get_global_rect())
	_notes[0] = "一覧は%s、欄の上の端 %.0f px はステージのいちばん下の段の中心 %.0f px より下、欄は画面に%s" % [
			"出ていない" if not_shown else "出ている", menu_top, stage_bottom, "収まる" if fits else "収まらない"]
	return not_shown and menu_top > stage_bottom and fits


func _check_open() -> bool:
	await _new_maker()
	await _click_control(_menu)
	var opened: bool = _menu.is_open() and _list.is_visible_in_tree()
	var items: int = 0
	for type: String in Constants.ENEMY_LABELS:
		var item: Button = _item(type)
		if item != null and item.is_visible_in_tree() and get_viewport_rect().encloses(item.get_global_rect()):
			items += 1
	var rect: Rect2 = _list.get_global_rect()
	var above: bool = rect.end.y <= _menu.get_global_rect().position.y
	# ボタンを押しただけでも、最後に選んだ色（はじめは灰）が選ばれる。
	var first_type: String = _maker.selected_enemy
	await _click_control(_menu)
	var closed: bool = not _menu.is_open()
	await _press_key(KEY_E)
	var by_key: bool = _menu.is_open()
	_notes[1] = "「敵」を押す → 一覧が%s・画面の中の色 %d 個・欄の%s、選ばれる色は「%s」、E キー → %s" % [
			"開く" if opened else "開かない", items, "上" if above else "上ではない",
			Constants.ENEMY_LABELS.get(first_type, "なし"), "開く" if by_key else "開かない"]
	return (opened and items == Constants.ENEMY_LABELS.size() and above and closed and by_key
			and first_type == Constants.ENEMY_LABELS.keys()[0])


func _check_pick() -> bool:
	await _new_maker()
	await _click_control(_menu)
	await _click_control(_item("red"))
	var closed: bool = not _menu.is_open()
	var picked: bool = _maker.selected_enemy == "red" and _menu.last_type == "red" and _menu.button_pressed
	await _click(FAR_CELL, MOUSE_BUTTON_LEFT)
	var placed: String = StageEdit.enemy_at(_maker.data, FAR_CELL)
	# 次に開いたときは、選んだ色（赤）が押された見た目になっていること。
	await _click_control(_menu)
	var marked: bool = _item("red").button_pressed and not _item("gray").button_pressed
	_notes[2] = "一覧の「赤」→ 一覧は%s・選ばれた色「%s」、床をクリック →「%s」が置かれる、開き直すと赤が%s" % [
			"閉じる" if closed else "開いたまま", Constants.ENEMY_LABELS.get(_maker.selected_enemy, "なし"),
			Constants.ENEMY_LABELS.get(placed, "なし"), "選ばれた見た目" if marked else "選ばれていない"]
	return closed and picked and placed == "red" and marked


func _check_outside() -> bool:
	await _new_maker()
	await _click_control(_menu)
	await _click(FAR_CELL, MOUSE_BUTTON_LEFT)
	var closed: bool = not _menu.is_open()
	var first: int = _maker.data.enemy_cells.size()
	await _click(FAR_CELL, MOUSE_BUTTON_LEFT)
	var second: int = _maker.data.enemy_cells.size()
	# 右クリックでも、閉じるだけで消さないこと。
	await _click_control(_menu)
	await _click(FAR_CELL, MOUSE_BUTTON_RIGHT)
	var kept: bool = not _menu.is_open() and _maker.data.enemy_cells.size() == 1
	_notes[3] = "開いたままステージをクリック → 一覧は%s・敵 %d 台、もう一度クリック → 敵 %d 台、開いたまま右クリック → 敵は%s" % [
			"閉じる" if closed else "開いたまま", first, second, "残る" if kept else "消えた"]
	return closed and first == 0 and second == 1 and kept


func _check_escape() -> bool:
	await _new_maker()
	_back_count = 0
	# 作りかけがある状態にして、確かめの窓も出ないことを見る。
	_maker.select_part(StageEdit.Part.WALL)
	await _click(FAR_CELL, MOUSE_BUTTON_LEFT)
	await _click_control(_menu)
	await _press_key(KEY_ESCAPE)
	var dialog: ConfirmationDialog = _maker.find_child("BackDialog", true, false) as ConfirmationDialog
	var closed: bool = not _menu.is_open()
	var stayed: bool = _back_count == 0 and not dialog.visible
	# 閉じたあとの Esc は、いつもどおり（作りかけがあるので、確かめの窓が出る）。
	await _press_key(KEY_ESCAPE)
	var asked: bool = dialog.visible and _back_count == 0
	dialog.hide()
	_notes[4] = "開いたまま Esc → 一覧は%s・もどる %d 回・確かめの窓は%s、もう一度 Esc → 確かめの窓が%s" % [
			"閉じる" if closed else "開いたまま", _back_count, "出ない" if stayed else "出た",
			"出る" if asked else "出ない"]
	return closed and stayed and asked


func _check_part() -> bool:
	await _new_maker()
	await _click_control(_menu)
	await _press_key(KEY_3)
	var closed: bool = not _menu.is_open()
	var hole: bool = (_maker.selected_part == StageEdit.Part.HOLE and _maker.selected_enemy == StageEdit.NO_ENEMY
			and not _menu.button_pressed)
	await _click(FAR_CELL, MOUSE_BUTTON_LEFT)
	var placed: bool = StageEdit.part_at(_maker.data, FAR_CELL) == StageEdit.Part.HOLE
	_notes[5] = "開いたまま数字キー 3 → 一覧は%s・選ぶ部品は%s、床をクリック → %s" % [
			"閉じる" if closed else "開いたまま", "穴" if hole else "穴ではない", "穴が置かれる" if placed else "置かれない"]
	return closed and hole and placed


func _check_toggle() -> bool:
	await _new_maker()
	await _click_control(_menu)
	await _click_control(_item("blue"))
	_maker.select_part(StageEdit.Part.WALL)
	# 壁を選んだあとで「敵」を2回押す（開く → 閉じる）と、最後に選んだ青に戻っていること。
	await _click_control(_menu)
	var opened: bool = _menu.is_open()
	await _click_control(_menu)
	var closed: bool = not _menu.is_open()
	var back_to_blue: bool = _maker.selected_enemy == "blue" and _menu.button_pressed
	await _click(NEXT_CELL, MOUSE_BUTTON_LEFT)
	var placed: String = StageEdit.enemy_at(_maker.data, NEXT_CELL)
	_notes[6] = "青を選ぶ → 壁を選ぶ →「敵」を2回押す → %s → %s、選ばれる色「%s」、床をクリック →「%s」" % [
			"開く" if opened else "開かない", "閉じる" if closed else "開いたまま",
			Constants.ENEMY_LABELS.get(_maker.selected_enemy, "なし"), Constants.ENEMY_LABELS.get(placed, "なし")]
	return opened and closed and back_to_blue and placed == "blue"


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
	_menu = _maker.find_child("EnemyMenu", true, false) as StageMakerEnemyMenu
	_list = _maker.find_child("EnemyPanel", true, false) as Control
	await _wait()


func _item(type: String) -> Button:
	return _maker.find_child("EnemyButton_%s" % type, true, false) as Button


## control の真ん中を左クリックする。
func _click_control(control: Control) -> void:
	var point: Vector2 = control.get_global_rect().get_center()
	await _send_button(point, MOUSE_BUTTON_LEFT, true)
	await _send_button(point, MOUSE_BUTTON_LEFT, false)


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
