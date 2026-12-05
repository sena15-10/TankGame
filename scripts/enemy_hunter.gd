class_name EnemyHunter
extends Enemy
## 紫の敵（ハンター）。自機より速く動き、道探しで壁を回りこんで自機を追いかける
## （追いかけ方・撃ち方・弾のよけ方は Enemy と同じで、数値は data/enemy_purple_stats.tres）。
## 2台以上いるときは、ほかの紫が通る道をよけて別の道から回りこみ、挟み撃ちにする。

## ほかの紫の道から、このマス数以内のマスをよける。道のマスだけをよけると、広い場所では
## すぐとなりを並んで進むだけになり、挟み撃ちにならないため。
const PINCER_AVOID_TILES: int = 2
## 自機のまわりと、自分のまわりのこのマス数は、ほかの紫の道の近くでも通ってよい
## （最後はみんな自機のそばに集まる。出発するときは、ほかの紫のそばから離れられるようにする）。
const PINCER_FREE_TILES: int = 3
## 別の道が、いちばん近い道のこの倍率より長いときは、回りこまずに近い道を行く
## （遠回りしすぎて、いつまでも着かないのを防ぐ）。
const PINCER_MAX_RATIO: float = 2.5


## 道を探す。先に、ほかの紫がこれから通るマスを「通れない」ことにして探し、
## 見つかれば（遠回りすぎなければ）その道を使う。無ければ、ふつうの近い道にする。
func _find_path(my_cell: Vector2i, destination: Vector2i) -> Array[Vector2i]:
	var shortest: Array[Vector2i] = super(my_cell, destination)
	var others: Array[Vector2i] = _get_other_hunter_cells(my_cell, destination)
	if shortest.is_empty() or others.is_empty():
		return shortest
	var blocked: Array[Vector2i] = _blocked_cells.duplicate()
	blocked.append_array(others)
	var detour: Array[Vector2i] = nav.find_path(my_cell, destination, blocked, _can_breach_walls())
	if detour.is_empty() or float(detour.size()) > float(shortest.size()) * PINCER_MAX_RATIO:
		return shortest
	return detour


## ほかの紫がこれから通るマスと、そのまわり。道をゆずり合って決まらなくならないように、
## 自分より先に作られた紫（インスタンスIDが小さい）の道だけをよける。
## 自分のまわりと、自機のまわりのマスは入れない。
func _get_other_hunter_cells(my_cell: Vector2i, destination: Vector2i) -> Array[Vector2i]:
	var marked: Dictionary[Vector2i, bool] = {}
	for node: Node in get_tree().get_nodes_in_group(Tank.GROUP):
		var hunter: EnemyHunter = node as EnemyHunter
		if hunter == null or hunter == self or hunter.is_queued_for_deletion() \
				or hunter.get_instance_id() > get_instance_id():
			continue
		for route_cell: Vector2i in hunter.get_route():
			for dx: int in range(-PINCER_AVOID_TILES, PINCER_AVOID_TILES + 1):
				for dy: int in range(-PINCER_AVOID_TILES, PINCER_AVOID_TILES + 1):
					var cell: Vector2i = route_cell + Vector2i(dx, dy)
					if _cell_distance(cell, destination) > PINCER_FREE_TILES 							and _cell_distance(cell, my_cell) > PINCER_FREE_TILES:
						marked[cell] = true
	var cells: Array[Vector2i] = []
	cells.assign(marked.keys())
	return cells


## 2つのマスの間の距離（マス数。縦と横の大きいほう）。
func _cell_distance(a: Vector2i, b: Vector2i) -> int:
	var offset: Vector2i = (a - b).abs()
	return maxi(offset.x, offset.y)
