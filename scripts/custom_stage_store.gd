class_name CustomStageStore
extends RefCounted
## 自作ステージを入れておくフォルダ（ふだんは user://my_stages/）。1ステージ＝1ファイル。
## ファイル名は my_stage_01.txt、my_stage_02.txt … と自動でつける（名前はファイルの中に書く）。
## 一覧は、別の一覧ファイルを持たずに、フォルダの中のファイルから毎回作る
## （手でファイルを足したり消したりしても、一覧と食いちがわないように）。

## 一覧の1行ぶん。読めないファイルは error に理由が入る（一覧には出すが、選べないようにするため）。
class Entry:
	extends RefCounted
	var path: String = ""
	var file_name: String = ""
	var stage_name: String = ""
	## 保存した日時（ファイルの更新日時。UNIX 時間の秒）。
	var modified: int = 0
	var error: String = ""


const DEFAULT_FOLDER: String = "user://my_stages"
const FILE_PREFIX: String = "my_stage_"
const FILE_EXTENSION: String = ".txt"
## 番号の桁数（my_stage_01）。100 個目からは桁が増えるだけで、そのまま使える。
const NUMBER_FORMAT: String = "%02d"
## 自作ステージのファイルの大きさの上限（バイト）。地図と敵だけなら 1KB ほど。
## まちがえて大きなファイルを置いても、読みこみで止まらないように。
const MAX_FILE_BYTES: int = 16384
const SECONDS_PER_MINUTE: int = 60

var folder: String = DEFAULT_FOLDER


func _init(folder_path: String = DEFAULT_FOLDER) -> void:
	folder = folder_path


## フォルダの中の自作ステージの一覧（ファイル名の順）。
func list() -> Array[Entry]:
	var entries: Array[Entry] = []
	for file_name: String in _file_names():
		var entry: Entry = Entry.new()
		entry.file_name = file_name
		entry.path = folder.path_join(file_name)
		entry.modified = FileAccess.get_modified_time(entry.path)
		var parsed: CustomStageFile.Parsed = read(entry.path)
		entry.stage_name = parsed.stage_name
		entry.error = parsed.error
		entries.append(entry)
	return entries


## まだ使っていない、いちばん小さい番号のファイルの場所。
func next_path() -> String:
	var number: int = 1
	while FileAccess.file_exists(_numbered_path(number)):
		number += 1
	return _numbered_path(number)


## data を path に書く。書けなければ理由を返す（書けたら空）。
func write(path: String, data: StageData, stage_name: String) -> String:
	var made: Error = DirAccess.make_dir_recursive_absolute(folder)
	if made != OK:
		return "保存するフォルダを作れません（%s）" % error_string(made)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "保存できません（%s）" % error_string(FileAccess.get_open_error())
	file.store_string(CustomStageFile.to_text(data, stage_name))
	file.close()
	return ""


## path のファイルを読む。読めなければ、Parsed の error に理由が入る。
func read(path: String) -> CustomStageFile.Parsed:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		var missing: CustomStageFile.Parsed = CustomStageFile.Parsed.new()
		missing.error = "ファイルが開けません"
		return missing
	if file.get_length() > MAX_FILE_BYTES:
		var too_big: CustomStageFile.Parsed = CustomStageFile.Parsed.new()
		too_big.error = "ファイルが大きすぎます"
		return too_big
	return CustomStageFile.parse(file.get_as_text())


## 日時（UNIX 時間の秒）を、この PC の時刻で「2026/12/11 10:30」の形にする。
static func format_time(unix_time: int) -> String:
	var bias_minutes: int = int(Time.get_time_zone_from_system().get("bias", 0))
	var local: Dictionary = Time.get_datetime_dict_from_unix_time(unix_time + bias_minutes * SECONDS_PER_MINUTE)
	return "%04d/%02d/%02d %02d:%02d" % [local.year, local.month, local.day, local.hour, local.minute]


func _file_names() -> PackedStringArray:
	var names: PackedStringArray = PackedStringArray()
	if not DirAccess.dir_exists_absolute(folder):
		return names
	for file_name: String in DirAccess.get_files_at(folder):
		if file_name.get_extension() == FILE_EXTENSION.trim_prefix("."):
			names.append(file_name)
	names.sort()
	return names


func _numbered_path(number: int) -> String:
	return folder.path_join(FILE_PREFIX + NUMBER_FORMAT % number + FILE_EXTENSION)
