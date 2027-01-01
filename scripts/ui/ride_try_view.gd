class_name RideTryView
extends Control
## 性能を決める画面の「ためし撃ち」。小さな部屋の中で、決めた性能の戦車が上下に動きながら撃つ様子を見せる。
## 「弾の速さ 7.2」のような数だけでは分かりにくいので、変えたらすぐ、動きのちがいが見えるように。
## 本物の戦車・弾は使わず、ここで動きをまねて描くだけ（タイトルの上に、面や音を作らないように）。

const VIEW_SIZE: Vector2 = Vector2(256.0, 244.0)
## 1マスの大きさ（px）。本物の 32px より小さくして、跳ね返りの先まで入るようにする。
const TILE: float = 24.0
const WALL: float = 14.0
const TANK_X: float = 44.0
const TURN_MARGIN: float = 40.0
const AIM_ANGLE: float = -0.62
const BULLET_SIZE: float = 3.6
const TANK_SIDE: float = 38.0
const MUZZLE_LENGTH: float = 20.0
const TAIL_LENGTH: float = 13.0
const SHADOW_OFFSET: Vector2 = Vector2(3.0, 5.0)
const MINE_LEFT: float = 96.0
const MINE_GAP: float = 21.0
const MINE_RADIUS: float = 7.0
const DASH: float = 5.0
const SPARK_SECONDS: float = 0.18
const FLOOR_TEXTURE: Texture2D = preload("res://assets/textures/floor_wood.png")
const WALL_TEXTURE: Texture2D = preload("res://assets/textures/wall_wood.png")
const WALL_COLOR: Color = Color(0.72, 0.52, 0.30)
const FLOOR_COLOR: Color = Color(0.55, 0.40, 0.28)
const SHADE_COLOR: Color = Color(0.0, 0.0, 0.05, 0.35)
const TAIL_COLOR: Color = Color(1.0, 0.72, 0.25, 0.75)
const FAST_TAIL_COLOR: Color = Color(0.45, 0.82, 1.0, 0.85)

var _stats: TankStats = null
var _smart_aim: bool = false
var _tank_y: float = VIEW_SIZE.y * 0.5
var _direction: float = 1.0
var _cooldown: float = 0.0
## 飛んでいる弾。[場所, 向き, 残りの跳ね返り]
var _shots: Array[Array] = []
## 壁に当たった火花。[場所, 残りの秒]
var _sparks: Array[Array] = []


func _init() -> void:
	name = "TryView"
	size = VIEW_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func show_stats(stats: TankStats, smart_aim: bool) -> void:
	_stats = stats
	_smart_aim = smart_aim


func _process(delta: float) -> void:
	if _stats == null or not is_visible_in_tree():
		return
	var scale_rate: float = TILE / float(Constants.TILE_SIZE)
	_tank_y += _direction * _stats.move_speed * scale_rate * delta
	if _tank_y < TURN_MARGIN or _tank_y > VIEW_SIZE.y - TURN_MARGIN:
		_tank_y = clampf(_tank_y, TURN_MARGIN, VIEW_SIZE.y - TURN_MARGIN)
		_direction = -_direction
	_cooldown -= delta
	if _cooldown <= 0.0 and _shots.size() + _stats.fan_shots <= _stats.max_bullets:
		_cooldown = _stats.fire_interval
		for index: int in _stats.fan_shots:
			var spread: float = deg_to_rad(_stats.fan_angle_deg) * (float(index) - float(_stats.fan_shots - 1) * 0.5)
			_shots.append([_muzzle(), Vector2.from_angle(AIM_ANGLE + spread), _stats.max_bounces])
	for shot: Array in _shots:
		_move_shot(shot, _stats.bullet_speed * scale_rate * delta)
	_shots = _shots.filter(func(shot: Array) -> bool: return int(shot[2]) >= 0)
	for spark: Array in _sparks:
		spark[1] = float(spark[1]) - delta
	_sparks = _sparks.filter(func(spark: Array) -> bool: return float(spark[1]) > 0.0)
	queue_redraw()


func _muzzle() -> Vector2:
	return Vector2(TANK_X, _tank_y) + Vector2.from_angle(AIM_ANGLE) * MUZZLE_LENGTH


static func _room() -> Rect2:
	return Rect2(Vector2.ZERO, VIEW_SIZE).grow(-WALL - BULLET_SIZE)


func _move_shot(shot: Array, distance: float) -> void:
	var room: Rect2 = _room()
	var at: Vector2 = (shot[0] as Vector2) + (shot[1] as Vector2) * distance
	var direction: Vector2 = shot[1] as Vector2
	var bounced: bool = false
	if at.x < room.position.x or at.x > room.end.x:
		direction.x = -direction.x
		bounced = true
	if at.y < room.position.y or at.y > room.end.y:
		direction.y = -direction.y
		bounced = true
	shot[0] = at.clamp(room.position, room.end)
	shot[1] = direction
	if bounced:
		shot[2] = int(shot[2]) - 1
		_sparks.append([shot[0], SPARK_SECONDS])


func _draw() -> void:
	_draw_room()
	if _stats == null:
		return
	for index: int in _stats.max_mines:
		var at: Vector2 = Vector2(MINE_LEFT + MINE_GAP * float(index), VIEW_SIZE.y - WALL - MINE_GAP * 0.75)
		draw_circle(at + SHADOW_OFFSET * 0.5, MINE_RADIUS, SHADE_COLOR, true, -1.0, true)
		draw_circle(at, MINE_RADIUS, HudArt.INK, true, -1.0, true)
		draw_circle(at, MINE_RADIUS - 1.8, HudArt.GOLD, true, -1.0, true)
		draw_circle(at, 2.0, Color(0.85, 0.2, 0.12), true, -1.0, true)
	if _smart_aim:
		_draw_aim_line()
	var body: Color = RideTank.PLAYER_STATS.body_color
	var center: Vector2 = Vector2(TANK_X, _tank_y)
	draw_set_transform(center + SHADOW_OFFSET, AIM_ANGLE)
	draw_rect(Rect2(-Vector2.ONE * TANK_SIDE * 0.4, Vector2.ONE * TANK_SIDE * 0.8), SHADE_COLOR)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	HudArt.draw_tank(self, center, TANK_SIDE, body, body, AIM_ANGLE)
	var tail_color: Color = FAST_TAIL_COLOR if _stats.bullet_speed > Bullet.FAST_MIN_SPEED else TAIL_COLOR
	for shot: Array in _shots:
		var at: Vector2 = shot[0] as Vector2
		draw_circle(at + SHADOW_OFFSET * 0.6, BULLET_SIZE, SHADE_COLOR, true, -1.0, true)
		draw_line(at, at - (shot[1] as Vector2) * TAIL_LENGTH, tail_color, BULLET_SIZE, true)
		draw_circle(at, BULLET_SIZE + 1.5, body, true, -1.0, true)
		draw_circle(at, BULLET_SIZE, Color.WHITE, true, -1.0, true)
	for spark: Array in _sparks:
		var ratio: float = float(spark[1]) / SPARK_SECONDS
		draw_circle(spark[0] as Vector2, 9.0 * (1.2 - ratio), Color(HudArt.PALE_GOLD, ratio), false, 2.0, true)


## 本物の面と同じ絵の床と壁。上の壁の下に、影を落とす。
func _draw_room() -> void:
	var all: Rect2 = Rect2(Vector2.ZERO, VIEW_SIZE)
	var inside: Rect2 = all.grow(-WALL)
	if VisualStyle.use_images:
		draw_texture_rect(WALL_TEXTURE, all, true, Color.WHITE)
		draw_texture_rect_region(FLOOR_TEXTURE, inside, Rect2(Vector2.ZERO, inside.size * 1.3))
	else:
		draw_rect(all, WALL_COLOR)
		draw_rect(inside, FLOOR_COLOR)
	draw_rect(Rect2(inside.position, Vector2(inside.size.x, 9.0)), SHADE_COLOR)
	draw_rect(Rect2(inside.position, Vector2(6.0, inside.size.y)), SHADE_COLOR)
	draw_rect(inside, HudArt.INK, false, 2.0)
	draw_rect(all.grow(-1.0), HudArt.INK, false, 2.0)


func _draw_aim_line() -> void:
	var at: Vector2 = _muzzle()
	var direction: Vector2 = Vector2.from_angle(AIM_ANGLE)
	var room: Rect2 = _room()
	for bounce: int in _stats.max_bounces + 1:
		var to_x: float = ((room.end.x if direction.x > 0.0 else room.position.x) - at.x) / direction.x
		var to_y: float = ((room.end.y if direction.y > 0.0 else room.position.y) - at.y) / direction.y
		var next: Vector2 = at + direction * minf(to_x, to_y)
		draw_dashed_line(at, next, Color(0.75, 0.88, 1.0, 0.9), 2.0, DASH, true, true)
		at = next
		if to_x < to_y:
			direction.x = -direction.x
		else:
			direction.y = -direction.y
