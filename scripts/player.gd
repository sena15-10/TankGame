class_name Player
extends Tank
## 自機。WASD で8方向に動く。


func _ready() -> void:
	super()
	collision_layer = Constants.LAYER_PLAYER
	collision_mask = Constants.LAYER_WALL | Constants.LAYER_ENEMY


func _physics_process(delta: float) -> void:
	# get_vector は長さを1以下にそろえるので、ななめでも速くならない。
	var direction: Vector2 = Input.get_vector(
			&"move_left", &"move_right", &"move_up", &"move_down")
	move_tank(direction, delta)
