class_name TouchMenuLook
extends RefCounted
## タッチで遊ぶときの、重ねる画面のボタンの見た目（TouchMenuKit が使う。仕様書 4-1）。
## ・大きなクリーム色のボタン。押した瞬間は暗くし、キーで選ぶときの印（focus）は出さない。押せないボタンは暗い灰色に
## 　明るい字にする（読める明るさの差を保つ）
## ・enlarge・spread・hide_in_touch で渡したものを、タッチのときだけ大きく・広く・隠し、PC にもどすと元の値にもどす
## ・mark で選んだボタンに、太いふちと ✓ を付ける（色あいだけに頼らず、形と明るさで分かるように）
## ・primary で渡した、先へ進むボタン（画面に1つだけ）を黄色にする

const TITLE_THEME: Theme = preload("res://scenes/ui/title_theme.tres")
const PRESSED_COLOR: Color = Color(0.78, 0.6, 0.3)
const DISABLED_COLOR: Color = Color(0.3, 0.28, 0.26)
const DISABLED_BORDER_COLOR: Color = Color(0.5, 0.45, 0.4)
const DISABLED_FONT_COLOR: Color = Color(0.8, 0.77, 0.72)
## 選んでいる印（太いふち・✓・右はしのひとこと）。
const MARK_COLOR: Color = Color(0.2, 0.1, 0.03)
const MARK_BORDER_WIDTH: float = 6.0
const MARK_LINE_WIDTH: float = 6.0
const MARK_INSET: float = 22.0
const MARK_NOTE_FONT_SIZE: int = 22
## 先へ進むボタンの地の色（タイトルの、選んでいるボタンと同じ黄色）。
const PRIMARY_COLOR: Color = Color(1.0, 0.82, 0.3)
## paint でぬる見た目（ふだんと、指やマウスが乗ったとき。押した瞬間は、テーマの暗い色のまま）。
const PAINTED_STATES: Array[StringName] = [&"normal", &"hover"]

## タッチ用のボタンの見た目（作るのは1回だけ）。
static var _theme: Theme = null

var touch: bool = false
var _hidden: Array[CanvasItem] = []
var _saved_visible: Dictionary[CanvasItem, bool] = {}
## ボタン → [タッチのときの大きさ, 文字の大きさ]。元の値は _saved_sizes に [大きさ, 上書きしていたか, 文字の大きさ]。
var _enlarged: Dictionary[Button, Array] = {}
var _saved_sizes: Dictionary[Button, Array] = {}
## 並び → タッチのときのすきま。元の値は _saved_spread に [上書きしていたか, すきま]。
var _spread: Dictionary[BoxContainer, int] = {}
var _saved_spread: Dictionary[BoxContainer, Array] = {}
## 印を付けたボタン → 右はしに書くひとこと（"" なら書かない）。
var _marks: Dictionary[Button, String] = {}
## 印を描くつなぎをしたボタン（同じボタンに2回つながないように）。
var _hooked: Dictionary[Button, bool] = {}
## タッチのとき黄色にするボタン。
var _primary: Array[Button] = []


func hide_in_touch(items: Array[CanvasItem]) -> void:
	_hidden.append_array(items)


func enlarge(buttons: Array[Button], size: Vector2, font_size: int) -> void:
	for button: Button in buttons:
		_enlarged[button] = [size, font_size]
		if touch:
			_enlarge_one(button)


func spread(container: BoxContainer, separation: int) -> void:
	_spread[container] = separation


## button を、タッチのときだけ黄色にする（どれを押せば先へ進むかが、ひと目で分かるように）。
func primary(button: Button) -> void:
	_primary.append(button)
	if touch:
		paint(button, PRIMARY_COLOR)


func mark(button: Button, note: String) -> void:
	if not _hooked.has(button):
		_hooked[button] = true
		button.draw.connect(_draw_mark.bind(button))
	_marks[button] = note
	button.queue_redraw()


func clear_marks() -> void:
	for button: Button in _marks:
		button.queue_redraw()
	_marks.clear()


func apply() -> void:
	touch = true
	for item: CanvasItem in _hidden:
		_saved_visible[item] = item.visible
		item.hide()
	for button: Button in _enlarged:
		_enlarge_one(button)
	for container: BoxContainer in _spread:
		_saved_spread[container] = [container.has_theme_constant_override("separation"),
				container.get_theme_constant("separation")]
		container.add_theme_constant_override("separation", _spread[container])
	for button: Button in _primary:
		paint(button, PRIMARY_COLOR)
	_redraw_marks()


func restore() -> void:
	touch = false
	for item: CanvasItem in _saved_visible:
		item.visible = _saved_visible[item]
	_saved_visible.clear()
	for button: Button in _saved_sizes:
		var values: Array = _saved_sizes[button]
		button.custom_minimum_size = values[0]
		if values[1]:
			button.add_theme_font_size_override("font_size", values[2])
		else:
			button.remove_theme_font_size_override("font_size")
	_saved_sizes.clear()
	for container: BoxContainer in _saved_spread:
		if _saved_spread[container][0]:
			container.add_theme_constant_override("separation", _saved_spread[container][1])
		else:
			container.remove_theme_constant_override("separation")
	_saved_spread.clear()
	for button: Button in _primary:
		unpaint(button)
	_redraw_marks()


func _enlarge_one(button: Button) -> void:
	if not _saved_sizes.has(button):
		_saved_sizes[button] = [button.custom_minimum_size, button.has_theme_font_size_override("font_size"),
				button.get_theme_font_size("font_size")]
	button.custom_minimum_size = _enlarged[button][0]
	button.add_theme_font_size_override("font_size", _enlarged[button][1])


func _redraw_marks() -> void:
	for button: Button in _marks:
		button.queue_redraw()


func _draw_mark(button: Button) -> void:
	if not touch or not _marks.has(button):
		return
	var size: Vector2 = button.size
	button.draw_rect(Rect2(Vector2.ZERO, size).grow(-MARK_BORDER_WIDTH * 0.5), MARK_COLOR, false, MARK_BORDER_WIDTH)
	var h: float = size.y
	var check: PackedVector2Array = [Vector2(MARK_INSET, h * 0.5), Vector2(MARK_INSET + h * 0.14, h * 0.66),
			Vector2(MARK_INSET + h * 0.38, h * 0.32)]
	button.draw_polyline(check, MARK_COLOR, MARK_LINE_WIDTH)
	var note: String = _marks[button]
	if note.is_empty():
		return
	var font: Font = button.get_theme_font(&"font")
	var width: float = font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, MARK_NOTE_FONT_SIZE).x
	var baseline: float = (h + font.get_ascent(MARK_NOTE_FONT_SIZE) - font.get_descent(MARK_NOTE_FONT_SIZE)) * 0.5
	button.draw_string(font, Vector2(size.x - MARK_INSET - width, baseline), note, HORIZONTAL_ALIGNMENT_LEFT, -1,
			MARK_NOTE_FONT_SIZE, MARK_COLOR)


## button の地の色を color にする。border が 0 より大きければ、ふちもその太さにする（色だけでなく形でも分かるように）。
## PC のシーンで、見た目（normal・hover）を上書きしていないボタンに使う（unpaint で上書きを外すため）。
static func paint(button: Button, color: Color, border: int = 0) -> void:
	var style: StyleBoxFlat = get_theme().get_stylebox(&"normal", &"Button").duplicate() as StyleBoxFlat
	style.bg_color = color
	if border > 0:
		style.set_border_width_all(border)
	for state: StringName in PAINTED_STATES:
		button.add_theme_stylebox_override(state, style)


## paint でぬった色を外す。
static func unpaint(button: Button) -> void:
	for state: StringName in PAINTED_STATES:
		button.remove_theme_stylebox_override(state)


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	_theme = TITLE_THEME.duplicate(true) as Theme
	var normal: StyleBoxFlat = _theme.get_stylebox(&"normal", &"Button") as StyleBoxFlat
	# 指で押したあとも「マウスが乗っている」見た目が残らないよう、乗っているときも、ふだんと同じにする。
	_theme.set_stylebox(&"hover", &"Button", normal)
	_theme.set_stylebox(&"focus", &"Button", StyleBoxEmpty.new())
	var pressed: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	pressed.bg_color = PRESSED_COLOR
	pressed.shadow_offset = Vector2.ZERO
	_theme.set_stylebox(&"pressed", &"Button", pressed)
	_theme.set_stylebox(&"hover_pressed", &"Button", pressed)
	var disabled: StyleBoxFlat = normal.duplicate() as StyleBoxFlat
	disabled.bg_color = DISABLED_COLOR
	disabled.border_color = DISABLED_BORDER_COLOR
	disabled.shadow_color = Color.TRANSPARENT
	_theme.set_stylebox(&"disabled", &"Button", disabled)
	_theme.set_color(&"font_disabled_color", &"Button", DISABLED_FONT_COLOR)
	return _theme
