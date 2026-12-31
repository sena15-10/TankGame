class_name LoadScreen
extends Control
## 「ロード」の画面（仕様書 4-3）。タイトルの「ロード」で、タイトル画面の上に重ねて出す。つづきから遊べるもの
## （LoadRows）を1行に1つのボタンで並べ、どれから始めるかを選ぶ。いちばん上（さいごに進めたもの）を選んでおくので、
## Enter 2回で前のつづきに入れる。何を始めるかはシグナルで知らせるだけにして、始め方はタイトル画面が決める。

## 行が選ばれた（画面は出したまま。タイトルが、画面がふさがってから消す）。
signal row_selected(row: LoadRows.Row)
## 「もどる」か Esc で、選ばずに閉じた。
signal cancelled

const HEADING_TEXT: String = "ロード"
const NOTE_TEXT: String = "どのつづきから遊ぶ？（残機は最初の数から）"
const EMPTY_TEXT: String = "つづきから遊べるものは、まだありません"
const BACK_TEXT: String = "もどる"
const HINT_TEXT: String = "↑↓ で選ぶ ・ Enter で決める ・ Esc でもどる"
const DIM_COLOR: Color = Color(0.08, 0.08, 0.08, 0.92)
const CONTENT_SIZE: Vector2 = Vector2(560.0, 440.0)
const HEADING_FONT_SIZE: int = 40
const NOTE_FONT_SIZE: int = 18
const HINT_FONT_SIZE: int = 16
const OUTLINE_SIZE: int = 8
const NOTE_COLOR: Color = Color(0.85, 0.85, 0.85, 1.0)
const SEPARATION: int = 16
## 行のボタンの大きさ・文字の大きさ・すきま。5行までは、動かさずに全部見える。
const ROW_SIZE: Vector2 = Vector2(540.0, 46.0)
const ROW_FONT_SIZE: int = 20
const ROW_SEPARATION: int = 10
const LIST_HEIGHT: float = 270.0
const BACK_SIZE: Vector2 = Vector2(200.0, 46.0)
const BACK_FONT_SIZE: int = 22
## タッチで遊ぶときの行（指で押しやすく、となりを押しにくい。仕様書 4-1）。
const TOUCH_ROW_SIZE: Vector2 = Vector2(540.0, 76.0)
const TOUCH_ROW_FONT_SIZE: int = 26
const TOUCH_ROW_SEPARATION: int = 18

var _content: VBoxContainer = null
var _note: Label = null
var _scroll: ScrollContainer = null
var _list: VBoxContainer = null
var _back_button: Button = null
var _touch_kit: TouchMenuKit = null


func _ready() -> void:
	name = "LoadScreen"
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dimmer: ColorRect = ColorRect.new()
	dimmer.name = "Dimmer"
	dimmer.color = DIM_COLOR
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dimmer)
	_content = VBoxContainer.new()
	_content.name = "Content"
	_content.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_content.offset_left = -CONTENT_SIZE.x / 2.0
	_content.offset_right = CONTENT_SIZE.x / 2.0
	_content.offset_top = -CONTENT_SIZE.y / 2.0
	_content.offset_bottom = CONTENT_SIZE.y / 2.0
	_content.alignment = BoxContainer.ALIGNMENT_CENTER
	_content.add_theme_constant_override("separation", SEPARATION)
	add_child(_content)
	var heading: Label = _label(HEADING_TEXT, HEADING_FONT_SIZE, Color.WHITE)
	heading.add_theme_color_override("font_outline_color", Color.BLACK)
	heading.add_theme_constant_override("outline_size", OUTLINE_SIZE)
	_note = _label(NOTE_TEXT, NOTE_FONT_SIZE, NOTE_COLOR)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(ROW_SIZE.x, LIST_HEIGHT)
	_scroll.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	# 選んだ行が見える所まで、ひとりでに動くように。
	_scroll.follow_focus = true
	_content.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.name = "RowList"
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_list)
	_back_button = Button.new()
	_back_button.name = "BackButton"
	_back_button.text = BACK_TEXT
	_back_button.custom_minimum_size = BACK_SIZE
	_back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_back_button.add_theme_font_size_override("font_size", BACK_FONT_SIZE)
	_back_button.pressed.connect(_cancel)
	_content.add_child(_back_button)
	var hint: Label = _label(HINT_TEXT, HINT_FONT_SIZE, NOTE_COLOR)
	_touch_kit = TouchMenuKit.new(self, _cancel, _content)
	_touch_kit.look.hide_in_touch([_back_button, hint] as Array[CanvasItem])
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


## rows を並べて、画面を出す。いちばん上の行を選んでおく。
func open(rows: Array[LoadRows.Row]) -> void:
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	var touch: bool = TouchTexts.prefers_touch()
	# PC では、タイトルのボタンと同じ見た目にする（行がボタンだと分かるように）。タッチの見た目は TouchMenuKit が決める。
	_content.theme = null if touch else TitleTouchMenu.TITLE_THEME
	_list.add_theme_constant_override("separation", TOUCH_ROW_SEPARATION if touch else ROW_SEPARATION)
	var order: Array[Control] = []
	for row: LoadRows.Row in rows:
		var button: Button = Button.new()
		button.text = row.text
		button.clip_text = true
		button.custom_minimum_size = TOUCH_ROW_SIZE if touch else ROW_SIZE
		button.add_theme_font_size_override("font_size", TOUCH_ROW_FONT_SIZE if touch else ROW_FONT_SIZE)
		button.pressed.connect(func() -> void: row_selected.emit(row))
		_list.add_child(button)
		order.append(button)
	_note.text = EMPTY_TEXT if rows.is_empty() else NOTE_TEXT
	order.append(_back_button)
	_link_focus(order)
	show()
	order[0].grab_focus()


## 並んでいる行のボタン（上から順）。確認用シーンが使う。
func row_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	for child: Node in _list.get_children():
		if not child.is_queued_for_deletion():
			buttons.append(child as Button)
	return buttons


func _cancel() -> void:
	hide()
	cancelled.emit()


func _label(text: String, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	_content.add_child(label)
	return label


## controls を上から順に、上下（と Tab）で次・前へ移るようにつなぐ。端まで行ったら反対の端へ回る。左右は、
## その場にとどまる（何もつながないと、後ろのタイトル画面のボタンへ移ってしまうため）。
func _link_focus(controls: Array[Control]) -> void:
	var count: int = controls.size()
	for index: int in count:
		var current: Control = controls[index]
		var next_path: NodePath = current.get_path_to(controls[(index + 1) % count])
		var previous_path: NodePath = current.get_path_to(controls[(index + count - 1) % count])
		current.focus_neighbor_bottom = next_path
		current.focus_neighbor_top = previous_path
		current.focus_next = next_path
		current.focus_previous = previous_path
		current.focus_neighbor_left = ^"."
		current.focus_neighbor_right = ^"."
