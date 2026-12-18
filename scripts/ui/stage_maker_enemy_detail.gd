extends PanelContainer
## ステージメイクの Tab で開く大きい一覧の、いちばん下の説明の欄。マウスを乗せた色（乗せていなければ選んでいる色）の、
## 大きな戦車の絵・特徴・置き方のヒントと、動く速さ・弾の速さ・弾の数・跳ね返り・地雷を出す。
## 速さは自機とくらべた5段階の目もりにする（数字の「マス/秒」より、ひと目で速い・おそいが分かるため）。
## 性能の数字は data/enemy_*_stats.tres から読む（性能を変えても、ここを直さなくてよいように）。
## まだ使えない色は、小さい一覧の1行メモと同じく、使えるようになる面だけを出す（特徴は本編で初めて戦う楽しみに残す）。
## class_name は付けず、使う側で preload する（付けると、エディタを一度開くまで名前が見つからず、一覧が出なくなるため）。

## 特徴と置き方のヒントの文は、小さい一覧の1行メモと同じものを使う（2か所で文がずれないように）。
const EnemyNote: GDScript = preload("res://scripts/ui/stage_maker_enemy_note.gd")
const STATS_PATH: String = "res://data/enemy_%s_stats.tres"
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
## 速さの目もり。自機の何倍かで段階を決める（この値より小さければ、その段階）。
## 自機と同じくらいを「ふつう」（3つ）にする。茶が1つ、黒とダークレッドの動き・青や水色の弾が5つになる。
const LEVEL_LIMITS: Array[float] = [0.6, 0.85, 1.15, 1.4]
const LEVEL_WORDS: Array[String] = ["とてもおそい", "おそい", "ふつう", "速い", "とても速い"]
const STILL_WORD: String = "動かない"
const MOVE_TITLE: String = "動く速さ"
const BULLET_TITLE: String = "弾の速さ"
const SHOTS_TEXT: String = "弾の数　%d発まで"
const BOUNCE_TEXT: String = "跳ね返り　%d回"
const NO_BOUNCE_TEXT: String = "跳ね返り　しない"
const MINE_TEXT: String = "地雷　%d個まで"
const NO_MINE_TEXT: String = "地雷　置かない"
const TIP_FORMAT: String = "置き方のヒント：%s"
const COMPARE_TEXT: String = "（目もり3つ＝自機と同じくらい）"
const LOCKED_HINT: String = "その面をクリアすると、ここに特徴と性能が出ます"
## 絵・文字の大きさと色。名前と置き方の色は、小さい一覧の1行メモとそろえる。
const ICON_SIZE: Vector2 = Vector2(76.0, 76.0)
const NAME_FONT_SIZE: int = 20
const TEXT_FONT_SIZE: int = 15
const SMALL_FONT_SIZE: int = 13
const BACK_COLOR: Color = Color(0.035, 0.055, 0.1)
const CORNER_RADIUS: int = 6
const MARGIN: Vector2 = Vector2(14.0, 8.0)
const GAP: int = 4
const ICON_GAP: int = 18
const STAT_GAP: int = 28
## 目もりの1つの大きさ・すきまと、ついている色・ついていない色。
const PIP_SIZE: Vector2 = Vector2(14.0, 12.0)
const PIP_GAP: float = 3.0
const PIP_ON_COLOR: Color = Color(1.0, 0.82, 0.3)
const PIP_OFF_COLOR: Color = Color(0.22, 0.27, 0.38)

## 5段階の目もり（図形で描く。文字の「■」は、字の形が無いフォントだと四角が出ないため）。
class Gauge:
	extends Control
	var level: int = 0

	func _init() -> void:
		custom_minimum_size = Vector2((PIP_SIZE.x + PIP_GAP) * LEVEL_WORDS.size() - PIP_GAP, PIP_SIZE.y)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func set_level(value: int) -> void:
		level = value
		queue_redraw()

	func _draw() -> void:
		for index: int in LEVEL_WORDS.size():
			var rect: Rect2 = Rect2(Vector2((PIP_SIZE.x + PIP_GAP) * index, 0.0), PIP_SIZE)
			draw_rect(rect, PIP_ON_COLOR if index < level else PIP_OFF_COLOR)

var _icon_box: Control = Control.new()
var _name_label: Label = _make_label(&"DetailName", NAME_FONT_SIZE, EnemyNote.NAME_COLOR)
var _text_label: Label = _make_label(&"DetailText", TEXT_FONT_SIZE, StageMakerStyle.LIST_FONT_COLOR)
var _tip_label: Label = _make_label(&"DetailTip", TEXT_FONT_SIZE, EnemyNote.TIP_COLOR)
var _stats_box: VBoxContainer = VBoxContainer.new()
var _move_gauge: Gauge = Gauge.new()
var _move_word: Label = _make_label(&"MoveWord", TEXT_FONT_SIZE, StageMakerStyle.LIST_FONT_COLOR)
var _bullet_gauge: Gauge = Gauge.new()
var _bullet_word: Label = _make_label(&"BulletWord", TEXT_FONT_SIZE, StageMakerStyle.LIST_FONT_COLOR)
var _count_label: Label = _make_label(&"DetailCounts", TEXT_FONT_SIZE, StageMakerStyle.LIST_FONT_COLOR)
var _stats_cache: Dictionary[String, TankStats] = {}


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = BACK_COLOR
	box.set_corner_radius_all(CORNER_RADIUS)
	box.content_margin_left = MARGIN.x
	box.content_margin_right = MARGIN.x
	box.content_margin_top = MARGIN.y
	box.content_margin_bottom = MARGIN.y
	add_theme_stylebox_override(&"panel", box)
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", ICON_GAP)
	add_child(row)
	_icon_box.custom_minimum_size = ICON_SIZE
	_icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_icon_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_icon_box)
	var column: VBoxContainer = VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	column.add_theme_constant_override(&"separation", GAP)
	row.add_child(column)
	for label: Label in [_name_label, _text_label, _tip_label]:
		label.clip_text = true
		column.add_child(label)
	_stats_box.name = "DetailStats"
	_stats_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stats_box.add_theme_constant_override(&"separation", GAP)
	column.add_child(_stats_box)
	var speeds: HBoxContainer = _make_row()
	speeds.add_child(_make_label(&"MoveTitle", TEXT_FONT_SIZE, StageMakerStyle.LIST_SUB_FONT_COLOR, MOVE_TITLE))
	speeds.add_child(_move_gauge)
	speeds.add_child(_move_word)
	speeds.add_child(_make_spacer())
	speeds.add_child(_make_label(&"BulletTitle", TEXT_FONT_SIZE, StageMakerStyle.LIST_SUB_FONT_COLOR, BULLET_TITLE))
	speeds.add_child(_bullet_gauge)
	speeds.add_child(_bullet_word)
	_stats_box.add_child(speeds)
	# 目もりの見方は、数の行の右に小さく出す（速さの行に並べると、一覧の幅が画面からはみ出すため）。
	var counts: HBoxContainer = _make_row()
	counts.add_child(_count_label)
	counts.add_child(_make_spacer())
	var compare: Label = _make_label(&"Compare", SMALL_FONT_SIZE, StageMakerStyle.LIST_SUB_FONT_COLOR, COMPARE_TEXT)
	compare.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	counts.add_child(compare)
	_stats_box.add_child(counts)


## type の説明を出す。unlock_stage が 0 でなければ（まだ使えない色なら）、使えるようになる面だけを出す。
func show_enemy(type: String, unlock_stage: int) -> void:
	var locked: bool = unlock_stage != 0
	for child: Node in _icon_box.get_children():
		_icon_box.remove_child(child)
		child.queue_free()
	_icon_box.add_child(StageMakerOverlay.make_enemy_icon(type, ICON_SIZE, locked))
	_name_label.text = EnemyNote.name_text(type).trim_suffix(EnemyNote.NAME_FORMAT % "")
	_stats_box.visible = not locked
	if locked:
		_text_label.text = StageEditProblem.LOCKED_COLOR % [Constants.ENEMY_LABELS[type],
				StageMakerUnlocks.unlock_text(unlock_stage)]
		_text_label.add_theme_color_override(&"font_color", EnemyNote.LOCKED_COLOR)
		_tip_label.text = LOCKED_HINT
		return
	var parts: PackedStringArray = (EnemyNote.NOTES[type] as String).split(EnemyNote.ARROW)
	_text_label.text = parts[0]
	_text_label.add_theme_color_override(&"font_color", StageMakerStyle.LIST_FONT_COLOR)
	_tip_label.text = TIP_FORMAT % parts[1] if parts.size() > 1 else ""
	var stats: TankStats = _stats(type)
	var move_level: int = speed_level(stats.move_speed, PLAYER_STATS.move_speed)
	_move_gauge.set_level(move_level)
	_move_word.text = STILL_WORD if move_level == 0 else LEVEL_WORDS[move_level - 1]
	var bullet_level: int = speed_level(stats.bullet_speed, PLAYER_STATS.bullet_speed)
	_bullet_gauge.set_level(bullet_level)
	_bullet_word.text = LEVEL_WORDS[bullet_level - 1]
	var counts: PackedStringArray = [SHOTS_TEXT % stats.max_bullets,
			BOUNCE_TEXT % stats.max_bounces if stats.max_bounces > 0 else NO_BOUNCE_TEXT,
			MINE_TEXT % stats.max_mines if stats.max_mines > 0 else NO_MINE_TEXT]
	_count_label.text = "　　".join(counts)


## 速さ value が、自機の速さ player の何段階目か（1〜5。value が 0 なら 0 = 動かない）。
static func speed_level(value: float, player: float) -> int:
	if value <= 0.0:
		return 0
	var ratio: float = value / player
	for index: int in LEVEL_LIMITS.size():
		if ratio < LEVEL_LIMITS[index]:
			return index + 1
	return LEVEL_WORDS.size()


## 名前の文字（テストで、どの色の説明が出ているかを調べるため）。
func shown_name() -> String:
	return _name_label.text


func _stats(type: String) -> TankStats:
	if not _stats_cache.has(type):
		_stats_cache[type] = load(STATS_PATH % type) as TankStats
	return _stats_cache[type]


func _make_row() -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", GAP * 2)
	return row


func _make_spacer() -> Control:
	var spacer: Control = Control.new()
	spacer.custom_minimum_size = Vector2(STAT_GAP, 0.0)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer


static func _make_label(label_name: StringName, font_size: int, color: Color, text: String = "") -> Label:
	var label: Label = Label.new()
	label.name = label_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	return label
