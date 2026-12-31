class_name StageSetRecord
extends RefCounted
## ステージ集で遊んだ記録（その端末だけ）。ステージ集ごとに、いちばん先まで着いた面と、最後の面までクリアしたかを覚える
## （ゲームオーバーのあと、「着いた面から」始められるように。仕様書 8-2「ステージ集」）。
## ステージ集のファイルとは別のファイルに置く（ステージ集を友達に渡しても、自分の記録が付いていかないように）。
## 記録は、ステージ集のファイル名（"set_01.txt"）で分ける。

const DEFAULT_PATH: String = "user://my_stage_set_records.cfg"
const REACHED_KEY: String = "reached"
const CLEARED_KEY: String = "cleared"
## 面ごとの、遊んだ回数とやられた回数（ステージのファイル名 → 回数）。順番を変えても数が付いていくよう、
## 面の番号ではなく、ファイル名で覚える。
const TRIES_KEY: String = "tries"
const LOSSES_KEY: String = "losses"
const FIRST_STAGE: int = 1

var path: String = DEFAULT_PATH
var _config: ConfigFile = ConfigFile.new()


func _init(record_path: String = DEFAULT_PATH) -> void:
	path = record_path
	# ファイルがまだ無いとき（はじめて遊ぶとき）は、空の記録から始める。
	if FileAccess.file_exists(path):
		_config.load(path)


## set_file のステージ集で、いちばん先まで着いた面（1 から）。面の数が減っていたら、いまの最後の面まで。
func reached_stage(set_file: String, stage_count: int) -> int:
	var reached: int = int(_config.get_value(set_file, REACHED_KEY, FIRST_STAGE))
	return clampi(reached, FIRST_STAGE, maxi(stage_count, FIRST_STAGE))


## 面 stage に着いたことを覚える（前より先のときだけ）。書けたかを返す。
func record_reached(set_file: String, stage: int) -> bool:
	if stage <= int(_config.get_value(set_file, REACHED_KEY, FIRST_STAGE)):
		return true
	_config.set_value(set_file, REACHED_KEY, stage)
	return _config.save(path) == OK


## いちばん先まで着いた面を stage にする（前より手前にもできる。作る画面で、面の順番を変えたとき用）。
func set_reached(set_file: String, stage: int) -> bool:
	_config.set_value(set_file, REACHED_KEY, maxi(stage, FIRST_STAGE))
	return _config.save(path) == OK


## 作る画面で、面 removed（1 から）を外したときに呼ぶ。着いた面より前の面を外したら、着いた面を 1 つ前にする
## （クリアした面の数を、へらさないため）。着いた面が変わったら、新しい番号を返す（変わらなければ 0）。
func shift_after_remove(set_file: String, removed: int) -> int:
	var reached: int = int(_config.get_value(set_file, REACHED_KEY, FIRST_STAGE))
	if removed >= reached or reached <= FIRST_STAGE:
		return 0
	set_reached(set_file, reached - 1)
	return reached - 1


## 作る画面で、面 lower - 1 と面 lower（1 から）を入れかえたときに呼ぶ。着いた面が lower だったら、1 つ前にする
## （まだクリアしていない面が、着いた面より前に来るため）。着いた面が変わったら、新しい番号を返す（変わらなければ 0）。
func shift_after_swap(set_file: String, lower: int) -> int:
	var reached: int = int(_config.get_value(set_file, REACHED_KEY, FIRST_STAGE))
	if lower != reached or reached <= FIRST_STAGE:
		return 0
	set_reached(set_file, reached - 1)
	return reached - 1


## 最後の面までクリアしたことがあるか（面の順番を変えると、消える）。
func is_cleared(set_file: String) -> bool:
	return _config.get_value(set_file, CLEARED_KEY, false) is bool and bool(_config.get_value(set_file, CLEARED_KEY, false))


func set_cleared(set_file: String, cleared: bool) -> bool:
	if cleared == is_cleared(set_file):
		return true
	_config.set_value(set_file, CLEARED_KEY, cleared)
	return _config.save(path) == OK


## stage_file の面を1回遊んだ（CLEAR か MISS で終わった）ことを足す。lost なら、やられた回数も足す。書けたかを返す。
func record_try(set_file: String, stage_file: String, lost: bool) -> bool:
	_add_one(set_file, TRIES_KEY, stage_file)
	if lost:
		_add_one(set_file, LOSSES_KEY, stage_file)
	return _config.save(path) == OK


## stage_file の面を遊んだ回数。
func tries(set_file: String, stage_file: String) -> int:
	return _count(_counts(set_file, TRIES_KEY), stage_file)


## stage_file の面で、やられた回数。
func losses(set_file: String, stage_file: String) -> int:
	return _count(_counts(set_file, LOSSES_KEY), stage_file)


## 遊んだ回数とやられた回数を消す。stage_file が空なら、全部の面。着いた面と「全部クリア」は消さない。
func clear_counts(set_file: String, stage_file: String = "") -> bool:
	for key: String in [TRIES_KEY, LOSSES_KEY] as Array[String]:
		var counts: Dictionary = _counts(set_file, key)
		if stage_file.is_empty():
			counts.clear()
		else:
			counts.erase(stage_file)
		if _config.has_section_key(set_file, key) or not counts.is_empty():
			_config.set_value(set_file, key, counts)
	return _config.save(path) == OK


func _add_one(set_file: String, key: String, stage_file: String) -> void:
	var counts: Dictionary = _counts(set_file, key)
	counts[stage_file] = _count(counts, stage_file) + 1
	_config.set_value(set_file, key, counts)


## 手で書きかえられて、形がちがうときは、空（0 回）として読む。
func _counts(set_file: String, key: String) -> Dictionary:
	var value: Variant = _config.get_value(set_file, key, {})
	return (value as Dictionary).duplicate() if value is Dictionary else {}


static func _count(counts: Dictionary, stage_file: String) -> int:
	var value: Variant = counts.get(stage_file, 0)
	return maxi(int(value), 0) if value is int or value is float else 0


## set_file のステージ集の記録を、全部消す（ステージ集を消したとき・記録をリセットするとき）。
func clear(set_file: String) -> bool:
	if not _config.has_section(set_file):
		return true
	_config.erase_section(set_file)
	return _config.save(path) == OK
