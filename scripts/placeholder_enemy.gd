class_name PlaceholderEnemy
extends Tank
## 仮の敵。まだ作っていない色の敵のかわりに置く、その色の四角。動かない・撃たない。
## 弾や地雷の爆風が当たると、ほかの戦車と同じように撃破される
## （仮の敵しかいない面でも、全滅させてクリアできるようにするため）。

## 種類ごとの四角の色。本物の敵を作ったら、World.ENEMY_SCENES に足してここから外す。
const COLORS: Dictionary[String, Color] = {
	"blue": Color(0.12, 0.28, 0.75),
	"yellow": Color(0.95, 0.85, 0.20),
	"lime": Color(0.62, 0.86, 0.25),
	"orange": Color(0.95, 0.55, 0.15),
	"purple": Color(0.60, 0.30, 0.80),
	"red": Color(0.85, 0.20, 0.20),
	"white": Color(0.95, 0.95, 0.95),
	"black": Color(0.15, 0.15, 0.15),
	"cyan": Color(0.30, 0.80, 0.90),
	"graybrown": Color(0.56, 0.48, 0.40),
}
## 色が決まっていない種類に使う、目立つ色。
const FALLBACK_COLOR: Color = Color.MAGENTA
## 四角の1辺（px）。戦車の当たり判定（直径30px）より少し小さくする。
const SQUARE_SIZE: float = 28.0
const OUTLINE_COLOR: Color = Color(0.08, 0.08, 0.08)
const OUTLINE_WIDTH: float = 2.0
const LABEL_FONT_SIZE: int = 11
const LABEL_OUTLINE_SIZE: int = 4
## 色の名前を出す枠の大きさ（px）。四角のすぐ上に、中央ぞろえで置く。
const LABEL_SIZE: Vector2 = Vector2(64.0, 16.0)

## 敵の種類の名前（"orange" など）。シーンツリーに入れる前に入れる。
var enemy_type: String = ""


func _ready() -> void:
	# 動かない・撃たないので、性能は TankStats の最初の値（速さ 0）のままでよい。
	stats = TankStats.new()
	super()
	collision_layer = Constants.LAYER_ENEMY
	collision_mask = 0
	# 戦車の画像は見せず、_draw() の四角だけにする（本物の敵と見分けるため）。
	_body.visible = false
	_turret.visible = false
	_add_name_label()


func _add_name_label() -> void:
	var label: Label = Label.new()
	var label_text: String = Constants.ENEMY_LABELS.get(enemy_type, enemy_type)
	label.text = label_text
	label.add_theme_font_size_override("font_size", LABEL_FONT_SIZE)
	label.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	label.add_theme_constant_override("outline_size", LABEL_OUTLINE_SIZE)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.size = LABEL_SIZE
	label.position = Vector2(-LABEL_SIZE.x * 0.5, -SQUARE_SIZE * 0.5 - LABEL_SIZE.y)
	add_child(label)


func _draw() -> void:
	var half: float = SQUARE_SIZE * 0.5
	var rect: Rect2 = Rect2(Vector2(-half, -half), Vector2(SQUARE_SIZE, SQUARE_SIZE))
	var fill_color: Color = COLORS.get(enemy_type, FALLBACK_COLOR)
	draw_rect(rect, OUTLINE_COLOR)
	draw_rect(rect.grow(-OUTLINE_WIDTH), fill_color)
