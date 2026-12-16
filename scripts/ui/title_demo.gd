class_name TitleDemo
extends Node2D
## タイトル画面の背景で流すデモ。机の上でおもちゃの戦車が走り回って撃ち合っている様子を見せ、
## 画面を見ただけで「何のゲームか」が伝わるようにする（タイトル画面の案A）。
## 本物の戦車（tank.tscn）は当たり判定や音を持っていて重いので、ここでは絵だけの戦車をマスの上で動かす。
## 戦車はやられない（タイトルの後ろで戦車が減っていくと寂しく、やり直しの仕組みもいらなくなるため）。
## 弾は壁で決まった回数はね返ってから消え、戦車に当たったら小さく光って消える。画面ゆれは入れない。

## 床と壁を借りる面の番号。
@export var stage_number: int = 1
## 走る戦車の色（性能データの body_color を使う）。並べた順に、床の空いているマスへ置く。
@export var tank_stats: Array[TankStats] = []
## 戦車が走る速さ（px/秒）。自機と同じ 3.0 マス/秒。
@export var move_speed: float = 96.0
## 弾の速さ（px/秒）。自機の通常弾と同じ。
@export var bullet_speed: float = 169.6
## 弾が壁ではね返る回数。
@export var bullet_bounces: int = 1
## 次の弾を撃つまでの時間（秒）の最短と最長。撃ちすぎると、手前のボタンより目立ってしまう。
@export var fire_interval_min: float = 1.6
@export var fire_interval_max: float = 3.8
## 曲がり角で、まっすぐ進み続ける割合（0〜1）。大きいほど、ふらふらせずに走る。
@export var keep_straight_chance: float = 0.7

const BODY_TEXTURE: Texture2D = preload("res://assets/tanks/tank_body.png")
const TURRET_TEXTURE: Texture2D = preload("res://assets/tanks/tank_turret.png")
const STAGE_SCENE: PackedScene = preload("res://scenes/stage.tscn")
## 戦車の絵の大きさ（tank.tscn の Body・Turret と同じ）。
const TANK_SCALE: float = 1.3
## 戦車の影のずらし方と色。
const SHADOW_OFFSET: Vector2 = Vector2(3.0, 4.0)
const SHADOW_COLOR: Color = Color(0.0, 0.0, 0.0, 0.3)
## 弾が戦車に当たったとみなす距離（tank.tscn の当たり判定の半径と同じ）。
const HIT_RADIUS: float = 15.0
## 砲身の先（tank.tscn の Muzzle と同じ位置を、絵の大きさに合わせる）。
const MUZZLE_DISTANCE: float = 20.0 * TANK_SCALE
## 弾の絵と大きさ（ゲームの弾 bullet.tscn の Sprite2D と同じ。画像は +x が前向き）。
const BULLET_TEXTURE: Texture2D = preload("res://assets/bullet_missile.png")
const BULLET_SCALE: Vector2 = Vector2(0.13, 0.18)
## 当たったときの光の見た目。
const FLASH_TIME: float = 0.25
const FLASH_RADIUS: float = 12.0
const FLASH_COLOR: Color = Color(1.0, 0.8, 0.35)
## 車体と砲塔が向きを変える速さ（大きいほど早く向く）。
const TURN_RATE: float = 10.0
const TURRET_TURN_RATE: float = 4.0
const DIRECTIONS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]

var _data: StageData = null
var _tanks: Array[DemoTank] = []
## 弾ひとつは [位置, 速度, 残りのはね返り回数]。
var _bullets: Array[Array] = []
## 光ひとつは [位置, 残り時間]。
var _flashes: Array[Array] = []
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _effects: Node2D = Node2D.new()


## デモの戦車1台ぶん。いるマス・向かうマス・絵のノードを持つ。
class DemoTank:
	var node: Node2D
	var body: Node2D
	var turret: Node2D
	var cell: Vector2i
	var target_cell: Vector2i
	var direction: Vector2i = Vector2i.RIGHT
	var fire_timer: float = 0.0


func _ready() -> void:
	_rng.randomize()
	_data = StageLoader.load_stage(StageLoader.stage_path(stage_number))
	if _data == null:
		return
	var stage: Node2D = STAGE_SCENE.instantiate()
	add_child(stage)
	stage.build(_data)
	var free_cells: Array[Vector2i] = _floor_cells()
	for stats: TankStats in tank_stats:
		if free_cells.is_empty():
			break
		var cell: Vector2i = free_cells.pop_at(_rng.randi_range(0, free_cells.size() - 1))
		_tanks.append(_make_tank(cell, stats.body_color))
	# 弾と光は戦車より手前に描く。
	_effects.draw.connect(_draw_effects)
	add_child(_effects)


func _process(delta: float) -> void:
	for tank: DemoTank in _tanks:
		_move_tank(tank, delta)
		_aim_and_fire(tank, delta)
	_move_bullets(delta)
	for flash: Array in _flashes:
		flash[1] -= delta
	_flashes = _flashes.filter(func(flash: Array) -> bool: return flash[1] > 0.0)
	_effects.queue_redraw()


func _make_tank(cell: Vector2i, color: Color) -> DemoTank:
	var tank: DemoTank = DemoTank.new()
	tank.cell = cell
	tank.target_cell = cell
	tank.fire_timer = _rng.randf_range(fire_interval_min, fire_interval_max)
	tank.node = Node2D.new()
	tank.node.position = StageData.cell_to_position(cell)
	add_child(tank.node)
	tank.body = Node2D.new()
	tank.node.add_child(tank.body)
	tank.body.add_child(_make_sprite(BODY_TEXTURE, SHADOW_COLOR, SHADOW_OFFSET))
	tank.body.add_child(_make_sprite(BODY_TEXTURE, color, Vector2.ZERO))
	tank.turret = Node2D.new()
	tank.node.add_child(tank.turret)
	tank.turret.add_child(_make_sprite(TURRET_TEXTURE, color, Vector2.ZERO))
	return tank


func _make_sprite(texture: Texture2D, color: Color, offset: Vector2) -> Sprite2D:
	var sprite: Sprite2D = Sprite2D.new()
	sprite.texture = texture
	sprite.modulate = color
	sprite.scale = Vector2(TANK_SCALE, TANK_SCALE)
	sprite.position = offset
	return sprite


## 戦車は、マスの中心から隣のマスの中心へ進む。着いたら次に進む向きを決める。
func _move_tank(tank: DemoTank, delta: float) -> void:
	var goal: Vector2 = StageData.cell_to_position(tank.target_cell)
	tank.node.position = tank.node.position.move_toward(goal, move_speed * delta)
	if tank.node.position.is_equal_approx(goal):
		tank.cell = tank.target_cell
		tank.direction = _choose_direction(tank)
		tank.target_cell = tank.cell + tank.direction
	var body_angle: float = Vector2(tank.direction).angle()
	tank.body.rotation = lerp_angle(tank.body.rotation, body_angle, minf(1.0, TURN_RATE * delta))


## まっすぐ進めるなら、だいたいはそのまま進む。進めないときや気まぐれで、空いている向きから選ぶ。
## 来た道を戻るのは、ほかに進めないときだけにする（行ったり来たりして見えないように）。
func _choose_direction(tank: DemoTank) -> Vector2i:
	if _can_enter(tank, tank.cell + tank.direction) and _rng.randf() < keep_straight_chance:
		return tank.direction
	var choices: Array[Vector2i] = []
	for direction: Vector2i in DIRECTIONS:
		if direction != -tank.direction and _can_enter(tank, tank.cell + direction):
			choices.append(direction)
	if choices.is_empty():
		return -tank.direction if _can_enter(tank, tank.cell - tank.direction) else Vector2i.ZERO
	return choices[_rng.randi_range(0, choices.size() - 1)]


## 床で、ほかの戦車がいない・向かっていないマスなら入れる（戦車どうしが重ならないように）。
func _can_enter(tank: DemoTank, cell: Vector2i) -> bool:
	if not _data.is_floor(cell):
		return false
	for other: DemoTank in _tanks:
		if other != tank and (other.cell == cell or other.target_cell == cell):
			return false
	return true


## 砲塔をいちばん近いほかの戦車へゆっくり向け、時間が来たら砲塔の向きへ撃つ。
func _aim_and_fire(tank: DemoTank, delta: float) -> void:
	var nearest: DemoTank = null
	for other: DemoTank in _tanks:
		if other != tank and (nearest == null or tank.node.position.distance_to(other.node.position)
				< tank.node.position.distance_to(nearest.node.position)):
			nearest = other
	if nearest != null:
		var aim: float = (nearest.node.position - tank.node.position).angle()
		tank.turret.rotation = lerp_angle(tank.turret.rotation, aim, minf(1.0, TURRET_TURN_RATE * delta))
	tank.fire_timer -= delta
	if tank.fire_timer > 0.0:
		return
	tank.fire_timer = _rng.randf_range(fire_interval_min, fire_interval_max)
	var forward: Vector2 = Vector2.from_angle(tank.turret.rotation)
	var muzzle: Vector2 = tank.node.position + forward * MUZZLE_DISTANCE
	# 砲身の先が壁に埋まっているときは撃たない（壁の中から弾が出て見えないように）。
	if _is_wall_at(muzzle):
		return
	_bullets.append([muzzle, forward * bullet_speed, bullet_bounces])


## 弾を進める。壁に入りそうなら、ぶつかった向きだけ速度を反転させる（横の壁なら左右、上下の壁なら上下）。
func _move_bullets(delta: float) -> void:
	var alive: Array[Array] = []
	for bullet: Array in _bullets:
		var position_now: Vector2 = bullet[0]
		var velocity: Vector2 = bullet[1]
		var next: Vector2 = position_now + velocity * delta
		if _is_wall_at(next):
			if bullet[2] <= 0:
				_flashes.append([position_now, FLASH_TIME])
				continue
			if _is_wall_at(Vector2(next.x, position_now.y)):
				velocity.x = -velocity.x
			if _is_wall_at(Vector2(position_now.x, next.y)):
				velocity.y = -velocity.y
			bullet[1] = velocity
			bullet[2] -= 1
			next = position_now
		bullet[0] = next
		if _hits_tank(next):
			_flashes.append([next, FLASH_TIME])
			continue
		alive.append(bullet)
	_bullets = alive


func _hits_tank(point: Vector2) -> bool:
	for tank: DemoTank in _tanks:
		if tank.node.position.distance_to(point) < HIT_RADIUS:
			return true
	return false


## 弾にとっての壁（木の壁と赤い壁）。穴の上は弾が通るので、壁に入れない。
func _is_wall_at(point: Vector2) -> bool:
	var cell: Vector2i = Vector2i((point / float(Constants.TILE_SIZE)).floor())
	return _data.wall_cells.has(cell) or _data.breakable_cells.has(cell)


func _floor_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y: int in Constants.STAGE_ROWS:
		for x: int in Constants.STAGE_COLS:
			if _data.is_floor(Vector2i(x, y)):
				cells.append(Vector2i(x, y))
	return cells


func _draw_effects() -> void:
	var bullet_size: Vector2 = BULLET_TEXTURE.get_size() * BULLET_SCALE
	for bullet: Array in _bullets:
		# 弾の進む向きへ画像を回して描く（はね返ったら、向きも変わる）。
		_effects.draw_set_transform(bullet[0], (bullet[1] as Vector2).angle())
		_effects.draw_texture_rect(BULLET_TEXTURE, Rect2(-bullet_size * 0.5, bullet_size), false)
	_effects.draw_set_transform(Vector2.ZERO)
	for flash: Array in _flashes:
		var ratio: float = flash[1] / FLASH_TIME
		var color: Color = FLASH_COLOR
		color.a = ratio
		_effects.draw_circle(flash[0], FLASH_RADIUS * (1.5 - ratio * 0.5), color)
