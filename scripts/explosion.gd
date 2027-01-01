class_name Explosion
extends Node2D
## 戦車撃破（0.80秒）および地雷爆発（1.10秒）のタイムライン演出。終わると自動で消える。

enum Kind {
	TANK,
	MINE,
}

const GROUP: StringName = &"explosions"
const MAX_RADIUS: float = 40.0
const TANK_DURATION: float = 0.80
const MINE_DURATION: float = 1.10

## 共通カラー定数（仕様の16進カラーコード準拠）。
const FIRE_ORANGE: Color = Color(1.0, 0.420, 0.102)   # #FF6B1A
const FIRE_RED: Color = Color(0.922, 0.231, 0.094)    # #EB3B18
const FIRE_YELLOW: Color = Color(1.0, 0.902, 0.322)   # #FFE652
const SMOKE_BROWN: Color = Color(0.420, 0.353, 0.353) # #6B5A5A
const MINE_RIM_PINK: Color = Color(0.961, 0.659, 0.816) # #F5A8D0
const MINE_FLASH_CYAN: Color = Color(0.710, 0.949, 1.0)
const TANK_FLASH_BLUE: Color = Color(0.812, 0.918, 1.0)

var _kind: Kind = Kind.TANK
var _elapsed: float = 0.0

var _lobe_dirs: PackedVector2Array = PackedVector2Array()
var _lobe_scales: PackedFloat32Array = PackedFloat32Array()
var _smoke_dirs: PackedVector2Array = PackedVector2Array()
var _smoke_dists: PackedFloat32Array = PackedFloat32Array()
var _smoke_radii: PackedFloat32Array = PackedFloat32Array()
var _spark_dirs: PackedVector2Array = PackedVector2Array()
var _spark_dists: PackedFloat32Array = PackedFloat32Array()
var _spark_radii: PackedFloat32Array = PackedFloat32Array()
var _spark_colors: PackedColorArray = PackedColorArray()


## 地雷爆発用のタイムライン（1.10秒・水色〜白＋淡ピンク外縁フラッシュ）に切り替える。
## シーンツリーへ追加する前に呼ぶ。
func setup_mine() -> void:
	_kind = Kind.MINE


func _ready() -> void:
	add_to_group(GROUP)
	var is_mine: bool = (_kind == Kind.MINE)
	var lobe_count: int = 7 if is_mine else 5
	for i: int in lobe_count:
		var angle: float = (TAU * float(i) / float(lobe_count)) + randf_range(-0.25, 0.25)
		_lobe_dirs.append(Vector2.from_angle(angle))
		_lobe_scales.append(randf_range(0.78, 1.05))

	var smoke_count: int = 11 if is_mine else 7
	var smoke_max_dist: float = 56.0 if is_mine else 36.0
	for i: int in smoke_count:
		var angle: float = (TAU * float(i) / float(smoke_count)) + randf_range(-0.3, 0.3)
		_smoke_dirs.append(Vector2.from_angle(angle))
		_smoke_dists.append(randf_range(smoke_max_dist * 0.45, smoke_max_dist))
		_smoke_radii.append(randf_range(11.0, 17.5) if is_mine else randf_range(8.5, 13.5))

	var spark_palette: Array[Color] = [
		Color(1.0, 0.58, 0.84),  # ピンク
		Color(0.49, 0.93, 1.0),  # 水色
		Color(1.0, 1.0, 1.0),    # 白
	]
	var spark_count: int = 20 if is_mine else 16
	var spark_max_dist: float = 78.0 if is_mine else 54.0
	for i: int in spark_count:
		var angle: float = randf() * TAU
		_spark_dirs.append(Vector2.from_angle(angle))
		_spark_dists.append(randf_range(spark_max_dist * 0.45, spark_max_dist))
		_spark_radii.append(randf_range(1.8, 3.2))
		_spark_colors.append(spark_palette[i % spark_palette.size()])


## まわりの床を照らす強さ（1〜0）。はじめがいちばん明るく、消えるまでにだんだん暗くなる（BattleGlow が使う）。
func get_light_strength() -> float:
	return clampf(1.0 - _elapsed / TANK_DURATION, 0.0, 1.0)


func _process(delta: float) -> void:
	_elapsed += delta
	var total: float = MINE_DURATION if _kind == Kind.MINE else TANK_DURATION
	if _elapsed >= total:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	if _kind == Kind.MINE:
		_draw_mine_explosion()
	else:
		_draw_tank_explosion()


func _draw_tank_explosion() -> void:
	var t: float = _elapsed
	# 3. 0.20〜0.80秒: 濃灰茶色の丸い煙玉 + ピンク・水色・白の細かな火花粒子
	if t >= 0.16 and t <= TANK_DURATION:
		var st: float = clampf((t - 0.16) / (TANK_DURATION - 0.16), 0.0, 1.0)
		var ease_s: float = 1.0 - pow(1.0 - st, 2.2)
		var smoke_alpha: float = (1.0 - st) * 0.82
		for i: int in _smoke_dirs.size():
			var pos: Vector2 = _smoke_dirs[i] * (_smoke_dists[i] * (0.25 + 0.75 * ease_s))
			var rad: float = _smoke_radii[i] * (0.65 + 0.55 * ease_s)
			draw_circle(pos, rad, Color(SMOKE_BROWN, smoke_alpha))

	if t >= 0.12 and t <= TANK_DURATION:
		var pt: float = clampf((t - 0.12) / (TANK_DURATION - 0.12), 0.0, 1.0)
		var ease_p: float = 1.0 - pow(1.0 - pt, 2.5)
		var spark_alpha: float = 1.0 - pt
		for i: int in _spark_dirs.size():
			var pos: Vector2 = _spark_dirs[i] * (_spark_dists[i] * ease_p)
			draw_circle(pos, _spark_radii[i] * (1.0 - 0.4 * pt),
					Color(_spark_colors[i], spark_alpha))

	# 2. 0.05〜0.28秒: 丸みのあるオレンジ〜黄色の火球が膨張
	if t >= 0.04 and t <= 0.30:
		var ft: float = clampf((t - 0.04) / 0.26, 0.0, 1.0)
		var grow: float = 1.0 - pow(1.0 - ft, 2.0)
		var fa: float = 1.0 if ft < 0.55 else (1.0 - (ft - 0.55) / 0.45)
		var base_r: float = lerpf(12.0, 26.0, grow)
		draw_circle(Vector2.ZERO, base_r, Color(FIRE_ORANGE, fa))
		for i: int in _lobe_dirs.size():
			var lpos: Vector2 = _lobe_dirs[i] * (base_r * 0.55 * _lobe_scales[i])
			draw_circle(lpos, base_r * 0.62 * _lobe_scales[i], Color(FIRE_ORANGE, fa))
		draw_circle(Vector2.ZERO, base_r * 0.68, Color(FIRE_YELLOW, fa))

	# 1. 0.00〜0.07秒: 中心に高輝度の白〜淡青の閃光球
	if t <= 0.075:
		var flt: float = clampf(t / 0.075, 0.0, 1.0)
		var fla: float = 1.0 - flt * 0.65
		var flr: float = lerpf(10.0, 27.0, 1.0 - (1.0 - flt) * (1.0 - flt))
		draw_circle(Vector2.ZERO, flr, Color(TANK_FLASH_BLUE, fla * 0.9))
		draw_circle(Vector2.ZERO, flr * 0.68, Color(1.0, 1.0, 1.0, fla))


func _draw_mine_explosion() -> void:
	var t: float = _elapsed
	# 3. 0.45〜1.10秒（0.35秒から立ち上がり）: 煙が外周へ拡散して消滅
	if t >= 0.35 and t <= MINE_DURATION:
		var st: float = clampf((t - 0.35) / (MINE_DURATION - 0.35), 0.0, 1.0)
		var ease_s: float = 1.0 - pow(1.0 - st, 2.0)
		var smoke_alpha: float = (1.0 - st) * 0.80
		for i: int in _smoke_dirs.size():
			var pos: Vector2 = _smoke_dirs[i] * (_smoke_dists[i] * (0.30 + 0.70 * ease_s))
			var rad: float = _smoke_radii[i] * (0.70 + 0.60 * ease_s)
			draw_circle(pos, rad, Color(SMOKE_BROWN, smoke_alpha))

	if t >= 0.14 and t <= 0.95:
		var pt: float = clampf((t - 0.14) / 0.81, 0.0, 1.0)
		var ease_p: float = 1.0 - pow(1.0 - pt, 2.4)
		var spark_alpha: float = 1.0 - pt
		for i: int in _spark_dirs.size():
			var pos: Vector2 = _spark_dirs[i] * (_spark_dists[i] * ease_p)
			draw_circle(pos, _spark_radii[i] * (1.1 - 0.4 * pt),
					Color(_spark_colors[i], spark_alpha))

	# 2. 0.12〜0.55秒: 大径のオレンジ〜赤の火球が展開
	if t >= 0.10 and t <= 0.56:
		var ft: float = clampf((t - 0.10) / 0.46, 0.0, 1.0)
		var grow: float = 1.0 - pow(1.0 - ft, 2.2)
		var fa: float = 1.0 if ft < 0.55 else (1.0 - (ft - 0.55) / 0.45)
		var base_r: float = lerpf(22.0, 44.0, grow)
		draw_circle(Vector2.ZERO, base_r * 1.08, Color(FIRE_RED, fa * 0.92))
		for i: int in _lobe_dirs.size():
			var lpos: Vector2 = _lobe_dirs[i] * (base_r * 0.58 * _lobe_scales[i])
			draw_circle(lpos, base_r * 0.60 * _lobe_scales[i], Color(FIRE_ORANGE, fa))
		draw_circle(Vector2.ZERO, base_r * 0.66, Color(FIRE_YELLOW, fa))

	# 1. 0.00〜0.15秒: 大型の水色〜白の球状発光フラッシュ（外縁は淡ピンク #F5A8D0）が一気に膨張
	if t <= 0.155:
		var flt: float = clampf(t / 0.155, 0.0, 1.0)
		var ease_fl: float = 1.0 - pow(1.0 - flt, 2.6)
		var fla: float = 1.0 - pow(flt, 1.8) * 0.75
		var flr: float = lerpf(16.0, 60.0, ease_fl)
		draw_circle(Vector2.ZERO, flr, Color(MINE_RIM_PINK, fla * 0.88))
		draw_circle(Vector2.ZERO, flr * 0.88, Color(MINE_FLASH_CYAN, fla * 0.95))
		draw_circle(Vector2.ZERO, flr * 0.62, Color(1.0, 1.0, 1.0, fla))
