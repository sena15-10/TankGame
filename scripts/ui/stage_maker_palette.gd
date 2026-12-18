class_name StageMakerPalette
extends Control
## ステージメイクで Tab を押すと出る、敵の色の大きな一覧。
## 画面いっぱいに全部の色の戦車を大きく並べ、絵を見てクリックで選べる（小さい一覧より絵が大きく、まだ使えない色が
## いつ使えるようになるかも全部いっぺんに見える）。下の欄には、マウスを乗せた色のくわしい説明（特徴・置き方の
## ヒント・速さなどの性能）を出す（stage_maker_enemy_detail.gd。小さい一覧の1行メモでは入りきらないため）。
## 選ぶと閉じる。Tab・Esc・「閉じる」のボタンでも閉じる。
## 並びと色は「敵」のボタンの小さい一覧とそろえる（同じ色が同じ場所にあるので、探し直さなくてよいため）。
## まだ使えない色は灰色の絵に鍵の印を重ね、使えるようになる面を出す（押しても選ばない）。

## 色が選ばれた（type は "gray" など）。
signal enemy_selected(type: String)
## まだ使えない色が押された（理由を出すため。選びはしない）。
signal locked_selected(type: String)

## 1段に並べる数。15 色が 5 個 × 3 段にちょうど収まる（7 個ずつだと、最後の段が 1 個だけになる）。
const COLUMNS: int = StageMakerEnemyMenu.COLUMNS
## 説明の欄（class_name を付けていないので、ここで読みこむ）。
const EnemyDetail: GDScript = preload("res://scripts/ui/stage_maker_enemy_detail.gd")
## 色のボタンの大きさと、戦車の絵の大きさ（px）、名前と下の小さな文字の大きさ。
## 5 個並べて、画面の幅いっぱいに収まる幅。下に説明の欄が入る高さ。
const ITEM_SIZE: Vector2 = Vector2(150.0, 88.0)
const ICON_SIZE: Vector2 = Vector2(42.0, 42.0)
const ICON_TOP: float = 5.0
const NAME_FONT_SIZE: int = 17
const SUB_FONT_SIZE: int = 12
## 名前の下にあける高さ（使えるようになる面の小さな文字の分。px）。
## 15 だと「24 面クリア」の文字がボタンの下のふちにくっついたので、少し広げる。
const SUB_HEIGHT: float = 17.0
## 小さな文字と、ボタンの下のふちの間のすきま（px）。
const SUB_BOTTOM_MARGIN: float = 2.0
## 鍵の印の大きさ。
const LOCK_SIZE: Vector2 = Vector2(17.0, 20.0)
## 画面全体にかける暗い幕（後ろのステージを少し見せて、一覧を目立たせる）。
const DIM_COLOR: Color = Color(0.0, 0.0, 0.0, 0.55)
const PANEL_MARGIN: float = 14.0
## 一覧のまわりにあけるすきま（画面の端から。px）。
const OUTER_MARGIN: int = 6
const GAP: int = 8
const TITLE_TEXT: String = "敵の色をえらぶ（Tab・Esc で閉じる）"
const TITLE_FONT_SIZE: int = 16
## マウスだけで閉じるためのボタン（画面いっぱいなので、一覧の外をクリックして閉じられないため）。
const CLOSE_TEXT: String = "✕ 閉じる"
## 下の欄（説明の行。scenes/ui/stage_maker.tscn の BottomBar の高さ 32px と、すきま 2px）。
## 一覧を開いている間も、使えない色を押したときの知らせなどが読めるよう、欄には幕をかけない。
const BAR_HEIGHT: float = 34.0
const LOCKED_TEXT: String = "%sクリア"

var _items: Dictionary[String, Button] = {}
var _subs: Dictionary[String, Label] = {}
var _locked: Dictionary[String, int] = {}
## 一覧を開いたときに選んでいた色（マウスが色から外れたら、この色の説明にもどす）。
var _selected_type: String = Constants.ENEMY_ORDER[0]
var _detail: EnemyDetail = null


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
	var frame: MarginContainer = MarginContainer.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side: StringName in [&"margin_left", &"margin_right", &"margin_top", &"margin_bottom"]:
		frame.add_theme_constant_override(side, OUTER_MARGIN)
	add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.add_child(_make_panel())


func is_open() -> bool:
	return visible


## 一覧を開く。selected の色のボタンを、選んでいる見た目にする。
func open(selected: String) -> void:
	for type: String in _items:
		_items[type].set_pressed_no_signal(type == selected)
	_selected_type = selected
	_show_detail(selected)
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
	_show_detail(_selected_type)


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
	var title_row: HBoxContainer = HBoxContainer.new()
	column.add_child(title_row)
	var title: Label = Label.new()
	title.text = TITLE_TEXT
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override(&"font_size", TITLE_FONT_SIZE)
	title.add_theme_color_override(&"font_color", StageMakerStyle.LIST_FONT_COLOR)
	title_row.add_child(title)
	var close_button: Button = Button.new()
	close_button.name = "CloseButton"
	close_button.text = CLOSE_TEXT
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.add_theme_font_size_override(&"font_size", TITLE_FONT_SIZE)
	StageMakerStyle.style_button(close_button)
	close_button.pressed.connect(close)
	title_row.add_child(close_button)
	var grid: GridContainer = GridContainer.new()
	grid.columns = COLUMNS
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override(&"h_separation", GAP)
	grid.add_theme_constant_override(&"v_separation", GAP)
	column.add_child(grid)
	for type: String in Constants.ENEMY_ORDER:
		grid.add_child(_make_item(type))
	_detail = EnemyDetail.new()
	_detail.name = "Detail"
	_detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(_detail)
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
	sub.offset_top = -SUB_HEIGHT - SUB_BOTTOM_MARGIN
	sub.offset_bottom = -SUB_BOTTOM_MARGIN
	_subs[type] = sub
	item.pressed.connect(_on_item_pressed.bind(type))
	item.mouse_entered.connect(_show_detail.bind(type))
	item.mouse_exited.connect(func() -> void: _show_detail(_selected_type))
	_items[type] = item
	return item


func _make_icon(type: String, gray: bool) -> Control:
	var icon: Control = StageMakerOverlay.make_enemy_icon(type, ICON_SIZE, gray)
	icon.name = "Icon"
	icon.position = Vector2((ITEM_SIZE.x - ICON_SIZE.x) * 0.5, ICON_TOP)
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


## 説明の欄に type の説明を出す。
func _show_detail(type: String) -> void:
	if _detail != null and _items.has(type):
		_detail.show_enemy(type, _locked.get(type, 0))


func _on_item_pressed(type: String) -> void:
	# まだ使えない色は選ばない。一覧は開いたままにする（ほかの色をすぐ選べるように）。
	if _locked.has(type):
		_items[type].set_pressed_no_signal(false)
		locked_selected.emit(type)
		return
	close()
	enemy_selected.emit(type)
