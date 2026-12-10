extends Node2D
## 「1人で遊ぶときの 1P は、キーボード＋マウスとゲームパッドの両方で動かせる」の確認用（仕様書 4-1）。
## 始まるとすぐ、パッドの操作をプログラムから送って、次のことを自動で調べて OK / NG を出す:
## ・割り当て: 1人のときの 1P にだけ、1台目のパッドが足される（2人のときは、そのパッドは 2P のもの）
## ・パッドで動く: 左スティックを右へ倒すと右へ進む。少しだけ倒したとき（ぶれ）は進まない
## ・パッドで狙う: 右スティックを倒すと砲台がその向きを向き、離しても向きが残る。エイム線は消える
## ・マウスに戻る: マウスを動かすと砲台がカーソルを向き、エイム線がまた出る
## ・撃つ・地雷: R トリガーで弾が出て、A ボタンで地雷が置ける
## 調べ終わると、自機を WASD＋マウスでも、つないだパッドでも動かせる。

enum Check { WAITING, OK, NG }

const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
## 操作を送るパッドの番号（パッドをつないでいないときに、1P に割り当たる番号）。
const PAD: int = 0
## スティックを倒す量。しっかり倒したときと、ぶれ（PlayerInput.STICK_DEADZONE より小さい）のとき。
const STICK_FULL: float = 1.0
const STICK_NOISE: float = 0.1
## 操作を送ってから、動きを見るまでに待つフレーム数。
const ACT_FRAMES: int = 20
## 進んだとみなす距離（px）と、進んでいないとみなす距離（px）。
const MOVED_DISTANCE: float = 10.0
const STILL_DISTANCE: float = 0.5
## 砲台の向きのずれを、ここまで許す（ラジアン）。
const ANGLE_TOLERANCE: float = 0.05
## マウスに戻るのを調べるときの、カーソルの位置（自機からのずれ, px）。動かす前と、動かしたあと。
const MOUSE_FROM: Vector2 = Vector2(-100.0, 50.0)
const MOUSE_TO: Vector2 = Vector2(-200.0, 0.0)
const FONT_SIZE: int = 15
const TEXT_POSITION: Vector2 = Vector2(8.0, 8.0)
const CHECK_NAMES: Array[String] = ["割り当て", "パッドで動く", "パッドで狙う", "マウスに戻る", "撃つ・地雷"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _player: Player = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []


func _ready() -> void:
	_label = Label.new()
	_label.position = TEXT_POSITION
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	add_child(_label)
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	_player = PLAYER_SCENE.instantiate() as Player
	_player.position = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE),
			float(Constants.STAGE_ROWS * Constants.TILE_SIZE)) / 2.0
	# 本編（World）と同じように、1人のときの 1P の操作を渡す。
	_player.input = PlayerInput.for_player(1, 1)
	add_child(_player)
	_set_check(0, _check_assign())
	_set_check(1, await _check_move())
	_set_check(2, await _check_pad_aim())
	_set_check(3, await _check_mouse_aim())
	_set_check(4, await _check_fire_and_mine())
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	print("1P の操作の確認: " + " / ".join(parts))


func _exit_tree() -> void:
	# 途中で閉じても、送ったパッドの操作が残らないようにする。
	_release_pad()


func _check_assign() -> bool:
	var solo: PlayerInput = PlayerInput.for_player(1, 1)
	var coop_first: PlayerInput = PlayerInput.for_player(1, 2)
	var coop_second: PlayerInput = PlayerInput.for_player(2, 2)
	_notes[0] = "1人の 1P: キーボード＋マウスとパッド %d 番、2人の 1P: パッド%s、2P: パッド %d 番" % [
			solo.extra_pad, "なし" if coop_first.extra_pad == PlayerInput.NO_PAD else "あり", coop_second.device]
	return (solo.device == PlayerInput.KEYBOARD_MOUSE and solo.extra_pad >= 0
			and coop_first.device == PlayerInput.KEYBOARD_MOUSE and coop_first.extra_pad == PlayerInput.NO_PAD
			and coop_second.device >= 0)


func _check_move() -> bool:
	var start: Vector2 = _player.position
	_send_axis(JOY_AXIS_LEFT_X, STICK_NOISE)
	await _wait_frames(ACT_FRAMES)
	var noise_moved: float = _player.position.distance_to(start)
	_send_axis(JOY_AXIS_LEFT_X, STICK_FULL)
	await _wait_frames(ACT_FRAMES)
	var moved: Vector2 = _player.position - start
	_send_axis(JOY_AXIS_LEFT_X, 0.0)
	await _wait_frames(ACT_FRAMES)
	_notes[1] = "少し倒す: %.1f px、右へ倒す: 右へ %.1f px" % [noise_moved, moved.x]
	return noise_moved < STILL_DISTANCE and moved.x > MOVED_DISTANCE and absf(moved.y) < STILL_DISTANCE


func _check_pad_aim() -> bool:
	# 上へ倒す（スティックの上は y がマイナス）。
	_send_axis(JOY_AXIS_RIGHT_Y, -STICK_FULL)
	await _wait_frames(ACT_FRAMES)
	var aimed: bool = _is_turret_facing(Vector2.UP)
	var line_hidden: bool = not _aim_line().visible
	_send_axis(JOY_AXIS_RIGHT_Y, 0.0)
	await _wait_frames(ACT_FRAMES)
	var kept: bool = _is_turret_facing(Vector2.UP)
	_notes[2] = "上へ倒す: %s、離したあと: %s、エイム線: %s" % [
			"上を向く" if aimed else "向かない", "上のまま" if kept else "向きが変わった",
			"消える" if line_hidden else "出たまま"]
	return aimed and kept and line_hidden and not _aim_line().visible


func _check_mouse_aim() -> bool:
	_send_mouse(_player.position + MOUSE_FROM)
	await _wait_frames(ACT_FRAMES)
	_send_mouse(_player.position + MOUSE_TO)
	await _wait_frames(ACT_FRAMES)
	var aimed: bool = _is_turret_facing(MOUSE_TO.normalized())
	var line_shown: bool = _aim_line().visible
	_notes[3] = "マウスを動かす: %s、エイム線: %s" % [
			"カーソルを向く" if aimed else "向かない", "出る" if line_shown else "出ない"]
	return aimed and line_shown


func _check_fire_and_mine() -> bool:
	_send_axis(JOY_AXIS_TRIGGER_RIGHT, STICK_FULL)
	_send_button(JOY_BUTTON_A, true)
	await _wait_frames(ACT_FRAMES)
	var bullets: int = _count(Bullet)
	var mines: int = _count(Mine)
	_release_pad()
	_notes[4] = "R トリガー: 弾 %d 発、A ボタン: 地雷 %d 個" % [bullets, mines]
	# A は押した瞬間だけなので、押しっぱなしでも地雷は 1 個。
	return bullets > 0 and mines == 1


func _is_turret_facing(direction: Vector2) -> bool:
	var turret: Node2D = _player.get_node(^"Turret") as Node2D
	return absf(angle_difference(turret.global_rotation, direction.angle())) < ANGLE_TOLERANCE


func _aim_line() -> AimLine:
	return _player.get_node(^"AimLine") as AimLine


func _count(type: Variant) -> int:
	var total: int = 0
	for child: Node in get_children():
		if is_instance_of(child, type):
			total += 1
	return total


func _send_axis(axis: JoyAxis, value: float) -> void:
	var event: InputEventJoypadMotion = InputEventJoypadMotion.new()
	event.device = PAD
	event.axis = axis
	event.axis_value = value
	Input.parse_input_event(event)


func _send_button(button: JoyButton, pressed: bool) -> void:
	var event: InputEventJoypadButton = InputEventJoypadButton.new()
	event.device = PAD
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)


## カーソルを、ゲームの画面の screen_position へ動かしたことにする。
## マウスの操作はウィンドウの座標で送るので、画面の引きのばし（ウィンドウの大きさとの比）を掛けて直す。
func _send_mouse(screen_position: Vector2) -> void:
	var window_position: Vector2 = get_viewport().get_final_transform() * screen_position
	var event: InputEventMouseMotion = InputEventMouseMotion.new()
	event.position = window_position
	event.global_position = window_position
	Input.parse_input_event(event)


func _release_pad() -> void:
	for axis: JoyAxis in [JOY_AXIS_LEFT_X, JOY_AXIS_RIGHT_Y, JOY_AXIS_TRIGGER_RIGHT]:
		_send_axis(axis, 0.0)
	_send_button(JOY_BUTTON_A, false)


func _wait_frames(frames: int) -> void:
	for frame: int in frames:
		await get_tree().physics_frame


func _set_check(index: int, ok: bool) -> void:
	_checks[index] = Check.OK if ok else Check.NG
	_update_label()


func _update_label() -> void:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("1P の操作の確認（WASD＋マウスでも、パッドでも動かせる）")
	for index: int in CHECK_NAMES.size():
		lines.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	_label.text = "\n".join(lines)
