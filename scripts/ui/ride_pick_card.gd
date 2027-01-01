class_name RidePickCard
extends HudButton
## スペシャルの「戦車の性能をえらぶ」画面（PC）の、色1つのカード。戦車の絵と、色の名前。
## まだ乗れない色は、錠前と、乗れるようになる面を出す（先の楽しみが分かるように）。

const CARD_SIZE: Vector2 = Vector2(152.0, 78.0)
const TANK_SIDE: float = 50.0
const TANK_CENTER: Vector2 = Vector2(42.0, 39.0)
const NAME_LEFT: float = 76.0
const NAME_FONT_SIZE: int = 20
const SMALLEST_FONT_SIZE: int = 14
const TWO_LINE_FONT_SIZE: int = 16
const LOCKED_NAME_COLOR: Color = Color(0.50, 0.54, 0.66)
const LOCK_FONT_SIZE: int = 14
const BAND_WIDTH: float = 5.0

var front: Color = Color.WHITE
var rear: Color = Color.WHITE
var unlock_text: String = ""


func _init(type: String, front_color: Color, rear_color: Color) -> void:
	super(Look.CARD)
	text = Constants.ENEMY_LABELS[type]
	front = front_color
	rear = rear_color
	custom_minimum_size = CARD_SIZE
	size = CARD_SIZE


## locked_until は、乗れるようになる面の呼び方（乗れる色では空）。
func show_lock(locked_until: String) -> void:
	unlock_text = locked_until
	queue_redraw()


func _draw() -> void:
	if not unlock_text.is_empty():
		RideLockIcon.draw(self, TANK_CENTER - RideLockIcon.size() * 0.5, LOCKED_NAME_COLOR, CARD_COLOR)
		_draw_name(36.0, LOCKED_NAME_COLOR)
		HudArt.draw_text(self, unlock_text, Vector2(NAME_LEFT, 62.0), LOCK_FONT_SIZE, HudArt.GOLD.darkened(0.15))
		return
	draw_rect(Rect2(0.0, 0.0, BAND_WIDTH, size.y), front.lightened(0.15))
	var picked: bool = has_focus()
	draw_circle(TANK_CENTER, TANK_SIDE * 0.66, Color(front.lightened(0.3), 0.28 if picked else 0.12), true, -1.0, true)
	HudArt.draw_tank(self, TANK_CENTER, TANK_SIDE * (1.1 if picked else 1.0), front, rear)
	_draw_name(46.0, Color.WHITE)


## 長い名前（ダークレッド）は、小さくしすぎずに2行に分ける。
func _draw_name(baseline: float, color: Color) -> void:
	var font_size: int = HudArt.fit_size(text, NAME_FONT_SIZE, size.x - NAME_LEFT - 8.0)
	if font_size >= SMALLEST_FONT_SIZE:
		HudArt.draw_text(self, text, Vector2(NAME_LEFT, baseline), font_size, color)
		return
	var half: int = ceili(float(text.length()) * 0.5)
	HudArt.draw_text(self, text.left(half), Vector2(NAME_LEFT, baseline - 10.0), TWO_LINE_FONT_SIZE, color)
	HudArt.draw_text(self, text.substr(half), Vector2(NAME_LEFT, baseline + 8.0), TWO_LINE_FONT_SIZE, color)
