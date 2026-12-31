class_name MyStages
extends Control
## 作ったステージの一覧の画面（仕様書 8-2）。タイトルの「ステージメイク」で、タイトルの上に重ねて出す。
## ・「＋ 新しく作る」と、各行の「編集」で編集画面へ、「遊ぶ」でそのステージで遊ぶ画面（MyStageGame）へ進む
## ・各行の「名前」で、名前を変える窓（MyStageRename）を開く。変えたら、一覧を読み直して、その行を選んでおく
## ・スタート位置が2つ以上あるステージは、遊ぶ前に人数をえらぶ（PlayerSelect。そのステージで遊べる人数まで）
## ・PC では、見出しの下の切りかえで「ステージ集」の一覧に変えられる（ステージ集の部品は MyStageSetsHost が受け持つ）
## ・PC では、「＋ 新しく作る」の右の段（StageFilterBar）で、ステージ集と名前でしぼりこめる。行には、入っている
## 　ステージ集の名前が出る
## 行の並べ方と動かし方は MyStageList、1行の中身は MyStageRow が受け持つ。
## 何が選ばれたかはシグナルで知らせるだけにして、画面の切りかえは、タイトル画面がする。

## 「遊ぶ」で、ステージのファイルと人数が決まった。
signal play_selected(path: String, player_count: int)
## 「編集」が押された。「＋ 新しく作る」なら、path は空。
signal edit_selected(path: String)
## ステージ集の「遊ぶ」で、ステージ集のファイルと、始める面（1 から）と、人数が決まった。
signal set_play_selected(path: String, stage_number: int, player_count: int)
## ステージ集の画面の「＋ 新しく作る」「編集」が押された（stage_path が空なら新しく作る）。
signal set_make_selected(set_path: String, stage_path: String)
## 「もどる」か Esc で閉じた。
signal cancelled

const PLAYER_SELECT_SCENE: PackedScene = preload("res://scenes/ui/player_select.tscn")
const HEADING_TEXT: String = "ステージメイク"
const NEW_TEXT: String = "＋ 新しく作る"
const BACK_TEXT: String = "もどる"
const EMPTY_TEXT: String = "作ったステージは、まだありません。\n「＋ 新しく作る」で作って保存すると、ここから遊べます"
## しぼりこんだら、出すステージがなくなったとき。
const NO_MATCH_TEXT: String = "あてはまるステージがありません。\nしぼりこみを「すべてのステージ」にするか、さがす字を消してください"
## 幕の色。行の間に、後ろのタイトルの字が透けて読めてしまわないよう、ほかの重ねる画面（0.92）より濃くする。
const DIM_COLOR: Color = Color(0.08, 0.08, 0.08, 0.97)
const HEADING_FONT_SIZE: int = 40
const HEADING_OUTLINE_SIZE: int = 8
const EMPTY_FONT_SIZE: int = 20
const HINT_COLOR: Color = Color(0.85, 0.85, 0.85)
const BUTTON_FONT_SIZE: int = 22
## 右に、しぼりこみの段をならべるので、3つが画面の幅に入る大きさにする。
const NEW_BUTTON_SIZE: Vector2 = Vector2(260.0, 46.0)
const BACK_BUTTON_SIZE: Vector2 = Vector2(200.0, 46.0)
const SEPARATION: int = 10
## 画面のはしから中身までのすきま（左右・上・下の px）。
const MARGINS: Vector3 = Vector3(24.0, 12.0, 12.0)
## タッチのときの大きさとすきま。帯の狭い画面（16:9）では「もどる」がゲームの画面の左上に入るので、一覧がその下から
## 始まる高さにする。
const TOUCH_NEW_BUTTON_SIZE: Vector2 = Vector2(420.0, 72.0)
const TOUCH_NEW_FONT_SIZE: int = 28
const TOUCH_MARGINS: Vector3 = Vector3(36.0, 6.0, 8.0)

## 自作ステージのフォルダ。確認用シーンでは、本物のステージを使わないよう別のフォルダにする。
var folder: String = CustomStageStore.DEFAULT_FOLDER
## ステージ集のフォルダと、その記録のファイル。
var set_folder: String = StageSetStore.DEFAULT_FOLDER
var set_record_path: String = StageSetRecord.DEFAULT_PATH

var _content: VBoxContainer = null
var _new_button: Button = null
var _back_button: Button = null
var _empty_label: Label = null
var _list: MyStageList = null
var _kit: TouchMenuKit = null
## 人数をえらぶ画面（はじめて使うときに作る）と、人数をえらんでいる行。
var _player_select: PlayerSelect = null
var _pending_row: MyStageRow = null
var _rename: MyStageRename = MyStageRename.new()
var _sets: MyStageSetsHost = null
## 「＋ 新しく作る」と、しぼりこみの段をならべる行。
var _tool_row: HBoxContainer = HBoxContainer.new()
var _filter_bar: StageFilterBar = StageFilterBar.new()


func _init() -> void:
	name = "MyStages"
	visible = false
	# _ready で決めると、WideFrame がゲームの画面の箱に合わせたあとで、窓いっぱいにもどしてしまう。
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	var dimmer: ColorRect = ColorRect.new()
	dimmer.name = "Dimmer"
	dimmer.color = DIM_COLOR
	add_child(dimmer)
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content = VBoxContainer.new()
	_content.name = "Content"
	_content.add_theme_constant_override(&"separation", SEPARATION)
	_content.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_content)
	var heading: Label = _add_label(HEADING_TEXT, HEADING_FONT_SIZE, Color.WHITE)
	heading.add_theme_color_override(&"font_outline_color", Color.BLACK)
	heading.add_theme_constant_override(&"outline_size", HEADING_OUTLINE_SIZE)
	var tab_slot: int = _content.get_child_count()
	_new_button = _add_button("NewButton", NEW_TEXT, NEW_BUTTON_SIZE, func() -> void: edit_selected.emit(""))
	_tool_row.name = "ToolRow"
	_tool_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_tool_row.add_theme_constant_override(&"separation", SEPARATION)
	_content.add_child(_tool_row)
	_new_button.reparent(_tool_row)
	_tool_row.add_child(_filter_bar)
	_filter_bar.filter_changed.connect(_on_filter_changed)
	_empty_label = _add_label(EMPTY_TEXT, EMPTY_FONT_SIZE, HINT_COLOR)
	_empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_empty_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_list = MyStageList.new()
	_list.edit_pressed.connect(func(row: MyStageRow) -> void: edit_selected.emit(row.entry.path))
	_list.play_pressed.connect(_on_play_pressed)
	_list.rename_pressed.connect(func(row: MyStageRow) -> void: _rename.ask(folder, row.entry))
	_list.delete_pressed.connect(_on_delete_pressed)
	_rename.stage_renamed.connect(open)
	add_child(_rename)
	_content.add_child(_list)
	_back_button = _add_button("BackButton", BACK_TEXT, BACK_BUTTON_SIZE, _back)
	_back_button.focus_entered.connect(_list.show_end)
	# いちばん下の行には、選んだ・マウスを乗せたボタンの説明と、キーの説明を出す。
	var hint: MyStageHint = MyStageHint.new()
	_content.add_child(hint)
	_sets = MyStageSetsHost.new(self, _rename, _back_button)
	add_child(_sets)
	_content.add_child(_sets.tabs)
	_content.move_child(_sets.tabs, tab_slot)
	_content.add_child(_sets.page)
	_content.move_child(_sets.page, _list.get_index() + 1)
	_sets.tab_changed.connect(_show_tab)
	_sets.play_selected.connect(func(path: String, stage_number: int, player_count: int) -> void:
		set_play_selected.emit(path, stage_number, player_count))
	_sets.cover_changed.connect(func(covered: bool) -> void: _content.visible = not covered)
	_sets.make_selected.connect(func(set_path: String, stage_path: String) -> void:
		set_make_selected.emit(set_path, stage_path))
	_list.top = _sets.tabs.get_child(0) as Control
	_list.focus_linked.connect(_sets.relink_tabs)
	_list.focus_linked.connect(_link_filter)
	_kit = TouchMenuKit.new(self, _back, _content)
	_kit.look.hide_in_touch([_back_button, hint, _sets.tabs, _filter_bar] as Array[CanvasItem])
	_kit.look.enlarge([_new_button] as Array[Button], TOUCH_NEW_BUTTON_SIZE, TOUCH_NEW_FONT_SIZE)
	_kit.touch_changed.connect(_on_touch_changed)
	add_child(_kit)
	_apply_look(false)


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if not visible or _is_choosing_players() or _sets.is_busy() or key_event == null or not key_event.pressed or key_event.echo:
		return
	# 操作の名前（ui_cancel）で調べると、Android の「戻る」（TouchControls が送る Esc）に気づけないので、キーで調べる。
	if key_event.physical_keycode == KEY_ESCAPE:
		# 先に「使い終わった」にしておく。同じ Esc が、ほかの画面で使われないように。
		get_viewport().set_input_as_handled()
		_back()


## 一覧を出す。フォルダは毎回読み直す（編集画面で保存したステージが、もどったときにすぐ出るように）。
## selected_path のステージ（いま作っていた・遊んでいたもの）があれば、それを選んでおく。
func open(selected_path: String = "") -> void:
	show()
	_sets.set_tab(false)
	_sets.page.hide()
	_tool_row.show()
	_new_button.show()
	# タッチかどうかは、_kit が気づく（次のコマ）より先に調べる（行の見た目を、すぐ付け直さなくてすむように）。
	var touch: bool = TouchTexts.prefers_touch()
	# ステージ集は PC だけなので、タッチでは、しぼりこまない（しぼりこみの段も、行のステージ集の名前も出さない）。
	if touch:
		_filter_bar.reset()
	_filter_bar.refresh(set_folder)
	_show_rows(_list.fill(folder, touch, _new_button, _back_button, _filter_bar.filter))
	_sets.link_tabs(_new_button)
	if not _list.select(selected_path):
		_new_button.grab_focus()


## ステージ集の一覧を出す（PC だけ）。selected_path のステージ集があれば、それを選んでおく。
func open_sets(selected_path: String = "") -> void:
	if TouchTexts.prefers_touch():
		open("")
		return
	show()
	_sets.set_tab(true)
	_sets.set_paths(set_folder, folder, set_record_path)
	for control: Control in [_tool_row, _new_button, _list, _empty_label] as Array[Control]:
		control.hide()
	_sets.page.open(selected_path, _sets.current_tab(), _back_button)
	_sets.link_tabs(_sets.page.new_button)


## ステージ集の一覧の上に、path のステージ集を作る画面を出す（編集画面からもどったとき）。stage_file の面を選んでおく。
func open_set_editor(path: String, stage_file: String, added: bool) -> void:
	open_sets(path)
	if not TouchTexts.prefers_touch():
		_sets.editor.open(path, stage_file, added)


## 一覧か、「ありません」の字を出す。ステージが1つもないときは、しぼりこみの段も出さない。
func _show_rows(has_rows: bool) -> void:
	_list.visible = has_rows
	_empty_label.visible = not has_rows
	_empty_label.text = EMPTY_TEXT if _list.total() == 0 else NO_MATCH_TEXT
	_filter_bar.visible = _list.total() > 0 and not TouchTexts.prefers_touch()


## しぼりこみが変わった。選択は、しぼりこみの段に残す（字を打っている途中で、行へ移らないように）。
func _on_filter_changed() -> void:
	_show_rows(_list.refill())


## 一覧が Tab と矢印キーの順をつなぎ直したあとに、しぼりこみの段をつなぐ。
func _link_filter() -> void:
	if _filter_bar.is_visible_in_tree():
		_filter_bar.link_focus(_new_button)


## 切りかえで、出す一覧を変える。選択は、切りかえのボタンに残す。
func _show_tab(is_sets: bool) -> void:
	if is_sets:
		open_sets("")
	else:
		open("")
	_sets.current_tab().grab_focus()


## 「消す」。消したあとは、となりの行（下、なければ上）を選んでおく。
func _on_delete_pressed(row: MyStageRow) -> void:
	var rows: Array[MyStageRow] = _list.rows_with_buttons()
	var index: int = rows.find(row)
	var next: String = ""
	if rows.size() > 1:
		next = rows[index + 1 if index < rows.size() - 1 else index - 1].entry.path
	MyStageDelete.ask(_sets.choice_dialog(), row.entry, set_folder, set_record_path, func() -> void:
		open(next)
		# 窓を閉じた指で、同じ場所のボタンまで押さないように。
		_kit.lock())


func _on_play_pressed(row: MyStageRow) -> void:
	var starts: int = StageEditProblem.start_count(row.entry.data)
	if starts < StageEditProblem.COOP_MIN_STARTS:
		play_selected.emit(row.entry.path, GameStart.MIN_PLAYERS)
		return
	if _player_select == null:
		_player_select = PLAYER_SELECT_SCENE.instantiate() as PlayerSelect
		# 作ったステージは、相手のスマホや PC にはないので、Wi-Fi では遊べない（仕様書 8-1）。
		_player_select.offers_wifi = false
		_player_select.players_selected.connect(_on_players_selected)
		_player_select.cancelled.connect(_close_player_select)
		add_child(_player_select)
	_pending_row = row
	_content.hide()
	_kit.back_shown = false
	_player_select.max_players = starts
	# 前に選んだ人数を選んだ状態で開く（タイトルの「はじめから」と同じ）。
	_player_select.open(GameStart.player_count)


func _on_players_selected(count: int) -> void:
	# 画面がふさがるまでの間は、一覧にもどしておく（まん中が空のままに見えないように）。
	_close_player_select()
	play_selected.emit(_pending_row.entry.path, count)


func _close_player_select() -> void:
	_content.show()
	_kit.back_shown = true
	_pending_row.main_button().grab_focus()
	# 人数の画面を閉じた指で、同じ場所のボタンまで押さないように。
	_kit.lock()


func _is_choosing_players() -> bool:
	return _player_select != null and _player_select.visible


func _back() -> void:
	# 「消しますか？」の窓を出したまま閉じると、次に開いたときに、窓が出たままになる。
	_sets.choice_dialog().hide()
	hide()
	cancelled.emit()


func _on_touch_changed(touch: bool) -> void:
	# ステージ集の画面は PC だけなので、タッチに変わったら閉じて、ステージの一覧にもどす。
	if touch and visible and (_sets.is_sets() or _sets.is_busy()):
		_sets.close_all()
		_content.show()
		open("")
	_apply_look(touch)
	_list.set_touch(touch)
	if visible and not _sets.is_sets():
		# タッチでは、しぼりこみの段が見えないので、しぼりこんだままにしない。
		var has_rows: bool = _list.visible
		if touch and _filter_bar.filter.is_active():
			_filter_bar.reset()
			has_rows = _list.refill()
		_show_rows(has_rows)


## 中身の置き場所と、ボタンの見た目を、PC かタッチに合わせる。PC のボタンは編集画面と同じ見た目にして、
## 暗い幕の上でもボタンだと分かるようにする（タッチの見た目は TouchMenuKit が付ける）。
func _apply_look(touch: bool) -> void:
	var margins: Vector3 = TOUCH_MARGINS if touch else MARGINS
	_content.offset_left = margins.x
	_content.offset_right = -margins.x
	_content.offset_top = margins.y
	_content.offset_bottom = -margins.z
	for button: Button in [_new_button, _back_button] as Array[Button]:
		if touch:
			StageMakerStyle.unstyle_button(button)
		else:
			StageMakerStyle.style_button(button)


func _add_label(text: String, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	_content.add_child(label)
	return label


func _add_button(node_name: String, text: String, button_size: Vector2, action: Callable) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.text = text
	button.custom_minimum_size = button_size
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.add_theme_font_size_override(&"font_size", BUTTON_FONT_SIZE)
	button.pressed.connect(action)
	_content.add_child(button)
	return button
