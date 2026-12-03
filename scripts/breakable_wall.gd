class_name BreakableWall
extends StaticBody2D
## 壊れる壁（1マスぶん）。地雷の爆風にかかると壊れて消える。
## 弾や戦車にとっては普通の壁と同じで、弾は跳ね返り、戦車は通れない。

const FILL_COLOR: Color = Color(0.72, 0.45, 0.25)
const EDGE_COLOR: Color = Color(0.40, 0.24, 0.12)
const EDGE_WIDTH: float = 2.0
const BRICK_LINE_WIDTH: float = 1.0
## 壊れたときの煙（爆発の演出を小さくして使う）の大きさ。
const DEBRIS_SCALE: float = 0.5
const EXPLOSION_SCENE: PackedScene = preload("res://scenes/explosion.tscn")

var _is_broken: bool = false


func _ready() -> void:
	collision_layer = Constants.LAYER_WALL
	collision_mask = 0
	var rectangle: RectangleShape2D = RectangleShape2D.new()
	rectangle.size = Vector2(Constants.TILE_SIZE, Constants.TILE_SIZE)
	($CollisionShape2D as CollisionShape2D).shape = rectangle


## 壊して消す。地雷の爆風から呼ばれる。
func destroy() -> void:
	if _is_broken:
		return
	_is_broken = true
	var debris: Explosion = EXPLOSION_SCENE.instantiate() as Explosion
	debris.position = position
	debris.scale = Vector2.ONE * DEBRIS_SCALE
	get_parent().add_child(debris)
	queue_free()


func _draw() -> void:
	# 普通の壁と見分けられるよう、レンガの模様で描く。
	var half: float = float(Constants.TILE_SIZE) * 0.5
	var rect: Rect2 = Rect2(Vector2(-half, -half), Vector2(half, half) * 2.0)
	draw_rect(rect, EDGE_COLOR)
	draw_rect(rect.grow(-EDGE_WIDTH), FILL_COLOR)
	draw_line(Vector2(-half, 0.0), Vector2(half, 0.0), EDGE_COLOR, BRICK_LINE_WIDTH)
	draw_line(Vector2(0.0, -half), Vector2(0.0, 0.0), EDGE_COLOR, BRICK_LINE_WIDTH)
	draw_line(Vector2(-half * 0.5, 0.0), Vector2(-half * 0.5, half), EDGE_COLOR, BRICK_LINE_WIDTH)
	draw_line(Vector2(half * 0.5, 0.0), Vector2(half * 0.5, half), EDGE_COLOR, BRICK_LINE_WIDTH)
