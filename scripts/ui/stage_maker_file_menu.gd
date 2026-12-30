class_name StageMakerFileMenu
extends MenuButton
## ステージメイクの編集画面の「メニュー」のボタン。押すと「みんなで遊ぶ（協力）」「みんなで遊ぶ（対戦）」「保存」
## 「読み込む」「ファイルに書き出す」「ファイルを読み込む」「ステージ一覧へもどる」が出る。
## 「みんなで遊ぶ」は仕様書 8-2 ではボタンだが、下の欄は画面の幅いっぱいで足す場所がないので、ここに置く
## （ここで協力か対戦かを選ぶ）。対戦プレイはまだ作っていないので、灰色の押せない項目にしておく。
## 保存と読み込みの窓（名前を聞く窓、保存したステージの一覧、PC の中のファイルを選ぶ窓）もここで持つ。
## ファイルの読み書きは CustomStageStore がする。
## 1回保存したステージは、次からは名前を聞かずに、同じファイルに上書きする（保存のたびにファイルが増えないように）。
## 「ファイルに書き出す」は、友達に渡すファイルを PC の好きな場所に作る。「ファイルを読み込む」は、もらったファイルを
## 確かめてから、保存したステージに入れて開く（壊れたファイルは入れずに、理由を出す）。
## 「元のステージを借りる」は、本編の面の写しを、まだ保存していない新しいステージとして開く（StageBorrow）。
## 保存すると名前を聞いて、自作ステージのフォルダに新しく入れる（本編のファイルは書きかえない）。

## 値はメニューの項目の id。あとから足した項目は後ろに付ける（前からある項目の値を変えないように）。
enum Item {SAVE, LOAD, EXPORT, IMPORT, BACK, PLAY_COOP, PLAY_VERSUS, BORROW}
## 保存していない変更を確かめたあとに、することの種類。
enum AfterDiscard {LOAD, IMPORT, BORROW}

## メニューから選ばれた（どうするかは編集画面が決める。保存にはステージ、もどるには確かめが要るため）。
signal item_chosen(item: Item)
## 保存できた。
signal saved(stage_name: String)
## 一覧から選んだステージを読みこめた。
signal loaded(data: StageData, stage_name: String)
## 友達に渡すファイルを書き出せた（file_name は、できたファイルの名前）。
signal exported(file_name: String)
## もらったファイルを、保存したステージに入れて読みこめた。
signal imported(data: StageData, stage_name: String)
## 本編の面を借りて、写しを開いた（stage_name は、はじめの名前。例: 「23面のアレンジ」）。
signal borrowed(data: StageData, stage_name: String)
## 保存・読み込みができなかった（message は、編集画面の下の行に出す理由）。
signal failed(message: String)

## メニューの項目。Item と同じ順番。横に書いてあるのは、同じことができるキー。
const ITEM_LABELS: Array[String] = [
	"保存　Ctrl+S", "読み込む　Ctrl+O", "ファイルに書き出す（友達に渡す）", "ファイルを読み込む（もらったファイル）",
	"ステージ一覧へもどる　Esc", "みんなで遊ぶ（協力）", "みんなで遊ぶ（対戦）　まだ作っていません",
	"元のステージを借りる（本編の面）",
]
## メニューに出す順番。みんなで遊ぶは、いちばん上に出す（作ってすぐ遊ぶ流れの、次にすることなので）。
const ITEM_ORDER: Array[Item] = [
	Item.PLAY_COOP, Item.PLAY_VERSUS, Item.BORROW, Item.SAVE, Item.LOAD, Item.EXPORT, Item.IMPORT, Item.BACK,
]
## まだ作っていないので、押せない項目。
const DISABLED_ITEMS: Array[Item] = [Item.PLAY_VERSUS]
## はじめて保存するときの名前の案。
const DEFAULT_NAME: String = "わたしのステージ"
const NO_NAME: String = "名前を入れてください"
const NOTHING_SAVED: String = "保存したステージがありません"
## 読めないファイルの、一覧での出し方（選べないので灰色）。
const BROKEN_TEXT: String = "%s　読めません: %s"
const BROKEN_COLOR: Color = Color(0.55, 0.55, 0.55)
const ENTRY_TEXT: String = "%s　（%s）"
const IMPORT_FAILED: String = "ファイルを読み込めません: %s"
## もらったファイルは正しいが、ゲームのフォルダに写しを入れられなかったとき。
const IMPORT_COPY_FAILED: String = "読み込んだステージを保存できません: %s"
const BORROW_FAILED: String = "%d面を読み込めません"
const NAME_DIALOG_SIZE: Vector2i = Vector2i(380, 110)
const LOAD_DIALOG_SIZE: Vector2i = Vector2i(560, 320)
const DISCARD_DIALOG_SIZE: Vector2i = Vector2i(420, 120)

## 自作ステージを入れておくフォルダ。確認用シーンは、本物の保存場所をよごさないよう、別のフォルダにする。
@export var folder: String = CustomStageStore.DEFAULT_FOLDER

## いま編集しているステージのファイルと名前（まだ保存していないときは空）。
var current_path: String = ""
var current_name: String = ""

## 窓（名前・書き出す場所）で聞いている間、保存・書き出しを待っているステージ。
var _pending_data: StageData = null
## 確かめの窓で「読み込む」を選んだあとに出すもの（保存したステージの一覧・ファイルを選ぶ窓・本編の面の一覧）。
var _after_discard: AfterDiscard = AfterDiscard.LOAD
## 本編の面の一覧で、選べるいちばん先の面（ask_borrow で受け取る）。
var _last_borrowable: int = 0
## 一覧に出しているファイル（ItemList の行と同じ順番）。
var _entries: Array[CustomStageStore.Entry] = []

var _name_dialog: ConfirmationDialog = null
var _name_edit: LineEdit = null
var _load_dialog: ConfirmationDialog = null
var _load_list: ItemList = null
var _discard_dialog: ConfirmationDialog = null
var _file_dialog: StageFileDialog = null
var _borrow_dialog: StageBorrowDialog = null


func _ready() -> void:
	var popup: PopupMenu = get_popup()
	for item: Item in ITEM_ORDER:
		popup.add_item(ITEM_LABELS[item], item)
		popup.set_item_disabled(popup.get_item_index(item), DISABLED_ITEMS.has(item))
	popup.id_pressed.connect(func(id: int) -> void: item_chosen.emit(id as Item))
	_make_name_dialog()
	_make_load_dialog()
	_discard_dialog = _make_dialog("DiscardDialog", "読み込む", "読み込む", DISCARD_DIALOG_SIZE)
	_discard_dialog.dialog_text = "保存していない変更は消えます。\nほかのステージを読み込みますか？"
	_discard_dialog.cancel_button_text = "つづける"
	_discard_dialog.confirmed.connect(_on_discard_confirmed)
	_file_dialog = StageFileDialog.new()
	_file_dialog.name = "FileDialog"
	add_child(_file_dialog)
	_file_dialog.export_chosen.connect(export_to_path)
	_file_dialog.import_chosen.connect(import_from_path)
	_borrow_dialog = StageBorrowDialog.new()
	add_child(_borrow_dialog)
	_borrow_dialog.stage_chosen.connect(borrow_stage)


## 窓（名前・一覧・確かめ・ファイルを選ぶ）のどれかが出ているか。出ている間は、編集の操作をしない。
func is_dialog_open() -> bool:
	return (_name_dialog.visible or _load_dialog.visible or _discard_dialog.visible or _file_dialog.is_asking
			or _borrow_dialog.visible)


## data を保存する。はじめての保存なら名前を聞き、2回目からは同じファイルに上書きする。
func save(data: StageData) -> void:
	if current_path.is_empty():
		_pending_data = data
		_name_edit.text = DEFAULT_NAME if current_name.is_empty() else current_name
		_name_dialog.popup_centered()
		_name_edit.grab_focus()
		_name_edit.select_all()
	else:
		_write(current_path, data, current_name)


## 保存したステージの一覧を出す。unsaved（保存していない変更がある）なら、先に確かめる。
func ask_load(unsaved: bool) -> void:
	_ask_discard(unsaved, AfterDiscard.LOAD)


## もらったファイルを選ぶ窓を出す。unsaved（保存していない変更がある）なら、先に確かめる。
func ask_import(unsaved: bool) -> void:
	_ask_discard(unsaved, AfterDiscard.IMPORT)


## 本編の面の一覧を出す（last_stage の面まで選べる）。unsaved（保存していない変更がある）なら、先に確かめる。
func ask_borrow(unsaved: bool, last_stage: int) -> void:
	_last_borrowable = last_stage
	_ask_discard(unsaved, AfterDiscard.BORROW)


## 本編の stage_number 面の写しを、まだ保存していない新しいステージとして開く。
## 保存先は決めないでおく（次の保存で名前を聞いて、新しいファイルにする。元の面も、開いていた自作ステージも上書きしない）。
func borrow_stage(stage_number: int) -> void:
	var data: StageData = StageBorrow.make_copy(stage_number)
	if data == null:
		failed.emit(BORROW_FAILED % stage_number)
		return
	current_path = ""
	current_name = StageBorrow.copy_name(stage_number)
	borrowed.emit(data, current_name)


## 本編の面の一覧の窓（確認用シーンのため）。
func borrow_dialog() -> StageBorrowDialog:
	return _borrow_dialog


## data を友達に渡すファイルにする。場所と名前は、ファイルを選ぶ窓で聞く。
func ask_export(data: StageData) -> void:
	_pending_data = data
	_file_dialog.ask_export(CustomStageStore.suggest_file_name(_export_name()))


## 窓で選ばれた場所 path に書き出す。
func export_to_path(path: String) -> void:
	if _pending_data == null:
		return
	var problem: String = CustomStageStore.export_to(path, _pending_data, _export_name())
	_pending_data = null
	if problem.is_empty():
		exported.emit(CustomStageStore.with_extension(path).get_file())
	else:
		failed.emit(problem)


## 窓で選ばれたファイル path（もらったファイル）を確かめて、保存したステージに入れて開く。
func import_from_path(path: String) -> void:
	var result: CustomStageStore.Imported = CustomStageStore.new(folder).import_from(path)
	if not result.error.is_empty():
		var message: String = IMPORT_COPY_FAILED if result.copy_failed else IMPORT_FAILED
		failed.emit(message % result.error)
		return
	# これからの保存（Ctrl+S）は、もらったファイルではなく、入れた写しのほうに上書きする。
	current_path = result.path
	current_name = result.stage_name
	imported.emit(result.data, result.stage_name)


## 保存したステージの一覧を出す。読めないファイルは、灰色で選べないようにして、理由を出す。
func open_load_list() -> void:
	_entries = CustomStageStore.new(folder).list()
	if _entries.is_empty():
		failed.emit(NOTHING_SAVED)
		return
	_load_list.clear()
	var first_ok: int = -1
	for index: int in _entries.size():
		var entry: CustomStageStore.Entry = _entries[index]
		if entry.error.is_empty():
			_load_list.add_item(ENTRY_TEXT % [entry.stage_name, CustomStageStore.format_time(entry.modified)])
			if first_ok < 0:
				first_ok = index
		else:
			_load_list.add_item(BROKEN_TEXT % [entry.file_name, entry.error])
			_load_list.set_item_disabled(index, true)
			_load_list.set_item_custom_fg_color(index, BROKEN_COLOR)
	if first_ok >= 0:
		_load_list.select(first_ok)
	_load_dialog.get_ok_button().disabled = first_ok < 0
	_load_dialog.popup_centered()
	_load_list.grab_focus()


## 一覧で選んでいる行のステージを読みこむ。
func load_selected() -> void:
	var selected: PackedInt32Array = _load_list.get_selected_items()
	if selected.is_empty() or _load_list.is_item_disabled(selected[0]):
		return
	_load_dialog.hide()
	var entry: CustomStageStore.Entry = _entries[selected[0]]
	# 一覧を出してから読みこむまでに、ファイルが変わっているかもしれないので、もう一度読む。
	load_path(entry.path)


## path のステージを読みこむ（保存したステージの一覧と、タイトルのステージ一覧の「編集」で選んだもの）。
func load_path(path: String) -> void:
	var parsed: CustomStageFile.Parsed = CustomStageStore.new(folder).read(path)
	if not parsed.error.is_empty():
		failed.emit(BROKEN_TEXT % [path.get_file(), parsed.error])
		return
	current_path = path
	current_name = parsed.stage_name
	loaded.emit(parsed.data, parsed.stage_name)


func _ask_discard(unsaved: bool, after: AfterDiscard) -> void:
	_after_discard = after
	if unsaved:
		_discard_dialog.popup_centered()
		# Enter をうっかり押しても消えないよう、はじめは「つづける」を選んでおく。
		_discard_dialog.get_cancel_button().grab_focus()
	else:
		_on_discard_confirmed()


func _on_discard_confirmed() -> void:
	match _after_discard:
		AfterDiscard.IMPORT:
			_file_dialog.ask_import()
		AfterDiscard.BORROW:
			_borrow_dialog.open(_last_borrowable)
		_:
			open_load_list()


## 書き出すファイルに書く名前。まだ保存していない（名前のない）ステージは、はじめての保存と同じ名前の案にする。
func _export_name() -> String:
	return DEFAULT_NAME if current_name.is_empty() else current_name


func _on_name_confirmed() -> void:
	var stage_name: String = _name_edit.text.strip_edges()
	if stage_name.is_empty():
		failed.emit(NO_NAME)
		return
	var store: CustomStageStore = CustomStageStore.new(folder)
	_write(store.next_path(), _pending_data, stage_name)
	_pending_data = null


func _write(path: String, data: StageData, stage_name: String) -> void:
	var problem: String = CustomStageStore.new(folder).write(path, data, stage_name)
	if not problem.is_empty():
		failed.emit(problem)
		return
	current_path = path
	current_name = stage_name
	saved.emit(stage_name)


func _make_name_dialog() -> void:
	_name_dialog = _make_dialog("NameDialog", "保存", "保存", NAME_DIALOG_SIZE)
	var box: VBoxContainer = VBoxContainer.new()
	var label: Label = Label.new()
	label.text = "ステージの名前（%d 文字まで）" % CustomStageFile.MAX_NAME_LENGTH
	box.add_child(label)
	_name_edit = LineEdit.new()
	_name_edit.name = "NameEdit"
	_name_edit.max_length = CustomStageFile.MAX_NAME_LENGTH
	box.add_child(_name_edit)
	_name_dialog.add_child(box)
	# 名前を打って Enter を押したら、そのまま保存できるように。
	_name_dialog.register_text_enter(_name_edit)
	_name_dialog.confirmed.connect(_on_name_confirmed)


func _make_load_dialog() -> void:
	_load_dialog = _make_dialog("LoadDialog", "読み込む", "開く", LOAD_DIALOG_SIZE)
	_load_list = ItemList.new()
	_load_list.name = "StageList"
	_load_dialog.add_child(_load_list)
	_load_dialog.confirmed.connect(load_selected)
	# 行をダブルクリック（または Enter）でも開けるように。
	_load_list.item_activated.connect(func(_index: int) -> void: load_selected())


func _make_dialog(dialog_name: String, title_text: String, ok_text: String, dialog_size: Vector2i) -> ConfirmationDialog:
	var dialog: ConfirmationDialog = ConfirmationDialog.new()
	dialog.name = dialog_name
	dialog.title = title_text
	dialog.ok_button_text = ok_text
	dialog.cancel_button_text = "やめる"
	dialog.size = dialog_size
	add_child(dialog)
	return dialog
