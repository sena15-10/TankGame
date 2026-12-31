class_name MyStageSetPage
extends VBoxContainer
## ステージ集の一覧（仕様書 8-2「ステージ集」）。作ったステージの一覧の画面（MyStages）の「ステージ集」の切りかえで出す。
## PC だけ。上から「＋ 新しいステージ集」と、ステージ集の行（MyStageSetRow）。
## ・新しく変えたものほど上に並べる。読めないファイルは、最後に集める
## ・「＋ 新しいステージ集」は、名前を聞いてからファイルを作り、作る画面を開く
## ・行の「名前」で名前を変え、「編集」で作る画面を開き、「遊ぶ」で遊ぶ流れ（MyStageSetPlay）を始める

## 行の「編集」が押された・新しく作った（path は、ステージ集のファイル）。
signal edit_selected(path: String)
## 行の「遊ぶ」が押された。
signal play_pressed(row: MyStageSetRow)
## Tab と矢印キーの順を、つなぎ直した（切りかえのボタンの ←→ を、あとからつなぎ直すため）。
signal focus_linked

const NEW_TEXT: String = "＋ 新しいステージ集"
const NEW_TITLE: String = "新しいステージ集"
const NEW_OK_TEXT: String = "作る"
const NEW_NAME: String = "わたしのステージ集"
const NAME_LABEL_FORMAT: String = "ステージ集の名前（%d 文字まで）"
const EMPTY_TEXT: String = "ステージ集は、まだありません。\n「＋ 新しいステージ集」で、作ったステージをならべて、つづけて遊べます"
const ROW_SEPARATION: int = 10

## ステージ集のフォルダ・作ったステージのフォルダ・記録のファイル。確認用シーンでは、本物を使わないよう別の場所にする。
var set_folder: String = StageSetStore.DEFAULT_FOLDER
var stage_folder: String = CustomStageStore.DEFAULT_FOLDER
var record_path: String = StageSetRecord.DEFAULT_PATH
## 名前を聞く窓（MyStages のものを借りる）。
var rename: MyStageRename = null

var new_button: Button = null
var _empty_label: Label = null
var _scroll: ScrollContainer = ScrollContainer.new()
var _rows: VBoxContainer = VBoxContainer.new()
## 一覧のすぐ上（切りかえ）とすぐ下（「もどる」）のボタン。
var _above: Control = null
var _below: Control = null


func _init() -> void:
	name = "SetPage"
	visible = false
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override(&"separation", MyStages.SEPARATION)
	new_button = MyStageSetUi.make_button("NewSetButton", NEW_TEXT, MyStages.NEW_BUTTON_SIZE)
	new_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	new_button.pressed.connect(_ask_new)
	add_child(new_button)
	_empty_label = MyStageSetUi.make_label(EMPTY_TEXT, MyStages.EMPTY_FONT_SIZE, MyStages.HINT_COLOR)
	_empty_label.name = "EmptyLabel"
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_empty_label)
	_scroll.name = "SetScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override(&"separation", ROW_SEPARATION)
	_scroll.add_child(_rows)
	add_child(_scroll)


## 一覧を読み直して出す。selected_path のステージ集があれば、それを選んでおく（なければ「＋ 新しいステージ集」）。
## above と below は、一覧のすぐ上とすぐ下のボタン。
func open(selected_path: String, above: Control, below: Control) -> void:
	_above = above
	_below = below
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var entries: Array[StageSetStore.Entry] = StageSetStore.new(set_folder).list()
	entries.sort_custom(_comes_first)
	var stages: Dictionary[String, CustomStageStore.Entry] = StageSetCheck.index_stages(stage_folder)
	var record: StageSetRecord = StageSetRecord.new(record_path)
	var selected: MyStageSetRow = null
	for entry: StageSetStore.Entry in entries:
		var row: MyStageSetRow = MyStageSetRow.new(entry, stages, record)
		_rows.add_child(row)
		row.rename_pressed.connect(_ask_rename.bind(row))
		row.edit_pressed.connect(func() -> void: edit_selected.emit(row.entry.path))
		row.play_pressed.connect(func() -> void: play_pressed.emit(row))
		for button: Button in row.buttons():
			button.focus_entered.connect(_scroll.ensure_control_visible.bind(row))
		if entry.path == selected_path and row.main_button() != null:
			selected = row
	_scroll.visible = not entries.is_empty()
	_empty_label.visible = entries.is_empty()
	show()
	_link_focus()
	(selected.main_button() if selected != null else new_button).grab_focus()


## 選べる行（読めないファイルの行をのぞく）。
func rows_with_buttons() -> Array[MyStageSetRow]:
	var rows: Array[MyStageSetRow] = []
	for child: Node in _rows.get_children():
		if not (child as MyStageSetRow).buttons().is_empty():
			rows.append(child as MyStageSetRow)
	return rows


func row_for(path: String) -> MyStageSetRow:
	for row: MyStageSetRow in rows_with_buttons():
		if row.entry.path == path:
			return row
	return null


static func _comes_first(a: StageSetStore.Entry, b: StageSetStore.Entry) -> bool:
	if (a.stage_set != null) != (b.stage_set != null):
		return a.stage_set != null
	return a.modified > b.modified if a.modified != b.modified else a.file_name > b.file_name


## Tab と上下は上から順に、左右は同じ行のとなりのボタンへ移る（MyStageList と同じ動き）。
func _link_focus() -> void:
	var rows: Array[MyStageSetRow] = rows_with_buttons()
	var order: Array[Control] = [_above, new_button]
	for row: MyStageSetRow in rows:
		order.append_array(row.buttons())
	order.append(_below)
	DifficultySelect._link_focus(order)
	for i: int in rows.size():
		var buttons: Array[Button] = rows[i].buttons()
		for index: int in buttons.size():
			var button: Button = buttons[index]
			var upper: Control = new_button if i == 0 else _same_column(rows[i - 1], rows[i], button)
			var lower: Control = _below if i == rows.size() - 1 else _same_column(rows[i + 1], rows[i], button)
			button.focus_neighbor_top = button.get_path_to(upper)
			button.focus_neighbor_bottom = button.get_path_to(lower)
			button.focus_neighbor_left = button.get_path_to(buttons[maxi(index - 1, 0)])
			button.focus_neighbor_right = button.get_path_to(buttons[mini(index + 1, buttons.size() - 1)])
	if not rows.is_empty():
		new_button.focus_neighbor_bottom = new_button.get_path_to(rows[0].main_button())
		_below.focus_neighbor_top = _below.get_path_to(rows[-1].main_button())
	focus_linked.emit()


## となりの行 other の button と同じ列のボタン（「遊ぶ」が押せない行では「編集」）。
func _same_column(row: MyStageSetRow, other: MyStageSetRow, button: Button) -> Button:
	if button == other.rename_button:
		return row.rename_button
	return row.main_button() if button == other.main_button() else row.edit_button


func _ask_new() -> void:
	var store: StageSetStore = StageSetStore.new(set_folder)
	var path: String = store.next_path()
	rename.ask_name(NEW_TITLE, NAME_LABEL_FORMAT % StageSet.MAX_NAME_LENGTH, NEW_OK_TEXT, NEW_NAME,
			func(new_name: String) -> String:
				var stage_set: StageSet = StageSet.new()
				stage_set.set_name = new_name
				return store.write(path, stage_set),
			func() -> void: edit_selected.emit(path))


func _ask_rename(row: MyStageSetRow) -> void:
	var store: StageSetStore = StageSetStore.new(set_folder)
	var path: String = row.entry.path
	rename.ask_name(MyStageRename.TITLE_TEXT, NAME_LABEL_FORMAT % StageSet.MAX_NAME_LENGTH, MyStageRename.OK_TEXT,
			row.entry.stage_set.set_name, func(new_name: String) -> String: return rename_set(store, path, new_name),
			func() -> void: open(path, _above, _below))


## path のステージ集の名前を new_name にして書き直す（作る画面の「名前」も使う）。できなければ、わけを返す。
static func rename_set(store: StageSetStore, path: String, new_name: String) -> String:
	# 窓を開いている間に、ファイルが変わっているかもしれないので、もう一度読む。
	var parsed: StageSet.Parsed = store.read(path)
	if parsed.stage_set == null:
		return MyStageRename.BROKEN_FORMAT % parsed.error
	if new_name == parsed.stage_set.set_name:
		return ""
	parsed.stage_set.set_name = new_name
	return store.write(path, parsed.stage_set)
