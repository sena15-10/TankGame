class_name MyStageList
extends ScrollContainer
## 作ったステージの一覧（MyStages）のうち、行（MyStageRow）を並べて動かす所。
## ・新しく保存したものほど上に並べる（作って、すぐ遊べるように）。読めないファイルは、最後に集める
## ・矢印キーと Tab の選択を、この画面の中だけで回す（後ろのタイトル画面のボタンへ移らないように）
## ・画面に入らない分は、キーで選ぶか、ホイールか、指でなぞって動かす
## ・はじめに見える分だけをすぐ作り、残りの行は1コマに1つずつ足す（ステージが多くても、開くときに止まらないように）

## 行の「遊ぶ」が押された。
signal play_pressed(row: MyStageRow)
## 行の「編集」が押された。
signal edit_pressed(row: MyStageRow)
## 行の「名前」が押された。
signal rename_pressed(row: MyStageRow)
signal delete_pressed(row: MyStageRow)
## Tab と矢印キーの順を、つなぎ直した（切りかえのボタンの ←→ を、あとからつなぎ直すため）。
signal focus_linked

const ROW_SEPARATION: int = 10
## これより短くなぞっただけなら、一覧は動かさない（ボタンを押すときの、指の小さなずれのため。px）。
const DEADZONE: int = 12
## 開いたときに、すぐ作る行の数。画面に入る数（4〜5行）より少し多くする。行を作る時間のほとんどは、日本語の字の形を
## 作る時間で、30行をまとめて作ると PC でも 0.3〜1 秒ほど止まるため、残りは分ける。
const FIRST_ROWS: int = 8

var _rows: VBoxContainer = VBoxContainer.new()
## まだ行にしていないステージ（並べる順）。
var _waiting: Array[CustomStageStore.Entry] = []
## フォルダにあるステージの全部（しぼりこむ前。並べる順）と、しぼりこみ（null なら、全部出す）。
var _entries: Array[CustomStageStore.Entry] = []
var _filter: StageFilter = null
## 一覧のすぐ上とすぐ下のボタン（選択を、行とつなぐため）。
var _above: Button = null
var _below: Button = null
## _above のさらに上のボタン（PC の、切りかえの「ステージ」）。あれば、選択の輪に入れる。
var top: Control = null
var _touch: bool = false
## 指ではじいた一覧が、まだ流れているか（前のコマから動いたか）と、前のコマの場所。
var _is_flowing: bool = false
var _last_scroll: int = 0


func _init() -> void:
	name = "Scroll"
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll_deadzone = DEADZONE
	_rows.name = "Rows"
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override(&"separation", ROW_SEPARATION)
	add_child(_rows)


func _process(_delta: float) -> void:
	_is_flowing = scroll_vertical != _last_scroll
	_last_scroll = scroll_vertical
	if not _waiting.is_empty() and is_visible_in_tree():
		_add_next_row()
		_link_focus()


## フォルダ folder のステージを並べ直す。出す行が1つもなければ false。
## above と below は、一覧のすぐ上とすぐ下のボタン。filter があれば、合うステージだけを出し、行に、入っている
## ステージ集の名前を出す。
func fill(folder: String, touch: bool, above: Button, below: Button, filter: StageFilter = null) -> bool:
	_touch = touch
	_above = above
	_below = below
	_filter = filter
	_entries = CustomStageStore.new(folder).list()
	_entries.sort_custom(_comes_first)
	return refill()


## しぼりこみが変わったときに、フォルダを読み直さずに、行を並べ直す。出す行が1つもなければ false。
func refill() -> bool:
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	_waiting = _entries.filter(func(entry: CustomStageStore.Entry) -> bool:
		return _filter == null or _filter.matches(entry))
	for i: int in mini(FIRST_ROWS, _waiting.size()):
		_add_next_row()
	_link_focus()
	return _rows.get_child_count() > 0


## フォルダにあるステージの数（しぼりこむ前）。
func total() -> int:
	return _entries.size()


## path のステージの行を選んで、見える所へ動かす。その行がなければ、いちばん上の行。選べる行がなければ false。
func select(path: String) -> bool:
	# まだ行にしていないステージなら、そこまで先に作る。
	while _waiting.any(func(entry: CustomStageStore.Entry) -> bool: return entry.path == path):
		_add_next_row()
	_link_focus()
	var selected: MyStageRow = null
	for row: MyStageRow in rows_with_buttons():
		if selected == null or row.entry.path == path:
			selected = row
	if selected == null:
		return false
	selected.main_button().grab_focus()
	_show_row(selected)
	return true


## 行の見た目を、タッチか PC に合わせる。選んでいる行が見えていたら、行の高さが変わっても見えるままにする
## （なぞって、選んでいる行からはなれた所を見ているときは、そこから動かさない）。
func set_touch(touch: bool) -> void:
	if touch == _touch:
		return
	_touch = touch
	var focused: Control = get_viewport().gui_get_focus_owner()
	var kept: MyStageRow = null
	for child: Node in _rows.get_children():
		var row: MyStageRow = child as MyStageRow
		if focused != null and row.is_ancestor_of(focused) and get_global_rect().intersects(row.get_global_rect()):
			kept = row
		row.set_touch(touch)
	# 「名前」は PC だけに出るので、選べるボタンが変わる（一覧を並べる前は、つなぐ相手がまだないので、しない）。
	if _above != null and _below != null:
		_link_focus()
	if kept != null:
		_show_row(kept)


## いちばん下まで動かす。「もどる」をキーで選んだときに呼ぶ（最後に並ぶ、読めないファイルの行には選べるボタンがなく、
## キーだけでは見えないままになるため）。
func show_end() -> void:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		scroll_vertical = ceili(get_v_scroll_bar().max_value)


## ボタンのある行（読めないファイルの行にも「消す」があるので、全部の行）。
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


func _add_next_row() -> void:
	var entry: CustomStageStore.Entry = _waiting.pop_front() as CustomStageStore.Entry
	var row: MyStageRow = MyStageRow.new(entry, _touch, _filter.label_of(entry.file_name) if _filter != null else "")
	_rows.add_child(row)
	row.edit_pressed.connect(func() -> void: edit_pressed.emit(row))
	row.play_pressed.connect(func() -> void: play_pressed.emit(row))
	row.rename_pressed.connect(func() -> void: rename_pressed.emit(row))
	row.delete_pressed.connect(func() -> void: delete_pressed.emit(row))
	for button: Button in row.buttons():
		button.focus_entered.connect(_on_row_focused.bind(row))
		button.button_down.connect(_on_button_down.bind(button))


## Tab は上から順に、上下は同じ列（「消す」「名前」「編集」「遊ぶ」）のとなりの行へ、左右は同じ行のとなりのボタンへ移る。
func _link_focus() -> void:
	var rows: Array[MyStageRow] = rows_with_buttons()
	var order: Array[Control] = [_above]
	if top != null and top.is_visible_in_tree():
		order.push_front(top)
	for row: MyStageRow in rows:
		order.append_array(row.buttons())
	order.append(_below)
	DifficultySelect._link_focus(order)
	for i: int in rows.size():
		var buttons: Array[Button] = rows[i].buttons()
		for index: int in buttons.size():
			var button: Button = buttons[index]
			var upper: Button = _above if i == 0 else rows[i - 1].button_beside(rows[i], button)
			var lower: Button = _below if i == rows.size() - 1 else rows[i + 1].button_beside(rows[i], button)
			button.focus_neighbor_top = button.get_path_to(upper)
			button.focus_neighbor_bottom = button.get_path_to(lower)
			button.focus_neighbor_left = button.get_path_to(buttons[maxi(index - 1, 0)])
			button.focus_neighbor_right = button.get_path_to(buttons[mini(index + 1, buttons.size() - 1)])
	if not rows.is_empty():
		_above.focus_neighbor_bottom = _above.get_path_to(rows[0].main_button())
		_below.focus_neighbor_top = _below.get_path_to(rows[-1].main_button())
	focus_linked.emit()


## 流れている一覧を指で止めたときは、指の下のボタンを押したことにしない（止めるつもりのタップで、ステージが始まらない
## ように）。一覧をなぞり始めたときに Godot が送る「押すのをやめる」知らせと同じものを送る。すぐに送ると、この合図の
## あとで Godot がまた「押している」にするので、少しあとにまわす。
func _on_button_down(button: Button) -> void:
	if _touch and _is_flowing:
		button.notification.call_deferred(NOTIFICATION_SCROLL_BEGIN)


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
