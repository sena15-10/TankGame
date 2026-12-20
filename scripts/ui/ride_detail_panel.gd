class_name RideDetailPanel
extends Panel
## スペシャルの「乗る戦車をえらぶ」画面で、タッチのときに色のマスの下に出す、選んだ色の性能の欄
## （RideSelectTouch が作る。仕様書 4-1）。
## ・上の行: 色の名前と、できること（3方向に撃つ・エイム線つき）
## ・その下: 速さ・弾の速さ・撃つ間隔・弾の数・跳ね返り・地雷 を 2列×3段に。数は PC の説明と同じく、乗ったときの性能
## 　（RideTank.make_stats）で、速さは px/秒 を 32 でわって マス/秒 にする
## ・右下: 黄色い「これにする」。この画面で先へ進むボタンはこれだけなので、タイトルの選んでいるボタンと同じ黄色にする
## まだ乗れない色では、数のかわりに「◯ 面をクリアすると選べます」と出し、ボタンを押せない「まだ乗れない」にする。

## 「これにする」が押された。
signal decide_pressed

const DECIDE_TEXT: String = "これにする"
const LOCKED_BUTTON_TEXT: String = "まだ乗れない"
## RideSelect.LOCKED_FORMAT と同じ言い方（色の名前は、すぐ上の行に大きく出すので省く）。
const LOCKED_NOTE_FORMAT: String = "%sをクリアすると選べます"
const SPEED_FORMAT: String = "速さ %.1f マス/秒"
const BULLET_SPEED_FORMAT: String = "弾の速さ %.1f マス/秒"
## 撃つ間隔は 0.22 秒など 2 けたのものがあるので、2 けたまで出し、いらない 0 は書かない（1.5 秒・2 秒）。
const INTERVAL_FORMAT: String = "撃つ間隔 %s 秒"
const INTERVAL_DECIMALS: int = 2
const BULLETS_FORMAT: String = "弾の数 %d 発"
const BOUNCES_FORMAT: String = "跳ね返り %d 回"
const MINES_FORMAT: String = "地雷 %d 個"
## 並べる数の個数（速さ・弾の速さ・撃つ間隔・弾の数・跳ね返り・地雷）。
const STAT_COUNT: int = 6
const FEATURE_FAN: String = "3方向に撃つ"
const FEATURE_SMART_AIM: String = "エイム線つき（跳ね返りの先まで見える）"
const FEATURE_SEPARATOR: String = " ・ "
const NAME_FONT_SIZE: int = 30
const TEXT_FONT_SIZE: int = 22
const BUTTON_SIZE: Vector2 = Vector2(216.0, 76.0)
const BUTTON_FONT_SIZE: int = 30
## 欄の左上から、名前の行までのすきま。名前の行の高さ（その下から数を並べる）。
const PADDING: Vector2 = Vector2(18.0, 4.0)
const NAME_ROW_HEIGHT: float = 46.0
const NAME_SEPARATION: int = 18
const STAT_COLUMN_SEPARATION: int = 40
## 「これにする」の、欄の右下からのすきま。
const BUTTON_MARGIN: Vector2 = Vector2(16.0, 12.0)
## 乗れない色の説明と「これにする」の間のすきま。
const LOCKED_TEXT_GAP: float = 16.0
const BACKGROUND_COLOR: Color = Color(0.16, 0.15, 0.14)
const BORDER_COLOR: Color = Color(0.5, 0.44, 0.36)
const BORDER_WIDTH: int = 2
const CORNER_RADIUS: int = 10
const NAME_COLOR: Color = Color(1.0, 1.0, 1.0)
const TEXT_COLOR: Color = Color(0.93, 0.92, 0.9)
const FEATURE_COLOR: Color = Color(0.6, 0.85, 1.0)

var _name_label: Label = null
var _feature_label: Label = null
var _stats: GridContainer = null
var _stat_labels: Array[Label] = []
var _locked_label: Label = null
var _decide_button: Button = null


func _init(panel_size: Vector2) -> void:
	name = "TouchRideDetail"
	size = panel_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = BACKGROUND_COLOR
	style.border_color = BORDER_COLOR
	style.set_border_width_all(BORDER_WIDTH)
	style.set_corner_radius_all(CORNER_RADIUS)
	add_theme_stylebox_override(&"panel", style)
	var row: HBoxContainer = HBoxContainer.new()
	row.position = PADDING
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", NAME_SEPARATION)
	_name_label = _make_label(NAME_FONT_SIZE, NAME_COLOR)
	_feature_label = _make_label(TEXT_FONT_SIZE, FEATURE_COLOR)
	row.add_child(_name_label)
	row.add_child(_feature_label)
	add_child(row)
	_stats = GridContainer.new()
	_stats.columns = 2
	_stats.position = PADDING + Vector2(0.0, NAME_ROW_HEIGHT)
	_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats.add_theme_constant_override(&"h_separation", STAT_COLUMN_SEPARATION)
	_stats.add_theme_constant_override(&"v_separation", 0)
	for _index: int in STAT_COUNT:
		var label: Label = _make_label(TEXT_FONT_SIZE, TEXT_COLOR)
		_stats.add_child(label)
		_stat_labels.append(label)
	add_child(_stats)
	_locked_label = _make_label(TEXT_FONT_SIZE, RideSelect.LOCKED_DETAIL_COLOR)
	_locked_label.position = _stats.position
	# 長い面の呼び方でも、「これにする」に重ならないよう、手前で折り返す。
	_locked_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_locked_label.custom_minimum_size.x = panel_size.x - PADDING.x - BUTTON_MARGIN.x - BUTTON_SIZE.x - LOCKED_TEXT_GAP
	add_child(_locked_label)
	_decide_button = Button.new()
	_decide_button.name = "TouchDecideButton"
	_decide_button.text = DECIDE_TEXT
	_decide_button.focus_mode = Control.FOCUS_NONE
	_decide_button.custom_minimum_size = BUTTON_SIZE
	_decide_button.size = BUTTON_SIZE
	_decide_button.position = panel_size - BUTTON_MARGIN - BUTTON_SIZE
	_decide_button.add_theme_font_size_override(&"font_size", BUTTON_FONT_SIZE)
	# タイトルで選んでいるボタンと同じ黄色（押した瞬間と押せないときの見た目は、タッチ用の見た目のまま）。
	var primary: StyleBox = TouchMenuLook.TITLE_THEME.get_stylebox(&"focus", &"Button")
	_decide_button.add_theme_stylebox_override(&"normal", primary)
	_decide_button.add_theme_stylebox_override(&"hover", primary)
	_decide_button.pressed.connect(decide_pressed.emit)
	add_child(_decide_button)


## tank_type の色を出す。unlock_text が空でなければ、まだ乗れない色（乗れるようになる面の呼び方）。
func show_type(tank_type: String, unlock_text: String) -> void:
	_name_label.text = Constants.ENEMY_LABELS.get(tank_type, tank_type)
	var locked: bool = not unlock_text.is_empty()
	_stats.visible = not locked
	_locked_label.visible = locked
	_decide_button.disabled = locked
	_decide_button.text = LOCKED_BUTTON_TEXT if locked else DECIDE_TEXT
	if locked:
		_feature_label.text = ""
		_locked_label.text = LOCKED_NOTE_FORMAT % unlock_text
		return
	var stats: TankStats = RideTank.make_stats(tank_type)
	var tile: float = float(Constants.TILE_SIZE)
	var texts: Array[String] = [
		SPEED_FORMAT % (stats.move_speed / tile), BULLET_SPEED_FORMAT % (stats.bullet_speed / tile),
		INTERVAL_FORMAT % String.num(stats.fire_interval, INTERVAL_DECIMALS), BULLETS_FORMAT % stats.max_bullets,
		BOUNCES_FORMAT % stats.max_bounces, MINES_FORMAT % stats.max_mines,
	]
	for index: int in texts.size():
		_stat_labels[index].text = texts[index]
	var features: PackedStringArray = PackedStringArray()
	if stats.fan_shots > 1:
		features.append(FEATURE_FAN)
	if RideTank.has_smart_aim(tank_type):
		features.append(FEATURE_SMART_AIM)
	_feature_label.text = FEATURE_SEPARATOR.join(features)


func decide_button() -> Button:
	return _decide_button


## いま欄に出ている字をつなげたもの（確認用シーンで、何が出ているかを調べるため）。
func shown_text() -> String:
	var parts: PackedStringArray = PackedStringArray([_name_label.text, _feature_label.text])
	if _stats.visible:
		for label: Label in _stat_labels:
			parts.append(label.text)
	if _locked_label.visible:
		parts.append(_locked_label.text)
	return " / ".join(parts)


func _make_label(font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	return label
