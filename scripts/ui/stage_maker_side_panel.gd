class_name StageMakerSidePanel
extends PanelContainer
## ステージメイクの編集画面の、左の欄。部品を「地形」「スタート位置」「敵」の3つに分けて、縦に並べる。
## 下の1列にボタンを全部並べていたときは、11個のボタンが同じ大きさでぎゅうぎゅうになり、
## どれが何の仲間か・どれが大事かが分かりにくかったため、仲間ごとに見出しを付けて分ける。
## ボタンの右上には数字キーを小さく出す（キーを覚えていなくても、見ればすぐ使えるように）。
## 上に「タブ」を並べて、ページを切りかえられる（「部品」「床」「壁」）。ページが1つのときは、タブは出さない。
## 部品のボタンそのものは StageMaker が作って、add_part_button で入れる（押したときの動きは StageMaker が持つ）。

## 欄の中のすきまと、見出しの文字の大きさ・色。
const MARGIN: float = 6.0
const SECTION_GAP: int = 4
const HEADER_FONT_SIZE: int = 12
const HEADER_COLOR: Color = Color(0.75, 0.71, 0.64)
## 地形のボタンと、スタート位置のボタンの大きさ、文字の大きさ。どちらも1列に並べる
## （スタート位置を2列にすると、幅が狭くて名前と右上のキーの文字が重なったため）。
const TERRAIN_BUTTON_SIZE: Vector2 = Vector2(92.0, 32.0)
const START_BUTTON_SIZE: Vector2 = Vector2(92.0, 26.0)
const PART_FONT_SIZE: int = 14
## ボタンの右上に出すキーの文字（小さく、うすく。ボタンの名前のじゃまをしないように）。
const KEY_FONT_SIZE: int = 10
const KEY_COLOR: Color = Color(0.72, 0.68, 0.62)
const KEY_MARGIN: Vector2 = Vector2(4.0, 1.0)
const KEY_NAME: StringName = &"Key"
## 敵の見出しの下に出す、いま選んでいる（最後に選んだ）色の名前の文字。
## いちばん長い「色: ダークレッド」が、ボタンの幅（92px）に収まる大きさにする（はみ出すと、欄が広がってステージにかかるため）。
const ENEMY_NAME_FONT_SIZE: int = 12
## 欄の地の色（ステージの外の暗い色より少し明るくして、欄だと分かるようにする）と、右の縁の色。
const PANEL_COLOR: Color = Color(0.13, 0.12, 0.11)
const EDGE_COLOR: Color = Color(0.03, 0.03, 0.03)
## タブのボタンの高さと文字の大きさ。
const TAB_HEIGHT: float = 26.0
const TAB_FONT_SIZE: int = 13

## タブが切りかわった（index は add_page の順。0 から）。
signal page_changed(index: int)
## 「床」のページで床が選ばれた（area は FloorPainter.FLOOR_TEXTURES の番号）。
signal floor_selected(area: int)
## 「壁」のページで壁の見た目が選ばれた（style は WallDarkStyle.WALL_NORMAL か WALL_DARK）。
signal wall_selected(style: int)

var _box: VBoxContainer = null
var _tab_row: HBoxContainer = null
var _tabs: Array[Button] = []
var _pages: Array[Control] = []
var _parts_page: VBoxContainer = null
var _terrain_box: VBoxContainer = null
var _start_grid: GridContainer = null
var _enemy_name: Label = null
var _floor_page: StageMakerFloorPage = null
var _wall_page: StageMakerWallPage = null


func _ready() -> void:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = PANEL_COLOR
	box.border_color = EDGE_COLOR
	box.border_width_right = 1
	box.set_content_margin_all(MARGIN)
	add_theme_stylebox_override(&"panel", box)
	_box = VBoxContainer.new()
	_box.name = "Box"
	_box.add_theme_constant_override(&"separation", SECTION_GAP)
	_tab_row = HBoxContainer.new()
	_tab_row.name = "Tabs"
	_tab_row.visible = false
	_box.add_child(_tab_row)
	add_child(_box)
	_make_parts_page()


## 地形のボタン（木の壁・赤い壁・穴）を入れる並び。確認用シーンが %Parts で探すので、名前を付けておく。
func terrain_box() -> VBoxContainer:
	return _terrain_box


## 部品のボタンを入れる。is_start なら「スタート位置」の並びに、そうでなければ「地形」の並びに入れる。
## key_text は右上に出すキー（例: "1"）。スタート位置は「地形」より小さいボタンにする（地形より置く回数が少ないため）。
func add_part_button(button: Button, key_text: String, is_start: bool) -> void:
	button.custom_minimum_size = START_BUTTON_SIZE if is_start else TERRAIN_BUTTON_SIZE
	button.add_theme_font_size_override(&"font_size", PART_FONT_SIZE)
	# 左寄せにして、右上のキーの文字と名前が重ならないようにする。
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	add_key_mark(button, key_text)
	# 置き場所の型（GridContainer と VBoxContainer）がちがうので、三項演算子ではなく if で選ぶ（警告を出さないため）。
	var parent: Container = _terrain_box
	if is_start:
		parent = _start_grid
	parent.add_child(button)


## button の右上に、キーの文字を小さく出す。
static func add_key_mark(button: Button, key_text: String) -> void:
	var key: Label = Label.new()
	key.name = KEY_NAME
	key.text = key_text
	key.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key.add_theme_font_size_override(&"font_size", KEY_FONT_SIZE)
	key.add_theme_color_override(&"font_color", KEY_COLOR)
	key.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	key.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	key.position = Vector2(-KEY_MARGIN.x, KEY_MARGIN.y)
	key.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	button.add_child(key)


## いま選んでいる（最後に選んだ）敵の色の名前を出す。絵の色だけでは見分けにくい人がいるため、名前でも出す。
func show_enemy_name(type: String) -> void:
	_enemy_name.text = "色: %s" % Constants.ENEMY_LABELS.get(type, "")


## 「全部消す」のボタンを、「部品」のページのいちばん下に、見出し「まとめて」を付けて入れる。
func add_clear_button(button: Button) -> void:
	button.custom_minimum_size = START_BUTTON_SIZE
	button.add_theme_font_size_override(&"font_size", PART_FONT_SIZE)
	_parts_page.add_child(_make_header("まとめて"))
	_parts_page.add_child(button)


## 「床」のページ（scripts/ui/stage_maker_floor_page.gd）を作って、タブを出す。
func add_floor_page() -> void:
	_floor_page = StageMakerFloorPage.new()
	_floor_page.name = "FloorPage"
	_floor_page.floor_selected.connect(func(area: int) -> void: floor_selected.emit(area))
	add_page("床", _floor_page)


## 選んでいる床のボタンを、押したままの見た目にする（area は FloorPainter.FLOOR_TEXTURES の番号）。
func show_floor(area: int) -> void:
	if _floor_page != null:
		_floor_page.show_floor(area)


## 「壁」のページ（scripts/ui/stage_maker_wall_page.gd）を作って、タブを出す。
func add_wall_page() -> void:
	_wall_page = StageMakerWallPage.new()
	_wall_page.name = "WallPage"
	_wall_page.wall_selected.connect(func(style: int) -> void: wall_selected.emit(style))
	add_page("壁", _wall_page)


## 選んでいる壁のボタンを、押したままの見た目にする（style は WallDarkStyle.WALL_NORMAL か WALL_DARK）。
func show_wall(style: int) -> void:
	if _wall_page != null:
		_wall_page.show_wall(style)


## ページを足す。2つ目を足したときから、上にタブを出す。
func add_page(title: String, page: Control) -> void:
	var tab: Button = Button.new()
	tab.name = "Tab%d" % _pages.size()
	tab.text = title
	tab.toggle_mode = true
	tab.focus_mode = Control.FOCUS_NONE
	tab.custom_minimum_size = Vector2(0.0, TAB_HEIGHT)
	tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab.add_theme_font_size_override(&"font_size", TAB_FONT_SIZE)
	tab.pressed.connect(show_page.bind(_pages.size()))
	StageMakerStyle.style_button(tab)
	_tab_row.add_child(tab)
	_tabs.append(tab)
	_pages.append(page)
	if page.get_parent() == null:
		_box.add_child(page)
	_tab_row.visible = _pages.size() > 1
	show_page(current_page())


## いま出しているページの番号。
func current_page() -> int:
	for index: int in _pages.size():
		if _pages[index].visible:
			return index
	return 0


func show_page(index: int) -> void:
	for page_index: int in _pages.size():
		_pages[page_index].visible = page_index == index
		_tabs[page_index].set_pressed_no_signal(page_index == index)
	page_changed.emit(index)


func _make_parts_page() -> void:
	_parts_page = VBoxContainer.new()
	_parts_page.name = "PartsPage"
	_parts_page.add_theme_constant_override(&"separation", SECTION_GAP)
	_parts_page.add_child(_make_header("地形"))
	_terrain_box = VBoxContainer.new()
	# 確認用シーンが %Parts で地形のボタンを探すので、ステージメイクの中で一意の名前にしておく。
	_terrain_box.name = "Parts"
	_terrain_box.add_theme_constant_override(&"separation", SECTION_GAP)
	_parts_page.add_child(_terrain_box)
	_parts_page.add_child(_make_header("スタート位置"))
	_start_grid = GridContainer.new()
	_start_grid.name = "Starts"
	_start_grid.columns = 1
	_start_grid.add_theme_constant_override(&"h_separation", SECTION_GAP)
	_start_grid.add_theme_constant_override(&"v_separation", SECTION_GAP)
	_parts_page.add_child(_start_grid)
	_parts_page.add_child(_make_header("敵"))
	# 「敵」のボタンはシーンに置いてあるので、この並びに移す（一覧を開く動きは StageMakerEnemyMenu が持つ）。
	var enemy_menu: Control = get_node_or_null(^"EnemyMenu") as Control
	if enemy_menu != null:
		enemy_menu.reparent(_parts_page, false)
	_enemy_name = Label.new()
	_enemy_name.name = "EnemyName"
	_enemy_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_enemy_name.add_theme_font_size_override(&"font_size", ENEMY_NAME_FONT_SIZE)
	_parts_page.add_child(_enemy_name)
	_box.add_child(_parts_page)
	# owner は、木に入ってからでないと決められない。
	_terrain_box.owner = owner
	_terrain_box.unique_name_in_owner = true
	# 移した「敵」のボタンは owner が外れ、%EnemyMenu で探せなくなるので、付け直す
	# （StageMaker と確認用シーンが %EnemyMenu で探すため）。
	var moved: Node = _parts_page.get_node_or_null(^"EnemyMenu")
	if moved != null:
		moved.owner = owner
		moved.unique_name_in_owner = true
	add_page("部品", _parts_page)


func _make_header(title: String) -> Label:
	var header: Label = Label.new()
	header.name = "Header_%s" % title
	header.text = title
	header.add_theme_font_size_override(&"font_size", HEADER_FONT_SIZE)
	header.add_theme_color_override(&"font_color", HEADER_COLOR)
	return header
