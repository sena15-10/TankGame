class_name PowerUpLives
extends Lives
## 「強化あり」の残機の数え方（仕様書 4-8）。3 から始まり、最大 9 なのは本編と同じ。
## ・5・10・…・25 面のクリアで +1。面の番号で決めるので、パーツを選ぶ面と、いつもそろう
## ・30 面からは、クリアしただけでは増えない。「残機」のカードを選んだときだけ、最大 2 増える（add_card）
## 例: 残機 8 で 30 面をクリアすると、カードは「残機 +1」になる。残機 9 なら、カードは出ない。


## stage_number は、クリアした面の番号。増えた残機の数を返す。
func add_clear(stage_number: int = 0) -> int:
	if stage_number % CLEARS_PER_BONUS != 0 or stage_number >= LATE_STAGE:
		return 0
	return _add(BONUS_COUNT)


## 面 stage_number のクリアで出す「残機」のカードで増える数。0 なら、カードを出さない。
func card_count(stage_number: int) -> int:
	if stage_number % CLEARS_PER_BONUS != 0 or stage_number < LATE_STAGE:
		return 0
	return mini(LATE_BONUS_COUNT, MAX_COUNT - count)


## 「残機」のカードを選んだときに呼ぶ。
func add_card(stage_number: int) -> void:
	_add(card_count(stage_number))


func _add(bonus: int) -> int:
	var gained: int = mini(bonus, MAX_COUNT - count)
	count += gained
	return gained
