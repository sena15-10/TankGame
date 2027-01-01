class_name RideColorCell
extends Button
## スペシャルの「乗る戦車をえらぶ」画面で、タッチのときに並べる色のマス（RideSelectTouch が作る。仕様書 4-1）。
## ・乗れる色: 紺のマスに、その色の戦車の絵（ゲームと同じ絵。HudArt.draw_tank）と、色の名前
## ・まだ乗れない色: 暗いマスに、明るい色の錠前（RideLockIcon）と、乗れるようになる面（例: 9 面）と、色の名前
## ・選んでいる色: 太いふちと、左上のかどの ✓（金色。太さは TouchMenuLook の印と同じ。まだ乗れないマスでは明るい色にする）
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
## まだ乗れない色のマスの色（暗い紺）・押した瞬間の色・ふちの色と、字と錠前の色（暗い地の上で読める明るさ）。
const LOCKED_COLOR: Color = Color(0.09, 0.10, 0.15)
const LOCKED_PRESSED_COLOR: Color = Color(0.06, 0.07, 0.11)
const LOCKED_BORDER_COLOR: Color = Color(0.25, 0.28, 0.38)
const LOCKED_TEXT_COLOR: Color = Color(0.72, 0.76, 0.86)
## 乗れる色のマスの色・押した瞬間の色・ふちの色。
const OPEN_COLOR: Color = Color(0.16, 0.20, 0.33)
const OPEN_PRESSED_COLOR: Color = Color(0.11, 0.14, 0.24)
const OPEN_BORDER_COLOR: Color = Color(0.36, 0.42, 0.60)
## ✓ の丸（左上のかど）の中心と半径・線の太さ。
const CHECK_CENTER: Vector2 = Vector2(10.0, 10.0)
const CHECK_RADIUS: float = 15.0
const CHECK_LINE_WIDTH: float = 4.0
## ✓ の折れ線の3点（左はし・下の折れ目・右上はし）。丸の中心からの位置を、丸の半径を 1 とした割合で書く。
const CHECK_POINTS: Array[Vector2] = [Vector2(-0.5, 0.0), Vector2(-0.12, 0.38), Vector2(0.5, -0.35)]
## 「前回」の札: 字のまわりのすきま・マスの上はしからの位置（すきま 20 の中へ少しはみ出す）・右はしからの位置・
## まわりの明るいふち（暗い幕の上にはみ出した所も見えるように）。
const NOTE_PADDING: Vector2 = Vector2(7.0, 0.0)
const NOTE_TOP: float = -12.0
const NOTE_RIGHT: float = 4.0
const NOTE_BORDER_WIDTH: int = 2
const NOTE_CORNER_RADIUS: int = 6
## 選んでいる印のふちのかどの丸み（マスのかどの丸みと同じ）。
const MARK_CORNER_RADIUS: int = 10
## 暗い色の印の上に書く明るい色（✓・札の字）。まだ乗れないマスでは、印そのものをこの色にする。
const MARK_LIGHT_COLOR: Color = Color(0.98, 0.94, 0.82)

## マスの見た目（[乗れる・ふだん, 乗れる・押した瞬間, まだ・ふだん, まだ・押した瞬間]。作るのは1回だけ）。
static var _styles: Array[StyleBoxFlat] = []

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
	_icon = Control.new()
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon.draw.connect(func() -> void: HudArt.draw_tank(_icon, ICON_SIZE * 0.5, ICON_SIZE.x, front, rear))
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
	var styles: Array[StyleBoxFlat] = _get_styles()
	for style_name: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed"] as Array[StringName]:
		add_theme_stylebox_override(style_name,
				styles[(2 if is_locked else 0) + int(String(style_name).contains("pressed"))])
	queue_redraw()
	_marks.queue_redraw()


## words を、このマスの字の大きさで書いたときの幅（px）。
func text_width(words: String) -> float:
	return get_theme_font(&"font").get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_FONT_SIZE).x


func _draw() -> void:
	var font: Font = get_theme_font(&"font")
	var text_color: Color = LOCKED_TEXT_COLOR if locked else Color.WHITE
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
	var lock_size: Vector2 = RideLockIcon.size()
	var left: float = (size.x - lock_size.x - RideLockIcon.TEXT_GAP - text_width(unlock_text)) * 0.5
	var top: float = (TOP_ROW_HEIGHT - lock_size.y) * 0.5
	# かぎ穴は、マスの色でぬいて描く（明るい四角だけだと、錠前に見えにくいため）。
	RideLockIcon.draw(self, Vector2(left, top), LOCKED_TEXT_COLOR, LOCKED_COLOR)
	_draw_text(self, font, unlock_text, Vector2(left + lock_size.x + RideLockIcon.TEXT_GAP,
			_baseline(font, 0.0, TOP_ROW_HEIGHT)), LOCKED_TEXT_COLOR)


## 太いふちと、左上のかどの丸に ✓。
func _draw_check() -> void:
	var mark_color: Color = MARK_LIGHT_COLOR if locked else HudArt.GOLD
	var check_color: Color = HudArt.INK
	var border: StyleBoxFlat = StyleBoxFlat.new()
	border.draw_center = false
	border.set_border_width_all(int(TouchMenuLook.MARK_BORDER_WIDTH))
	border.set_corner_radius_all(MARK_CORNER_RADIUS)
	border.border_color = mark_color
	_marks.draw_style_box(border, Rect2(Vector2.ZERO, size))
	_marks.draw_circle(CHECK_CENTER, CHECK_RADIUS, mark_color)
	var check: PackedVector2Array = PackedVector2Array()
	for point: Vector2 in CHECK_POINTS:
		check.append(CHECK_CENTER + point * CHECK_RADIUS)
	_marks.draw_polyline(check, check_color, CHECK_LINE_WIDTH)


## 右上のかどに、暗い札と明るい字でひとこと。
func _draw_note(font: Font) -> void:
	var height: float = font.get_height(TEXT_FONT_SIZE) + NOTE_PADDING.y * 2.0
	var width: float = text_width(note) + NOTE_PADDING.x * 2.0
	var rect: Rect2 = Rect2(Vector2(size.x - NOTE_RIGHT - width, NOTE_TOP), Vector2(width, height))
	var tag: StyleBoxFlat = StyleBoxFlat.new()
	tag.bg_color = HudArt.INK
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


static func _get_styles() -> Array[StyleBoxFlat]:
	if not _styles.is_empty():
		return _styles
	var base: StyleBoxFlat = TouchMenuLook.get_theme().get_stylebox(&"normal", &"Button") as StyleBoxFlat
	for color: Color in [OPEN_COLOR, OPEN_PRESSED_COLOR, LOCKED_COLOR, LOCKED_PRESSED_COLOR] as Array[Color]:
		var style: StyleBoxFlat = base.duplicate() as StyleBoxFlat
		style.bg_color = color
		style.border_color = OPEN_BORDER_COLOR if _styles.size() < 2 else LOCKED_BORDER_COLOR
		# 押した瞬間は、影をなくして沈んで見せる。
		if _styles.size() % 2 == 1:
			style.shadow_offset = Vector2.ZERO
		_styles.append(style)
	return _styles
