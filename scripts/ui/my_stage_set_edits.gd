class_name MyStageSetEdits
extends RefCounted
## ステージ集を作る画面（MyStageSetEditor）の、数を変えるときの決まりと、キーのつなぎ方（仕様書 8-2「ステージ集」）。

## 面 index（0 から）の「クリアで残機」を step だけ変える。変えられなければ、知らせの文を返す（変えたら空）。
## 画面からは +0〜+3。手で書いたファイルで、それより大きい数が入っているときは、へらすことだけできる。
static func change_bonus(stage_set: StageSet, index: int, step: int) -> String:
	if index == stage_set.stage_count() - 1:
		return MyStageSetTexts.LAST_BONUS_NOTICE
	var bonus: int = stage_set.bonuses[index] + step
	if bonus < 0 or (step > 0 and bonus > StageSet.EDIT_MAX_BONUS):
		return MyStageSetTexts.BONUS_RANGE_NOTICE
	stage_set.set_bonus(index, bonus)
	return ""


## 面を入れかえたあとの記録の直し（「全部クリア」の印を消し、着いた面を直す）。着いた面が変わったら、新しい番号を返す。
static func after_swap(record: StageSetRecord, set_file: String, lower: int) -> int:
	record.set_cleared(set_file, false)
	return record.shift_after_swap(set_file, lower)


## 面 removed（1 から）を外したあとの記録の直し。着いた面が変わったら、新しい番号を返す。
static func after_remove(record: StageSetRecord, set_file: String, removed: int) -> int:
	record.set_cleared(set_file, false)
	return record.shift_after_remove(set_file, removed)


## 横に並んだボタン line を、←→ でとなりへ移るようにつなぐ（はしでは、その場にとどまる）。
## ↑ は above へ、↓ は below へ移る。
static func link_line(line: Array[Control], above: Control, below: Control) -> void:
	for index: int in line.size():
		var control: Control = line[index]
		control.focus_neighbor_left = control.get_path_to(line[maxi(index - 1, 0)])
		control.focus_neighbor_right = control.get_path_to(line[mini(index + 1, line.size() - 1)])
		control.focus_neighbor_top = control.get_path_to(above)
		control.focus_neighbor_bottom = control.get_path_to(below)
