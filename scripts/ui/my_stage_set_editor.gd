class_name MyStageSetEditor
extends Control
## ステージ集を作る画面（仕様書 8-2「ステージ集」）。ステージ集の一覧の「編集」と「＋ 新しいステージ集」で、上に重ねて出す。
## 上から: [もどる] 名前 [名前][消す][遊ぶ] ／ 最初の残機 [－] 3 [＋] ／ 面の行（MyStageSetStageRow）／
## 選んでいる面に効くボタンの列（MyStageSetBar）／ 知らせの行。
## ・変えたら、すぐ保存する（保存ボタンはない）。保存できなかったら、知らせの行にわけを出す
## ・はし（いちばん上の面・+0・残機 1 など）でボタンを押したら、変えずに、知らせの行でわけを出す
## ・面を入れる・外す・入れかえると、「全部クリア」の印を消し、着いた面を直す（StageSetRecord）
## ・行で Enter を押すと下の列へ、下の列で ↑ を押すと選んでいた行へもどる。Esc は、どこでも「ステージ集の一覧へ」
## 字と知らせの文は MyStageSetTexts、数を変える所は MyStageSetEdits が受け持つ。

## 閉じた（path は、いま作っていたステージ集。消したときは空）。
signal closed(path: String)
## 「遊ぶ」が押された（遊べるときだけ）。
signal play_pressed(path: String)

const MARGINS: Vector3 = MyStages.MARGINS
const SEPARATION: int = 8
const BACK_SIZE: Vector2 = Vector2(110.0, 46.0)
const SMALL_SIZE: Vector2 = Vector2(76.0, 46.0)
const STEP_SIZE: Vector2 = Vector2(46.0, 44.0)
const LIVES_VALUE_WIDTH: float = 40.0
const ROW_SEPARATION: int = 3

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
var _back_button: Button = null
var _name_label: Label = null
var _rename_button: Button = null
var _delete_button: Button = null
var _play_button: Button = null
var _lives_minus: Button = null
var _lives_plus: Button = null
var _lives_value: Label = null
var _caption: Label = null
var _scroll: ScrollContainer = ScrollContainer.new()
var _rows: VBoxContainer = VBoxContainer.new()
var _empty_label: Label = null
var _bar: MyStageSetBar = MyStageSetBar.new()
var _notice: Label = null
var _picker: MyStageSetPicker = MyStageSetPicker.new()


func _init() -> void:
	name = "SetEditor"
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	var dimmer: ColorRect = ColorRect.new()
	dimmer.color = Color(MyStages.DIM_COLOR, 1.0)
	add_child(dimmer)
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var content: VBoxContainer = VBoxContainer.new()
	content.name = "Content"
	content.add_theme_constant_override(&"separation", SEPARATION)
	add_child(content)
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.offset_left = MARGINS.x
	content.offset_right = -MARGINS.x
	content.offset_top = MARGINS.y
	content.offset_bottom = -MARGINS.z
	var top: HBoxContainer = _add_line(content)
	_back_button = _add_button(top, "BackButton", MyStages.BACK_TEXT, BACK_SIZE, close)
	_name_label = MyStageSetUi.make_label("", MyStageSetUi.NAME_FONT_SIZE, Color.WHITE)
	_name_label.name = "NameLabel"
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_name_label)
	_rename_button = _add_button(top, "RenameButton", MyStageRow.RENAME_TEXT, SMALL_SIZE, _ask_rename)
	_delete_button = _add_button(top, "DeleteButton", MyStageSetTexts.DELETE_TEXT, SMALL_SIZE, _ask_delete)
	_play_button = _add_button(top, "PlayButton", MyStageRow.PLAY_TEXT, MyStageRow.PLAY_SIZES[0], _play)
	StageMakerStyle.style_main_button(_play_button)
	var lives: HBoxContainer = _add_line(content)
	lives.add_child(MyStageSetUi.make_caption(MyStageSetTexts.START_LIVES_LABEL))
	_lives_minus = _add_button(lives, "LivesMinusButton", MyStageSetBar.MINUS_TEXT, STEP_SIZE, _change_lives.bind(-1))
	_lives_value = MyStageSetUi.make_label("", MyStageSetUi.NAME_FONT_SIZE, Color.WHITE)
	_lives_value.name = "LivesValue"
	_lives_value.custom_minimum_size.x = LIVES_VALUE_WIDTH
	_lives_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lives.add_child(_lives_value)
	_lives_plus = _add_button(lives, "LivesPlusButton", MyStageSetBar.PLUS_TEXT, STEP_SIZE, _change_lives.bind(1))
	_caption = MyStageSetUi.make_label("", MyStageSetUi.TEXT_FONT_SIZE)
	_caption.name = "Caption"
	content.add_child(_caption)
	_scroll.name = "StageScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override(&"separation", ROW_SEPARATION)
	_scroll.add_child(_rows)
	content.add_child(_scroll)
	_empty_label = MyStageSetUi.make_label(MyStageSetTexts.EMPTY_TEXT, MyStages.EMPTY_FONT_SIZE, MyStages.HINT_COLOR)
	_empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(_empty_label)
	content.add_child(_bar)
	_bar.move_pressed.connect(_move)
	_bar.bonus_pressed.connect(_change_bonus)
	_bar.remove_pressed.connect(_remove)
	_bar.add_pressed.connect(_ask_add)
	_notice = MyStageSetUi.make_label(MyStageSetTexts.SAVED_NOTICE)
	_notice.name = "Notice"
	content.add_child(_notice)
	_picker.stage_picked.connect(_add)
	add_child(_picker)


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if visible and key_event != null and key_event.pressed and not key_event.echo \
			and key_event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


## path のステージ集を開く。
func open(path: String) -> void:
	_path = path
	var parsed: StageSet.Parsed = StageSetStore.new(set_folder).read(path)
	_stage_set = parsed.stage_set if parsed.stage_set != null else StageSet.new()
	_stages = StageSetCheck.index_stages(stage_folder)
	for child: Node in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for file_name: String in _stage_set.stage_files:
		_add_row(file_name)
	show()
	_refresh(0, MyStageSetTexts.SAVED_NOTICE)
	(_selected_row() if _stage_set.stage_count() > 0 else _bar.add_button).grab_focus()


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
	_rows.add_child(row)
	# キーで選んだ行を「選んでいる面」にする。Enter（かクリック）で、下の列へ移る。
	row.focus_entered.connect(func() -> void:
		row.button_pressed = true
		_scroll.ensure_control_visible(row)
		_show_selected())
	row.pressed.connect(func() -> void:
		row.button_pressed = true
		_bar.buttons()[0].grab_focus())
	return row


## 行の番号と字・上の段・下の列を、いまのステージ集に合わせ直す。select は選ぶ面（0 から）、notice は知らせの行の字。
func _refresh(select: int, notice: String) -> void:
	var count: int = _stage_set.stage_count()
	for index: int in count:
		var row: MyStageSetStageRow = _rows.get_child(index) as MyStageSetStageRow
		row.set_stage(index + 1, MyStageSetTexts.stage_detail(_stage_set, index))
	if count > 0:
		(_rows.get_child(clampi(select, 0, count - 1)) as MyStageSetStageRow).button_pressed = true
	_name_label.text = _stage_set.set_name
	_lives_value.text = str(_stage_set.start_lives)
	_caption.text = MyStageSetTexts.CAPTION_FORMAT % count
	_scroll.visible = count > 0
	_empty_label.visible = count == 0
	_notice.text = notice
	_link_focus()
	_show_selected()


func _show_selected() -> void:
	var index: int = selected_index()
	_bar.show_stage(index + 1, _stage_set.bonuses[index] if index >= 0 else 0)
	# 下の列で ↑ を押すと、選んでいる面の行へもどる。
	var bar: Array[Control] = []
	bar.assign(_bar.buttons())
	MyStageSetEdits.link_line(bar, _selected_row() if index >= 0 else _lives_minus, bar[0])


## 変えたステージ集を保存して、画面を合わせ直す。保存できなければ、知らせの行にわけを出す（画面の中の変更は残す）。
func _save(select: int, notice: String) -> void:
	var problem: String = StageSetStore.new(set_folder).write(_path, _stage_set)
	_refresh(select, notice if problem.is_empty() else MyStageSetUi.PROBLEM_MARK + problem)


func _record() -> StageSetRecord:
	return StageSetRecord.new(record_path)


func _change_lives(step: int) -> void:
	var lives: int = _stage_set.start_lives + step
	if lives < StageSet.MIN_START_LIVES or lives > StageSet.MAX_START_LIVES:
		_notice.text = MyStageSetTexts.LIVES_RANGE_NOTICE
		return
	_stage_set.start_lives = lives
	_save(selected_index(), MyStageSetTexts.SAVED_NOTICE)


func _change_bonus(step: int) -> void:
	var index: int = selected_index()
	var notice: String = MyStageSetEdits.change_bonus(_stage_set, index, step)
	if notice.is_empty():
		_save(index, MyStageSetTexts.SAVED_NOTICE)
	else:
		_notice.text = notice


func _move(step: int) -> void:
	var index: int = selected_index()
	if not _stage_set.move_stage(index, step):
		_notice.text = MyStageSetTexts.TOP_NOTICE if step < 0 else MyStageSetTexts.BOTTOM_NOTICE
		return
	_rows.move_child(_rows.get_child(index), index + step)
	var reached: int = MyStageSetEdits.after_swap(_record(), _path.get_file(), maxi(index, index + step) + 1)
	_save(index + step, MyStageSetTexts.with_reached(MyStageSetTexts.SAVED_NOTICE, reached))
	_scroll.ensure_control_visible(_selected_row())


func _remove() -> void:
	var index: int = selected_index()
	var row: Node = _rows.get_child(index)
	_stage_set.remove_stage(index)
	_rows.remove_child(row)
	row.queue_free()
	var reached: int = MyStageSetEdits.after_remove(_record(), _path.get_file(), index + 1)
	_save(index, MyStageSetTexts.with_reached(MyStageSetTexts.REMOVED_NOTICE, reached))
	# 面がなくなったら、押せなくなった「外す」から、選択を「＋ 面を入れる」へ移す。
	if _stage_set.stage_count() == 0:
		_bar.add_button.grab_focus()


func _ask_add() -> void:
	if _stage_set.stage_count() >= StageSet.EDIT_MAX_STAGES:
		_notice.text = MyStageSetTexts.FULL_NOTICE
	elif not MyStageSetPicker.has_choice(_stage_set, _stages):
		_notice.text = MyStageSetTexts.NO_STAGE_NOTICE if _stage_set.stage_count() == 0 or _stages.is_empty() \
				else MyStageSetTexts.ALL_ADDED_NOTICE
	else:
		_picker.ask(_stage_set, _stages)


func _add(file_name: String) -> void:
	if _stage_set.stage_count() >= StageSet.EDIT_MAX_STAGES or not _stage_set.add_stage(file_name):
		_picker.hide()
		_notice.text = MyStageSetTexts.FULL_NOTICE
		return
	_add_row(file_name)
	_record().set_cleared(_path.get_file(), false)
	_save(_stage_set.stage_count() - 1, MyStageSetTexts.SAVED_NOTICE)
	_picker.mark_added(file_name)
	if _stage_set.stage_count() >= StageSet.EDIT_MAX_STAGES:
		_picker.hide()
		_notice.text = MyStageSetTexts.FULL_NOTICE


func _ask_rename() -> void:
	var store: StageSetStore = StageSetStore.new(set_folder)
	rename.ask_name(MyStageRename.TITLE_TEXT, MyStageSetPage.NAME_LABEL_FORMAT % StageSet.MAX_NAME_LENGTH,
			MyStageRename.OK_TEXT, _stage_set.set_name,
			func(new_name: String) -> String:
				var problem: String = MyStageSetPage.rename_set(store, _path, new_name)
				if problem.is_empty():
					_stage_set.set_name = new_name
				return problem,
			func() -> void: _name_label.text = _stage_set.set_name)


func _ask_delete() -> void:
	choice.ask(MyStageSetTexts.DELETE_TITLE, MyStageSetTexts.DELETE_NOTE, [MyStageSetTexts.DELETE_TEXT] as Array[String], 1,
			func(_index: int) -> void:
				var problem: String = StageSetStore.new(set_folder).remove(_path)
				if not problem.is_empty():
					_notice.text = MyStageSetUi.PROBLEM_MARK + problem
					return
				_record().clear(_path.get_file())
				_path = ""
				close())


func _play() -> void:
	var problem: String = StageSetCheck.problem(_stage_set, _stages)
	if problem.is_empty():
		play_pressed.emit(_path)
	else:
		_notice.text = MyStageSetTexts.PLAY_PROBLEM_FORMAT % problem


## 矢印キーと Tab を、この画面の中だけで回す。上の段と下の列は ←→、行は ↑↓。
func _link_focus() -> void:
	var top: Array[Control] = [_back_button, _rename_button, _delete_button, _play_button]
	var lives: Array[Control] = [_lives_minus, _lives_plus]
	var rows: Array[Control] = []
	rows.assign(_rows.get_children())
	var bar: Array[Control] = []
	bar.assign(_bar.buttons())
	DifficultySelect._link_focus(top + lives + rows + bar)
	var first_row: Control = rows[0] if not rows.is_empty() else bar[0]
	MyStageSetEdits.link_line(top, top[0], _lives_minus)
	MyStageSetEdits.link_line(lives, _back_button, first_row)
	for index: int in rows.size():
		var row: Control = rows[index]
		row.focus_neighbor_top = row.get_path_to(rows[index - 1] if index > 0 else _lives_minus)
		row.focus_neighbor_bottom = row.get_path_to(rows[index + 1] if index < rows.size() - 1 else bar[0])
		row.focus_neighbor_left = row.get_path_to(row)
		row.focus_neighbor_right = row.get_path_to(row)


func _add_line(parent: Control) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override(&"separation", MyStageSetBar.SEPARATION)
	parent.add_child(line)
	return line


func _add_button(parent: Control, node_name: String, text: String, button_size: Vector2, action: Callable) -> Button:
	var button: Button = MyStageSetUi.make_button(node_name, text, button_size)
	button.pressed.connect(action)
	parent.add_child(button)
	return button
