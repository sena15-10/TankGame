class_name EnemyMineEvader
extends EnemyMineLayer
## 敵の地雷（自分のも、ほかの敵のも）から先に離れる動き。白（EnemyGhost）と金（EnemyTrickster）の共通部分。
## ・爆風が届きそうな所にいる間は、道をたどるのも巡回もやめて、先に地雷から離れる（離れる向きの選び方は MineAvoid）
## ・道を探すときも、敵の地雷のまわりを、ふつうより広く通らない
## 黒（EnemyAce）は、自機のまわりを回りながらよけるので、ここは使わない。

## 道を探すとき、敵の地雷のまわりで通らないことにする距離（px）。爆風が届きそうな所
## （MINE_AVOID_DISTANCE）のすぐ外を道が通ると、斜めに進むときに中へ入ってしまい、「離れる」と
## 「道へ戻る」をくり返すので、マスの 3/4 ぶんの余裕を足す。
const MINE_PATH_DISTANCE: float = MINE_AVOID_DISTANCE + Constants.TILE_SIZE * 0.75

## 地雷の爆風が届きそうな所から離れる向きを決める。
var _mine_avoid: MineAvoid = MineAvoid.new()


## 敵の地雷の爆風が届きそうな所にいる間は、道をたどるのも巡回も下がるのもやめて、先に地雷から離れる
## （地雷を置いた直後も、ここで爆風の外へ出る）。
func _patrol_step(delta: float) -> void:
	var mines: Array[Mine] = _get_avoid_mines()
	# 赤い壁を壊す地雷を置いたところは、黄と同じ動きで、爆風の外まで下がってから撃つ。
	if (stats.move_speed <= 0.0 or is_instance_valid(_breach_mine)
			or not MineAvoid.is_in_zone(mines, global_position)):
		_mine_avoid.stop()
		super(delta)
		return
	# 前進・後退のくじの時間は、離れている間も進める。
	_update_move_decision(delta)
	var target_position: Vector2 = global_position
	if is_instance_valid(target):
		target_position = target.global_position
	var direction: Vector2 = _mine_avoid.update(self, mines, _patrol_direction, target_position,
			stats.approach_distance_tiles * float(Constants.TILE_SIZE), delta)
	# マスの中心から外れて動くので、あとで巡回に戻るときは、まず中心へ戻らせる。
	_off_grid = true
	if not direction.is_zero_approx():
		_patrol_direction = direction
	# 逃げ場が無いとき（向きが ZERO）は、動くと地雷へ近づくだけなので、その場で待つ。
	move_tank(direction, delta)
	_invalidate_path()


## 道探しでは、敵の地雷のまわりを、ふつうより広く（MINE_PATH_DISTANCE）通らないことにする。
func _get_blocked_cells() -> Array[Vector2i]:
	var blocked: Array[Vector2i] = super()
	var reach: int = ceili(MINE_PATH_DISTANCE / float(Constants.TILE_SIZE))
	for mine: Mine in _get_avoid_mines():
		var mine_cell: Vector2i = NavGrid.position_to_cell(mine.global_position)
		for dx: int in range(-reach, reach + 1):
			for dy: int in range(-reach, reach + 1):
				var cell: Vector2i = mine_cell + Vector2i(dx, dy)
				var distance: float = StageData.cell_to_position(cell).distance_to(mine.global_position)
				if distance <= MINE_PATH_DISTANCE and not blocked.has(cell):
					blocked.append(cell)
	return blocked
