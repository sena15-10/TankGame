class_name TuneRow
extends Control
## 性能を1つ変える行（スペシャルの性能を決める画面。仕様書 4-7）。絵と名前、左矢印、横に並んだ四角、右矢印、いまの値。
## ・変え方: 矢印を押す、四角を押す（そのままなぞってもよい）、選んでいるときに左右のキー
## ・色: 青 = いまの値まで、金 = もとの値より上げた分、青いふちだけ = 下げた分、しま模様 = まだ開いていない段
## ・四角の下の白い三角は、もとの値。変わった四角は、いっしゅん光る
## 何段にできるかは画面が決めるので、ここは「この段にしたい」と知らせるだけにする。
## PC は1行（WIDE）、タッチは矢印を大きくした2段（TALL）に並べる。

## level の段にしたい（上限をこえた段のこともある）。
signal level_requested(level: int)
## 選んでいるときに Enter が押された。
signal accepted

enum Style { WIDE, TALL }

const WIDE_SIZE: Vector2 = Vector2(530.0, 44.0)
const TALL_SIZE: Vector2 = Vector2(394.0, 84.0)
const SLANT: float = 5.0
const PILL_GAP: float = 4.0
const TITLE_FONT_SIZES: Array[int] = [17, 21]
const VALUE_FONT_SIZES: Array[int] = [22, 25]
const UNIT_FONT_SIZES: Array[int] = [13, 16]
const MARK_SIZE: Vector2 = Vector2(4.5, 5.0)
const ARROW_SIZE: float = 8.0
const HATCH_STEP: float = 8.0
## 画面が開いたとき、右からすべり込む長さ（px）と、かかる秒。
const APPEAR_SHIFT: float = 60.0
const APPEAR_SECONDS: float = 0.16
## 変わった四角が光って消えるまでの秒。
const FLASH_SECONDS: float = 0.28
const TEXT_COLOR: Color = Color(0.95, 0.96, 1.0)
const ON_COLOR: Color = Color(0.30, 0.62, 1.0)
const OFF_COLOR: Color = Color(0.20, 0.23, 0.33)
const LOCKED_COLOR: Color = Color(0.09, 0.10, 0.16)
const PLATE_COLOR: Color = Color(0.10, 0.12, 0.19)
const FOCUS_COLOR: Color = Color(0.17, 0.21, 0.34)
const ARROW_COLOR: Color = Color(0.20, 0.25, 0.40)
const ARROW_DISABLED_COLOR: Color = Color(0.13, 0.15, 0.22)
const DISABLED_TEXT_COLOR: Color = Color(0.36, 0.40, 0.52)

var style: Style = Style.WIDE
var title: String = ""
var unit: String = ""
var value: String = ""
var count: int = 1
var level: int = 0
var base: int = 0
var cap: int = 0
var _glyph: TuneGlyph.Kind = TuneGlyph.Kind.MOVE
var _dragging: bool = false
var _flash_left: float = 0.0
## 光らせる四角（この段から、この段まで）。
var _flash_from: int = 0
var _flash_to: int = 0
## すべり込みの、残りの秒（待ち時間もふくむ）。
var _appear_left: float = 0.0


func _init(glyph: TuneGlyph.Kind, row_title: String, row_unit: String, step_count: int) -> void:
	_glyph = glyph
	title = row_title
	unit = row_unit
	count = step_count
	focus_mode = Control.FOCUS_ALL
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	mouse_entered.connect(grab_focus)
	set_style(Style.WIDE)


func set_style(new_style: Style) -> void:
	style = new_style
	size = WIDE_SIZE if style == Style.WIDE else TALL_SIZE
	queue_redraw()


func show_level(now: int, base_level: int, highest: int, value_text: String, animate: bool) -> void:
	if animate and now != level:
		_flash_from = mini(now, level) + 1
		_flash_to = maxi(now, level)
		_flash_left = FLASH_SECONDS
	level = now
	base = base_level
	cap = highest
	value = value_text
	queue_redraw()


## delay 秒だけ待ってから、右からすべり込む。動くのは見た目だけで、押せる場所は変わらない。
func appear(delay: float) -> void:
	_appear_left = APPEAR_SECONDS + delay
	queue_redraw()


func left_arrow() -> Rect2:
	return Rect2(118.0, 2.0, 46.0, 40.0) if style == Style.WIDE else Rect2(6.0, 34.0, 70.0, 48.0)


func right_arrow() -> Rect2:
	return Rect2(378.0, 2.0, 46.0, 40.0) if style == Style.WIDE else Rect2(size.x - 76.0, 34.0, 70.0, 48.0)


func pills() -> Rect2:
	return Rect2(172.0, 10.0, 196.0, 20.0) if style == Style.WIDE else Rect2(86.0, 43.0, size.x - 176.0, 26.0)


## index 番目の四角の場所。
func pill_rect(index: int) -> Rect2:
	var area: Rect2 = pills()
	var step: float = (area.size.x + PILL_GAP) / float(count)
	return Rect2(area.position.x + step * float(index), area.position.y, step - PILL_GAP, area.size.y)


func _process(delta: float) -> void:
	if _appear_left > 0.0:
		_appear_left = maxf(_appear_left - delta, 0.0)
		var shift: float = clampf(_appear_left / APPEAR_SECONDS, 0.0, 1.0)
		RenderingServer.canvas_item_set_transform(get_canvas_item(),
				Transform2D(0.0, position + Vector2(APPEAR_SHIFT * shift * shift, 0.0)))
		self_modulate.a = 1.0 - shift
	if _flash_left > 0.0:
		_flash_left = maxf(_flash_left - delta, 0.0)
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var button: InputEventMouseButton = event as InputEventMouseButton
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if button != null and button.button_index == MOUSE_BUTTON_LEFT:
		_press(button)
		accept_event()
	elif motion != null and _dragging:
		if _level_at(motion.position.x) != level:
			level_requested.emit(_level_at(motion.position.x))
		accept_event()
	elif event.is_action_pressed(&"ui_left", true):
		level_requested.emit(level - 1)
		accept_event()
	elif event.is_action_pressed(&"ui_right", true):
		level_requested.emit(level + 1)
		accept_event()
	elif event.is_action_pressed(&"ui_accept"):
		accepted.emit()
		accept_event()


func _press(button: InputEventMouseButton) -> void:
	_dragging = false
	if not button.pressed:
		return
	grab_focus()
	if left_arrow().has_point(button.position):
		level_requested.emit(level - 1)
	elif right_arrow().has_point(button.position):
		level_requested.emit(level + 1)
	else:
		# 四角は細いので、指で押しやすいように、上下に広げて受け取る。
		var area: Rect2 = pills()
		_dragging = area.grow_individual(0.0, 12.0, 0.0, 14.0).has_point(button.position)
		if _dragging:
			level_requested.emit(_level_at(button.position.x))


func _level_at(x: float) -> int:
	var area: Rect2 = pills()
	return clampi(floori((x - area.position.x) / area.size.x * float(count)), 0, count - 1)


func _draw() -> void:
	var focused: bool = has_focus()
	draw_rect(Rect2(Vector2(0.0, 1.0), size - Vector2(0.0, 2.0)), FOCUS_COLOR if focused else PLATE_COLOR)
	if focused:
		draw_rect(Rect2(0.0, 1.0, 4.0, size.y - 2.0), HudArt.GOLD)
	var big: int = int(style)
	var text_y: float = size.y * 0.5 if style == Style.WIDE else 17.0
	TuneGlyph.draw(self, _glyph, Vector2(22.0, text_y), HudArt.GOLD if focused else HudArt.SOFT_TEXT)
	var title_room: float = left_arrow().position.x - 42.0 if style == Style.WIDE else size.x * 0.4
	_text(title, 38.0, text_y, HudArt.fit_size(title, TITLE_FONT_SIZES[big], title_room), TEXT_COLOR, 0.0)
	_draw_arrow(left_arrow(), -1.0, level > 0)
	_draw_arrow(right_arrow(), 1.0, level < cap)
	for index: int in count:
		_draw_pill(index)
	var mark: Vector2 = Vector2(pill_rect(base).get_center().x, pills().end.y + 3.0)
	draw_colored_polygon(PackedVector2Array([mark, mark + MARK_SIZE, mark + Vector2(-MARK_SIZE.x, MARK_SIZE.y)]), TEXT_COLOR)
	_draw_value(text_y, big)


func _draw_value(text_y: float, big: int) -> void:
	var right: float = size.x - 10.0
	if not unit.is_empty():
		var unit_width: float = HudArt.text_width(unit, UNIT_FONT_SIZES[big])
		_text(unit, right, text_y + 3.0, UNIT_FONT_SIZES[big], HudArt.SOFT_TEXT, 1.0)
		right -= unit_width + 5.0
	var room: float = right - (right_arrow().end.x + 6.0 if style == Style.WIDE else size.x * 0.45)
	var color: Color = HudArt.GOLD if level > base else (ON_COLOR.lightened(0.3) if level < base else TEXT_COLOR)
	_text(value, right, text_y, HudArt.fit_size(value, VALUE_FONT_SIZES[big], room), color, 1.0)


func _draw_pill(index: int) -> void:
	var rect: Rect2 = pill_rect(index)
	if index > cap:
		_slanted(rect, LOCKED_COLOR)
		var x: float = rect.position.x + HATCH_STEP
		while x < rect.end.x - 2.0:
			draw_line(Vector2(x + SLANT, rect.position.y + 2.0), Vector2(x - SLANT, rect.end.y - 2.0), OFF_COLOR, 2.0, true)
			x += HATCH_STEP
		return
	if index <= level:
		var color: Color = HudArt.GOLD if index > base else ON_COLOR
		_slanted(rect, color)
		# 上の半分を明るくして、つやを出す。
		_slanted(Rect2(rect.position + Vector2(SLANT * 0.5, 0.0), Vector2(rect.size.x, rect.size.y * 0.4)),
				color.lightened(0.3), SLANT * 0.5)
	else:
		_slanted(rect, OFF_COLOR)
		if index <= base:
			_outline(rect, ON_COLOR)
	if _flash_left > 0.0 and index >= _flash_from and index <= _flash_to:
		var ratio: float = _flash_left / FLASH_SECONDS
		_slanted(rect.grow(3.0 * ratio), Color(1.0, 1.0, 1.0, ratio * 0.9))


func _draw_arrow(rect: Rect2, direction: float, enabled: bool) -> void:
	_slanted(rect, ARROW_COLOR if enabled else ARROW_DISABLED_COLOR)
	var center: Vector2 = rect.get_center()
	draw_colored_polygon(PackedVector2Array([center + Vector2(ARROW_SIZE * direction, 0.0),
			center + Vector2(-ARROW_SIZE * 0.7 * direction, -ARROW_SIZE),
			center + Vector2(-ARROW_SIZE * 0.7 * direction, ARROW_SIZE)]), TEXT_COLOR if enabled else DISABLED_TEXT_COLOR)


func _slanted(rect: Rect2, color: Color, slant: float = SLANT) -> void:
	draw_colored_polygon(_corners(rect, slant), color)


func _outline(rect: Rect2, color: Color) -> void:
	var corners: PackedVector2Array = _corners(rect.grow(-1.0), SLANT)
	corners.append(corners[0])
	draw_polyline(corners, color, 1.5, true)


static func _corners(rect: Rect2, slant: float) -> PackedVector2Array:
	return PackedVector2Array([rect.position + Vector2(slant * 0.5, 0.0), Vector2(rect.end.x + slant * 0.5, rect.position.y),
			rect.end - Vector2(slant * 0.5, 0.0), Vector2(rect.position.x - slant * 0.5, rect.end.y)])


## y は、字の上下のまん中。align が 0 なら x は左はし、1 なら右はし。
func _text(text: String, x: float, y: float, font_size: int, color: Color, align: float) -> void:
	var font: Font = HudArt.bold()
	HudArt.draw_text(self, text, Vector2(x, y + (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5),
			font_size, color, align)
