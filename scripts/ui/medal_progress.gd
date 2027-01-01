class_name MedalProgress
extends Control
## リザルト画面の「つぎのメダルまで」の線（仕様書 4-3・4-6）。この通しで何面クリアしたかと、次のメダルまであと何面かを見せる
## （例: 5面で終わったら、4面クリアなので「銅メダルまで、あと 16 面」）。

const BAR_HEIGHT: float = 14.0
const FONT_SIZE: int = 16
const CAPTION: String = "つぎのメダル"
const REST_TEXT: String = "%sまで、あと %d 面"
const BACK_COLOR: Color = Color(0.0, 0.0, 0.0, 0.5)

var _cleared: int = 0
var _goal: int = 0
var _medal_name: String = ""


func _init() -> void:
	name = "MedalProgress"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0.0, 24.0 + BAR_HEIGHT)
	hide()


## goal が 0 なら、次のメダルがないので出さない。
func show_goal(cleared: int, goal: int, medal_name: String) -> void:
	_cleared = cleared
	_goal = goal
	_medal_name = medal_name
	visible = goal > 0
	queue_redraw()


func _draw() -> void:
	HudArt.draw_text(self, CAPTION, Vector2(0.0, 16.0), FONT_SIZE, HudArt.SOFT_TEXT)
	HudArt.draw_text(self, REST_TEXT % [_medal_name, _goal - _cleared], Vector2(size.x, 16.0), FONT_SIZE, HudArt.GOLD, 1.0)
	var bar: Rect2 = Rect2(0.0, size.y - BAR_HEIGHT, size.x, BAR_HEIGHT)
	draw_rect(bar, BACK_COLOR)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * _cleared / _goal, bar.size.y)), HudArt.GOLD)
