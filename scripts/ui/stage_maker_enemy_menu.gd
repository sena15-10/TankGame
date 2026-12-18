class_name StageMakerEnemyMenu
extends Button
## ステージメイクの編集画面の「敵」のボタンと、押すと開く敵の色の一覧。
## 一覧はふだん隠しておき、ボタンを押したときだけ、ボタンの右に出す（15色をいつも並べると左の欄に入りきらず、
## ステージを小さくしないといけないため）。一覧から色を選ぶと、enemy_selected を出して閉じる。
## ボタンには、いま選んでいる（最後に選んだ）色の戦車の絵と、置いた台数を出す。
## 一覧は、本編に出てくる順（Constants.ENEMY_ORDER）に 5 個 × 3 段。この順なら、まだ使えない色が後ろに集まる。
## いちばん下の1行メモ（stage_maker_enemy_note.gd）に、マウスを乗せた色の特徴と置き方のヒントを出す。
## まだ使えない色（本編で初登場の面をクリアしていない色）は、灰色の絵に鍵の印を重ねて出し、押しても選ばない
## （全部の色を並べておくと、「あと何色あるか」が分かって、本編を進める楽しみになるため）。

## 鍵の印（図形で描く。画像は使わない）。四角い本体と、上の半円のつる、かぎ穴。
## 落ち着いた金色に暗いふちを付けて、暗いボタンの上でも鍵の形に見えるようにする（つるが暗い色だと、ただの四角に
## 見えた。明るい金色だと、はじめて遊ぶ人の一覧に 13 個も光って、使える色より先に目に入った）。
class LockMark:
	extends Control
	const BODY_COLOR: Color = Color(0.76, 0.65, 0.38)
	const EDGE_COLOR: Color = Color(0.06, 0.07, 0.1)
	const EDGE_WIDTH: float = 1.0
	## つる・かぎ穴の太さ（印の幅に対する割合）と、つるのいちばん細い太さ（px）。
	const LINE_RATE: float = 0.16
	const MIN_LINE_WIDTH: float = 2.0
	const ARC_POINTS: int = 12

	func _draw() -> void:
		var body: Rect2 = Rect2(0.0, size.y * 0.45, size.x, size.y * 0.55)
		var center: Vector2 = Vector2(size.x * 0.5, body.position.y)
		var line: float = maxf(size.x * LINE_RATE, MIN_LINE_WIDTH)
		draw_arc(center, size.x * 0.3, PI, TAU, ARC_POINTS, EDGE_COLOR, line + EDGE_WIDTH * 2.0)
		draw_rect(body.grow(EDGE_WIDTH), EDGE_COLOR)
		draw_arc(center, size.x * 0.3, PI, TAU, ARC_POINTS, BODY_COLOR, line)
		draw_rect(body, BODY_COLOR)
		var keyhole: Vector2 = Vector2(line, body.size.y * 0.45)
		draw_rect(Rect2(body.get_center() - keyhole * 0.5, keyhole), EDGE_COLOR)

## 一覧から色が選ばれた（type は "gray" など）。
signal enemy_selected(type: String)
## まだ使えない色が押された（理由を出すため。選びはしない）。
signal locked_selected(type: String)

## 一覧のいちばん下の1行メモ（class_name を付けていないので、ここで読みこむ）。
const EnemyNote: GDScript = preload("res://scripts/ui/stage_maker_enemy_note.gd")
## 一覧の1段に並べる数。15色が 5 個 × 3 段にちょうど収まる。
const COLUMNS: int = 5
## 一覧の色のボタンの大きさと、文字の大きさ。列がそろうよう、どの色も同じ大きさにする
## （いちばん長い「ダークレッド」が1行に入る幅）。
const ITEM_SIZE: Vector2 = Vector2(102.0, 60.0)
const ITEM_FONT_SIZE: int = 15
## 一覧の戦車の絵の大きさと、ボタンの上の端からのすきま（px）。名前は絵のすぐ下に出す。
const ICON_SIZE: Vector2 = Vector2(30.0, 30.0)
const ICON_TOP: float = 4.0
const NAME_GAP: float = 1.0
const NAME_BOTTOM: float = 3.0
## 「敵」のボタンに出す絵の大きさと、左のすきま（px）。台数「12/12」の文字と重ならない大きさ。
const BUTTON_ICON_SIZE: Vector2 = Vector2(20.0, 20.0)
const BUTTON_ICON_MARGIN: float = 6.0
## 一覧と、欄のボタン・画面の端・下の段の間のすきまと、下の段（説明の行）の高さ（px）。
const PANEL_GAP: float = 6.0
const BOTTOM_BAR_HEIGHT: float = 34.0
## 一覧の中のすきま（まわり・ボタンの間。px）。
const PANEL_MARGIN: float = 10.0
const ITEM_GAP: int = 6
## 台数の文字の色。上限まで置いたら、もう置けないことが分かるように赤くする。
const COUNT_COLOR: Color = Color(0.9, 0.9, 0.9)
const COUNT_FULL_COLOR: Color = Color(1.0, 0.4, 0.35)
## 鍵の印の大きさ。
const LOCK_SIZE: Vector2 = Vector2(12.0, 14.0)
const ICON_NAME: StringName = &"Icon"
const LOCK_NAME: StringName = &"Lock"
## 一覧の見出しと、その右に出す使える色の数。
const TITLE_TEXT: String = "敵をえらぶ"
const TITLE_FONT_SIZE: int = 16
const UNLOCKED_TEXT: String = "使える色 %d/%d"
const UNLOCKED_FONT_SIZE: int = 14

## 最後に選んだ色。ボタンを押して一覧を開いたときは、まずこの色が選ばれる。
var last_type: String = Constants.ENEMY_ORDER[0]

var _panel: PanelContainer = null
var _items: Dictionary[String, Button] = {}
var _icon: Control = null
var _unlocked_label: Label = null
var _note: EnemyNote = null
## まだ使えない色と、使えるようになる面。
var _locked: Dictionary[String, int] = {}


func _ready() -> void:
	toggle_mode = true
	focus_mode = Control.FOCUS_NONE
	alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pressed.connect(_on_pressed)
	_make_panel()
	set_locked(_locked)
	_show_icon(last_type)
	set_count(0, StageEdit.MAX_ENEMIES)


func is_open() -> bool:
	return _panel.visible


## 一覧を開いている間は、ボタンの説明（ツールチップ）を出さない。一覧はボタンの横に縦長に出るので、
## マウスが少し動いただけで出る説明が、一覧の色（水色・灰＋茶）の上に重なってしまうため。
func _get_tooltip(_at_position: Vector2) -> String:
	return "" if is_open() else tooltip_text


## 一覧を、このボタンのすぐ右に開く（ボタンは左の欄にあるので、右のステージの上に、横から出す）。
## 縦は、ボタンと一覧の真ん中をそろえる（どの段の色にも、マウスをあまり動かさずに届くように）。
## 画面の端からはみ出さず、理由や知らせの出る下の段にも重ならないようにする。
func open() -> void:
	_show_note(last_type)
	_panel.reset_size()
	var panel_size: Vector2 = _panel.get_combined_minimum_size()
	# 窓ではなくゲームの画面の中に収める（横長の全画面で、左右の飾りの枠へはみ出さないように）。
	var area: Rect2 = WideFrame.game_rect(get_viewport())
	var limit: Vector2 = area.end - Vector2(0.0, BOTTOM_BAR_HEIGHT) - panel_size
	_panel.global_position = Vector2(
			clampf(global_position.x + size.x + PANEL_GAP, area.position.x + PANEL_GAP, limit.x - PANEL_GAP),
			clampf(global_position.y + (size.y - panel_size.y) * 0.5, area.position.y + PANEL_GAP, limit.y - PANEL_GAP))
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
		StageMakerStyle.style_list_item(item, locked_now, ICON_TOP + ICON_SIZE.y + NAME_GAP, NAME_BOTTOM)
		var old_icon: Node = item.get_node_or_null(NodePath(ICON_NAME))
		if old_icon != null:
			item.remove_child(old_icon)
			old_icon.queue_free()
		item.add_child(_make_item_icon(type, locked_now))
		var lock: Control = item.get_node(NodePath(LOCK_NAME)) as Control
		# 鍵の印が絵の下にかくれないよう、いちばん上に描く。
		item.move_child(lock, -1)
		lock.visible = locked_now
	_unlocked_label.text = UNLOCKED_TEXT % [_items.size() - _locked.size(), _items.size()]
	_show_note(last_type)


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


## 見出し・メモ・ボタンの間のクリックでは閉じない。並びから外した（top_level）部品では、クリックが後ろの
## ステージメイクへ抜けて「一覧の外のクリック」と同じに扱われ、一覧が閉じてしまうので、ここで止める。
func _on_panel_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		_panel.accept_event()


## いちばん下のメモを、type の文にする。マウスがボタンの間のすきまや一覧の外へ出ても、消さずに残す
## （文がちらつかず、読み終わるまで待てるように）。
func _show_note(type: String) -> void:
	_note.show_note(type, unlock_stage(type))


func _show_icon(type: String) -> void:
	if _icon != null:
		remove_child(_icon)
		_icon.queue_free()
	_icon = StageMakerOverlay.make_enemy_icon(type, BUTTON_ICON_SIZE)
	_icon.position = Vector2(BUTTON_ICON_MARGIN, (custom_minimum_size.y - BUTTON_ICON_SIZE.y) * 0.5)
	add_child(_icon)


## 一覧を作る。欄の並び（HBoxContainer）に入れると場所を動かせないので、並びから外して（top_level）自分で置く。
func _make_panel() -> void:
	_panel = PanelContainer.new()
	_panel.name = "EnemyPanel"
	_panel.top_level = true
	_panel.visible = false
	_panel.add_theme_stylebox_override(&"panel", StageMakerStyle.make_list_box(PANEL_MARGIN))
	_panel.gui_input.connect(_on_panel_input)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", ITEM_GAP)
	_panel.add_child(column)
	column.add_child(_make_title_row())
	var grid: GridContainer = GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override(&"h_separation", ITEM_GAP)
	grid.add_theme_constant_override(&"v_separation", ITEM_GAP)
	for type: String in Constants.ENEMY_ORDER:
		grid.add_child(_make_item(type))
	column.add_child(grid)
	_note = EnemyNote.new()
	column.add_child(_note)
	add_child(_panel)


## 見出しの行。左に「敵をえらぶ」、右に使える色の数。
func _make_title_row() -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	var title: Label = _make_label(TITLE_FONT_SIZE, StageMakerStyle.LIST_FONT_COLOR)
	title.text = TITLE_TEXT
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	_unlocked_label = _make_label(UNLOCKED_FONT_SIZE, StageMakerStyle.LIST_SUB_FONT_COLOR)
	_unlocked_label.name = "UnlockedLabel"
	row.add_child(_unlocked_label)
	return row


## 色のボタン1つ。上に戦車の絵、下に色の名前（白と灰など、絵だけでは見分けにくい色があるため、名前もいつも出す）。
func _make_item(type: String) -> Button:
	var item: Button = Button.new()
	item.name = "EnemyButton_%s" % type
	item.text = Constants.ENEMY_LABELS[type]
	item.toggle_mode = true
	item.focus_mode = Control.FOCUS_NONE
	item.custom_minimum_size = ITEM_SIZE
	# 文字の幅でボタンが広がると、その列だけ広くなって並びがくずれるので、幅は文字に合わせない。
	item.clip_text = true
	item.add_theme_font_size_override(&"font_size", ITEM_FONT_SIZE)
	var lock: LockMark = LockMark.new()
	lock.name = LOCK_NAME
	lock.size = LOCK_SIZE
	# 絵の右下の角に重ねる（下の端は絵とそろえて、名前にかからないようにする）。
	lock.position = Vector2((ITEM_SIZE.x + ICON_SIZE.x - LOCK_SIZE.x * 0.5) * 0.5, ICON_TOP + ICON_SIZE.y - LOCK_SIZE.y)
	lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	item.add_child(lock)
	item.pressed.connect(_on_item_pressed.bind(type))
	item.mouse_entered.connect(_show_note.bind(type))
	_items[type] = item
	return item


func _make_label(font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	return label


func _make_item_icon(type: String, gray: bool) -> Control:
	var item_icon: Control = StageMakerOverlay.make_enemy_icon(type, ICON_SIZE, gray)
	item_icon.name = ICON_NAME
	item_icon.position = Vector2((ITEM_SIZE.x - ICON_SIZE.x) * 0.5, ICON_TOP)
	item_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return item_icon
