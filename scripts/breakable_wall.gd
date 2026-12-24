class_name BreakableWall
extends StaticBody2D
## 赤い壁（壊れる壁、1マスぶん。地形の記号は ~）。地雷の爆風にかかると壊れて消える。
## 弾や戦車にとっては普通の壁と同じで、弾は跳ね返り、戦車は通れない。
## 見た目は、となりの木の壁とつなげて立体に見せるため、Stage がまとめて描く（WallPainter）。

## 壊れたときに出す。Wi-Fi で相手の画面でも壊すため（blast_origin は、破片の飛ぶ向きに使う）。
signal broken(blast_origin: Vector2)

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
	broken.emit(blast_origin)
	queue_free()

