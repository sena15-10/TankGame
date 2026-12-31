class_name PowerModeButton
extends Button
## 「強化なし」「強化あり」をえらぶ大きなボタン（仕様書 4-8）。左に絵、右に名前・説明・小さな札を並べる。
## 色はタイトル画面のボタンと同じ（title_theme.tres）。選んでいるほうは黄色になる。

const BUTTON_SIZE: Vector2 = Vector2(600.0, 132.0)
const THEME: Theme = preload("res://scenes/ui/title_theme.tres")
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const MARGIN: int = 18
const SEPARATION: int = 18
const LINE_SEPARATION: int = 4
const TAG_SEPARATION: int = 8
const PICTURE_SIZE: float = 84.0
const TANK_SIZE: float = 60.0
const PART_ICON_SIZE: float = 38.0
const PICTURE_COLOR: Color = Color(0.11, 0.13, 0.19)
const PICTURE_CORNER_RADIUS: int = 10
const TITLE_FONT_SIZE: int = 28
const NOTE_FONT_SIZE: int = 17
const TAG_FONT_SIZE: int = 14
const TEXT_COLOR: Color = Color(0.3, 0.17, 0.06)
const TAG_MARGIN: float = 8.0
const TAG_CORNER_RADIUS: int = 6


## parts は、絵の下に並べるパーツの名前（空なら、戦車だけを大きく出す）。tags は [文字, 地の色] の並び。
func setup(title: String, note: String, parts: Array[StringName], tags: Array[Array]) -> void:
	theme = THEME
	custom_minimum_size = BUTTON_SIZE
	size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	mouse_entered.connect(grab_focus)
	var row: HBoxContainer = HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, MARGIN)
	row.add_theme_constant_override(&"separation", SEPARATION)
	_ignore_mouse(row)
	add_child(row)
	row.add_child(_make_picture(parts))
	var lines: VBoxContainer = VBoxContainer.new()
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override(&"separation", LINE_SEPARATION)
	_ignore_mouse(lines)
	row.add_child(lines)
	lines.add_child(_make_label(title, TITLE_FONT_SIZE, TEXT_COLOR))
	lines.add_child(_make_label(note, NOTE_FONT_SIZE, TEXT_COLOR))
	var tag_row: HBoxContainer = HBoxContainer.new()
	tag_row.add_theme_constant_override(&"separation", TAG_SEPARATION)
	_ignore_mouse(tag_row)
	lines.add_child(tag_row)
	for tag: Array in tags:
		tag_row.add_child(_make_tag(tag[0], tag[1]))


## 暗い地の上に自機を出し、その右にパーツの絵を並べる。
func _make_picture(parts: Array[StringName]) -> PanelContainer:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = PICTURE_COLOR
	style.set_corner_radius_all(PICTURE_CORNER_RADIUS)
	style.content_margin_left = TAG_MARGIN
	style.content_margin_right = TAG_MARGIN
	var panel: PanelContainer = PanelContainer.new()
	panel.add_theme_stylebox_override(&"panel", style)
	panel.custom_minimum_size = Vector2(PICTURE_SIZE * 2.0, PICTURE_SIZE)
	_ignore_mouse(panel)
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	_ignore_mouse(row)
	panel.add_child(row)
	var tank: StageIntro.TankIcon = StageIntro.TankIcon.new(PLAYER_STATS.body_color, PLAYER_STATS.body_color)
	tank.custom_minimum_size = Vector2.ONE * TANK_SIZE
	tank.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(tank)
	if parts.is_empty() or not VisualStyle.use_images:
		return panel
	var grid: GridContainer = GridContainer.new()
	grid.columns = 2
	grid.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_ignore_mouse(grid)
	row.add_child(grid)
	for id: StringName in parts:
		var part_icon: TextureRect = TextureRect.new()
		part_icon.texture = load(PowerUpCard.ICON_PATH_FORMAT % id) as Texture2D
		part_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		part_icon.custom_minimum_size = Vector2.ONE * PART_ICON_SIZE
		_ignore_mouse(part_icon)
		grid.add_child(part_icon)
	return panel


func _make_tag(tag_text: String, color: Color) -> Label:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(TAG_CORNER_RADIUS)
	style.content_margin_left = TAG_MARGIN
	style.content_margin_right = TAG_MARGIN
	var label: Label = _make_label(tag_text, TAG_FONT_SIZE, Color.WHITE)
	label.add_theme_stylebox_override(&"normal", style)
	return label


static func _make_label(label_text: String, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = label_text
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	_ignore_mouse(label)
	return label


## 中の絵や文字の上でも、ボタンとして押せるようにする。
static func _ignore_mouse(control: Control) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
