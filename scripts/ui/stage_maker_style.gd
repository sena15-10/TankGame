class_name StageMakerStyle
extends RefCounted
## ステージメイクの編集画面を見やすくするための、色とボタンの見た目をまとめたもの。
## ・部品ごとの色（ボタンの左の小さな四角と、マウスの位置に出す下見の色に使う）
## ・ボタンの見た目（選んでいる部品のボタンを、明るい黄色の太い枠で囲む）
## ・敵の色の一覧の見た目（小さい一覧と大きい一覧で同じ色を使う）
## もとのボタンは、押したままの見た目が「少し暗くなるだけ」で、どの部品を選んでいるか分かりにくかったため。

## 部品の色。StageEdit.Part と同じ順番。壁と穴は本編の描き方（WallPainter・Stage）と同じ色にして、
## 下見やボタンの色を見ただけで、置いたあとの見た目が思いうかぶようにする。
## スタート位置は、ステージの上の印と同じ色（仕様書 8-1: 1P 青緑、2P 桃、3P 金色、4P 紺）。
const PART_COLORS: Array[Color] = [
	WallPainter.WOOD_TOP_COLOR, WallPainter.BRICK_TOP_COLOR, Stage.HOLE_COLOR,
	StageMakerOverlay.START_COLORS[0], StageMakerOverlay.START_COLORS[1],
	StageMakerOverlay.START_COLORS[2], StageMakerOverlay.START_COLORS[3],
]
## ボタンの左に出す色の四角の大きさ（px）と、四角の縁の色（暗い穴の色でも、暗いボタンの上で見えるように明るめ）。
const SWATCH_SIZE: int = 10
## 左の欄のボタンに付ける四角の大きさ。地形のボタンは幅があるので大きく（置いたあとの色が見て分かるように）、
## スタート位置のボタンは背が低いので小さくする。
const LARGE_SWATCH_SIZE: int = 18
const SMALL_SWATCH_SIZE: int = 12
## 「消す」の絵の地の色・×の色・×の太さ（px）・×を描く範囲のふち（px）。
const ERASER_BACK_COLOR: Color = Color(0.95, 0.95, 0.93)
const ERASER_MARK_COLOR: Color = Color(0.85, 0.15, 0.12)
const ERASER_THICKNESS: int = 2
const ERASER_INSET: int = 4
const SWATCH_EDGE_COLOR: Color = Color(0.85, 0.85, 0.85)

## ボタンの地の色。ふだん・マウスが乗ったとき・選んでいるとき。
const BUTTON_COLOR: Color = Color(0.22, 0.21, 0.2)
const BUTTON_HOVER_COLOR: Color = Color(0.32, 0.31, 0.29)
const BUTTON_SELECTED_COLOR: Color = Color(0.42, 0.36, 0.16)
## 縁の色と太さ。選んでいるボタンだけ、明るい黄色の太い枠にして、遠目にも分かるようにする。
const BUTTON_EDGE_COLOR: Color = Color(0.45, 0.43, 0.4)
const SELECTED_EDGE_COLOR: Color = Color(1.0, 0.85, 0.2)
const BUTTON_EDGE_WIDTH: int = 1
const SELECTED_EDGE_WIDTH: int = 3
const CORNER_RADIUS: int = 4
const SELECTED_FONT_COLOR: Color = Color(1.0, 0.95, 0.7)
## 上の段と下の段の地の色と、中のすきま（左右・上下 px）。
const BAR_COLOR: Color = Color(0.08, 0.075, 0.07)
const BAR_MARGIN: Vector2 = Vector2(8.0, 4.0)
## テストプレイのボタンの色（緑）。ふだん・マウスが乗ったとき、縁。
const MAIN_COLOR: Color = Color(0.18, 0.47, 0.22)
const MAIN_HOVER_COLOR: Color = Color(0.24, 0.58, 0.29)
const MAIN_EDGE_COLOR: Color = Color(0.36, 0.72, 0.4)

## 敵の色の一覧（E で開く小さい一覧と、Tab で開く大きい一覧）の地・わく・影。
## 後ろのステージは明るい床と暗い壁がまじるので、地は濃い紺、わくは明るい水色にして、外に影も付け、
## どちらの上でも浮いて見えるようにする（もとの茶色っぽい黒は、床や壁とまぎれて見づらかったため）。
const LIST_COLOR: Color = Color(0.065, 0.095, 0.165, 0.98)
const LIST_EDGE_COLOR: Color = Color(0.66, 0.77, 0.95)
const LIST_EDGE_WIDTH: int = 2
const LIST_CORNER_RADIUS: int = 6
const LIST_SHADOW_COLOR: Color = Color(0.0, 0.0, 0.0, 0.5)
const LIST_SHADOW_SIZE: int = 6
## 一覧の文字の色（ふつうの文字・ひかえめな文字）。
const LIST_FONT_COLOR: Color = Color(0.96, 0.97, 1.0)
const LIST_SUB_FONT_COLOR: Color = Color(0.74, 0.81, 0.93)
## 一覧の色のボタンの地と縁。マウスが乗ったときは、明るい地に白い太めの縁。
const ITEM_COLOR: Color = Color(0.145, 0.195, 0.305)
const ITEM_EDGE_COLOR: Color = Color(0.4, 0.49, 0.65)
const ITEM_HOVER_COLOR: Color = Color(0.235, 0.31, 0.46)
const ITEM_HOVER_EDGE_WIDTH: int = 2
## まだ使えない色のボタン。地にとけこむ暗い色にして、使える色だけが先に目に入るようにする。
## 名前は読めないと困るので、文字と地の明るさの比は 4.5 倍より大きくしておく（今は 7.0 倍）。
const LOCKED_ITEM_COLOR: Color = Color(0.09, 0.125, 0.205)
const LOCKED_ITEM_EDGE_COLOR: Color = Color(0.22, 0.28, 0.4)
const LOCKED_FONT_COLOR: Color = Color(0.62, 0.67, 0.77)
## 一覧の色のボタンに付ける印（メタデータの名前）。付いているボタンは、apply_to_buttons で変えない。
const LIST_ITEM_META: StringName = &"list_item"


## part の色の小さな四角の絵（ボタンの icon に使う。画像のファイルではなく、ここで作る）。
static func make_swatch(part: StageEdit.Part, swatch_size: int = SWATCH_SIZE) -> ImageTexture:
	var image: Image = Image.create(swatch_size, swatch_size, false, Image.FORMAT_RGBA8)
	image.fill(SWATCH_EDGE_COLOR)
	image.fill_rect(Rect2i(1, 1, swatch_size - 2, swatch_size - 2), PART_COLORS[int(part)])
	return ImageTexture.create_from_image(image)


## 「消す」のボタンに付ける絵（白い四角に赤い×。マウスの位置に出す「消す」の印と同じ色）。
static func make_eraser_icon() -> ImageTexture:
	var image: Image = Image.create(LARGE_SWATCH_SIZE, LARGE_SWATCH_SIZE, false, Image.FORMAT_RGBA8)
	image.fill(SWATCH_EDGE_COLOR)
	image.fill_rect(Rect2i(1, 1, LARGE_SWATCH_SIZE - 2, LARGE_SWATCH_SIZE - 2), ERASER_BACK_COLOR)
	# 斜めの2本の線を、1px ずつ太らせて描く（細いと小さな絵では見えにくいため）。
	for step: int in range(ERASER_INSET, LARGE_SWATCH_SIZE - ERASER_INSET):
		for thick: int in ERASER_THICKNESS:
			var x: int = mini(step + thick, LARGE_SWATCH_SIZE - ERASER_INSET - 1)
			image.set_pixel(x, step, ERASER_MARK_COLOR)
			image.set_pixel(LARGE_SWATCH_SIZE - 1 - x, step, ERASER_MARK_COLOR)
	return ImageTexture.create_from_image(image)


## root の中のボタン（入れ子も全部）を、見やすい見た目にする。
static func apply_to_buttons(root: Node) -> void:
	for child: Node in root.get_children():
		var button: Button = child as Button
		# 敵の色の一覧のボタンは、自分の見た目（style_list_item）を持っているので変えない。
		if button != null and not button.has_meta(LIST_ITEM_META):
			style_button(button)
		apply_to_buttons(child)


## button の見た目を変える。toggle_mode のボタンは、押したまま（選んでいる）のとき黄色の太い枠になる。
static func style_button(button: Button) -> void:
	var normal: StyleBoxFlat = _make_box(BUTTON_COLOR, BUTTON_EDGE_COLOR, BUTTON_EDGE_WIDTH)
	var hover: StyleBoxFlat = _make_box(BUTTON_HOVER_COLOR, BUTTON_EDGE_COLOR, BUTTON_EDGE_WIDTH)
	var selected: StyleBoxFlat = _make_box(BUTTON_SELECTED_COLOR, SELECTED_EDGE_COLOR, SELECTED_EDGE_WIDTH)
	button.add_theme_stylebox_override(&"normal", normal)
	button.add_theme_stylebox_override(&"hover", hover)
	button.add_theme_stylebox_override(&"pressed", selected)
	button.add_theme_stylebox_override(&"hover_pressed", selected)
	# 押したままのときに文字も明るくする。台数の文字の色（上限で赤）など、ボタンが自分で決めた色は残す。
	if not button.has_theme_color_override(&"font_pressed_color"):
		button.add_theme_color_override(&"font_pressed_color", SELECTED_FONT_COLOR)
	if not button.has_theme_color_override(&"font_hover_pressed_color"):
		button.add_theme_color_override(&"font_hover_pressed_color", SELECTED_FONT_COLOR)


## 敵の色の一覧の地。margin は中のすきま（px）。
static func make_list_box(margin: float) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = LIST_COLOR
	box.border_color = LIST_EDGE_COLOR
	box.set_border_width_all(LIST_EDGE_WIDTH)
	box.set_corner_radius_all(LIST_CORNER_RADIUS)
	box.set_content_margin_all(margin)
	box.shadow_color = LIST_SHADOW_COLOR
	box.shadow_size = LIST_SHADOW_SIZE
	return box


## 敵の色の一覧のボタンを、使える色か、まだ使えない色（locked）かに合わせた見た目にする。
## 名前は戦車の絵の下に出すので、文字の上に top（絵の分）、下に bottom だけあける（px）。
## 選んでいる色は、左の欄のボタンと同じ黄色の太い枠にする（「黄色の枠 = 選んでいるもの」を画面の中でそろえる）。
static func style_list_item(button: Button, locked: bool, top: float, bottom: float) -> void:
	button.set_meta(LIST_ITEM_META, true)
	var normal: StyleBoxFlat = _make_box(LOCKED_ITEM_COLOR if locked else ITEM_COLOR,
			LOCKED_ITEM_EDGE_COLOR if locked else ITEM_EDGE_COLOR, BUTTON_EDGE_WIDTH)
	var hover: StyleBoxFlat = _make_box(LOCKED_ITEM_COLOR if locked else ITEM_HOVER_COLOR,
			LIST_SUB_FONT_COLOR if locked else LIST_FONT_COLOR, ITEM_HOVER_EDGE_WIDTH)
	# まだ使えない色は、押している間も黄色の枠にしない（選べたように見えてしまうため）。
	var selected: StyleBoxFlat = hover if locked else _make_box(
			BUTTON_SELECTED_COLOR, SELECTED_EDGE_COLOR, SELECTED_EDGE_WIDTH)
	for box: StyleBoxFlat in [normal, hover, selected]:
		box.content_margin_top = top
		box.content_margin_bottom = bottom
	button.add_theme_stylebox_override(&"normal", normal)
	button.add_theme_stylebox_override(&"hover", hover)
	button.add_theme_stylebox_override(&"pressed", selected)
	button.add_theme_stylebox_override(&"hover_pressed", selected)
	for color_name: StringName in [&"font_color", &"font_hover_color"]:
		button.add_theme_color_override(color_name, LOCKED_FONT_COLOR if locked else LIST_FONT_COLOR)
	for color_name: StringName in [&"font_pressed_color", &"font_hover_pressed_color"]:
		button.add_theme_color_override(color_name, LOCKED_FONT_COLOR if locked else SELECTED_FONT_COLOR)


## 上の段と下の段の地（暗い帯）。文字やボタンが画面の端にくっつかないよう、まわりを少しあける。
static func make_bar_box() -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = BAR_COLOR
	box.content_margin_left = BAR_MARGIN.x
	box.content_margin_right = BAR_MARGIN.x
	box.content_margin_top = BAR_MARGIN.y
	box.content_margin_bottom = BAR_MARGIN.y
	return box


## いちばんよく押すボタン（テストプレイ）を、緑で目立たせる。どこを押せば遊べるか、初めての人にもすぐ分かるように。
static func style_main_button(button: Button) -> void:
	button.add_theme_stylebox_override(&"normal", _make_box(MAIN_COLOR, MAIN_EDGE_COLOR, BUTTON_EDGE_WIDTH))
	button.add_theme_stylebox_override(&"hover", _make_box(MAIN_HOVER_COLOR, MAIN_EDGE_COLOR, BUTTON_EDGE_WIDTH))
	button.add_theme_stylebox_override(&"pressed", _make_box(MAIN_HOVER_COLOR, SELECTED_EDGE_COLOR,
			SELECTED_EDGE_WIDTH))
	button.add_theme_color_override(&"font_color", Color.WHITE)
	button.add_theme_color_override(&"font_hover_color", Color.WHITE)


## style_button と style_main_button で付けた見た目を外す（タッチのときに、タッチ用の見た目へ変えるため）。
static func unstyle_button(button: Button) -> void:
	for box_name: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
		button.remove_theme_stylebox_override(box_name)
	for color_name: StringName in [&"font_color", &"font_hover_color", &"font_pressed_color",
			&"font_hover_pressed_color"]:
		button.remove_theme_color_override(color_name)


static func _make_box(color: Color, edge_color: Color, edge_width: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = edge_color
	box.set_border_width_all(edge_width)
	box.set_corner_radius_all(CORNER_RADIUS)
	# 文字のまわりのすきま。枠が太くなっても文字が動かないよう、太い枠の分を見込んでおく
	# （左右は、欄の10個のボタンが画面の幅に収まるよう、それ以上は空けない）。
	box.set_content_margin_all(float(SELECTED_EDGE_WIDTH + 1))
	return box
