class_name RideColorCell
extends Button
## スペシャルの「乗る戦車をえらぶ」画面で、タッチのときに並べる色のマス（RideSelectTouch が作る。仕様書 4-1）。
## ・乗れる色: クリーム色のマスに、その色の戦車の絵（ステージの開始表示と同じ StageIntro.TankIcon）と、色の名前
## ・まだ乗れない色: 暗い灰色のマスに、明るい色の錠前と、乗れるようになる面（例: 9 面）と、色の名前
## ・選んでいる色: 太いふちと、左上のかどの ✓（TouchMenuLook の印と同じ色・太さ。暗い灰色のマスでは明るい色にする）
## ・前に乗った色: 右上のかどに「前回」の札（選んでいる印とは別にして、ほかの色を選んでも、どれが前回かが分かるように）
## マスが小さいので、印は字や絵にかからない、かどに描く。印は戦車の絵より手前に出したいので、絵のあとに足した
## 子（Marks）に描く。押したときに何をするかは RideSelectTouch が決める。

## マスの大きさ（ゲームの画面の px）。5列でゲームの画面の幅に入り、指で押せる高さ 76 にする。
const CELL_SIZE: Vector2 = Vector2(148.0, 76.0)
const ICON_SIZE: Vector2 = Vector2(42.0, 42.0)
## 戦車の絵・錠前を置く上の段の高さ（px）。名前は、その下に書く。
const TOP_ROW_HEIGHT: float = 44.0
const ICON_TOP: float = 2.0
const TEXT_FONT_SIZE: int = 22
## 名前を書く段の、マスの下はしからの余白（px）。
const BOTTOM_MARGIN: float = 4.0
## まだ乗れない色のマスの色（暗い灰色）・押した瞬間の色・ふちの色と、字と錠前の色（暗い灰色の上で読める明るさ）。
const LOCKED_COLOR: Color = Color(0.24, 0.24, 0.26)
const LOCKED_PRESSED_COLOR: Color = Color(0.17, 0.17, 0.19)
const LOCKED_BORDER_COLOR: Color = Color(0.52, 0.52, 0.56)
const LOCKED_TEXT_COLOR: Color = Color(0.9, 0.9, 0.88)
## 錠前: 本体の大きさ・つる（上が丸い U の字）の幅と高さと太さ・本体と字のすきま（px）。高さはつると本体で 33。
const LOCK_BODY_SIZE: Vector2 = Vector2(26.0, 20.0)
const LOCK_SHACKLE_SIZE: Vector2 = Vector2(18.0, 13.0)
const LOCK_SHACKLE_WIDTH: float = 4.0
const LOCK_TEXT_GAP: float = 8.0
const KEYHOLE_RADIUS: float = 3.5
const KEYHOLE_SLOT: Vector2 = Vector2(3.0, 7.0)
const ARC_POINTS: int = 12
## ✓ の丸（左上のかど）の中心と半径・線の太さ。
const CHECK_CENTER: Vector2 = Vector2(10.0, 10.0)
const CHECK_RADIUS: float = 15.0
const CHECK_LINE_WIDTH: float = 4.0
## 「前回」の札: 字のまわりのすきま・マスの上はしからの位置（すきま 20 の中へ少しはみ出す）・右はしからの位置・
## まわりの明るいふち（暗い幕の上にはみ出した所も見えるように）。
const NOTE_PADDING: Vector2 = Vector2(7.0, 0.0)
const NOTE_TOP: float = -12.0
const NOTE_RIGHT: float = 4.0
const NOTE_BORDER_WIDTH: int = 2
const NOTE_CORNER_RADIUS: int = 6
## 選んでいる印のふちのかどの丸み（マスのかどの丸みと同じ）。
const MARK_CORNER_RADIUS: int = 10
## 暗い色の印の上に書く明るい色（✓・札の字）。暗い灰色のマスでは、印そのものをこの色にする。
const MARK_LIGHT_COLOR: Color = Color(0.98, 0.94, 0.82)

## まだ乗れない色のマスの見た目（[ふだん, 押した瞬間]。作るのは1回だけ）。
static var _locked_styles: Array[StyleBoxFlat] = []

var tank_type: String = ""
var locked: bool = false
## 乗れるようになる面の呼び方（例: 「9 面」）。乗れる色では空。
var unlock_text: String = ""
var selected: bool = false:
	set(value):
		selected = value
		if _marks != null:
			_marks.queue_redraw()
## 右上の札に書くひとこと（"" なら札を出さない）。
var note: String = "":
	set(value):
		note = value
		if _marks != null:
			_marks.queue_redraw()

var _icon: Control = null
## 選んでいる印と札を描く、戦車の絵より手前の子。
var _marks: Control = null


func _init(cell_type: String, front: Color, rear: Color) -> void:
	tank_type = cell_type
	name = "TouchRideCell_%s" % cell_type
	custom_minimum_size = CELL_SIZE
	size = CELL_SIZE
	# 指で使う部品なので、キーで選ぶ印は出さない。
	focus_mode = Control.FOCUS_NONE
	_icon = StageIntro.TankIcon.new(front, rear)
	_icon.custom_minimum_size = ICON_SIZE
	_icon.size = ICON_SIZE
	_icon.position = Vector2((CELL_SIZE.x - ICON_SIZE.x) * 0.5, ICON_TOP)
	add_child(_icon)
	_marks = Control.new()
	_marks.name = "Marks"
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.size = CELL_SIZE
	_marks.draw.connect(_draw_marks)
	add_child(_marks)


## まだ乗れない色にするか。stage_text は乗れるようになる面の呼び方。
func set_locked(is_locked: bool, stage_text: String) -> void:
	locked = is_locked
	unlock_text = stage_text
	_icon.visible = not is_locked
	var styles: Array[StyleBoxFlat] = _get_locked_styles()
	for style_name: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"] as Array[StringName]:
		if is_locked:
			add_theme_stylebox_override(style_name, styles[1] if String(style_name).contains("pressed") else styles[0])
		else:
			remove_theme_stylebox_override(style_name)
	queue_redraw()
	_marks.queue_redraw()


## words を、このマスの字の大きさで書いたときの幅（px）。
func text_width(words: String) -> float:
	return get_theme_font(&"font").get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_FONT_SIZE).x


func _draw() -> void:
	var font: Font = get_theme_font(&"font")
	var text_color: Color = LOCKED_TEXT_COLOR if locked else get_theme_color(&"font_color")
	var label: String = Constants.ENEMY_LABELS.get(tank_type, tank_type)
	var name_top: float = TOP_ROW_HEIGHT - BOTTOM_MARGIN
	_draw_text(self, font, label, Vector2((size.x - text_width(label)) * 0.5,
			_baseline(font, name_top, size.y - BOTTOM_MARGIN - name_top)), text_color)
	if locked:
		_draw_lock_row(font)


func _draw_marks() -> void:
	if selected:
		_draw_check()
	if not note.is_empty():
		_draw_note(get_theme_font(&"font"))


## 上の段に、錠前と、乗れるようになる面を並べて、まん中にそろえる。
func _draw_lock_row(font: Font) -> void:
	var lock_height: float = LOCK_SHACKLE_SIZE.y + LOCK_BODY_SIZE.y
	var left: float = (size.x - LOCK_BODY_SIZE.x - LOCK_TEXT_GAP - text_width(unlock_text)) * 0.5
	var top: float = (TOP_ROW_HEIGHT - lock_height) * 0.5
	var body: Rect2 = Rect2(Vector2(left, top + LOCK_SHACKLE_SIZE.y), LOCK_BODY_SIZE)
	var radius: float = (LOCK_SHACKLE_SIZE.x - LOCK_SHACKLE_WIDTH) * 0.5
	var center: Vector2 = Vector2(body.get_center().x, top + LOCK_SHACKLE_WIDTH * 0.5 + radius)
	draw_arc(center, radius, PI, TAU, ARC_POINTS, LOCKED_TEXT_COLOR, LOCK_SHACKLE_WIDTH)
	for side: float in [-radius, radius] as Array[float]:
		draw_line(center + Vector2(side, 0.0), Vector2(center.x + side, body.position.y + 1.0), LOCKED_TEXT_COLOR,
				LOCK_SHACKLE_WIDTH)
	draw_rect(body, LOCKED_TEXT_COLOR)
	# かぎ穴は、マスの色でぬいて描く（明るい四角だけだと、錠前に見えにくいため）。
	var hole: Vector2 = body.get_center() - Vector2(0.0, KEYHOLE_RADIUS * 0.5)
	draw_circle(hole, KEYHOLE_RADIUS, LOCKED_COLOR)
	draw_rect(Rect2(hole - Vector2(KEYHOLE_SLOT.x * 0.5, 0.0), KEYHOLE_SLOT), LOCKED_COLOR)
	_draw_text(self, font, unlock_text, Vector2(body.end.x + LOCK_TEXT_GAP, _baseline(font, 0.0, TOP_ROW_HEIGHT)),
			LOCKED_TEXT_COLOR)


## 太いふちと、左上のかどの丸に ✓。
func _draw_check() -> void:
	var mark_color: Color = MARK_LIGHT_COLOR if locked else TouchMenuLook.MARK_COLOR
	var check_color: Color = TouchMenuLook.MARK_COLOR if locked else MARK_LIGHT_COLOR
	var border: StyleBoxFlat = StyleBoxFlat.new()
	border.draw_center = false
	border.set_border_width_all(int(TouchMenuLook.MARK_BORDER_WIDTH))
	border.set_corner_radius_all(MARK_CORNER_RADIUS)
	border.border_color = mark_color
	_marks.draw_style_box(border, Rect2(Vector2.ZERO, size))
	_marks.draw_circle(CHECK_CENTER, CHECK_RADIUS, mark_color)
	var check: PackedVector2Array = [CHECK_CENTER + Vector2(-0.5, 0.0) * CHECK_RADIUS,
			CHECK_CENTER + Vector2(-0.12, 0.38) * CHECK_RADIUS, CHECK_CENTER + Vector2(0.5, -0.35) * CHECK_RADIUS]
	_marks.draw_polyline(check, check_color, CHECK_LINE_WIDTH)


## 右上のかどに、暗い札と明るい字でひとこと。
func _draw_note(font: Font) -> void:
	var height: float = font.get_height(TEXT_FONT_SIZE) + NOTE_PADDING.y * 2.0
	var width: float = text_width(note) + NOTE_PADDING.x * 2.0
	var rect: Rect2 = Rect2(Vector2(size.x - NOTE_RIGHT - width, NOTE_TOP), Vector2(width, height))
	var tag: StyleBoxFlat = StyleBoxFlat.new()
	tag.bg_color = TouchMenuLook.MARK_COLOR
	tag.border_color = MARK_LIGHT_COLOR
	tag.set_border_width_all(NOTE_BORDER_WIDTH)
	tag.set_corner_radius_all(NOTE_CORNER_RADIUS)
	_marks.draw_style_box(tag, rect)
	_draw_text(_marks, font, note, Vector2(rect.position.x + NOTE_PADDING.x, _baseline(font, rect.position.y, height)),
			MARK_LIGHT_COLOR)


## canvas（このマスか、印の子）に字を書く。
func _draw_text(canvas: CanvasItem, font: Font, words: String, at: Vector2, color: Color) -> void:
	canvas.draw_string(font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_FONT_SIZE, color)


## top から height の帯のまん中に字を置くときの、字の基準の線の高さ。
static func _baseline(font: Font, top: float, height: float) -> float:
	return top + (height + font.get_ascent(TEXT_FONT_SIZE) - font.get_descent(TEXT_FONT_SIZE)) * 0.5


static func _get_locked_styles() -> Array[StyleBoxFlat]:
	if not _locked_styles.is_empty():
		return _locked_styles
	var base: StyleBoxFlat = TouchMenuLook.get_theme().get_stylebox(&"normal", &"Button") as StyleBoxFlat
	for color: Color in [LOCKED_COLOR, LOCKED_PRESSED_COLOR] as Array[Color]:
		var style: StyleBoxFlat = base.duplicate() as StyleBoxFlat
		style.bg_color = color
		style.border_color = LOCKED_BORDER_COLOR
		_locked_styles.append(style)
	# 押した瞬間は、影をなくして沈んで見せる（クリーム色のマスと同じ合図）。
	_locked_styles[1].shadow_offset = Vector2.ZERO
	return _locked_styles
