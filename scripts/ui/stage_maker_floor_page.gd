class_name StageMakerFloorPage
extends VBoxContainer
## ステージメイクの左の欄の「床」のページ。本編の床と、ステージメイクだけの床（FloorPainter.FLOOR_TEXTURES の全部）を、
## 画像の見本と名前を付けたボタンにして、縦に並べる。押すと floor_selected を出す（床を変えるのは StageMaker）。
## 名前（「テーブルクロス」）が1行に入るよう、見本の絵は上、名前は下に出す
## （欄の幅は 104px なので、絵を左に置くと名前が入りきらないため）。9種類がスクロールなしで並ぶよう、見本は横長にして低くし、使う面はマウスを重ねたときの説明に出す。

## 床が選ばれた（area は FloorPainter.FLOOR_TEXTURES の番号）。
signal floor_selected(area: int)

## 床のボタンの大きさ、見本の絵の大きさ（px）、文字の大きさ、ボタンの間のすきま。
const BUTTON_SIZE: Vector2 = Vector2(92.0, 47.0)
const ICON_SIZE: int = 26
## 床のボタンの見本の絵（横長）の大きさ（px）。
const STRIP_SIZE: Vector2i = Vector2i(80, 18)
const FONT_SIZE: int = 12
const GAP: int = 4
## ボタンの中の、見本の絵の上のすきま（px）。
const STRIP_TOP: float = 6.0
## 見本に使う、床の画像の切り取る大きさ（px）。2マス分なら、板や畳の目が分かる。
const SAMPLE_SIZE: float = 64.0
## 横長の見本に使う、床の画像の切り取る大きさ（px）。STRIP_SIZE と同じ縦横の比にする。
const STRIP_SAMPLE_SIZE: Vector2 = Vector2(240.0, 54.0)
## 左上のはしを切り取ると何の床か分かりにくい床の、切り取るまん中の場所（px）。
## ダンボールは印刷の矢印、街は歩道・建物と道路が入るようにする。
const SAMPLE_CENTERS: Dictionary[String, Vector2] = {
	"cardboard": Vector2(128.0, 128.0), "town": Vector2(332.0, 332.0),
}
const MAIN_TOOLTIP: String = "床を「%s」にする（本編の %s の床）"
const MAKER_TOOLTIP: String = "床を「%s」にする（ステージメイクだけの床）"

var _buttons: Array[Button] = []


func _ready() -> void:
	add_theme_constant_override(&"separation", GAP)
	for area: int in FloorPainter.FLOOR_TEXTURES.size():
		var button: Button = Button.new()
		button.name = "FloorButton%d" % area
		# 1行目は見本の絵の場所なので、空にして、名前を2行目（絵の下）に出す。
		button.text = "\n%s" % FloorPainter.FLOOR_NAMES[area]
		button.tooltip_text = _tooltip(area)
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = BUTTON_SIZE
		button.add_theme_font_size_override(&"font_size", FONT_SIZE)
		button.pressed.connect(func() -> void: floor_selected.emit(area))
		StageMakerStyle.style_button(button)
		_add_strip(button, area)
		add_child(button)
		_buttons.append(button)


## button の上のほうに横長の見本の絵を置く。
## Button の icon を使わないのは、絵を上に置くと絵と文字の間に余分なすきまができて、9種類が欄に収まらないため。
func _add_strip(button: Button, area: int) -> void:
	var strip: TextureRect = TextureRect.new()
	strip.name = "Strip"
	strip.texture = _make_strip(area)
	strip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.position = Vector2((BUTTON_SIZE.x - float(STRIP_SIZE.x)) / 2.0, STRIP_TOP)
	strip.size = Vector2(STRIP_SIZE)
	button.add_child(strip)


## 選んでいる床のボタンだけを、押したままの見た目にする。
func show_floor(area: int) -> void:
	for index: int in _buttons.size():
		_buttons[index].set_pressed_no_signal(index == area)


static func _tooltip(area: int) -> String:
	if FloorPainter.FLOOR_STAGES[area].is_empty():
		return MAKER_TOOLTIP % FloorPainter.FLOOR_NAMES[area]
	return MAIN_TOOLTIP % [FloorPainter.FLOOR_NAMES[area], FloorPainter.FLOOR_STAGES[area]]


## 正方形の見本の絵（タッチの一覧で使う）。
static func _make_sample(area: int) -> Texture2D:
	return _cut_sample(area, Vector2(SAMPLE_SIZE, SAMPLE_SIZE), Vector2i(ICON_SIZE, ICON_SIZE))


## 横長の見本の絵（このページのボタンで使う）。
static func _make_strip(area: int) -> Texture2D:
	return _cut_sample(area, STRIP_SAMPLE_SIZE, STRIP_SIZE)


## 床の画像から cut_size の範囲を切り取った見本の絵。画像を使わない見た目（VisualStyle.use_images が false）のときは、
## 図形で描くときと同じ地の色の四角（plain_size）にする。
static func _cut_sample(area: int, cut_size: Vector2, plain_size: Vector2i) -> Texture2D:
	if not VisualStyle.use_images:
		var image: Image = Image.create(plain_size.x, plain_size.y, false, Image.FORMAT_RGBA8)
		image.fill(FloorPainter.AREA_COLORS[area])
		return ImageTexture.create_from_image(image)
	var sample: AtlasTexture = AtlasTexture.new()
	sample.atlas = FloorPainter.FLOOR_TEXTURES[area]
	var center: Vector2 = SAMPLE_CENTERS.get(FloorPainter.FLOOR_KEYS[area], cut_size / 2.0)
	sample.region = Rect2(center - cut_size / 2.0, cut_size)
	return sample
