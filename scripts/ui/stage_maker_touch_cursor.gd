class_name StageMakerTouchCursor
extends Node2D
## タッチのステージメイクで、わく（いま選んでいるマス）を目立たせる太い枠（仕様書 4-1）。
## PC のわくは、マウスの矢印のすぐ下にあるので細くても見つかるが、タッチでは指を離した所にわくだけが残るので、
## 黄色の太い枠を外がわに足して、ステージのどこにあっても、ひと目で見つかるようにする。
## 下見・「禁止」の印・消す印は、これまでどおり下の StageMakerOverlay が描く。

## 枠の色（選んでいるものの黄色。StageMakerStyle とそろえる）・太さ・マスからはみ出す幅（px）と、外の黒いふち。
const COLOR: Color = StageMakerStyle.SELECTED_EDGE_COLOR
const WIDTH: float = 4.0
const OUTSET: float = 4.0
const EDGE_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const EDGE_WIDTH: float = 8.0

var _overlay: StageMakerOverlay = null
var _shown_cell: Vector2i = StageEdit.NO_CELL


func _init(overlay: StageMakerOverlay) -> void:
	name = "TouchCursor"
	_overlay = overlay


func _process(_delta: float) -> void:
	if _overlay.hover_cell != _shown_cell:
		_shown_cell = _overlay.hover_cell
		queue_redraw()


func _draw() -> void:
	if _shown_cell == StageEdit.NO_CELL:
		return
	var tile: float = float(Constants.TILE_SIZE)
	var rect: Rect2 = Rect2(Vector2(_shown_cell) * tile, Vector2(tile, tile)).grow(OUTSET)
	draw_rect(rect, EDGE_COLOR, false, EDGE_WIDTH)
	draw_rect(rect, COLOR, false, WIDTH)
