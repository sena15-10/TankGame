class_name FireLineChoice
extends RefCounted
## 当たる線さがし（EnemyAim が 0.25 秒ごとに使う）。細い線で当たる角度を集め、短い順に弾の太さで確かめる。
## 跳ね返る弾を使い味方を撃たない色（is_guarded。黄緑・水色・紫・赤・白・灰＋茶）は、線ごとに味方への
## 危なさ（Rank）を調べ、「味方のそばを通らない線」→「よけられる味方だけがそばにいる線」の順に選ぶ。
## どちらもなければ、動かない色は線をねらったまま待ち（EnemyAim.try_fire が止める）、動く色は
## 「線なし」として動き続ける（動けば別の線が見つかるため）。ほかの色は、最初に合格した線を選ぶ。

## 味方への危なさ（小さいほど安全）。CLEAN: そばに味方なし。DODGEABLE: よけられる味方だけ。
## BLOCKED: よけきれない味方がいる（撃つ直前の確かめでも止まる）。INCOMING: 敵の弾をよけない味方（茶・
## 青・黄）が歩いて入ってきそう（撃つ直前の確かめは先を読まないので、ねらったまま待つこともしない）。
enum Rank { CLEAN, DODGEABLE, BLOCKED, INCOMING }

## 味方のそばを通る線が見つかったあと、危なさを調べる線の本数の上限（重さをおさえるため）。
const MAX_RATED_LINES: int = 6
## 最初に合格した線のあと、弾の太さで確かめ直す回数の上限（味方が多い面で重くならないように）。
const RATED_EXTRA_TRACE_LIMIT: int = 30
## となりの細い線を「同じ線の仲間」とみなす道のりの差（px）。別の壁で跳ね返る線は道のりが大きく変わるため。
const FAMILY_LENGTH_GAP: float = Constants.TILE_SIZE * 0.5
## よけない味方が通り道へ入ってくるかを見こむ秒数（巡回はマスごとに曲がるので、長いと外れて線が減りすぎる）。
const INCOMING_PREDICT_SECONDS: float = 1.5

var has_line: bool = false
var angle: float = 0.0
var rank: Rank = Rank.CLEAN
## 確認用。直前の線さがしで、弾の太さで確かめた回数と、危なさを調べた回数。
var last_trace_count: int = 0
var last_rated_count: int = 0
## 細い線ごとの道のり（当たらなければ負）と、「だめだった線の仲間」の印（1 なら調べない）。
var _thin: PackedFloat32Array = PackedFloat32Array()
var _skip: PackedByteArray = PackedByteArray()


## 線を選び分ける色か。反射しない色（黒・橙）には別の線がないので、これまでどおりにする。
static func is_guarded(stats: TankStats) -> bool:
	return stats.avoid_ally_fire and stats.max_bounces > 0


## よけきれない味方がいる線しかないとき、ねらったまま待つ色か（動かない黄緑・水色。空いた瞬間に撃てる）。
static func holds_blocked(stats: TankStats) -> bool:
	return stats.move_speed <= 0.0


## 跳ね返りの線を選び、has_line・angle・rank に入れる。trace は撃つ敵の _trace_ricochet_path
## （白・灰＋茶・橙の書きかえも使われる）。had_line・previous_angle は前回の線。
func find_ricochet(shooter: Tank, tracer: RicochetTracer, space: PhysicsDirectSpaceState2D,
		trace: Callable, muzzle_distance: float, had_line: bool, previous_angle: float) -> void:
	var bounces: int = shooter.stats.max_bounces
	var guarded: bool = is_guarded(shooter.stats)
	var candidates: Array[Vector3] = _thin_pass(space, trace, muzzle_distance, bounces)
	has_line = false
	last_trace_count = 0
	last_rated_count = 0
	var verified: int = 0
	var first_pass_at: int = -1
	var has_fallback: bool = false
	var fallback_angle: float = 0.0
	var fallback_rank: Rank = Rank.INCOMING
	for candidate: Vector3 in candidates:
		if (verified >= EnemyAim.RICOCHET_MAX_VERIFY or last_rated_count >= MAX_RATED_LINES
				or (first_pass_at >= 0 and last_trace_count - first_pass_at >= RATED_EXTRA_TRACE_LIMIT)):
			break
		var ray: int = int(candidate.z)
		if _skip[ray] != 0:
			continue  # だめだった線の仲間は同じ答えになるので、調べず、確かめる数にも数えない
		verified += 1
		for offset_deg: float in EnemyAim.RICOCHET_VERIFY_OFFSETS_DEG:
			var a: float = candidate.y + deg_to_rad(offset_deg)
			last_trace_count += 1
			if float(trace.call(space, a, muzzle_distance, bounces, true)) < 0.0:
				continue
			if not guarded:
				_set_line(a, Rank.CLEAN)
				return
			if first_pass_at < 0:
				first_pass_at = last_trace_count
			var r: Rank = rate(shooter, tracer, space, a, muzzle_distance)
			last_rated_count += 1
			if r == Rank.CLEAN:
				_set_line(a, r)
				return
			_mark_family(ray)
			if not has_fallback or r < fallback_rank:
				has_fallback = true
				fallback_angle = a
				fallback_rank = r
			# 前回の線が空いていれば使い続ける（毎回向け直すと、砲台が向ききらずに撃てないため）。
			if last_rated_count == 1 and had_line and _is_still_clean(
					shooter, tracer, space, trace, muzzle_distance, previous_angle):
				_set_line(previous_angle, Rank.CLEAN)
				return
			break  # ほかのずらし方は同じ線なので調べない
	if has_fallback and (fallback_rank == Rank.DODGEABLE
			or (fallback_rank == Rank.BLOCKED and holds_blocked(shooter.stats))):
		_set_line(fallback_angle, fallback_rank)


## まっすぐの線を使うか（find_ricochet のあとに呼ぶ）。まっすぐの線は短く、狙いのゆるしも広いので、
## 跳ね返りの線と同じくらい安全なら、こちらを使う（仕様の「正面から撃てる場面では、まっすぐ撃つ」）。
func accept_direct(shooter: Tank, tracer: RicochetTracer, space: PhysicsDirectSpaceState2D,
		direct_angle: float, muzzle_distance: float) -> bool:
	var r: Rank = rate(shooter, tracer, space, direct_angle, muzzle_distance)
	last_rated_count += 1
	match r:
		Rank.CLEAN:
			return true
		Rank.DODGEABLE:
			# よけられる味方のそばを通るより、だれのそばも通らない跳ね返りの線を使う。
			return not (has_line and rank == Rank.CLEAN)
		Rank.BLOCKED:
			# 動かない色は、ましな跳ね返りの線がなければ、まっすぐの線をねらったまま待つ。
			return holds_blocked(shooter.stats) and not (has_line and rank < Rank.BLOCKED)
	return false


## angle_rad へ撃った弾の、味方への危なさ。通り道は try_fire と同じく、自機の後ろも、跳ね返って消える所まで
## （外れた弾も跳ね返るので、まっすぐの線でも stats.max_bounces 回まで数える）。
static func rate(shooter: Tank, tracer: RicochetTracer, space: PhysicsDirectSpaceState2D,
		angle_rad: float, muzzle_distance: float) -> Rank:
	var allies: Array[Tank] = _allies(shooter)
	if allies.is_empty():
		return Rank.CLEAN  # 味方がいなければ通り道を作らない（最後の1台を軽くする）
	var path: PackedVector2Array = FireLineGuard.get_bullet_path(
			shooter, tracer, space, angle_rad, muzzle_distance, shooter.stats.max_bounces)
	# 近さも先読みも砲口から先で調べる（中心から測ると、となりのマスを歩く味方が、どの線にも「入ってきそう」に
	# なるため）。白・灰＋茶は自分でもっと厳しく調べるので、選ぶ線は変わらない。
	var flying: PackedVector2Array = FireLineGuard.flying_path(path, muzzle_distance)
	var speed: float = shooter.stats.bullet_speed
	var limit: float = FireLineGuard.TANK_HALF_SIZE + Bullet.RADIUS + FireLineGuard.MARGIN
	var any_near: bool = false
	for ally: Tank in allies:
		if not FireLineGuard.stays_out_of_enemy_bullets(ally) and FireLineGuard.will_meet_bullet_within(
				ally, flying, speed, limit, INCOMING_PREDICT_SECONDS):
			return Rank.INCOMING
		if FireLineGuard.distance_to_path(ally.global_position, flying) < limit:
			any_near = true
	if not any_near:
		return Rank.CLEAN
	# よけきれるかは、撃つ直前と同じ調べ方でたずねる（ここで選んだ線が、撃つ直前に止められないように）。
	if FireLineGuard.is_helpless_ally_near_path(shooter, path, muzzle_distance, speed):
		return Rank.BLOCKED
	return Rank.DODGEABLE


## shooter の味方（同じ当たり判定のレイヤーの戦車。自機と、テストの的は入らない）。
static func _allies(shooter: Tank) -> Array[Tank]:
	var allies: Array[Tank] = []
	for node: Node in shooter.get_tree().get_nodes_in_group(Tank.GROUP):
		var ally: Tank = node as Tank
		if (ally != null and ally != shooter and not ally.is_queued_for_deletion()
				and (ally.collision_layer & shooter.collision_layer) != 0):
			allies.append(ally)
	return allies


## 前回の線が、だめだった線の仲間ではなく、いまも自機に当たり、味方のそばも通らないか。
func _is_still_clean(shooter: Tank, tracer: RicochetTracer, space: PhysicsDirectSpaceState2D,
		trace: Callable, muzzle_distance: float, previous_angle: float) -> bool:
	var ray: int = posmod(roundi(rad_to_deg(previous_angle) / EnemyAim.RICOCHET_ANGLE_STEP_DEG),
			EnemyAim.RICOCHET_RAY_COUNT)
	if _skip[ray] != 0:
		return false
	last_trace_count += 1
	if float(trace.call(space, previous_angle, muzzle_distance, shooter.stats.max_bounces, true)) < 0.0:
		return false
	last_rated_count += 1
	return rate(shooter, tracer, space, previous_angle, muzzle_distance) == Rank.CLEAN


## 細い線で 360 度をなぞり、当たる線を (道のり, 角度, 線の番号) で短い順に返す（並びはこれまでと同じ）。
func _thin_pass(space: PhysicsDirectSpaceState2D, trace: Callable, muzzle_distance: float,
		bounces: int) -> Array[Vector3]:
	_thin.resize(EnemyAim.RICOCHET_RAY_COUNT)
	_skip.resize(EnemyAim.RICOCHET_RAY_COUNT)
	_skip.fill(0)
	var candidates: Array[Vector3] = []
	for i: int in EnemyAim.RICOCHET_RAY_COUNT:
		var a: float = deg_to_rad(float(i) * EnemyAim.RICOCHET_ANGLE_STEP_DEG)
		var distance: float = float(trace.call(space, a, muzzle_distance, bounces, false))
		_thin[i] = distance
		if distance >= 0.0:
			candidates.append(Vector3(distance, a, float(i)))
	candidates.sort()
	return candidates


## ray と角度がとなりどうしで、道のりがほぼ同じ細い線をたどり、だめだった線の仲間として印をつける
## （近い角度の候補を1本ずつ確かめると、別の壁で跳ね返る線を調べる前に上限に届いてしまうため）。
func _mark_family(ray: int) -> void:
	_skip[ray] = 1
	for step: int in [1, -1]:
		var current: int = ray
		for _i: int in EnemyAim.RICOCHET_RAY_COUNT - 1:
			var next: int = posmod(current + step, EnemyAim.RICOCHET_RAY_COUNT)
			if (_thin[next] < 0.0 or _skip[next] != 0
					or absf(_thin[next] - _thin[current]) > FAMILY_LENGTH_GAP):
				break
			_skip[next] = 1
			current = next


func _set_line(a: float, r: Rank) -> void:
	has_line = true
	angle = a
	rank = r
