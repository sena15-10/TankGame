class_name NetNotice
extends Control
## Wi-Fi の2人のゲーム中に重ねて出すお知らせ（仕様書 8-1）。
## ・相手が一時停止した:「1P が一時停止しています」。動かすのは止めた人なので、ボタンは「タイトルへ」だけ
## ・通信が切れた: わけと「タイトルへ」。ホストには「1人でつづける」も出す
## どうするかは NetHostGame・NetGuestGame が決め、ここは見せて、押されたことを知らせるだけにする。

signal alone_selected
signal title_selected

enum Mode { NONE, PAUSE, LOST }

const TEXT_PAUSE: String = "%dP が一時停止しています"
const TEXT_PAUSE_NOTE: String = "%dP が「つづける」を押すと、動き出します"
const TEXT_ALONE_NOTE: String = "「1人でつづける」を押すと、2P の戦車を外して、この面のつづきから遊べます"
const TEXT_ALONE_BUTTON: String = "1人でつづける"
const TEXT_TITLE_BUTTON: String = "タイトルへ"
const HEADING_FONT_SIZE: int = 30
const NOTE_FONT_SIZE: int = 18
const BUTTON_FONT_SIZE: int = 22
const BUTTON_SIZE: Vector2 = Vector2(300.0, 46.0)
const OUTLINE_SIZE: int = 8
const NOTE_COLOR: Color = Color(0.85, 0.85, 0.85)
const DIM_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const CONTENT_HALF_SIZE: Vector2 = Vector2(380.0, 180.0)
const SEPARATION: int = 20
## 出てからボタンを選んだり押したりできない時間（秒）。戦っている最中に急に出るので、地雷を置くスペースや
## 撃つ指で、そのまま「タイトルへ」を押してしまわないように。
const LOCK_SECONDS: float = 0.8

var mode: Mode = Mode.NONE
var _heading: Label = null
var _note: Label = null
var _alone_button: Button = null
var _title_button: Button = null
var _kit: TouchMenuKit = null
var _lock_left: float = 0.0


func _init() -> void:
	name = "NetNotice"
	visible = false
	# ゲームを止めている間に出すので、この画面は止めない。
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var dimmer: ColorRect = ColorRect.new()
	dimmer.name = "Dimmer"
	dimmer.color = DIM_COLOR
	add_child(dimmer)
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var content: VBoxContainer = VBoxContainer.new()
	content.name = "Content"
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override(&"separation", SEPARATION)
	add_child(content)
	content.set_anchors_preset(Control.PRESET_CENTER)
	content.offset_left = -CONTENT_HALF_SIZE.x
	content.offset_right = CONTENT_HALF_SIZE.x
	content.offset_top = -CONTENT_HALF_SIZE.y
	content.offset_bottom = CONTENT_HALF_SIZE.y
	_heading = _add_label(content, HEADING_FONT_SIZE, Color.WHITE)
	_note = _add_label(content, NOTE_FONT_SIZE, NOTE_COLOR)
	_alone_button = _add_button(content, "AloneButton", TEXT_ALONE_BUTTON, alone_selected)
	_title_button = _add_button(content, "TitleButton", TEXT_TITLE_BUTTON, title_selected)
	_kit = TouchMenuKit.new(self, func() -> void: pass, content)
	_kit.back_shown = false
	_kit.lock_seconds = LOCK_SECONDS
	# 止まった戦いが、後ろにうっすら見えるように（一時停止の画面と同じ濃さ）。
	_kit.dim_alpha = PauseMenuTouch.DIM_ALPHA
	_kit.look.enlarge([_alone_button, _title_button] as Array[Button], DifficultySelect.TOUCH_BUTTON_SIZE,
			DifficultySelect.TOUCH_FONT_SIZE)
	_kit.look.primary(_alone_button)
	add_child(_kit)
	visibility_changed.connect(func() -> void: TouchControls.set_covered(self, is_visible_in_tree()))
	tree_exiting.connect(func() -> void: TouchControls.set_covered(self, false))


func _process(delta: float) -> void:
	if _lock_left <= 0.0:
		return
	_lock_left -= delta
	if _lock_left <= 0.0:
		_set_clickable(true)
	# 切れたときは、このあとどうするかを選ぶ画面なので、Enter で選べるようにする。相手の一時停止では、うっかり
	# やめてしまわないよう、矢印キーなどを押すまでは何も選ばない。
	if _lock_left <= 0.0 and visible and mode == Mode.LOST:
		_focus_first()


## まだ何も選んでいないときの矢印キー・スティックで、ボタンを選び始める。
func _unhandled_input(event: InputEvent) -> void:
	if not visible or _lock_left > 0.0 or get_viewport().gui_get_focus_owner() != null:
		return
	for action: StringName in [&"ui_up", &"ui_down", &"ui_focus_next", &"ui_focus_prev"] as Array[StringName]:
		if event.is_action_pressed(action):
			get_viewport().set_input_as_handled()
			_focus_first()
			return


## number 番目の人（1P なら 1）が一時停止している。
func show_pause(number: int) -> void:
	if mode != Mode.PAUSE:
		_open(Mode.PAUSE, false)
	_heading.text = TEXT_PAUSE % number
	_note.text = TEXT_PAUSE_NOTE % number


## 通信が切れた。reason はわけ、can_go_on は「1人でつづける」を出すか（ホストだけ）。
func show_lost(reason: String, can_go_on: bool) -> void:
	if mode == Mode.LOST:
		return
	_open(Mode.LOST, can_go_on)
	_heading.text = reason
	_note.text = TEXT_ALONE_NOTE if can_go_on else ""


func close() -> void:
	mode = Mode.NONE
	hide()


func message() -> String:
	return _heading.text


func _open(next: Mode, can_go_on: bool) -> void:
	mode = next
	_alone_button.visible = can_go_on
	_note.visible = next == Mode.PAUSE or can_go_on
	_lock_left = LOCK_SECONDS
	_set_clickable(false)
	# 後ろの画面のボタンが選ばれたままだと、Enter でそちらを押してしまう。
	if is_inside_tree():
		get_viewport().gui_release_focus()
	show()
	var order: Array[Control] = [_title_button]
	if can_go_on:
		order.push_front(_alone_button)
	DifficultySelect._link_focus(order)
	_kit.lock()


## TouchMenuKit が押せなくするのは指だけなので、マウスはここで止める（撃つのもマウスの左ボタンのため）。
func _set_clickable(clickable: bool) -> void:
	for button: Button in [_alone_button, _title_button] as Array[Button]:
		button.mouse_filter = Control.MOUSE_FILTER_STOP if clickable else Control.MOUSE_FILTER_IGNORE


func _focus_first() -> void:
	(_alone_button if _alone_button.visible else _title_button).grab_focus()


func _add_label(parent: Control, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	label.add_theme_constant_override(&"outline_size", OUTLINE_SIZE)
	parent.add_child(label)
	return label


func _add_button(parent: Control, node_name: String, text: String, pressed: Signal) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = BUTTON_SIZE
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override(&"font_size", BUTTON_FONT_SIZE)
	button.pressed.connect(pressed.emit)
	parent.add_child(button)
	return button
