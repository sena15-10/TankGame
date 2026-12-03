class_name Explosion
extends Node2D
## 戦車が撃破されたときの爆発。図形だけで描き、終わると自分で消える。

const DURATION: float = 0.5
const MAX_RADIUS: float = 40.0
const CORE_RATIO: float = 0.6
const SHARD_COUNT: int = 10
const SHARD_SIZE: float = 5.0
const SHARD_MIN_DISTANCE: float = 32.0
const SHARD_MAX_DISTANCE: float = 64.0
const OUTER_COLOR: Color = Color(1.0, 0.55, 0.1)
const CORE_COLOR: Color = Color(1.0, 0.92, 0.5)
const SHARD_COLOR: Color = Color(0.2, 0.2, 0.2)

var _elapsed: float = 0.0
var _shard_offsets: PackedVector2Array = PackedVector2Array()


func _ready() -> void:
	for i: int in SHARD_COUNT:
		var angle: float = randf() * TAU
		var distance: float = randf_range(SHARD_MIN_DISTANCE, SHARD_MAX_DISTANCE)
		_shard_offsets.append(Vector2.from_angle(angle) * distance)


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= DURATION:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var progress: float = clampf(_elapsed / DURATION, 0.0, 1.0)
	var alpha: float = 1.0 - progress
	draw_circle(Vector2.ZERO, MAX_RADIUS * progress, Color(OUTER_COLOR, alpha))
	draw_circle(Vector2.ZERO, MAX_RADIUS * CORE_RATIO * progress, Color(CORE_COLOR, alpha))
	var shard_size: Vector2 = Vector2(SHARD_SIZE, SHARD_SIZE)
	for offset: Vector2 in _shard_offsets:
		draw_rect(Rect2(offset * progress - shard_size * 0.5, shard_size), Color(SHARD_COLOR, alpha))
