class_name MyChoiceDialog
extends Control
## えらぶ窓（仕様書 8-2「ステージ集」）。後ろを暗くして、まん中に、題・説明・たてに並んだボタンを出す。
## 「どこから始める？」「このステージ集を消しますか？」などの、2つか3つから選ぶ所で使う。
## ・いちばん下は、いつも「やめる」。Esc も「やめる」と同じ
## ・↑↓ で選び、Enter で決める。開いている間、後ろの画面はキーもマウスも受けない
## ・閉じたら、開く前に選んでいたボタンへ選択をもどす

const CANCEL_TEXT: String = "やめる"
const BOX_WIDTH: float = 420.0
const BUTTON_SIZE: Vector2 = Vector2(380.0, 46.0)
## タッチのときのボタンの高さと字（指で押しやすい大きさ）。
const TOUCH_BUTTON_SIZE: Vector2 = Vector2(380.0, 76.0)
const TOUCH_BUTTON_FONT_SIZE: int = 26
const TITLE_FONT_SIZE: int = 22
const TEXT_FONT_SIZE: int = 16
const BUTTON_FONT_SIZE: int = 22
const SEPARATION: int = 10
const BOX_MARGIN: float = 20.0
const CURTAIN_COLOR: Color = Color(0.0, 0.0, 0.0, 0.5)
const BOX_COLOR: Color = Color(0.16, 0.15, 0.14)
const BOX_EDGE_COLOR: Color = Color(0.62, 0.58, 0.52)
const BOX_EDGE_WIDTH: int = 2
const BOX_CORNER_RADIUS: int = 8
const TEXT_COLOR: Color = Color(0.85, 0.85, 0.85)

var _box: VBoxContainer = VBoxContainer.new()
## 選んだときに呼ぶ関数（func(index: int) -> void。index は choices の番号）。「やめる」では呼ばない。
var _chosen: Callable = Callable()
## 開く前に選んでいたボタン。
var _opener: Control = null


func _init() -> void:
	name = "ChoiceDialog"
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var curtain: ColorRect = ColorRect.new()
	curtain.color = CURTAIN_COLOR
	add_child(curtain)
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center: CenterContainer = CenterContainer.new()
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = BOX_COLOR
	style.border_color = BOX_EDGE_COLOR
	style.set_border_width_all(BOX_EDGE_WIDTH)
	style.set_corner_radius_all(BOX_CORNER_RADIUS)
	style.set_content_margin_all(BOX_MARGIN)
	panel.add_theme_stylebox_override(&"panel", style)
	center.add_child(panel)
	_box.name = "Box"
	_box.custom_minimum_size.x = BOX_WIDTH - BOX_MARGIN * 2.0
	_box.add_theme_constant_override(&"separation", SEPARATION)
	panel.add_child(_box)


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if visible and key_event != null and key_event.pressed and not key_event.echo \
			and key_event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


## 窓を出す。description が空なら、説明の行は出さない。choices はボタンの字（上から）。default_index は、はじめに
## 選んでおくボタン（choices.size() なら「やめる」）。
func ask(title_text: String, description: String, choices: Array[String], default_index: int, chosen: Callable) -> void:
	for child: Node in _box.get_children():
		_box.remove_child(child)
		child.queue_free()
	_chosen = chosen
	_opener = get_viewport().gui_get_focus_owner()
	_add_label(title_text, TITLE_FONT_SIZE, Color.WHITE)
	if not description.is_empty():
		_add_label(description, TEXT_FONT_SIZE, TEXT_COLOR)
	var buttons: Array[Control] = []
	var is_touch: bool = TouchTexts.prefers_touch()
	for index: int in choices.size() + 1:
		var button: Button = Button.new()
		button.name = "Choice%d" % index if index < choices.size() else "CancelChoice"
		button.text = choices[index] if index < choices.size() else CANCEL_TEXT
		button.custom_minimum_size = TOUCH_BUTTON_SIZE if is_touch else BUTTON_SIZE
		button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		button.add_theme_font_size_override(&"font_size", TOUCH_BUTTON_FONT_SIZE if is_touch else BUTTON_FONT_SIZE)
		# タッチのときは、ほかの重ねる画面と同じ、明るいボタンのまま（暗い見た目を重ねると、字が読めなくなる）。
		if not is_touch:
			StageMakerStyle.style_button(button)
		button.pressed.connect(_on_pressed.bind(index, choices.size()))
		_box.add_child(button)
		buttons.append(button)
	# 矢印キーと Tab を、窓の中だけで回す（後ろの画面のボタンへ移らないように）。
	DifficultySelect._link_focus(buttons)
	for button: Control in buttons:
		button.focus_neighbor_left = button.get_path_to(button)
		button.focus_neighbor_right = button.get_path_to(button)
	show()
	buttons[clampi(default_index, 0, choices.size())].grab_focus()


func close() -> void:
	hide()
	if is_instance_valid(_opener) and _opener.is_visible_in_tree():
		_opener.grab_focus()


func _on_pressed(index: int, cancel_index: int) -> void:
	close()
	if index != cancel_index and _chosen.is_valid():
		_chosen.call(index)


func _add_label(text: String, font_size: int, color: Color) -> void:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	_box.add_child(label)
