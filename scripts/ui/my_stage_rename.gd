class_name MyStageRename
extends ConfirmationDialog
## 名前を聞く窓（仕様書 8-2）。作ったステージの名前を変えるとき（一覧の行の「名前」）と、ステージ集の名前を
## 付ける・変えるときに使う。
## ・いまの名前を入れて、全部選んだ状態で開く（そのまま打てば、置きかわる）。入力欄の右に「5/20」と文字の数を出す
## ・決めるボタンか Enter で、前後の空白（全角も）を取ってから保存する
## ・名前が空のとき・保存できないときは、窓を閉じずに、わけを「！」付きの赤い字で出す
## ・開いている間は、後ろの画面を暗くする（窓がどれか、すぐ分かるように）
## ステージの名前を変えても、ファイルの名前（my_stage_01.txt）は変えない。ステージ集は、ファイルの名前でステージを覚えるため。

## ステージの名前を変えて保存できた（path は、そのステージのファイル）。
signal stage_renamed(path: String)

const TITLE_TEXT: String = "名前を変える"
const OK_TEXT: String = "変える"
const CANCEL_TEXT: String = "やめる"
const LABEL_FORMAT: String = "ステージの名前（%d 文字まで）"
const COUNT_FORMAT: String = "%d/%d"
## わけの頭に付ける印（赤い色だけに頼らずに、困りごとだと分かるように）。
const PROBLEM_MARK: String = "！"
const NO_NAME: String = "名前を入れてください"
const BROKEN_FORMAT: String = "このステージは読めません（%s）"
const DIALOG_SIZE: Vector2i = Vector2i(420, 200)
const BUTTON_SIZE: Vector2 = Vector2(120.0, 46.0)
const BUTTON_FONT_SIZE: int = 22
const TEXT_FONT_SIZE: int = 16
const PROBLEM_COLOR: Color = Color(1.0, 0.45, 0.4)
const CURTAIN_COLOR: Color = Color(0.0, 0.0, 0.0, 0.5)
## 名前の前と後ろから取る文字（半角と全角の空白・タブ・改行）。全角の空白だけの、見えない名前にならないように。
const TRIMMED_CHARS: String = " 　\t\n\r"

## 決めた名前を保存する関数（func(new_name: String) -> String）。保存できなければ、わけを返す（できたら空）。
var _save: Callable = Callable()
## 保存できて、窓を閉じたあとに呼ぶ関数（一覧の読み直しなど。窓が開いている間に、後ろの選択を動かさないように）。
var _done: Callable = Callable()
var _label: Label = Label.new()
var _name_edit: LineEdit = LineEdit.new()
var _count: Label = Label.new()
var _problem: Label = Label.new()
## 後ろを暗くする幕。はじめて開くときに、この窓の親に足す。
var _curtain: ColorRect = null


func _init() -> void:
	name = "RenameDialog"
	size = DIALOG_SIZE
	cancel_button_text = CANCEL_TEXT
	# 名前が正しくないときは、開いたまま、わけを出す。
	dialog_hide_on_ok = false
	var box: VBoxContainer = VBoxContainer.new()
	_label.add_theme_font_size_override(&"font_size", TEXT_FONT_SIZE)
	box.add_child(_label)
	var line: HBoxContainer = HBoxContainer.new()
	box.add_child(line)
	_name_edit.name = "NameEdit"
	_name_edit.max_length = CustomStageFile.MAX_NAME_LENGTH
	_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_edit.text_changed.connect(func(_text: String) -> void: _update_count())
	line.add_child(_name_edit)
	_count.name = "Count"
	_count.add_theme_font_size_override(&"font_size", TEXT_FONT_SIZE)
	line.add_child(_count)
	_problem.name = "Problem"
	_problem.add_theme_font_size_override(&"font_size", TEXT_FONT_SIZE)
	_problem.add_theme_color_override(&"font_color", PROBLEM_COLOR)
	box.add_child(_problem)
	add_child(box)
	# ボタンは、一覧のボタンと同じ大きさと見た目にする（大きさは、窓が決め直すので、窓の決まりのほうを変える）。
	add_theme_constant_override(&"buttons_min_width", int(BUTTON_SIZE.x))
	add_theme_constant_override(&"buttons_min_height", int(BUTTON_SIZE.y))
	for button: Button in [get_ok_button(), get_cancel_button()] as Array[Button]:
		button.add_theme_font_size_override(&"font_size", BUTTON_FONT_SIZE)
		StageMakerStyle.style_button(button)
	# 名前を打って Enter を押したら、そのまま決められるように。
	register_text_enter(_name_edit)
	confirmed.connect(_on_confirmed)
	visibility_changed.connect(_on_visibility_changed)


## folder にあるステージ entry の名前を聞いて、変える。
func ask(folder: String, entry: CustomStageStore.Entry) -> void:
	var path: String = entry.path
	ask_name(TITLE_TEXT, LABEL_FORMAT % CustomStageFile.MAX_NAME_LENGTH, OK_TEXT, entry.stage_name,
			func(new_name: String) -> String: return _rename_stage(folder, path, new_name),
			func() -> void: stage_renamed.emit(path))


## 名前を聞く。title_text は窓の題、label_text は入力欄の上の字、ok_text は決めるボタンの字、initial ははじめの名前。
## 決めたら save（func(new_name: String) -> String）を呼び、空が返ったら窓を閉じて、done を呼ぶ。
func ask_name(title_text: String, label_text: String, ok_text: String, initial: String, save: Callable,
		done: Callable) -> void:
	title = title_text
	_label.text = label_text
	ok_button_text = ok_text
	_save = save
	_done = done
	_name_edit.text = initial
	_problem.text = ""
	_update_count()
	if _curtain == null:
		_curtain = ColorRect.new()
		_curtain.name = "RenameCurtain"
		_curtain.color = CURTAIN_COLOR
		_curtain.hide()
		get_parent().add_child(_curtain)
		_curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	popup_centered()
	_name_edit.grab_focus()
	_name_edit.select_all()


func _on_confirmed() -> void:
	var new_name: String = _name_edit.text.lstrip(TRIMMED_CHARS).rstrip(TRIMMED_CHARS)
	var problem: String = NO_NAME if new_name.is_empty() else str(_save.call(new_name))
	if not problem.is_empty():
		_problem.text = PROBLEM_MARK + problem
		return
	hide()
	_done.call()


## path のステージの名前を new_name にして書き直す（地図や敵は変えない）。できなければ、わけを返す。
func _rename_stage(folder: String, path: String, new_name: String) -> String:
	var store: CustomStageStore = CustomStageStore.new(folder)
	# 窓を開いている間に、ファイルが変わっているかもしれないので、もう一度読む。
	var parsed: CustomStageFile.Parsed = store.read(path)
	if not parsed.error.is_empty():
		return BROKEN_FORMAT % parsed.error
	return "" if new_name == parsed.stage_name else store.write(path, parsed.data, new_name)


func _update_count() -> void:
	_count.text = COUNT_FORMAT % [_name_edit.text.length(), _name_edit.max_length]


func _on_visibility_changed() -> void:
	if _curtain != null:
		_curtain.visible = visible
