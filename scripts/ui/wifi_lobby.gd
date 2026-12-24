class_name WifiLobby
extends Control
## 「Wi-Fi で2人」の、部屋を作る・部屋に入る画面（仕様書 8-1）。ほかの画面の上に重ねて出す。
## ページは4つ: えらぶ → 作った部屋で待つ ／ 部屋をさがす → 入った部屋で待つ。
## つなぐしくみは NetRoom、部屋さがしは NetFinder が受け持ち、ここは見せるだけにする。

## ホストが「はじめる」を押した（2人そろっているときだけ押せる）。
signal start_requested
## 「もどる」で閉じた。
signal cancelled

enum Page { CHOOSE, HOST, SEARCH, GUEST }

const HEADINGS: Dictionary[Page, String] = {
	Page.CHOOSE: "Wi-Fi で2人", Page.HOST: "作った部屋", Page.SEARCH: "部屋に入る", Page.GUEST: "入った部屋",
}
const TEXT_CHOOSE: String = "2人とも、同じ Wi-Fi につないでください"
const TEXT_SEARCHING: String = "部屋をさがしています…"
const TEXT_FOUND: String = "入る部屋をえらんでください"
const TEXT_CONNECTING: String = "つないでいます…"
const TEXT_WAIT_GUEST: String = "もう1人を待っています…\n見つからないときは、この番号を打ってもらってください\n%s"
const TEXT_READY: String = "2P が入りました。はじめられます"
const TEXT_WAIT_HOST: String = "あなたは %dP です。ホストがはじめるのを待っています…"
const TEXT_NO_WIFI: String = "（Wi-Fi につながっていません）"
const TEXT_ROOM_BUTTON: String = "%s の部屋"
const BUTTON_SIZE: Vector2 = Vector2(320.0, 46.0)
const BUTTON_FONT_SIZE: int = 22
const HEADING_FONT_SIZE: int = 40
const INFO_FONT_SIZE: int = 20
const CONTENT_HALF_SIZE: Vector2 = Vector2(320.0, 270.0)
const SEPARATION: int = 16
const DIM_COLOR: Color = Color(0.08, 0.08, 0.08, 0.92)
## 並べて出す部屋の数の上限（画面からはみ出さないように）。
const MAX_ROOM_BUTTONS: int = 2

var room: NetRoom = null
var finder: NetFinder = null
var page: Page = Page.CHOOSE
var _heading: Label = null
var _info: Label = null
var _rooms: VBoxContainer = null
var _address: LineEdit = null
var _make_button: Button = null
var _search_button: Button = null
var _connect_button: Button = null
var _start_button: Button = null
var _back_button: Button = null
var _kit: TouchMenuKit = null


func _init(net_room: NetRoom, net_finder: NetFinder) -> void:
	name = "WifiLobby"
	visible = false
	# _ready で決めると、WideFrame がゲームの画面の箱に合わせたあとで、窓いっぱいにもどしてしまう。
	set_anchors_preset(Control.PRESET_FULL_RECT)
	room = net_room
	finder = net_finder


func _ready() -> void:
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
	_heading = _add_label(content, HEADING_FONT_SIZE)
	_info = _add_label(content, INFO_FONT_SIZE)
	_rooms = VBoxContainer.new()
	_rooms.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_rooms.add_theme_constant_override(&"separation", SEPARATION)
	content.add_child(_rooms)
	_address = LineEdit.new()
	_address.name = "AddressEdit"
	_address.custom_minimum_size = BUTTON_SIZE
	_address.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_address.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_address.add_theme_font_size_override(&"font_size", BUTTON_FONT_SIZE)
	_address.text_submitted.connect(_join)
	content.add_child(_address)
	_make_button = _add_button(content, "MakeButton", "部屋を作る", _make_room)
	_search_button = _add_button(content, "SearchButton", "部屋に入る", _search)
	_connect_button = _add_button(content, "ConnectButton", "この番号の部屋に入る",
			func() -> void: _join(_address.text))
	_start_button = _add_button(content, "StartButton", "はじめる", func() -> void: start_requested.emit())
	_back_button = _add_button(content, "BackButton", "もどる", back)
	_kit = TouchMenuKit.new(self, back, content)
	_kit.look.hide_in_touch([_back_button] as Array[CanvasItem])
	_kit.look.enlarge([_make_button, _search_button, _connect_button, _start_button] as Array[Button],
			DifficultySelect.TOUCH_BUTTON_SIZE, BUTTON_FONT_SIZE)
	add_child(_kit)
	room.members_changed.connect(_refresh)
	room.joined.connect(_show_page.bind(Page.GUEST))
	room.closed.connect(_on_closed)
	finder.rooms_changed.connect(_refresh_rooms)


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		back()


func open() -> void:
	show()
	_show_page(Page.CHOOSE)


## 1つ前へもどる。部屋にいるときは、部屋を出る。
func back() -> void:
	room.leave()
	finder.stop()
	if page == Page.CHOOSE:
		hide()
		cancelled.emit()
	else:
		_show_page(Page.CHOOSE)


func _make_room() -> void:
	if room.host_room():
		finder.start_answering()
		_show_page(Page.HOST)


func _search() -> void:
	finder.start_searching()
	# 同じ Wi-Fi なら、アドレスは最後の番号だけちがうことが多いので、前の3つは入れておく。
	var mine: Array[String] = NetFinder.local_addresses()
	_address.text = "" if mine.is_empty() else mine[0].left(mine[0].rfind(".") + 1)
	_show_page(Page.SEARCH)


func _join(address: String) -> void:
	_info.text = TEXT_CONNECTING
	room.join_room(address.strip_edges())


func _on_closed(message: String) -> void:
	# 入った部屋が終わったら、はじめのページへ。さがしている途中なら、そのまま選びなおせるようにする。
	if page != Page.SEARCH:
		finder.stop()
		_show_page(Page.CHOOSE)
	_info.text = message


func _show_page(next: Page) -> void:
	page = next
	_heading.text = HEADINGS[page]
	_make_button.visible = page == Page.CHOOSE
	_search_button.visible = page == Page.CHOOSE
	_rooms.visible = page == Page.SEARCH
	_address.visible = page == Page.SEARCH
	_connect_button.visible = page == Page.SEARCH
	_start_button.visible = page == Page.HOST
	if page == Page.GUEST:
		finder.stop()
	_info.text = TEXT_CHOOSE
	_refresh()
	_refresh_rooms()
	var first: Control = _make_button if page == Page.CHOOSE else _back_button
	first.grab_focus()
	# 同じ場所のボタンを、すばやい2回押しで決めてしまわないように。
	_kit.lock()


func _refresh() -> void:
	_start_button.disabled = not room.is_full()
	if page == Page.HOST:
		var mine: Array[String] = NetFinder.local_addresses()
		var address: String = TEXT_NO_WIFI if mine.is_empty() else " ／ ".join(PackedStringArray(mine.slice(0, 2)))
		_info.text = TEXT_READY if room.is_full() else TEXT_WAIT_GUEST % address
	elif page == Page.GUEST and room.state == NetRoom.State.JOINED:
		_info.text = TEXT_WAIT_HOST % room.my_number()


func _refresh_rooms() -> void:
	for child: Node in _rooms.get_children():
		_rooms.remove_child(child)
		child.queue_free()
	if page != Page.SEARCH:
		return
	for address: String in finder.rooms.keys().slice(0, MAX_ROOM_BUTTONS):
		var button: Button = _add_button(_rooms, "RoomButton", TEXT_ROOM_BUTTON % address, _join.bind(address))
		if _kit.is_touch():
			button.custom_minimum_size = DifficultySelect.TOUCH_BUTTON_SIZE
	if room.state != NetRoom.State.JOINING:
		_info.text = TEXT_SEARCHING if finder.rooms.is_empty() else TEXT_FOUND


func _add_label(parent: Control, font_size: int) -> Label:
	var label: Label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override(&"font_size", font_size)
	parent.add_child(label)
	return label


func _add_button(parent: Control, node_name: String, text: String, action: Callable) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = BUTTON_SIZE
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override(&"font_size", BUTTON_FONT_SIZE)
	button.pressed.connect(action)
	parent.add_child(button)
	return button
