class_name EnemyBookButton
extends Button
## 敵戦車ずかんを開くアイコンボタン。
## 外部画像は使わず、マテリアルアイコン風の「開いた本」を _draw() で描く。
## マウスを乗せた（またはフォーカスが当たった）瞬間に、下に吹き出しラベル「図鑑」を表示する。

const BUTTON_SIZE: Vector2 = Vector2(56.0, 56.0)
const CORNER_RADIUS: int = 12
const BORDER_WIDTH: int = 2
const BG_NORMAL: Color = Color(0.22, 0.20, 0.18, 0.94)
const BG_HOVER: Color = Color(0.32, 0.28, 0.23, 0.98)
const BG_PRESSED: Color = Color(0.16, 0.14, 0.13, 0.98)
const BORDER_NORMAL: Color = Color(0.68, 0.60, 0.48)
const BORDER_HOVER: Color = Color(1.0, 0.85, 0.35)
const ICON_COLOR: Color = Color(0.96, 0.92, 0.84)
const ICON_HOVER_COLOR: Color = Color(1.0, 0.95, 0.72)
const LABEL_TEXT: String = "図鑑"
const LABEL_FONT_SIZE: int = 15
const LABEL_OFFSET_Y: float = 6.0
const LABEL_PADDING: Vector2 = Vector2(10.0, 4.0)
const LABEL_BG: Color = Color(0.12, 0.11, 0.10, 0.94)
const LABEL_BORDER: Color = Color(0.85, 0.75, 0.55)
const LABEL_COLOR: Color = Color(0.98, 0.96, 0.90)

## ホバーラベルを出す向き。true なら下、false なら上。
@export var label_below: bool = true

var _hover_badge: PanelContainer = null
var _is_hovered: bool = false


func _init() -> void:
	name = "EnemyBookButton"
	custom_minimum_size = BUTTON_SIZE
	size = BUTTON_SIZE
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_apply_styles()
	_build_hover_badge()


func _ready() -> void:
	mouse_entered.connect(_on_hover_changed.bind(true))
	mouse_exited.connect(_on_hover_changed.bind(false))
	focus_entered.connect(_on_hover_changed.bind(true))
	focus_exited.connect(_on_hover_changed.bind(false))


## ホバー時の吹き出しが見えているか（確認用シーンで調べる）。
func is_hover_label_visible() -> bool:
	return _hover_badge != null and _hover_badge.visible


func _on_hover_changed(active: bool) -> void:
	_is_hovered = active or is_hovered() or has_focus()
	_hover_badge.visible = _is_hovered
	if _is_hovered:
		_place_hover_badge()
	queue_redraw()


func _place_hover_badge() -> void:
	_hover_badge.reset_size()
	var badge_size: Vector2 = _hover_badge.get_combined_minimum_size()
	var y: float = size.y + LABEL_OFFSET_Y if label_below else -badge_size.y - LABEL_OFFSET_Y
	_hover_badge.position = Vector2((size.x - badge_size.x) * 0.5, y)


func _draw() -> void:
	var c: Vector2 = size * 0.5
	var s: float = minf(size.x, size.y) * 0.5
	var col: Color = ICON_HOVER_COLOR if _is_hovered else ICON_COLOR
	# マテリアルアイコン「menu_book」風の開いた本を線と面で描く。
	var left_page: PackedVector2Array = PackedVector2Array([
		c + Vector2(-0.62 * s, -0.40 * s),
		c + Vector2(-0.08 * s, -0.28 * s),
		c + Vector2(-0.08 * s, 0.44 * s),
		c + Vector2(-0.62 * s, 0.32 * s),
	])
	var right_page: PackedVector2Array = PackedVector2Array([
		c + Vector2(0.08 * s, -0.28 * s),
		c + Vector2(0.62 * s, -0.40 * s),
		c + Vector2(0.62 * s, 0.32 * s),
		c + Vector2(0.08 * s, 0.44 * s),
	])
	draw_colored_polygon(left_page, Color(col.r, col.g, col.b, 0.16))
	draw_colored_polygon(right_page, Color(col.r, col.g, col.b, 0.16))
	_draw_closed_polyline(left_page, col, 2.2)
	_draw_closed_polyline(right_page, col, 2.2)
	# 中央の背表紙ライン。
	draw_line(c + Vector2(0.0, -0.26 * s), c + Vector2(0.0, 0.46 * s), col, 2.2, true)
	# 右ページ内のテキスト行（本らしさを強める 2 本の線）。
	draw_line(c + Vector2(0.20 * s, -0.10 * s), c + Vector2(0.50 * s, -0.16 * s), col, 1.8, true)
	draw_line(c + Vector2(0.20 * s, 0.10 * s), c + Vector2(0.50 * s, 0.04 * s), col, 1.8, true)


func _draw_closed_polyline(points: PackedVector2Array, color: Color, width: float) -> void:
	var closed: PackedVector2Array = points.duplicate()
	closed.append(points[0])
	draw_polyline(closed, color, width, true)


func _apply_styles() -> void:
	add_theme_stylebox_override(&"normal", _make_box(BG_NORMAL, BORDER_NORMAL))
	add_theme_stylebox_override(&"hover", _make_box(BG_HOVER, BORDER_HOVER))
	add_theme_stylebox_override(&"pressed", _make_box(BG_PRESSED, BORDER_HOVER))
	add_theme_stylebox_override(&"focus", _make_box(BG_HOVER, BORDER_HOVER))


func _make_box(bg: Color, border: Color) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(BORDER_WIDTH)
	box.set_corner_radius_all(CORNER_RADIUS)
	return box


func _build_hover_badge() -> void:
	_hover_badge = PanelContainer.new()
	_hover_badge.name = "HoverLabel"
	_hover_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_badge.visible = false
	_hover_badge.z_index = 10
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = LABEL_BG
	style.border_color = LABEL_BORDER
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = LABEL_PADDING.x
	style.content_margin_right = LABEL_PADDING.x
	style.content_margin_top = LABEL_PADDING.y
	style.content_margin_bottom = LABEL_PADDING.y
	_hover_badge.add_theme_stylebox_override(&"panel", style)
	var label: Label = Label.new()
	label.text = LABEL_TEXT
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", LABEL_FONT_SIZE)
	label.add_theme_color_override(&"font_color", LABEL_COLOR)
	_hover_badge.add_child(label)
	add_child(_hover_badge)
