class_name Player
extends Tank
## 自機。WASD で8方向に動き、砲台は常にマウスカーソルを向く。左クリックで撃つ。


func _ready() -> void:
	super()
	collision_layer = Constants.LAYER_PLAYER
	collision_mask = Constants.LAYER_WALL | Constants.LAYER_ENEMY | Constants.LAYER_BULLET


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
