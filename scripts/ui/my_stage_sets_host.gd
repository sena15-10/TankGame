class_name MyStageSetsHost
extends Node
## 作ったステージの一覧の画面（MyStages）に、ステージ集の部品を足す所（仕様書 8-2「ステージ集」）。PC だけ。
## ・見出しの下の切りかえ（「ステージ」「ステージ集」）。出している方に「▶」を付ける。←→ で選ぶと、すぐ切りかわる
## ・ステージ集の一覧（MyStageSetPage）、作る画面（MyStageSetEditor）、遊ぶ流れ（MyStageSetPlay）、えらぶ窓
## MyStages の行数を増やさないよう、ステージ集に関わる部品とつなぎは、ここにまとめる。

## 切りかえが押された（is_sets が true なら「ステージ集」）。
signal tab_changed(is_sets: bool)
## ステージ集を、どこから・何人で遊ぶかが決まった。
signal play_selected(path: String, stage_number: int, player_count: int)
## ステージ集の画面から、ステージを作る・直す（stage_path が空なら新しく作る）。
signal make_selected(set_path: String, stage_path: String)
## 人数の画面を出した・閉じた（出している間、一覧を隠してもらう）。
signal cover_changed(covered: bool)

const TAB_TEXTS: Array[String] = ["ステージ", "ステージ集"]
const TAB_MARK: String = "▶ "
const TAB_SIZE: Vector2 = Vector2(180.0, 44.0)
const TAB_SEPARATION: int = 8
const TAB_HINTS: Array[String] = ["ステージ＝作ったステージの一覧", "ステージ集＝ステージをならべて、つづけて遊ぶ"]

## 切りかえの段（MyStages が、見出しの下に置く）と、ステージ集の一覧（一覧の場所に置く）。
var tabs: HBoxContainer = HBoxContainer.new()
var page: MyStageSetPage = MyStageSetPage.new()
var editor: MyStageSetEditor = MyStageSetEditor.new()
var _tab_buttons: Array[Button] = []
var _choice: MyChoiceDialog = MyChoiceDialog.new()
var _play: MyStageSetPlay = null
var _below: Control = null
## 切りかえの ↓ で行く先（link_tabs でもらったもの）。
var _first: Control = null


## host は MyStages（重ねる画面の親）、rename は名前を聞く窓、below は一覧のすぐ下のボタン（「もどる」）。
func _init(host: Control, rename: MyStageRename, below: Control) -> void:
	name = "StageSetsHost"
	_below = below
	tabs.name = "Tabs"
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override(&"separation", TAB_SEPARATION)
	var group: ButtonGroup = ButtonGroup.new()
	for index: int in TAB_TEXTS.size():
		var button: Button = MyStageSetUi.make_button("Tab%d" % index, TAB_TEXTS[index], TAB_SIZE)
		button.toggle_mode = true
		button.button_group = group
		button.toggled.connect(_on_tab_toggled.bind(index))
		# キーで選んだら、Enter を押さなくても、すぐ切りかえる。
		button.focus_entered.connect(func() -> void: button.button_pressed = true)
		MyStageHint.describe(button, TAB_HINTS[index])
		tabs.add_child(button)
		_tab_buttons.append(button)
	page.rename = rename
	editor.rename = rename
	editor.choice = _choice
	_play = MyStageSetPlay.new(_choice)
	page.edit_selected.connect(editor.open)
	page.play_pressed.connect(_on_play_pressed)
	editor.closed.connect(func(path: String) -> void: page.open(path, current_tab(), _below))
	page.focus_linked.connect(relink_tabs)
	editor.play_pressed.connect(_on_editor_play_pressed)
	editor.make_selected.connect(func(set_path: String, stage_path: String) -> void:
		make_selected.emit(set_path, stage_path))
	_play.play_selected.connect(func(path: String, stage_number: int, player_count: int) -> void:
		play_selected.emit(path, stage_number, player_count))
	_play.cover_changed.connect(func(covered: bool) -> void:
		editor.modulate.a = 0.0 if covered else 1.0
		cover_changed.emit(covered))
	host.add_child(editor)
	host.add_child(_choice)
	host.add_child(_play)


## ステージ集のフォルダ・作ったステージのフォルダ・記録のファイルを決める（確認用シーンでは、別の場所にする）。
func set_paths(set_folder: String, stage_folder: String, record_path: String) -> void:
	for target: Object in [page, editor] as Array[Object]:
		target.set(&"set_folder", set_folder)
		target.set(&"stage_folder", stage_folder)
		target.set(&"record_path", record_path)


## えらぶ窓。作ったステージの「消す」でも、同じ窓を使う。
func choice_dialog() -> MyChoiceDialog:
	return _choice


## いま出している方の、切りかえのボタン。
func current_tab() -> Button:
	return _tab_buttons[1 if is_sets() else 0]


func is_sets() -> bool:
	return _tab_buttons[1].button_pressed


## 切りかえを、知らせ（tab_changed）なしで合わせる。
func set_tab(sets: bool) -> void:
	_tab_buttons[1 if sets else 0].set_pressed_no_signal(true)
	_tab_buttons[0 if sets else 1].set_pressed_no_signal(false)
	_update_marks()


## 切りかえの2つを ←→ でつなぐ。↓ は first（その下の「＋ 新しく作る」など）へ。
func link_tabs(first: Control) -> void:
	_first = first
	relink_tabs()


## 切りかえの ←→ を、つなぎ直す。一覧が Tab の順をつなぎ直すと、切りかえの左右が「動かない」に書きかわるので、
## そのあとに呼ぶ。
func relink_tabs() -> void:
	if _first == null:
		return
	var line: Array[Control] = []
	line.assign(_tab_buttons)
	MyStageSetEdits.link_line(line, _below, _first)


## 作る画面・えらぶ窓・人数の画面のどれかを出しているか（出している間、一覧は Esc を受けない）。
func is_busy() -> bool:
	return editor.visible or _play.is_busy()


## ステージ集の画面を、全部閉じる（タッチに変わったとき）。
func close_all() -> void:
	_play.cancel()
	editor.hide()
	page.hide()


func _on_tab_toggled(pressed: bool, index: int) -> void:
	_update_marks()
	if pressed:
		tab_changed.emit(index == 1)


func _update_marks() -> void:
	for index: int in _tab_buttons.size():
		_tab_buttons[index].text = (TAB_MARK if _tab_buttons[index].button_pressed else "") + TAB_TEXTS[index]


func _on_play_pressed(row: MyStageSetRow) -> void:
	_start_play(row.entry.path, row.entry.stage_set, row.max_players)


func _on_editor_play_pressed(path: String) -> void:
	var parsed: StageSet.Parsed = StageSetStore.new(page.set_folder).read(path)
	if parsed.stage_set != null:
		_start_play(path, parsed.stage_set,
				StageSetCheck.max_players(parsed.stage_set, StageSetCheck.index_stages(page.stage_folder)))


func _start_play(path: String, stage_set: StageSet, max_players: int) -> void:
	var record: StageSetRecord = StageSetRecord.new(page.record_path)
	var file_name: String = path.get_file()
	_play.start(path, stage_set, record.reached_stage(file_name, stage_set.stage_count()),
			record.is_cleared(file_name), max_players)
