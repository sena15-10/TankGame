class_name Lives
extends RefCounted
## 残機の数え方（仕様書 4-2）: 3 から始まり、5 面クリアするごとに 1 増える（最大 9）。
## 画面の流れ（scripts/game.gd）から切りはなしてあるので、面を遊ばなくても数え方だけを確かめられる。

const START_COUNT: int = 3
const MAX_COUNT: int = 9
## この数の面をクリアするたびに、残機が 1 増える。
const CLEARS_PER_BONUS: int = 5

## いまの残機。
var count: int = START_COUNT
## ゲームを始めてからクリアした面の数。やり直した面は、クリアできたときに 1 回だけ数える。
var _clears: int = 0


## 新しくゲームを始めるときに呼ぶ。
func reset() -> void:
	count = START_COUNT
	_clears = 0


## 自機が撃破されたときに呼ぶ。
func lose_one() -> void:
	count = maxi(count - 1, 0)


## 残機が無くなった（ゲームオーバー）なら true。
func is_empty() -> bool:
	return count <= 0


## 面を 1 つクリアしたときに呼ぶ。残機が増えたら true を返す。
## 最大のときは増えないが、クリアした数は数え続ける（減ったあと、次の 5 面目でまた増えるように）。
func add_clear() -> bool:
	_clears += 1
	if _clears % CLEARS_PER_BONUS != 0 or count >= MAX_COUNT:
		return false
	count += 1
	return true
