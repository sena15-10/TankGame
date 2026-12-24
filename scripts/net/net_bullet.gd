class_name NetBullet
extends Bullet
## Wi-Fi で参加する側の画面に出す、見せるだけの弾。何にも当たらず、消えるのはホストの知らせが来たときだけ。
## 位置を毎回送ってもらわず、自分で飛ぶ。弾はまっすぐ飛んで壁で決まったとおりに跳ね返るので、
## 出た場所・向き・速さが同じなら、同じ道を通るため（位置を送って間をつなぐと、跳ね返る角を
## ななめに切ってしまい、壁にめりこんで見える）。
## ずれは、跳ね返るたびに届くホストの場所で直す:
## ・まだそこまで飛んでいない → その角まで飛んでから曲がる（少しだけ速く飛んで、追いつく）
## ・もう自分で跳ね返っていた → 行き過ぎたぶんだけ遅く飛んで、待つ。道がちがっていたら、ホストの道へ移る
## ・自分で跳ね返った壁が、ホストではその前に壊れていた → 跳ね返る前の角と向きにもどって、追いつく

## 追いつく・待つときに、速さを変える割合（0.5 なら 1.5 倍から 0.5 倍まで）。
const CATCH_UP_RATE: float = 0.5
## 自分で跳ね返った場所と向きが、ホストとこれより違えば、道がちがうとみなす（px と、向きの差のラジアン）。
const MATCH_DISTANCE: float = 2.0
const MATCH_ANGLE: float = 0.02


## 自分で壁に当たって曲がった1回ぶん。ホストの知らせで確かめられるまで、取り消せるように取っておく。
class Guess extends RefCounted:
	var wall_id: int
	var at: Vector2
	var old_direction: Vector2
	## 曲がるまでに、その前の角から飛んだ長さ（px）。
	var flown: float
	## 曲がったあとの残り回数。
	var bounces: int


## 届いたが、まだ着いていない角。x・y は場所、z・w は曲がったあとの向き。
var _turns: Array[Vector4] = []
## 曲がった角（そのときの残り回数 → 場所と、曲がったあとの向き）。
var _made_turns: Dictionary[int, Vector4] = {}
## 最後に曲がってから飛んだ長さ（px）。
var _since_turn: float = 0.0
## ホストの弾より、どれだけ後ろにいるか（px）。マイナスなら前にいる。
var _behind: float = 0.0
## まだホストに確かめられていない、自分で曲がった分（古い順）。
var _guesses: Array[Guess] = []
## 面が止まっていて進めなかった時間（秒）。動き出したときに、まとめて進む。
var _frozen_seconds: float = 0.0
## 早送りの間は、跳ね返りの音と火花を出さない（過ぎた分が、一度に鳴らないように）。
var _is_quiet: bool = false


func _ready() -> void:
	super()
	collision_layer = 0
	collision_mask = Constants.LAYER_WALL


## seconds 秒ぶん、一度に飛ばす（面の用意がおくれて、待たせた出来事をあとから見せるとき）。
func advance(seconds: float) -> void:
	if not can_process():
		# 面が止まっている間は壁に当たれないので、動き出したときに進ませる。
		_frozen_seconds += seconds
		return
	_is_quiet = true
	var step: float = 1.0 / Engine.physics_ticks_per_second
	var left: float = seconds
	while left > 0.0:
		_physics_process(minf(left, step))
		left -= step
	_is_quiet = false


## wall は、ホストではもう壊れている。ここで跳ね返ってしまっていたら、その角へもどって、まっすぐ飛び直す。
## ホストが先にこの壁で跳ね返っていたら、その知らせが先に届いて Guess は消えているので、もどさない。
func undo_bounce(wall: BreakableWall) -> void:
	var wall_id: int = wall.get_instance_id()
	if not _guesses.any(func(guess: Guess) -> bool: return guess.wall_id == wall_id):
		return
	var undone_id: int = 0
	while undone_id != wall_id:
		var guess: Guess = _guesses.pop_back()
		undone_id = guess.wall_id
		# もどったぶんは、ホストの弾より後ろになる。
		_behind += _since_turn
		_since_turn = guess.flown
		position = guess.at
		direction = guess.old_direction
		_made_turns.erase(guess.bounces)
		_bounces_left = guess.bounces + 1
	_sprite.rotation = direction.angle()


## ホストの弾が at で new_direction へ曲がり、残り bounces 回になった。
func take_bounce(bounces: int, at: Vector2, new_direction: Vector2) -> void:
	var turn: Vector4 = Vector4(at.x, at.y, new_direction.x, new_direction.y)
	# ここまでの跳ね返りは、ホストで本当に起きたと分かった。
	_guesses = _guesses.filter(func(guess: Guess) -> bool: return guess.bounces < bounces)
	if bounces < _bounces_left - _turns.size():
		_turns.append(turn)
		# いまホストの弾はこの角にいる。ここまでに止まっていた時間は、下の長さに入っている。
		_frozen_seconds = 0.0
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
	_frozen_seconds = 0.0
	_turns.clear()
	_bounces_left = bounces
	direction = new_direction
	_sprite.rotation = direction.angle()
	position = at + direction * _since_turn
	_behind = -_since_turn


func _physics_process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	if _frozen_seconds > 0.0:
		var seconds: float = _frozen_seconds + maxf(_behind, 0.0) / _speed
		_frozen_seconds = 0.0
		_behind = minf(_behind, 0.0)
		advance(seconds)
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
			# 待ったぶんも数えておく（この壁がホストでは壊れていたら、消えずに先へ飛んでいるため）。
			_behind += collision.get_remainder().length()
			return
		length = collision.get_remainder().length()
		var wall_normal: Vector2 = _snap_to_axis(collision.get_normal())
		_since_turn += collision.get_travel().length()
		_add_guess(collision.get_collider_id())
		_make_turn(direction.bounce(wall_normal), wall_normal)


func _make_turn(new_direction: Vector2, wall_normal: Vector2) -> void:
	_bounces_left -= 1
	_since_turn = 0.0
	_made_turns[_bounces_left] = Vector4(position.x, position.y, new_direction.x, new_direction.y)
	_turn_to(new_direction, position - wall_normal * RADIUS, wall_normal)


## これから、wall_id の壁で自分から曲がることを書きとめる。
func _add_guess(wall_id: int) -> void:
	var guess: Guess = Guess.new()
	guess.wall_id = wall_id
	guess.at = position
	guess.old_direction = direction
	guess.flown = _since_turn
	guess.bounces = _bounces_left - 1
	_guesses.append(guess)


func _turn_to(new_direction: Vector2, hit_position: Vector2, wall_normal: Vector2) -> void:
	if _is_quiet:
		direction = new_direction
		_sprite.rotation = direction.angle()
		return
	super(new_direction, hit_position, wall_normal)


func _length_to_last_turn() -> float:
	var length: float = 0.0
	var from: Vector2 = position
	for turn: Vector4 in _turns:
		length += from.distance_to(Vector2(turn.x, turn.y))
		from = Vector2(turn.x, turn.y)
	return length
