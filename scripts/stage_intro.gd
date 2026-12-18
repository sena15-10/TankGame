class_name StageIntro
extends Control
## ステージ開始表示のうち、敵の色アイコンと台数の列（例: 灰×1・茶×2）。「STAGE n」の下に出す。
## 台数は渡されたデータの敵の並びから数え（ミスのあとのやり直しでは、倒れた敵を外した残り）、
## 色は、その並びで先に出てくる順に並べる（やり直しでは、ある色の先頭の敵が倒れていると、
## 1回目と色の順番が入れかわることがある）。

## 列を、画面の中心からどれだけ下に置くか（px）。上の「STAGE n」と重ならないようにする。
const ROW_OFFSET_Y: float = 64.0
## 「NEW!」の印（NewMark）が付く面だけ、列をさらに下げる量（px）。印は絵の上へはみ出すので、「STAGE n」と重ならないようにする。
const NEW_ROW_SHIFT_Y: float = 8.0
const ITEM_SEPARATION: int = 22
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
var _hint: Label = null
## 「NEW!」の印を入れる入れ物。列より後ろの子にして、敵の絵の手前に描く。
var _marks: Control = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row = HBoxContainer.new()
	_row.add_theme_constant_override("separation", ITEM_SEPARATION)
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_row)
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
	for box: Control in [_row, _marks]:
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
		item.add_child(label)
		_row.add_child(item)
	# 中身が変わると幅も変わるので、並べ終わってから画面の中央にそろえる。
	_row.reset_size()
	# 自分の大きさ（ゲームの画面と同じ）を使う。窓の大きさだと、横長の全画面で左右の飾りの枠まで数えてしまうため。
	var screen: Vector2 = size
	var offset_y: float = ROW_OFFSET_Y if new_types.is_empty() else ROW_OFFSET_Y + NEW_ROW_SHIFT_Y
	_row.position = (screen - _row.get_combined_minimum_size()) * 0.5 + Vector2(0.0, offset_y)
	# ヒントは列の下に、画面の左右の中央にそろえて出す。ヒントのない面では隠す。
	_hint.text = hint
	_hint.visible = not hint.is_empty()
	_hint.reset_size()
	var hint_size: Vector2 = _hint.get_combined_minimum_size()
	_hint.position = Vector2((screen.x - hint_size.x) * 0.5,
			_row.position.y + _row.get_combined_minimum_size().y + HINT_GAP)
	show()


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
