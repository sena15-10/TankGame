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
const HINT_NODE_NAME: String = "StageHint"
## 帯の中での、絵の一辺（px）。1行に入れば大きな絵、入らなければ、中くらいの絵を2行に分けて、どちらも絵の下に台数を書く。
## 2行分の高さがない所（作ったステージ）では、小さな絵の横に台数を書く。
const BIG_SIDE: float = 76.0
const MIDDLE_SIDE: float = 50.0
const SMALL_SIDE: float = 34.0
const MIDDLE_MIN_HEIGHT: float = 180.0
const BIG_SEPARATION: int = 34
## 絵の下に台数を書くときの、「NEW!」の印のずれ（絵の一辺を 1 とした比）。絵にかからないよう、右上へずらす。
const MARK_RATIO: Vector2 = Vector2(0.3, -0.45)
## 帯の下のヒントの位置（px）。
const HINT_TOP: float = 424.0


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


## 敵の色をゲームと同じ絵で描くアイコン（帯の中で使う）。
class BandTankIcon:
	extends TankIcon

	const DISC_COLOR: Color = Color(1.0, 1.0, 1.0, 0.1)

	func _init(icon_color: Color, icon_rear_color: Color, side: float) -> void:
		super(icon_color, icon_rear_color)
		custom_minimum_size = Vector2(side, side)
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		draw_circle(size * 0.5, size.x * 0.5, DISC_COLOR, true, -1.0, true)
		HudArt.draw_tank(self, size * 0.5, size.x * 0.84, color, rear_color, PI)


## 敵を並べる場所（大きな帯 StageBanner が決める）。空なら、画面のまん中の「STAGE n」の下に並べる。
var area: Rect2 = Rect2()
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
## new_types の色の絵には「NEW!」の印を貼る。animate が false（ミスのやり直し）なら、動かさずに、はじめから貼っておく。
func show_enemies(data: StageData, hint: String = "", new_types: Array[String] = [],
		animate: bool = true) -> void:
	var counts: Dictionary[String, int] = count_enemies(data)
	# 自分の大きさ（ゲームの画面と同じ）を使う。窓の大きさだと、横長の全画面で左右の飾りの枠まで数えてしまうため。
	var screen: Vector2 = size
	var width: float = area.size.x if area.has_area() else screen.x - SCREEN_MARGIN_X * 2.0
	# 帯の中では、まず大きな絵で並べてみて、1行に入らなければ、絵を小さくして2行までに並べ直す。
	var vertical: bool = area.has_area()
	_fill_row(counts, new_types, animate, vertical, BIG_SIDE if vertical else 0.0)
	if vertical and _row.get_combined_minimum_size().x > width:
		vertical = area.size.y >= MIDDLE_MIN_HEIGHT
		_fill_row(counts, new_types, animate, vertical, MIDDLE_SIDE if vertical else SMALL_SIDE)
	_split_row(width)
	# 中身が変わると幅も変わるので、並べ終わってから中央にそろえる。
	var mark_shift: float = 0.0 if new_types.is_empty() or vertical else NEW_ROW_SHIFT_Y
	var top: float = (screen.y - _row.get_combined_minimum_size().y) * 0.5 + ROW_OFFSET_Y + mark_shift
	if area.has_area():
		var height: float = _row.get_combined_minimum_size().y
		if _second_row.get_child_count() > 0:
			height += LINE_GAP + mark_shift + _second_row.get_combined_minimum_size().y
		top = area.get_center().y - height * 0.5
	var bottom: float = _place_row(_row, top)
	if _second_row.get_child_count() > 0:
		bottom = _place_row(_second_row, bottom + LINE_GAP + mark_shift)
	# ヒントは列の下に、画面の左右の中央にそろえて出す。ヒントのない面では隠す。
	_hint.text = hint
	_hint.visible = not hint.is_empty()
	_hint.reset_size()
	var hint_size: Vector2 = _hint.get_combined_minimum_size()
	_hint.position = Vector2((screen.x - hint_size.x) * 0.5, HINT_TOP if area.has_area() else bottom + HINT_GAP)
	show()


## 敵の絵と台数を、1行目に並べる。vertical なら、絵の下に台数を書く。
## side は帯の中で使う絵の一辺（0 なら、帯の外で使う図形の絵）。
func _fill_row(counts: Dictionary[String, int], new_types: Array[String], animate: bool, vertical: bool,
		side: float) -> void:
	for box: Control in [_row, _second_row, _marks]:
		for child: Node in box.get_children():
			box.remove_child(child)
			child.queue_free()
	for row: HBoxContainer in [_row, _second_row] as Array[HBoxContainer]:
		row.scale = Vector2.ONE
		row.add_theme_constant_override("separation", BIG_SEPARATION if side == BIG_SIDE else ITEM_SEPARATION)
	for type: String in counts:
		var item: BoxContainer = BoxContainer.new()
		item.vertical = vertical
		item.add_theme_constant_override("separation", ICON_TEXT_SEPARATION)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var color: Color = World.get_enemy_color(type)
		var rear_color: Color = World.get_enemy_rear_color(type)
		var icon: TankIcon = (BandTankIcon.new(color, rear_color, side) if side > 0.0
				else TankIcon.new(color, rear_color))
		item.add_child(icon)
		if new_types.has(type):
			var mark: NewMark = NewMark.new(icon, NewMark.pick_land_time(new_types.find(type), new_types.size()), animate)
			if vertical:
				mark.offset = MARK_RATIO * side
			_marks.add_child(mark)
		var label: Label = Label.new()
		label.text = "%s×%d" % [Constants.ENEMY_LABELS.get(type, type), counts[type]]
		label.add_theme_font_size_override("font_size", FONT_SIZE)
		label.add_theme_color_override("font_color", TEXT_COLOR)
		label.add_theme_color_override("font_outline_color", TEXT_OUTLINE_COLOR)
		label.add_theme_constant_override("outline_size", FONT_OUTLINE_SIZE)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		item.add_child(label)
		_row.add_child(item)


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
	var center_x: float = area.get_center().x if area.has_area() else size.x * 0.5
	# 作ったステージで色がとても多いときだけ、2行でも入らないので、入る大きさまで縮める。
	if area.has_area():
		row.scale = Vector2.ONE * minf(area.size.x / maxf(row_size.x, 1.0), 1.0)
	row.position = Vector2(center_x - row_size.x * row.scale.x * 0.5, top)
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
