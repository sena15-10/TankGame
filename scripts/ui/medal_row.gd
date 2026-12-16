class_name MedalRow
extends Control
## メダル（Medals）を、もらいやすい順に横 1 列に図形で描く。画像を使わず、丸・リボン・星の形だけで描く。
## show_extra が false なら本編の 5 つのメダル（丸い形）、true ならエクストラの 2 つの勲章（とげのある星形）を描く。
## 持っているメダルは色つきで、下にもらった難易度の星（★1〜3）を出す。持っていないメダルは灰色の「？」。
## マウスを重ねると、そのメダルの名前ともらい方が出る（例: 「金メダル★★: 本編を40面クリア」）。

## true ならエクストラの勲章、false なら本編のメダルを並べる。
@export var show_extra: bool = false

## メダルの丸の半径（px）。
@export var medal_radius: float = 13.0
## となりのメダルとの中心どうしの間（px）。
@export var medal_spacing: float = 44.0
## メダルの上のリボンの高さ（px）。
@export var ribbon_height: float = 8.0
## 星の外側の半径（px）。
@export var star_radius: float = 4.5

## 色。虹は RAINBOW_COLORS を扇形に並べて描く。
const MEDAL_COLORS: Dictionary[Medals.Kind, Color] = {
	Medals.Kind.BRONZE: Color(0.78, 0.48, 0.24),
	Medals.Kind.SILVER: Color(0.78, 0.8, 0.84),
	Medals.Kind.GOLD: Color(1.0, 0.8, 0.2),
	Medals.Kind.PLATINUM: Color(0.86, 0.95, 1.0),
	Medals.Kind.RAINBOW: Color(1.0, 1.0, 1.0),
	Medals.Kind.EXTRA_PLATINUM: Color(0.86, 0.95, 1.0),
	Medals.Kind.EXTRA_RAINBOW: Color(1.0, 1.0, 1.0),
}
## 虹色に描く種類。
const RAINBOW_KINDS: Array[Medals.Kind] = [Medals.Kind.RAINBOW, Medals.Kind.EXTRA_RAINBOW]
## エクストラの勲章の、とげの数と、内側の点の半径の割合（本編の丸いメダルと形で見分けられるように）。
const BADGE_SPIKES: int = 8
const BADGE_INNER_RATIO: float = 0.68
## 星形は丸より細く見えるので、とげの先を丸の半径より少し外に出す。
const BADGE_OUTER_SCALE: float = 1.2
## エクストラの勲章のリボンの色（本編の赤・青とちがう、紫と黒）。
const EXTRA_RIBBON_COLORS: Array[Color] = [Color(0.45, 0.15, 0.55), Color(0.12, 0.1, 0.14)]
const RAINBOW_COLORS: Array[Color] = [
	Color(1.0, 0.3, 0.3), Color(1.0, 0.65, 0.2), Color(1.0, 0.95, 0.3),
	Color(0.35, 0.9, 0.4), Color(0.3, 0.6, 1.0), Color(0.7, 0.4, 1.0),
]
const LOCKED_COLOR: Color = Color(0.35, 0.35, 0.35, 0.85)
const LOCKED_TEXT_COLOR: Color = Color(0.75, 0.75, 0.75)
const LOCKED_TEXT: String = "?"
const RIBBON_COLORS: Array[Color] = [Color(0.75, 0.18, 0.2), Color(0.2, 0.32, 0.7)]
const RIBBON_LOCKED_COLOR: Color = Color(0.3, 0.3, 0.3, 0.85)
const OUTLINE_COLOR: Color = Color(0.15, 0.1, 0.05)
const OUTLINE_WIDTH: float = 2.0
## 丸の内側に描く、少し明るい輪（メダルのふちに見せるため）。半径の割合と明るさ。
const INNER_RING_RATIO: float = 0.72
const INNER_RING_LIGHTEN: float = 0.35
const STAR_COLOR: Color = Color(1.0, 0.9, 0.3)
const STAR_OUTLINE_COLOR: Color = Color(0.3, 0.2, 0.0)
## 星の内側の点の、外側に対する半径の割合。
const STAR_INNER_RATIO: float = 0.45
const STAR_POINTS: int = 5
const STAR_GAP: float = 1.5
const CIRCLE_SEGMENTS: int = 36
const LOCKED_FONT_SIZE: int = 16

## 描くメダル。set_medals で入れる。
var _medals: Medals = null


func _ready() -> void:
	custom_minimum_size = Vector2(medal_spacing * float(_kinds().size()), _row_height())
	# ツールチップ（_get_tooltip）を出すには、何か文字が入っている必要がある。
	tooltip_text = " "


## medals のメダルを描く（持っているかと星を、読み終えた Medals から取る）。
func set_medals(medals: Medals) -> void:
	_medals = medals
	queue_redraw()


## 並べるメダルの種類（並べる順）。
func _kinds() -> Array[Medals.Kind]:
	var kinds: Array[Medals.Kind] = []
	for kind: Medals.Kind in Medals.KEYS:
		if Medals.is_extra(kind) == show_extra:
			kinds.append(kind)
	return kinds


func _row_height() -> float:
	return ribbon_height + medal_radius * 2.0 + STAR_GAP * 2.0 + star_radius * 2.0


func _medal_center(index: int) -> Vector2:
	var row_width: float = medal_spacing * float(_kinds().size())
	var left: float = (size.x - row_width) / 2.0
	return Vector2(left + medal_spacing * (float(index) + 0.5), ribbon_height + medal_radius)


func _draw() -> void:
	var kinds: Array[Medals.Kind] = _kinds()
	for index: int in kinds.size():
		var kind: Medals.Kind = kinds[index]
		var center: Vector2 = _medal_center(index)
		var owned: bool = _medals != null and _medals.has_medal(kind)
		_draw_ribbon(center, owned)
		if owned:
			_draw_medal(kind, center)
			_draw_stars(center, Medals.star_count(_medals.levels[kind]))
		else:
			_draw_locked(center)


## メダルの上に、2色のリボンを V の字に描く。
func _draw_ribbon(center: Vector2, owned: bool) -> void:
	var top: float = center.y - medal_radius - ribbon_height
	var half: float = medal_radius * 0.5
	for side: int in 2:
		var x: float = center.x - half if side == 0 else center.x
		var colors: Array[Color] = EXTRA_RIBBON_COLORS if show_extra else RIBBON_COLORS
		var color: Color = colors[side] if owned else RIBBON_LOCKED_COLOR
		draw_rect(Rect2(x, top, half, ribbon_height + medal_radius * 0.5), color)


func _draw_medal(kind: Medals.Kind, center: Vector2) -> void:
	if show_extra:
		_draw_badge(kind, center)
		return
	if RAINBOW_KINDS.has(kind):
		# 虹は、色を扇形に並べて 1 周させる。
		var step: float = TAU / float(RAINBOW_COLORS.size())
		for index: int in RAINBOW_COLORS.size():
			_draw_wedge(center, medal_radius, step * float(index) - PI / 2.0, step, RAINBOW_COLORS[index])
	else:
		draw_circle(center, medal_radius, MEDAL_COLORS[kind])
	var ring_color: Color = MEDAL_COLORS[kind].lightened(INNER_RING_LIGHTEN)
	draw_arc(center, medal_radius * INNER_RING_RATIO, 0.0, TAU, CIRCLE_SEGMENTS, ring_color, OUTLINE_WIDTH * 0.5, true)
	draw_arc(center, medal_radius, 0.0, TAU, CIRCLE_SEGMENTS, OUTLINE_COLOR, OUTLINE_WIDTH, true)


## エクストラの勲章。とげが BADGE_SPIKES 本ある星形で、まん中に小さな丸を描く。
## 虹は、とげ 1 本ずつ（その左右の三角）を虹の色で順にぬる。
func _draw_badge(kind: Medals.Kind, center: Vector2) -> void:
	var points: PackedVector2Array = _badge_points(center)
	if RAINBOW_KINDS.has(kind):
		for index: int in points.size():
			var next: Vector2 = points[(index + 1) % points.size()]
			var color: Color = RAINBOW_COLORS[floori(float(index) / 2.0) % RAINBOW_COLORS.size()]
			draw_colored_polygon(PackedVector2Array([center, points[index], next]), color)
	else:
		draw_colored_polygon(points, MEDAL_COLORS[kind])
	var outline: PackedVector2Array = points.duplicate()
	outline.append(points[0])
	draw_polyline(outline, OUTLINE_COLOR, OUTLINE_WIDTH, true)
	var core_radius: float = medal_radius * (1.0 - INNER_RING_RATIO) * 1.4
	draw_circle(center, core_radius, MEDAL_COLORS[kind].lightened(INNER_RING_LIGHTEN))
	draw_arc(center, core_radius, 0.0, TAU, CIRCLE_SEGMENTS, OUTLINE_COLOR, 1.0, true)


func _badge_points(center: Vector2) -> PackedVector2Array:
	var points: PackedVector2Array = []
	for index: int in BADGE_SPIKES * 2:
		var outer: float = medal_radius * BADGE_OUTER_SCALE
		var radius: float = outer if index % 2 == 0 else outer * BADGE_INNER_RATIO
		var angle: float = -PI / 2.0 + PI * float(index) / float(BADGE_SPIKES)
		points.append(center + Vector2.from_angle(angle) * radius)
	return points


func _draw_wedge(center: Vector2, radius: float, start: float, sweep: float, color: Color) -> void:
	var points: PackedVector2Array = [center]
	# 割り切れない分は捨ててよい（円をなめらかに見せるための、だいたいの分け方なので）。
	@warning_ignore("integer_division")
	var steps: int = maxi(2, CIRCLE_SEGMENTS / RAINBOW_COLORS.size())
	for step_index: int in steps + 1:
		var angle: float = start + sweep * float(step_index) / float(steps)
		points.append(center + Vector2.from_angle(angle) * radius)
	draw_colored_polygon(points, color)


## 持っていないメダル。形（丸か星形か）は同じにして、灰色に「？」を描く。
func _draw_locked(center: Vector2) -> void:
	if show_extra:
		var points: PackedVector2Array = _badge_points(center)
		draw_colored_polygon(points, LOCKED_COLOR)
		points.append(points[0])
		draw_polyline(points, OUTLINE_COLOR, OUTLINE_WIDTH, true)
	else:
		draw_circle(center, medal_radius, LOCKED_COLOR)
		draw_arc(center, medal_radius, 0.0, TAU, CIRCLE_SEGMENTS, OUTLINE_COLOR, OUTLINE_WIDTH, true)
	var font: Font = get_theme_default_font()
	var text_size: Vector2 = font.get_string_size(LOCKED_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, LOCKED_FONT_SIZE)
	var baseline: Vector2 = center + Vector2(-text_size.x / 2.0, font.get_ascent(LOCKED_FONT_SIZE) / 2.0 - 1.0)
	draw_string(font, baseline, LOCKED_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, LOCKED_FONT_SIZE, LOCKED_TEXT_COLOR)


## メダルの下に、星を count 個、まん中そろえで並べる。
func _draw_stars(center: Vector2, count: int) -> void:
	var y: float = center.y + medal_radius + STAR_GAP + star_radius
	var width: float = star_radius * 2.0 + STAR_GAP
	var left: float = center.x - width * float(count - 1) / 2.0
	for index: int in count:
		var star: PackedVector2Array = _star_points(Vector2(left + width * float(index), y))
		draw_colored_polygon(star, STAR_COLOR)
		star.append(star[0])
		draw_polyline(star, STAR_OUTLINE_COLOR, 1.0, true)


func _star_points(center: Vector2) -> PackedVector2Array:
	var points: PackedVector2Array = []
	for index: int in STAR_POINTS * 2:
		var radius: float = star_radius if index % 2 == 0 else star_radius * STAR_INNER_RATIO
		var angle: float = -PI / 2.0 + PI * float(index) / float(STAR_POINTS)
		points.append(center + Vector2.from_angle(angle) * radius)
	return points


## マウスを重ねたメダルの、名前ともらい方。
func _get_tooltip(at_position: Vector2) -> String:
	var kinds: Array[Medals.Kind] = _kinds()
	for index: int in kinds.size():
		var kind: Medals.Kind = kinds[index]
		if at_position.distance_to(_medal_center(index)) > medal_spacing / 2.0:
			continue
		var name_text: String = Medals.display_name(kind)
		if _medals != null and _medals.has_medal(kind):
			name_text += Medals.stars_text(_medals.levels[kind])
		return "%s: %s" % [name_text, Medals.how_to_get(kind)]
	return ""
