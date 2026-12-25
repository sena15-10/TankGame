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
## 「II」は画面の角に置くので、丸い角のスマホでも欠けないよう、ほかより大きく離す（px）。
const PAUSE_MARGIN: float = 20.0
const FILL_COLOR: Color = Color(1.0, 1.0, 1.0, 0.12)
const LINE_COLOR: Color = Color(1.0, 1.0, 1.0, 0.45)
const KNOB_COLOR: Color = Color(1.0, 1.0, 1.0, 0.5)
const LABEL_COLOR: Color = Color(1.0, 1.0, 1.0, 0.85)
const LINE_WIDTH: float = 2.0
## 地雷ボタンの中の、地雷の絵（ステージに置いた地雷と同じ形と色。mine.gd の BODY_COLOR などと同じ値にする。
## Mine のクラスを直接使わないのは、Player → PlayerInput → TouchControls → ここ → Mine → Tank と参照が輪になるため）。
const MINE_ICON_RADIUS: float = 18.0
const MINE_ICON_OUTLINE: float = 3.0
const MINE_ICON_LAMP_RADIUS: float = 6.0
const MINE_BODY_COLOR: Color = Color(0.95, 0.8, 0.15)
const MINE_OUTLINE_COLOR: Color = Color(0.1, 0.1, 0.1)
const MINE_LAMP_COLOR: Color = Color(0.95, 0.1, 0.1)
## 置ける地雷が 0 のときの色（押しても置けないことが分かるように、灰色にする）。
const MINE_EMPTY_BODY_COLOR: Color = Color(0.55, 0.55, 0.55)
const MINE_EMPTY_LAMP_COLOR: Color = Color(0.35, 0.35, 0.35)
const MINE_EMPTY_FILL_COLOR: Color = Color(0.5, 0.5, 0.5, 0.12)
## 置ける数を出す、右上の赤い丸。
const BADGE_RADIUS: float = 13.0
const BADGE_OFFSET: Vector2 = Vector2(26.0, -26.0)
const BADGE_COLOR: Color = Color(0.85, 0.12, 0.12)
const BADGE_EMPTY_COLOR: Color = Color(0.4, 0.4, 0.4)
const BADGE_EDGE_COLOR: Color = Color(1.0, 1.0, 1.0)
const BADGE_FONT_SIZE: int = 18
## 数字を、丸の真ん中の高さにそろえるための下げ幅（文字の大きさに対する割合）。
const LABEL_BASELINE_RATIO: float = 0.35
## 一時停止ボタンの「II」の棒の大きさと、2本の中心の間の半分（px）。
const PAUSE_BAR_SIZE: Vector2 = Vector2(4.0, 14.0)
const PAUSE_BAR_OFFSET: float = 5.0
## 丸のふちを描くときの点の数（多いほどなめらか）。
const ARC_POINTS: int = 48

## スティックの指がさわり始めた場所（ここを中心にスティックを出す）と、いまスティックをさわっているか。
## さわっていないときは、決まった場所にスティックを出しておく（どこをさわればよいか分かるように）。
var stick_center: Vector2 = Vector2.ZERO
var stick_held: bool = false
## 「II」だけを出すか（自機がもういないとき）。
var pause_only: bool = false


## 左右の帯が広いか（広ければ、帯の中にスティックとボタンを置く）。
func has_wide_bands() -> bool:
	return WideFrame.game_rect(get_viewport()).position.x >= MIN_BAND_WIDTH


## スティックをさわれる所。帯が広ければ左の帯、狭ければ画面の左の端。
func stick_area() -> Rect2:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var width: float = WideFrame.game_rect(get_viewport()).position.x if has_wide_bands() \
			else view.x * NARROW_STICK_RATIO
	return Rect2(0.0, 0.0, width, view.y)


## さわっていないときにスティックを出しておく所。カメラの穴などをよけた残りの、横の真ん中
## （スティックの場所の外へは出さない。出すと、絵の真ん中をさわったのに撃ってしまうため）。
func stick_idle_center() -> Vector2:
	var area: Rect2 = stick_area()
	var left: float = minf(WideFrame.safe_rect(get_viewport()).position.x, area.end.x)
	return Vector2((left + area.end.x) * 0.5, area.size.y * CONTROL_HEIGHT_RATIO)


func pause_center() -> Vector2:
	return WideFrame.safe_rect(get_viewport()).position + Vector2.ONE * (PAUSE_MARGIN + PAUSE_BUTTON_RADIUS)


## 地雷ボタンの中心。帯が広ければ右の帯の真ん中、狭ければ画面の右下。どちらも、カメラの穴などをよける。
func mine_center() -> Vector2:
	var view: Vector2 = get_viewport().get_visible_rect().size
	var safe: Rect2 = WideFrame.safe_rect(get_viewport())
	if has_wide_bands():
		var game: Rect2 = WideFrame.game_rect(get_viewport())
		# よけると帯に入りきらないときは、穴にかかるより、少しゲームの画面にかかるほうを選ぶ。
		return Vector2(minf((game.end.x + safe.end.x) * 0.5, safe.end.x - MINE_BUTTON_RADIUS),
				view.y * CONTROL_HEIGHT_RATIO)
	return safe.end - Vector2.ONE * (BUTTON_MARGIN + MINE_BUTTON_RADIUS)


func _draw() -> void:
	if not pause_only:
		_draw_stick()
		_draw_mine_button(mine_center(), TouchControls.mines_left)
	_draw_pause_button()


func _draw_stick() -> void:
	var base: Vector2 = stick_center if stick_held else stick_idle_center()
	draw_circle(base, STICK_RADIUS, FILL_COLOR)
	draw_arc(base, STICK_RADIUS, 0.0, TAU, ARC_POINTS, LINE_COLOR, LINE_WIDTH)
	draw_circle(base + TouchControls.move * STICK_RADIUS, STICK_KNOB_RADIUS, KNOB_COLOR)


func _draw_pause_button() -> void:
	var pause: Vector2 = pause_center()
	draw_circle(pause, PAUSE_BUTTON_RADIUS, FILL_COLOR)
	draw_arc(pause, PAUSE_BUTTON_RADIUS, 0.0, TAU, ARC_POINTS, LINE_COLOR, LINE_WIDTH)
	# 「II」の2本の棒。
	for side: float in [-1.0, 1.0]:
		var bar_center: Vector2 = pause + Vector2(side * PAUSE_BAR_OFFSET, 0.0)
		draw_rect(Rect2(bar_center - PAUSE_BAR_SIZE * 0.5, PAUSE_BAR_SIZE), LABEL_COLOR)


## 地雷ボタンの絵の色。置ける数が 0 なら灰色、それ以外（数が分からない -1 もふくむ）は、ステージの地雷と同じ黄色。
static func mine_body_color(count: int) -> Color:
	return MINE_EMPTY_BODY_COLOR if count == 0 else MINE_BODY_COLOR


## 地雷ボタン。地雷の絵と、右上に置ける数を描く。置ける数が 0 なら、全部を灰色にする（-1 は数が分からないので出さない）。
func _draw_mine_button(center: Vector2, count: int) -> void:
	var empty: bool = count == 0
	draw_circle(center, MINE_BUTTON_RADIUS, MINE_EMPTY_FILL_COLOR if empty else FILL_COLOR)
	draw_arc(center, MINE_BUTTON_RADIUS, 0.0, TAU, ARC_POINTS, LINE_COLOR, LINE_WIDTH)
	draw_circle(center, MINE_ICON_RADIUS, MINE_OUTLINE_COLOR)
	draw_circle(center, MINE_ICON_RADIUS - MINE_ICON_OUTLINE, mine_body_color(count))
	draw_circle(center, MINE_ICON_LAMP_RADIUS, MINE_EMPTY_LAMP_COLOR if empty else MINE_LAMP_COLOR)
	if count < 0:
		return
	var badge: Vector2 = center + BADGE_OFFSET
	draw_circle(badge, BADGE_RADIUS + LINE_WIDTH, BADGE_EDGE_COLOR)
	draw_circle(badge, BADGE_RADIUS, BADGE_EMPTY_COLOR if empty else BADGE_COLOR)
	draw_string(ThemeDB.fallback_font, badge + Vector2(-BADGE_RADIUS, BADGE_FONT_SIZE * LABEL_BASELINE_RATIO), str(count),
			HORIZONTAL_ALIGNMENT_CENTER, BADGE_RADIUS * 2.0, BADGE_FONT_SIZE, BADGE_EDGE_COLOR)
