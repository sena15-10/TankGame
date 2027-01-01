class_name NewMark
extends Control
## 開始表示で、初めて出てくる敵の絵に貼る「NEW!」の印（おもちゃの箱に貼ってあるような、ギザギザのシール。仕様書 4-3）。
## 開始のジングル（stage_start.wav）の音の頭に合わせて、シールが「ペタッ」と貼られる。待ち時間は増やさない。
## 文字を Label にしないのは、敵の台数の文字（Label）だけを数えている確認用シーンに、まざらないようにするため。
## 一時停止で開始表示の時計が止まったら、この動きも止まるよう、別の時計を持たずに _process で進める。

const TEXT: String = "NEW!"
## 貼りつく時刻（秒。開始表示が出てから）。開始のジングルの 2・3・4 番目の音（ド・ミ・高いド）の頭。
## 後ろから使い、最後のシールがいちばん大きい音に合うようにする（1 種類なら 0.75、2 種類なら左から 0.45・0.75）。
const LAND_TIMES: Array[float] = [0.25, 0.45, 0.75]
## 貼りつく前に、大きく見えながら落ちてくる時間（秒）と、落ち始めの大きさ（倍）。
const FALL_SECONDS: float = 0.15
const FALL_SCALE: float = 2.2
## 落ちてくる間に見えてくる速さ（落ちる時間の何倍の速さで、はっきり見えるか。2 なら、半分落ちた所ではっきり見える）。
const FADE_IN_RATE: float = 2.0
## 貼りついたあと、シールと敵の絵がつぶれて戻るまでの時間（秒）と、つぶれる量（0.22 なら、横 1.22 倍・縦 0.78 倍）。
const SQUASH_SECONDS: float = 0.22
const MARK_SQUASH: float = 0.22
const ICON_SQUASH: float = 0.34
## つぶれて戻る間に、のびちぢみする回数。
const SQUASH_WAVES: float = 0.75
## 貼りついたときに飛び出す線（秒・本数・内と外のだ円の半径 px・太さ px）。
const BURST_SECONDS: float = 0.24
const BURST_LINES: int = 10
const BURST_INNER: Vector2 = Vector2(30.0, 20.0)
const BURST_OUTER: Vector2 = Vector2(58.0, 42.0)
const BURST_LENGTH: float = 0.45
const BURST_WIDTH: float = 3.0
const BURST_EDGE: float = 1.0
## 貼りついたあと、開始表示が終わるまで左右にゆれる角度（度）と、1 往復の時間（秒）。点滅はさせない。
const SWAY_DEG: float = 3.0
const SWAY_SECONDS: float = 0.8
## シールの傾き（度）と、敵の絵の中心からのずれ（px）。絵の上 1/3 だけにかけて、車体の色が見えるようにする。
const TILT_DEG: float = -8.0
const OFFSET: Vector2 = Vector2(0.0, -24.0)
## ギザギザの形: とがりの数、外側の半径（px）、へこみの深さ（とがりを 1 とした比）。
## 横は 74px。左右へ 20px ずつはみ出すが、となりの敵との間（22px）に収まる。
const SPIKES: int = 14
const RADIUS: Vector2 = Vector2(37.0, 19.5)
const INNER_RATIO: float = 0.80
## ふちの太さ（px）。外から 黒 → 白 → 赤。黒で明るい床と、白で赤い戦車・赤い壁と見分けがつく。
const BLACK_EDGE: float = 2.4
const WHITE_EDGE: float = 2.6
const FONT_SIZE: int = 18
const TEXT_OUTLINE_SIZE: int = 3
const BLACK_COLOR: Color = Color(0.0, 0.0, 0.0)
const WHITE_COLOR: Color = Color(1.0, 1.0, 1.0)
const FILL_COLOR: Color = Color(0.87, 0.13, 0.10)
const TEXT_OUTLINE_COLOR: Color = Color(0.35, 0.02, 0.02)
const BURST_COLOR: Color = Color(1.0, 0.9, 0.3)
const BURST_EDGE_COLOR: Color = Color(0.0, 0.0, 0.0, 0.8)

## 敵の絵の中心からのずれ（px）。大きな絵では、絵にかからないよう、右上へずらす。
var offset: Vector2 = OFFSET
var _icon: Control = null
var _land_time: float = 0.0
var _time: float = 0.0


## icon（敵の絵）に、開始表示が出てから land_time 秒後にシールを貼る。
## animate が false（ミスのやり直し）なら、動かさずに、はじめから貼っておく。
func _init(icon: Control, land_time: float, animate: bool) -> void:
	_icon = icon
	_land_time = land_time
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not animate:
		_time = INF


func _ready() -> void:
	# 動かさないときは _process を止める。_init で止めても、ready のときに Godot がまた動かすので、ここで止める。
	set_process(is_finite(_time))


## 全部で count 種類のうち index 番目（0〜）のシールを貼る時刻（秒）。3 種類より多いときは、前の分をまとめて貼る。
static func pick_land_time(index: int, count: int) -> float:
	return LAND_TIMES[clampi(LAND_TIMES.size() - count + index, 0, LAND_TIMES.size() - 1)]


func _process(delta: float) -> void:
	_time += delta
	_icon.pivot_offset = _icon.size * 0.5
	_icon.scale = _squash_scale(ICON_SQUASH)
	queue_redraw()


func _draw() -> void:
	var since_land: float = _time - _land_time
	if since_land < -FALL_SECONDS:
		return
	# 絵の位置は、列が並び終わってから決まるので、描くときに読む。
	var center: Vector2 = _icon.get_global_rect().get_center() - global_position + offset
	if since_land >= 0.0 and since_land < BURST_SECONDS:
		_draw_burst(center, since_land / BURST_SECONDS)
	var seal_scale: Vector2 = _squash_scale(MARK_SQUASH)
	var alpha: float = 1.0
	var tilt: float = TILT_DEG
	if since_land < 0.0:
		# だんだん速く落ちて、音の頭でぴたっと貼りつく。
		var fall: float = 1.0 + since_land / FALL_SECONDS
		seal_scale = Vector2.ONE * lerpf(FALL_SCALE, 1.0, fall * fall)
		alpha = minf(fall * FADE_IN_RATE, 1.0)
	elif is_finite(since_land):
		tilt += SWAY_DEG * sin(since_land * TAU / SWAY_SECONDS)
	draw_set_transform(center, deg_to_rad(tilt), seal_scale)
	_draw_seal(alpha)
	draw_set_transform(Vector2.ZERO)


## 貼りついた直後の、つぶれる → のびる → 元どおり の大きさ。amount はつぶれる量。
func _squash_scale(amount: float) -> Vector2:
	var since_land: float = _time - _land_time
	if since_land < 0.0 or since_land >= SQUASH_SECONDS:
		return Vector2.ONE
	var ratio: float = since_land / SQUASH_SECONDS
	var squash: float = amount * cos(ratio * TAU * SQUASH_WAVES) * (1.0 - ratio)
	return Vector2(1.0 + squash, 1.0 - squash)


func _draw_seal(alpha: float) -> void:
	draw_colored_polygon(_zigzag(RADIUS), Color(BLACK_COLOR, alpha))
	draw_colored_polygon(_zigzag(RADIUS - Vector2.ONE * BLACK_EDGE), Color(WHITE_COLOR, alpha))
	draw_colored_polygon(_zigzag(RADIUS - Vector2.ONE * (BLACK_EDGE + WHITE_EDGE)), Color(FILL_COLOR, alpha))
	var font: Font = get_theme_default_font()
	var width: float = font.get_string_size(TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE).x
	var base: Vector2 = Vector2(-width, font.get_ascent(FONT_SIZE) - font.get_descent(FONT_SIZE)) * 0.5
	draw_string_outline(font, base, TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, TEXT_OUTLINE_SIZE,
			Color(TEXT_OUTLINE_COLOR, alpha))
	draw_string(font, base, TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1.0, FONT_SIZE, Color(WHITE_COLOR, alpha))


## 貼りついたときの線。外へ飛びながら短くなって消える（ratio は 0 で始まり、1 で終わる）。
func _draw_burst(center: Vector2, ratio: float) -> void:
	var rest: float = 1.0 - ratio
	var near: float = 1.0 - rest * rest
	var far: float = minf(near + BURST_LENGTH * rest, 1.0)
	for index: int in BURST_LINES:
		var direction: Vector2 = Vector2.from_angle(TAU * (float(index) + 0.5) / float(BURST_LINES))
		var from: Vector2 = center + direction * BURST_INNER.lerp(BURST_OUTER, near)
		var to: Vector2 = center + direction * BURST_INNER.lerp(BURST_OUTER, far)
		draw_line(from, to, BURST_EDGE_COLOR, BURST_WIDTH + BURST_EDGE * 2.0)
		draw_line(from, to, BURST_COLOR, BURST_WIDTH)


## ギザギザの形（とがりとへこみを交互に並べた、つぶれた丸）。
static func _zigzag(radius: Vector2) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	for index: int in SPIKES * 2:
		var direction: Vector2 = Vector2.UP.rotated(TAU * float(index) / float(SPIKES * 2))
		points.append(direction * radius * (1.0 if index % 2 == 0 else INNER_RATIO))
	return points
