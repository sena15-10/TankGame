class_name StageSetMake
extends RefCounted
## ステージ集の画面から、ステージを作る・直すときの行き帰り（仕様書 8-2「ステージ集」）。
## 行き: ステージ集の画面（MyStageSetEditor）の「＋ 新しく作る」「編集」→ タイトルが begin() を呼んで、編集画面へ移る。
## 帰り: 編集画面（StageMaker）の「もどる」が finish() を呼ぶ。保存してあるステージが、まだそのステージ集に入って
## いなければ、いちばん後ろに入れる。タイトルは、開いたときに take_return() で、ステージ集の画面を出しなおす。
## シーンを切りかえても消えないよう、static 変数に置く（GameStart と同じ考え方）。

## 作っている・直しているステージを入れるステージ集のファイル。空なら、ステージ集から来ていない。
static var target_set: String = ""
## 次にタイトルを開いたときに、ステージ集の画面を出しなおすか。
static var returns: bool = false
## もどったときに選んでおく面のファイル名と、それを新しく入れたか。
static var stage_file: String = ""
static var added: bool = false


## path のステージ集のために、ステージを作り始める（stage_path が空なら新しく作る。空でなければ、そのステージを直す）。
static func begin(path: String, stage_path: String) -> void:
	target_set = path
	GameStart.edit_stage_path = stage_path


## ステージ集から来ていないことにする（ふつうの「ステージメイク」で編集画面へ行くとき）。
static func forget() -> void:
	target_set = ""
	returns = false


## 編集画面からもどる。ステージ集から来ていたら、saved_path（保存してあるステージ。なければ空）をそのステージ集に
## 入れて、true を返す（タイトルは、ステージ集の画面を出しなおす）。record_path は、ステージ集の記録のファイル。
static func finish(saved_path: String, record_path: String = StageSetRecord.DEFAULT_PATH) -> bool:
	if target_set.is_empty():
		return false
	returns = true
	stage_file = saved_path.get_file()
	added = false
	if saved_path.is_empty() or not FileAccess.file_exists(saved_path):
		return true
	var store: StageSetStore = StageSetStore.new(target_set.get_base_dir())
	var stage_set: StageSet = store.read(target_set).stage_set
	if stage_set == null or stage_set.has_stage(stage_file) or stage_set.stage_count() >= StageSet.EDIT_MAX_STAGES:
		return true
	if stage_set.add_stage(stage_file) and store.write(target_set, stage_set).is_empty():
		added = true
		# 面がふえたので、「全部クリア」の印は消す（ステージ集の画面で面を入れたときと同じ）。
		StageSetRecord.new(record_path).set_cleared(target_set.get_file(), false)
	return true


## タイトルが開いたときに呼ぶ。ステージ集の画面を出しなおすなら、そのステージ集のファイルを返す（1回だけ）。
static func take_return() -> String:
	if not returns:
		return ""
	var path: String = target_set
	forget()
	return path
