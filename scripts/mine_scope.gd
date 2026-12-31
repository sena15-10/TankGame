class_name MineScope
extends Node2D
## マインスコープ（「強化あり」のおまけ。仕様書 4-8）。敵の地雷の爆風が届く広さを、赤い点の円で見せる。

const DOT_COLOR: Color = Color(1.0, 0.25, 0.2, 0.9)
const DOT_SIZE: float = 3.0
## 円の上の、点の間かく（px）。
const DOT_SPACING: float = 9.0

var _dots: PackedVector2Array = PackedVector2Array()


func _init() -> void:
	name = "MineScope"


func _physics_process(_delta: float) -> void:
	var had_dots: bool = not _dots.is_empty()
	_dots.clear()
	for node: Node in get_tree().get_nodes_in_group(Mine.GROUP):
		var mine: Mine = node as Mine
		if mine != null and mine.placed_by_enemy and not mine.is_queued_for_deletion():
			_add_circle(mine.global_position, mine.blast_radius)
	if had_dots or not _dots.is_empty():
		queue_redraw()


func _add_circle(center: Vector2, radius: float) -> void:
	var count: int = roundi(TAU * radius / DOT_SPACING)
	for index: int in count:
		_dots.append(center + Vector2.from_angle(TAU * float(index) / float(count)) * radius)


func _draw() -> void:
	var size: Vector2 = Vector2.ONE * DOT_SIZE
	for dot: Vector2 in _dots:
		draw_rect(Rect2(to_local(dot) - size / 2.0, size), DOT_COLOR)
