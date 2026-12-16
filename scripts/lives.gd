class_name Lives
extends RefCounted
## 残機の数え方（仕様書 4-2）: 3 から始まり、5 面クリアするごとに 1 増える（最大 9）。
## エクストラステージは敵が強いので、5 から始まり、5 面クリアするごとに 3 増える（最大は同じ 9）。
## 例: エクストラを残機 5 のまま EX-5 までクリア → 8 になる。残機 7 なら、最大の 9 で止まる（2 だけ増える）。
## 画面の流れ（scripts/game.gd）から切りはなしてあるので、面を遊ばなくても数え方だけを確かめられる。

const START_COUNT: int = 3
const EXTRA_START_COUNT: int = 5
const MAX_COUNT: int = 9
## この数の面をクリアするたびに、残機が増える。
const CLEARS_PER_BONUS: int = 5
## 1 回に増える数。
const BONUS_COUNT: int = 1
const EXTRA_BONUS_COUNT: int = 3

## いまの残機。
var count: int = START_COUNT
## ゲームを始めてからクリアした面の数。やり直した面は、クリアできたときに 1 回だけ数える。
var _clears: int = 0
## このゲームで、1 回に増える数。
var _bonus_count: int = BONUS_COUNT


## 新しくゲームを始めるときに呼ぶ。最初の数と増える数は、コース（本編かエクストラか）で決まる。
func reset(course: RunRecord.Course = RunRecord.Course.MAIN) -> void:
	var is_extra: bool = course == RunRecord.Course.EXTRA
	count = EXTRA_START_COUNT if is_extra else START_COUNT
	_bonus_count = EXTRA_BONUS_COUNT if is_extra else BONUS_COUNT
	_clears = 0


## 自機が撃破されたときに呼ぶ。
func lose_one() -> void:
	count = maxi(count - 1, 0)


## 残機が無くなった（ゲームオーバー）なら true。
func is_empty() -> bool:
	return count <= 0


## 面を 1 つクリアしたときに呼ぶ。増えた残機の数を返す（増えなければ 0）。
## 最大のときは増えないが、クリアした数は数え続ける（減ったあと、次の 5 面目でまた増えるように）。
func add_clear() -> int:
	_clears += 1
	if _clears % CLEARS_PER_BONUS != 0:
		return 0
	var gained: int = mini(_bonus_count, MAX_COUNT - count)
	count += gained
	return gained
