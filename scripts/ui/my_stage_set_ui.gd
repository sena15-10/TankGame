class_name MyStageSetUi
extends RefCounted
## ステージ集の画面（一覧・作る画面）で、同じ見た目の部品を作る所（仕様書 8-2「ステージ集」）。
## 作ったステージの一覧（MyStages）と同じ字の大きさ・ボタンの見た目にそろえる。

const BUTTON_FONT_SIZE: int = 22
const NAME_FONT_SIZE: int = 22
const TEXT_FONT_SIZE: int = 16
const TEXT_COLOR: Color = Color(0.82, 0.82, 0.82)
## 遊べないわけなどの、気づいてほしい字の色と、頭に付ける印（色だけに頼らない）。
const PROBLEM_COLOR: Color = Color(1.0, 0.72, 0.4)
const PROBLEM_MARK: String = "！"
## ステージの絵が出せないとき（面がない・読めない）の、かわりの四角。
const NO_THUMB_TEXT: String = "？"
const NO_THUMB_COLOR: Color = Color(0.12, 0.115, 0.11)
const NO_THUMB_EDGE_COLOR: Color = Color(0.42, 0.39, 0.36)


static func make_button(node_name: String, text: String, button_size: Vector2) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = button_size
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override(&"font_size", BUTTON_FONT_SIZE)
	StageMakerStyle.style_button(button)
	return button


static func make_label(text: String, font_size: int = TEXT_FONT_SIZE, color: Color = TEXT_COLOR) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	# 長い字で、ボタンが画面の外へ押し出されないように（入らない分は「…」になる）。
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## ボタンの横に置く、短い見出しの字（「最初の残機」など）。切らずに、全部出す。
static func make_caption(text: String) -> Label:
	var label: Label = make_label(text, TEXT_FONT_SIZE, Color.WHITE)
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	return label


## 窓（ConfirmationDialog）の2つのボタンを、一覧のボタンと同じ大きさと見た目にする。
static func style_dialog_buttons(dialog: ConfirmationDialog, button_size: Vector2) -> void:
	# 大きさは、窓が開くたびに決め直すので、窓の決まりのほうを変える。
	dialog.add_theme_constant_override(&"buttons_min_width", int(button_size.x))
	dialog.add_theme_constant_override(&"buttons_min_height", int(button_size.y))
	for button: Button in [dialog.get_ok_button(), dialog.get_cancel_button()] as Array[Button]:
		button.add_theme_font_size_override(&"font_size", BUTTON_FONT_SIZE)
		StageMakerStyle.style_button(button)


## ステージ entry の小さな絵。entry が無い・読めないときは、同じ大きさの暗い四角に「？」。
static func make_thumb(entry: CustomStageStore.Entry, thumb_size: Vector2) -> Control:
	if entry != null and entry.error.is_empty():
		var thumb: StageThumb = StageThumb.new(entry.data)
		thumb.custom_minimum_size = thumb_size
		thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		return thumb
	var panel: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = NO_THUMB_COLOR
	style.border_color = NO_THUMB_EDGE_COLOR
	style.set_border_width_all(1)
	panel.add_theme_stylebox_override(&"panel", style)
	panel.custom_minimum_size = thumb_size
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mark: Label = make_label(NO_THUMB_TEXT, NAME_FONT_SIZE)
	mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	panel.add_child(mark)
	return panel


## 長い名前（20文字まで）を、幅 width に入る大きさまで小さくする。MyStageRow と同じく、16px より小さくはしない。
static func fit_name(label: Label, width: float) -> void:
	var text_width: float = label.get_theme_font(&"font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			NAME_FONT_SIZE).x
	label.add_theme_font_size_override(&"font_size", maxi(MyStageRow.MIN_NAME_FONT_SIZE,
			floori(NAME_FONT_SIZE * minf(width / maxf(text_width, 1.0), 1.0))))
