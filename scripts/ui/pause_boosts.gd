class_name PauseBoosts
extends PanelContainer
## 一時停止の画面の右に出す、「この面の敵の強化」の表（「強化あり」だけ。仕様書 4-8）。
## 強くなった色ごとに、戦車の絵と、上がった性能の札（BoostBadge）と、「上げる前 → 上げたあと」の数を並べる。
## 開始表示には出さず、見たいときに一時停止で見る（毎回の開始表示が、札でうまらないように）。
## 強くなった色がない面（5面まで）と、「強化あり」でない遊び方では、出さない。

const HEADING_TEXT: String = "この面の敵の強化"
const PANEL_COLOR: Color = Color(0.06, 0.07, 0.10, 0.88)
const PANEL_BORDER_COLOR: Color = Color(0.55, 0.58, 0.66)
const PANEL_CORNER_RADIUS: int = 9
const PANEL_MARGIN: float = 10.0
## 画面の右はしからのすきま（px）。
const EDGE_MARGIN: float = 8.0
const HEADING_FONT_SIZE: int = 16
const VALUE_FONT_SIZE: int = 15
const HEADING_COLOR: Color = Color(1.0, 0.9, 0.6)
const VALUE_COLOR: Color = Color.WHITE
const ICON_SIZE: Vector2 = Vector2(26.0, 26.0)
const ROW_SEPARATION: int = 6
const LINE_SEPARATION: int = 3
const ITEM_SEPARATION: int = 6

var _rows: VBoxContainer = VBoxContainer.new()


func _init() -> void:
	name = "BoostsPanel"
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = PANEL_COLOR
	style.border_color = PANEL_BORDER_COLOR
	style.set_border_width_all(1)
	style.set_corner_radius_all(PANEL_CORNER_RADIUS)
	style.set_content_margin_all(PANEL_MARGIN)
	add_theme_stylebox_override(&"panel", style)
	_rows.name = "Rows"
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rows.add_theme_constant_override(&"separation", ROW_SEPARATION)
	add_child(_rows)


## boosts の中身を出す。null か、強くなった色がなければ、消す。
func show_boosts(boosts: EnemyBoosts) -> void:
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	visible = boosts != null and not boosts.changes.is_empty()
	if not visible:
		return
	_rows.add_child(_make_label(HEADING_TEXT, HEADING_FONT_SIZE, HEADING_COLOR))
	for type: String in boosts.changes:
		_rows.add_child(_make_row(type, boosts))
	# 中身の数で大きさが変わるので、右はしの、上下のまん中に置き直す。
	reset_size()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT, Control.PRESET_MODE_MINSIZE, int(EDGE_MARGIN))


## 敵1色ぶんの行。左に戦車の絵、右に、上がった性能を1行ずつ。
func _make_row(type: String, boosts: EnemyBoosts) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Row_" + type
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", ITEM_SEPARATION)
	var icon: StageIntro.TankIcon = StageIntro.TankIcon.new(World.get_enemy_color(type), World.get_enemy_rear_color(type))
	icon.custom_minimum_size = ICON_SIZE
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon)
	var lines: VBoxContainer = VBoxContainer.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.add_theme_constant_override(&"separation", LINE_SEPARATION)
	row.add_child(lines)
	for change: Array in boosts.changes[type]:
		var kind: EnemyBoosts.Kind = change[0] as EnemyBoosts.Kind
		var line: HBoxContainer = HBoxContainer.new()
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.add_theme_constant_override(&"separation", ITEM_SEPARATION)
		# 止めている間に見る表なので、「ポン」と出る動きは付けない。
		line.add_child(BoostBadge.new(kind, boosts.tier, 0, false))
		line.add_child(_make_label(EnemyBoosts.describe(kind, change[1] as float, change[2] as float),
				VALUE_FONT_SIZE, VALUE_COLOR))
		lines.add_child(line)
	return row


func _make_label(label_text: String, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = label_text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	return label
