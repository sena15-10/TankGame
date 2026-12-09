class_name BulletPathAvoid
extends RefCounted
## 敵が、敵の弾（自分の弾もふくむ）の通り道へ、自分から入らないための判定。
## 撃つ前の確かめ（FireLineGuard）は撃つ瞬間の味方しか見ないので、撃ったあとで味方が巡回や追いかけで
## 通り道へ入ってくると防げない（横から弾にぶつかることもある）。そこで、動くたびに調べる。
## 「通り道」は、弾がこのまま進むと BulletDodge.LOOKAHEAD_SECONDS 秒以内に通る所（弾のすぐ後ろもふくむ）
## のうち、弾の線から、よけ終わりの幅（BulletDodge と同じ）より近い所。ここで弾の線へ近づく動きは止め、
## 弾が通り過ぎるまで待つ。向きは変えない（弾の向きにそろえてすべらせると、弾は的へ向かって飛ぶので、
## 赤が保つ距離の内側へ流されたり、マスの中心を結ぶ線から外れて向きを選び直せなくなったりしたため）。
## 弾の線から離れる動き（よける動き）と、弾の線と平行な動きは止めない。
## いま別の弾の当たる線の上にいるときは、その弾より先に来る弾の通り道だけをさける（先に来る弾を
## よけて逃げる動きを、あとから来る弾の通り道でじゃましないため。敵の弾をよける色だけ）。
## 自機の弾には使わない（自機の弾をよけるかは、回避率のくじで決める仕様のため）。
## 敵の弾をよけない色（茶・青・黄。enemy_bullet_dodge_rate が 0）は、黄緑から上の色（avoid_ally_fire）が
## 撃った弾の通り道にだけ入らない（黄緑の遅い跳ね返り弾の先へ、撃ったあとで歩いて入ってきて当たるのを防ぐ。
## 灰〜黄の弾には、これまでどおり入るので、敵同士で撃ち合わせる作戦は残る）。
## Enemy が move_tank の中で limit() を呼ぶ。

## 弾に「黄緑から上の色が撃った弾か」を覚えさせるメタデータの名前。弾は撃った戦車を覚えておらず
## （撃った戦車が先にやられることもある）、撃つ戦車が mark_shot で入れる。
const GUARDED_SHOT_META: StringName = &"guarded_shot"

## 弾の線へ「近づく」とみなす、距離の減り方の下限（px）。小数の誤差で、平行な動きを止めないため。
const CLOSER_EPSILON: float = 0.01


## direction（長さ1以下）の動きが、敵の弾の通り道へ入るなら Vector2.ZERO（止まる）、入らなければ
## direction をそのまま返す。
## 敵の弾をよける色はすべての敵の弾を、よけない色は黄緑から上の色が撃った弾だけを数える。
static func limit(tank: Tank, direction: Vector2) -> Vector2:
	if direction.is_zero_approx() or tank.stats.move_speed <= 0.0:
		return direction
	var next: Vector2 = (tank.global_position
			+ direction * tank.stats.move_speed * BulletDodge.STEP_LOOKAHEAD_SECONDS)
	var guarded_only: bool = (tank.stats.enemy_bullet_dodge_rate <= 0.0
			or tank.stats.enemy_bullet_dodge_speed_scale <= 0.0)
	# 先に来る弾の線の上にいるときの例外は、弾をよけて逃げる色だけに使う（よけない色は逃げないので、
	# 自機の弾などの線の上にいても、黄緑から上の色の弾の通り道へは入らない）。
	var urgent: float = INF if guarded_only else _most_urgent_time(tank)
	if _find_entered(tank, next, urgent, guarded_only) != null:
		return Vector2.ZERO
	return direction


## 撃ったばかりの bullet に、撃った戦車の色が黄緑から上（shooter_stats.avoid_ally_fire）かを覚えさせる。
## from_enemy を入れたあとに呼ぶ（自機の弾は、印をつけない）。
static func mark_shot(bullet: Bullet, shooter_stats: TankStats) -> void:
	bullet.set_meta(GUARDED_SHOT_META, bullet.from_enemy and shooter_stats.avoid_ally_fire)


## tank が next へ動くと、通り道へ入る（弾の線へ近づく）敵の弾。なければ null。
## urgent 秒より後に来る弾は数えない。guarded_only なら、黄緑から上の色が撃った弾だけを数える。
static func _find_entered(tank: Tank, next: Vector2, urgent: float, guarded_only: bool) -> Bullet:
	var width: float = BulletDodge.TANK_RADIUS + Bullet.RADIUS + BulletDodge.SAFE_MARGIN
	for node: Node in tank.get_tree().get_nodes_in_group(Bullet.GROUP):
		var bullet: Bullet = node as Bullet
		if bullet == null or not bullet.from_enemy or bullet.is_queued_for_deletion():
			continue
		if guarded_only and not bullet.get_meta(GUARDED_SHOT_META, false):
			continue
		var next_distance: float = _lane_distance(bullet, next)
		if next_distance >= width or _arrival_time(bullet, next) >= urgent:
			continue
		if next_distance > _lane_distance(bullet, tank.global_position) - CLOSER_EPSILON:
			continue
		if _is_open(tank, bullet, next):
			return bullet
	return null


## いま当たる線の上にいる弾（自機の弾もふくむ）のうち、いちばん早く来る弾が来るまでの秒数。
## どの弾の線の上にもいなければ INF。
static func _most_urgent_time(tank: Tank) -> float:
	var hit_width: float = BulletDodge.TANK_RADIUS + Bullet.RADIUS + BulletDodge.HIT_MARGIN
	var urgent: float = INF
	for node: Node in tank.get_tree().get_nodes_in_group(Bullet.GROUP):
		var bullet: Bullet = node as Bullet
		if bullet == null or bullet.is_queued_for_deletion():
			continue
		if _lane_distance(bullet, tank.global_position) < hit_width \
				and _is_open(tank, bullet, tank.global_position):
			urgent = minf(urgent, _arrival_time(bullet, tank.global_position))
	return urgent


## point から bullet の線までの距離（px）。point が通り道の長さの外（弾の後ろ、または
## LOOKAHEAD_SECONDS 秒より先）なら INF。弾の真横（体が重なる近さ）は、弾の後ろでも数える。
static func _lane_distance(bullet: Bullet, point: Vector2) -> float:
	var offset: Vector2 = point - bullet.global_position
	var along: float = offset.dot(bullet.direction)
	var reach: float = bullet.get_speed() * BulletDodge.LOOKAHEAD_SECONDS + BulletDodge.TANK_RADIUS
	if along < -(BulletDodge.TANK_RADIUS + Bullet.RADIUS) or along > reach:
		return INF
	return absf(offset.dot(bullet.direction.orthogonal()))


## bullet が point の横まで来るまでの秒数（もう横を過ぎていれば 0）。
static func _arrival_time(bullet: Bullet, point: Vector2) -> float:
	return maxf((point - bullet.global_position).dot(bullet.direction), 0.0) / bullet.get_speed()


## bullet が point の横まで、壁に当たらずに来るか（壁があれば、そこで跳ね返るか消える）。
static func _is_open(tank: Tank, bullet: Bullet, point: Vector2) -> bool:
	var along: float = (point - bullet.global_position).dot(bullet.direction)
	if along <= 0.0:
		return true
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			bullet.global_position, bullet.global_position + bullet.direction * along,
			Constants.LAYER_WALL)
	return tank.get_world_2d().direct_space_state.intersect_ray(query).is_empty()
