class_name StageSetStore
extends RefCounted
## ステージ集を入れておくフォルダ（ふだんは user://my_stage_sets/）。1つのステージ集＝1ファイル（set_01.txt …）。
## 一覧は、フォルダの中のファイルから毎回作る（CustomStageStore と同じ考え方）。

## 一覧の1行ぶん。読めないファイルは error に理由が入る（stage_set は null）。
class Entry:
	extends RefCounted
	var path: String = ""
	var file_name: String = ""
	var stage_set: StageSet = null
	## 保存した日時（ファイルの更新日時。UNIX 時間の秒）。
	var modified: int = 0
	var error: String = ""


const DEFAULT_FOLDER: String = "user://my_stage_sets"
const FILE_PREFIX: String = "set_"
const FILE_EXTENSION: String = ".txt"
const NUMBER_FORMAT: String = "%02d"
## ファイルの大きさの上限（バイト）。99 面入れても 4KB ほど。
const MAX_FILE_BYTES: int = 16384
const CANNOT_OPEN: String = "ファイルが開けません"
const TOO_BIG: String = "ファイルが大きすぎます"

var folder: String = DEFAULT_FOLDER


func _init(folder_path: String = DEFAULT_FOLDER) -> void:
	folder = folder_path


## フォルダの中のステージ集の一覧（ファイル名の順）。
func list() -> Array[Entry]:
	var entries: Array[Entry] = []
	if not DirAccess.dir_exists_absolute(folder):
		return entries
	var names: PackedStringArray = DirAccess.get_files_at(folder)
	names.sort()
	for file_name: String in names:
		if not file_name.begins_with(FILE_PREFIX) or not file_name.ends_with(FILE_EXTENSION):
			continue
		var entry: Entry = Entry.new()
		entry.file_name = file_name
		entry.path = folder.path_join(file_name)
		entry.modified = FileAccess.get_modified_time(entry.path)
		var parsed: StageSet.Parsed = read(entry.path)
		entry.stage_set = parsed.stage_set
		entry.error = parsed.error
		entries.append(entry)
	return entries


## まだ使っていない、いちばん小さい番号のファイルの場所。
func next_path() -> String:
	var number: int = 1
	while FileAccess.file_exists(_numbered_path(number)):
		number += 1
	return _numbered_path(number)


func read(path: String) -> StageSet.Parsed:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	var failed: StageSet.Parsed = StageSet.Parsed.new()
	if file == null:
		failed.error = CANNOT_OPEN
		return failed
	if file.get_length() > MAX_FILE_BYTES:
		failed.error = TOO_BIG
		return failed
	return StageSet.parse(file.get_as_text())


## stage_set を path に書く。書けなければ理由を返す（書けたら空）。
func write(path: String, stage_set: StageSet) -> String:
	var made: Error = DirAccess.make_dir_recursive_absolute(folder)
	if made != OK:
		return "保存するフォルダを作れません（%s）" % error_string(made)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "保存できません（%s）" % error_string(FileAccess.get_open_error())
	var stored: bool = file.store_string(stage_set.to_text())
	var ok: bool = stored and file.get_error() == OK
	file.close()
	return "" if ok else "保存できません（%s）" % CustomStageStore.WRITE_FAILED


## ステージ集を消す（中のステージは消えない。ステージ集は順番の表なので）。消せなければ理由を返す。
func remove(path: String) -> String:
	var error: Error = DirAccess.remove_absolute(path)
	return "" if error == OK else "消せません（%s）" % error_string(error)


func _numbered_path(number: int) -> String:
	return folder.path_join(FILE_PREFIX + NUMBER_FORMAT % number + FILE_EXTENSION)
