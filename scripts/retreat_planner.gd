class_name RetreatPlanner
extends RefCounted
## 敵が自機から「下がる」ときの行き先を決める（茶が使う）。
## 味方がいれば味方のところへ、いなければ自機から離れるマスへ下がる。

## 味方がいないとき、まわり何マスの中から下がる先を探すか。
const AWAY_SEARCH_TILES: int = 6
## 下がる先の候補のうち、道があるかを確かめる数の上限（自機から遠い順）。
const AWAY_MAX_TRIES: int = 6
## 下がる先は、いまより少なくともこのマス数だけ自機から遠いマスにする。
const AWAY_MIN_GAIN_TILES: float = 1.0


## 下がる先の味方。自機から見て、自分より min_gain（px）以上遠くにいる味方のうち、自分にいちばん近い戦車。
## いなければ null。（自機からの距離が自分と変わらない味方のところへ行っても、下がることにならないため。）
static func find_ally(tank: Tank, target: Tank, min_gain: float) -> Tank:
	var my_distance: float = tank.global_position.distance_to(target.global_position) + min_gain
	var best: Tank = null
	var best_distance: float = INF
	for node: Node in tank.get_tree().get_nodes_in_group(Tank.GROUP):
		var ally: Tank = node as Tank
		if ally == null or ally == tank or ally == target or ally.is_queued_for_deletion():
			continue
		if ally.global_position.distance_to(target.global_position) <= my_distance:
			continue
		var distance: float = ally.global_position.distance_to(tank.global_position)
		if distance < best_distance:
			best_distance = distance
			best = ally
	return best


## 味方がいないときの下がる先。まわりの通れるマスのうち、自機からいちばん遠くて、道があるマス。
## 見つからなければ、いまいるマスを返す（その場にとどまる）。
static func find_away_cell(tank: Tank, target: Tank, nav: NavGrid,
		blocked: Array[Vector2i]) -> Vector2i:
	var tile: float = float(Constants.TILE_SIZE)
	var my_cell: Vector2i = NavGrid.position_to_cell(tank.global_position)
	var min_distance: float = tank.global_position.distance_to(target.global_position) \
			+ AWAY_MIN_GAIN_TILES * tile
	# x に「自機からの距離」の負の値を入れて、sort() で遠い順に並ぶようにする。
	var candidates: Array[Vector3] = []
	for dx: int in range(-AWAY_SEARCH_TILES, AWAY_SEARCH_TILES + 1):
		for dy: int in range(-AWAY_SEARCH_TILES, AWAY_SEARCH_TILES + 1):
			var cell: Vector2i = my_cell + Vector2i(dx, dy)
			if not nav.is_open(cell) or blocked.has(cell):
				continue
			var distance: float = StageData.cell_to_position(cell).distance_to(target.global_position)
			if distance >= min_distance:
				candidates.append(Vector3(-distance, float(cell.x), float(cell.y)))
	candidates.sort()
	for index: int in mini(candidates.size(), AWAY_MAX_TRIES):
		var cell: Vector2i = Vector2i(int(candidates[index].y), int(candidates[index].z))
		if not nav.find_path(my_cell, cell, blocked, false).is_empty():
			return cell
	return my_cell
