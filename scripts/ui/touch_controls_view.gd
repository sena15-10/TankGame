class_name TouchControlsView
extends Node2D
## タッチの部品（TouchControls）の、置き場所と描き方。左右の帯が広ければ帯の中に、狭ければ画面の端に置く。
## 画面の座標でそのまま描く（CanvasLayer のすぐ下の Node2D なので、WideFrame の合わせ直しを受けない）。

## 左右の帯がこの幅（px）より広ければ、帯をスティックとボタンの場所にする。狭ければ画面の左右の端を使う。
const MIN_BAND_WIDTH: float = 96.0
## 帯が狭いとき、画面の左からこの割合までをスティックの場所にする（その中をさわっても撃たない）。
const NARROW_STICK_RATIO: float = 0.3
## スティックの、指を動かせる半径と、つまみの半径（px）。指が半径の外へ出たら、いちばん倒したことにする。
const STICK_RADIUS: float = 56.0
const STICK_KNOB_RADIUS: float = 24.0
## さわっていないときにスティックを出しておく高さ（画面の高さに対する割合）。地雷ボタンも同じ高さ。
const CONTROL_HEIGHT_RATIO: float = 0.7
## 地雷ボタンと一時停止ボタンの半径、画面の端からのすき間（px）。
const MINE_BUTTON_RADIUS: float = 36.0
const PAUSE_BUTTON_RADIUS: float = 22.0
const BUTTON_MARGIN: float = 12.0
const FILL_COLOR: Color = Color(1.0, 1.0, 1.0, 0.12)
const LINE_COLOR: Color = Color(1.0, 1.0, 1.0, 0.45)
const KNOB_COLOR: Color = Color(1.0, 1.0, 1.0, 0.5)
const LABEL_COLOR: Color = Color(1.0, 1.0, 1.0, 0.85)
const LINE_WIDTH: float = 2.0
const LABEL_FONT_SIZE: int = 16
## 「地雷」の文字を、ボタンの真ん中の高さにそろえるための下げ幅（文字の大きさに対する割合）。
const LABEL_BASELINE_RATIO: float = 0.35
## 一時停止ボタンの「II」の棒の大きさと、2本の中心の間の半分（px）。
const PAUSE_BAR_SIZE: Vector2 = Vector2(4.0, 14.0)
const PAUSE_BAR_OFFSET: float = 5.0
const MINE_LABEL: String = "地雷"
## 丸のふちを描くときの点の数（多いほどなめらか）。
const ARC_POINTS: int = 48

## スティックの指がさわり始めた場所（ここを中心にスティックを出す）と、いまスティックをさわっているか。
## さわっていないときは、決まった場所にスティックを出しておく（どこをさわればよいか分かるように）。
var stick_center: Vector2 = Vector2.ZERO
var stick_held: bool = false


## 左右の帯が広いか（広ければ、帯の中にスティックとボタンを置く）。
func has_wide_bands() -> bool:
	return WideFrame.game_rect(get_viewport()).position.x >= MIN_BAND_WIDTH


## スティックをさわれる所。帯が広ければ左の帯、狭ければ画面の左の端。
func stick_area() -> Rect2:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var width: float = WideFrame.game_rect(get_viewport()).position.x if has_wide_bands() \
			else view.x * NARROW_STICK_RATIO
	return Rect2(0.0, 0.0, width, view.y)


func pause_center() -> Vector2:
	return Vector2.ONE * (BUTTON_MARGIN + PAUSE_BUTTON_RADIUS)


## 地雷ボタンの中心。帯が広ければ右の帯の真ん中、狭ければ画面の右下。
func mine_center() -> Vector2:
	var view: Vector2 = get_viewport().get_visible_rect().size
	if has_wide_bands():
		var game: Rect2 = WideFrame.game_rect(get_viewport())
		return Vector2((game.end.x + view.x) * 0.5, view.y * CONTROL_HEIGHT_RATIO)
	return view - Vector2.ONE * (BUTTON_MARGIN + MINE_BUTTON_RADIUS)


func _draw() -> void:
	var area: Rect2 = stick_area()
	var idle_center: Vector2 = Vector2(area.get_center().x, area.size.y * CONTROL_HEIGHT_RATIO)
	var base: Vector2 = stick_center if stick_held else idle_center
	draw_circle(base, STICK_RADIUS, FILL_COLOR)
	draw_arc(base, STICK_RADIUS, 0.0, TAU, ARC_POINTS, LINE_COLOR, LINE_WIDTH)
	draw_circle(base + TouchControls.move * STICK_RADIUS, STICK_KNOB_RADIUS, KNOB_COLOR)
	var mine: Vector2 = mine_center()
	draw_circle(mine, MINE_BUTTON_RADIUS, FILL_COLOR)
	draw_arc(mine, MINE_BUTTON_RADIUS, 0.0, TAU, ARC_POINTS, LINE_COLOR, LINE_WIDTH)
	var font: Font = ThemeDB.fallback_font
	var label_width: float = MINE_BUTTON_RADIUS * 2.0
	draw_string(font, mine + Vector2(-MINE_BUTTON_RADIUS, LABEL_FONT_SIZE * LABEL_BASELINE_RATIO), MINE_LABEL,
			HORIZONTAL_ALIGNMENT_CENTER, label_width, LABEL_FONT_SIZE, LABEL_COLOR)
	var pause: Vector2 = pause_center()
	draw_circle(pause, PAUSE_BUTTON_RADIUS, FILL_COLOR)
	draw_arc(pause, PAUSE_BUTTON_RADIUS, 0.0, TAU, ARC_POINTS, LINE_COLOR, LINE_WIDTH)
	# 「II」の2本の棒。
	for side: float in [-1.0, 1.0]:
		var bar_center: Vector2 = pause + Vector2(side * PAUSE_BAR_OFFSET, 0.0)
		draw_rect(Rect2(bar_center - PAUSE_BAR_SIZE * 0.5, PAUSE_BAR_SIZE), LABEL_COLOR)
