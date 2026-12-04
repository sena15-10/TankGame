class_name BreakableWall
extends StaticBody2D
## 赤い壁（壊れる壁、1マスぶん。地形の記号は ~）。地雷の爆風にかかると壊れて消える。
## 弾や戦車にとっては普通の壁と同じで、弾は跳ね返り、戦車は通れない。

const FILL_COLOR: Color = Color(0.78, 0.25, 0.20)
const EDGE_COLOR: Color = Color(0.42, 0.10, 0.09)
const EDGE_WIDTH: float = 2.0
const BRICK_LINE_WIDTH: float = 1.0

var _is_broken: bool = false


func _ready() -> void:
	collision_layer = Constants.LAYER_WALL
	collision_mask = 0
	var rectangle: RectangleShape2D = RectangleShape2D.new()
	rectangle.size = Vector2(Constants.TILE_SIZE, Constants.TILE_SIZE)
	($CollisionShape2D as CollisionShape2D).shape = rectangle


## 壊して消す。地雷の爆風から呼ばれる。
func destroy(blast_origin: Vector2 = Vector2.INF) -> void:
	if _is_broken:
		return
	_is_broken = true
	Sfx.play(self, Sfx.WALL_BREAK, 2.0, 0.06)
	Vfx.spawn_wall_debris(get_parent(), global_position, blast_origin)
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
