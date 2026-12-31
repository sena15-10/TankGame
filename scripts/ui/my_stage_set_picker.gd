class_name MyStageSetPicker
extends ConfirmationDialog
## 「面を入れる」の窓（仕様書 8-2「ステージ集」）。作ったステージの一覧から選んで、ステージ集のいちばん後ろに入れる。
## 編集画面の「読み込む」の窓と同じ作り（一覧＋ボタン2つ）。
## ・新しく保存したステージほど上。「入れる」・Enter・ダブルクリックで入れる。入れても閉じない（続けて入れられる）
## ・もう入っているステージ、まだ遊べないステージ、読めないファイルは、うすい字にして、選べなくする
## 　（同じステージは、1つのステージ集に1回だけ）
## ・上の段（StageFilterBar）で、ステージ集と名前でしぼりこめる（ステージが多くても、入れたいものを見つけやすいように）

## file_name のステージが選ばれた。
signal stage_picked(file_name: String)

const TITLE_TEXT: String = "面を入れる"
const OK_TEXT: String = "入れる"
const CLOSE_TEXT: String = "閉じる"
const ITEM_FORMAT: String = "%s　%s"
const ADDED_FORMAT: String = "%s（入っています）"
const NOT_PLAYABLE_FORMAT: String = "%s（まだ遊べません）"
const BROKEN_FORMAT: String = "%s（読めません）"
const EMPTY_TEXT: String = "（あてはまるステージがありません）"
const DIALOG_SIZE: Vector2i = Vector2i(560, 380)
const FONT_SIZE: int = 16
const SEPARATION: int = 8

var filter_bar: StageFilterBar = StageFilterBar.new()
var _list: ItemList = ItemList.new()
## 開いている間の、ステージ集と、作ったステージ（しぼりこみが変わったら、並べ直すため）。
var _stage_set: StageSet = null
var _stages: Dictionary[String, CustomStageStore.Entry] = {}
var _set_folder: String = StageSetStore.DEFAULT_FOLDER
## 一覧の行と同じ順番の、ステージのファイル名。
var _files: Array[String] = []


func _init() -> void:
	name = "PickerDialog"
	title = TITLE_TEXT
	ok_button_text = OK_TEXT
	cancel_button_text = CLOSE_TEXT
	size = DIALOG_SIZE
	# 続けて入れられるよう、入れても閉じない。
	dialog_hide_on_ok = false
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override(&"separation", SEPARATION)
	add_child(box)
	filter_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	filter_bar.filter_changed.connect(_fill)
	box.add_child(filter_bar)
	_list.name = "StageList"
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list.add_theme_font_size_override(&"font_size", FONT_SIZE)
	box.add_child(_list)
	MyStageSetUi.style_dialog_buttons(self, MyStageRename.BUTTON_SIZE)
	confirmed.connect(_pick)
	_list.item_activated.connect(func(_index: int) -> void: _pick())


## 入れられるステージが1つでもあるか（なければ、窓を開かない）。
static func has_choice(stage_set: StageSet, stages: Dictionary[String, CustomStageStore.Entry]) -> bool:
	for entry: CustomStageStore.Entry in stages.values():
		if _can_add(stage_set, entry):
			return true
	return false


## 窓を開く。stage_set に、もう入っているステージは選べなくする。set_folder は、しぼりこみに出すステージ集のフォルダ。
## しぼりこみは、開くたびに「すべてのステージ」にもどす。
func ask(stage_set: StageSet, stages: Dictionary[String, CustomStageStore.Entry],
		set_folder: String = StageSetStore.DEFAULT_FOLDER) -> void:
	_stage_set = stage_set
	_stages = stages
	_set_folder = set_folder
	filter_bar.reset()
	filter_bar.refresh(set_folder)
	_fill()
	popup_centered()
	_list.grab_focus()


## しぼりこみに合うステージを、並べ直す。
func _fill() -> void:
	var entries: Array[CustomStageStore.Entry] = []
	entries.assign(_stages.values())
	entries.sort_custom(MyStageList._comes_first)
	_list.clear()
	_files.clear()
	for entry: CustomStageStore.Entry in entries:
		if not filter_bar.filter.matches(entry):
			continue
		var can_add: bool = _can_add(_stage_set, entry)
		_list.add_item(_item_text(_stage_set, entry), null, can_add)
		_list.set_item_disabled(_list.item_count - 1, not can_add)
		_files.append(entry.file_name)
	if _files.is_empty():
		_list.add_item(EMPTY_TEXT, null, false)
		_list.set_item_disabled(0, true)
	_select_next(0)


## 入れた行を「（入っています）」にして、次の入れられる行を選ぶ。
func mark_added(file_name: String) -> void:
	var index: int = _files.find(file_name)
	if index < 0:
		return
	_list.set_item_text(index, ADDED_FORMAT % _list.get_item_text(index).get_slice("　", 0))
	_list.set_item_disabled(index, true)
	_list.set_item_selectable(index, false)
	_select_next(index)
	# 入れたステージが、「どこにも入っていない」などのしぼりこみに、すぐ合うように読み直す。
	filter_bar.filter.read_sets(_set_folder)


func _pick() -> void:
	var selected: PackedInt32Array = _list.get_selected_items()
	if not selected.is_empty() and not _list.is_item_disabled(selected[0]):
		stage_picked.emit(_files[selected[0]])


## from から下（なければ上）の、入れられる行を選ぶ。なければ「入れる」を押せなくする。
func _select_next(from: int) -> void:
	_list.deselect_all()
	var order: Array = range(from, _list.item_count) + range(0, from)
	for index: int in order:
		if not _list.is_item_disabled(index):
			_list.select(index)
			_list.ensure_current_is_visible()
			get_ok_button().disabled = false
			return
	get_ok_button().disabled = true


static func _can_add(stage_set: StageSet, entry: CustomStageStore.Entry) -> bool:
	return entry.error.is_empty() and StageEditProblem.for_play(entry.data).is_empty() \
			and not stage_set.has_stage(entry.file_name)


func _item_text(stage_set: StageSet, entry: CustomStageStore.Entry) -> String:
	if not entry.error.is_empty():
		return BROKEN_FORMAT % entry.file_name
	if not StageEditProblem.for_play(entry.data).is_empty():
		return NOT_PLAYABLE_FORMAT % entry.stage_name
	if stage_set.has_stage(entry.file_name):
		return ADDED_FORMAT % entry.stage_name
	return ITEM_FORMAT % [entry.stage_name, CustomStageStore.format_time(entry.modified)]
