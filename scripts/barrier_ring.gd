class_name BarrierRing
extends Node2D
## イージスバリア（「強化あり」の超レア。仕様書 4-8）が残っている間、自機のまわりに出す輪。
## 弾を防ぐと、外へ広がりながら消える（使ったことが、戦っていても分かるように）。

const RADIUS: float = 20.0
const WIDTH: float = 2.5
const POINT_COUNT: int = 32
const COLOR: Color = Color(0.45, 0.95, 1.0, 0.9)
const FILL_COLOR: Color = Color(0.45, 0.95, 1.0, 0.12)
const BREAK_SECONDS: float = 0.35
const BREAK_SCALE: float = 2.0


func _draw() -> void:
	draw_circle(Vector2.ZERO, RADIUS, FILL_COLOR)
	draw_arc(Vector2.ZERO, RADIUS, 0.0, TAU, POINT_COUNT, COLOR, WIDTH, true)


## 防いだときの、割れて消える動き。
func break_away() -> void:
	var tween: Tween = create_tween().set_parallel()
	tween.tween_property(self, ^"scale", Vector2.ONE * BREAK_SCALE, BREAK_SECONDS)
	tween.tween_property(self, ^"modulate:a", 0.0, BREAK_SECONDS)
	tween.chain().tween_callback(queue_free)
