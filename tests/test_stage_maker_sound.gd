extends Control
## ステージメイクの効果音（UiSound）の確認用。マウスとキーの操作をプログラムから送って、次のことを自動で調べて OK / NG を出す:
## ・置く・消す: 左クリックで「置いた」、右クリックで「消した」、外周など置けない所は「できない」。
##   ドラッグの途中に置けないマスがまじっても「できない」は鳴らない（速いドラッグ・ゆっくりのドラッグの両方）
## ・キー: 数字キー・X・Tab・Ctrl+Z は「動いた」、F1 は「決めた」、戻せないときの Ctrl+Z は「できない」
## ・テストプレイ: Enter で「決めた」、Esc で「もどる」。敵がいなくて始められないときは「できない」だけ
## ・メニュー: 「メニュー」の「タイトルへもどる」も、確かめの窓の「消してもどる」も「もどる」。
##   開いたメニューを Esc で閉じても「もどる」
## 調べ終わると、そのまま手でさわって音を聞ける。

enum Check { OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
const TEST_SAVE_PATH: String = "user://test_stage_maker_sound_save.cfg"
const KIND_NAMES: Dictionary[UiSound.Kind, String] = {
	UiSound.Kind.MOVE: "動いた", UiSound.Kind.DECIDE: "決めた", UiSound.Kind.BACK: "もどる",
	UiSound.Kind.DENY: "できない", UiSound.Kind.ERASE: "消した", UiSound.Kind.PLACE: "置いた",
}
const CHECK_NAMES: Array[String] = ["置く・消す", "キー", "テストプレイ", "メニュー"]
const CHECK_TEXT: Array[String] = ["OK", "NG"]
const FREE_CELL: Vector2i = Vector2i(15, 4)
const ENEMY_CELL: Vector2i = Vector2i(20, 12)
const BORDER_CELL: Vector2i = Vector2i(0, 5)
## 外周のとなりから外周まで、横へドラッグする。
const DRAG_FROM: Vector2i = Vector2i(3, 5)
## ゆっくり縦へドラッグして、1P のスタート位置 (2, 8) をまたぐ。1マスごとに待つコマ数（「できない」を止める 0.1 秒より長い）。
const SLOW_DRAG_FROM: Vector2i = Vector2i(2, 5)
const SLOW_DRAG_TO: Vector2i = Vector2i(2, 11)
const SLOW_DRAG_FRAMES: int = 12
const INPUT_FRAMES: int = 2
## 「できない」は 0.4 秒に1回までなので、次を確かめる前に空ける時間（秒）。
const DENY_WAIT_SECONDS: float = 0.45
const FONT_SIZE: int = 13

var _maker: StageMaker = null
var _heard: PackedStringArray = []
var _ok: bool = true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiSound.install(get_tree())
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.save_path = TEST_SAVE_PATH
	add_child(_maker)
	await _wait()
	var sound: UiSound = get_tree().root.get_node("UiSound") as UiSound
	sound.sound_played.connect(func(kind: UiSound.Kind) -> void: _heard.append(KIND_NAMES[kind]))
	var results: PackedStringArray = []
	var checks: Array[Callable] = [_check_edit, _check_keys, _check_test_play, _check_menu]
	for index: int in checks.size():
		_ok = true
		await checks[index].call()
		results.append("%s %s" % [CHECK_NAMES[index], CHECK_TEXT[Check.OK if _ok else Check.NG]])
	var label: Label = Label.new()
	label.text = "ステージメイクの効果音の確認: " + " / ".join(results)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	add_child(label)
	print(label.text)


func _check_edit() -> void:
	await _expect("開いただけ", "")
	await _click(FREE_CELL, MOUSE_BUTTON_LEFT)
	await _expect("床に木の壁を置く", "置いた")
	await _click(FREE_CELL, MOUSE_BUTTON_RIGHT)
	await _expect("置いた壁を消す", "消した")
	# 消した音のすぐあとは「できない」を鳴らさない決まりなので、少し空ける。
	await get_tree().create_timer(DENY_WAIT_SECONDS).timeout
	# 外周はもともと木の壁なので、木の壁のままでは「もう同じ物がある」になる。別の部品にしてから置こうとする。
	_maker.select_part(StageEdit.Part.HOLE)
	await _expect("穴を選ぶ", "動いた")
	await _click(BORDER_CELL, MOUSE_BUTTON_LEFT)
	await _expect("外周に置こうとする", "できない")
	await _send_button(DRAG_FROM, MOUSE_BUTTON_LEFT, true)
	for col: int in range(DRAG_FROM.x - 1, BORDER_CELL.x - 1, -1):
		await _move_to(Vector2i(col, DRAG_FROM.y))
	await _send_button(BORDER_CELL, MOUSE_BUTTON_LEFT, false)
	await _wait()
	if _heard.has(KIND_NAMES[UiSound.Kind.DENY]) or not _heard.has(KIND_NAMES[UiSound.Kind.PLACE]):
		_fail("外周までのドラッグ", "・".join(_heard))
	_heard.clear()
	await get_tree().create_timer(DENY_WAIT_SECONDS).timeout
	await _send_button(SLOW_DRAG_FROM, MOUSE_BUTTON_LEFT, true)
	for row: int in range(SLOW_DRAG_FROM.y + 1, SLOW_DRAG_TO.y + 1):
		await _move_to(Vector2i(SLOW_DRAG_FROM.x, row))
		for frame: int in SLOW_DRAG_FRAMES:
			await get_tree().process_frame
	await _send_button(SLOW_DRAG_TO, MOUSE_BUTTON_LEFT, false)
	await _wait()
	if _heard.has(KIND_NAMES[UiSound.Kind.DENY]) or not _heard.has(KIND_NAMES[UiSound.Kind.PLACE]):
		_fail("1P の位置をまたぐ、ゆっくりのドラッグ", "・".join(_heard))
	_heard.clear()


func _check_keys() -> void:
	for key: Key in [KEY_2, KEY_X, KEY_TAB, KEY_TAB]:
		await _press(key)
		await _expect(OS.get_keycode_string(key), "動いた")
	await _press(KEY_F1)
	await _expect("F1（操作の一覧を開く）", "決めた")
	await _press(KEY_ESCAPE)
	await _expect("Esc（操作の一覧を閉じる）", "もどる")
	await _press(KEY_Z, true)
	await _expect("Ctrl+Z", "動いた")
	_maker.open_stage(StageEdit.make_new(), "ためし")
	await _press(KEY_Z, true)
	await _expect("戻せないときの Ctrl+Z", "できない")


func _check_test_play() -> void:
	await _press(KEY_ENTER)
	await _expect("敵がいないときの Enter", "できない")
	_maker.select_enemy("gray")
	await _click(ENEMY_CELL, MOUSE_BUTTON_LEFT)
	await _expect("灰の敵を置く", "置いた")
	await _press(KEY_ENTER)
	await _expect("Enter（テストプレイ）", "決めた")
	await _press(KEY_ESCAPE)
	await _expect("Esc（編集にもどる）", "もどる")


func _check_menu() -> void:
	var file_menu: StageMakerFileMenu = _maker.get_node("%FileMenu") as StageMakerFileMenu
	var popup: PopupMenu = file_menu.get_popup()
	file_menu.show_popup()
	await _wait()
	_heard.clear()
	await _press(KEY_ESCAPE)
	await _expect("開いたメニューを Esc で閉じる", "もどる")
	# いまは置いた物があるので、「タイトルへもどる」を選ぶと確かめの窓が出る。
	popup.id_pressed.emit(StageMakerFileMenu.Item.BACK)
	await _expect("メニューの「タイトルへもどる」", "もどる")
	var dialog: ConfirmationDialog = _maker.get_node("%BackDialog") as ConfirmationDialog
	dialog.get_ok_button().pressed.emit()
	await _expect("確かめの窓の「消してもどる」", "もどる")


## これまでに鳴った音が expected と同じかを見て、次の確認のために空にする。
func _expect(what: String, expected: String) -> void:
	await _wait()
	var heard: String = "・".join(_heard)
	_heard.clear()
	if heard != expected:
		_fail(what, heard)
	if expected == KIND_NAMES[UiSound.Kind.DENY]:
		await get_tree().create_timer(DENY_WAIT_SECONDS).timeout


func _fail(what: String, heard: String) -> void:
	push_error("%s の音がちがう（鳴った音: %s）" % [what, heard])
	_ok = false


func _click(cell: Vector2i, button: MouseButton) -> void:
	await _send_button(cell, button, true)
	await _send_button(cell, button, false)


func _send_button(cell: Vector2i, button: MouseButton, pressed: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.position = _to_window(cell)
	event.global_position = event.position
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	await _wait()


func _move_to(cell: Vector2i) -> void:
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = _to_window(cell)
	event.global_position = event.position
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	Input.parse_input_event(event)
	await _wait()


func _press(key: Key, ctrl: bool = false) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.ctrl_pressed = ctrl
		event.pressed = pressed
		Input.parse_input_event(event)
		await _wait()


func _to_window(cell: Vector2i) -> Vector2:
	return get_viewport().get_final_transform() * _maker.cell_to_screen(cell)


func _wait() -> void:
	for frame: int in INPUT_FRAMES:
		await get_tree().process_frame
