class_name CustomStageDelete
extends RefCounted
## 作ったステージを消す（仕様書 8-2「作ったステージで遊ぶ」の「消す」）。
## ステージのファイルを消し、そのステージが入っているステージ集からも外す。
## 外さないと、次に作るステージが同じファイルの名前（いちばん小さい空き番号）になったとき、知らないうちに、
## 前のステージ集に入って出てくるため。

## file_name のステージが入っているステージ集の名前（ファイルの名前の順）。
static func sets_using(set_folder: String, file_name: String) -> Array[String]:
	var names: Array[String] = []
	for entry: StageSetStore.Entry in StageSetStore.new(set_folder).list():
		if entry.stage_set != null and entry.stage_set.has_stage(file_name):
			names.append(entry.stage_set.set_name)
	return names


## path のステージを消す。消せなければ理由を返す（消せたら空。ステージ集は、そのままにする）。
## ステージ集からは、その面を外し、「全部クリア」の印と、その面の遊んだ回数を消し、着いた面を直す。
static func delete(path: String, set_folder: String, record_path: String) -> String:
	var error: Error = DirAccess.remove_absolute(path)
	if error != OK:
		return "消せません（%s）" % error_string(error)
	var file_name: String = path.get_file()
	var store: StageSetStore = StageSetStore.new(set_folder)
	var record: StageSetRecord = StageSetRecord.new(record_path)
	for entry: StageSetStore.Entry in store.list():
		if entry.stage_set == null or not entry.stage_set.has_stage(file_name):
			continue
		# 手で書いたファイルでは、同じステージが2回入っていることがある。
		while entry.stage_set.has_stage(file_name):
			var index: int = entry.stage_set.stage_files.find(file_name)
			entry.stage_set.remove_stage(index)
			record.shift_after_remove(entry.file_name, index + 1)
		store.write(entry.path, entry.stage_set)
		record.set_cleared(entry.file_name, false)
		record.clear_counts(entry.file_name, file_name)
	return ""
