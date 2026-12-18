class_name Lives
extends RefCounted
## 残機の数え方（仕様書 4-2）: 3 から始まり、5 面クリアするごとに 1 増える（最大 9）。30 面から先をクリアしたときは 2 増える。
## エクストラステージは敵が強いので、5 から始まり、5 面クリアするごとに 3 増える（最大は同じ 9）。
## 例: エクストラを残機 5 のまま EX-5 までクリア → 8 になる。残機 7 なら、最大の 9 で止まる（2 だけ増える）。
## 例: 本編を 1 面から始めると、5・10・…・25 面のクリアで +1、30・35・40・45 面のクリアで +2。
## 画面の流れ（scripts/game.gd）から切りはなしてあるので、面を遊ばなくても数え方だけを確かめられる。

const START_COUNT: int = 3
const EXTRA_START_COUNT: int = 5
const MAX_COUNT: int = 9
## この数の面をクリアするたびに、残機が増える。
const CLEARS_PER_BONUS: int = 5
## 1 回に増える数。
const BONUS_COUNT: int = 1
const EXTRA_BONUS_COUNT: int = 3
## 本編のこの面から先をクリアしたときは、1 回に LATE_BONUS_COUNT 増える。30 面台は敵が強くなり、
## 1 面あたりのミスが 2 回ほどと、いちばん多くなる（21〜29 面は 1.2 回ほど）ので、残機の増え方を追いつかせる
## （ふつうの腕前で、50 面まで行ける割合が約 4 割から約 6 割になる。3 にすると、うまい人には簡単すぎる）。
const LATE_STAGE: int = 30
const LATE_BONUS_COUNT: int = 2

## いまの残機。
var count: int = START_COUNT
## ゲームを始めてからクリアした面の数。やり直した面は、クリアできたときに 1 回だけ数える。
var _clears: int = 0
## このゲームで、1 回に増える数。
var _bonus_count: int = BONUS_COUNT
## エクストラステージか（面の番号が EX-1〜EX-10 なので、30 面から先の決まりを当てない）。
var _is_extra: bool = false


## 新しくゲームを始めるときに呼ぶ。最初の数と増える数は、コース（本編かエクストラか）で決まる。
func reset(course: RunRecord.Course = RunRecord.Course.MAIN) -> void:
	var is_extra: bool = course == RunRecord.Course.EXTRA
	count = EXTRA_START_COUNT if is_extra else START_COUNT
	_bonus_count = EXTRA_BONUS_COUNT if is_extra else BONUS_COUNT
	_is_extra = is_extra
	_clears = 0


## 自機が撃破されたときに呼ぶ。
func lose_one() -> void:
	count = maxi(count - 1, 0)


## 残機が無くなった（ゲームオーバー）なら true。
func is_empty() -> bool:
	return count <= 0


## 面を 1 つクリアしたときに呼ぶ。stage_number はクリアした面の番号（増える数を決めるため）。
## 増えた残機の数を返す（増えなければ 0）。
## 最大のときは増えないが、クリアした数は数え続ける（減ったあと、次の 5 面目でまた増えるように）。
## 例: 「つづきから」で 26 面から始めると、30 面のクリアで 5 面目になり、2 増える。
func add_clear(stage_number: int = 0) -> int:
	_clears += 1
	if _clears % CLEARS_PER_BONUS != 0:
		return 0
	var bonus: int = LATE_BONUS_COUNT if not _is_extra and stage_number >= LATE_STAGE else _bonus_count
	var gained: int = mini(bonus, MAX_COUNT - count)
	count += gained
	return gained
