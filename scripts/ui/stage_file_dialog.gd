class_name StageFileDialog
extends FileDialog
## ステージメイクの「ファイルに書き出す」「ファイルを読み込む」で出す、PC の中のファイルを選ぶ窓。
## OS の窓（Windows なら、いつもの「名前を付けて保存」「開く」）を使う。見なれた窓のほうが、場所を選びやすいため。
## OS の窓が使えないところ（確認用シーンを画面なしで動かすときなど）では、Godot の窓が代わりに出る。
## 1つの窓を書き出しと読み込みの両方に使い、どちらで選ばれたかを、別々の合図で知らせる。

## 書き出す場所が選ばれた。
signal export_chosen(path: String)
## 読み込むファイルが選ばれた。
signal import_chosen(path: String)

const EXPORT_TITLE: String = "ファイルに書き出す"
const IMPORT_TITLE: String = "ファイルを読み込む"
## 選べるファイルの種類（自作ステージはテキストファイル）。
const FILE_FILTER: String = "*.txt;自作ステージ"
const DIALOG_SIZE: Vector2i = Vector2i(640, 440)
## はじめに開く場所の候補（上から順に、ある場所を使う）。ゲームのフォルダより、あとで見つけやすい場所にする。
const START_DIRS: Array[OS.SystemDir] = [OS.SYSTEM_DIR_DESKTOP, OS.SYSTEM_DIR_DOCUMENTS]

## 窓を開いてから、選ぶかやめるまでの間か。OS の窓を使うと、Godot は自分の窓を出さないので visible は false のまま。
## そのため、開いているかは visible ではなく、これで見る。
var is_asking: bool = false
## 今の窓が書き出しのために開いたか。選ばれたときの窓の状態ではなく、開いたときに覚えておく。
var _asking_export: bool = false


func _init() -> void:
	access = FileDialog.ACCESS_FILESYSTEM
	use_native_dialog = true
	# 題は自分でつける（file_mode を変えるたびに、英語の題に変わらないように）。
	mode_overrides_title = false
	filters = PackedStringArray([FILE_FILTER])
	size = DIALOG_SIZE
	for system_dir: OS.SystemDir in START_DIRS:
		var start_dir: String = OS.get_system_dir(system_dir)
		if not start_dir.is_empty() and DirAccess.dir_exists_absolute(start_dir):
			current_dir = start_dir
			break
	file_selected.connect(_on_file_selected)
	canceled.connect(_on_canceled)


## 書き出す場所を聞く。file_name は、はじめに入れておくファイルの名前。
func ask_export(file_name: String) -> void:
	file_mode = FileDialog.FILE_MODE_SAVE_FILE
	title = EXPORT_TITLE
	current_file = file_name
	_start_asking(true)


## 読み込むファイルを聞く。
func ask_import() -> void:
	file_mode = FileDialog.FILE_MODE_OPEN_FILE
	title = IMPORT_TITLE
	current_file = ""
	_start_asking(false)


func _start_asking(for_export: bool) -> void:
	is_asking = true
	_asking_export = for_export
	popup_centered()


func _on_file_selected(path: String) -> void:
	is_asking = false
	if _asking_export:
		export_chosen.emit(path)
	else:
		import_chosen.emit(path)


func _on_canceled() -> void:
	is_asking = false
