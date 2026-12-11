class_name StageMakerEnemyMenu
extends Button
## ステージメイクの編集画面の「敵」のボタンと、押すと開く敵の色の一覧。
## 一覧はふだん隠しておき、ボタンを押したときだけ、欄のすぐ上に出す（12色をいつも並べると欄が2行になり、
## ステージを小さくしないと入らないため）。一覧から色を選ぶと、enemy_selected を出して閉じる。
## ボタンには、いま選んでいる（最後に選んだ）色の戦車の絵と、置いた台数を出す。

## 一覧から色が選ばれた（type は "gray" など）。
signal enemy_selected(type: String)

## 一覧の1段に並べる数（12色を 6 個 × 2 段にする）。
const COLUMNS: int = 6
## 一覧の色のボタンの大きさ（幅は名前が1文字のとき。名前が長い色は、そのぶん広げる）と、文字の大きさ。
const ITEM_SIZE: Vector2 = Vector2(64.0, 34.0)
const ITEM_FONT_SIZE: int = 13
## ボタンに出す戦車の絵の大きさと、左のすきま（px）。
const ICON_SIZE: Vector2 = Vector2(20.0, 20.0)
const ICON_MARGIN: float = 6.0
## 一覧と、欄のボタンの間のすきま（px）。
const PANEL_GAP: float = 6.0
## 台数の文字の色。上限まで置いたら、もう置けないことが分かるように赤くする。
const COUNT_COLOR: Color = Color(0.9, 0.9, 0.9)
const COUNT_FULL_COLOR: Color = Color(1.0, 0.4, 0.35)

## 最後に選んだ色。ボタンを押して一覧を開いたときは、まずこの色が選ばれる。
var last_type: String = Constants.ENEMY_LABELS.keys()[0]

var _panel: PanelContainer = null
var _items: Dictionary[String, Button] = {}
var _icon: Control = null


func _ready() -> void:
	toggle_mode = true
	focus_mode = Control.FOCUS_NONE
	alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pressed.connect(_on_pressed)
	_make_panel()
	_show_icon(last_type)
	set_count(0, StageEdit.MAX_ENEMIES)


func is_open() -> bool:
	return _panel.visible


## 一覧を、このボタンのすぐ上に開く（画面の左右からは、はみ出さないようにする）。
func open() -> void:
	_panel.reset_size()
	var panel_size: Vector2 = _panel.get_combined_minimum_size()
	var screen_width: float = get_viewport_rect().size.x
	var left: float = global_position.x + (size.x - panel_size.x) * 0.5
	_panel.global_position = Vector2(clampf(left, PANEL_GAP, screen_width - panel_size.x - PANEL_GAP),
			global_position.y - panel_size.y - PANEL_GAP)
	_panel.show()


func close() -> void:
	_panel.hide()


## いま選んでいる敵の種類に合わせて、見た目を変える（敵を選んでいないときは StageEdit.NO_ENEMY）。
func set_selected(type: String) -> void:
	set_pressed_no_signal(type != StageEdit.NO_ENEMY)
	if type != StageEdit.NO_ENEMY and type != last_type:
		last_type = type
		_show_icon(type)
	for item_type: String in _items:
		_items[item_type].set_pressed_no_signal(item_type == type)


## 置いた台数と上限を出す（例: 「敵 3/8」）。
func set_count(count: int, limit: int) -> void:
	text = "敵 %d/%d" % [count, limit]
	add_theme_color_override(&"font_color", COUNT_FULL_COLOR if count >= limit else COUNT_COLOR)
	add_theme_color_override(&"font_pressed_color", COUNT_FULL_COLOR if count >= limit else COUNT_COLOR)


## ボタンを押したら、最後に選んだ色を選び直して、一覧を開く（開いていたら閉じる）。
func _on_pressed() -> void:
	var was_open: bool = is_open()
	enemy_selected.emit(last_type)
	if was_open:
		close()
	else:
		open()


func _on_item_pressed(type: String) -> void:
	close()
	enemy_selected.emit(type)


func _show_icon(type: String) -> void:
	if _icon != null:
		remove_child(_icon)
		_icon.queue_free()
	_icon = StageMakerOverlay.make_enemy_icon(type, ICON_SIZE)
	_icon.position = Vector2(ICON_MARGIN, (custom_minimum_size.y - ICON_SIZE.y) * 0.5)
	add_child(_icon)


## 一覧を作る。欄の並び（HBoxContainer）に入れると場所を動かせないので、並びから外して（top_level）自分で置く。
func _make_panel() -> void:
	_panel = PanelContainer.new()
	_panel.name = "EnemyPanel"
	_panel.top_level = true
	_panel.visible = false
	var grid: GridContainer = GridContainer.new()
	grid.columns = COLUMNS
	_panel.add_child(grid)
	for type: String in Constants.ENEMY_LABELS:
		# 絵を左、色の名前を右に出す（白と灰など、絵だけでは見分けにくい色があるため）。
		var label: String = Constants.ENEMY_LABELS[type]
		var item: Button = Button.new()
		item.name = "EnemyButton_%s" % type
		item.text = label
		item.toggle_mode = true
		item.focus_mode = Control.FOCUS_NONE
		item.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		item.custom_minimum_size = ITEM_SIZE + Vector2(float((label.length() - 1) * ITEM_FONT_SIZE), 0.0)
		item.add_theme_font_size_override(&"font_size", ITEM_FONT_SIZE)
		var item_icon: Control = StageMakerOverlay.make_enemy_icon(type, ICON_SIZE)
		item_icon.position = Vector2(ICON_MARGIN, (ITEM_SIZE.y - ICON_SIZE.y) * 0.5)
		item.add_child(item_icon)
		item.pressed.connect(_on_item_pressed.bind(type))
		grid.add_child(item)
		_items[type] = item
	add_child(_panel)
