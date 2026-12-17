class_name StageMakerPalette
extends Control
## ステージメイクで Tab を押すと出る、敵の色の大きな一覧。
## 画面の真ん中に全部の色の戦車を大きく並べ、絵を見てクリックで選べる（小さい一覧より絵が大きく、まだ使えない色が
## いつ使えるようになるかも全部いっぺんに見える）。選ぶと閉じる。Tab・Esc・一覧の外のクリックでも閉じる。
## 並びと色は「敵」のボタンの小さい一覧とそろえる（同じ色が同じ場所にあるので、探し直さなくてよいため）。
## まだ使えない色は灰色の絵に鍵の印を重ね、使えるようになる面を出す（押しても選ばない）。

## 色が選ばれた（type は "gray" など）。
signal enemy_selected(type: String)
## まだ使えない色が押された（理由を出すため。選びはしない）。
signal locked_selected(type: String)

## 1段に並べる数。15 色が 5 個 × 3 段にちょうど収まる（7 個ずつだと、最後の段が 1 個だけになる）。
const COLUMNS: int = StageMakerEnemyMenu.COLUMNS
## 色のボタンの大きさと、戦車の絵の大きさ（px）、名前と下の小さな文字の大きさ。
## 3 段でも、一覧の上と下にステージが見えて、外をクリックして閉じられる高さにする。
const ITEM_SIZE: Vector2 = Vector2(132.0, 86.0)
const ICON_SIZE: Vector2 = Vector2(42.0, 42.0)
const ICON_TOP: float = 5.0
const NAME_FONT_SIZE: int = 17
const SUB_FONT_SIZE: int = 12
## 名前の下にあける高さ（使えるようになる面の小さな文字の分。px）。
const SUB_HEIGHT: float = 15.0
## 鍵の印の大きさ。
const LOCK_SIZE: Vector2 = Vector2(17.0, 20.0)
## 画面全体にかける暗い幕（後ろのステージを少し見せて、一覧を目立たせる）。
const DIM_COLOR: Color = Color(0.0, 0.0, 0.0, 0.55)
const PANEL_MARGIN: float = 14.0
const GAP: int = 8
const TITLE_TEXT: String = "敵の色をえらぶ（Tab・Esc で閉じる）"
const TITLE_FONT_SIZE: int = 16
## 下の欄（説明の行）の高さ。一覧を開いている間も、置けない理由などの知らせが読めるよう、欄には幕をかけない。
const BAR_HEIGHT: float = 66.0
const LOCKED_TEXT: String = "%sクリア"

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
		StageMakerStyle.style_list_item(item, locked_now, ICON_TOP + ICON_SIZE.y, SUB_HEIGHT)
		var old_icon: Node = item.get_node_or_null(^"Icon")
		if old_icon != null:
			item.remove_child(old_icon)
			old_icon.queue_free()
		item.add_child(_make_icon(type, locked_now))
		var lock: Control = item.get_node(^"Lock") as Control
		item.move_child(lock, -1)
		lock.visible = locked_now
		_subs[type].text = LOCKED_TEXT % StageMakerUnlocks.unlock_text(_locked[type]) if locked_now else ""


func _gui_input(event: InputEvent) -> void:
	# 一覧の外（暗い幕の上）をクリックしたら閉じる。
	var button_event: InputEventMouseButton = event as InputEventMouseButton
	if button_event != null and button_event.pressed:
		accept_event()
		close()


func _make_panel() -> PanelContainer:
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override(&"panel", StageMakerStyle.make_list_box(PANEL_MARGIN))
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", GAP)
	panel.add_child(column)
	var title: Label = Label.new()
	title.text = TITLE_TEXT
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override(&"font_size", TITLE_FONT_SIZE)
	title.add_theme_color_override(&"font_color", StageMakerStyle.LIST_FONT_COLOR)
	column.add_child(title)
	var grid: GridContainer = GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override(&"h_separation", GAP)
	grid.add_theme_constant_override(&"v_separation", GAP)
	column.add_child(grid)
	for type: String in Constants.ENEMY_ORDER:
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
	item.alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 長い名前の列だけ広くならないよう、幅は文字に合わせない。
	item.clip_text = true
	item.add_theme_font_size_override(&"font_size", NAME_FONT_SIZE)
	StageMakerStyle.style_list_item(item, false, ICON_TOP + ICON_SIZE.y, SUB_HEIGHT)
	item.add_child(_make_icon(type, false))
	var lock: StageMakerEnemyMenu.LockMark = StageMakerEnemyMenu.LockMark.new()
	lock.name = "Lock"
	lock.size = LOCK_SIZE
	# 絵の右下の角に重ねる（下の端は絵とそろえて、名前にかからないようにする）。
	lock.position = Vector2((ITEM_SIZE.x + ICON_SIZE.x - LOCK_SIZE.x * 0.5) * 0.5, ICON_TOP + ICON_SIZE.y - LOCK_SIZE.y)
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lock.visible = false
	item.add_child(lock)
	var sub: Label = Label.new()
	sub.add_theme_font_size_override(&"font_size", SUB_FONT_SIZE)
	sub.add_theme_color_override(&"font_color", StageMakerStyle.LIST_SUB_FONT_COLOR)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_child(sub)
	sub.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	sub.offset_top = -SUB_HEIGHT - 2.0
	sub.offset_bottom = -2.0
	_subs[type] = sub
	item.pressed.connect(_on_item_pressed.bind(type))
	_items[type] = item
	return item


func _make_icon(type: String, gray: bool) -> Control:
	var icon: Control = StageMakerOverlay.make_enemy_icon(type, ICON_SIZE, gray)
	icon.name = "Icon"
	icon.position = Vector2((ITEM_SIZE.x - ICON_SIZE.x) * 0.5, ICON_TOP)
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
