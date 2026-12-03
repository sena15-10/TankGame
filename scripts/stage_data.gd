class_name StageData
extends RefCounted
## テキストから読み込んだ1面分のデータ。座標はマス単位（左上が 0,0）。

var wall_cells: Array[Vector2i] = []
## 壊れる壁（地雷の爆風で壊れる）のマス。
var breakable_cells: Array[Vector2i] = []
var player_cell: Vector2i = Vector2i.ZERO
var gray_cells: Array[Vector2i] = []
var brown_cells: Array[Vector2i] = []


## マスの中心をピクセル座標で返す。
static func cell_to_position(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * float(Constants.TILE_SIZE)
