class_name PlayerInput
extends RefCounted
## 1人ぶんの操作（移動・照準・射撃・地雷）。自機（Player）は、キーやパッドを直接読まず、毎フレーム
## read() で読みこんだこの中身だけを見て動く。
## 操作を読むところを自機から切りはなしておくのは、人数が増えても自機のスクリプトを同じにしたいのと、
## あとでオンラインにするとき、ネットから届いた操作をこの中身に入れれば、自機をそのまま動かせるようにするため。
##
## 1P はキーボード＋マウス、2P からはゲームパッド（仕様書 8-1）。
## 例: 2人なら、1P は WASD とマウス、2P はつないである1台目のパッドで動かす。

## device がこの値のときは、キーボード＋マウスで動かす。0 以上はゲームパッドの番号。
const KEYBOARD_MOUSE: int = -1
## スティックをこれより小さく倒したときは、倒していないことにする（スティックの小さなぶれで動かないように）。
const STICK_DEADZONE: float = 0.2
## Rトリガーをこれより深く引いたら、撃つ。
const TRIGGER_THRESHOLD: float = 0.5

## どの機器で動かすか（KEYBOARD_MOUSE か、ゲームパッドの番号）。
var device: int = KEYBOARD_MOUSE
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


## player_number 番目の人（1 から）の操作を作る。1P はキーボード＋マウス。2P からは、つないである
## パッドを順に割り当てる（2P は1台目、3P は2台目）。パッドが足りないときも番号だけは割り当てておき、
## あとからパッドをつなげば動かせるようにする（Godot はつないだ順にパッドへ番号を付けるため）。
static func for_player(player_number: int) -> PlayerInput:
	var input: PlayerInput = PlayerInput.new()
	if player_number <= 1:
		input.device = KEYBOARD_MOUSE
		return input
	var pad_index: int = player_number - 2
	var pads: Array[int] = Input.get_connected_joypads()
	input.device = pads[pad_index] if pad_index < pads.size() else pad_index
	return input


## いまの操作を読みこむ。毎フレーム、自機の _physics_process から呼ぶ。
## tank は、マウスで狙うときに、カーソルへの向きを出すのに使う。
func read(tank: Node2D) -> void:
	if device == KEYBOARD_MOUSE:
		_read_keyboard_mouse(tank)
	else:
		_read_gamepad()


func _read_keyboard_mouse(tank: Node2D) -> void:
	# get_vector は長さを1以下にそろえるので、ななめでも速くならない。
	move = Input.get_vector(&"move_left", &"move_right", &"move_up", &"move_down")
	aim_direction = tank.get_global_mouse_position() - tank.global_position
	fire_held = Input.is_action_pressed(&"fire")
	mine_pressed = Input.is_action_just_pressed(&"place_mine")


func _read_gamepad() -> void:
	move = _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	aim_direction = _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
	fire_held = Input.get_joy_axis(device, JOY_AXIS_TRIGGER_RIGHT) > TRIGGER_THRESHOLD
	var mine_button_down: bool = Input.is_joy_button_pressed(device, JOY_BUTTON_A)
	mine_pressed = mine_button_down and not _mine_button_was_down
	_mine_button_was_down = mine_button_down


## スティックの向き（長さ1以下）。STICK_DEADZONE より小さく倒しているときは 0。
func _stick(axis_x: JoyAxis, axis_y: JoyAxis) -> Vector2:
	var value: Vector2 = Vector2(Input.get_joy_axis(device, axis_x), Input.get_joy_axis(device, axis_y))
	if value.length() < STICK_DEADZONE:
		return Vector2.ZERO
	return value.limit_length(1.0)
