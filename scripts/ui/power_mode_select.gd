class_name PowerModeSelect
extends Control
## 「強化なし」か「強化あり」をえらぶ画面（仕様書 4-3 の 1・4-8）。「はじめから」の1人用で、難易度をえらんだあとに、
## タイトル画面の上に重ねて出す。選んだほうはシグナルで知らせるだけにして、始め方はタイトル画面が決める。

## どちらかが選ばれた（画面はもう閉じてある）。
signal mode_selected(with_power_ups: bool)
## 「もどる」か Esc で、選ばずに閉じた。
signal cancelled

const HEADING_TEXT: String = "強化をえらぶ"
const PLAIN_TEXT: String = "強化なし"
const PLAIN_NOTE: String = "いつもの本編。自機の性能はずっと同じ"
const POWER_TEXT: String = "強化あり"
const POWER_NOTE: String = "5面ごとにパーツを選んで、強くなっていく"
## ボタンの中の小さな札（[文字, 地の色]）と、絵の中に並べるパーツ。
const PLAIN_TAGS: Array[Array] = [["称号・メダルあり", Color(0.62, 0.42, 0.02)]]
const POWER_TAGS: Array[Array] = [["敵も少し強い", Color(0.75, 0.18, 0.2)], ["称号・メダルなし", Color(0.38, 0.34, 0.3)]]
const POWER_PARTS: Array[StringName] = [PowerUps.BOUNCE_BULLET, PowerUps.AEGIS_BARRIER, PowerUps.BIG_BLAST,
		PowerUps.PIERCE_CANNON]
const BACK_TEXT: String = "もどる"
const HINT_TEXT: String = "↑↓ で選ぶ ・ Enter で決める ・ Esc でもどる"
const DIM_COLOR: Color = Color(0.06, 0.05, 0.04, 0.95)
const NOTE_COLOR: Color = Color(0.85, 0.85, 0.85)
const SEPARATION: int = 14
const HEADING_FONT_SIZE: int = 40
const HEADING_OUTLINE_SIZE: int = 8
const HINT_FONT_SIZE: int = 16
const BACK_SIZE: Vector2 = Vector2(200.0, 46.0)

## 前に選んだほう。次に開いたとき、選んだ状態にしておく。
static var _last_with_power_ups: bool = false

var _content: VBoxContainer = null
var _plain_button: Button = null
var _power_button: Button = null
var _touch_kit: TouchMenuKit = null


func _ready() -> void:
	name = "PowerModeSelect"
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dimmer: ColorRect = ColorRect.new()
	dimmer.name = "Dimmer"
	dimmer.color = DIM_COLOR
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dimmer)
	_content = VBoxContainer.new()
	_content.name = "Content"
	_content.alignment = BoxContainer.ALIGNMENT_CENTER
	_content.add_theme_constant_override(&"separation", SEPARATION)
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_content)
	var heading: Label = _add_label(HEADING_TEXT, HEADING_FONT_SIZE, Color.WHITE)
	heading.add_theme_color_override(&"font_outline_color", Color.BLACK)
	heading.add_theme_constant_override(&"outline_size", HEADING_OUTLINE_SIZE)
	_plain_button = _add_mode_button("PlainButton", PLAIN_TEXT, PLAIN_NOTE, [] as Array[StringName], PLAIN_TAGS, false)
	_power_button = _add_mode_button("PowerButton", POWER_TEXT, POWER_NOTE, POWER_PARTS, POWER_TAGS, true)
	var back_button: Button = _add_button("BackButton", BACK_TEXT, BACK_SIZE, _cancel)
	var hint: Label = _add_label(HINT_TEXT, HINT_FONT_SIZE, NOTE_COLOR)
	DifficultySelect._link_focus([_plain_button, _power_button, back_button] as Array[Control])
	_touch_kit = TouchMenuKit.new(self, _cancel, _content)
	_touch_kit.look.hide_in_touch([back_button, hint] as Array[CanvasItem])
	add_child(_touch_kit)


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_ESCAPE:
		# 先に「使い終わった」にしておく。同じ Esc が、ほかの画面で使われないように。
		get_viewport().set_input_as_handled()
		_cancel()


## 画面を出す。前に選んだほう（まだ選んでいなければ「強化なし」）を選んでおく。
func open() -> void:
	show()
	(_power_button if _last_with_power_ups else _plain_button).grab_focus()


func _choose(with_power_ups: bool) -> void:
	_last_with_power_ups = with_power_ups
	hide()
	mode_selected.emit(with_power_ups)


func _cancel() -> void:
	hide()
	cancelled.emit()


func _add_mode_button(button_name: String, title: String, note: String, parts: Array[StringName], tags: Array[Array],
		with_power_ups: bool) -> Button:
	var button: PowerModeButton = PowerModeButton.new()
	button.name = button_name
	button.setup(title, note, parts, tags)
	button.pressed.connect(_choose.bind(with_power_ups))
	_content.add_child(button)
	return button


func _add_button(button_name: String, text: String, button_size: Vector2, action: Callable) -> Button:
	var button: Button = Button.new()
	button.name = button_name
	button.text = text
	button.custom_minimum_size = button_size
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override(&"font_size", DifficultySelect.LEVEL_BUTTON_FONT_SIZE)
	button.theme = PowerModeButton.THEME
	button.pressed.connect(action)
	_content.add_child(button)
	return button


func _add_label(text: String, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	_content.add_child(label)
	return label
