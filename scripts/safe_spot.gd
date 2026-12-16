class_name SafeSpot
extends RefCounted
## ダークレッドが立つ「安全な場所」を選ぶ（仕様は「敵を作る」ページのダークレッド：自機の射線に乗らない
## 安全な位置を選んで動き、自機の弾が飛ぶ先を予測して、当たらない所から撃ち返す）。
## 自分のまわりの歩いて行けるマスに点数をつけ、いちばん点の高いマスを選ぶ。点のつけ方:
## ・自機の砲台がいま向いている線（壁での跳ね返りもふくむ）のそば → 大きく減点（射線に乗らない）
## ・飛んでいる自機の弾がこれから通る線のそば → 大きく減点（弾の行く先を予測してよけておく）
## ・自機からまっすぐ見えるマス → 少し減点（物かげのほうが、砲台を向けられても撃たれにくい）
## ・そのマスから、壁で跳ね返る線（stats.max_bounces 回まで）で自機に当たる線がある → 加点（撃ち返せる）
## ・遠くのマスほど少し減点（近くで済むなら、むだに走り回らない）
## 例: 自機の砲台が右を向いていて、ダークレッドがその線の上にいると、線から外れた上か下のマスで、
##     しかも壁で跳ね返せば自機に届くマスへ動く。自機が砲台を回して追ってくると、また線から外れる。
## 調べるのは 0.25 秒ごと（呼ぶ側が決める）。マスの数は多くても 200 くらいなので、重くはない。

## 選べなかったしるし。
const NO_CELL: Vector2i = Vector2i(-1, -1)
## 自分のいるマスから、何マス先（上下左右に数える）までを候補にするか。
const SEARCH_STEPS: int = 10
## 自機にこれより近いマスは選ばない（マス）。近すぎると、よける間もなく撃たれるため。
const MIN_TILES: float = 4.0
## 線からマスの中心までがこの距離（px）より近いマスは、線の「そば」とみなす。
## 戦車の半径（約15px）と弾の半径（5px）に、動いてずれる分の余裕を足して 1 マスにした。
const LINE_NEAR_DISTANCE: float = Constants.TILE_SIZE * 1.0
## 点数。射線・弾の通り道のそばは、ほかの点がどうであっても選ばないくらい大きく減らす。
const AIM_LINE_PENALTY: float = 100.0
const BULLET_PENALTY: float = 100.0
const SIGHT_PENALTY: float = 3.0
const RICOCHET_BONUS: float = 10.0
## 1 マス遠いごとに減らす点。
const STEP_COST: float = 0.5
## 自機からの距離が、近づく距離（approach_distance_tiles）から 1 マスずれるごとに減らす点。
const DISTANCE_COST: float = 0.3
## 跳ね返りで撃てるかを調べるのは、点の高い順にこの数のマスだけ（線を 90 本ずつ飛ばすので、全部は調べない）。
const RICOCHET_CHECK_COUNT: int = 5
const RICOCHET_RAY_COUNT: int = 90
## 線を伸ばす長さ（ステージの対角線より長い）。
const RAY_LENGTH: float = 1000.0
## 反射した線を、壁から少し離して続ける距離（px。同じ壁にまた当たらないように）。
const BOUNCE_OFFSET: float = 0.5
## 今の行き先より、この点だけ高いマスが見つかったときだけ、行き先を変える
## （点がほとんど同じマスの間で、行き先が行ったり来たりして、その場でふらつかないように）。
const SWITCH_MARGIN: float = 2.0
const NEIGHBORS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]

## いまの行き先。選べなければ NO_CELL。
var goal: Vector2i = NO_CELL
## いまの行き先の点数（確認用の表示に使う）。
var goal_score: float = -INF


## 行き先を選び直して返す。tank は選ぶ戦車（ダークレッド）、target はねらう自機。
## blocked は通らないマス（ほかの戦車と地雷のまわり）、mines はよける地雷。
## keep_tiles は自機から保つ距離（マス）、bounces は自分の弾が跳ね返る回数。
func update(tank: Tank, target: Tank, nav: NavGrid, tracer: RicochetTracer, blocked: Array[Vector2i],
		mines: Array[Mine], keep_tiles: float, bounces: int) -> Vector2i:
	var space: PhysicsDirectSpaceState2D = tank.get_world_2d().direct_space_state
	var danger_lines: Array[PackedVector2Array] = [get_aim_line(target, tracer, space)]
	var bullet_lines: Array[PackedVector2Array] = get_player_bullet_lines(tracer, space)
	var steps: Dictionary[Vector2i, int] = _reachable_cells(nav, NavGrid.position_to_cell(tank.global_position),
			blocked)
	var scores: Dictionary[Vector2i, float] = {}
	for cell: Vector2i in steps:
		var point: Vector2 = StageData.cell_to_position(cell)
		var tiles: float = point.distance_to(target.global_position) / float(Constants.TILE_SIZE)
		if tiles < MIN_TILES or tiles > keep_tiles or MineAvoid.is_in_zone(mines, point):
			continue
		scores[cell] = _base_score(point, steps[cell], tiles, keep_tiles, target, space, danger_lines,
				bullet_lines)
	if scores.is_empty():
		goal = NO_CELL
		goal_score = -INF
		return goal
	var ranked: Array[Vector2i] = scores.keys()
	ranked.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return scores[a] > scores[b])
	var checked: Array[Vector2i] = ranked.slice(0, RICOCHET_CHECK_COUNT)
	if scores.has(goal) and not checked.has(goal):
		checked.append(goal)
	for cell: Vector2i in checked:
		if has_bank_shot(tank, target, space, StageData.cell_to_position(cell), bounces):
			scores[cell] += RICOCHET_BONUS
	var best: Vector2i = checked[0]
	for cell: Vector2i in checked:
		if scores[cell] > scores[best]:
			best = cell
	if scores.has(goal) and scores[best] < scores[goal] + SWITCH_MARGIN:
		best = goal
	goal = best
	goal_score = scores[best]
	return goal


## 自機の砲台がいま向いている向きへ撃った弾の通り道（折れ線。自機の弾が跳ね返る回数まで）。
static func get_aim_line(target: Tank, tracer: RicochetTracer,
		space: PhysicsDirectSpaceState2D) -> PackedVector2Array:
	var turret: Node2D = target.get_node("Turret") as Node2D
	var muzzle: Node2D = target.get_node("Turret/Muzzle") as Node2D
	var muzzle_distance: float = target.global_position.distance_to(muzzle.global_position)
	return FireLineGuard.get_bullet_path(target, tracer, space, turret.global_rotation, muzzle_distance,
			target.stats.max_bounces)


## 飛んでいる自機の弾（敵の弾は数えない）が、これから通る線（1 回跳ね返るところまで）。
static func get_player_bullet_lines(tracer: RicochetTracer,
		space: PhysicsDirectSpaceState2D) -> Array[PackedVector2Array]:
	var lines: Array[PackedVector2Array] = []
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	for node: Node in tree.get_nodes_in_group(Bullet.GROUP):
		var bullet: Bullet = node as Bullet
		if bullet == null or bullet.from_enemy or bullet.is_queued_for_deletion():
			continue
		var line: PackedVector2Array = [bullet.global_position]
		var origin: Vector2 = bullet.global_position
		var dir: Vector2 = bullet.direction
		for bounce: int in 2:
			var hit: Dictionary = tracer.cast_bullet(space, origin, dir, Constants.LAYER_WALL, [])
			if hit.is_empty():
				line.append(origin + dir * RAY_LENGTH)
				break
			var center: Vector2 = hit["center"] as Vector2
			line.append(center)
			var normal: Vector2 = _axis_normal(hit["normal"] as Vector2)
			if normal.is_zero_approx():
				break
			dir = dir.bounce(normal).normalized()
			origin = center + normal * BOUNCE_OFFSET
		lines.append(line)
	return lines


## point に立ったとき、壁で跳ね返る線（bounces 回まで。まっすぐの線はふくめない）で target に当たる向きがあるか。
## 細い線を RICOCHET_RAY_COUNT 本、まわりじゅうへ飛ばして調べる（だいたいの見こみでよいので、弾の太さは見ない）。
static func has_bank_shot(tank: Tank, target: Tank, space: PhysicsDirectSpaceState2D, point: Vector2,
		bounces: int) -> bool:
	var mask: int = Constants.LAYER_WALL | Constants.LAYER_PLAYER | Constants.LAYER_ENEMY
	for index: int in RICOCHET_RAY_COUNT:
		var dir: Vector2 = Vector2.from_angle(TAU * float(index) / float(RICOCHET_RAY_COUNT))
		var origin: Vector2 = point
		for bounce: int in bounces + 1:
			var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
					origin, origin + dir * RAY_LENGTH, mask, [tank.get_rid()])
			var hit: Dictionary = space.intersect_ray(query)
			if hit.is_empty():
				break
			var collider: Object = hit["collider"] as Object
			if collider == target:
				if bounce > 0:
					return true
				break
			if collider is Tank:
				break
			var normal: Vector2 = _axis_normal(hit["normal"] as Vector2)
			if normal.is_zero_approx():
				break
			dir = dir.bounce(normal).normalized()
			origin = (hit["position"] as Vector2) + normal * BOUNCE_OFFSET
	return false


## 跳ね返りや遠さ以外の点数（射線・弾の通り道・見えるか・遠さ）。
static func _base_score(point: Vector2, step_count: int, tiles: float, keep_tiles: float, target: Tank,
		space: PhysicsDirectSpaceState2D, danger_lines: Array[PackedVector2Array],
		bullet_lines: Array[PackedVector2Array]) -> float:
	var score: float = -float(step_count) * STEP_COST - absf(keep_tiles - tiles) * DISTANCE_COST
	for line: PackedVector2Array in danger_lines:
		if FireLineGuard.distance_to_path(point, line) < LINE_NEAR_DISTANCE:
			score -= AIM_LINE_PENALTY
	for line: PackedVector2Array in bullet_lines:
		if FireLineGuard.distance_to_path(point, line) < LINE_NEAR_DISTANCE:
			score -= BULLET_PENALTY
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			target.global_position, point, Constants.LAYER_WALL)
	if space.intersect_ray(query).is_empty():
		score -= SIGHT_PENALTY
	return score


## start から上下左右に SEARCH_STEPS マスまで歩いて行けるマスと、そこまでのマス数。
## 戦車が通れるマス（NavGrid.is_open）だけを通り、blocked のマスは通らない（start は数える）。
static func _reachable_cells(nav: NavGrid, start: Vector2i, blocked: Array[Vector2i]) -> Dictionary[Vector2i, int]:
	var steps: Dictionary[Vector2i, int] = {start: 0}
	var queue: Array[Vector2i] = [start]
	var head: int = 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		if steps[cell] >= SEARCH_STEPS:
			continue
		for offset: Vector2i in NEIGHBORS:
			var next: Vector2i = cell + offset
			if steps.has(next) or not nav.is_open(next) or blocked.has(next):
				continue
			steps[next] = steps[cell] + 1
			queue.append(next)
	return steps


## 壁の法線を、上下左右のどれかにそろえる（角に当たって斜めの法線になったら ZERO）。
static func _axis_normal(normal: Vector2) -> Vector2:
	if absf(normal.x) > 0.95:
		return Vector2(signf(normal.x), 0.0)
	if absf(normal.y) > 0.95:
		return Vector2(0.0, signf(normal.y))
	return Vector2.ZERO
