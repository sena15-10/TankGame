extends Node2D
## タッチで遊ぶときのゲーム中の表示（TouchHud）の確認用。本編（scenes/main.tscn）を、そのまま中で動かす。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す（早送りで数秒）:
## ・始まり: 上の「STAGE・残機・敵・地雷」の列を隠し、「STAGE n」の上に残機を戦車の絵で並べる
## ・戦闘中: 上の列も、残機の絵も、「敵 のこり」も出ていない
## ・敵を倒す: 「敵 のこり」と、のこりの台数を少しだけ出し、しばらくすると消える
## ・ミス: 「MISS」の下に、ミスする前の残機の絵を並べ、1つが消える
## ・一時停止: 上に、隠していた列（STAGE・残機・敵・地雷）を出す
## ・PC: マウスやキーを使ったら、上の列を元のとおり出し、タッチの表示はすべて消える
## タッチかどうかは、画面をさわったときと同じく TouchControls.active で切りかえる。

enum Check { WAITING, OK, NG }

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
## 敵が3台いる面（1台倒しても、のこりが出る）。
const TEST_STAGE: int = 4
const AUTO_TIME_SCALE: float = 4.0
const WAIT_TIMEOUT: float = 6.0
const SETTLE_FRAMES: int = 3
## ミスしてから、減る1つが消え終わるまで待つ時間（ゲームの中の秒）。
const MISS_WAIT: float = 1.0
## 「敵 のこり」が消え終わるまで待つ時間（ゲームの中の秒）。
const TOAST_WAIT: float = 2.0
const LABEL_POSITION: Vector2 = Vector2(8.0, 540.0)

var _main: Node2D = null
var _label: Label = null
var _stage_before: int = 0


func _ready() -> void:
	# 一時停止の間も、確かめ続ける。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_stage_before = GameStart.stage_number
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_label = Label.new()
	_label.position = LABEL_POSITION
	layer.add_child(_label)
	Engine.time_scale = AUTO_TIME_SCALE
	TouchControls.active = true
	GameStart.stage_number = TEST_STAGE
	_main = MAIN_SCENE.instantiate() as Node2D
	add_child(_main)
	await _settle()
	var intro: Check = _result(_check_intro(), "始まり")
	var playing: Check = _result(await _check_playing(), "戦闘中")
	var toast: Check = _result(await _check_toast(), "敵を倒す")
	var paused: Check = _result(await _check_pause(), "一時停止")
	var miss: Check = _result(await _check_miss(), "ミス")
	var pc: Check = _result(await _check_pc(), "PC")
	Engine.time_scale = 1.0
	_label.text = "タッチのゲーム表示の確認: 始まり %s / 戦闘中 %s / 敵を倒す %s / 一時停止 %s / ミス %s / PC %s" % [
			CHECK_PLAIN[intro], CHECK_PLAIN[playing], CHECK_PLAIN[toast], CHECK_PLAIN[paused], CHECK_PLAIN[miss],
			CHECK_PLAIN[pc]]
	print(_label.text)


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	GameStart.stage_number = _stage_before
	TouchControls.active = false


func _check_intro() -> bool:
	var row: Control = _lives_row()
	var icons: int = row.get_child_count() - 1
	var center_y: float = _hud().size.y * 0.5
	var above: bool = row.position.y + row.size.y <= center_y
	var ok: bool = not _status().visible and row.visible and icons == 3 and above
	if not ok:
		print("  始まり: 上の列 %s・残機の絵 %s（%d 台）・STAGE の上 %s" % [_status().visible, row.visible, icons, above])
	return ok


func _check_playing() -> bool:
	if not await _wait_for(_is_playing):
		print("  戦闘中: 面が始まらない")
		return false
	# 確かめている間に敵の弾でミスにならないよう、確認用の無敵（F2）を入れておく。
	await _press_key(KEY_F2)
	var ok: bool = not _status().visible and not _lives_row().visible and not _toast().visible
	if not ok:
		print("  戦闘中: 上の列 %s・残機の絵 %s・敵 のこり %s" % [_status().visible, _lives_row().visible,
				_toast().visible])
	return ok


func _check_toast() -> bool:
	var world: World = _main.get_node("World") as World
	var before: int = world.enemies_left
	world.get_enemies()[0].take_hit()
	await _wait_seconds(0.3)
	var number: String = (_toast().find_children("*", "Label", true, false)[1] as Label).text
	var shown: bool = _toast().visible and number == str(before - 1)
	var band: float = WideFrame.game_rect(get_viewport()).position.x
	var placed: bool = _toast().position.x >= _hud().size.x if band >= _toast().size.x else \
			_toast().get_rect().end.x <= _hud().size.x
	await _wait_seconds(TOAST_WAIT)
	var gone: bool = not _toast().visible
	if not (shown and placed and gone):
		print("  敵を倒す: 出る %s（%s）・場所 %s・消える %s" % [shown, number, placed, gone])
	return shown and placed and gone


func _check_pause() -> bool:
	await _press_key(KEY_ESCAPE)
	var bar: Control = _hud().get_child(2) as Control
	var text: String = (bar.get_child(0) as Label).text
	var shown: bool = get_tree().paused and bar.visible and text.contains("残機") and text.contains("敵") \
			and text.contains("地雷")
	await _press_key(KEY_ESCAPE)
	var resumed: bool = not get_tree().paused and not bar.visible
	if not (shown and resumed):
		print("  一時停止: 出る %s（%s）・閉じたら消える %s" % [shown, text, resumed])
	return shown and resumed


func _check_miss() -> bool:
	await _press_key(KEY_F2)
	var world: World = _main.get_node("World") as World
	world.player.take_hit()
	await _settle()
	var row: Control = _lives_row()
	var icons: int = row.get_child_count() - 1
	var below: bool = row.position.y >= _hud().size.y * 0.5
	await _wait_seconds(MISS_WAIT)
	var last: Control = row.get_child(row.get_child_count() - 1) as Control
	var first: Control = row.get_child(1) as Control
	var lost: bool = is_zero_approx(last.modulate.a) and is_equal_approx(first.modulate.a, 1.0)
	var ok: bool = row.visible and icons == 3 and below and lost and not _status().visible
	if not ok:
		print("  ミス: 残機の絵 %s（%d 台）・MISS の下 %s・1つ消える %s・上の列 %s" % [row.visible, icons, below, lost,
				_status().visible])
	return ok


func _check_pc() -> bool:
	TouchControls.active = false
	await _settle()
	var ok: bool = _status().visible and not _lives_row().visible and not _toast().visible
	if not ok:
		print("  PC: 上の列 %s・残機の絵 %s・敵 のこり %s" % [_status().visible, _lives_row().visible, _toast().visible])
	return ok


func _hud() -> TouchHud:
	return _main.get_node("Hud/TouchHud") as TouchHud


func _lives_row() -> Control:
	return _hud().get_child(0) as Control


func _toast() -> Control:
	return _hud().get_child(1) as Control


func _status() -> Label:
	return _main.get_node("Hud/StatusLabel") as Label


func _is_playing() -> bool:
	var world: World = _main.get_node_or_null("World") as World
	return world != null and world.process_mode != Node.PROCESS_MODE_DISABLED \
			and (_main.get_node("Hud/MessageLabel") as Label).text.is_empty()


func _wait_for(condition: Callable) -> bool:
	var waited: float = 0.0
	while not condition.call():
		if waited > WAIT_TIMEOUT:
			return false
		await get_tree().process_frame
		waited += get_process_delta_time()
	return true


func _wait_seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds, true).timeout


func _press_key(keycode: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = keycode
		event.keycode = keycode
		event.pressed = pressed
		# タッチの「II」ボタンと同じ機器の番号にする（キーを使ったと思って、タッチをやめないように）。
		event.device = TouchControls.PAUSE_KEY_DEVICE
		Input.parse_input_event(event)
	await _settle()


func _settle() -> void:
	for i: int in SETTLE_FRAMES:
		await get_tree().process_frame


func _result(ok: bool, label: String) -> Check:
	if not ok:
		print("  %s: NG" % label)
	return Check.OK if ok else Check.NG
