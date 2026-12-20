class_name RideLockIcon
extends RefCounted
## スペシャルの「乗る戦車をえらぶ」画面で、タッチのとき、まだ乗れない色のマスに描く錠前（RideColorCell が使う）。
## 画像は使わず、図形だけで描く（つる = 上が丸い U の字、本体 = 四角、かぎ穴 = 丸と細い四角）。
## マスの描き方と分けたのは、マスのスクリプトを 200 行の目安に収めるため。

## 本体の大きさ・つるの幅と高さと太さ（px）。高さはつると本体で 33（指で見て分かる 26 px 以上）。
const BODY_SIZE: Vector2 = Vector2(26.0, 20.0)
const SHACKLE_SIZE: Vector2 = Vector2(18.0, 13.0)
const SHACKLE_WIDTH: float = 4.0
## 錠前と、その右に書く字のすきま（px）。
const TEXT_GAP: float = 8.0
const KEYHOLE_RADIUS: float = 3.5
const KEYHOLE_SLOT: Vector2 = Vector2(3.0, 7.0)
const ARC_POINTS: int = 12
## つるの下はしを、本体に少しめりこませる長さ（px）。すきまが見えないように。
const SHACKLE_OVERLAP: float = 1.0


## 錠前ぜんたいの大きさ（幅は本体の幅、高さはつると本体を合わせた高さ）。
static func size() -> Vector2:
	return Vector2(BODY_SIZE.x, SHACKLE_SIZE.y + BODY_SIZE.y)


## canvas の top_left に錠前を color で描く。かぎ穴は hole_color（下の地の色）でぬく。
static func draw(canvas: CanvasItem, top_left: Vector2, color: Color, hole_color: Color) -> void:
	var body: Rect2 = Rect2(top_left + Vector2(0.0, SHACKLE_SIZE.y), BODY_SIZE)
	var radius: float = (SHACKLE_SIZE.x - SHACKLE_WIDTH) * 0.5
	var center: Vector2 = Vector2(body.get_center().x, top_left.y + SHACKLE_WIDTH * 0.5 + radius)
	canvas.draw_arc(center, radius, PI, TAU, ARC_POINTS, color, SHACKLE_WIDTH)
	for side: float in [-radius, radius] as Array[float]:
		canvas.draw_line(center + Vector2(side, 0.0), Vector2(center.x + side, body.position.y + SHACKLE_OVERLAP),
				color, SHACKLE_WIDTH)
	canvas.draw_rect(body, color)
	var hole: Vector2 = body.get_center() - Vector2(0.0, KEYHOLE_RADIUS * 0.5)
	canvas.draw_circle(hole, KEYHOLE_RADIUS, hole_color)
	canvas.draw_rect(Rect2(hole - Vector2(KEYHOLE_SLOT.x * 0.5, 0.0), KEYHOLE_SLOT), hole_color)
