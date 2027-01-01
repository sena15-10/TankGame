class_name StageMakerTouchChooser
extends Control
## タッチのステージメイクで、「置くもの」のボタンを押すと出る、大きな一覧（仕様書 4-1）。
## PC の左の欄（部品・床・壁のタブ）は、ボタンが小さくて指では押しにくいので、タッチのときは欄を隠し、
## かわりにここへ全部を指の大きさで並べる: 木の壁・赤い壁・穴・敵（色の大きな一覧を開く）・1P〜4P・床・壁の見た目・全部消す。
## 「消す」の道具は並べない（タッチでは「消す」ボタンがあるため）。選ぶと閉じる。「✕ 閉じる」か暗い所でも閉じる。
## 何を選んでいるかは StageMaker が持つ。ここは合図を出すだけ（見た目は Tab の色の一覧 StageMakerPalette とそろえる）。

signal part_chosen(part: StageEdit.Part)
## 「敵」が押された（色の大きな一覧を開く）。
signal enemy_chosen
signal floor_chosen(area: int)
signal wall_chosen(style: int)
signal clear_chosen

const TITLE_TEXT: String = "置くものをえらぶ"
const CLOSE_TEXT: String = StageMakerPalette.CLOSE_TEXT
const ENEMY_TEXT: String = "敵 %d/%d"
const ENEMY_SELECTED_TEXT: String = "敵（%s）%d/%d"
const FLOOR_HEADER: String = "床"
const WALL_HEADER: String = "木の壁の見た目"
const CLEAR_TEXT: String = StageMakerParts.CLEAR_LABEL
## 1段に並べる部品の数（上の段: 木の壁・赤い壁・穴・敵、下の段: 1P〜4P）。
const COLUMNS: int = 4
## ボタンの大きさ（指で押しやすい高さ。ゲームの画面の px）と文字の大きさ。
const PART_SIZE: Vector2 = Vector2(176.0, 70.0)
const PART_FONT_SIZE: int = 22
const SWATCH_SIZE: int = 30
const LOOK_SIZE: Vector2 = Vector2(140.0, 86.0)
const LOOK_FONT_SIZE: int = 15
const LOOK_ICON_SIZE: int = 30
## 床は9種類あるので、2段に分けて並べる。2段でも画面に収まるよう、壁のボタンより低くし、見本の絵は左に置く。
const FLOOR_COLUMNS: int = 5
const FLOOR_SIZE: Vector2 = Vector2(140.0, 54.0)
const FLOOR_FONT_SIZE: int = 13
const CLOSE_SIZE: Vector2 = Vector2(150.0, 52.0)
const CLEAR_SIZE: Vector2 = Vector2(170.0, 60.0)
const TITLE_FONT_SIZE: int = 22
const HEADER_FONT_SIZE: int = 16
const GAP: int = 8
const PANEL_MARGIN: float = 14.0

var _part_buttons: Array[Button] = []
var _enemy_button: Button = null
var _floor_buttons: Array[Button] = []
var _wall_buttons: Array[Button] = []


func _init() -> void:
	name = "TouchChooser"
	# 開いている間は、後ろのステージに指を通さない。
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 下の段（置けないわけなどが出る行）には、幕をかけない（色の一覧と同じ）。
	offset_bottom = -StageMakerPalette.BAR_HEIGHT
	var dim: ColorRect = ColorRect.new()
	dim.color = StageMakerPalette.DIM_COLOR
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center: CenterContainer = CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override(&"panel", StageMakerStyle.make_list_box(PANEL_MARGIN))
	center.add_child(panel)
	var column: VBoxContainer = VBoxContainer.new()
	column.add_theme_constant_override(&"separation", GAP)
	panel.add_child(column)
	column.add_child(_make_title_row())
	column.add_child(_make_parts())
	column.add_child(_make_header(FLOOR_HEADER))
	var floors: GridContainer = GridContainer.new()
	floors.columns = FLOOR_COLUMNS
	floors.add_theme_constant_override(&"h_separation", GAP)
	floors.add_theme_constant_override(&"v_separation", GAP)
	for area: int in FloorPainter.FLOOR_TEXTURES.size():
		# 見本の絵は、PC の「床」のページと同じものを使う（同じ床が同じ絵に見えるように）。
		var button: Button = _make_floor_button(area)
		button.pressed.connect(_choose.bind(floor_chosen, area))
		floors.add_child(button)
		_floor_buttons.append(button)
	column.add_child(floors)
	column.add_child(_make_header(WALL_HEADER))
	var walls: HBoxContainer = _make_row()
	for style: int in WallDarkStyle.WALL_STYLE_NAMES.size():
		var button: Button = _make_look_button("WallChoice%d" % style, WallDarkStyle.WALL_STYLE_NAMES[style],
				WallDarkStyle.WALL_STYLE_STAGES[style], StageMakerWallPage._make_sample(style))
		button.pressed.connect(_choose.bind(wall_chosen, style))
		walls.add_child(button)
		_wall_buttons.append(button)
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	walls.add_child(spacer)
	# 「全部消す」は、よく使うボタンから離して右下に置く（うっかり押さないように。押しても、消す前に確かめる）。
	var clear: Button = _make_button("ClearChoice", CLEAR_TEXT, CLEAR_SIZE, PART_FONT_SIZE, false)
	clear.size_flags_vertical = Control.SIZE_SHRINK_END
	clear.pressed.connect(func() -> void:
		hide()
		clear_chosen.emit())
	walls.add_child(clear)
	column.add_child(walls)


## 一覧を開く。maker がいま選んでいるもの（部品か敵の色・床・壁）を、選んでいる見た目にする。
func open(maker: StageMaker) -> void:
	var enemy: bool = maker.selected_enemy != StageEdit.NO_ENEMY
	for index: int in _part_buttons.size():
		_part_buttons[index].set_pressed_no_signal(not enemy and index == int(maker.selected_part))
	_enemy_button.set_pressed_no_signal(enemy)
	var count: int = maker.data.enemy_cells.size()
	_enemy_button.text = ENEMY_SELECTED_TEXT % [Constants.ENEMY_LABELS[maker.selected_enemy], count,
			maker.max_enemies] if enemy else ENEMY_TEXT % [count, maker.max_enemies]
	for index: int in _floor_buttons.size():
		_floor_buttons[index].set_pressed_no_signal(index == maker.floor_area())
	for index: int in _wall_buttons.size():
		_wall_buttons[index].set_pressed_no_signal(index == WallDarkStyle.style_of(maker.data))
	show()


func _gui_input(event: InputEvent) -> void:
	# 一覧の外（暗い幕の上）を押したら閉じる。
	var button_event: InputEventMouseButton = event as InputEventMouseButton
	if button_event != null and button_event.pressed:
		accept_event()
		UiSound.play(UiSound.Kind.MOVE)
		hide()


## 閉じてから、合図 chosen を value を付けて出す。
func _choose(chosen: Signal, value: int) -> void:
	hide()
	chosen.emit(value)


func _make_title_row() -> HBoxContainer:
	var row: HBoxContainer = _make_row()
	var title: Label = Label.new()
	title.text = TITLE_TEXT
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override(&"font_size", TITLE_FONT_SIZE)
	title.add_theme_color_override(&"font_color", StageMakerStyle.LIST_FONT_COLOR)
	row.add_child(title)
	var close: Button = _make_button("CloseButton", CLOSE_TEXT, CLOSE_SIZE, PART_FONT_SIZE, false)
	close.pressed.connect(hide)
	row.add_child(close)
	return row


## 上の段に 木の壁・赤い壁・穴・敵、下の段に 1P〜4P を並べる。
func _make_parts() -> GridContainer:
	var grid: GridContainer = GridContainer.new()
	grid.columns = COLUMNS
	grid.add_theme_constant_override(&"h_separation", GAP)
	grid.add_theme_constant_override(&"v_separation", GAP)
	for index: int in StageMaker.PART_LABELS.size():
		var part: StageEdit.Part = index as StageEdit.Part
		var button: Button = _make_button("PartChoice%d" % index, StageMaker.PART_LABELS[index], PART_SIZE,
				PART_FONT_SIZE, true)
		button.icon = StageMakerStyle.make_swatch(part, SWATCH_SIZE)
		button.pressed.connect(_choose.bind(part_chosen, index))
		grid.add_child(button)
		_part_buttons.append(button)
		if part == StageEdit.Part.HOLE:
			_enemy_button = _make_button("EnemyChoice", ENEMY_TEXT % [0, 0], PART_SIZE, PART_FONT_SIZE, true)
			_enemy_button.pressed.connect(func() -> void:
				hide()
				enemy_chosen.emit())
			grid.add_child(_enemy_button)
	return grid


## 床のボタン（見本の絵が左、名前と使う面が右。ステージメイクだけの床は、使う面がないので名前だけ）。
func _make_floor_button(area: int) -> Button:
	var text: String = "%s\n%s" % [FloorPainter.FLOOR_NAMES[area], FloorPainter.FLOOR_STAGES[area]]
	var button: Button = _make_button("FloorChoice%d" % area, text.strip_edges(), FLOOR_SIZE, FLOOR_FONT_SIZE, true)
	button.icon = StageMakerFloorPage._make_sample(area)
	button.add_theme_constant_override(&"icon_max_width", LOOK_ICON_SIZE)
	return button


## 壁の見た目のボタン（見本の絵が上、名前と使う面が下）。
func _make_look_button(node_name: String, title: String, stages: String, sample: Texture2D) -> Button:
	var button: Button = _make_button(node_name, "%s\n%s" % [title, stages], LOOK_SIZE, LOOK_FONT_SIZE, true)
	button.icon = sample
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	button.add_theme_constant_override(&"icon_max_width", LOOK_ICON_SIZE)
	return button


func _make_button(node_name: String, text: String, button_size: Vector2, font_size: int, toggle: bool) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.text = text
	button.toggle_mode = toggle
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = button_size
	button.add_theme_font_size_override(&"font_size", font_size)
	StageMakerStyle.style_button(button)
	return button


func _make_row() -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", GAP)
	return row


func _make_header(title: String) -> Label:
	var header: Label = Label.new()
	header.text = title
	header.add_theme_font_size_override(&"font_size", HEADER_FONT_SIZE)
	header.add_theme_color_override(&"font_color", StageMakerStyle.LIST_SUB_FONT_COLOR)
	return header
