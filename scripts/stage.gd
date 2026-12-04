class_name Stage
extends Node2D
## 床・木の壁・穴を図形で描き、木の壁と穴の当たり判定を作る。
## 穴は戦車だけが止まり、弾は通り抜ける（穴だけ別のレイヤーにしてある）。
## 赤い壁は1マスずつ壊れるので、World が BreakableWall として別に置く。

const FLOOR_COLOR: Color = Color(0.80, 0.72, 0.56)
const GRID_COLOR: Color = Color(0.0, 0.0, 0.0, 0.06)
const WALL_COLOR: Color = Color(0.30, 0.36, 0.44)
const WALL_EDGE_COLOR: Color = Color(0.18, 0.22, 0.28)
const WALL_EDGE_WIDTH: float = 2.0
## 穴は、床の上の暗い丸（●）で「くぼみ」に見せる。1マスに1つ描く。
const HOLE_COLOR: Color = Color(0.10, 0.09, 0.08)
const HOLE_EDGE_COLOR: Color = Color(0.36, 0.31, 0.24)
## 丸の半径（px）。マス（32px）より少し小さくして、となりの穴とつながって見えないようにする。
const HOLE_RADIUS: float = 13.0
const HOLE_EDGE_WIDTH: float = 2.5

var _wall_cells: Array[Vector2i] = []
var _hole_cells: Array[Vector2i] = []


## StageData から壁と穴を作り直す。
func build(data: StageData) -> void:
	_wall_cells = data.wall_cells.duplicate()
	_hole_cells = data.hole_cells.duplicate()
	_rebuild_body($Walls as StaticBody2D, Constants.LAYER_WALL, _wall_cells)
	# 弾のマスクには穴のレイヤーを入れていないので、弾は穴の上を通り抜ける。
	_rebuild_body($Holes as StaticBody2D, Constants.LAYER_HOLE, _hole_cells)
	queue_redraw()


## body の当たり判定を作り直す。cells をまとめた長方形ごとに、形を1つずつ置く。
## 穴も丸ではなくマスの四角にする（丸だと、穴の列に沿って動く戦車が引っかかるため）。
func _rebuild_body(body: StaticBody2D, layer: int, cells: Array[Vector2i]) -> void:
	body.collision_layer = layer
	body.collision_mask = 0
	for child: Node in body.get_children():
		body.remove_child(child)
		child.queue_free()

	var tile: float = float(Constants.TILE_SIZE)
	for rect: Rect2i in merge_wall_cells(cells):
		var shape: RectangleShape2D = RectangleShape2D.new()
		shape.size = Vector2(rect.size) * tile
		var collision: CollisionShape2D = CollisionShape2D.new()
		collision.shape = shape
		collision.position = (Vector2(rect.position) + Vector2(rect.size) * 0.5) * tile
		body.add_child(collision)


## となり合う壁マスを大きな長方形にまとめる（当たり判定の継ぎ目を減らすため）。
static func merge_wall_cells(cells: Array[Vector2i]) -> Array[Rect2i]:
	var occupied: Dictionary[Vector2i, bool] = {}
	for cell: Vector2i in cells:
		occupied[cell] = true

	# 横に連続する壁を1本にまとめる。
	var runs: Array[Rect2i] = []
	for row: int in Constants.STAGE_ROWS:
		var col: int = 0
		while col < Constants.STAGE_COLS:
			if not occupied.has(Vector2i(col, row)):
				col += 1
				continue
			var start: int = col
			while col < Constants.STAGE_COLS and occupied.has(Vector2i(col, row)):
				col += 1
			runs.append(Rect2i(start, row, col - start, 1))

	# 同じ位置・同じ幅で上下に続くものを縦にまとめる。
	var merged: Array[Rect2i] = []
	var last_index: Dictionary[Vector2i, int] = {}
	for run: Rect2i in runs:
		var key: Vector2i = Vector2i(run.position.x, run.size.x)
		if last_index.has(key):
			var index: int = last_index[key]
			var previous: Rect2i = merged[index]
			if previous.end.y == run.position.y:
				previous.size.y += 1
				merged[index] = previous
				continue
		last_index[key] = merged.size()
		merged.append(run)
	return merged


func _draw() -> void:
	var tile: float = float(Constants.TILE_SIZE)
	var stage_size: Vector2 = Vector2(Constants.STAGE_COLS, Constants.STAGE_ROWS) * tile
	draw_rect(Rect2(Vector2.ZERO, stage_size), FLOOR_COLOR)
	for col: int in range(1, Constants.STAGE_COLS):
		draw_line(Vector2(col * tile, 0.0), Vector2(col * tile, stage_size.y), GRID_COLOR)
	for row: int in range(1, Constants.STAGE_ROWS):
		draw_line(Vector2(0.0, row * tile), Vector2(stage_size.x, row * tile), GRID_COLOR)
	for cell: Vector2i in _hole_cells:
		var hole_center: Vector2 = StageData.cell_to_position(cell)
		draw_circle(hole_center, HOLE_RADIUS, HOLE_EDGE_COLOR, true, -1.0, true)
		draw_circle(hole_center, HOLE_RADIUS - HOLE_EDGE_WIDTH, HOLE_COLOR, true, -1.0, true)
	for cell: Vector2i in _wall_cells:
		var cell_rect: Rect2 = Rect2(Vector2(cell) * tile, Vector2(tile, tile))
		draw_rect(cell_rect, WALL_EDGE_COLOR)
		draw_rect(cell_rect.grow(-WALL_EDGE_WIDTH), WALL_COLOR)
