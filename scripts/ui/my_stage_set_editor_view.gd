class_name MyStageSetEditorView
extends Control
## ステージ集を作る画面（MyStageSetEditor）の、部品の並べ方とキーのつなぎ方（仕様書 8-2「ステージ集」）。
## 上から: [もどる] 名前 [名前][消す][遊ぶ] ／ 最初の残機 [－] 3 [＋]　[ならべる][記録を見る] ／ 見出し [＋ 新しく作る] ／
## 面の行 ／ 選んでいる面に効くボタンの列（MyStageSetBar）／ 知らせの行。
## 押したときにすることは、MyStageSetEditor がつなぐ（ここは、置くだけ）。

const MARGINS: Vector3 = MyStages.MARGINS
const SEPARATION: int = 8
const BACK_SIZE: Vector2 = Vector2(110.0, 46.0)
const SMALL_SIZE: Vector2 = Vector2(76.0, 46.0)
const STEP_SIZE: Vector2 = Vector2(46.0, 44.0)
const LIVES_VALUE_WIDTH: float = 40.0
const ROW_SEPARATION: int = 3
const MAKE_SIZE: Vector2 = Vector2(148.0, 40.0)

var back_button: Button = null
var name_label: Label = null
var rename_button: Button = null
var delete_button: Button = null
var play_button: Button = null
var lives_minus: Button = null
var lives_plus: Button = null
var lives_value: Label = null
var modes: MyStageSetStats = MyStageSetStats.new()
var caption: Label = null
## 見出しの右の「＋ 新しく作る」（ステージを作って、このステージ集に入れる）。
var make_button: Button = null
var scroll: ScrollContainer = ScrollContainer.new()
var rows: VBoxContainer = VBoxContainer.new()
var empty_label: Label = null
var bar: MyStageSetBar = MyStageSetBar.new()
var notice: Label = null


func _init() -> void:
	name = "View"
	set_anchors_preset(Control.PRESET_FULL_RECT)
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
	back_button = _add_button(top, "BackButton", MyStages.BACK_TEXT, BACK_SIZE)
	name_label = MyStageSetUi.make_label("", MyStageSetUi.NAME_FONT_SIZE, Color.WHITE)
	name_label.name = "NameLabel"
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name_label)
	rename_button = _add_button(top, "RenameButton", MyStageRow.RENAME_TEXT, SMALL_SIZE)
	delete_button = _add_button(top, "DeleteButton", MyStageSetTexts.DELETE_TEXT, SMALL_SIZE)
	play_button = _add_button(top, "PlayButton", MyStageRow.PLAY_TEXT, MyStageRow.PLAY_SIZES[0])
	StageMakerStyle.style_main_button(play_button)
	var lives: HBoxContainer = _add_line(content)
	lives.add_child(MyStageSetUi.make_caption(MyStageSetTexts.START_LIVES_LABEL))
	lives_minus = _add_button(lives, "LivesMinusButton", MyStageSetBar.MINUS_TEXT, STEP_SIZE)
	lives_value = MyStageSetUi.make_label("", MyStageSetUi.NAME_FONT_SIZE, Color.WHITE)
	lives_value.name = "LivesValue"
	lives_value.custom_minimum_size.x = LIVES_VALUE_WIDTH
	lives_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lives.add_child(lives_value)
	lives_plus = _add_button(lives, "LivesPlusButton", MyStageSetBar.PLUS_TEXT, STEP_SIZE)
	var gap: Control = Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lives.add_child(gap)
	lives.add_child(modes)
	caption = MyStageSetUi.make_label("", MyStageSetUi.TEXT_FONT_SIZE)
	caption.name = "Caption"
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var caption_line: HBoxContainer = _add_line(content)
	caption_line.add_child(caption)
	make_button = _add_button(caption_line, "MakeButton", MyStageSetTexts.MAKE_TEXT, MAKE_SIZE)
	MyStageHint.describe(make_button, MyStageSetTexts.MAKE_HINT)
	scroll.name = "StageScroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override(&"separation", ROW_SEPARATION)
	scroll.add_child(rows)
	content.add_child(scroll)
	empty_label = MyStageSetUi.make_label(MyStageSetTexts.EMPTY_TEXT, MyStages.EMPTY_FONT_SIZE, MyStages.HINT_COLOR)
	empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	empty_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	empty_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.add_child(empty_label)
	content.add_child(bar)
	notice = MyStageSetUi.make_label(MyStageSetTexts.SAVED_NOTICE)
	notice.name = "Notice"
	content.add_child(notice)


## 矢印キーと Tab を、この画面の中だけで回す。上の段と下の列は ←→、行は ↑↓。
func link_focus() -> void:
	var top: Array[Control] = [back_button, rename_button, delete_button, play_button]
	var lives: Array[Control] = [lives_minus, lives_plus]
	lives.append_array(modes.buttons())
	var stage_rows: Array[Control] = []
	stage_rows.assign(rows.get_children())
	var bar_buttons: Array[Control] = []
	bar_buttons.assign(bar.buttons())
	# 「記録を見る」の間は、「＋ 新しく作る」を出さない（面を足す所ではないため）。
	var makes: Array[Control] = []
	if make_button.visible:
		makes.append(make_button)
	DifficultySelect._link_focus(top + lives + makes + stage_rows + bar_buttons)
	var first_row: Control = stage_rows[0] if not stage_rows.is_empty() else bar_buttons[0]
	var below_lives: Control = make_button if make_button.visible else first_row
	var above_rows: Control = make_button if make_button.visible else lives_minus
	MyStageSetEdits.link_line(top, top[0], lives_minus)
	MyStageSetEdits.link_line(lives, back_button, below_lives)
	MyStageSetEdits.link_line(makes, lives_minus, first_row)
	for index: int in stage_rows.size():
		var row: Control = stage_rows[index]
		row.focus_neighbor_top = row.get_path_to(stage_rows[index - 1] if index > 0 else above_rows)
		row.focus_neighbor_bottom = row.get_path_to(stage_rows[index + 1] if index < stage_rows.size() - 1 else bar_buttons[0])
		row.focus_neighbor_left = row.get_path_to(row)
		row.focus_neighbor_right = row.get_path_to(row)


func _add_line(parent: Control) -> HBoxContainer:
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override(&"separation", MyStageSetBar.SEPARATION)
	parent.add_child(line)
	return line


func _add_button(parent: Control, node_name: String, text: String, button_size: Vector2) -> Button:
	var button: Button = MyStageSetUi.make_button(node_name, text, button_size)
	parent.add_child(button)
	return button
