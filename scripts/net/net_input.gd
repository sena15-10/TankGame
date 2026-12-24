class_name NetInput
extends PlayerInput
## Wi-Fi で届いた 2P の操作。ホストの 2P の自機に入れると、ふつうの自機と同じように動く（Player.input）。
## 「撃つ」「地雷」は、押した回数で受け取る。押した一瞬だけを送ると、その1通が届かなかったときに消えてしまうため。
## 例: 地雷の回数が 3 → 4 になったら1個置く。1通とんで 3 → 4 が次の通信で分かっても、同じく1個置く。

## 撃つ間隔などで撃てなかった1発を、覚えておく時間（秒）。古い1発が、あとから急に出ないように短くする。
const SHOT_KEEP_SECONDS: float = 0.3
## これだけ操作が届かなければ、止まる（通信が切れかけのとき、走り続けないように）。
const SILENCE_SECONDS: float = 0.5

var _move: Vector2 = Vector2.ZERO
var _aim: Vector2 = Vector2.ZERO
var _held: bool = false
var _fire_count: int = 0
var _mine_count: int = 0
var _shot_left: float = 0.0
var _mine_waiting: bool = false
var _silence: float = 0.0


## 届いた操作を入れる。値はそのまま信じない（こわれた値や、速すぎる動きにならないように）。
func receive(new_move: Vector2, new_aim: Vector2, held: bool, fire_count: int, mine_count: int) -> void:
	if not new_move.is_finite() or not new_aim.is_finite():
		return
	_silence = 0.0
	_move = new_move.limit_length(1.0)
	_aim = new_aim
	_held = held
	if fire_count > _fire_count:
		_shot_left = SHOT_KEEP_SECONDS
	if mine_count > _mine_count:
		_mine_waiting = true
	_fire_count = maxi(_fire_count, fire_count)
	_mine_count = maxi(_mine_count, mine_count)


func is_aiming_with_mouse() -> bool:
	return false


func read(tank: Node2D) -> void:
	var delta: float = tank.get_physics_process_delta_time()
	_silence += delta
	var silent: bool = _silence > SILENCE_SECONDS
	move = Vector2.ZERO if silent else _move
	aim_direction = _aim
	fire_held = (_held and not silent) or _shot_left > 0.0
	_shot_left = maxf(_shot_left - delta, 0.0)
	# 撃てるときに「撃つ」を渡したら、その1発は使い終わり。
	if fire_held and tank is Tank and (tank as Tank).can_fire():
		_shot_left = 0.0
	mine_pressed = _mine_waiting
	_mine_waiting = false
