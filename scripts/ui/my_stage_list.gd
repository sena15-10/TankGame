class_name MyStageList
extends ScrollContainer
## 作ったステージの一覧（MyStages）のうち、行（MyStageRow）を並べて動かす所。
## ・新しく保存したものほど上に並べる（作って、すぐ遊べるように）。読めないファイルは、最後に集める
## ・矢印キーと Tab の選択を、この画面の中だけで回す（後ろのタイトル画面のボタンへ移らないように）
## ・画面に入らない分は、キーで選ぶか、ホイールか、指でなぞって動かす

## 行の「遊ぶ」が押された。
signal play_pressed(row: MyStageRow)
## 行の「編集」が押された。
signal edit_pressed(row: MyStageRow)

const ROW_SEPARATION: int = 10
## これより短くなぞっただけなら、一覧は動かさない（ボタンを押すときの、指の小さなずれのため。px）。
const DEADZONE: int = 12

var _rows: VBoxContainer = VBoxContainer.new()


func _init() -> void:
	name = "Scroll"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll_deadzone = DEADZONE
	_rows.name = "Rows"
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override(&"separation", ROW_SEPARATION)
	add_child(_rows)


## フォルダ folder のステージを並べ直す。1つもなければ false。
## above と below は、一覧のすぐ上とすぐ下のボタン（選択を、行とつなぐため）。
func fill(folder: String, touch: bool, above: Button, below: Button) -> bool:
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var entries: Array[CustomStageStore.Entry] = CustomStageStore.new(folder).list()
	entries.sort_custom(_comes_first)
	for entry: CustomStageStore.Entry in entries:
		var row: MyStageRow = MyStageRow.new(entry)
		_rows.add_child(row)
		row.set_touch(touch)
		row.edit_pressed.connect(func() -> void: edit_pressed.emit(row))
		row.play_pressed.connect(func() -> void: play_pressed.emit(row))
		for button: Button in row.buttons():
			button.focus_entered.connect(_on_row_focused.bind(row))
	_link_focus(above, below)
	return not entries.is_empty()


## path のステージの行を選んで、見える所へ動かす。その行がなければ、いちばん上の行。選べる行がなければ false。
func select(path: String) -> bool:
	var selected: MyStageRow = null
	for row: MyStageRow in rows_with_buttons():
		if selected == null or row.entry.path == path:
			selected = row
	if selected == null:
		return false
	selected.main_button().grab_focus()
	_show_row(selected)
	return true


func set_touch(touch: bool) -> void:
	var focused: Control = get_viewport().gui_get_focus_owner()
	for child: Node in _rows.get_children():
		var row: MyStageRow = child as MyStageRow
		row.set_touch(touch)
		# 行の高さが変わるので、選んでいる行が画面の外へ出てしまわないようにする。
		if focused != null and row.is_ancestor_of(focused):
			_show_row(row)


## 選べる行（読めないファイルの行をのぞく）。
func rows_with_buttons() -> Array[MyStageRow]:
	var rows: Array[MyStageRow] = []
	for child: Node in _rows.get_children():
		var row: MyStageRow = child as MyStageRow
		if not row.buttons().is_empty():
			rows.append(row)
	return rows


static func _comes_first(a: CustomStageStore.Entry, b: CustomStageStore.Entry) -> bool:
	if a.error.is_empty() != b.error.is_empty():
		return a.error.is_empty()
	return a.modified > b.modified if a.modified != b.modified else a.file_name > b.file_name


## Tab は上から順に、上下は同じ列（「編集」か「遊ぶ」）のとなりの行へ、左右は同じ行の中で移る。
func _link_focus(above: Button, below: Button) -> void:
	var rows: Array[MyStageRow] = rows_with_buttons()
	var order: Array[Control] = [above]
	for row: MyStageRow in rows:
		order.append_array(row.buttons())
	order.append(below)
	DifficultySelect._link_focus(order)
	for i: int in rows.size():
		var buttons: Array[Button] = rows[i].buttons()
		for button: Button in buttons:
			var upper: Button = above if i == 0 else rows[i - 1].button_beside(rows[i], button)
			var lower: Button = below if i == rows.size() - 1 else rows[i + 1].button_beside(rows[i], button)
			button.focus_neighbor_top = button.get_path_to(upper)
			button.focus_neighbor_bottom = button.get_path_to(lower)
			button.focus_neighbor_left = button.get_path_to(buttons[0])
			button.focus_neighbor_right = button.get_path_to(buttons[-1])
	if not rows.is_empty():
		above.focus_neighbor_bottom = above.get_path_to(rows[0].main_button())
		below.focus_neighbor_top = below.get_path_to(rows[-1].main_button())


## キーで選んだ行が画面の外にあれば、見える所まで動かす。マウスや指で押したときは動かさない（押している間に
## ボタンが動くと、離した所がボタンの外になって、押したことにならないため）。
func _on_row_focused(row: MyStageRow) -> void:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		ensure_control_visible(row)


## 行の場所は、並べ終わってから（次のフレームから）でないと決まらないので、待ってから動かす。
func _show_row(row: MyStageRow) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(row) and row.is_inside_tree():
		ensure_control_visible(row)
