class_name Vfx
extends Node2D
## 短時間で消える軽量エフェクト（砲撃マズルパフ・跳弾スパーク・弾相殺・壊れる壁の破片）。

enum Mode {
	MUZZLE_PUFF,
	RICOCHET_SPARK,
	BULLET_CANCEL,
	WALL_DEBRIS,
}

const MUZZLE_DURATION: float = 0.10
const RICOCHET_DURATION: float = 0.10
const CANCEL_DURATION: float = 0.14
const DEBRIS_DURATION: float = 0.65

var _mode: Mode = Mode.MUZZLE_PUFF
var _duration: float = MUZZLE_DURATION
var _elapsed: float = 0.0
var _base_dir: Vector2 = Vector2.RIGHT

var _dirs: PackedVector2Array = PackedVector2Array()
var _speeds: PackedFloat32Array = PackedFloat32Array()
var _sizes: PackedFloat32Array = PackedFloat32Array()
var _rotations: PackedFloat32Array = PackedFloat32Array()
var _spin_speeds: PackedFloat32Array = PackedFloat32Array()
var _colors: PackedColorArray = PackedColorArray()


## 砲撃時: 砲口に小さな白〜薄オレンジの丸い煙パフ（約0.10秒）。
static func spawn_muzzle_puff(parent: Node, world_pos: Vector2, shoot_dir: Vector2) -> void:
	if parent == null:
		return
	var vfx: Vfx = Vfx.new()
	vfx._setup_muzzle(shoot_dir)
	parent.add_child(vfx)
	vfx.global_position = world_pos


## 跳弾時: 壁との衝突点に白〜オレンジの放射状小スパーク（約0.10秒）。
static func spawn_ricochet_spark(parent: Node, world_pos: Vector2, wall_normal: Vector2) -> void:
	if parent == null:
		return
	var vfx: Vfx = Vfx.new()
	vfx._setup_ricochet(wall_normal)
	parent.add_child(vfx)
	vfx.global_position = world_pos


## 相殺時: 弾同士の衝突点に小規模な白オレンジの閃光と煙（約0.14秒）。
static func spawn_bullet_cancel(parent: Node, world_pos: Vector2) -> void:
	if parent == null:
		return
	var vfx: Vfx = Vfx.new()
	vfx._setup_cancel()
	parent.add_child(vfx)
	vfx.global_position = world_pos


## 壁破壊時: 壊せる壁から茶〜ピンクのブロック破片が外周へ飛散（約0.65秒）。
static func spawn_wall_debris(parent: Node, world_pos: Vector2, blast_origin: Vector2) -> void:
	if parent == null:
		return
	var vfx: Vfx = Vfx.new()
	vfx._setup_debris(world_pos, blast_origin)
	parent.add_child(vfx)
	vfx.global_position = world_pos


func _setup_muzzle(shoot_dir: Vector2) -> void:
	z_index = 3
	_mode = Mode.MUZZLE_PUFF
	_duration = MUZZLE_DURATION
	_base_dir = shoot_dir.normalized() if not shoot_dir.is_zero_approx() else Vector2.RIGHT
	var base_angle: float = _base_dir.angle()
	for i: int in 3:
		var spread: float = deg_to_rad(randf_range(-28.0, 28.0))
		_dirs.append(Vector2.from_angle(base_angle + spread))
		_speeds.append(randf_range(36.0, 72.0))
		_sizes.append(randf_range(3.5, 5.5))


func _setup_ricochet(wall_normal: Vector2) -> void:
	z_index = 3
	_mode = Mode.RICOCHET_SPARK
	_duration = RICOCHET_DURATION
	var n: Vector2 = wall_normal.normalized() if not wall_normal.is_zero_approx() else Vector2.UP
	var base_angle: float = n.angle()
	for i: int in 6:
		var offset_deg: float = lerpf(-68.0, 68.0, float(i) / 5.0) + randf_range(-8.0, 8.0)
		_dirs.append(Vector2.from_angle(base_angle + deg_to_rad(offset_deg)))
		_speeds.append(randf_range(95.0, 155.0))
		_sizes.append(randf_range(4.5, 7.5))


func _setup_cancel() -> void:
	z_index = 3
	_mode = Mode.BULLET_CANCEL
	_duration = CANCEL_DURATION
	for i: int in 5:
		var angle: float = (TAU * float(i) / 5.0) + randf_range(-0.3, 0.3)
		_dirs.append(Vector2.from_angle(angle))
		_speeds.append(randf_range(40.0, 75.0))
		_sizes.append(randf_range(4.0, 6.2))


func _setup_debris(world_pos: Vector2, blast_origin: Vector2) -> void:
	z_index = 3
	_mode = Mode.WALL_DEBRIS
	_duration = DEBRIS_DURATION
	var outward: Vector2 = world_pos - blast_origin
	var has_outward: bool = blast_origin.is_finite() and not outward.is_zero_approx()
	var base_angle: float = outward.angle() if has_outward else 0.0
	var palette: Array[Color] = [
		Color(0.72, 0.45, 0.25),
		Color(0.55, 0.33, 0.18),
		Color(0.88, 0.58, 0.48),
		Color(0.96, 0.66, 0.82),
	]
	for i: int in 10:
		var angle: float = (base_angle + deg_to_rad(randf_range(-65.0, 65.0))
				if has_outward else randf() * TAU)
		_dirs.append(Vector2.from_angle(angle))
		_speeds.append(randf_range(55.0, 135.0))
		_sizes.append(randf_range(4.5, 8.0))
		_rotations.append(randf() * TAU)
		_spin_speeds.append(randf_range(-9.0, 9.0))
		_colors.append(palette[i % palette.size()])


func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= _duration:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var t: float = clampf(_elapsed / _duration, 0.0, 1.0)
	match _mode:
		Mode.MUZZLE_PUFF:
			_draw_muzzle_puff(t)
		Mode.RICOCHET_SPARK:
			_draw_ricochet_spark(t)
		Mode.BULLET_CANCEL:
			_draw_bullet_cancel(t)
		Mode.WALL_DEBRIS:
			_draw_wall_debris(t)


func _draw_muzzle_puff(t: float) -> void:
	var ease_out: float = 1.0 - (1.0 - t) * (1.0 - t)
	var alpha: float = 1.0 - t
	# 砲口直後の薄オレンジ発光 → 白っぽい丸煙パフへ変化
	var puff_color: Color = Color(1.0, 0.72, 0.42).lerp(Color(0.96, 0.94, 0.90), t)
	for i: int in _dirs.size():
		var pos: Vector2 = _dirs[i] * (_speeds[i] * _elapsed * 0.75)
		var radius: float = _sizes[i] * (0.65 + 0.75 * ease_out)
		draw_circle(pos, radius, Color(puff_color, alpha * 0.85))
	if t < 0.55:
		var flash_a: float = 1.0 - (t / 0.55)
		draw_circle(_base_dir * 2.5, 5.0 * (1.0 - t * 0.4), Color(1.0, 0.98, 0.92, flash_a))


func _draw_ricochet_spark(t: float) -> void:
	var alpha: float = 1.0 - t
	if t < 0.5:
		draw_circle(Vector2.ZERO, 4.2 * (1.0 - t), Color(1.0, 0.96, 0.85, alpha))
	for i: int in _dirs.size():
		var dir: Vector2 = _dirs[i]
		var head_dist: float = _speeds[i] * _elapsed
		var tail_dist: float = maxf(0.0, head_dist - _sizes[i] * (1.2 - 0.6 * t))
		var spark_color: Color = Color(1.0, 0.95, 0.80).lerp(Color(1.0, 0.58, 0.18), t)
		draw_line(dir * tail_dist, dir * head_dist, Color(spark_color, alpha), 2.0)


func _draw_bullet_cancel(t: float) -> void:
	# 前半: 白オレンジの小閃光、全体: 小さな丸煙パフの拡散
	var smoke_alpha: float = (1.0 - t) * 0.80
	for i: int in _dirs.size():
		var pos: Vector2 = _dirs[i] * (_speeds[i] * _elapsed)
		var radius: float = _sizes[i] * (0.6 + 0.6 * t)
		draw_circle(pos, radius, Color(0.85, 0.80, 0.76, smoke_alpha))
	if t < 0.55:
		var ft: float = t / 0.55
		var fa: float = 1.0 - ft
		draw_circle(Vector2.ZERO, 11.5 * (0.5 + 0.5 * ft), Color(1.0, 0.64, 0.24, fa * 0.85))
		draw_circle(Vector2.ZERO, 6.5 * (1.0 - ft * 0.4), Color(1.0, 0.99, 0.94, fa))


func _draw_wall_debris(t: float) -> void:
	var ease_out: float = 1.0 - pow(1.0 - t, 2.2)
	var alpha: float = clampf((1.0 - t) * 1.35, 0.0, 1.0)
	# 乾いた砂煙パフ
	if t < 0.75:
		var sa: float = (1.0 - t / 0.75) * 0.55
		draw_circle(Vector2.ZERO, 14.0 + 12.0 * ease_out, Color(0.45, 0.38, 0.36, sa))
	# 外周へ回転しながら飛び散る茶〜ピンクのブロック破片
	for i: int in _dirs.size():
		var dist: float = _speeds[i] * _duration * ease_out * 0.55
		var pos: Vector2 = _dirs[i] * dist
		var angle: float = _rotations[i] + _spin_speeds[i] * _elapsed
		var s: float = _sizes[i] * (1.0 - 0.35 * t)
		draw_set_transform(pos, angle, Vector2.ONE)
		draw_rect(Rect2(Vector2(-s * 0.5, -s * 0.38), Vector2(s, s * 0.76)),
				Color(_colors[i], alpha))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
