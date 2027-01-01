class_name HudArt
extends RefCounted
## 画面まわり（上の列・開始・クリア・結果）で共通に使う、色と描き方（仕様書 4-3）。
## ななめの文字・帯・戦車や地雷の絵を、どの画面でも同じ見た目にするために、ここにまとめる。

const GOLD: Color = Color(1.0, 0.82, 0.32)
const PALE_GOLD: Color = Color(1.0, 0.95, 0.7)
const INK: Color = Color(0.05, 0.06, 0.11)
const SOFT_TEXT: Color = Color(0.75, 0.8, 0.9)
const RED: Color = Color(0.62, 0.13, 0.12)
## 文字を太くする量（FontVariation）。
const EMBOLDEN: float = 0.9
const TANK_BODY: Texture2D = preload("res://assets/tanks/tank_body.png")
const TANK_TURRET: Texture2D = preload("res://assets/tanks/tank_turret.png")
## 画像の中で、戦車が入っている四角の大きさ（px）。
const TANK_TEXTURE_SIZE: float = 32.0
## 戦車のふち。白いふちは、切り抜きの失敗のように見えるので、戦車と同じ色あいを明るくして使う。
const TANK_EDGE: float = 1.0
const EDGE_LIGHTEN: float = 0.35
## 車体の色も少し明るくする（青やダークレッドが、暗い帯の上で沈んで見えないように）。
const TANK_LIGHTEN: float = 0.14
## 画像の中の、車体と砲身の四角（まん中を 0 とした px）。ふちは、これを少し広げて描く。
const BODY_RECT: Rect2 = Rect2(-13.0, -12.0, 25.0, 24.0)
const BARREL_RECT: Rect2 = Rect2(8.0, -2.5, 8.0, 5.0)

static var _bold: FontVariation = null


## 太い文字。もとの文字は共通のものを使うので、スマホで足した日本語の文字もそのまま出る。
static func bold() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = EMBOLDEN
	return _bold


static func text_width(text: String, font_size: int) -> float:
	return bold().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


## text が width に入る、いちばん大きい文字の大きさ（font_size まで）。
static func fit_size(text: String, font_size: int, width: float) -> int:
	return floori(font_size * minf(width / maxf(text_width(text, font_size), 1.0), 1.0))


## 太い文字を描く。at はベースラインの位置で、align が 0 なら左はし、0.5 ならまん中、1 なら右はし。
## slant は、ななめにする量。outline は、暗いふちの太さ。
static func draw_text(on: CanvasItem, text: String, at: Vector2, font_size: int, color: Color, align: float = 0.0,
		slant: float = 0.0, outline: int = 0) -> void:
	var start: Vector2 = Vector2(at.x - text_width(text, font_size) * align, at.y)
	on.draw_set_transform_matrix(Transform2D(Vector2.RIGHT, Vector2(-slant, 1.0), start))
	if outline > 0:
		on.draw_string_outline(bold(), Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline,
				Color(INK, color.a))
	on.draw_string(bold(), Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
	on.draw_set_transform_matrix(Transform2D.IDENTITY)


## 左右がななめの板（上の列の、字や絵の下地）。上のふちを edge の色で光らせる。
static func draw_plate(on: CanvasItem, rect: Rect2, slant: float, color: Color, edge: Color) -> void:
	var points: PackedVector2Array = [rect.position + Vector2(slant, 0.0), Vector2(rect.end.x + slant, rect.position.y),
			rect.end, Vector2(rect.position.x, rect.end.y)]
	on.draw_colored_polygon(points, color)
	on.draw_line(points[0], points[1], edge, 1.5, true)
	on.draw_line(points[3], points[2], edge.darkened(0.4), 1.5, true)


## ゲームと同じ絵の戦車。side は絵の一辺（px）、facing は砲身の向き。rear は車体の後ろ半分の色（灰＋茶だけちがう）。
static func draw_tank(on: CanvasItem, center: Vector2, side: float, color: Color, rear: Color, facing: float = 0.0) -> void:
	on.draw_set_transform(center, facing, Vector2.ONE * side / TANK_TEXTURE_SIZE)
	var edge: Color = color.lightened(EDGE_LIGHTEN)
	on.draw_rect(BODY_RECT.grow(TANK_EDGE), edge)
	on.draw_rect(BARREL_RECT.grow(TANK_EDGE), edge)
	var half: Vector2 = Vector2.ONE * TANK_TEXTURE_SIZE * 0.5
	on.draw_texture(TANK_BODY, -half, color.lightened(TANK_LIGHTEN))
	if rear != color:
		# 砲身は右向きなので、左半分が車体の後ろ。
		var rear_rect: Rect2 = Rect2(Vector2.ZERO, Vector2(half.x, TANK_TEXTURE_SIZE))
		on.draw_texture_rect_region(TANK_BODY, Rect2(-half, rear_rect.size), rear_rect, rear.lightened(TANK_LIGHTEN))
	on.draw_texture(TANK_TURRET, -half, color.lightened(TANK_LIGHTEN))
	on.draw_set_transform_matrix(Transform2D.IDENTITY)


## 面の呼び方を、[前の字, 番号] に分ける（例: 「STAGE 5」→ [STAGE, 05]、「EX-3」→ [EX, 03]）。
## 番号のない呼び方（作ったステージの名前など）は、空を返す。
static func split_label(label: String) -> PackedStringArray:
	for separator: String in [" ", "-"]:
		var parts: PackedStringArray = label.split(separator)
		if parts.size() == 2 and parts[0] in ["STAGE", "EX"] and parts[1].is_valid_int():
			return PackedStringArray([parts[0], "%02d" % parts[1].to_int()])
	return PackedStringArray()
