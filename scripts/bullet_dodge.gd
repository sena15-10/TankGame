class_name BulletDodge
extends RefCounted
## 敵が、飛んでくる弾をよけるかどうかを決める（回避率のくじ）。
## 弾がこのままだと当たるとき、その弾について1回だけくじを引き、当たったら
## 弾の進む向きと直角の方向へよける。外れた弾は、もうよけない。
## くじの率は、自機の弾と敵の弾（自分の弾もふくむ。Bullet.from_enemy）で分ける。
## よけ終わっても、その弾が通り過ぎるまでは覚えておき、弾の通り道へ入る動きだけを止める
## （limit_move。すぐ元の場所へ戻って当たらないように。それ以外の向きへは動き続けてよい）。
## 撃つ前の味方の敵に「この線を飛んでくる弾を、よけきれるか」も答える（can_escape）。
## Enemy が1台につき1つ持ち、毎フレーム update() を呼ぶ。

## 何秒先までに当たる弾を「このままだと当たる」とみなすか。
const LOOKAHEAD_SECONDS: float = 1.5
## 弾の通る線が、戦車と弾の半径の合計にこの余裕（px）を足した幅より近ければ「当たる」とみなす。
const HIT_MARGIN: float = 3.0
## よけ始めたあとは、この余裕（px）ぶん離れるまでよけ続ける（すれすれで止まらないため）。
const SAFE_MARGIN: float = 10.0
## よけている弾の線がこの距離（px）より遠くなったら、もう関係のない弾とみなして忘れる。
const IGNORE_DISTANCE: float = 160.0
## 弾の通り道へ入る動きかどうかを、何秒先の場所で調べるか（ぎりぎりで止まらないように少し先を見る）。
const STEP_LOOKAHEAD_SECONDS: float = 0.1
## よける先にこれだけ（px）進めるすき間があるときだけ、その向きへよける。
const ROOM_MARGIN: float = 2.0
## 戦車の当たり判定の半径（px）。scenes/tank.tscn の円と同じ。
const TANK_RADIUS: float = 15.0
## よけきれるかを見積もるときの、よけ始めるまでの遅れ（秒）。弾が出た・跳ね返ったのに気づくのは
## 次のフレームなので、1〜2フレームぶん（60 フレーム/秒）を見込む。
const REACTION_SECONDS: float = 0.05

## もうくじを引いた弾（インスタンスID → くじに当たったか）。同じ弾で何度も引かないために覚えておく。
## 当たった弾は、壁で跳ね返って戻ってきたときも、くじを引き直さずによける。
var _rolled: Dictionary[int, bool] = {}
## いまよけている弾と、よける向き。よけていないときは null と Vector2.ZERO。
var _bullet: Bullet = null
var _direction: Vector2 = Vector2.ZERO
## 壁などにぶつかって、よけるのをあきらめたか。あきらめても、弾が通り過ぎるまでは覚えておく。
var _gave_up: bool = false
var _room_query: PhysicsShapeQueryParameters2D = null
## 弾と自分の間に地雷があれば、その弾は地雷に当たって止まるので「当たる弾」とみなさないか
## （地雷をよけない色。ピンクは、地雷を撃つ弾には回避のくじを引かない）。ふつうは false（壁だけを見る）。
var stops_at_mines: bool = false


## よけ終わった弾が通り過ぎるまでの間、弾の通り道へ入らないように direction（長さ1以下）を直して返す。
## 入らない動きはそのまま返す。入る動きは、自機の弾なら、弾の進む向きと平行な分だけを残す（通り道の横を
## すべる）。敵の弾なら止まる（BulletPathAvoid と同じく、すべらせると、マスの中心を結ぶ線から外れて、
## 赤などが向きを選び直せなくなるため）。
func limit_move(tank: Tank, direction: Vector2) -> Vector2:
	if _bullet == null or not is_instance_valid(_bullet) or direction.is_zero_approx():
		return direction
	var next: Vector2 = (tank.global_position
			+ direction * tank.stats.move_speed * STEP_LOOKAHEAD_SECONDS)
	# いま通り道の中にいる（よけている最中）なら、外へ出る動きをじゃましない。
	if _is_threat(tank, _bullet, SAFE_MARGIN) or not _is_threat_at(tank, next, _bullet, SAFE_MARGIN):
		return direction
	if _bullet.from_enemy:
		return Vector2.ZERO
	return _bullet.direction * direction.dot(_bullet.direction)


## 1フレームぶん。よける向き（長さ1）を返す。よけないときと、よけ終わったあとは Vector2.ZERO。
## くじの率は、自機の弾なら player_bullet_rate、敵の弾なら enemy_bullet_rate。
func update(tank: Tank, player_bullet_rate: float, enemy_bullet_rate: float) -> Vector2:
	if _bullet != null:
		if not _gave_up and is_instance_valid(_bullet) and _is_threat(tank, _bullet, SAFE_MARGIN):
			return _direction
		if is_instance_valid(_bullet) and _is_threat(tank, _bullet, IGNORE_DISTANCE):
			# もう当たらない所までよけた。弾が通り過ぎるまで覚えておく（limit_move で使う）。
			return Vector2.ZERO
		stop()
	_forget_removed_bullets()
	for node: Node in tank.get_tree().get_nodes_in_group(Bullet.GROUP):
		var bullet: Bullet = node as Bullet
		if bullet == null:
			continue
		var id: int = bullet.get_instance_id()
		# くじは弾1発につき1回だけ。外れたら、この弾はもうよけない。
		if _rolled.has(id) and not _rolled[id]:
			continue
		if not _is_threat(tank, bullet, HIT_MARGIN):
			continue
		if not _rolled.has(id):
			_rolled[id] = randf() < (enemy_bullet_rate if bullet.from_enemy else player_bullet_rate)
		if not _rolled[id]:
			continue
		var direction: Vector2 = _choose_direction(tank, bullet)
		if direction.is_zero_approx():
			continue
		_bullet = bullet
		_direction = direction
		return _direction
	return Vector2.ZERO


## よけるのをあきらめる（壁などにぶつかって、それ以上よけられないとき）。
## 弾のことは覚えたままにして、通り過ぎるまで、通り道へ入り直す動きは止める。
func give_up() -> void:
	_gave_up = true


## よけている弾を忘れる（弾が通り過ぎた・消えた・関係のない向きへ行った）。
func stop() -> void:
	_bullet = null
	_direction = Vector2.ZERO
	_gave_up = false


## いまよけている弾が、敵の弾か（よける速さを、自機の弾と敵の弾で変えるため）。
func is_dodging_enemy_bullet() -> bool:
	return _bullet != null and is_instance_valid(_bullet) and _bullet.from_enemy


## origin から direction（長さ1）へ length だけ飛ぶ弾（速さ bullet_speed）を、tank が dodge_speed（px/秒）で
## 横へ動いてよけきれるか。当たらない線なら true。撃つ前の味方の敵がたずねる（FireLineGuard）。
## 弾がこの線を飛び始めた瞬間（撃った・跳ね返った瞬間）によけ始めるとして数える。よける向きと、
## その先のすき間の調べ方は、ふだんのよけ方（_choose_side）と同じ。
func can_escape(tank: Tank, origin: Vector2, direction: Vector2, length: float,
		bullet_speed: float, dodge_speed: float) -> bool:
	var offset: Vector2 = tank.global_position - origin
	var along: float = offset.dot(direction)
	var lateral: float = offset.dot(direction.orthogonal())
	var threat_distance: float = TANK_RADIUS + Bullet.RADIUS + HIT_MARGIN
	if along <= 0.0 or along > length + TANK_RADIUS or absf(lateral) >= threat_distance:
		return true
	if dodge_speed <= 0.0 or bullet_speed <= 0.0:
		return false
	var side: Vector2 = _choose_side(tank, direction, lateral)
	if side.is_zero_approx():
		return false
	# 弾の線から threat_distance まで離れるのに動く距離と、弾が当たる近さまで来るまでの時間をくらべる。
	var move: float = threat_distance - lateral * side.dot(direction.orthogonal())
	var time_left: float = (along - TANK_RADIUS - Bullet.RADIUS) / bullet_speed - REACTION_SECONDS
	return move / dodge_speed <= time_left


## bullet がこのまままっすぐ進むと、LOOKAHEAD_SECONDS 秒以内に tank に当たるか。
## 途中に壁があれば、そこで跳ね返るか消えるので、今は「当たらない」とみなす
## （跳ね返ったあとで当たる向きになったら、そのときに判定する）。
func _is_threat(tank: Tank, bullet: Bullet, margin: float) -> bool:
	return _is_threat_at(tank, tank.global_position, bullet, margin)


## _is_threat と同じことを、tank が point にいるとして調べる。
func _is_threat_at(tank: Tank, point: Vector2, bullet: Bullet, margin: float) -> bool:
	if not is_instance_valid(bullet) or bullet.is_queued_for_deletion() or not bullet.is_inside_tree():
		return false
	var offset: Vector2 = point - bullet.global_position
	var along: float = offset.dot(bullet.direction)
	if along <= 0.0 or along > bullet.get_speed() * LOOKAHEAD_SECONDS + TANK_RADIUS:
		return false
	if absf(offset.dot(bullet.direction.orthogonal())) > TANK_RADIUS + Bullet.RADIUS + margin:
		return false
	var mask: int = Constants.LAYER_WALL | (Constants.LAYER_MINE if stops_at_mines else 0)
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			bullet.global_position, bullet.global_position + bullet.direction * along, mask)
	return tank.get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## 弾の進む向きと直角の2つの向きのうち、よける向きを選ぶ（_choose_side）。
func _choose_direction(tank: Tank, bullet: Bullet) -> Vector2:
	var offset: Vector2 = tank.global_position - bullet.global_position
	return _choose_side(tank, bullet.direction, offset.dot(bullet.direction.orthogonal()))


## direction の向きに飛ぶ弾の線から、横に lateral（px。符号は direction.orthogonal() の向き）だけ
## 離れている tank の、よける向きを選ぶ。弾の線から見て戦車がいる側を先に試し（動く距離が短い）、
## そちらにすき間が無ければ反対側を試す。どちらも無ければ Vector2.ZERO。
func _choose_side(tank: Tank, direction: Vector2, lateral: float) -> Vector2:
	var side_axis: Vector2 = direction.orthogonal()
	var first_sign: float = signf(lateral)
	if is_zero_approx(first_sign):
		first_sign = 1.0 if randf() < 0.5 else -1.0
	var clear_distance: float = TANK_RADIUS + Bullet.RADIUS + SAFE_MARGIN
	for side_sign: float in [first_sign, -first_sign]:
		# 弾の線から clear_distance だけ離れるまでに、動かなければいけない距離。
		var needed: float = clear_distance - lateral * side_sign + ROOM_MARGIN
		if _has_room(tank, side_axis * side_sign * needed):
			return side_axis * side_sign
	return Vector2.ZERO


## tank が motion ぶん動けるか（壁・穴・ほかの戦車にぶつからないか）。
## 弾は数えない（tank.test_move は、よけようとしている弾そのものにも反応してしまうため）。
func _has_room(tank: Tank, motion: Vector2) -> bool:
	if _room_query == null:
		var circle: CircleShape2D = CircleShape2D.new()
		circle.radius = TANK_RADIUS
		_room_query = PhysicsShapeQueryParameters2D.new()
		_room_query.shape = circle
		_room_query.collision_mask = (Constants.LAYER_WALL | Constants.LAYER_HOLE
				| Constants.LAYER_PLAYER | Constants.LAYER_ENEMY)
	_room_query.exclude = [tank.get_rid()]
	_room_query.transform = Transform2D(0.0, tank.global_position)
	_room_query.motion = motion
	var fractions: PackedFloat32Array = tank.get_world_2d().direct_space_state.cast_motion(_room_query)
	return fractions.size() >= 2 and fractions[0] >= 1.0


## 消えた弾の記録を捨てる（弾は次々に作られるので、覚えたままだと増え続けるため）。
func _forget_removed_bullets() -> void:
	for id: int in _rolled.keys():
		if not is_instance_id_valid(id):
			_rolled.erase(id)
