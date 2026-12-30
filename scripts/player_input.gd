class_name PlayerInput
extends RefCounted
## 1人ぶんの操作（移動・照準・射撃・地雷）。自機（Player）は、キーやパッドを直接読まず、毎フレーム
## read() で読みこんだこの中身だけを見て動く。
## 操作を読むところを自機から切りはなしておくのは、人数が増えても自機のスクリプトを同じにしたいのと、
## あとでオンラインにするとき、ネットから届いた操作をこの中身に入れれば、自機をそのまま動かせるようにするため。
##
## 1P はキーボード＋マウス、2P からはゲームパッド（仕様書 8-1）。スマホなどでは、1P はタッチ（TouchControls）でも動かせる。
## 例: 2人なら、1P は WASD とマウス、2P はつないである1台目のパッドで動かす。
## 1人で遊ぶときの 1P は、キーボード＋マウスと1台目のパッドの両方で動かせる（仕様書 4-1。切りかえはいらない）。
## 例: 右スティックを倒すと砲台がその向きを向き、マウスを動かすとまたカーソルを向く。

## device がこの値のときは、キーボード＋マウスで動かす。0 以上はゲームパッドの番号。
const KEYBOARD_MOUSE: int = -1
## extra_pad がこの値のときは、キーボード＋マウスだけで動かす。
const NO_PAD: int = -1
## スティックをこれより小さく倒したときは、倒していないことにする（スティックの小さなぶれで動かないように）。
const STICK_DEADZONE: float = 0.2
## Rトリガーをこれより深く引いたら、撃つ。
const TRIGGER_THRESHOLD: float = 0.5

## どの機器で動かすか（KEYBOARD_MOUSE か、ゲームパッドの番号）。
var device: int = KEYBOARD_MOUSE
## キーボード＋マウスに足して読むゲームパッドの番号（NO_PAD なら読まない）。1人で遊ぶときの 1P だけが使う。
var extra_pad: int = NO_PAD
## 進む向き（長さ1以下）。
var move: Vector2 = Vector2.ZERO
## 砲台を向ける向き。長さ0のときは、砲台をいまの向きのままにする（右スティックを離したとき）。
var aim_direction: Vector2 = Vector2.ZERO
## 撃つボタンを押している間 true（押しっぱなしで撃ち続ける）。
var fire_held: bool = false
## 地雷のボタンを押したフレームだけ true。
var mine_pressed: bool = false
## 前のフレームに、パッドの地雷のボタン（A）を押していたか。押した瞬間だけを見分けるために使う。
var _mine_button_was_down: bool = false
## キーボード＋マウスとパッドの両方を読むとき、いまマウスで狙っているか。最後に動かしたほうで狙う。
var _aims_with_mouse: bool = true
## 前のフレームのマウスの位置。マウスを動かしたかを見分けるために使う。
var _last_mouse_position: Vector2 = Vector2.INF


## player_number 番目の人（1 から）の操作を作る。1P はキーボード＋マウス。2P からは、つないである
## パッドを順に割り当てる（2P は1台目、3P は2台目）。パッドが足りないときも番号だけは割り当てておき、
## あとからパッドをつなげば動かせるようにする（Godot はつないだ順にパッドへ番号を付けるため）。
## player_count は遊ぶ人数。1人のときだけ、1P に1台目のパッドも足す（2人からは、そのパッドは 2P のもの）。
## 人数を渡さないときは、パッドを足さない（本編の World は、いつも人数を渡す）。
static func for_player(player_number: int, player_count: int = 2) -> PlayerInput:
	var input: PlayerInput = PlayerInput.new()
	if player_number <= 1:
		input.device = KEYBOARD_MOUSE
		if player_count <= 1:
			input.extra_pad = _pad_at(0)
		return input
	input.device = _pad_at(player_number - 2)
	return input


## いま、マウスカーソルで狙っているか。エイム線（カーソルまでの点線）を出すかを決めるのに使う。
## タッチで遊んでいるときは、指を置いている間だけ（線は指までのびる。AimLine）。
func is_aiming_with_mouse() -> bool:
	if device != KEYBOARD_MOUSE:
		return false
	if TouchControls.active:
		return TouchControls.aiming
	return _aims_with_mouse


## いまの操作を読みこむ。毎フレーム、自機の _physics_process から呼ぶ。
## tank は、マウスで狙うときに、カーソルへの向きを出すのに使う。
func read(tank: Node2D) -> void:
	if device != KEYBOARD_MOUSE:
		_read_gamepad(device)
		return
	TouchControls.note_player_read()
	if TouchControls.active:
		_read_touch(tank)
	else:
		_read_keyboard_mouse(tank)
	if extra_pad != NO_PAD:
		_add_gamepad(tank)


func _read_keyboard_mouse(tank: Node2D) -> void:
	# get_vector は長さを1以下にそろえるので、ななめでも速くならない。
	move = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	aim_direction = tank.get_global_mouse_position() - tank.global_position
	fire_held = Input.is_action_pressed(&"fire")
	mine_pressed = Input.is_action_just_pressed(&"place_mine")


## タッチの操作を読む。指を離したら1発だけ撃つので、撃てるときに撃つかを TouchControls にたずねる
## （撃てないフレームに「撃つ」を出すと、その1発が消えてしまうため）。
func _read_touch(tank: Node2D) -> void:
	move = TouchControls.move
	# ねらいは、「撃つ」を受け取る前に読む。受け取るとねらいも終わるので、あとから読むと、さわってすぐ離したとき
	# （1フレームの中で終わったとき）に、砲台が前の向きのまま撃ってしまう。
	if TouchControls.has_aim():
		aim_direction = TouchControls.aim_world(tank.get_viewport()) - tank.global_position
	else:
		aim_direction = Vector2.ZERO
	# Tank の型で受けないのは、Player → PlayerInput → Tank とスクリプトの参照を増やさないため。
	var can_fire_now: bool = tank.has_method(&"can_fire") and bool(tank.call(&"can_fire"))
	fire_held = TouchControls.take_fire(can_fire_now)
	mine_pressed = TouchControls.take_mine()
	if tank.has_method(&"get_mines_available"):
		TouchControls.mines_left = int(tank.call(&"get_mines_available"))


func _read_gamepad(pad: int) -> void:
	move = _stick(pad, JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	aim_direction = _stick(pad, JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	fire_held = Input.get_joy_axis(pad, JOY_AXIS_TRIGGER_RIGHT) > TRIGGER_THRESHOLD
	var mine_button_down: bool = Input.is_joy_button_pressed(pad, JOY_BUTTON_A)
	mine_pressed = mine_button_down and not _mine_button_was_down
	_mine_button_was_down = mine_button_down


## キーボード＋マウスで読んだ操作に、extra_pad のパッドの操作を足す（1人で遊ぶときの 1P）。
## 移動はキーを押していなければスティック、撃つ・地雷はどちらでもよい。狙いは、最後に動かしたほうを使う。
func _add_gamepad(tank: Node2D) -> void:
	var keyboard_move: Vector2 = move
	var mouse_aim: Vector2 = aim_direction
	var mouse_fire: bool = fire_held
	var key_mine: bool = mine_pressed
	_read_gamepad(extra_pad)
	if not keyboard_move.is_zero_approx():
		move = keyboard_move
	fire_held = fire_held or mouse_fire
	mine_pressed = mine_pressed or key_mine
	var mouse_position: Vector2 = tank.get_viewport().get_mouse_position()
	var mouse_moved: bool = (_last_mouse_position != Vector2.INF
			and not mouse_position.is_equal_approx(_last_mouse_position))
	_last_mouse_position = mouse_position
	if not aim_direction.is_zero_approx():
		_aims_with_mouse = false
	elif mouse_moved or mouse_fire:
		_aims_with_mouse = true
	# パッドで狙っていてスティックを離したときは、長さ0のまま（砲台はいまの向きのまま）にする。
	if _aims_with_mouse:
		aim_direction = mouse_aim


## つないであるパッドのうち index 番目（0 から）の番号。足りないときも index をそのまま返しておき、
## あとからパッドをつなげば動かせるようにする。
static func _pad_at(index: int) -> int:
	var pads: Array[int] = Input.get_connected_joypads()
	return pads[index] if index < pads.size() else index


## pad のスティックの向き（長さ1以下）。STICK_DEADZONE より小さく倒しているときは 0。
static func _stick(pad: int, axis_x: JoyAxis, axis_y: JoyAxis) -> Vector2:
	var value: Vector2 = Vector2(Input.get_joy_axis(pad, axis_x), Input.get_joy_axis(pad, axis_y))
	if value.length() < STICK_DEADZONE:
		return Vector2.ZERO
	return value.limit_length(1.0)
