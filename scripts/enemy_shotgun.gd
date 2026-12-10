class_name EnemyShotgun
extends Enemy
## 橙の敵（ショットガン）。砲台の向き（正面）と、その左右へ stats.fan_angle_deg 度ずつ開いた向きへ、
## 合わせて stats.fan_shots 発を同時に撃つ（数値は data/enemy_orange_stats.tres）。
## ・狙い方は Enemy と同じ。真ん中の弾が自機に当たる線で判定し、左右の弾はおまけ
## ・同時に出せる弾は stats.max_bullets 発（橙は 6 発 = 2回ぶん）まで。前の弾が飛んでいる間でも
##   2回目を撃てるが、1回ぶん（fan_shots 発）の空きができるまでは、その次を撃たない
## ・動き方は茶と同じ（自機へ近づき、stats.approach_distance_tiles マスで止まる。後退のくじは無い）
## ・味方に当たりそうなときは撃たない。同時に出る弾のどれかの通り道のそばに味方がいる線は、
##   「当たる線」として選ばない（調べ方は白と同じ FireLineGuard。動きは止めないので、
##   線が空く所まで動いてから撃つ）


## 1回ぶん（fan_shots 発）の空きがないと撃てない（1発や2発だけの半端な扇形にしないため）。
func can_fire() -> bool:
	return super() and _live_bullets + stats.fan_shots <= stats.max_bullets


## 撃てるなら、扇形に fan_shots 発を同時に出す。真ん中の弾を出せたら true。
## 真ん中の砲身の先が壁の中にあるときは、Tank と同じく1発も撃たない。
## 左右の弾は、砲身の先に壁か味方があるものだけを出さない（残りは撃つ）。
func try_fire() -> bool:
	if not can_fire():
		return false
	var center_angle: float = _turret.global_rotation
	var bullets: Array[Bullet] = []
	var fired: bool = _fire_fan_bullet(true, bullets)
	if fired:
		for offset: float in _get_side_offsets():
			# 砲身の先の調べ方（_find_muzzle_obstacle）と弾を出す場所（_muzzle）は、砲台の向きで
			# 決まるので、弾ごとに砲台をその向きへ向けてから出す（終わったら元へ戻す）。
			_turret.global_rotation = center_angle + offset
			_fire_fan_bullet(false, bullets)
		_turret.global_rotation = center_angle
		_ignore_each_other(bullets)
		Sfx.play(self, _get_fire_sound())
		_fire_cooldown = stats.fire_interval
	return fired


## 自機に当たる線でも、同時に出る弾のどれかの通り道のそばに味方がいるなら「当たらない」ことにする
## （当たる線さがしも、撃つ直前の確かめも、ここを通る。左右の弾は狙いには使わないが、
## 味方に当たるかどうかは3発とも調べる）。
## 細い線で大まかに探す段階（use_bullet_size が false）では調べない（数が多いため）。
func _trace_ricochet_path(
		space: PhysicsDirectSpaceState2D,
		angle_rad: float,
		muzzle_distance: float,
		max_bounces: int,
		use_bullet_size: bool) -> float:
	var distance: float = super(space, angle_rad, muzzle_distance, max_bounces, use_bullet_size)
	if distance < 0.0 or not use_bullet_size:
		return distance
	var offsets: Array[float] = [0.0]
	offsets.append_array(_get_side_offsets())
	for offset: float in offsets:
		var path: PackedVector2Array = FireLineGuard.get_bullet_path(
				self, _tracer, space, angle_rad + offset, muzzle_distance, stats.max_bounces)
		if FireLineGuard.is_ally_near_path(self, target, path, stats.bullet_speed):
			return -1.0
	return distance


## 左右に出す弾の、真ん中の弾からの角度（ラジアン）。3発なら、+15度と -15度の2つ。
func _get_side_offsets() -> Array[float]:
	var offsets: Array[float] = []
	# 左右に出す弾の数（片側ぶん）。3発なら、左右に1発ずつ。
	var side_count: int = floori(float(stats.fan_shots - 1) * 0.5)
	for step: int in range(1, side_count + 1):
		var offset: float = deg_to_rad(stats.fan_angle_deg) * float(step)
		offsets.append(offset)
		offsets.append(-offset)
	return offsets


## いまの砲台の向きへ、弾を1発出す。出せたら（砲身が重なった相手に命中させたときも）true。
## 出した弾は bullets に足す。
func _fire_fan_bullet(is_center: bool, bullets: Array[Bullet]) -> bool:
	var shoot_dir: Vector2 = Vector2.from_angle(_turret.global_rotation)
	var obstacle: Object = _find_muzzle_obstacle()
	if obstacle is Tank:
		# 砲身が相手に重なるほど近いときは、Tank と同じく、弾を出さずにその場で命中させる。
		# ただし左右の砲身が味方に重なっているだけのときは、何もしない（味方を巻きこまない）。
		if not is_center and obstacle != target:
			return false
		(obstacle as Tank).take_hit()
		Vfx.spawn_muzzle_puff(get_parent(), _muzzle.global_position, shoot_dir)
		return true
	if obstacle != null:
		return false
	var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
	bullet.setup(_muzzle.global_position, shoot_dir, stats.max_bounces, stats.bullet_speed)
	# 橙は敵なので、ほかの敵がよけられるように、敵の弾として撃つ（Tank の try_fire と同じ）。
	bullet.from_enemy = true
	BulletPathAvoid.mark_shot(bullet, stats)
	bullet.tree_exited.connect(_on_bullet_removed)
	get_parent().add_child(bullet)
	Vfx.spawn_muzzle_puff(get_parent(), _muzzle.global_position, shoot_dir)
	_live_bullets += 1
	bullets.append(bullet)
	return true


## 同時に撃った弾どうしは、たがいに当たらないようにする。撃った直後は弾どうしが重なっていて、
## そのままだと「弾どうしがぶつかると両方消える」の決まりで、撃った瞬間に消えてしまうため
## （砲身の先では、となりの弾との間が弾の直径より狭い）。弾は外へ開いていくので、あとで出会うことはない。
func _ignore_each_other(bullets: Array[Bullet]) -> void:
	for index: int in bullets.size():
		for other_index: int in range(index + 1, bullets.size()):
			bullets[index].add_collision_exception_with(bullets[other_index])
			bullets[other_index].add_collision_exception_with(bullets[index])
