class_name StageBorrowDialog
extends ConfirmationDialog
## ステージメイクの「元のステージを借りる」で出す、本編の面の一覧の窓。選んで「借りる」を押すと stage_chosen を出す。
## 本編で着いたことのある面だけを選べる（まだ見ていない面の地形や敵を、ここで先に見てしまわないように）。
## まだ着いていない面は、灰色の「？？？」にして選べなくする（全部で何面あるかは分かるように、行は残す）。

## 借りる面が選ばれた。
signal stage_chosen(stage_number: int)

const DIALOG_TITLE: String = "元のステージを借りる"
const OK_TEXT: String = "借りる"
const DIALOG_SIZE: Vector2i = Vector2i(420, 380)
const NOTE_TEXT: String = "本編の面を写して、自分のステージとして直せます。\n元の面は変わりません。"
## 一覧の1行。例: 「23面　敵 6 台」
const ENTRY_TEXT: String = "%d面　敵 %d 台"
const LOCKED_TEXT: String = "%d面　？？？（まだ着いていません）"
const LOCKED_COLOR: Color = Color(0.55, 0.55, 0.55)

var _list: ItemList = null


func _init() -> void:
	name = "BorrowDialog"
	title = DIALOG_TITLE
	ok_button_text = OK_TEXT
	cancel_button_text = "やめる"
	size = DIALOG_SIZE
	var box: VBoxContainer = VBoxContainer.new()
	var note: Label = Label.new()
	note.text = NOTE_TEXT
	box.add_child(note)
	_list = ItemList.new()
	_list.name = "StageList"
	_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_list)
	add_child(box)
	confirmed.connect(choose_selected)
	# 行をダブルクリック（または Enter）でも借りられるように。
	_list.item_activated.connect(func(_index: int) -> void: choose_selected())


## 一覧を作り直して開く。last_stage までの面を選べる（それより先は「？？？」）。
## 選んでおく行は、選べるうちでいちばん先の面（いま遊んでいる面のあたりを、すぐ借りられるように）。
func open(last_stage: int) -> void:
	_list.clear()
	var count: int = StageLoader.count_stages()
	for stage: int in range(GameStart.FIRST_STAGE, count + 1):
		var index: int = stage - GameStart.FIRST_STAGE
		if stage <= last_stage:
			_list.add_item(ENTRY_TEXT % [stage, _enemy_count(stage)])
		else:
			_list.add_item(LOCKED_TEXT % stage)
			_list.set_item_disabled(index, true)
			_list.set_item_custom_fg_color(index, LOCKED_COLOR)
	var last_index: int = mini(last_stage, count) - GameStart.FIRST_STAGE
	if last_index >= 0:
		_list.select(last_index)
	get_ok_button().disabled = last_index < 0
	popup_centered()
	_list.grab_focus()
	# 一覧の大きさは窓を出したあとで決まるので、選んだ行が見える所までの送りは、そのあとにする。
	_list.ensure_current_is_visible.call_deferred()


## 一覧で選んでいる面を、借りる面として知らせる。
func choose_selected() -> void:
	var selected: PackedInt32Array = _list.get_selected_items()
	if selected.is_empty() or _list.is_item_disabled(selected[0]):
		return
	hide()
	stage_chosen.emit(selected[0] + GameStart.FIRST_STAGE)


## 一覧の行の数と、index 行目を選べるか（確認用シーンのため）。
func item_count() -> int:
	return _list.item_count


func is_item_locked(index: int) -> bool:
	return _list.is_item_disabled(index)


## index 行目を選ぶ（確認用シーンのため）。
func select_item(index: int) -> void:
	_list.select(index)


static func _enemy_count(stage: int) -> int:
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(stage), StageBorrow.DIFFICULTY)
	return data.enemy_cells.size() if data != null else 0
