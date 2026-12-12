class_name BulletExplosion
extends Node2D
## 弾が反射できる回数をすべて使い切って壁に当たったときの小爆発エフェクト。
## 戦車の撃破（0.80秒）や地雷の爆発（1.10秒）と見まちがえないよう、ひと回り小さく短い演出にし、
## 火球・煙・火花を壁の法線側（部屋の内側）へ向けて広げる。終わると自動で消える。

const GROUP: StringName = &"bullet_explosions"

## 色は Explosion と同じ系統にそろえ、ゲーム全体の爆発の見た目になじませる。
const FIRE_ORANGE: Color = Color(1.0, 0.420, 0.102)
const FIRE_RED: Color = Color(0.922, 0.231, 0.094)
const FIRE_YELLOW: Color = Color(1.0, 0.902, 0.322)
const SPARK_ORANGE: Color = Color(1.0, 0.560, 0.140)
const FLASH_WHITE: Color = Color(1.0, 1.0, 1.0)
const SMOKE_BROWN: Color = Color(0.420, 0.353, 0.353)

## 全体の時間（duration）に対する各段階の割合。
const FLASH_END_RATIO: float = 0.20
const RING_END_RATIO: float = 0.42
const FIRE_START_RATIO: float = 0.04
const FIRE_END_RATIO: float = 0.54
const SPARK_START_RATIO: float = 0.05
const SPARK_END_RATIO: float = 0.86
const SMOKE_START_RATIO: float = 0.16
const FIRE_FADE_START: float = 0.52
const RING_SEGMENTS: int = 24

## 壁の法線を中心にした広がり角（度）とばらつき。壁の中へ埋もれすぎないよう半球状に散らす。
const LOBE_HALF_SPREAD_DEG: float = 65.0
const LOBE_JITTER_DEG: float = 10.0
const LOBE_SCALE_MIN: float = 0.72
const LOBE_SCALE_MAX: float = 1.02
const LOBE_OFFSET_FACTOR: float = 0.52
const LOBE_RADIUS_FACTOR: float = 0.60
const FIRE_OUTER_SCALE: float = 1.08
const FIRE_CORE_SCALE: float = 0.64
const FLASH_CORE_SCALE: float = 0.64
const SMOKE_HALF_SPREAD_DEG: float = 78.0
const SMOKE_JITTER_DEG: float = 12.0
const SMOKE_MIN_DIST_RATIO: float = 0.42
const SMOKE_ALPHA_MAX: float = 0.78
const SPARK_HALF_SPREAD_DEG: float = 84.0
const SPARK_MIN_DIST_RATIO: float = 0.45

@export var duration: float = 0.36
## 壁の表面ぴったりだと火球の半分が壁に重なるため、法線の向きへ少しだけ浮かせる距離（px）。
@export var wall_offset: float = 2.5
@export var flash_start_radius: float = 5.5
@export var flash_end_radius: float = 14.5
@export var shock_ring_end_radius: float = 18.0
@export var shock_ring_width: float = 1.8
@export var fireball_start_radius: float = 6.5
@export var fireball_end_radius: float = 13.5
@export var lobe_count: int = 4
@export var smoke_count: int = 5
@export var smoke_max_distance: float = 20.0
@export var smoke_min_radius: float = 4.5
@export var smoke_max_radius: float = 7.5
@export var spark_count: int = 8
@export var spark_max_distance: float = 28.0
@export var spark_min_radius: float = 1.4
@export var spark_max_radius: float = 2.4

var _elapsed: float = 0.0
var _wall_normal: Vector2 = Vector2.UP
var _hit_position: Vector2 = Vector2.ZERO
var _has_hit_position: bool = false
var _lobe_dirs: PackedVector2Array = PackedVector2Array()
var _lobe_scales: PackedFloat32Array = PackedFloat32Array()
var _smoke_dirs: PackedVector2Array = PackedVector2Array()
var _smoke_dists: PackedFloat32Array = PackedFloat32Array()
var _smoke_radii: PackedFloat32Array = PackedFloat32Array()
var _spark_dirs: PackedVector2Array = PackedVector2Array()
var _spark_dists: PackedFloat32Array = PackedFloat32Array()
var _spark_radii: PackedFloat32Array = PackedFloat32Array()
var _spark_colors: PackedColorArray = PackedColorArray()


## シーンツリーへ入れる前、または入れた直後に呼ぶ。衝突位置と壁の法線を受け取る。
func setup(hit_position: Vector2, wall_normal: Vector2) -> void:
	_wall_normal = wall_normal.normalized() if not wall_normal.is_zero_approx() else Vector2.UP
	_hit_position = hit_position
	_has_hit_position = true
	var target_pos: Vector2 = _hit_position + _wall_normal * wall_offset
	if is_inside_tree():
		global_position = target_pos
	else:
		position = target_pos


func _ready() -> void:
	add_to_group(GROUP)
	if _has_hit_position:
		global_position = _hit_position + _wall_normal * wall_offset
	var base_angle: float = _wall_normal.angle()
	var lobes: int = maxi(lobe_count, 1)
	for i: int in lobes:
		var ratio_i: float = float(i) / float(maxi(lobes - 1, 1)) if lobes > 1 else 0.5
		var deg: float = lerpf(-LOBE_HALF_SPREAD_DEG, LOBE_HALF_SPREAD_DEG, ratio_i) \
				+ randf_range(-LOBE_JITTER_DEG, LOBE_JITTER_DEG)
		_lobe_dirs.append(Vector2.from_angle(base_angle + deg_to_rad(deg)))
		_lobe_scales.append(randf_range(LOBE_SCALE_MIN, LOBE_SCALE_MAX))
	var smokes: int = maxi(smoke_count, 1)
	for i: int in smokes:
		var ratio_i: float = float(i) / float(maxi(smokes - 1, 1)) if smokes > 1 else 0.5
		var deg: float = lerpf(-SMOKE_HALF_SPREAD_DEG, SMOKE_HALF_SPREAD_DEG, ratio_i) \
				+ randf_range(-SMOKE_JITTER_DEG, SMOKE_JITTER_DEG)
		_smoke_dirs.append(Vector2.from_angle(base_angle + deg_to_rad(deg)))
		_smoke_dists.append(randf_range(smoke_max_distance * SMOKE_MIN_DIST_RATIO, smoke_max_distance))
		_smoke_radii.append(randf_range(smoke_min_radius, smoke_max_radius))
	var spark_palette: Array[Color] = [FIRE_YELLOW, SPARK_ORANGE, FLASH_WHITE]
	for i: int in maxi(spark_count, 0):
		var deg: float = randf_range(-SPARK_HALF_SPREAD_DEG, SPARK_HALF_SPREAD_DEG)
		_spark_dirs.append(Vector2.from_angle(base_angle + deg_to_rad(deg)))
		_spark_dists.append(randf_range(spark_max_distance * SPARK_MIN_DIST_RATIO, spark_max_distance))
		_spark_radii.append(randf_range(spark_min_radius, spark_max_radius))
		_spark_colors.append(spark_palette[i % spark_palette.size()])


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var ratio: float = clampf(_elapsed / maxf(duration, 0.001), 0.0, 1.0)
	_draw_smoke(ratio)
	_draw_sparks(ratio)
	_draw_shock_ring(ratio)
	_draw_fireball(ratio)
	_draw_flash(ratio)


func _draw_smoke(ratio: float) -> void:
	if ratio < SMOKE_START_RATIO:
		return
	var smoke_t: float = clampf((ratio - SMOKE_START_RATIO) / (1.0 - SMOKE_START_RATIO), 0.0, 1.0)
	var ease_s: float = 1.0 - pow(1.0 - smoke_t, 2.2)
	var smoke_alpha: float = (1.0 - smoke_t) * SMOKE_ALPHA_MAX
	for i: int in _smoke_dirs.size():
		var puff_pos: Vector2 = _smoke_dirs[i] * (_smoke_dists[i] * (0.25 + 0.75 * ease_s))
		var puff_r: float = _smoke_radii[i] * (0.65 + 0.55 * ease_s)
		draw_circle(puff_pos, puff_r, Color(SMOKE_BROWN, smoke_alpha))


func _draw_sparks(ratio: float) -> void:
	if ratio < SPARK_START_RATIO or ratio > SPARK_END_RATIO:
		return
	var spark_t: float = clampf(
			(ratio - SPARK_START_RATIO) / (SPARK_END_RATIO - SPARK_START_RATIO), 0.0, 1.0)
	var ease_p: float = 1.0 - pow(1.0 - spark_t, 2.5)
	var spark_alpha: float = 1.0 - spark_t
	for i: int in _spark_dirs.size():
		var spark_pos: Vector2 = _spark_dirs[i] * (_spark_dists[i] * ease_p)
		var spark_r: float = _spark_radii[i] * (1.0 - 0.35 * spark_t)
		draw_circle(spark_pos, spark_r, Color(_spark_colors[i], spark_alpha))


func _draw_shock_ring(ratio: float) -> void:
	if ratio > RING_END_RATIO:
		return
	var ring_t: float = clampf(ratio / RING_END_RATIO, 0.0, 1.0)
	var ease_r: float = 1.0 - pow(1.0 - ring_t, 2.4)
	var ring_r: float = lerpf(flash_start_radius, shock_ring_end_radius, ease_r)
	var ring_alpha: float = (1.0 - ring_t) * 0.85
	draw_arc(Vector2.ZERO, ring_r, 0.0, TAU, RING_SEGMENTS,
			Color(FIRE_YELLOW, ring_alpha), shock_ring_width)


func _draw_fireball(ratio: float) -> void:
	if ratio < FIRE_START_RATIO or ratio > FIRE_END_RATIO:
		return
	var fire_t: float = clampf(
			(ratio - FIRE_START_RATIO) / (FIRE_END_RATIO - FIRE_START_RATIO), 0.0, 1.0)
	var grow: float = 1.0 - pow(1.0 - fire_t, 2.0)
	var fire_alpha: float = (1.0 if fire_t < FIRE_FADE_START
			else 1.0 - (fire_t - FIRE_FADE_START) / (1.0 - FIRE_FADE_START))
	var base_r: float = lerpf(fireball_start_radius, fireball_end_radius, grow)
	draw_circle(Vector2.ZERO, base_r * FIRE_OUTER_SCALE, Color(FIRE_RED, fire_alpha * 0.88))
	draw_circle(Vector2.ZERO, base_r, Color(FIRE_ORANGE, fire_alpha))
	for i: int in _lobe_dirs.size():
		var lobe_scale: float = _lobe_scales[i]
		var lobe_pos: Vector2 = _lobe_dirs[i] * (base_r * LOBE_OFFSET_FACTOR * lobe_scale)
		draw_circle(lobe_pos, base_r * LOBE_RADIUS_FACTOR * lobe_scale,
				Color(FIRE_ORANGE, fire_alpha))
	draw_circle(Vector2.ZERO, base_r * FIRE_CORE_SCALE, Color(FIRE_YELLOW, fire_alpha))


func _draw_flash(ratio: float) -> void:
	if ratio > FLASH_END_RATIO:
		return
	var flash_t: float = clampf(ratio / FLASH_END_RATIO, 0.0, 1.0)
	var flash_alpha: float = 1.0 - flash_t * 0.70
	var flash_r: float = lerpf(
			flash_start_radius, flash_end_radius, 1.0 - (1.0 - flash_t) * (1.0 - flash_t))
	draw_circle(Vector2.ZERO, flash_r, Color(FIRE_YELLOW, flash_alpha * 0.85))
	draw_circle(Vector2.ZERO, flash_r * FLASH_CORE_SCALE, Color(FLASH_WHITE, flash_alpha))
