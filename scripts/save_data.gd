class_name SaveData
extends RefCounted
## セーブ（仕様書 F-18）。面をクリアしてたどり着いた、いちばん先の面を user://save.cfg に書いておく。
## タイトル画面の「つづきから」で、その面から始められる（残機は 3 から）。
## 「はじめから」で遊び直しても記録は戻らない（いちばん先の面だけを覚えておく）。

const DEFAULT_PATH: String = "user://save.cfg"
const SECTION: String = "progress"
const KEY_REACHED_STAGE: String = "reached_stage"

## たどり着いたいちばん先の面。記録がないときは 1 面で、1 面をクリアすると 2 になる。
var reached_stage: int = GameStart.FIRST_STAGE
var _path: String = DEFAULT_PATH


## path: 読み書きするファイル。確認用シーンでは、本物の記録を書きかえないよう別のファイルにする。
func _init(path: String = DEFAULT_PATH) -> void:
	_path = path


## ファイルから読む。ファイルが無い・壊れているときは、記録なし（1 面）とみなす。
## （「load」という名前にすると、組み込みの load() と同じ名前になってまぎらわしいので read にした）
func read() -> void:
	reached_stage = GameStart.FIRST_STAGE
	var file: ConfigFile = ConfigFile.new()
	if file.load(_path) != OK:
		return
	var value: Variant = file.get_value(SECTION, KEY_REACHED_STAGE, GameStart.FIRST_STAGE)
	# 手で書きかえられて数でなくなっていたら記録なしにし、1 より小さい数は 1 にそろえる。
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		reached_stage = maxi(int(value), GameStart.FIRST_STAGE)


func write() -> Error:
	var file: ConfigFile = ConfigFile.new()
	file.set_value(SECTION, KEY_REACHED_STAGE, reached_stage)
	return file.save(_path)


## 「つづきから」で始められる記録があるか（1 面をクリアしたことがあるか）。
## 1 面にしか着いていないなら、「はじめから」と同じなので押せなくてよい。
func can_continue() -> bool:
	return reached_stage > GameStart.FIRST_STAGE


## 面 stage にたどり着いたことを記録する。今までの記録より先のときだけ書く（先に read() しておくこと）。
func record_reached(stage: int) -> Error:
	if stage <= reached_stage:
		return OK
	reached_stage = stage
	return write()


## 「つづきから」で始める面。ステージファイルの数より先にはしない（面のファイルを減らしたときのため）。
func continue_stage(stage_count: int) -> int:
	return clampi(reached_stage, GameStart.FIRST_STAGE, maxi(stage_count, GameStart.FIRST_STAGE))
