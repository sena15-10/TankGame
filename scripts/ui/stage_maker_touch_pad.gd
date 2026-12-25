class_name StageMakerTouchPad
extends Control
## タッチのステージメイク（仕様書 4-1・8-2）の、十字キーと「置く」「消す」のボタンの絵と場所。
## 指でマスを直接さわると、指でマスが隠れて置きにくいので、わくを十字キーで動かし、「置く」「消す」で決める。
## ふつうの Button にしないのは、押している間ずっと続けて動かし、上の段のボタンを押したら途中で終わらせるため。「置く」を押したまま、
## 別の指で十字キーを押せるよう、指の番号ごとの受け取りは StageMakerTouch がして、ここは絵と場所だけを持つ。
## 場所は StageMakerTouchLayout が決める（左右の帯の広さで変わる）。座標は、ゲームの画面の箱の左上を (0, 0) とする。

enum PadKey { NONE, UP, DOWN, LEFT, RIGHT, PLACE, ERASE }

## 十字キーの向き（マスの数）。
const DIRECTIONS: Dictionary[PadKey, Vector2i] = {
	PadKey.UP: Vector2i.UP, PadKey.DOWN: Vector2i.DOWN, PadKey.LEFT: Vector2i.LEFT, PadKey.RIGHT: Vector2i.RIGHT,
}
const PLACE_TEXT: String = "置く"
const ERASE_TEXT: String = "消す"
## ボタンの色（十字キーは暗い色、「置く」はタイトルと同じ黄色、「消す」は消す印と同じ赤）と、押している間の暗さ。
const ARROW_BACK_COLOR: Color = Color(0.13, 0.14, 0.18, 0.92)
const ARROW_COLOR: Color = Color(0.96, 0.94, 0.88)
const PLACE_COLOR: Color = TouchMenuLook.PRIMARY_COLOR
const PLACE_FONT_COLOR: Color = Color(0.2, 0.1, 0.03)
const ERASE_COLOR: Color = Color(0.72, 0.2, 0.16)
const ERASE_FONT_COLOR: Color = Color(1.0, 0.97, 0.94)
const EDGE_COLOR: Color = Color(0.9, 0.88, 0.8)
const PRESSED_DIM: float = 0.62
const EDGE_WIDTH: int = 2
const CORNER_RADIUS: int = 10
## ボタンどうしのすきま（px）。
const GAP: float = 4.0
## 矢印（三角）の大きさ（ボタンの大きさに対する割合）。
const ARROW_RATIO: float = 0.26
## 「置く」「消す」の文字の大きさ。ボタンが細いとき（帯が狭いとき）は小さいほうにする。
const FONT_SIZE: int = 30
const SMALL_FONT_SIZE: int = 24
const SMALL_WIDTH: float = 100.0

var _rects: Dictionary[PadKey, Rect2] = {}
var _pressed: Dictionary[PadKey, bool] = {}


func _init() -> void:
	name = "TouchPad"
	# 指は StageMakerTouch が受け取る。ここでマウスを止めると、下の「メニュー」などが押せなくなるので、通す。
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## 十字キーを dpad の四角（3×3 に分けて、上下左右の4つを使う）に、「置く」「消す」を place・erase の四角に置く。
func set_layout(dpad: Rect2, place: Rect2, erase: Rect2) -> void:
	var cell: Vector2 = dpad.size / 3.0
	for key: PadKey in DIRECTIONS:
		var at: Vector2 = dpad.position + Vector2(DIRECTIONS[key] + Vector2i.ONE) * cell
		_rects[key] = Rect2(at, cell).grow(-GAP * 0.5)
	_rects[PadKey.PLACE] = place
	_rects[PadKey.ERASE] = erase
	queue_redraw()


## at（この部品の座標）にあるボタン。なければ PadKey.NONE。
func key_at(at: Vector2) -> PadKey:
	for key: PadKey in _rects:
		if _rects[key].has_point(at):
			return key
	return PadKey.NONE


## ボタンの四角（確認用シーンが、そこを押すのに使う）。
func key_rect(key: PadKey) -> Rect2:
	return _rects.get(key, Rect2())


func set_pressed(key: PadKey, pressed: bool) -> void:
	if _pressed.get(key, false) == pressed:
		return
	_pressed[key] = pressed
	queue_redraw()


func release_all() -> void:
	_pressed.clear()
	queue_redraw()


func _draw() -> void:
	for key: PadKey in _rects:
		var rect: Rect2 = _rects[key]
		var color: Color = ARROW_BACK_COLOR
		if key == PadKey.PLACE:
			color = PLACE_COLOR
		elif key == PadKey.ERASE:
			color = ERASE_COLOR
		if _pressed.get(key, false):
			color = Color(color.r * PRESSED_DIM, color.g * PRESSED_DIM, color.b * PRESSED_DIM, color.a)
		var box: StyleBoxFlat = StyleBoxFlat.new()
		box.bg_color = color
		box.border_color = EDGE_COLOR
		box.set_border_width_all(EDGE_WIDTH)
		box.set_corner_radius_all(CORNER_RADIUS)
		draw_style_box(box, rect)
		if DIRECTIONS.has(key):
			_draw_arrow(rect, Vector2(DIRECTIONS[key]))
		else:
			_draw_text(rect, PLACE_TEXT if key == PadKey.PLACE else ERASE_TEXT,
					PLACE_FONT_COLOR if key == PadKey.PLACE else ERASE_FONT_COLOR)


## rect のまん中に、direction を向いた三角を描く。
func _draw_arrow(rect: Rect2, direction: Vector2) -> void:
	var center: Vector2 = rect.get_center()
	var reach: float = minf(rect.size.x, rect.size.y) * ARROW_RATIO
	var side: Vector2 = direction.orthogonal() * reach
	var points: PackedVector2Array = [center + direction * reach, center - direction * reach * 0.6 + side,
			center - direction * reach * 0.6 - side]
	draw_colored_polygon(points, ARROW_COLOR)


func _draw_text(rect: Rect2, text: String, color: Color) -> void:
	var font: Font = get_theme_default_font()
	var font_size: int = FONT_SIZE if rect.size.x >= SMALL_WIDTH else SMALL_FONT_SIZE
	var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	# 文字の位置は、文字の下の線（ベースライン）で決まるので、上と下の出っぱりの差の半分だけずらして真ん中にそろえる。
	var baseline: float = (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5
	draw_string(font, rect.get_center() + Vector2(-text_size.x * 0.5, baseline), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)
