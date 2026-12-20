class_name SettingsTouchSlider
extends RefCounted
## タッチで遊ぶときの、設定画面の音量のスライダーの見た目（SettingsTouch が使う。仕様書 4-1）。
## ・つまみを大きな丸にし、みぞを太くする。まだ入っていない所のみぞも明るい灰色にして、暗い幕の上で見えるようにする
## 　（PC のみぞは幕とほとんど同じ暗さで、どこまで入っているかが指の下で分かりにくいため）
## ・おすすめの音量があるスライダー（BGM）には、みぞの下のその所に、小さな印と「おすすめ」を書く
## スライダーの高さは、つまみが入るだけにする（行の高さまで広げると、みぞから離れた所を押しても音量が飛ぶため）。
## PC にもどすときは、上書きした見た目を外し、大きさを元にもどす。

## スライダーの大きさ。幅は、音量の行（名前・−・スライダー・＋・数）が、エイム線の2つのボタンの列と同じ幅になる長さ。
const SIZE: Vector2 = Vector2(362.0, 40.0)
const TRACK_THICKNESS: float = 14.0
const KNOB_RADIUS: float = 18.0
const KNOB_BORDER_WIDTH: float = 3.0
## みぞのまだ入っていない所（幕の色との明るさの差が約4倍）、入っている所、つまみの色。
const TRACK_COLOR: Color = Color(0.5, 0.48, 0.45)
const FILL_COLOR: Color = Color(0.93, 0.85, 0.68)
const KNOB_COLOR: Color = Color(1.0, 0.95, 0.82)
const KNOB_BORDER_COLOR: Color = Color(0.45, 0.28, 0.12)
## おすすめの印。線は、みぞの下はしから、つまみの下はしより少し下までのばす（つまみがおすすめの所にあっても見えるように）。
const RECOMMENDED_NOTE: String = "おすすめ"
const NOTE_FONT_SIZE: int = 22
const NOTE_COLOR: Color = Color(1.0, 0.95, 0.82)
const TICK_LENGTH: float = 18.0
const TICK_WIDTH: float = 3.0
## 見た目を上書きする、スライダーのテーマの名前。
const TRACK_STYLES: Array[StringName] = [&"slider"]
const FILL_STYLES: Array[StringName] = [&"grabber_area", &"grabber_area_highlight"]
## つまみの絵は透明にして、大きさ（押した所から値を決める計算に使われる）だけを渡す。丸は _draw で描く。
const KNOB_ICONS: Array[StringName] = [&"grabber", &"grabber_highlight", &"grabber_disabled"]

## 上書きする見た目（作るのは1回だけ。2本のスライダーで同じものを使う）。
static var _track_style: StyleBoxFlat = null
static var _fill_style: StyleBoxFlat = null
static var _blank_knob: Texture2D = null

var touch: bool = false
var _slider: HSlider = null
## おすすめの音量（-1 なら書かない）。
var _recommended: int = -1
var _saved_size: Vector2 = Vector2.ZERO
## テーマの名前 → [上書きしていたか, 上書きしていたもの]（PC にもどすときに使う）。
var _saved_styles: Dictionary[StringName, Array] = {}
var _saved_icons: Dictionary[StringName, Array] = {}


func _init(slider: HSlider, recommended: int) -> void:
	_slider = slider
	_recommended = recommended
	_slider.draw.connect(_on_slider_draw)


func apply() -> void:
	_make_looks()
	touch = true
	_saved_size = _slider.custom_minimum_size
	_slider.custom_minimum_size = SIZE
	for style_name: StringName in TRACK_STYLES + FILL_STYLES:
		_saved_styles[style_name] = [_slider.has_theme_stylebox_override(style_name),
				_slider.get_theme_stylebox(style_name)]
		_slider.add_theme_stylebox_override(style_name, _track_style if TRACK_STYLES.has(style_name) else _fill_style)
	for icon_name: StringName in KNOB_ICONS:
		_saved_icons[icon_name] = [_slider.has_theme_icon_override(icon_name), _slider.get_theme_icon(icon_name)]
		_slider.add_theme_icon_override(icon_name, _blank_knob)
	_slider.queue_redraw()


func restore() -> void:
	if not touch:
		return
	touch = false
	_slider.custom_minimum_size = _saved_size
	for style_name: StringName in _saved_styles:
		if _saved_styles[style_name][0]:
			_slider.add_theme_stylebox_override(style_name, _saved_styles[style_name][1])
		else:
			_slider.remove_theme_stylebox_override(style_name)
	for icon_name: StringName in _saved_icons:
		if _saved_icons[icon_name][0]:
			_slider.add_theme_icon_override(icon_name, _saved_icons[icon_name][1])
		else:
			_slider.remove_theme_icon_override(icon_name)
	_saved_styles.clear()
	_saved_icons.clear()
	_slider.queue_redraw()


## value の所の、つまみのまん中の x（スライダーの中の座標）。Godot が、押した所から値を決めるのと同じ計算にする
## （両はしでは、つまみの半分だけ内がわになる）。
func value_x(value: float) -> float:
	var ratio: float = inverse_lerp(_slider.min_value, _slider.max_value, value)
	return KNOB_RADIUS + ratio * (_slider.size.x - KNOB_RADIUS * 2.0)


## おすすめの印の x（スライダーの中の座標）。おすすめがなければ -1。
func recommended_x() -> float:
	return value_x(float(_recommended)) if _recommended >= 0 else -1.0


func knob_center() -> Vector2:
	return Vector2(value_x(_slider.value), _slider.size.y * 0.5)


## みぞの下はしの y（スライダーの中の座標）。Godot は、みぞを高さのまん中に描く。
func track_bottom() -> float:
	return _slider.size.y * 0.5 + TRACK_THICKNESS * 0.5


func _on_slider_draw() -> void:
	if not touch:
		return
	if _recommended >= 0:
		_draw_recommended()
	var center: Vector2 = knob_center()
	_slider.draw_circle(center, KNOB_RADIUS, KNOB_COLOR, true, -1.0, true)
	_slider.draw_circle(center, KNOB_RADIUS - KNOB_BORDER_WIDTH * 0.5, KNOB_BORDER_COLOR, false, KNOB_BORDER_WIDTH,
			true)


## おすすめの所に、みぞの下へ短い線と「おすすめ」を書く（つまみより先に描き、つまみが上に重なるようにする）。
func _draw_recommended() -> void:
	var x: float = recommended_x()
	var top: float = track_bottom()
	_slider.draw_line(Vector2(x, top), Vector2(x, top + TICK_LENGTH), NOTE_COLOR, TICK_WIDTH)
	var font: Font = _slider.get_theme_default_font()
	var width: float = font.get_string_size(RECOMMENDED_NOTE, HORIZONTAL_ALIGNMENT_LEFT, -1, NOTE_FONT_SIZE).x
	var baseline: float = top + TICK_LENGTH + font.get_ascent(NOTE_FONT_SIZE)
	_slider.draw_string(font, Vector2(x - width * 0.5, baseline), RECOMMENDED_NOTE, HORIZONTAL_ALIGNMENT_LEFT, -1,
			NOTE_FONT_SIZE, NOTE_COLOR)


static func _make_looks() -> void:
	if _track_style != null:
		return
	_track_style = _make_track(TRACK_COLOR)
	_fill_style = _make_track(FILL_COLOR)
	var side: int = roundi(KNOB_RADIUS * 2.0)
	_blank_knob = ImageTexture.create_from_image(Image.create_empty(side, side, false, Image.FORMAT_RGBA8))


## 太さ TRACK_THICKNESS の、角の丸いみぞ（Godot は、上下の余白の合計をみぞの太さにする）。
static func _make_track(color: Color) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(roundi(TRACK_THICKNESS * 0.5))
	style.content_margin_top = TRACK_THICKNESS * 0.5
	style.content_margin_bottom = TRACK_THICKNESS * 0.5
	return style
