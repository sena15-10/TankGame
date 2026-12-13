class_name StageMakerEnemyMenu
extends Button
## ステージメイクの編集画面の「敵」のボタンと、押すと開く敵の色の一覧。
## 一覧はふだん隠しておき、ボタンを押したときだけ、ボタンの右に出す（12色をいつも並べると欄が2行になり、
## ステージを小さくしないと入らないため）。一覧から色を選ぶと、enemy_selected を出して閉じる。
## ボタンには、いま選んでいる（最後に選んだ）色の戦車の絵と、置いた台数を出す。
## まだ使えない色（本編で初登場の面をクリアしていない色）は、白黒の絵に鍵の印を重ねて出し、押しても選ばない
## （全部の色を並べておくと、「あと何色あるか」が分かって、本編を進める楽しみになるため）。

## 鍵の印（図形で描く。画像は使わない）。四角い本体と、上の半円のつる。
class LockMark:
	extends Control
	const BODY_COLOR: Color = Color(0.95, 0.8, 0.3)
	const EDGE_COLOR: Color = Color(0.25, 0.2, 0.1)
	const SHACKLE_WIDTH: float = 2.0
	const ARC_POINTS: int = 12

	func _draw() -> void:
		var body: Rect2 = Rect2(0.0, size.y * 0.45, size.x, size.y * 0.55)
		var center: Vector2 = Vector2(size.x * 0.5, body.position.y)
		draw_arc(center, size.x * 0.3, PI, TAU, ARC_POINTS, EDGE_COLOR, SHACKLE_WIDTH)
		draw_rect(body, BODY_COLOR)
		draw_rect(body, EDGE_COLOR, false, 1.0)

## 一覧から色が選ばれた（type は "gray" など）。
signal enemy_selected(type: String)
## まだ使えない色が押された（理由を出すため。選びはしない）。
signal locked_selected(type: String)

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
## 鍵の印の大きさと、まだ使えない色の名前の文字の色。
const LOCK_SIZE: Vector2 = Vector2(10.0, 12.0)
const LOCKED_TEXT_COLOR: Color = Color(0.55, 0.55, 0.55)
const ICON_NAME: StringName = &"Icon"
## 一覧の地の色と縁。うすいと、後ろのステージの壁や床とまぎれて読みにくいため、ほぼ不透明の暗い色にする。
const PANEL_COLOR: Color = Color(0.1, 0.095, 0.09, 0.97)
const PANEL_EDGE_COLOR: Color = Color(0.5, 0.47, 0.42)
const PANEL_MARGIN: float = 6.0
## 色のボタンの間のすきま（px）。
const ITEM_GAP: int = 4
## 絵と名前の間のすきま（px）。
const NAME_GAP: float = 4.0
const LOCK_NAME: StringName = &"Lock"

## 最後に選んだ色。ボタンを押して一覧を開いたときは、まずこの色が選ばれる。
var last_type: String = Constants.ENEMY_LABELS.keys()[0]

var _panel: PanelContainer = null
var _items: Dictionary[String, Button] = {}
var _icon: Control = null
## まだ使えない色と、使えるようになる面。
var _locked: Dictionary[String, int] = {}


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


## 一覧を、このボタンのすぐ右に開く（ボタンは左の欄にあるので、右のステージの上に、横から出す）。
## 下の端はボタンの下の端にそろえ、画面の上下からは、はみ出さないようにする。
func open() -> void:
	_panel.reset_size()
	var panel_size: Vector2 = _panel.get_combined_minimum_size()
	var screen: Vector2 = get_viewport_rect().size
	var top: float = global_position.y + size.y - panel_size.y
	_panel.global_position = Vector2(
			clampf(global_position.x + size.x + PANEL_GAP, PANEL_GAP, screen.x - panel_size.x - PANEL_GAP),
			clampf(top, PANEL_GAP, screen.y - panel_size.y - PANEL_GAP))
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


## まだ使えない色（type → 使えるようになる面）を決めて、一覧の見た目を変える。
func set_locked(locked: Dictionary[String, int]) -> void:
	_locked = locked
	for type: String in _items:
		var item: Button = _items[type]
		var locked_now: bool = _locked.has(type)
		var old_icon: Node = item.get_node_or_null(NodePath(ICON_NAME))
		if old_icon != null:
			item.remove_child(old_icon)
			old_icon.queue_free()
		item.add_child(_make_item_icon(type, locked_now))
		var lock: Control = item.get_node(NodePath(LOCK_NAME)) as Control
		# 鍵の印が絵の下にかくれないよう、いちばん上に描く。
		item.move_child(lock, -1)
		lock.visible = locked_now
		for color_name: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color"]:
			if locked_now:
				item.add_theme_color_override(color_name, LOCKED_TEXT_COLOR)
			else:
				item.remove_theme_color_override(color_name)


func is_locked(type: String) -> bool:
	return _locked.has(type)


## type が使えるようになる面（使える色なら 0）。
func unlock_stage(type: String) -> int:
	return _locked.get(type, 0)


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
	# まだ使えない色は選ばない。一覧は開いたままにする（ほかの色をすぐ選べるように）。
	if is_locked(type):
		_items[type].set_pressed_no_signal(false)
		locked_selected.emit(type)
		return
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
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = PANEL_COLOR
	box.border_color = PANEL_EDGE_COLOR
	box.set_border_width_all(2)
	box.set_corner_radius_all(5)
	box.set_content_margin_all(PANEL_MARGIN)
	_panel.add_theme_stylebox_override(&"panel", box)
	var grid: GridContainer = GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override(&"h_separation", ITEM_GAP)
	grid.add_theme_constant_override(&"v_separation", ITEM_GAP)
	_panel.add_child(grid)
	for type: String in Constants.ENEMY_LABELS:
		# 絵を左、色の名前を右に出す（白と灰など、絵だけでは見分けにくい色があるため）。
		var label: String = Constants.ENEMY_LABELS[type]
		var item: Button = Button.new()
		item.name = "EnemyButton_%s" % type
		item.text = label
		item.toggle_mode = true
		item.focus_mode = Control.FOCUS_NONE
		# 名前は、絵の右の空きの真ん中に出す（右寄せだと、「橙」など1文字の名前が絵から離れて見えるため）。
		item.alignment = HORIZONTAL_ALIGNMENT_CENTER
		item.set_meta(StageMakerStyle.TEXT_LEFT_META, ICON_MARGIN + ICON_SIZE.x + NAME_GAP)
		item.custom_minimum_size = ITEM_SIZE + Vector2(float((label.length() - 1) * ITEM_FONT_SIZE), 0.0)
		item.add_theme_font_size_override(&"font_size", ITEM_FONT_SIZE)
		item.add_child(_make_item_icon(type, false))
		var lock: LockMark = LockMark.new()
		lock.name = LOCK_NAME
		lock.size = LOCK_SIZE
		lock.position = Vector2(ICON_MARGIN + ICON_SIZE.x - LOCK_SIZE.x * 0.5, (ITEM_SIZE.y - LOCK_SIZE.y) * 0.5)
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock.visible = false
		item.add_child(lock)
		item.pressed.connect(_on_item_pressed.bind(type))
		grid.add_child(item)
		_items[type] = item
	add_child(_panel)


func _make_item_icon(type: String, gray: bool) -> Control:
	var item_icon: Control = StageMakerOverlay.make_enemy_icon(type, ICON_SIZE, gray)
	item_icon.name = ICON_NAME
	item_icon.position = Vector2(ICON_MARGIN, (ITEM_SIZE.y - ICON_SIZE.y) * 0.5)
	item_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return item_icon
