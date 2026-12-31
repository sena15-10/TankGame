class_name StageSetLives
extends Lives
## ステージ集の残機の数え方（仕様書 8-2「ステージ集」）: ステージ集で決めた数から始まり、
## 面ごとに決めた数だけ、その面をクリアしたときに増える（最大は本編と同じ 9）。
## 例: 最初 3、2面目のクリアで +2 → 残機 2 で 2面目をクリアすると 4 になる。残機 8 なら 9 で止まる（1 だけ増える）。

var _stage_set: StageSet = null


func _init(stage_set: StageSet) -> void:
	_stage_set = stage_set
	reset()


func reset(_course: RunRecord.Course = RunRecord.Course.MAIN) -> void:
	count = _stage_set.start_lives if _stage_set != null else START_COUNT


## stage_number は、クリアした面の番号（1 から）。増えた残機の数を返す。
func add_clear(stage_number: int = 0) -> int:
	var index: int = stage_number - 1
	if _stage_set == null or index < 0 or index >= _stage_set.bonuses.size():
		return 0
	var gained: int = clampi(_stage_set.bonuses[index], 0, MAX_COUNT - count)
	count += gained
	return gained
