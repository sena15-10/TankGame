class_name BoostBadge
extends Control
## 一時停止の画面の「この面の敵の強化」（PauseBoosts）に出す札（「強化あり」だけ。仕様書 4-8）。上がった性能を、
## 色・絵・名前で見せる。
## ・右の山形（1〜3こ）は、上げ幅の段（6面から・21面から・36面から）。数が決まっているもの（弾+1・地雷+1）には付けない
## ・animate を付けると、左の札から順に「ポン」と出て、そのあと山形が下から順に光る。一時停止の画面では、はじめから出しておく
## 文字も自分で描くのは、敵の台数の文字（Label）だけを数えている確認用シーンに、まざらないようにするため（NewMark と同じ）。

const HEIGHT: float = 24.0
const CORNER_RADIUS: int = 6
const ICON_SIZE: float = 16.0
const PADDING: float = 5.0
const GAP: float = 4.0
const FONT_SIZE: int = 15
const TEXT_OUTLINE_SIZE: int = 4
const TEXT_COLOR: Color = Color.WHITE
const OUTLINE_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const LINE_WIDTH: float = 2.0
## 山形の幅・高さ・となりとの間（px）と、光っていないときの濃さ。
const CHEVRON_SIZE: Vector2 = Vector2(8.0, 4.0)
const CHEVRON_STEP: float = 5.0
const CHEVRON_DIM: float = 0.45
const CHEVRON_SECONDS: float = 0.9
## 出るまでの時間（秒）: はじめの札・札ごとのずれ・大きくなる時間と、いちばん大きいときの倍率。
const FIRST_DELAY: float = 0.35
const NEXT_DELAY: float = 0.09
const POP_SECONDS: float = 0.2
const POP_SCALE: float = 1.25
## 札の地の色。攻め（ねらい・弾）は暖かい色、よけるは緑、弾の速さは青のように、色だけでも見分けられるようにする。
const COLORS: Dictionary[EnemyBoosts.Kind, Color] = {
	EnemyBoosts.Kind.AIM: Color(0.80, 0.16, 0.20), EnemyBoosts.Kind.DODGE: Color(0.10, 0.55, 0.28),
	EnemyBoosts.Kind.SPEED: Color(0.13, 0.42, 0.85), EnemyBoosts.Kind.BOUNCE: Color(0.52, 0.25, 0.78),
	EnemyBoosts.Kind.BULLETS: Color(0.86, 0.42, 0.06), EnemyBoosts.Kind.MINES: Color(0.62, 0.48, 0.02),
	EnemyBoosts.Kind.LEAD: Color(0.78, 0.18, 0.52), EnemyBoosts.Kind.RAPID: Color(0.86, 0.42, 0.06),
}
const NO_STEP_KINDS: Array[EnemyBoosts.Kind] = [EnemyBoosts.Kind.BULLETS, EnemyBoosts.Kind.MINES]

var kind: EnemyBoosts.Kind = EnemyBoosts.Kind.AIM
## 山形の数。
var steps: int = 0
var _delay: float = 0.0
var _time: float = 0.0
var _style: StyleBoxFlat = StyleBoxFlat.new()


## tier は上げ幅の段（0〜2）、index は左から何番目の札か（出る順番）。animate が false なら、はじめから出しておく。
func _init(new_kind: EnemyBoosts.Kind, tier: int, index: int, animate: bool) -> void:
	kind = new_kind
	steps = 0 if NO_STEP_KINDS.has(kind) else tier + 1
	_delay = FIRST_DELAY + NEXT_DELAY * float(index)
	_time = 0.0 if animate else _delay + POP_SECONDS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_style.bg_color = COLORS[kind]
	_style.border_color = COLORS[kind].lightened(0.45)
	_style.set_border_width_all(1)
	_style.set_corner_radius_all(CORNER_RADIUS)


func _ready() -> void:
	custom_minimum_size = Vector2(_content_width() + PADDING * 2.0, HEIGHT)


## 一時停止で開始表示の時計が止まったら、この動きも止まるよう、_process で進める。
func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _text_width() -> float:
	return get_theme_default_font().get_string_size(EnemyBoosts.LABELS[kind], HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE).x


func _content_width() -> float:
	return ICON_SIZE + GAP + _text_width() + (GAP + CHEVRON_SIZE.x if steps > 0 else 0.0)


func _draw() -> void:
	var ratio: float = (_time - _delay) / POP_SECONDS
	if ratio <= 0.0:
		return
	# 0 から POP_SCALE まで大きくなって、もとの大きさにもどる。
	var pop: float = 1.0
	if ratio < 0.5:
		pop = POP_SCALE * ratio * 2.0
	elif ratio < 1.0:
		pop = lerpf(POP_SCALE, 1.0, ratio * 2.0 - 1.0)
	draw_set_transform(size * 0.5 * (1.0 - pop), 0.0, Vector2.ONE * pop)
	draw_style_box(_style, Rect2(Vector2.ZERO, size))
	var x: float = (size.x - _content_width()) * 0.5
	_draw_icon(Vector2(x + ICON_SIZE * 0.5, size.y * 0.5))
	x += ICON_SIZE + GAP
	var font: Font = get_theme_default_font()
	var base: Vector2 = Vector2(x, (size.y + font.get_ascent(FONT_SIZE) - font.get_descent(FONT_SIZE)) * 0.5)
	var text: String = EnemyBoosts.LABELS[kind]
	draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, TEXT_OUTLINE_SIZE, OUTLINE_COLOR)
	draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, TEXT_COLOR)
	_draw_chevrons(x + _text_width() + GAP)


## 上向きの山形を、下から積む。
func _draw_chevrons(left: float) -> void:
	var bottom: float = (size.y + CHEVRON_STEP * float(steps - 1) + CHEVRON_SIZE.y) * 0.5
	var lit: int = int(fmod(_time, CHEVRON_SECONDS) / CHEVRON_SECONDS * float(steps + 1))
	for index: int in steps:
		var y: float = bottom - CHEVRON_STEP * float(index)
		var color: Color = Color(TEXT_COLOR, 1.0 if index <= lit else CHEVRON_DIM)
		draw_polyline(PackedVector2Array([Vector2(left, y), Vector2(left + CHEVRON_SIZE.x * 0.5, y - CHEVRON_SIZE.y),
				Vector2(left + CHEVRON_SIZE.x, y)]), color, LINE_WIDTH, true)


## 性能の絵（中心 c、16px の中に収まる）。小さくても形がつぶれないよう、線と丸だけで描く。
func _draw_icon(c: Vector2) -> void:
	match kind:
		EnemyBoosts.Kind.AIM:
			_draw_target(c, 5.0)
		EnemyBoosts.Kind.LEAD:
			# 動く先（右）の的へ、点からのびる線。
			draw_circle(c + Vector2(-6.0, 3.0), 2.0, TEXT_COLOR)
			draw_dashed_line(c + Vector2(-4.0, 2.0), c + Vector2(1.0, -1.0), TEXT_COLOR, LINE_WIDTH, 2.5)
			draw_arc(c + Vector2(4.0, -2.0), 3.5, 0.0, TAU, 16, TEXT_COLOR, LINE_WIDTH, true)
		EnemyBoosts.Kind.DODGE:
			# 左右へよける矢印。
			for side: float in [-1.0, 1.0]:
				draw_line(c + Vector2(2.0 * side, 0.0), c + Vector2(7.0 * side, 0.0), TEXT_COLOR, LINE_WIDTH)
				draw_polyline(PackedVector2Array([c + Vector2(4.0 * side, -4.0), c + Vector2(7.5 * side, 0.0),
						c + Vector2(4.0 * side, 4.0)]), TEXT_COLOR, LINE_WIDTH, true)
		EnemyBoosts.Kind.SPEED:
			_draw_bullet(c + Vector2(3.0, 0.0))
			for y: float in [-3.5, 0.0, 3.5]:
				draw_line(c + Vector2(-8.0 if y == 0.0 else -6.0, y), c + Vector2(-2.5, y), TEXT_COLOR, 1.5)
		EnemyBoosts.Kind.BOUNCE:
			draw_line(c + Vector2(-7.0, 6.0), c + Vector2(7.0, 6.0), TEXT_COLOR, LINE_WIDTH)
			draw_polyline(PackedVector2Array([c + Vector2(-6.0, -5.0), c + Vector2(-0.5, 4.0), c + Vector2(5.0, -5.0)]),
					TEXT_COLOR, LINE_WIDTH, true)
			draw_circle(c + Vector2(5.0, -5.0), 2.5, TEXT_COLOR)
		EnemyBoosts.Kind.BULLETS:
			_draw_bullet(c + Vector2(-1.0, -3.5))
			_draw_bullet(c + Vector2(2.0, 3.5))
		EnemyBoosts.Kind.RAPID:
			for x: float in [-6.0, 0.0, 6.0]:
				draw_line(c + Vector2(x - 1.0, 4.0), c + Vector2(x + 1.0, -4.0), TEXT_COLOR, 3.0)
		EnemyBoosts.Kind.MINES:
			draw_circle(c, 6.0, TEXT_COLOR)
			draw_circle(c, 2.5, COLORS[kind])


func _draw_target(c: Vector2, radius: float) -> void:
	draw_arc(c, radius, 0.0, TAU, 20, TEXT_COLOR, LINE_WIDTH, true)
	draw_circle(c, 1.5, TEXT_COLOR)
	for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + direction * (radius - 1.5), c + direction * (radius + 3.0), TEXT_COLOR, LINE_WIDTH)


## 右向きの弾。
func _draw_bullet(c: Vector2) -> void:
	draw_rect(Rect2(c + Vector2(-4.0, -2.0), Vector2(5.0, 4.0)), TEXT_COLOR)
	draw_circle(c + Vector2(1.5, 0.0), 2.0, TEXT_COLOR)
