class_name MyStageSetRow
extends PanelContainer
## ステージ集の一覧（MyStageSetPage）の1行（仕様書 8-2「ステージ集」）。左から、1面目の小さな絵・名前と中身・
## 「名前」・「編集」・「遊ぶ」。作ったステージの一覧の行（MyStageRow）と同じ大きさ・同じ並び。
## ・遊べないステージ集（面がない・面のステージが見つからないなど）は、「遊ぶ」を出したまま押せなくして、わけを出す
## ・読めないファイルは、名前のかわりにファイルの名前とわけを灰色で出し、ボタンは出さない

signal play_pressed
signal edit_pressed
signal rename_pressed

## 中身の行。「全 5面 ・ 残機 3 ・ 3面目まで」。
const DETAIL_FORMAT: String = "全 %d面 ・ 残機 %d ・ %s"
const REACHED_FORMAT: String = "%d面目まで"
const CLEARED_TEXT: String = "全部クリア！"
const PLAYERS_FORMAT: String = " ・ %d人まで"
const RENAME_HINT: String = "名前＝このステージ集の名前を変える"
const EDIT_HINT: String = "編集＝面の順番と残機を決める"
const EDIT_FIX_HINT: String = "編集＝面を外したり、入れたりして直す"
const PLAY_HINT: String = "遊ぶ＝このステージ集を、つづけて遊ぶ"
const NAME_WIDTH: float = 340.0

var entry: StageSetStore.Entry = null
## 遊べないわけ（遊べるなら空）と、何人まで遊べるか。
var problem: String = ""
var max_players: int = GameStart.MIN_PLAYERS
## 読めないファイルの行では、ボタンは null。
var rename_button: Button = null
var edit_button: Button = null
var play_button: Button = null


func _init(set_entry: StageSetStore.Entry, stages: Dictionary[String, CustomStageStore.Entry],
		record: StageSetRecord) -> void:
	entry = set_entry
	add_theme_stylebox_override(&"panel", MyStageRow.new_panel())
	var box: HBoxContainer = HBoxContainer.new()
	box.add_theme_constant_override(&"separation", MyStageRow.SEPARATION)
	add_child(box)
	var stage_set: StageSet = entry.stage_set
	var is_broken: bool = stage_set == null
	var first: CustomStageStore.Entry = null
	if not is_broken and stage_set.stage_count() > 0:
		first = stages.get(stage_set.stage_files[0])
	box.add_child(MyStageSetUi.make_thumb(first, MyStageRow.THUMB_SIZES[0]))
	var texts: VBoxContainer = VBoxContainer.new()
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override(&"separation", 0)
	box.add_child(texts)
	var name_label: Label = MyStageSetUi.make_label(entry.file_name if is_broken else stage_set.set_name,
			MyStageSetUi.NAME_FONT_SIZE, MyStageRow.BROKEN_COLOR if is_broken else Color.WHITE)
	name_label.name = "NameLabel"
	MyStageSetUi.fit_name(name_label, NAME_WIDTH)
	texts.add_child(name_label)
	if is_broken:
		texts.add_child(MyStageSetUi.make_label(MyStageRow.BROKEN_FORMAT % entry.error, MyStageSetUi.TEXT_FONT_SIZE,
				MyStageRow.BROKEN_COLOR))
		return
	problem = StageSetCheck.problem(stage_set, stages)
	max_players = StageSetCheck.max_players(stage_set, stages)
	var detail: Label = MyStageSetUi.make_label(_detail_text(record), MyStageSetUi.TEXT_FONT_SIZE,
			MyStageSetUi.TEXT_COLOR if problem.is_empty() else MyStageSetUi.PROBLEM_COLOR)
	detail.name = "DetailLabel"
	texts.add_child(detail)
	rename_button = _add_button(box, "RenameButton", MyStageRow.RENAME_TEXT, MyStageRow.RENAME_SIZES[0], rename_pressed)
	edit_button = _add_button(box, "EditButton", MyStageRow.EDIT_TEXT, MyStageRow.EDIT_SIZES[0], edit_pressed)
	play_button = _add_button(box, "PlayButton", MyStageRow.PLAY_TEXT, MyStageRow.PLAY_SIZES[0], play_pressed)
	StageMakerStyle.style_main_button(play_button)
	play_button.disabled = not problem.is_empty()
	# 押せないときは、Enter や矢印キーの選択が止まらないようにする。
	play_button.focus_mode = Control.FOCUS_NONE if play_button.disabled else Control.FOCUS_ALL
	MyStageHint.describe(rename_button, RENAME_HINT)
	MyStageHint.describe(edit_button, EDIT_HINT if problem.is_empty() else EDIT_FIX_HINT)
	MyStageHint.describe(play_button, PLAY_HINT)


## 押せるボタン（左から）。読めないファイルの行では空。
func buttons() -> Array[Button]:
	var pressable: Array[Button] = []
	for button: Button in [rename_button, edit_button, play_button] as Array[Button]:
		if button != null and not button.disabled:
			pressable.append(button)
	return pressable


## この行で、はじめに選んでおくボタン（遊べるなら「遊ぶ」）。読めないファイルの行では null。
func main_button() -> Button:
	return edit_button if play_button == null or play_button.disabled else play_button


func _detail_text(record: StageSetRecord) -> String:
	if not problem.is_empty():
		return MyStageSetUi.PROBLEM_MARK + problem
	var stage_set: StageSet = entry.stage_set
	var progress: String = CLEARED_TEXT if record.is_cleared(entry.file_name) \
			else REACHED_FORMAT % record.reached_stage(entry.file_name, stage_set.stage_count())
	var text: String = DETAIL_FORMAT % [stage_set.stage_count(), stage_set.start_lives, progress]
	return text + (PLAYERS_FORMAT % max_players if max_players > GameStart.MIN_PLAYERS else "")


func _add_button(parent: Control, node_name: String, text: String, button_size: Vector2, pressed_signal: Signal) -> Button:
	var button: Button = MyStageSetUi.make_button(node_name, text, button_size)
	button.pressed.connect(func() -> void: pressed_signal.emit())
	parent.add_child(button)
	return button
