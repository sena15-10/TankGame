class_name StageIntro
extends Control
## ステージ開始表示のうち、敵の色アイコンと台数の列（例: 灰×1・茶×2）。「STAGE n」の下に出す。
## 台数は渡されたデータの敵の並びから数え（ミスのあとのやり直しでは、倒れた敵を外した残り）、
## 色は、その並びで先に出てくる順に並べる（やり直しでは、ある色の先頭の敵が倒れていると、
## 1回目と色の順番が入れかわることがある）。
## 敵の色が多くて1行では画面に入らないとき（作ったステージや、エクストラの一部）は、2行に分ける。

## 列を、画面の中心からどれだけ下に置くか（px）。上の「STAGE n」と重ならないようにする。
const ROW_OFFSET_Y: float = 64.0
## 「NEW!」の印（NewMark）が付く面だけ、列をさらに下げる量（px）。印は絵の上へはみ出すので、「STAGE n」と重ならないようにする。
const NEW_ROW_SHIFT_Y: float = 8.0
const ITEM_SEPARATION: int = 22
## 1行の列と画面のはしの間に、少なくとも残すすきま（px）。これより長い列は2行に分ける。
const SCREEN_MARGIN_X: float = 16.0
## 2行に分けたときの、1行目と2行目のすきま（px）。
const LINE_GAP: float = 12.0
const ICON_TEXT_SEPARATION: int = 4
const ICON_SIZE: Vector2 = Vector2(34.0, 34.0)
const FONT_SIZE: int = 24
const FONT_OUTLINE_SIZE: int = 6
const TEXT_COLOR: Color = Color(1.0, 1.0, 1.0)
const TEXT_OUTLINE_COLOR: Color = Color(0.0, 0.0, 0.0)
## ヒント（scripts/stage_hints.gd）を、アイコンの列からどれだけ下に置くか（px）。
const HINT_GAP: float = 24.0
const HINT_FONT_SIZE: int = 24
## ふつうの文字（白）と見分けがつくよう、ヒントは黄色にする。
const HINT_COLOR: Color = Color(1.0, 0.9, 0.3)
## 「強化あり」で上がった性能の印（台数の下に、小さく出す）。
const BOOST_FONT_SIZE: int = 14
const BOOST_COLOR: Color = Color(1.0, 0.6, 0.35)
const BOOST_LINE_SPACING: int = -4
const HINT_NODE_NAME: String = "StageHint"


## 色アイコン1つ。戦車を上から見た形（車体・砲台・砲身）を図形で描く。
class TankIcon:
	extends Control

	## 黒い戦車も床の上で見えるように、明るい縁取りを付ける。
	const EDGE_COLOR: Color = Color(1.0, 1.0, 1.0, 0.9)
	const EDGE_WIDTH: float = 2.0
	const DARK_COLOR: Color = Color(0.08, 0.08, 0.08)

	var color: Color = Color.WHITE
	## 車体の後ろ半分の色。2色に塗り分けた敵（灰＋茶）だけ color とちがう。
	var rear_color: Color = Color.WHITE

	func _init(icon_color: Color, icon_rear_color: Color) -> void:
		color = icon_color
		rear_color = icon_rear_color
		custom_minimum_size = ICON_SIZE
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var center: Vector2 = size * 0.5
		var body: Rect2 = Rect2(center - size * 0.36, size * 0.72)
		draw_rect(body.grow(EDGE_WIDTH), EDGE_COLOR)
		draw_rect(body, color)
		# 砲身は右向きなので、左半分が車体の後ろ。
		draw_rect(Rect2(body.position, Vector2(body.size.x * 0.5, body.size.y)), rear_color)
		# 砲身は右向き。砲台の丸は車体より少し暗くして、形が分かるようにする。
		var barrel_end: Vector2 = center + Vector2(size.x * 0.5, 0.0)
		draw_line(center, barrel_end, EDGE_COLOR, size.y * 0.16 + EDGE_WIDTH * 2.0)
		draw_line(center, barrel_end, color.darkened(0.25), size.y * 0.16)
		draw_circle(center, size.x * 0.2 + EDGE_WIDTH, EDGE_COLOR)
		draw_circle(center, size.x * 0.2, color.darkened(0.25))
		draw_circle(center, size.x * 0.07, DARK_COLOR)


var _row: HBoxContainer = null
## 2行目。1行で入るときは空。
var _second_row: HBoxContainer = null
var _hint: Label = null
## 「NEW!」の印を入れる入れ物。列より後ろの子にして、敵の絵の手前に描く。
var _marks: Control = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row = _add_row()
	_second_row = _add_row()
	_hint = Label.new()
	_hint.name = HINT_NODE_NAME
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_size_override("font_size", HINT_FONT_SIZE)
	_hint.add_theme_color_override("font_color", HINT_COLOR)
	_hint.add_theme_color_override("font_outline_color", TEXT_OUTLINE_COLOR)
	_hint.add_theme_constant_override("outline_size", FONT_OUTLINE_SIZE)
	add_child(_hint)
	_marks = Control.new()
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_marks)


## data の敵の色アイコンと台数を並べて表示する。hint があれば、その下にヒントを出す。
## boosts があれば（「強化あり」）、上がった性能の印を、その色の台数の下に出す。
## new_types の色の絵には「NEW!」の印を貼る。animate が false（ミスのやり直し）なら、動かさずに、はじめから貼っておく。
func show_enemies(data: StageData, hint: String = "", new_types: Array[String] = [],
		animate: bool = true, boosts: EnemyBoosts = null) -> void:
	for box: Control in [_row, _second_row, _marks]:
		for child: Node in box.get_children():
			box.remove_child(child)
			child.queue_free()
	var counts: Dictionary[String, int] = count_enemies(data)
	for type: String in counts:
		var item: HBoxContainer = HBoxContainer.new()
		item.add_theme_constant_override("separation", ICON_TEXT_SEPARATION)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var icon: TankIcon = TankIcon.new(World.get_enemy_color(type), World.get_enemy_rear_color(type))
		item.add_child(icon)
		if new_types.has(type):
			_marks.add_child(NewMark.new(icon, NewMark.pick_land_time(new_types.find(type), new_types.size()), animate))
		var label: Label = Label.new()
		label.text = "%s×%d" % [Constants.ENEMY_LABELS.get(type, type), counts[type]]
		label.add_theme_font_size_override("font_size", FONT_SIZE)
		label.add_theme_color_override("font_color", TEXT_COLOR)
		label.add_theme_color_override("font_outline_color", TEXT_OUTLINE_COLOR)
		label.add_theme_constant_override("outline_size", FONT_OUTLINE_SIZE)
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var boost_text: String = boosts.label_of(type) if boosts != null else ""
		if boost_text.is_empty():
			item.add_child(label)
		else:
			# 印で高さが増えても、戦車の絵が縦にのびないようにする。
			icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			item.add_child(_with_boost(label, boost_text))
		_row.add_child(item)
	# 自分の大きさ（ゲームの画面と同じ）を使う。窓の大きさだと、横長の全画面で左右の飾りの枠まで数えてしまうため。
	var screen: Vector2 = size
	_split_row(screen.x - SCREEN_MARGIN_X * 2.0)
	# 中身が変わると幅も変わるので、並べ終わってから画面の中央にそろえる。
	var mark_shift: float = 0.0 if new_types.is_empty() else NEW_ROW_SHIFT_Y
	var bottom: float = _place_row(_row,
			(screen.y - _row.get_combined_minimum_size().y) * 0.5 + ROW_OFFSET_Y + mark_shift)
	if _second_row.get_child_count() > 0:
		bottom = _place_row(_second_row, bottom + LINE_GAP + mark_shift)
	# ヒントは列の下に、画面の左右の中央にそろえて出す。ヒントのない面では隠す。
	_hint.text = hint
	_hint.visible = not hint.is_empty()
	_hint.reset_size()
	var hint_size: Vector2 = _hint.get_combined_minimum_size()
	_hint.position = Vector2((screen.x - hint_size.x) * 0.5, bottom + HINT_GAP)
	show()


## 台数の文字と、その下の小さな印をまとめたもの。
func _with_boost(label: Label, boost_text: String) -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", BOOST_LINE_SPACING)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(label)
	var mark: Label = Label.new()
	mark.text = boost_text
	mark.add_theme_font_size_override("font_size", BOOST_FONT_SIZE)
	mark.add_theme_color_override("font_color", BOOST_COLOR)
	mark.add_theme_color_override("font_outline_color", TEXT_OUTLINE_COLOR)
	mark.add_theme_constant_override("outline_size", FONT_OUTLINE_SIZE)
	box.add_child(mark)
	return box


func _add_row() -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", ITEM_SEPARATION)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	return row


## 1行目が width に入らないとき、後ろのものから2行目へ移す。2つの行の長さが、いちばん近くなるところで止める。
func _split_row(width: float) -> void:
	if _row.get_combined_minimum_size().x <= width:
		return
	while true:
		var item: Control = _row.get_child(-1) as Control
		var item_width: float = item.get_combined_minimum_size().x + ITEM_SEPARATION
		if _second_row.get_combined_minimum_size().x + item_width >= _row.get_combined_minimum_size().x:
			return
		_row.remove_child(item)
		_second_row.add_child(item)
		_second_row.move_child(item, 0)


## row を、上のはしが top になるように、左右の中央に置く。下のはしの場所を返す。
func _place_row(row: HBoxContainer, top: float) -> float:
	row.reset_size()
	var row_size: Vector2 = row.get_combined_minimum_size()
	row.position = Vector2((size.x - row_size.x) * 0.5, top)
	return top + row_size.y


## 敵の種類ごとの台数。data の敵の並びで先に出てくる順に並ぶ。
static func count_enemies(data: StageData) -> Dictionary[String, int]:
	var counts: Dictionary[String, int] = {}
	for type: String in data.enemy_types:
		counts[type] = counts.get(type, 0) + 1
	return counts


## 表示する文字だけを並べたもの（確認用。例: "灰×1・茶×2"）。
static func describe(data: StageData) -> String:
	var counts: Dictionary[String, int] = count_enemies(data)
	var parts: PackedStringArray = PackedStringArray()
	for type: String in counts:
		parts.append("%s×%d" % [Constants.ENEMY_LABELS.get(type, type), counts[type]])
	return "・".join(parts)
