class_name StageMakerFloorPage
extends VBoxContainer
## ステージメイクの左の欄の「床」のページ。本編の床（木の板・畳・テーブルクロス・濃い木の机・コンクリート）を、
## 画像の見本・名前・使う面を付けたボタンにして、縦に並べる。押すと floor_selected を出す（床を変えるのは StageMaker）。
## 名前（「テーブルクロス」）が1行に入るよう、見本の絵は上、名前と使う面は下に出す
## （欄の幅は 104px なので、絵を左に置くと名前が入りきらないため）。

## 床が選ばれた（area は FloorPainter.FLOOR_TEXTURES の番号）。
signal floor_selected(area: int)

## 床のボタンの大きさ、見本の絵の大きさ（px）、文字の大きさ、ボタンの間のすきま。
const BUTTON_SIZE: Vector2 = Vector2(92.0, 62.0)
const ICON_SIZE: int = 26
const FONT_SIZE: int = 12
const GAP: int = 4
## 見本に使う、床の画像の切り取る大きさ（px）。2マス分なら、板や畳の目が分かる。
const SAMPLE_SIZE: float = 64.0

var _buttons: Array[Button] = []


func _ready() -> void:
	add_theme_constant_override(&"separation", GAP)
	for area: int in FloorPainter.FLOOR_TEXTURES.size():
		var button: Button = Button.new()
		button.name = "FloorButton%d" % area
		button.text = "%s\n%s" % [FloorPainter.FLOOR_NAMES[area], FloorPainter.FLOOR_STAGES[area]]
		button.tooltip_text = "床を「%s」にする（本編の %s の床）" % [FloorPainter.FLOOR_NAMES[area],
				FloorPainter.FLOOR_STAGES[area]]
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = BUTTON_SIZE
		button.add_theme_font_size_override(&"font_size", FONT_SIZE)
		button.icon = _make_sample(area)
		button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		button.add_theme_constant_override(&"icon_max_width", ICON_SIZE)
		button.pressed.connect(func() -> void: floor_selected.emit(area))
		StageMakerStyle.style_button(button)
		add_child(button)
		_buttons.append(button)


## 選んでいる床のボタンだけを、押したままの見た目にする。
func show_floor(area: int) -> void:
	for index: int in _buttons.size():
		_buttons[index].set_pressed_no_signal(index == area)


## 床の画像の左上を切り取った見本の絵。画像を使わない見た目（VisualStyle.use_images が false）のときは、
## 図形で描くときと同じ地の色の四角にする。
static func _make_sample(area: int) -> Texture2D:
	if not VisualStyle.use_images:
		var image: Image = Image.create(ICON_SIZE, ICON_SIZE, false, Image.FORMAT_RGBA8)
		image.fill(FloorPainter.AREA_COLORS[area])
		return ImageTexture.create_from_image(image)
	var sample: AtlasTexture = AtlasTexture.new()
	sample.atlas = FloorPainter.FLOOR_TEXTURES[area]
	sample.region = Rect2(Vector2.ZERO, Vector2(SAMPLE_SIZE, SAMPLE_SIZE))
	return sample
