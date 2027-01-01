class_name HudButton
extends Button
## スペシャルの画面で使う、紺と金のななめのボタン（戦闘中の上の列や、開始の帯と同じ形。HudArt）。
## ・PRIMARY: 先へ進むボタン（金。画面に1つだけ）
## ・PLAIN: もどる・もとの値にもどす など（紺）
## ・CHOICE: いくつかから1つをえらぶボタン（選んでいるものは金）
## ・CARD: 絵を自分で描くカード（色・相手）。字は出さず、text は読み上げや、タッチの画面が名前を知るのに使う
## キーで選んでいる印は、どれも外側の明るい枠にする（金のボタンの上でも、選んでいるかが分かるように）。

enum Look { PRIMARY, PLAIN, CHOICE, CARD }

const SKEW: float = 0.16
const CARD_SKEW: float = 0.0
const FONT_SIZE: int = 21
const PLAIN_COLOR: Color = Color(0.16, 0.20, 0.33)
const CARD_COLOR: Color = Color(0.10, 0.12, 0.19)
const HOVER_LIGHTEN: float = 0.12
const PRESSED_DARKEN: float = 0.22
const DISABLED_COLOR: Color = Color(0.10, 0.12, 0.18)
const DISABLED_TEXT_COLOR: Color = Color(0.42, 0.46, 0.58)
const EDGE_WIDTH: int = 2
const FOCUS_WIDTH: int = 3
const FOCUS_MARGIN: float = 4.0

var look: Look = Look.PLAIN


func _init(button_look: Look = Look.PLAIN) -> void:
	look = button_look
	var base: Color = HudArt.GOLD if look == Look.PRIMARY else (CARD_COLOR if look == Look.CARD else PLAIN_COLOR)
	var edge: Color = HudArt.PALE_GOLD if look == Look.PRIMARY else PLAIN_COLOR.lightened(0.25)
	toggle_mode = look == Look.CHOICE
	_set_style(&"normal", base, edge)
	_set_style(&"hover", base.lightened(HOVER_LIGHTEN), edge)
	_set_style(&"disabled", DISABLED_COLOR, DISABLED_COLOR.lightened(0.1))
	if look == Look.CHOICE:
		_set_style(&"pressed", HudArt.GOLD, HudArt.PALE_GOLD)
		_set_style(&"hover_pressed", HudArt.GOLD, HudArt.PALE_GOLD)
	else:
		_set_style(&"pressed", base.darkened(PRESSED_DARKEN), edge)
		_set_style(&"hover_pressed", base.darkened(PRESSED_DARKEN), edge)
	var focus: StyleBoxFlat = _make_style(Color.TRANSPARENT, HudArt.PALE_GOLD, FOCUS_WIDTH)
	focus.draw_center = false
	focus.set_expand_margin_all(FOCUS_MARGIN)
	add_theme_stylebox_override(&"focus", focus)
	add_theme_font_override(&"font", HudArt.bold())
	add_theme_font_size_override(&"font_size", FONT_SIZE)
	var text_color: Color = HudArt.INK if look == Look.PRIMARY else Color.WHITE
	for color_name: StringName in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color",
			&"font_hover_pressed_color", &"font_disabled_color"] as Array[StringName]:
		var color: Color = text_color
		if look == Look.CARD:
			color = Color.TRANSPARENT
		elif color_name == &"font_disabled_color":
			color = DISABLED_TEXT_COLOR
		elif look == Look.CHOICE and String(color_name).contains("pressed"):
			color = HudArt.INK
		add_theme_color_override(color_name, color)


func _set_style(style_name: StringName, color: Color, edge: Color) -> void:
	add_theme_stylebox_override(style_name, _make_style(color, edge, EDGE_WIDTH))


func _make_style(color: Color, edge: Color, width: int) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = edge
	style.set_border_width_all(width)
	style.skew = Vector2(CARD_SKEW if look == Look.CARD else SKEW, 0.0)
	style.anti_aliasing = true
	return style
