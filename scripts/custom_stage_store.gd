class_name CustomStageStore
extends RefCounted
## 自作ステージを入れておくフォルダ（ふだんは user://my_stages/）。1ステージ＝1ファイル。
## ファイル名は my_stage_01.txt、my_stage_02.txt … と自動でつける（名前はファイルの中に書く）。
## 一覧は、別の一覧ファイルを持たずに、フォルダの中のファイルから毎回作る
## （手でファイルを足したり消したりしても、一覧と食いちがわないように）。
## 友達に渡すファイルを PC の好きな場所に書き出す・もらったファイルをこのフォルダに入れるのも、ここでする。

## 一覧の1行ぶん。読めないファイルは error に理由が入る（一覧には出すが、選べないようにするため）。
class Entry:
	extends RefCounted
	var path: String = ""
	var file_name: String = ""
	var stage_name: String = ""
	## 保存した日時（ファイルの更新日時。UNIX 時間の秒）。
	var modified: int = 0
	## ステージの中身（一覧に小さな絵や敵の数を出すため）。読めないファイルでは null。
	var data: StageData = null
	var error: String = ""


## もらったファイルをフォルダに入れた結果。入れられなかったら error に理由が入る（ほかは空のまま）。
class Imported:
	extends RefCounted
	## フォルダに入れた写しの場所。
	var path: String = ""
	var data: StageData = null
	var stage_name: String = ""
	var error: String = ""
	## もらったファイルは読めたが、写しをフォルダに書けなかったか（知らせる文を分けるため）。
	var copy_failed: bool = false


const DEFAULT_FOLDER: String = "user://my_stages"
const FILE_PREFIX: String = "my_stage_"
const FILE_EXTENSION: String = ".txt"
## 番号の桁数（my_stage_01）。100 個目からは桁が増えるだけで、そのまま使える。
const NUMBER_FORMAT: String = "%02d"
## 自作ステージのファイルの大きさの上限（バイト）。地図と敵だけなら 1KB ほど。
## まちがえて大きなファイルを置いても、読みこみで止まらないように。
const MAX_FILE_BYTES: int = 16384
const SECONDS_PER_MINUTE: int = 60
## 書き出すファイルの名前に使えない文字（Windows の決まり）。名前の案では、これらを置きかえる。
const FORBIDDEN_FILE_CHARS: String = "/\\:*?\"<>|"
const FILE_CHAR_REPLACEMENT: String = "_"
## Windows で、ファイルの名前に使えない名前（機械の名前として取ってある）。大文字・小文字は区別しない。
const WINDOWS_RESERVED_NAMES: Array[String] = [
	"CON", "PRN", "AUX", "NUL",
	"COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9",
	"LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9",
]
const WRITE_FAILED: String = "書きこめませんでした"
const NOT_UTF8: String = "文字の形式が UTF-8 ではありません"
const EXPORT_EXISTS: String = "「%s」はもうあります。別の名前で書き出してください"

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
		entry.data = parsed.data if parsed.error.is_empty() else null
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
	if not _store(file, CustomStageFile.to_text(data, stage_name)):
		return "保存できません（%s）" % WRITE_FAILED
	return ""


## path のファイルを読む。読めなければ、Parsed の error に理由が入る。
func read(path: String) -> CustomStageFile.Parsed:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _unreadable("ファイルが開けません")
	if file.get_length() > MAX_FILE_BYTES:
		return _unreadable("ファイルが大きすぎます")
	var bytes: PackedByteArray = file.get_buffer(file.get_length())
	# 先頭の BOM（メモ帳などがつける見えない印）は、文字に直す前に取りのぞく。
	var bom: PackedByteArray = CustomStageFile.BOM.to_utf8_buffer()
	if bytes.slice(0, bom.size()) == bom:
		bytes = bytes.slice(bom.size())
	var text: String = _decode(bytes)
	# 文字に直したものをバイトに戻して、元と同じにならなければ、UTF-8 ではない（Shift-JIS で保存したファイルなど）。
	# そのまま読むと、名前が文字化けしたステージとして読めてしまうので、ここで断る。
	if text.to_utf8_buffer() != bytes:
		return _unreadable(NOT_UTF8)
	return CustomStageFile.parse(text)


## もらったファイル source を確かめて、正しければ、次の番号のファイルとしてフォルダに入れる。
## 中身は、このゲームの形で書き直す（行の終わりの \r などを残さないように）。source は変えない。
func import_from(source: String) -> Imported:
	var imported: Imported = Imported.new()
	var parsed: CustomStageFile.Parsed = read(source)
	imported.error = parsed.error
	if not imported.error.is_empty():
		return imported
	var path: String = next_path()
	imported.error = write(path, parsed.data, parsed.stage_name)
	imported.copy_failed = not imported.error.is_empty()
	if imported.error.is_empty():
		imported.path = path
		imported.data = parsed.data
		imported.stage_name = parsed.stage_name
	return imported


## data を、PC の中の好きな場所 path に書き出す（友達に渡すファイル。中身は保存と同じ形）。
## 書けなければ理由を返す（書けたら空）。
static func export_to(path: String, data: StageData, stage_name: String) -> String:
	var target: String = with_extension(path)
	# .txt を足した先に別のファイルがあるときは書かない（窓が上書きを確かめたのは、足す前の名前のため）。
	if target != path and FileAccess.file_exists(target):
		return EXPORT_EXISTS % target.get_file()
	var file: FileAccess = FileAccess.open(target, FileAccess.WRITE)
	if file == null:
		return "書き出せません（%s）" % error_string(FileAccess.get_open_error())
	if not _store(file, CustomStageFile.to_text(data, stage_name)):
		return "書き出せません（%s）" % WRITE_FAILED
	return ""


## ステージの名前から、書き出すファイルの名前の案を作る（例: 「たろうの面」→「たろうの面.txt」）。
static func suggest_file_name(stage_name: String) -> String:
	var file_name: String = stage_name
	for index: int in FORBIDDEN_FILE_CHARS.length():
		file_name = file_name.replace(FORBIDDEN_FILE_CHARS[index], FILE_CHAR_REPLACEMENT)
	# 「con」などは Windows で作れないので、後ろに _ を足して別の名前にする（例: 「con」→「con_.txt」）。
	if WINDOWS_RESERVED_NAMES.has(file_name.to_upper()):
		file_name += FILE_CHAR_REPLACEMENT
	return file_name + FILE_EXTENSION


## 書き出す場所 path に .txt がついていなければ足す（もらった人が、ファイルを選ぶ窓で見つけられるように）。
static func with_extension(path: String) -> String:
	return path if path.to_lower().ends_with(FILE_EXTENSION) else path + FILE_EXTENSION


## 日時（UNIX 時間の秒）を、この PC の時刻で「2026/12/11 10:30」の形にする。
static func format_time(unix_time: int) -> String:
	var bias_minutes: int = int(Time.get_time_zone_from_system().get("bias", 0))
	var local: Dictionary = Time.get_datetime_dict_from_unix_time(unix_time + bias_minutes * SECONDS_PER_MINUTE)
	return "%04d/%02d/%02d %02d:%02d" % [local.year, local.month, local.day, local.hour, local.minute]


## text を file に書いて閉じる。書きこめたかを返す（ディスクがいっぱいなどで失敗したのに、
## 「書けた」と知らせて、空や途中までのファイルを友達に渡してしまわないように）。
static func _store(file: FileAccess, text: String) -> bool:
	var stored: bool = file.store_string(text)
	var ok: bool = stored and file.get_error() == OK
	file.close()
	return ok


static func _unreadable(reason: String) -> CustomStageFile.Parsed:
	var parsed: CustomStageFile.Parsed = CustomStageFile.Parsed.new()
	parsed.error = reason
	return parsed


## バイトの並びを文字に直す。UTF-8 でないバイトがあると、エンジンがエラーの文を出すので、その間だけ止める
## （友達からもらったファイルがおかしくても、エラーの欄をよごさないように。おかしいかどうかは、呼んだ側が調べる）。
static func _decode(bytes: PackedByteArray) -> String:
	var printing: bool = Engine.print_error_messages
	Engine.print_error_messages = false
	var text: String = bytes.get_string_from_utf8()
	Engine.print_error_messages = printing
	return text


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
