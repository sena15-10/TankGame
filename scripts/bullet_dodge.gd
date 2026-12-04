class_name BulletDodge
extends RefCounted
## 敵が、飛んでくる弾をよけるかどうかを決める（回避率のくじ）。
## 弾がこのままだと当たるとき、その弾について1回だけくじを引き、当たったら
## 弾の進む向きと直角の方向へよける。外れた弾は、もうよけない。
## よけ終わっても、その弾が通り過ぎるまでは、その場で待つ（元の場所へ戻って当たらないように）。
## Enemy が1台につき1つ持ち、毎フレーム update() を呼ぶ。

## 何秒先までに当たる弾を「このままだと当たる」とみなすか。
const LOOKAHEAD_SECONDS: float = 1.5
## 弾の通る線が、戦車と弾の半径の合計にこの余裕（px）を足した幅より近ければ「当たる」とみなす。
const HIT_MARGIN: float = 3.0
## よけ始めたあとは、この余裕（px）ぶん離れるまでよけ続ける（すれすれで止まらないため）。
const SAFE_MARGIN: float = 10.0
## よけている弾の線がこの距離（px）より遠くなったら、もう関係のない弾とみなして待つのをやめる。
const IGNORE_DISTANCE: float = 64.0
## よける先にこれだけ（px）進めるすき間があるときだけ、その向きへよける。
const ROOM_MARGIN: float = 2.0
## 戦車の当たり判定の半径（px）。scenes/tank.tscn の円と同じ。
const TANK_RADIUS: float = 15.0

## もうくじを引いた弾（インスタンスID）。同じ弾で何度も引かないために覚えておく。
var _rolled: Dictionary[int, bool] = {}
## いまよけている弾と、よける向き。よけていないときは null と Vector2.ZERO。
var _bullet: Bullet = null
var _direction: Vector2 = Vector2.ZERO
var _room_query: PhysicsShapeQueryParameters2D = null


## いま、弾をよけているところか（よけ終わって、弾が通り過ぎるのを待っている間もふくむ）。
func is_active() -> bool:
	return _bullet != null


## 1フレームぶん。よける向き（長さ1）を返す。よけないときと、よけ終わって待っているときは Vector2.ZERO。
func update(tank: Tank, dodge_rate: float) -> Vector2:
	if _bullet != null:
		if is_instance_valid(_bullet) and _is_threat(tank, _bullet, SAFE_MARGIN):
			return _direction
		if is_instance_valid(_bullet) and _is_threat(tank, _bullet, IGNORE_DISTANCE):
			# もう当たらない所までよけた。弾が通り過ぎるまで、その場で待つ。
			return Vector2.ZERO
		stop()
	_forget_removed_bullets()
	for node: Node in tank.get_tree().get_nodes_in_group(Bullet.GROUP):
		var bullet: Bullet = node as Bullet
		if bullet == null or _rolled.has(bullet.get_instance_id()):
			continue
		if not _is_threat(tank, bullet, HIT_MARGIN):
			continue
		# 弾1発につき1回だけ。外れたら、この弾はもうよけない。
		_rolled[bullet.get_instance_id()] = true
		if randf() >= dodge_rate:
			continue
		var direction: Vector2 = _choose_direction(tank, bullet)
		if direction.is_zero_approx():
			continue
		_bullet = bullet
		_direction = direction
		return _direction
	return Vector2.ZERO


## よけるのをやめる（壁などにぶつかって、それ以上よけられないとき）。
func stop() -> void:
	_bullet = null
	_direction = Vector2.ZERO


## bullet がこのまままっすぐ進むと、LOOKAHEAD_SECONDS 秒以内に tank に当たるか。
## 途中に壁があれば、そこで跳ね返るか消えるので、今は「当たらない」とみなす
## （跳ね返ったあとで当たる向きになったら、そのときに判定する）。
func _is_threat(tank: Tank, bullet: Bullet, margin: float) -> bool:
	if not is_instance_valid(bullet) or bullet.is_queued_for_deletion() or not bullet.is_inside_tree():
		return false
	var offset: Vector2 = tank.global_position - bullet.global_position
	var along: float = offset.dot(bullet.direction)
	if along <= 0.0 or along > bullet.get_speed() * LOOKAHEAD_SECONDS + TANK_RADIUS:
		return false
	if absf(offset.dot(bullet.direction.orthogonal())) > TANK_RADIUS + Bullet.RADIUS + margin:
		return false
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			bullet.global_position, bullet.global_position + bullet.direction * along,
			Constants.LAYER_WALL)
	return tank.get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## 弾の進む向きと直角の2つの向きのうち、よける向きを選ぶ。弾の線から見て戦車がいる側を先に試し
## （動く距離が短い）、そちらにすき間が無ければ反対側を試す。どちらも無ければ Vector2.ZERO。
func _choose_direction(tank: Tank, bullet: Bullet) -> Vector2:
	var side_axis: Vector2 = bullet.direction.orthogonal()
	var lateral: float = (tank.global_position - bullet.global_position).dot(side_axis)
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
