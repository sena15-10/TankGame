class_name MyStageSetEditor
extends Control
## ステージ集を作る画面（仕様書 8-2「ステージ集」）。ステージ集の一覧の「編集」と「＋ 新しいステージ集」で、上に重ねて出す。
## 部品の並べ方とキーのつなぎ方は MyStageSetEditorView が受け持つ。
## ・変えたら、すぐ保存する（保存ボタンはない）。保存できなかったら、知らせの行にわけを出す
## ・はし（いちばん上の面・+0・残機 1 など）でボタンを押したら、変えずに、知らせの行でわけを出す
## ・面を入れる・外す・入れかえると、「全部クリア」の印を消し、着いた面を直す（StageSetRecord）
## ・行で Enter を押すと下の列へ、下の列で ↑ を押すと選んでいた行へもどる。Esc は、どこでも「ステージ集の一覧へ」
## ・「記録を見る」に切りかえると、面の行の2行目が、遊んだ回数とやられた回数に変わる（MyStageSetStats）
## 字と知らせの文は MyStageSetTexts、数を変える所は MyStageSetEdits が受け持つ。

## 閉じた（path は、いま作っていたステージ集。消したときは空）。
signal closed(path: String)
## 「遊ぶ」が押された（遊べるときだけ）。
signal play_pressed(path: String)
## 「＋ 新しく作る」か「編集」が押された（stage_path が空なら新しく作る。空でなければ、そのステージを直す）。
signal make_selected(set_path: String, stage_path: String)

## ステージ集のフォルダ・作ったステージのフォルダ・記録のファイル（確認用シーンでは、別の場所にする）。
var set_folder: String = StageSetStore.DEFAULT_FOLDER
var stage_folder: String = CustomStageStore.DEFAULT_FOLDER
var record_path: String = StageSetRecord.DEFAULT_PATH
## 名前を聞く窓と、えらぶ窓（MyStages のものを借りる）。
var rename: MyStageRename = null
var choice: MyChoiceDialog = null

var _path: String = ""
var _stage_set: StageSet = StageSet.new()
var _stages: Dictionary[String, CustomStageStore.Entry] = {}
var _group: ButtonGroup = ButtonGroup.new()
var _view: MyStageSetEditorView = MyStageSetEditorView.new()
var _picker: MyStageSetPicker = MyStageSetPicker.new()


func _init() -> void:
	name = "SetEditor"
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	add_child(_view)
	_view.back_button.pressed.connect(close)
	_view.rename_button.pressed.connect(_ask_rename)
	_view.delete_button.pressed.connect(_ask_delete)
	_view.play_button.pressed.connect(_play)
	_view.lives_minus.pressed.connect(_change_lives.bind(-1))
	_view.lives_plus.pressed.connect(_change_lives.bind(1))
	_view.modes.mode_changed.connect(_on_mode_changed)
	_view.bar.move_pressed.connect(_move)
	_view.bar.bonus_pressed.connect(_change_bonus)
	_view.bar.remove_pressed.connect(_remove)
	_view.bar.add_pressed.connect(_ask_add)
	_view.bar.clear_pressed.connect(_ask_clear)
	_view.bar.edit_pressed.connect(_edit)
	_view.make_button.pressed.connect(_make)
	_picker.stage_picked.connect(_add)
	add_child(_picker)


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if visible and key_event != null and key_event.pressed and not key_event.echo \
			and key_event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


## path のステージ集を開く。select_file の面があれば、それを選んでおく。added なら、それを入れたことを知らせる
## （ステージ集の画面から作ったステージの、編集画面からもどったとき）。
func open(path: String, select_file: String = "", added: bool = false) -> void:
	_path = path
	var parsed: StageSet.Parsed = StageSetStore.new(set_folder).read(path)
	_stage_set = parsed.stage_set if parsed.stage_set != null else StageSet.new()
	_stages = StageSetCheck.index_stages(stage_folder)
	for child: Node in _view.rows.get_children():
		_view.rows.remove_child(child)
		child.queue_free()
	for file_name: String in _stage_set.stage_files:
		_add_row(file_name)
	show()
	_view.modes.set_mode(false)
	_view.bar.set_stats_mode(false)
	_view.make_button.show()
	var select: int = maxi(_stage_set.stage_files.find(select_file), 0)
	var added_name: String = _stages[select_file].stage_name if added and _stages.has(select_file) else ""
	_refresh(select, MyStageSetTexts.ADDED_NOTICE_FORMAT % added_name if added else MyStageSetTexts.SAVED_NOTICE)
	(_selected_row() if _stage_set.stage_count() > 0 else _view.bar.add_button).grab_focus()


func close() -> void:
	_picker.hide()
	hide()
	closed.emit(_path)


## 選んでいる面（0 から）。面がなければ -1。
func selected_index() -> int:
	var pressed: BaseButton = _group.get_pressed_button()
	return pressed.get_index() if pressed != null else -1


func _selected_row() -> MyStageSetStageRow:
	return _group.get_pressed_button() as MyStageSetStageRow


func _add_row(file_name: String) -> MyStageSetStageRow:
	var row: MyStageSetStageRow = MyStageSetStageRow.new(file_name, _stages.get(file_name), _group)
	_view.rows.add_child(row)
	# キーで選んだ行を「選んでいる面」にする。Enter（かクリック）で、下の列へ移る。
	row.focus_entered.connect(func() -> void:
		row.button_pressed = true
		_view.scroll.ensure_control_visible(row)
		_show_selected())
	row.pressed.connect(func() -> void:
		row.button_pressed = true
		_view.bar.buttons()[0].grab_focus())
	return row


## 行の番号と字・上の段・下の列を、いまのステージ集に合わせ直す。select は選ぶ面（0 から）、notice は知らせの行の字。
func _refresh(select: int, notice: String) -> void:
	var count: int = _stage_set.stage_count()
	var stats: bool = _view.modes.shows_stats()
	var record: StageSetRecord = _record()
	var set_file: String = _path.get_file()
	var worst: int = MyStageSetStats.worst_index(_stage_set, record, set_file) if stats else -1
	for index: int in count:
		var row: MyStageSetStageRow = _view.rows.get_child(index) as MyStageSetStageRow
		var file_name: String = _stage_set.stage_files[index]
		row.set_stage(index + 1, MyStageSetStats.detail(record.tries(set_file, file_name), record.losses(set_file, file_name),
				index == worst) if stats else MyStageSetTexts.stage_detail(_stage_set, index))
	if count > 0:
		(_view.rows.get_child(clampi(select, 0, count - 1)) as MyStageSetStageRow).button_pressed = true
	_view.name_label.text = _stage_set.set_name
	_view.lives_value.text = str(_stage_set.start_lives)
	_view.caption.text = MyStageSetStats.CAPTION if stats else MyStageSetTexts.CAPTION_FORMAT % count
	_view.scroll.visible = count > 0
	_view.empty_label.visible = count == 0
	# 「記録を見る」で、ほかに知らせがないときは、残機をふやす所のおすすめを出す。
	var is_plain: bool = notice == MyStageSetTexts.SAVED_NOTICE and worst >= 0
	_view.notice.text = MyStageSetStats.hint(worst) if is_plain else notice
	_view.link_focus()
	_show_selected()


func _show_selected() -> void:
	var index: int = selected_index()
	_view.bar.show_stage(index + 1, _stage_set.bonuses[index] if index >= 0 else 0)
	# 下の列で ↑ を押すと、選んでいる面の行へもどる。
	var bar: Array[Control] = []
	bar.assign(_view.bar.buttons())
	MyStageSetEdits.link_line(bar, _selected_row() if index >= 0 else _view.lives_minus, bar[0])


## 変えたステージ集を保存して、画面を合わせ直す。保存できなければ、知らせの行にわけを出す（画面の中の変更は残す）。
func _save(select: int, notice: String) -> void:
	var problem: String = StageSetStore.new(set_folder).write(_path, _stage_set)
	_refresh(select, notice if problem.is_empty() else MyStageSetUi.PROBLEM_MARK + problem)


func _record() -> StageSetRecord:
	return StageSetRecord.new(record_path)


func _change_lives(step: int) -> void:
	var lives: int = _stage_set.start_lives + step
	if lives < StageSet.MIN_START_LIVES or lives > StageSet.MAX_START_LIVES:
		_view.notice.text = MyStageSetTexts.LIVES_RANGE_NOTICE
		return
	_stage_set.start_lives = lives
	_save(selected_index(), MyStageSetTexts.SAVED_NOTICE)


func _change_bonus(step: int) -> void:
	var index: int = selected_index()
	var notice: String = MyStageSetEdits.change_bonus(_stage_set, index, step)
	if notice.is_empty():
		_save(index, MyStageSetTexts.SAVED_NOTICE)
	else:
		_view.notice.text = notice


func _move(step: int) -> void:
	var index: int = selected_index()
	if not _stage_set.move_stage(index, step):
		_view.notice.text = MyStageSetTexts.TOP_NOTICE if step < 0 else MyStageSetTexts.BOTTOM_NOTICE
		return
	_view.rows.move_child(_view.rows.get_child(index), index + step)
	var reached: int = MyStageSetEdits.after_swap(_record(), _path.get_file(), maxi(index, index + step) + 1)
	_save(index + step, MyStageSetTexts.with_reached(MyStageSetTexts.SAVED_NOTICE, reached))
	_view.scroll.ensure_control_visible(_selected_row())


func _remove() -> void:
	var index: int = selected_index()
	var row: Node = _view.rows.get_child(index)
	_stage_set.remove_stage(index)
	_view.rows.remove_child(row)
	row.queue_free()
	var reached: int = MyStageSetEdits.after_remove(_record(), _path.get_file(), index + 1)
	_save(index, MyStageSetTexts.with_reached(MyStageSetTexts.REMOVED_NOTICE, reached))
	# 面がなくなったら、押せなくなった「外す」から、選択を右はしのボタンへ移す。
	if _stage_set.stage_count() == 0:
		_view.bar.right_button().grab_focus()


func _ask_add() -> void:
	if _stage_set.stage_count() >= StageSet.EDIT_MAX_STAGES:
		_view.notice.text = MyStageSetTexts.FULL_NOTICE
	elif not MyStageSetPicker.has_choice(_stage_set, _stages):
		_view.notice.text = MyStageSetTexts.NO_STAGE_NOTICE if _stage_set.stage_count() == 0 or _stages.is_empty() \
				else MyStageSetTexts.ALL_ADDED_NOTICE
	else:
		_picker.ask(_stage_set, _stages, set_folder)


func _add(file_name: String) -> void:
	if _stage_set.stage_count() >= StageSet.EDIT_MAX_STAGES or not _stage_set.add_stage(file_name):
		_picker.hide()
		_view.notice.text = MyStageSetTexts.FULL_NOTICE
		return
	_add_row(file_name)
	_record().set_cleared(_path.get_file(), false)
	_save(_stage_set.stage_count() - 1, MyStageSetTexts.SAVED_NOTICE)
	_picker.mark_added(file_name)
	if _stage_set.stage_count() >= StageSet.EDIT_MAX_STAGES:
		_picker.hide()
		_view.notice.text = MyStageSetTexts.FULL_NOTICE


## 新しいステージを作りに、編集画面へ行く（保存してもどると、いちばん後ろに入る）。
func _make() -> void:
	if _stage_set.stage_count() >= StageSet.EDIT_MAX_STAGES:
		_view.notice.text = MyStageSetTexts.FULL_NOTICE
	else:
		make_selected.emit(_path, "")


## 選んでいる面のステージを直しに、編集画面へ行く。
func _edit() -> void:
	var entry: CustomStageStore.Entry = _stages.get(_stage_set.stage_files[selected_index()])
	if entry == null:
		_view.notice.text = MyStageSetTexts.MISSING_NOTICE
	else:
		make_selected.emit(_path, entry.path)


func _on_mode_changed(stats: bool) -> void:
	_view.bar.set_stats_mode(stats)
	_view.make_button.visible = not stats
	_refresh(selected_index(), MyStageSetTexts.SAVED_NOTICE)


func _ask_clear() -> void:
	var index: int = selected_index()
	MyStageSetStats.ask_clear(choice, _record(), _path.get_file(), index + 1,
			_stage_set.stage_files[index] if index >= 0 else "",
			func(notice: String) -> void: _refresh(selected_index(), notice))


func _ask_rename() -> void:
	var store: StageSetStore = StageSetStore.new(set_folder)
	rename.ask_name(MyStageRename.TITLE_TEXT, MyStageSetPage.NAME_LABEL_FORMAT % StageSet.MAX_NAME_LENGTH,
			MyStageRename.OK_TEXT, _stage_set.set_name,
			func(new_name: String) -> String:
				var problem: String = MyStageSetPage.rename_set(store, _path, new_name)
				if problem.is_empty():
					_stage_set.set_name = new_name
				return problem,
			func() -> void: _view.name_label.text = _stage_set.set_name)


func _ask_delete() -> void:
	choice.ask(MyStageSetTexts.DELETE_TITLE, MyStageSetTexts.DELETE_NOTE, [MyStageSetTexts.DELETE_TEXT] as Array[String], 1,
			func(_index: int) -> void:
				var problem: String = StageSetStore.new(set_folder).remove(_path)
				if not problem.is_empty():
					_view.notice.text = MyStageSetUi.PROBLEM_MARK + problem
					return
				_record().clear(_path.get_file())
				_path = ""
				close())


func _play() -> void:
	var problem: String = StageSetCheck.problem(_stage_set, _stages)
	if problem.is_empty():
		play_pressed.emit(_path)
	else:
		_view.notice.text = MyStageSetTexts.PLAY_PROBLEM_FORMAT % problem
