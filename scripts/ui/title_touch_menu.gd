class_name TitleTouchMenu
extends Control
## タッチで遊ぶときのタイトル画面の「≡ メニュー」（仕様書 4-1）。左から出る引き出しに、タイトルの真ん中から
## 外したボタン（あそびかた・設定など）を、大きな行として並べる。行を押すと引き出しを閉じ、もとのボタンを
## 押したことにする（タイトル画面の動きは、もとのボタンのまま）。暗くした所か「×」を押すと閉じる。
## 開く場所は、左の帯からゲームの画面の左半分まで（TitleTouchLayout が place で決める）。

const TITLE_THEME: Theme = preload("res://scenes/ui/title_theme.tres")
const HEADING_TEXT: String = "メニュー"
const CLOSE_TEXT: String = "×"
## 行の右はしの「›」（押すと別の画面へ進むことが分かるように）。
const ARROW_TEXT: String = "›"
## 引き出しの幅（px）。帯が狭いときは、ゲームの画面の左がわに重ねる。
const DRAWER_WIDTH: float = 520.0
const ROW_HEIGHT: float = 76.0
const ROW_GAP: float = 16.0
const MARGIN: float = 24.0
const HEADING_HEIGHT: float = 56.0
const HEADING_FONT_SIZE: int = 30
const ROW_FONT_SIZE: int = 26
const ARROW_FONT_SIZE: int = 36
const CLOSE_SIZE: Vector2 = Vector2(64.0, 56.0)
const DIM_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const DRAWER_COLOR: Color = Color(0.17, 0.10, 0.05, 0.98)
const DRAWER_EDGE_COLOR: Color = Color(0.86, 0.66, 0.36)
const DRAWER_EDGE_WIDTH: int = 3
const HEADING_COLOR: Color = Color(1.0, 0.82, 0.30)
const ARROW_COLOR: Color = Color(0.25, 0.14, 0.07)
const ARROW_DISABLED_COLOR: Color = Color(0.76, 0.70, 0.62)

var _dim: ColorRect = ColorRect.new()
var _drawer: Panel = Panel.new()
var _rows: VBoxContainer = VBoxContainer.new()
## 行 → 押したことにする、もとのボタン。
var _targets: Dictionary[Button, Button] = {}


func _init() -> void:
	name = "TitleTouchMenu"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.color = DIM_COLOR
	_dim.gui_input.connect(_on_dim_input)
	add_child(_dim)
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = DRAWER_COLOR
	style.border_color = DRAWER_EDGE_COLOR
	style.border_width_right = DRAWER_EDGE_WIDTH
	_drawer.add_theme_stylebox_override("panel", style)
	_drawer.theme = TITLE_THEME
	add_child(_drawer)
	var heading: Label = Label.new()
	heading.text = HEADING_TEXT
	heading.position = Vector2(MARGIN, MARGIN * 0.5)
	heading.size = Vector2(DRAWER_WIDTH * 0.5, HEADING_HEIGHT)
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", HEADING_FONT_SIZE)
	heading.add_theme_color_override("font_color", HEADING_COLOR)
	_drawer.add_child(heading)
	var close: Button = Button.new()
	close.name = "CloseButton"
	close.text = CLOSE_TEXT
	close.focus_mode = Control.FOCUS_NONE
	close.position = Vector2(DRAWER_WIDTH - MARGIN - CLOSE_SIZE.x, MARGIN * 0.5)
	close.size = CLOSE_SIZE
	close.add_theme_font_size_override("font_size", HEADING_FONT_SIZE)
	close.pressed.connect(close_menu)
	_drawer.add_child(close)
	_rows.position = Vector2(MARGIN, MARGIN + HEADING_HEIGHT + ROW_GAP)
	_rows.size = Vector2(DRAWER_WIDTH - MARGIN * 2.0, 0.0)
	_rows.add_theme_constant_override("separation", int(ROW_GAP))
	_drawer.add_child(_rows)


## 行を1つ足す。押すと target を押したことにする。enabled が false なら、灰色の押せない行にする。
func add_row(text: String, target: Button, enabled: bool = true) -> Button:
	var row: Button = Button.new()
	row.name = target.name + "Row"
	row.text = "  " + text
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.custom_minimum_size = Vector2(0.0, ROW_HEIGHT)
	row.focus_mode = Control.FOCUS_NONE
	row.disabled = not enabled
	row.add_theme_font_size_override("font_size", ROW_FONT_SIZE)
	row.pressed.connect(_on_row_pressed.bind(row))
	var arrow: Label = Label.new()
	arrow.text = ARROW_TEXT
	arrow.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	arrow.offset_left = -ROW_HEIGHT * 0.6
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.add_theme_font_size_override("font_size", ARROW_FONT_SIZE)
	arrow.add_theme_color_override("font_color", ARROW_COLOR if enabled else ARROW_DISABLED_COLOR)
	row.add_child(arrow)
	_rows.add_child(row)
	_targets[row] = target
	return row


## 引き出しの置き場所を決める。area は暗くする所（窓いっぱい）、ゲームの画面の左上を (0, 0) とした座標。
func place(area: Rect2) -> void:
	position = area.position
	size = area.size
	_dim.position = Vector2.ZERO
	_dim.size = area.size
	_drawer.position = Vector2.ZERO
	_drawer.size = Vector2(DRAWER_WIDTH, area.size.y)


func open_menu() -> void:
	show()


func close_menu() -> void:
	hide()


func _on_row_pressed(row: Button) -> void:
	close_menu()
	var target: Button = _targets.get(row)
	if target != null:
		target.pressed.emit()


func _on_dim_input(event: InputEvent) -> void:
	var touch: InputEventScreenTouch = event as InputEventScreenTouch
	var click: InputEventMouseButton = event as InputEventMouseButton
	if (touch != null and touch.pressed) or (click != null and click.pressed):
		accept_event()
		close_menu()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		close_menu()
