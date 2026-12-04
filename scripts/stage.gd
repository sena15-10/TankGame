class_name Stage
extends Node2D
## 床・木の壁・穴を図形で描き、木の壁の当たり判定を作る。
## 赤い壁は1マスずつ壊れるので、World が BreakableWall として別に置く。

const FLOOR_COLOR: Color = Color(0.80, 0.72, 0.56)
const GRID_COLOR: Color = Color(0.0, 0.0, 0.0, 0.06)
const WALL_COLOR: Color = Color(0.30, 0.36, 0.44)
const WALL_EDGE_COLOR: Color = Color(0.18, 0.22, 0.28)
const WALL_EDGE_WIDTH: float = 2.0
## 穴は、床より暗い色で「くぼみ」に見せる。
const HOLE_COLOR: Color = Color(0.10, 0.09, 0.08)
const HOLE_EDGE_COLOR: Color = Color(0.36, 0.31, 0.24)
const HOLE_EDGE_WIDTH: float = 3.0

var _wall_cells: Array[Vector2i] = []
var _hole_cells: Array[Vector2i] = []


## StageData から壁と穴を作り直す。穴は今は見た目だけで、当たり判定は後で足す。
func build(data: StageData) -> void:
	var walls: StaticBody2D = $Walls
	walls.collision_layer = Constants.LAYER_WALL
	walls.collision_mask = 0
	for child: Node in walls.get_children():
		walls.remove_child(child)
		child.queue_free()

	_wall_cells = data.wall_cells.duplicate()
	_hole_cells = data.hole_cells.duplicate()
	var tile: float = float(Constants.TILE_SIZE)
	for rect: Rect2i in merge_wall_cells(_wall_cells):
		var shape: RectangleShape2D = RectangleShape2D.new()
		shape.size = Vector2(rect.size) * tile
		var collision: CollisionShape2D = CollisionShape2D.new()
		collision.shape = shape
		collision.position = (Vector2(rect.position) + Vector2(rect.size) * 0.5) * tile
		walls.add_child(collision)
	queue_redraw()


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
		var hole_rect: Rect2 = Rect2(Vector2(cell) * tile, Vector2(tile, tile))
		draw_rect(hole_rect, HOLE_EDGE_COLOR)
		draw_rect(hole_rect.grow(-HOLE_EDGE_WIDTH), HOLE_COLOR)
	for cell: Vector2i in _wall_cells:
		var cell_rect: Rect2 = Rect2(Vector2(cell) * tile, Vector2(tile, tile))
		draw_rect(cell_rect, WALL_EDGE_COLOR)
		draw_rect(cell_rect.grow(-WALL_EDGE_WIDTH), WALL_COLOR)
