class_name CoopEnemies
extends RefCounted
## 協力プレイで、人数に合わせて敵を足す（仕様書 8-0・8-1）。
## ・足す台数は「人数 − 1」（2人なら +1台、4人なら +3台）
## ・ステージファイルの敵が 6台以上の面では、+1台まで。敵は全部で MAX_ENEMIES 台まで
## ・足す色は、その面でいちばん弱い色（STRENGTH_ORDER で前にある色）
## ・灰＋茶しかいない面（30面）は、人数にかかわらず灰＋茶を 1台だけ足す
## ・足す敵は、同じ色の敵からいちばん近い、空いている床のマスに置く（仕様書に置き場所の決まりがないため）
## 例: 6面（茶2・青2）を2人で遊ぶと、茶の1台目のとなりの空いたマスに茶が1台増えて、5台になる。
##
## 足す敵は、ステージファイルの敵と同じように StageData に入れる。開始マスがほかの敵と重ならないので、
## ミスのあとのやり直しで、倒した敵を外す仕組み（仕様書 4-2）も、そのまま足した敵に効く。

## 弱い色から強い色の順（初登場の面が早い色ほど弱い）。仕様書には「灰がいちばん弱く、黒がいちばん強い」
## としか書いていないので、面の流れ（教える → 試す → ひねる）に合わせて、初登場の順にした。
const STRENGTH_ORDER: Array[String] = [
	"gray", "brown", "blue", "yellow", "lime", "purple", "red", "black", "white", "orange", "cyan", "graybrown",
	"pink", "gold", "darkred",
]
## この台数以上の敵がいる面では、人数が多くても +1台までにする。
const MANY_ENEMIES: int = 6
## 足したあとの敵の上限（仕様書 8-0・8-1）。
const MAX_ENEMIES: int = 12
## この色しかいない面は、人数にかかわらず 1台だけ足す（30面。灰＋茶は強いので、足しすぎない）。
const ONLY_ONE_EXTRA_TYPE: String = "graybrown"
## 足す敵の置き場所を探すときに見る、となりのマスの向き。
const NEIGHBORS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
## 置けるマスが見つからなかったしるし。
const NO_CELL: Vector2i = Vector2i(-1, -1)


## data に、player_count 人ぶんの敵を足す。足した台数を返す。1人のときや、敵がいない面では何もしない。
## player_count は、その面に置ける自機の数（player_starts の数）までに減らしてから数える（World と同じ）。
static func add(data: StageData, player_count: int) -> int:
	var players: int = clampi(player_count, 1, maxi(data.player_starts.size(), 1))
	var extra: int = count_extra(data.enemy_types, players)
	if extra <= 0:
		return 0
	var type: String = weakest_type(data.enemy_types)
	var anchors: Array[Vector2i] = []
	for index: int in data.enemy_types.size():
		if data.enemy_types[index] == type:
			anchors.append(data.enemy_cells[index])
	var added: int = 0
	for number: int in extra:
		var cell: Vector2i = _free_cell_near_any(data, anchors, number)
		if cell == NO_CELL:
			break
		data.enemy_types.append(type)
		data.enemy_cells.append(cell)
		added += 1
	return added


## 同じ色の敵（anchors）のそばの空いたマス。number 台目は anchors の number 番目から見る（同じ色が何台もいれば、
## 1台目・2台目…のそばへ順に置き、1か所にかたまらないように）。その敵のまわりが閉じた囲いで、もう空いていなければ、
## 次の敵のそばを見る（例: 17面の黄緑は囲いの中にいるので、空いている囲いのほうに置く）。どこも無ければ NO_CELL。
static func _free_cell_near_any(data: StageData, anchors: Array[Vector2i], number: int) -> Vector2i:
	for offset: int in anchors.size():
		var anchor: Vector2i = anchors[(number + offset) % anchors.size()]
		var cell: Vector2i = _nearest_free_cell(data, anchor)
		if cell != anchor:
			return cell
	return NO_CELL


## 足す台数。enemy_types はステージファイルの敵の種類、players は遊ぶ人数。
static func count_extra(enemy_types: Array[String], players: int) -> int:
	var count: int = enemy_types.size()
	if players <= 1 or count == 0:
		return 0
	var extra: int = players - 1
	if enemy_types.count(ONLY_ONE_EXTRA_TYPE) == count or count >= MANY_ENEMIES:
		extra = 1
	return clampi(extra, 0, MAX_ENEMIES - count)


## enemy_types の中で、いちばん弱い色。STRENGTH_ORDER に無い名前しかなければ、先頭の敵の色。
static func weakest_type(enemy_types: Array[String]) -> String:
	for type: String in STRENGTH_ORDER:
		if enemy_types.has(type):
			return type
	return enemy_types[0]


## from から、床の上だけを通って近い順に見ていき、最初に見つかった空いているマス（敵も自機の開始位置も
## ないマス）を返す。見つからなければ from を返す。
static func _nearest_free_cell(data: StageData, from: Vector2i) -> Vector2i:
	var seen: Dictionary[Vector2i, bool] = {from: true}
	var queue: Array[Vector2i] = [from]
	var head: int = 0
	while head < queue.size():
		var cell: Vector2i = queue[head]
		head += 1
		for step: Vector2i in NEIGHBORS:
			var next: Vector2i = cell + step
			if seen.has(next) or not _is_inside(next) or not data.is_floor(next):
				continue
			seen[next] = true
			if not data.enemy_cells.has(next) and not data.player_starts.has(next) and next != data.player_cell:
				return next
			queue.append(next)
	return from


static func _is_inside(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < Constants.STAGE_COLS and cell.y < Constants.STAGE_ROWS
