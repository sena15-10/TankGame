class_name StageThumb
extends Control
## ステージを小さくした絵。作ったステージの一覧（MyStages）の行に出す（仕様書 8-2）。
## 名前だけでは、どんなステージだったか思い出せないことがあるため。色は、本編の床・壁・敵と同じものを使う。
## 地形は、1マスを1ドットにした小さな絵を1回だけ作って引きのばす（マスの数だけ四角を描くより軽いため）。
## 敵とスタート位置は、1ドットでは見えないので、1マスより大きな印（敵は四角、スタート位置は丸）を上に描く。

## 印の、中心からふちまでの長さ（マスの数で数える）と、明るいふちの太さ（px。暗い床の上の黒い敵も見えるように付ける）。
const MARK_RADIUS: float = 0.8
const MARK_EDGE_WIDTH: float = 1.0
const MARK_EDGE_COLOR: Color = Color(1.0, 1.0, 1.0, 0.9)

var _data: StageData = null
var _terrain: ImageTexture = null


func _init(data: StageData) -> void:
	_data = data
	_terrain = _make_terrain()
	# 引きのばしても、マスのさかいがぼやけないように。
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_texture_rect(_terrain, Rect2(Vector2.ZERO, size), false)
	var cell_size: float = size.x / float(Constants.STAGE_COLS)
	var radius: float = MARK_RADIUS * cell_size
	for index: int in _data.player_starts.size():
		if _data.player_starts[index] == StageEdit.NO_CELL:
			continue
		var center: Vector2 = _cell_center(_data.player_starts[index], cell_size)
		draw_circle(center, radius + MARK_EDGE_WIDTH, MARK_EDGE_COLOR)
		draw_circle(center, radius, StageMakerOverlay.START_COLORS[index])
	for index: int in _data.enemy_cells.size():
		var center: Vector2 = _cell_center(_data.enemy_cells[index], cell_size)
		var body: Rect2 = Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0)
		draw_rect(body.grow(MARK_EDGE_WIDTH), MARK_EDGE_COLOR)
		draw_rect(body, StageMakerOverlay.enemy_color(_data.enemy_types[index]))


func _cell_center(cell: Vector2i, cell_size: float) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * cell_size


func _make_terrain() -> ImageTexture:
	var image: Image = Image.create(Constants.STAGE_COLS, Constants.STAGE_ROWS, false, Image.FORMAT_RGBA8)
	# 床を選んでいないステージは、本編の 1 面と同じ床。
	image.fill(FloorPainter.AREA_COLORS[clampi(_data.floor_area, 0, FloorPainter.AREA_COLORS.size() - 1)])
	_fill_cells(image, _data.wall_cells,
			WallDarkStyle.TOP_COLOR if WallDarkStyle.uses_dark(_data) else WallPainter.WOOD_TOP_COLOR)
	_fill_cells(image, _data.breakable_cells, WallPainter.BRICK_TOP_COLOR)
	_fill_cells(image, _data.hole_cells, Stage.HOLE_COLOR)
	return ImageTexture.create_from_image(image)


func _fill_cells(image: Image, cells: Array[Vector2i], color: Color) -> void:
	for cell: Vector2i in cells:
		image.set_pixelv(cell, color)
