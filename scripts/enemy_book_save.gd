class_name EnemyBookSave
extends RefCounted
## 敵戦車ずかんの「出会った敵」の記録を user://enemy_book.cfg に読み書きする。
## 既存のセーブ（SaveData）とは別ファイルにし、進行データと混ぜない。

const DEFAULT_PATH: String = "user://enemy_book.cfg"
const SECTION: String = "book"
const KEY_SEEN_TYPES: String = "seen_types"

## 出会ったことのある敵の種類の名前（重複なし、Constants.ENEMY_ORDER にあるものだけ）。
var _seen: Dictionary[String, bool] = {}
var _path: String = DEFAULT_PATH


## path: 読み書きするファイル。確認用シーンでは本番の記録を書きかえないよう別のファイルにする。
func _init(path: String = DEFAULT_PATH) -> void:
	_path = path


## ファイルから読む。ファイルが無い・壊れているときは未遭遇（0体）とみなす。
func read() -> void:
	_seen.clear()
	var file: ConfigFile = ConfigFile.new()
	if file.load(_path) != OK:
		return
	var raw: Variant = file.get_value(SECTION, KEY_SEEN_TYPES, [])
	if not (raw is Array or raw is PackedStringArray):
		return
	for item: Variant in raw:
		var type: String = str(item)
		if Constants.ENEMY_LABELS.has(type):
			_seen[type] = true


func write() -> Error:
	var file: ConfigFile = ConfigFile.new()
	file.set_value(SECTION, KEY_SEEN_TYPES, all_seen())
	return file.save(_path)


## type の敵に一度でも出会ったか。
func is_seen(type: String) -> bool:
	return _seen.get(type, false)


## 出会った敵をまとめて記録する（先に read() しておくこと）。新しい色が増えたときだけ保存する。
func mark_seen(types: Array[String]) -> Error:
	var changed: bool = false
	for type: String in types:
		if Constants.ENEMY_LABELS.has(type) and not _seen.get(type, false):
			_seen[type] = true
			changed = true
	return write() if changed else OK


## 記録をすべて消して保存する（確認用シーン向け）。
func clear_all() -> Error:
	_seen.clear()
	return write()


## 出会った敵の数。
func seen_count() -> int:
	return _seen.size()


## 出会った敵の一覧（Constants.ENEMY_ORDER の順）。
func all_seen() -> Array[String]:
	var result: Array[String] = []
	for type: String in Constants.ENEMY_ORDER:
		if _seen.get(type, false):
			result.append(type)
	return result
