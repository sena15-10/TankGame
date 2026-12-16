class_name StageMakerPalette
extends Control
## ステージメイクで Tab を押すと出る、敵の色の大きな一覧。
## 画面の真ん中に全部の色の戦車を大きく並べ、絵を見てクリックで選べる（欄の上の小さな一覧は、ステージに重なって
## 見づらく、似た色（白と灰など）を見分けにくいため）。選ぶと閉じる。Tab・Esc・一覧の外のクリックでも閉じる。
## まだ使えない色は白黒の絵に鍵の印を重ね、使えるようになる面を出す（押しても選ばない）。

## 色が選ばれた（type は "gray" など）。
signal enemy_selected(type: String)
## まだ使えない色が押された（理由を出すため。選びはしない）。
signal locked_selected(type: String)

## 1段に並べる数。ピンク・金まで入れた 14 色を、7 個 × 2 段にする（3 段にすると、一覧がステージを
## ほとんど隠してしまうため。7 個の横幅は 804px で、画面の幅 832px に収まる）。
const COLUMNS: int = 7
## 色のボタンの大きさと、戦車の絵の大きさ（px）、名前と下の小さな文字の大きさ。
const ITEM_SIZE: Vector2 = Vector2(104.0, 118.0)
const ICON_SIZE: Vector2 = Vector2(52.0, 52.0)
const NAME_FONT_SIZE: int = 18
const SUB_FONT_SIZE: int = 12
## 鍵の印の大きさ。
const LOCK_SIZE: Vector2 = Vector2(18.0, 22.0)
## 画面全体にかける暗い幕（後ろのステージを少し見せて、一覧を目立たせる）と、一覧の地の色。
const DIM_COLOR: Color = Color(0.0, 0.0, 0.0, 0.55)
const PANEL_COLOR: Color = Color(0.12, 0.11, 0.1, 0.97)
const PANEL_EDGE_COLOR: Color = Color(0.5, 0.47, 0.42)
const PANEL_MARGIN: int = 14
const GAP: int = 8
const TITLE_TEXT: String = "敵の色をえらぶ（Tab・Esc で閉じる）"
const TITLE_FONT_SIZE: int = 16
## 下の欄（説明の行）の高さ。一覧を開いている間も、置けない理由などの知らせが読めるよう、欄には幕をかけない。
const BAR_HEIGHT: float = 66.0
const LOCKED_TEXT: String = "%sクリア"
const LOCKED_TEXT_COLOR: Color = Color(0.6, 0.6, 0.6)
const SUB_TEXT_COLOR: Color = Color(0.75, 0.75, 0.75)

var _items: Dictionary[String, Button] = {}
var _subs: Dictionary[String, Label] = {}
var _locked: Dictionary[String, int] = {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	offset_bottom = -BAR_HEIGHT
	# 開いている間は、後ろのステージにクリックを通さない（閉じるつもりのクリックで、部品を置かないように）。
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim: ColorRect = ColorRect.new()
	dim.color = DIM_COLOR
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_child(_make_panel())


func is_open() -> bool:
	return visible


## 一覧を開く。selected の色のボタンを、選んでいる見た目にする。
func open(selected: String) -> void:
	for type: String in _items:
		_items[type].set_pressed_no_signal(type == selected)
	show()


func close() -> void:
	hide()


## まだ使えない色（type → 使えるようになる面）を決めて、見た目を変える。
func set_locked(locked: Dictionary[String, int]) -> void:
	_locked = locked
	for type: String in _items:
		var item: Button = _items[type]
		var locked_now: bool = _locked.has(type)
		var old_icon: Node = item.get_node_or_null(^"Icon")
		if old_icon != null:
			item.remove_child(old_icon)
			old_icon.queue_free()
		item.add_child(_make_icon(type, locked_now))
		var lock: Control = item.get_node(^"Lock") as Control
		item.move_child(lock, -1)
		lock.visible = locked_now
		_subs[type].text = LOCKED_TEXT % StageMakerUnlocks.unlock_text(_locked[type]) if locked_now else ""
		for color_name: StringName in [&"font_color", &"font_hover_color"]:
			if locked_now:
				item.add_theme_color_override(color_name, LOCKED_TEXT_COLOR)
			else:
				item.remove_theme_color_override(color_name)


func _gui_input(event: InputEvent) -> void:
	# 一覧の外（暗い幕の上）をクリックしたら閉じる。
	var button_event: InputEventMouseButton = event as InputEventMouseButton
	if button_event != null and button_event.pressed:
		accept_event()
		close()


func _make_panel() -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = PANEL_COLOR
	box.border_color = PANEL_EDGE_COLOR
	box.set_border_width_all(2)
	box.set_corner_radius_all(6)
	box.set_content_margin_all(float(PANEL_MARGIN))
	panel.add_theme_stylebox_override(&"panel", box)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", GAP)
	panel.add_child(column)
	var title: Label = Label.new()
	title.text = TITLE_TEXT
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", TITLE_FONT_SIZE)
	column.add_child(title)
	var grid: GridContainer = GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override(&"h_separation", GAP)
	grid.add_theme_constant_override(&"v_separation", GAP)
	column.add_child(grid)
	for type: String in Constants.ENEMY_LABELS:
		grid.add_child(_make_item(type))
	return panel


## 色のボタン1つ。上に大きな戦車の絵、下に色の名前、その下にまだ使えない色なら使えるようになる面。
func _make_item(type: String) -> Button:
	var item: Button = Button.new()
	item.name = "PaletteButton_%s" % type
	item.toggle_mode = true
	item.focus_mode = Control.FOCUS_NONE
	item.custom_minimum_size = ITEM_SIZE
	item.text = Constants.ENEMY_LABELS[type]
	item.vertical_icon_alignment = VERTICAL_ALIGNMENT_BOTTOM
	item.alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.add_theme_font_size_override(&"font_size", NAME_FONT_SIZE)
	StageMakerStyle.style_button(item)
	# 名前は、絵の下（ボタンの下のほう）に出す。
	var name_box: StyleBox = item.get_theme_stylebox(&"normal")
	for style_name: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		var style: StyleBox = item.get_theme_stylebox(style_name).duplicate() as StyleBox
		style.content_margin_top = ICON_SIZE.y + name_box.content_margin_top
		# 下には、使えるようになる面の小さな文字の分をあけて、名前と重ならないようにする。
		style.content_margin_bottom = float(SUB_FONT_SIZE) + name_box.content_margin_bottom + 8.0
		item.add_theme_stylebox_override(style_name, style)
	item.add_child(_make_icon(type, false))
	var lock: StageMakerEnemyMenu.LockMark = StageMakerEnemyMenu.LockMark.new()
	lock.name = "Lock"
	lock.size = LOCK_SIZE
	lock.position = Vector2((ITEM_SIZE.x + ICON_SIZE.x) * 0.5 - LOCK_SIZE.x * 0.6, ICON_SIZE.y * 0.6)
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock.visible = false
	item.add_child(lock)
	var sub: Label = Label.new()
	sub.add_theme_font_size_override(&"font_size", SUB_FONT_SIZE)
	sub.add_theme_color_override(&"font_color", SUB_TEXT_COLOR)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_child(sub)
	# ボタンの下の端にそろえる（名前の文字の高さで、ボタンが ITEM_SIZE より高くなることがあるため）。
	sub.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	sub.offset_top = -float(SUB_FONT_SIZE) - 8.0
	sub.offset_bottom = -4.0
	_subs[type] = sub
	item.pressed.connect(_on_item_pressed.bind(type))
	_items[type] = item
	return item


func _make_icon(type: String, gray: bool) -> Control:
	var icon: Control = StageMakerOverlay.make_enemy_icon(type, ICON_SIZE, gray)
	icon.name = "Icon"
	icon.position = Vector2((ITEM_SIZE.x - ICON_SIZE.x) * 0.5, 8.0)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _on_item_pressed(type: String) -> void:
	# まだ使えない色は選ばない。一覧は開いたままにする（ほかの色をすぐ選べるように）。
	if _locked.has(type):
		_items[type].set_pressed_no_signal(false)
		locked_selected.emit(type)
		return
	close()
	enemy_selected.emit(type)
