class_name Tank
extends CharacterBody2D
## 自機と敵に共通する戦車の土台。車体（Body）と砲台（Turret）は別々に回る。
## 戦車そのもの（このノード）は回さないので、当たり判定の形は向きで変わらない。
## 弾が1発当たると撃破される。

## 撃破されたときに出す。
signal destroyed(tank: Tank)
## 砲口の煙と発射音を出したときに出す。Wi-Fi で相手の画面でも同じ煙と音を出すため（NetBattleHost が聞く）。
## 弾が出た知らせと分けるのは、砲身が相手に重なって弾を出さずに命中させたときも、煙と音は出るから。
## 煙と音で2つに分けるのは、橙が、煙は3つ・音は1つ出すから。
signal muzzle_puffed(at: Vector2, direction: Vector2)
signal fire_sounded

## 車体が進む方向へ向き直る速さ（度/秒）。
const BODY_TURN_SPEED_DEG: float = 720.0
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
const EXPLOSION_SCENE: PackedScene = preload("res://scenes/explosion.tscn")
const MINE_SCENE: PackedScene = preload("res://scenes/mine.tscn")
const GROUP: StringName = &"tanks"
## Wi-Fi で見せる戦車が、これだけ動かなければ、走行音を止める（秒）。様子は約0.03秒ごとに届くが、1通おくれる
## たびに止めると、走っている間ずっと音が途切れて聞こえるため。
const VIEW_STILL_SECONDS: float = 0.15

@export var stats: TankStats

var _live_bullets: int = 0
var _live_mines: int = 0
var _fire_cooldown: float = 0.0
var _is_destroyed: bool = false
var _move_sfx: AudioStreamPlayer = null
var _last_track_pos: Vector2 = Vector2.ZERO
var _track_pos_initialized: bool = false
var _view_still_seconds: float = 0.0

@onready var _body: Node2D = $Body
@onready var _body_sprite: Sprite2D = $Body/BodySprite
@onready var _turret: Node2D = $Turret
@onready var _turret_sprite: Sprite2D = $Turret/TurretSprite
@onready var _muzzle: Marker2D = $Turret/Muzzle


func _ready() -> void:
	add_to_group(GROUP)
	if stats == null:
		push_error("%s: stats（TankStats）が設定されていません" % name)
		set_physics_process(false)
		return
	# 画像は白っぽく描いてあり、stats の色を modulate で掛けて色を付ける。
	# stats に専用の画像があればそれを使い、空ならシーンに設定済みの共通の画像を使う。
	if stats.body_texture != null:
		_body_sprite.texture = stats.body_texture
	if stats.turret_texture != null:
		_turret_sprite.texture = stats.turret_texture
	_body_sprite.modulate = stats.body_color
	_turret_sprite.modulate = stats.body_color
	# 影と明るい縁取り（仕様書 11-4）。画像を決めたあとに置き、同じ画像の写しを使う。
	TankDecoration.attach(self, _body, _body_sprite, _turret, _turret_sprite)
	if stats.move_speed > 0.0:
		_move_sfx = Sfx.create_loop_player(self, Sfx.TANK_MOVE, stats.move_sound_volume_db)


## 走行音を止める。
func stop_move_sound() -> void:
	if _move_sfx != null and _move_sfx.playing:
		_move_sfx.stop()


## direction（長さ1以下）の向きへ stats.move_speed で動かす。壁では止まる・すべる。
func move_tank(direction: Vector2, delta: float) -> void:
	if not _track_pos_initialized:
		_last_track_pos = position
		_track_pos_initialized = true
	velocity = direction * stats.move_speed
	if not direction.is_zero_approx() and stats.move_speed > 0.0:
		_body.rotation = rotate_toward(
				_body.rotation, direction.angle(), deg_to_rad(BODY_TURN_SPEED_DEG) * delta)
		if _move_sfx != null and not _move_sfx.playing:
			_move_sfx.play()
	else:
		stop_move_sound()
	move_and_slide()
	_emit_track_marks()
	# 自分から弾にぶつかった場合も撃破される（止まっているときは弾の側で判定する）。
	for i: int in get_slide_collision_count():
		var bullet: Bullet = get_slide_collision(i).get_collider() as Bullet
		if bullet != null and not bullet.is_queued_for_deletion() and not bullet.passes(self):
			if bullet.pierces_tank(self):
				bullet.add_collision_exception_with(self)
			else:
				bullet.queue_free()
			take_hit()
			return


## 砲台を target_position（グローバル座標）の方向へすぐに向ける。
func aim_turret_at(target_position: Vector2) -> void:
	var to_target: Vector2 = target_position - global_position
	if to_target.is_zero_approx():
		return
	_turret.global_rotation = to_target.angle()


## 砲台を target_position（グローバル座標）の方向へ、stats.turret_turn_speed_deg の
## 速さで回す。残りの角度差（ラジアン、0以上）を返す。
func turn_turret_toward(target_position: Vector2, delta: float) -> float:
	var to_target: Vector2 = target_position - global_position
	if to_target.is_zero_approx():
		return 0.0
	return turn_turret_to_angle(to_target.angle(), delta)


## 砲台を desired_angle（ラジアン、グローバル角度）へ、stats.turret_turn_speed_deg の
## 速さで回す。残りの角度差（ラジアン、0以上）を返す。
func turn_turret_to_angle(desired_angle: float, delta: float) -> float:
	return turn_turret_to_angle_at(desired_angle, stats.turret_turn_speed_deg, delta)


## 砲台を desired_angle へ、speed_deg（度/秒）の速さで回す。残りの角度差（ラジアン）を返す。
## 見張り（TurretWatch）のように、狙うときと違う速さで回すときに使う。
func turn_turret_to_angle_at(desired_angle: float, speed_deg: float, delta: float) -> float:
	_turret.global_rotation = rotate_toward(
			_turret.global_rotation, desired_angle, deg_to_rad(speed_deg) * delta)
	return absf(angle_difference(_turret.global_rotation, desired_angle))


## 見た目の様子（x・y・車体の向き・砲台の向き）。Wi-Fi で、相手の画面に同じ戦車を見せるために送る（NetPlay）。
func get_view_state() -> Vector4:
	return Vector4(position.x, position.y, _body.rotation, _turret.global_rotation)


## 届いた様子のとおりに見せる。物理では動かさない（動かすのはホストだけ）。走行音とキャタピラ跡は付ける。
func show_view_state(state: Vector4) -> void:
	var next_position: Vector2 = Vector2(state.x, state.y)
	if not _track_pos_initialized:
		_last_track_pos = position
		_track_pos_initialized = true
	if next_position.is_equal_approx(position):
		_view_still_seconds += get_physics_process_delta_time()
		if _view_still_seconds >= VIEW_STILL_SECONDS:
			stop_move_sound()
	else:
		_view_still_seconds = 0.0
		if _move_sfx != null and not _move_sfx.playing:
			_move_sfx.play()
	position = next_position
	_body.rotation = state.z
	_turret.global_rotation = state.w
	_emit_track_marks()


## 姿と音の様子（x: 濃さ。1 で見え、0 で見えない。y: 使わない）。白だけが中身を変える（EnemyGhost）。
func get_view_look() -> Vector2:
	return Vector2(modulate.a, 0.0)


## 届いた姿と音の様子のとおりに見せる。
func show_view_look(look: Vector2) -> void:
	modulate.a = look.x


## 弾が当たったときに呼ぶ。爆発を出して消える。
func take_hit() -> void:
	if _is_destroyed:
		return
	_is_destroyed = true
	stop_move_sound()
	Sfx.play(self, Sfx.DESTROY, 3.0)
	var parent_node: Node = get_parent()
	var decals: FloorDecals = FloorDecals.get_or_create(parent_node)
	if decals != null:
		decals.add_kill_mark(position)
	var explosion: Explosion = EXPLOSION_SCENE.instantiate() as Explosion
	explosion.position = position
	parent_node.add_child(explosion)
	destroyed.emit(self)
	queue_free()


## 地雷の爆風にかかったときに呼ぶ。「強化あり」の自機（PowerUpPlayer）だけ、やられないことがある。
func take_blast(_mine: Mine) -> void:
	take_hit()


## 近づいたときに、地雷 mine を反応させるか。「強化あり」の自機（PowerUpPlayer）だけ、反応させないことがある。
func triggers_mine(_mine: Mine) -> bool:
	return true


## origin から direction（長さ1）へ length だけ飛ぶ弾（速さ speed）を、よけきれるか。
## 味方の敵が、撃つ前にたずねる（FireLineGuard.is_helpless_ally_near_path）。
## 土台の Tank はよけないので false（敵は Enemy で、自分のよけ方にあわせて答えなおす）。
func can_dodge_bullet_line(_origin: Vector2, _direction: Vector2, _length: float, _speed: float) -> bool:
	return false


## 射撃の間隔を数える。毎フレーム（_physics_process から）呼ぶ。
func update_fire_cooldown(delta: float) -> void:
	_fire_cooldown = maxf(_fire_cooldown - delta, 0.0)


## いま撃てるか（撃破されていないか・間隔・同時弾数）。
func can_fire() -> bool:
	if _is_destroyed or _live_bullets >= stats.max_bullets:
		return false
	# 小数の誤差で1フレーム余分に待たないよう、ほぼ0なら撃てることにする。
	return is_zero_approx(_fire_cooldown)


## 撃てるなら砲身の先端から弾を1発出す。撃てたら true。
func try_fire() -> bool:
	if not can_fire():
		return false
	var shoot_dir: Vector2 = Vector2.from_angle(_turret.global_rotation)
	var obstacle: Object = _find_muzzle_obstacle()
	if obstacle is Tank:
		# 砲身が相手に重なるほど近いときは、弾を出さずにその場で命中させる
		# （相手の体の中に弾が出て、当たり判定がおかしくなるのを防ぐ）。
		(obstacle as Tank).take_hit()
		_puff_muzzle(shoot_dir)
		_play_fire_sound()
		_fire_cooldown = stats.fire_interval
		return true
	if obstacle != null:
		# 砲身の先が壁の中にあるときは撃てない（弾が壁の中に出てしまうため）。
		return false
	var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
	bullet.setup(_muzzle.global_position, shoot_dir, stats.max_bounces, stats.bullet_speed)
	# 敵の撃った弾かを覚えさせる（敵は、敵の弾を自機の弾とは別の率でよけるため）。
	bullet.from_enemy = (collision_layer & Constants.LAYER_ENEMY) != 0
	mark_own_bullet(bullet)
	# 黄緑から上の色の弾かも覚えさせる（茶・青・黄は、その弾の通り道にだけ入らないため）。
	BulletPathAvoid.mark_shot(bullet, stats)
	bullet.tree_exited.connect(_on_bullet_removed)
	get_parent().add_child(bullet)
	_puff_muzzle(shoot_dir)
	_play_fire_sound()
	_live_bullets += 1
	_fire_cooldown = stats.fire_interval
	return true


## bullet に、この戦車が撃ったことを覚えさせる（ツリーに入れる前に呼ぶ）。自機の弾には、その人の色の目印が付く。
func mark_own_bullet(bullet: Bullet) -> void:
	bullet.shooter_id = get_instance_id()
	bullet.aura_color = get_bullet_aura_color()


## 撃つ弾の半径。「強化あり」の自機（PowerUpPlayer）だけが変える。
func _bullet_radius() -> float:
	return Bullet.RADIUS


## この戦車の弾に付ける目印の色（BulletAura）。敵の弾には付けないので、透明を返す。自機（Player）は自分の色を返す。
func get_bullet_aura_color() -> Color:
	return Color.TRANSPARENT


## 砲口に煙を出す。
func _puff_muzzle(shoot_dir: Vector2) -> void:
	Vfx.spawn_muzzle_puff(get_parent(), _muzzle.global_position, shoot_dir)
	muzzle_puffed.emit(_muzzle.global_position, shoot_dir)


func _play_fire_sound() -> void:
	Sfx.play(self, _get_fire_sound())
	fire_sounded.emit()


## 通常弾より速い弾（高速弾）を撃つ戦車は、音で聞き分けられるように高速弾用の発射音にする。
func _get_fire_sound() -> AudioStream:
	return Sfx.FIRE_FAST if stats.bullet_speed > Bullet.FAST_MIN_SPEED else Sfx.FIRE


## 弾を出すじゃまになる壁か、ほかの戦車を返す。何もなければ null。
## 戦車の中心から砲身の先までの線の上と、弾を置く場所（砲身の先の円）の両方を調べる。
func _find_muzzle_obstacle() -> Object:
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var mask: int = Constants.LAYER_WALL | Constants.LAYER_PLAYER | Constants.LAYER_ENEMY
	var muzzle_position: Vector2 = _muzzle.global_position
	# 設定で「当たらない」にした味方は、じゃまになるものに数えない（弾がそのまま通りぬけるため）。
	var exclude: Array[RID] = Bullet.passed_tanks(self)
	exclude.append(get_rid())

	var ray_query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			global_position, muzzle_position, mask, exclude)
	var ray_hit: Dictionary = space.intersect_ray(ray_query)
	if not ray_hit.is_empty():
		return ray_hit["collider"] as Object

	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = _bullet_radius()
	var shape_query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	shape_query.shape = circle
	shape_query.transform = Transform2D(0.0, muzzle_position)
	shape_query.collision_mask = mask
	shape_query.exclude = exclude
	var overlaps: Array[Dictionary] = space.intersect_shape(shape_query, 1)
	if overlaps.is_empty():
		return null
	return overlaps[0]["collider"] as Object


## あと何個、地雷を置けるか。
func get_mines_available() -> int:
	return maxi(stats.max_mines - _live_mines, 0)


## 置けるなら、いまいる場所に地雷を1個置く。置けたら true。
func try_place_mine() -> bool:
	if _is_destroyed or get_mines_available() <= 0:
		return false
	var mine: Mine = MINE_SCENE.instantiate() as Mine
	mine.position = position
	mine.setup(self)
	_prepare_mine(mine)
	count_mine(mine)
	get_parent().add_child(mine)
	Sfx.play(self, Sfx.MINE_PLACE)
	return true


## 置く地雷に、この戦車だけの決まりを付ける（ツリーに入れる前に呼ぶ）。「強化あり」の自機（PowerUpPlayer）が使う。
func _prepare_mine(_mine: Mine) -> void:
	pass


## mine を、この戦車が置いた数に入れる（消えたら自動で減る）。Wi-Fi で届いた地雷を数えるのにも使う。
func count_mine(mine: Mine) -> void:
	mine.tree_exited.connect(_on_mine_removed)
	_live_mines += 1


func _on_mine_removed() -> void:
	_live_mines = maxi(_live_mines - 1, 0)


func _on_bullet_removed() -> void:
	_live_bullets = maxi(_live_bullets - 1, 0)


## 一定距離進むごとに床へキャタピラ跡を残す（透明な戦車でも同じく残る）。
func _emit_track_marks() -> void:
	var dist: float = position.distance_to(_last_track_pos)
	if dist < FloorDecals.TRACK_STEP_DISTANCE:
		return
	var decals: FloorDecals = FloorDecals.get_or_create(get_parent())
	while dist >= FloorDecals.TRACK_STEP_DISTANCE:
		_last_track_pos = _last_track_pos.move_toward(position, FloorDecals.TRACK_STEP_DISTANCE)
		if decals != null:
			decals.add_track_step(_last_track_pos, _body.rotation, stats.dark_tracks)
		dist = position.distance_to(_last_track_pos)
