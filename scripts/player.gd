class_name Player
extends Tank
## 自機。WASD で8方向に動き、砲台は常にマウスカーソルを向く。左クリックで撃ち、右クリックかスペースで地雷を置く。

## 確認用の無敵。true のあいだは、弾や地雷の爆発が当たっても撃破されない。
## 面の最後まで倒れずに確かめるためのもので、エディタから動かしたときだけ game.gd の F2 キーで入れる
## （書き出したゲームでは入らないので、仕様書 4-2 の一撃ルールは変わらない）。
var invincible: bool = false


func _ready() -> void:
	super()
	collision_layer = Constants.LAYER_PLAYER
	# 穴（LAYER_HOLE）もマスクに入れて、戦車が穴で止まるようにする。
	collision_mask = (Constants.LAYER_WALL | Constants.LAYER_ENEMY | Constants.LAYER_BULLET
			| Constants.LAYER_HOLE)


func _physics_process(delta: float) -> void:
	# get_vector は長さを1以下にそろえるので、ななめでも速くならない。
	var direction: Vector2 = Input.get_vector(
			&"move_left", &"move_right", &"move_up", &"move_down")
	move_tank(direction, delta)
	aim_turret_at(get_global_mouse_position())
	update_fire_cooldown(delta)
	# 押しっぱなしでも、射撃の間隔ごとに撃ち続ける。
	if Input.is_action_pressed(&"fire"):
		try_fire()
	if Input.is_action_just_pressed(&"place_mine"):
		try_place_mine()


## 無敵のときは撃破されない。当たった弾は弾の側（自分からぶつかったときは move_tank）で消すので、
## ここでは何もしなくてよい。
func take_hit() -> void:
	if invincible:
		return
	super()
