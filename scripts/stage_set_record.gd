class_name StageSetRecord
extends RefCounted
## ステージ集で遊んだ記録（その端末だけ）。ステージ集ごとに、いちばん先まで着いた面と、最後の面までクリアしたかを覚える
## （ゲームオーバーのあと、「着いた面から」始められるように。仕様書 8-2「ステージ集」）。
## ステージ集のファイルとは別のファイルに置く（ステージ集を友達に渡しても、自分の記録が付いていかないように）。
## 記録は、ステージ集のファイル名（"set_01.txt"）で分ける。

const DEFAULT_PATH: String = "user://my_stage_set_records.cfg"
const REACHED_KEY: String = "reached"
const CLEARED_KEY: String = "cleared"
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


## set_file のステージ集の記録を、全部消す（ステージ集を消したとき・記録をリセットするとき）。
func clear(set_file: String) -> bool:
	if not _config.has_section(set_file):
		return true
	_config.erase_section(set_file)
	return _config.save(path) == OK
