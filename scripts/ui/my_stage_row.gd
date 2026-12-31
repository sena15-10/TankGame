class_name MyStageRow
extends PanelContainer
## 作ったステージの一覧（MyStages）の1行（仕様書 8-2）。左から、小さな絵・名前と中身・「消す」・「名前」・「編集」・「遊ぶ」。
## ・「消す」は、まちがえて押しにくいよう、「遊ぶ」からいちばん遠い左はしに置く。読めないファイルの行にも出す
## ・「名前」は、名前を変える窓を開く。PC だけに出す（スマホの画面は、まだ作っていない）
## ・敵か 1P のスタート位置がないステージは「遊ぶ」を押せなくして、わけを出す（ファイルを手で書きかえたときだけ起きる）
## ・読めないファイルは、名前のかわりにファイルの名前とわけを灰色で出し、ボタンは「消す」だけ出す（わけの頭に「！」を付けて、
## 　色だけに頼らずに分かるようにする）
## ・PC では、選んだ・マウスを乗せたボタンの説明が、画面の下の行に出る（MyStageHint）
## ・PC では、中身の下に、入っているステージ集の名前を出す（ステージ集は PC だけなので、タッチでは出さない）
## ボタンの上からなぞっても一覧が動くように、行の中の部品は、受けた指を親（一覧）へも通す（MOUSE_FILTER_PASS）。

signal play_pressed
signal edit_pressed
signal rename_pressed
signal delete_pressed

const PLAY_TEXT: String = "遊ぶ"
const EDIT_TEXT: String = "編集"
const RENAME_TEXT: String = "名前"
const DELETE_TEXT: String = "消す"
## 中身の行。%d に敵の数、%s に何人で遊べるかと、保存した日時が入る。
const DETAIL_FORMAT: String = "敵 %d台 ・ %s ・ %s"
## タッチのときは、ボタンが大きくて字の入る幅がせまいので、保存した日時の年（はじめの「2026/」）を出さない。
const TOUCH_TIME_SKIP: int = 5
const ONE_PLAYER_TEXT: String = "1人用"
const PLAYERS_FORMAT: String = "%d人まで"
const NOT_PLAYABLE_TEXT: String = "敵か 1P の位置がないので、まだ遊べません"
const BROKEN_FORMAT: String = "！読めません: %s"
## 画面の下の行に出す、ボタンの説明（MyStageHint）。
const RENAME_HINT: String = "名前＝このステージの名前を変える"
const DELETE_HINT: String = "消す＝このステージを消す（元にもどせない）"
const EDIT_HINT: String = "編集＝このステージを直す"
const PLAY_HINT: String = "遊ぶ＝このステージで遊ぶ"
## 小さな絵・名前・ボタンの大きさ。[PC, タッチ]。PC の絵は、1マス 3px ちょうど（切りかえの段を足しても、
## 見える行の数がへらない大きさ）。
const THUMB_SIZES: Array[Vector2] = [Vector2(78.0, 54.0), Vector2(117.0, 81.0)]
const NAME_FONT_SIZES: Array[int] = [22, 24]
const RENAME_SIZES: Array[Vector2] = [Vector2(64.0, 46.0), Vector2(96.0, 76.0)]
const DELETE_SIZES: Array[Vector2] = [Vector2(60.0, 46.0), Vector2(80.0, 76.0)]
const EDIT_SIZES: Array[Vector2] = [Vector2(96.0, 46.0), Vector2(108.0, 76.0)]
const PLAY_SIZES: Array[Vector2] = [Vector2(116.0, 46.0), Vector2(136.0, 76.0)]
const BUTTON_FONT_SIZES: Array[int] = [22, 26]
## 名前は20文字まで付けられる。この幅（px）に入らない長い名前は、1行に入る大きさまで字を小さくする。[PC, タッチ]。
## ただし MIN_NAME_FONT_SIZE より小さくはしない（それでも入らない分は「…」になる）。
const NAME_WIDTHS: Array[float] = [290.0, 250.0]
const MIN_NAME_FONT_SIZE: int = 16
const DETAIL_FONT_SIZE: int = 16
## 入っているステージ集の名前の行。中身の行より小さく、うすくする（行の高さを、なるべく変えないように）。
const SETS_FONT_SIZE: int = 13
const SETS_COLOR: Color = Color(0.66, 0.74, 0.82)
const SEPARATION: int = 12
const PANEL_COLOR: Color = Color(0.2, 0.19, 0.18)
const PANEL_EDGE_COLOR: Color = Color(0.42, 0.39, 0.36)
const PANEL_MARGIN: float = 8.0
const PANEL_CORNER_RADIUS: int = 6
const DETAIL_COLOR: Color = Color(0.82, 0.82, 0.82)
const BROKEN_COLOR: Color = Color(0.62, 0.62, 0.62)

var entry: CustomStageStore.Entry = null
## 読めないファイルの行では、小さな絵と、「消す」のほかのボタンは null。
var delete_button: Button = null
var rename_button: Button = null
var edit_button: Button = null
var play_button: Button = null
var _thumb: StageThumb = null
var _name_label: Label = null
var _detail_label: Label = null
## 入っているステージ集の名前の行。出さない行（読めないファイル・名前をもらっていない）では null。
var _sets_label: Label = null
## いまタッチの見た目か。
var _is_touch: bool = false


func _init(stage_entry: CustomStageStore.Entry, touch: bool, sets_text: String = "") -> void:
	entry = stage_entry
	mouse_filter = Control.MOUSE_FILTER_PASS
	add_theme_stylebox_override(&"panel", new_panel())
	var box: HBoxContainer = HBoxContainer.new()
	box.add_theme_constant_override(&"separation", SEPARATION)
	add_child(box)
	var is_broken: bool = not entry.error.is_empty()
	if not is_broken:
		_thumb = StageThumb.new(entry.data)
		box.add_child(_thumb)
	var texts: VBoxContainer = VBoxContainer.new()
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override(&"separation", 0)
	box.add_child(texts)
	_name_label = _add_label(texts, entry.file_name if is_broken else entry.stage_name,
			BROKEN_COLOR if is_broken else Color.WHITE)
	_detail_label = _add_label(texts, _detail_text(), BROKEN_COLOR if is_broken else DETAIL_COLOR)
	if not is_broken and not sets_text.is_empty():
		_sets_label = _add_label(texts, sets_text, SETS_COLOR)
		_sets_label.name = "SetsLabel"
		_sets_label.add_theme_font_size_override(&"font_size", SETS_FONT_SIZE)
	delete_button = _add_button(box, "DeleteButton", DELETE_TEXT, delete_pressed)
	MyStageHint.describe(delete_button, DELETE_HINT)
	if not is_broken:
		rename_button = _add_button(box, "RenameButton", RENAME_TEXT, rename_pressed)
		edit_button = _add_button(box, "EditButton", EDIT_TEXT, edit_pressed)
		play_button = _add_button(box, "PlayButton", PLAY_TEXT, play_pressed)
		MyStageHint.describe(rename_button, RENAME_HINT)
		MyStageHint.describe(edit_button, EDIT_HINT)
		MyStageHint.describe(play_button, PLAY_HINT)
		play_button.disabled = not _is_playable()
		# 押せないときは、Enter や矢印キーの選択が止まらないようにする。
		play_button.focus_mode = Control.FOCUS_NONE if play_button.disabled else Control.FOCUS_ALL
	_apply_look(touch)


## 押せるボタン（左から）。読めないファイルの行では「消す」だけ。
func buttons() -> Array[Button]:
	var pressable: Array[Button] = []
	for button: Button in [delete_button, rename_button, edit_button, play_button] as Array[Button]:
		if button != null and not button.disabled and button.visible:
			pressable.append(button)
	return pressable


## となりの行 other のボタン button から、上下の矢印キーで移ってくるボタン。「名前」の列なら「名前」、「編集」の列なら「編集」。
## 「遊ぶ」を押せない行の「編集」からは「遊ぶ」へ移る（その行を通ったあとも、「遊ぶ」の列を進めるように）。
## 「消す」の列なら「消す」。読めないファイルの行では、いつも「消す」。
func button_beside(other: MyStageRow, button: Button) -> Button:
	if button == other.delete_button or edit_button == null:
		return delete_button
	if button == other.rename_button and rename_button.visible:
		return rename_button
	return main_button() if button == other.main_button() else edit_button


## この行で、はじめに選んでおくボタン（遊べるなら「遊ぶ」）。読めないファイルの行では「消す」。
func main_button() -> Button:
	if edit_button == null:
		return delete_button
	return edit_button if play_button.disabled else play_button


## タッチの見た目か PC の見た目にする。変わらないときは何もしない（付け直すたびに、字の形を作り直して重いため）。
func set_touch(touch: bool) -> void:
	if touch != _is_touch:
		_apply_look(touch)


## PC のボタンは、編集画面と同じ見た目（「遊ぶ」は「テストプレイ」と同じ緑）。タッチのときは、ボタンと字を大きくし、
## 「遊ぶ」を、ほかの重ねる画面の「先へ進むボタン」と同じ黄色にする。
func _apply_look(touch: bool) -> void:
	_is_touch = touch
	var index: int = 1 if touch else 0
	var width: float = _name_label.get_theme_font(&"font").get_string_size(_name_label.text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_FONT_SIZES[index]).x
	_name_label.add_theme_font_size_override(&"font_size", maxi(MIN_NAME_FONT_SIZE,
			floori(NAME_FONT_SIZES[index] * minf(NAME_WIDTHS[index] / maxf(width, 1.0), 1.0))))
	delete_button.custom_minimum_size = DELETE_SIZES[index]
	delete_button.add_theme_font_size_override(&"font_size", BUTTON_FONT_SIZES[index])
	if touch:
		StageMakerStyle.unstyle_button(delete_button)
	else:
		StageMakerStyle.style_button(delete_button)
	if edit_button == null:
		return
	_detail_label.text = _detail_text()
	if _sets_label != null:
		_sets_label.visible = not touch
	_thumb.custom_minimum_size = THUMB_SIZES[index]
	rename_button.custom_minimum_size = RENAME_SIZES[index]
	rename_button.visible = not touch
	edit_button.custom_minimum_size = EDIT_SIZES[index]
	play_button.custom_minimum_size = PLAY_SIZES[index]
	for button: Button in [rename_button, edit_button, play_button] as Array[Button]:
		button.add_theme_font_size_override(&"font_size", BUTTON_FONT_SIZES[index])
	if touch:
		StageMakerStyle.unstyle_button(edit_button)
		StageMakerStyle.unstyle_button(play_button)
		TouchMenuLook.paint(play_button, TouchMenuLook.PRIMARY_COLOR)
	else:
		StageMakerStyle.style_button(rename_button)
		StageMakerStyle.style_button(edit_button)
		StageMakerStyle.style_main_button(play_button)


func _is_playable() -> bool:
	return StageEditProblem.for_play(entry.data).is_empty()


func _detail_text() -> String:
	if not entry.error.is_empty():
		return BROKEN_FORMAT % entry.error
	if not _is_playable():
		return NOT_PLAYABLE_TEXT
	var starts: int = StageEditProblem.start_count(entry.data)
	return DETAIL_FORMAT % [entry.data.enemy_cells.size(),
			ONE_PLAYER_TEXT if starts <= GameStart.MIN_PLAYERS else PLAYERS_FORMAT % starts,
			CustomStageStore.format_time(entry.modified).substr(TOUCH_TIME_SKIP if _is_touch else 0)]


func _add_label(parent: Control, text: String, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_font_size_override(&"font_size", DETAIL_FONT_SIZE)
	# 長い字で行の幅が広がって、ボタンが画面の外へ押し出されないように（入らない分は「…」になる）。
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	parent.add_child(label)
	return label


func _add_button(parent: Control, node_name: String, text: String, pressed_signal: Signal) -> Button:
	var button: Button = Button.new()
	button.name = node_name
	button.text = text
	button.mouse_filter = Control.MOUSE_FILTER_PASS
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(func() -> void: pressed_signal.emit())
	parent.add_child(button)
	return button


## 行の地（ステージ集の一覧の行 MyStageSetRow も、同じ見た目にする）。
static func new_panel() -> StyleBoxFlat:
	var panel: StyleBoxFlat = StyleBoxFlat.new()
	panel.bg_color = PANEL_COLOR
	panel.border_color = PANEL_EDGE_COLOR
	panel.set_border_width_all(1)
	panel.set_corner_radius_all(PANEL_CORNER_RADIUS)
	panel.set_content_margin_all(PANEL_MARGIN)
	return panel
