class_name StageMakerOverlay
extends Node2D
## ステージメイクの編集画面で、ステージの上に重ねて出す印。
## ・スタート位置: 色つきの丸と「1P」などの文字
## ・敵: 本編の開始表示と同じ戦車の絵（StageIntro.TankIcon）。色も本編と同じ
## ・マウスが乗っているマスの枠
## 壁・赤い壁・穴・床は、この下の Stage が本編と同じ描き方で描く。

## スタート位置の印の色（仕様書 8-1: 1P 青緑、2P 桃、3P 金色、4P 紺）。
const START_COLORS: Array[Color] = [
	Color(0.2, 0.75, 0.7), Color(0.95, 0.45, 0.7), Color(0.9, 0.75, 0.2), Color(0.15, 0.2, 0.5),
]
## スタート位置の印（丸）の半径と縁の太さ（px）、文字の大きさと縁の太さ。
const START_RADIUS: float = 12.0
const START_OUTLINE_WIDTH: float = 2.0
const START_OUTLINE_COLOR: Color = Color(0.05, 0.05, 0.05)
const START_FONT_SIZE: int = 13
const START_FONT_OUTLINE: int = 3
## 敵の絵の大きさ（px）。1マス（32px）に収まり、となりのマスの絵とくっつかない大きさ。
const ENEMY_ICON_SIZE: Vector2 = Vector2(26.0, 26.0)
## マウスが乗っているマスに出す枠の色と太さ（px）。
const CURSOR_COLOR: Color = Color(1.0, 1.0, 1.0, 0.9)
const CURSOR_WIDTH: float = 2.0

## マウスが乗っているマス（ステージの外なら StageEdit.NO_CELL）。
var hover_cell: Vector2i = StageEdit.NO_CELL:
	set(value):
		if value != hover_cell:
			hover_cell = value
			queue_redraw()

var _data: StageData = null
var _enemy_icons: Array[Control] = []
## 敵の色は、敵のシーンを作って調べるので、1回調べたら覚えておく（[前の色, 後ろの色]）。
static var _enemy_colors: Dictionary[String, Array] = {}


## 敵の種類の絵を作る（部品の欄のボタンにも同じ絵を使う）。
## gray なら白黒にする（ステージメイクで、まだ使えない色を表すため）。
static func make_enemy_icon(type: String, icon_size: Vector2, gray: bool = false) -> Control:
	if not _enemy_colors.has(type):
		_enemy_colors[type] = [World.get_enemy_color(type), World.get_enemy_rear_color(type)]
	var colors: Array = _enemy_colors[type]
	var front: Color = _to_gray(colors[0] as Color) if gray else colors[0] as Color
	var rear: Color = _to_gray(colors[1] as Color) if gray else colors[1] as Color
	var icon: Control = StageIntro.TankIcon.new(front, rear)
	icon.custom_minimum_size = icon_size
	icon.size = icon_size
	return icon


## 色を、同じ明るさの灰色にする。
static func _to_gray(color: Color) -> Color:
	return Color(color.get_luminance(), color.get_luminance(), color.get_luminance(), color.a)


## data の今の中身に合わせて、印を出し直す。
func show_data(data: StageData) -> void:
	_data = data
	for icon: Control in _enemy_icons:
		remove_child(icon)
		icon.queue_free()
	_enemy_icons.clear()
	for index: int in data.enemy_cells.size():
		var icon: Control = make_enemy_icon(data.enemy_types[index], ENEMY_ICON_SIZE)
		icon.position = StageData.cell_to_position(data.enemy_cells[index]) - ENEMY_ICON_SIZE * 0.5
		add_child(icon)
		_enemy_icons.append(icon)
	queue_redraw()


func _draw() -> void:
	if _data == null:
		return
	var font: Font = ThemeDB.fallback_font
	for index: int in _data.player_starts.size():
		var cell: Vector2i = _data.player_starts[index]
		if cell == StageEdit.NO_CELL:
			continue
		var center: Vector2 = StageData.cell_to_position(cell)
		draw_circle(center, START_RADIUS + START_OUTLINE_WIDTH, START_OUTLINE_COLOR)
		draw_circle(center, START_RADIUS, START_COLORS[index])
		var text: String = "%dP" % (index + 1)
		var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, START_FONT_SIZE)
		# 文字の位置は、文字の下の線（ベースライン）で決まるので、高さの半分から少し上げて真ん中にそろえる。
		var text_position: Vector2 = center + Vector2(-text_size.x / 2.0, font.get_ascent(START_FONT_SIZE) / 2.0 - 1.0)
		draw_string_outline(font, text_position, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
				START_FONT_SIZE, START_FONT_OUTLINE, START_OUTLINE_COLOR)
		draw_string(font, text_position, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, START_FONT_SIZE)
	if hover_cell != StageEdit.NO_CELL:
		var tile: float = float(Constants.TILE_SIZE)
		draw_rect(Rect2(Vector2(hover_cell) * tile, Vector2(tile, tile)), CURSOR_COLOR, false, CURSOR_WIDTH)
