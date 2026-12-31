class_name PowerUpCard
extends Button
## 「強化あり」で、パーツか残機を選ぶカード1枚（仕様書 4-8）。上から、めずらしさ・アイコン・名前・説明。
## 枠の色でめずらしさが分かる: ふつうは青、レアは金色、超レアは虹色、残機は緑。
## 選んでいるカードは、地を明るくして、外がわに白い枠を足す（枠の色は、めずらしさのために変えない）。

enum Frame { NORMAL, RARE, SUPER_RARE, LIFE }

const CARD_SIZE: Vector2 = Vector2(184.0, 300.0)
const ICON_PATH_FORMAT: String = "res://assets/power_ups/%s.png"
const FRAME_LABELS: Dictionary[Frame, String] = {
	Frame.NORMAL: "パーツ", Frame.RARE: "レア", Frame.SUPER_RARE: "超レア", Frame.LIFE: "残機",
}
const FRAME_COLORS: Dictionary[Frame, Color] = {
	Frame.NORMAL: Color(0.35, 0.6, 0.95), Frame.RARE: Color(1.0, 0.8, 0.25),
	Frame.SUPER_RARE: Color(1.0, 0.55, 0.85), Frame.LIFE: Color(0.4, 0.85, 0.45),
}
const BACK_COLOR: Color = Color(0.11, 0.13, 0.19)
const BACK_SELECTED_COLOR: Color = Color(0.22, 0.27, 0.39)
const SELECTED_EDGE_COLOR: Color = Color.WHITE
const FRAME_WIDTH: float = 6.0
const SELECTED_EDGE_WIDTH: float = 4.0
## 虹色の枠を、いくつの色の線に分けて描くか（1辺ごと）。
const RAINBOW_STEPS: int = 24
const RAINBOW_SATURATION: float = 0.65
const ICON_SIZE: float = 104.0
const ICON_TOP: float = 44.0
const TEXT_MARGIN: float = 8.0
const RARITY_TOP: float = 14.0
const NAME_TOP: float = 156.0
const TEXT_TOP: float = 216.0
const RARITY_FONT_SIZE: int = 16
const NAME_FONT_SIZE: int = 16
const TEXT_FONT_SIZE: int = 15
const TEXT_COLOR: Color = Color(0.9, 0.92, 0.97)

## 選ばれたときに知らせる名前（パーツの名前か、残機のカード）。
var id: StringName = &""
var frame: Frame = Frame.NORMAL
var _icon: Texture2D = null


## icon_name は assets/power_ups/ の画像の名前。
func setup(new_id: StringName, icon_name: String, new_frame: Frame, title: String, description: String) -> void:
	id = new_id
	frame = new_frame
	name = "Card_" + String(new_id)
	custom_minimum_size = CARD_SIZE
	flat = true
	# 見た目は _draw で描くので、選んだときのふつうの枠は出さない。
	add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())
	if VisualStyle.use_images:
		_icon = load(ICON_PATH_FORMAT % icon_name) as Texture2D
	_add_label(FRAME_LABELS[frame], RARITY_TOP, RARITY_FONT_SIZE, FRAME_COLORS[frame])
	# 「Lv」は次の行に送る（名前のとちゅうで折り返して、数字だけが残らないように）。
	_add_label(title.replace(" Lv", "\nLv"), NAME_TOP, NAME_FONT_SIZE, Color.WHITE)
	_add_label(description, TEXT_TOP, TEXT_FONT_SIZE, TEXT_COLOR)
	mouse_entered.connect(grab_focus)
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)


func _draw() -> void:
	var rect: Rect2 = Rect2(Vector2.ZERO, size)
	draw_rect(rect, BACK_SELECTED_COLOR if has_focus() else BACK_COLOR)
	if frame == Frame.SUPER_RARE:
		_draw_rainbow_frame(rect.grow(-FRAME_WIDTH / 2.0))
	else:
		draw_rect(rect.grow(-FRAME_WIDTH / 2.0), FRAME_COLORS[frame], false, FRAME_WIDTH)
	if has_focus():
		draw_rect(rect.grow(SELECTED_EDGE_WIDTH), SELECTED_EDGE_COLOR, false, SELECTED_EDGE_WIDTH)
	var icon_rect: Rect2 = Rect2((size.x - ICON_SIZE) / 2.0, ICON_TOP, ICON_SIZE, ICON_SIZE)
	if _icon != null:
		draw_texture_rect(_icon, icon_rect, false)
	else:
		# 画像を使わない設定のときは、めずらしさの色の丸で代わりにする。
		draw_circle(icon_rect.get_center(), ICON_SIZE / 2.0, FRAME_COLORS[frame])


## 枠を1周、色を少しずつ変えながら描く。
func _draw_rainbow_frame(rect: Rect2) -> void:
	var corners: Array[Vector2] = [rect.position, Vector2(rect.end.x, rect.position.y), rect.end,
			Vector2(rect.position.x, rect.end.y)]
	for side: int in corners.size():
		var from: Vector2 = corners[side]
		var to: Vector2 = corners[(side + 1) % corners.size()]
		# 角がすき間にならないよう、辺を太さの半分ずつ長くする。
		var extra: Vector2 = (to - from).normalized() * FRAME_WIDTH / 2.0
		from -= extra
		to += extra
		for step: int in RAINBOW_STEPS:
			var ratio: float = float(step) / float(RAINBOW_STEPS)
			var hue: float = (float(side) + ratio) / float(corners.size())
			draw_line(from.lerp(to, ratio), from.lerp(to, ratio + 1.0 / float(RAINBOW_STEPS)),
					Color.from_hsv(hue, RAINBOW_SATURATION, 1.0), FRAME_WIDTH)


func _add_label(label_text: String, top: float, font_size: int, color: Color) -> void:
	var label: Label = Label.new()
	# 折り返しを先に決める（あとからだと、折り返す前の長い1行の幅に広がってしまう）。
	label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	label.text = label_text
	label.position = Vector2(TEXT_MARGIN, top)
	label.size = Vector2(CARD_SIZE.x - TEXT_MARGIN * 2.0, 0.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	add_child(label)
