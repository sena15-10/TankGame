class_name StageMakerWallPage
extends VBoxContainer
## ステージメイクの左の欄の「壁」のページ。木の壁（地形の記号 #）の見た目を、本編にある壁（ふつうの壁・黒い壁）から選ぶ。
## 床と別に選べるようにするため（例: 床は畳、壁は黒）。押すと wall_selected を出す（壁を変えるのは StageMaker）。
## 赤い壁（レンガ）は「地雷で壊れる」の目印なので、ここでは変えない（WallDarkStyle の決まりと同じ）。
## 見た目は「床」のページ（stage_maker_floor_page.gd）とそろえる（見本の絵が上、名前が下）。

## 壁の見た目が選ばれた（style は WallDarkStyle.WALL_NORMAL か WALL_DARK）。
signal wall_selected(style: int)

## 見本の絵の大きさ（px）、文字の大きさ、ボタンの間のすきまは、床のページと同じにする。
## ボタンは、2種類だけで場所があまるので、床より高くして、使う面も出す。
const BUTTON_SIZE: Vector2 = Vector2(92.0, 62.0)
const ICON_SIZE: int = StageMakerFloorPage.ICON_SIZE
const FONT_SIZE: int = StageMakerFloorPage.FONT_SIZE
const GAP: int = StageMakerFloorPage.GAP
## 見本に使う、壁の画像の切り取る大きさ（px）。
const SAMPLE_SIZE: float = StageMakerFloorPage.SAMPLE_SIZE
## 下に出す、ひとことの説明の文字の大きさと色。
const NOTE_FONT_SIZE: int = 11
const NOTE_COLOR: Color = Color(0.75, 0.71, 0.64)
const NOTE_TEXT: String = "赤い壁（レンガ）は\nいつも同じです"

var _buttons: Array[Button] = []


func _ready() -> void:
	add_theme_constant_override(&"separation", GAP)
	for style: int in WallDarkStyle.WALL_STYLE_NAMES.size():
		var button: Button = Button.new()
		button.name = "WallButton%d" % style
		button.text = "%s\n%s" % [WallDarkStyle.WALL_STYLE_NAMES[style], WallDarkStyle.WALL_STYLE_STAGES[style]]
		button.tooltip_text = "木の壁を「%s」にする（本編の %s の壁）。床とは別に選べる" % [
				WallDarkStyle.WALL_STYLE_NAMES[style], WallDarkStyle.WALL_STYLE_STAGES[style]]
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = BUTTON_SIZE
		button.add_theme_font_size_override(&"font_size", FONT_SIZE)
		button.icon = _make_sample(style)
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.add_theme_constant_override(&"icon_max_width", ICON_SIZE)
		button.pressed.connect(func() -> void: wall_selected.emit(style))
		StageMakerStyle.style_button(button)
		add_child(button)
		_buttons.append(button)
	var note: Label = Label.new()
	note.name = "WallNote"
	note.text = NOTE_TEXT
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override(&"font_size", NOTE_FONT_SIZE)
	note.add_theme_color_override(&"font_color", NOTE_COLOR)
	add_child(note)


## 選んでいる壁のボタンだけを、押したままの見た目にする。
func show_wall(style: int) -> void:
	for index: int in _buttons.size():
		_buttons[index].set_pressed_no_signal(index == style)


## 壁の画像の左上を切り取った見本の絵。画像を使わない見た目（VisualStyle.use_images が false）のときは、
## 図形で描くときと同じ上の面の色の四角にする。
static func _make_sample(style: int) -> Texture2D:
	var dark: bool = style == WallDarkStyle.WALL_DARK
	if not VisualStyle.use_images:
		var image: Image = Image.create(ICON_SIZE, ICON_SIZE, false, Image.FORMAT_RGBA8)
		image.fill(WallDarkStyle.TOP_COLOR if dark else WallPainter.WOOD_TOP_COLOR)
		return ImageTexture.create_from_image(image)
	var sample: AtlasTexture = AtlasTexture.new()
	sample.atlas = WallDarkStyle.TEXTURE if dark else WallPainter.WOOD_TEXTURE
	sample.region = Rect2(Vector2.ZERO, Vector2(SAMPLE_SIZE, SAMPLE_SIZE))
	return sample
