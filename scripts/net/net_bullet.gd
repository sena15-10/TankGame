class_name NetBullet
extends Bullet
## Wi-Fi で参加する側の画面に出す、見せるだけの弾。何にも当たらず、消えるのはホストの知らせが来たときだけ。
## 位置を毎回送ってもらわず、自分で飛ぶ。弾はまっすぐ飛んで壁で決まったとおりに跳ね返るので、
## 出た場所・向き・速さが同じなら、同じ道を通るため（位置を送って間をつなぐと、跳ね返る角を
## ななめに切ってしまい、壁にめりこんで見える）。
## ずれは、跳ね返るたびに届くホストの場所で直す:
## ・まだそこまで飛んでいない → その角まで飛んでから曲がる（少しだけ速く飛んで、追いつく）
## ・もう自分で跳ね返っていた → 行き過ぎたぶんだけ遅く飛んで、待つ。道がちがっていたら、ホストの道へ移る

## 追いつく・待つときに、速さを変える割合（0.5 なら 1.5 倍から 0.5 倍まで）。
const CATCH_UP_RATE: float = 0.5
## 自分で跳ね返った場所と向きが、ホストとこれより違えば、道がちがうとみなす（px と、向きの差のラジアン）。
const MATCH_DISTANCE: float = 2.0
const MATCH_ANGLE: float = 0.02

## 届いたが、まだ着いていない角。x・y は場所、z・w は曲がったあとの向き。
var _turns: Array[Vector4] = []
## 曲がった角（そのときの残り回数 → 場所と、曲がったあとの向き）。
var _made_turns: Dictionary[int, Vector4] = {}
## 最後に曲がってから飛んだ長さ（px）。
var _since_turn: float = 0.0
## ホストの弾より、どれだけ後ろにいるか（px）。マイナスなら前にいる。
var _behind: float = 0.0


func _ready() -> void:
	super()
	collision_layer = 0
	collision_mask = Constants.LAYER_WALL


## seconds 秒前に撃たれたことにする（面の用意がおくれて、知らせをあとから見せるとき）。
func start_late(seconds: float) -> void:
	_behind = _speed * seconds


## ホストの弾が at で new_direction へ曲がり、残り bounces 回になった。
func take_bounce(bounces: int, at: Vector2, new_direction: Vector2) -> void:
	var turn: Vector4 = Vector4(at.x, at.y, new_direction.x, new_direction.y)
	if bounces < _bounces_left - _turns.size():
		_turns.append(turn)
		_behind = _length_to_last_turn()
		return
	var mine: Vector4 = _made_turns.get(bounces, Vector4.INF)
	var same: bool = (Vector2(mine.x, mine.y).distance_to(at) <= MATCH_DISTANCE
			and absf(Vector2(mine.z, mine.w).angle_to(new_direction)) <= MATCH_ANGLE)
	if same and bounces != _bounces_left:
		# もう次の角まで曲がっている。次の角の知らせで合わせる。
		return
	if not same:
		_since_turn = 0.0
	_turns.clear()
	_bounces_left = bounces
	direction = new_direction
	_sprite.rotation = direction.angle()
	position = at + direction * _since_turn
	_behind = -_since_turn


func _physics_process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	var length: float = _speed * delta
	var change: float = clampf(_behind, -length * CATCH_UP_RATE, length * CATCH_UP_RATE)
	_behind -= change
	length += change
	for i: int in MAX_COLLISIONS_PER_FRAME:
		if not _turns.is_empty():
			var turn: Vector4 = _turns[0]
			var at: Vector2 = Vector2(turn.x, turn.y)
			var distance: float = position.distance_to(at)
			position = position.move_toward(at, length)
			if distance > length:
				return
			length -= distance
			_turns.pop_front()
			var next_direction: Vector2 = Vector2(turn.z, turn.w)
			# 跳ね返りで向きが変わった分は、いつも壁の面と直角になる。
			_make_turn(next_direction, (next_direction - direction).normalized())
			continue
		var collision: KinematicCollision2D = move_and_collide(direction * length)
		if collision == null:
			_since_turn += length
			return
		if _bounces_left <= 0:
			# ホストの弾はここで消える。その知らせが来るまでの、ほんの少しの間だけ止まって待つ。
			return
		length = collision.get_remainder().length()
		var wall_normal: Vector2 = _snap_to_axis(collision.get_normal())
		_make_turn(direction.bounce(wall_normal), wall_normal)


func _make_turn(new_direction: Vector2, wall_normal: Vector2) -> void:
	_bounces_left -= 1
	_since_turn = 0.0
	_made_turns[_bounces_left] = Vector4(position.x, position.y, new_direction.x, new_direction.y)
	_turn_to(new_direction, position - wall_normal * RADIUS, wall_normal)


func _length_to_last_turn() -> float:
	var length: float = 0.0
	var from: Vector2 = position
	for turn: Vector4 in _turns:
		length += from.distance_to(Vector2(turn.x, turn.y))
		from = Vector2(turn.x, turn.y)
	return length
