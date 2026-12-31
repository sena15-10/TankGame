class_name MyStageRename
extends ConfirmationDialog
## 作ったステージの名前を変える窓（仕様書 8-2）。一覧（MyStages）の行の「名前」で開く。
## ・いまの名前を入れて、全部選んだ状態で開く（そのまま打てば、置きかわる）
## ・「変える」か Enter で、ステージのファイルを読み直して、名前だけを変えて書き直す（地図や敵は変えない）
## ・名前が空のとき・書けないときは、窓を閉じずに、わけを赤い字で出す
## ファイルの名前（my_stage_01.txt）は変えない。ステージ集は、ファイルの名前でステージを覚えるため。

## 名前を変えて保存できた（path は、そのステージのファイル）。
signal stage_renamed(path: String)

const TITLE_TEXT: String = "名前を変える"
const OK_TEXT: String = "変える"
const CANCEL_TEXT: String = "やめる"
const LABEL_FORMAT: String = "ステージの名前（%d 文字まで）"
const NO_NAME: String = "名前を入れてください"
const BROKEN_FORMAT: String = "このステージは読めません（%s）"
const DIALOG_SIZE: Vector2i = Vector2i(380, 140)
const PROBLEM_COLOR: Color = Color(1.0, 0.45, 0.4)
## 名前の前と後ろから取る文字（半角と全角の空白・タブ・改行）。全角の空白だけの、見えない名前にならないように。
const TRIMMED_CHARS: String = " 　\t\n\r"

var _folder: String = CustomStageStore.DEFAULT_FOLDER
var _path: String = ""
var _name_edit: LineEdit = LineEdit.new()
var _problem: Label = Label.new()


func _init() -> void:
	name = "RenameDialog"
	title = TITLE_TEXT
	ok_button_text = OK_TEXT
	cancel_button_text = CANCEL_TEXT
	size = DIALOG_SIZE
	# 名前が正しくないときは、開いたまま、わけを出す。
	dialog_hide_on_ok = false
	var box: VBoxContainer = VBoxContainer.new()
	var label: Label = Label.new()
	label.text = LABEL_FORMAT % CustomStageFile.MAX_NAME_LENGTH
	box.add_child(label)
	_name_edit.name = "NameEdit"
	_name_edit.max_length = CustomStageFile.MAX_NAME_LENGTH
	box.add_child(_name_edit)
	_problem.name = "Problem"
	_problem.add_theme_color_override(&"font_color", PROBLEM_COLOR)
	box.add_child(_problem)
	add_child(box)
	# 名前を打って Enter を押したら、そのまま決められるように。
	register_text_enter(_name_edit)
	confirmed.connect(_on_confirmed)


## folder にあるステージ entry の名前を聞く。
func ask(folder: String, entry: CustomStageStore.Entry) -> void:
	_folder = folder
	_path = entry.path
	_name_edit.text = entry.stage_name
	_problem.text = ""
	popup_centered()
	_name_edit.grab_focus()
	_name_edit.select_all()


func _on_confirmed() -> void:
	var new_name: String = _name_edit.text.lstrip(TRIMMED_CHARS).rstrip(TRIMMED_CHARS)
	if new_name.is_empty():
		_problem.text = NO_NAME
		return
	var store: CustomStageStore = CustomStageStore.new(_folder)
	# 窓を開いている間に、ファイルが変わっているかもしれないので、もう一度読む。
	var parsed: CustomStageFile.Parsed = store.read(_path)
	if not parsed.error.is_empty():
		_problem.text = BROKEN_FORMAT % parsed.error
		return
	if new_name != parsed.stage_name:
		var problem: String = store.write(_path, parsed.data, new_name)
		if not problem.is_empty():
			_problem.text = problem
			return
	hide()
	stage_renamed.emit(_path)
