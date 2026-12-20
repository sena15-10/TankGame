class_name SettingsTouchVolume
extends RefCounted
## タッチで遊ぶときの、設定画面の音量の1行（BGM か効果音。SettingsTouch が使う。仕様書 4-1）。
## 音量の表のスライダーの前に名前と「−」、後ろに「＋」と数を足す。「−」「＋」は VOLUME_STEP（10%）ずつ変え、
## 0% と 100% で止める（はしでは押せない見た目にする）。数は「70%」のように数だけを大きく出す（おすすめは、
## スライダーの見た目 SettingsTouchSlider が、みぞの下に場所で見せる）。
## 足した部品は PC では隠すので、PC の表の並び（3列）は変わらない。

## 指で音量を変えた（「−」「＋」を押した・つまみを離した。その場で保存するのに使う）。
signal changed

## 指で押しやすく、となりを押しにくい大きさ（仕様書 4-1）。
const STEP_BUTTON_SIZE: Vector2 = Vector2(76.0, 76.0)
const STEP_FONT_SIZE: int = 40
const MINUS_TEXT: String = "−"
const PLUS_TEXT: String = "＋"
const NAME_WIDTH: float = 96.0
const NAME_FONT_SIZE: int = 26
const VALUE_WIDTH: float = 92.0
const VALUE_FONT_SIZE: int = 30

var slider: HSlider = null
var look: SettingsTouchSlider = null
var minus: Button = null
var plus: Button = null
var value_label: Label = null
## タッチのときだけ出す部品。
var parts: Array[CanvasItem] = []


## grid は音量の表、pc_name は PC の名前の字（同じ文を使う）。key はノード名に使う言葉（"Bgm" など）。
## recommended は、おすすめの印を書く音量（-1 なら書かない）。
func _init(grid: GridContainer, row_slider: HSlider, pc_name: Label, key: String, recommended: int) -> void:
	slider = row_slider
	look = SettingsTouchSlider.new(slider, recommended)
	var name_label: Label = SettingsTouch.make_label("Touch%sName" % key, pc_name.text, NAME_FONT_SIZE, NAME_WIDTH)
	minus = SettingsTouch.make_button("Touch%sMinus" % key, MINUS_TEXT, STEP_BUTTON_SIZE, STEP_FONT_SIZE)
	plus = SettingsTouch.make_button("Touch%sPlus" % key, PLUS_TEXT, STEP_BUTTON_SIZE, STEP_FONT_SIZE)
	value_label = SettingsTouch.make_label("Touch%sValue" % key, "", VALUE_FONT_SIZE, VALUE_WIDTH)
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	for part: Control in [name_label, minus] as Array[Control]:
		grid.add_child(part)
		grid.move_child(part, slider.get_index())
	grid.add_child(plus)
	grid.move_child(plus, slider.get_index() + 1)
	grid.add_child(value_label)
	grid.move_child(value_label, slider.get_index() + 2)
	minus.pressed.connect(_step.bind(-1))
	plus.pressed.connect(_step.bind(1))
	slider.drag_ended.connect(_on_drag_ended)
	parts.append_array([name_label, minus, plus, value_label] as Array[CanvasItem])


## 数と、「−」「＋」が押せるかを、スライダーの値に合わせる。
func refresh() -> void:
	value_label.text = SettingsScreen.PERCENT_FORMAT % roundi(slider.value)
	# はしまで来たら押せない見た目にする（押しても変わらないことが、押す前に分かるように）。
	minus.disabled = slider.value <= slider.min_value
	plus.disabled = slider.value >= slider.max_value


func _step(direction: int) -> void:
	var next: float = clampf(slider.value + float(direction * GameSettings.VOLUME_STEP), slider.min_value,
			slider.max_value)
	if is_equal_approx(next, slider.value):
		return
	# 値を入れると value_changed が出て、設定画面が音量を変える（効果音なら、確かめの音も鳴る）。
	slider.value = next
	changed.emit()


func _on_drag_ended(value_changed: bool) -> void:
	if value_changed:
		changed.emit()
