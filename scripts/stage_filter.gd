class_name StageFilter
extends RefCounted
## 作ったステージの一覧の「しぼりこみ」（仕様書 8-2）。どのステージ集に入っているかと、名前に入っている字で、
## 出すステージをえらぶ。どのステージが、どのステージ集に入っているかも、ここで調べる（一覧の行に出すため）。
## 画面の部品（StageFilterBar）とは分けて、数えるだけにする（確認用シーンから、画面なしで調べられるように）。

## choice に入れる、「すべてのステージ」と「どこにも入っていない」の印。ステージ集のファイル名（set_01.txt …）とは重ならない。
const ALL: String = ""
const UNUSED: String = "*unused"
## 一覧の行に出す、入っているステージ集の名前。%s に、名前を JOINT でつないだものが入る。
const LABEL_FORMAT: String = "ステージ集: %s"
const UNUSED_LABEL: String = "ステージ集: 入っていない"
const JOINT: String = "・"

## えらんでいるしぼりこみ。ALL か UNUSED か、ステージ集のファイル名。
var choice: String = ALL
## 名前でさがす字。空なら、さがさない。
var query: String = ""
## ステージ集のファイル名（ファイル名の順）と、その名前。読めないステージ集は入れない。
var set_files: Array[String] = []
var set_names: Dictionary[String, String] = {}
## ステージのファイル名 → 入っているステージ集のファイル名。
var _sets_of: Dictionary[String, PackedStringArray] = {}


## set_folder のステージ集を読み直す。えらんでいたステージ集がなくなっていたら、「すべてのステージ」にもどす。
func read_sets(set_folder: String) -> void:
	set_files.clear()
	set_names.clear()
	_sets_of.clear()
	for entry: StageSetStore.Entry in StageSetStore.new(set_folder).list():
		if entry.stage_set == null:
			continue
		set_files.append(entry.file_name)
		set_names[entry.file_name] = entry.stage_set.set_name
		for stage_file: String in entry.stage_set.stage_files:
			var files: PackedStringArray = _sets_of.get(stage_file, PackedStringArray())
			files.append(entry.file_name)
			_sets_of[stage_file] = files
	if choice != ALL and choice != UNUSED and not set_names.has(choice):
		choice = ALL


## しぼりこんでいるか（「すべてのステージ」で、さがす字もなければ false）。
func is_active() -> bool:
	return choice != ALL or not query.strip_edges().is_empty()


## entry のステージを、一覧に出すか。名前は、大文字と小文字を分けずにさがす（読めないファイルは、ファイル名でさがす）。
func matches(entry: CustomStageStore.Entry) -> bool:
	var files: PackedStringArray = _sets_of.get(entry.file_name, PackedStringArray())
	if choice == UNUSED and not files.is_empty():
		return false
	if choice != ALL and choice != UNUSED and not files.has(choice):
		return false
	var word: String = query.strip_edges()
	if word.is_empty():
		return true
	return (entry.stage_name if entry.error.is_empty() else entry.file_name).containsn(word)


## file_name のステージが入っているステージ集の名前を、1行にしたもの（一覧の行に出す）。
func label_of(file_name: String) -> String:
	var files: PackedStringArray = _sets_of.get(file_name, PackedStringArray())
	if files.is_empty():
		return UNUSED_LABEL
	var names: PackedStringArray = PackedStringArray()
	for set_file: String in files:
		names.append(set_names[set_file])
	return LABEL_FORMAT % JOINT.join(names)
