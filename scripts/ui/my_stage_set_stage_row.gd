class_name MyStageSetStageRow
extends Button
## ステージ集を作る画面（MyStageSetEditor）の、面の1行（仕様書 8-2「ステージ集」）。左から、番号・小さな絵・名前と中身。
## 行ぜんたいが1つのボタンで、選んだ（クリックした・キーで選んだ）行が「選んでいる面」になり、黄色の太いわくと、
## 番号の頭の「▶」で示す。行の中にはボタンを置かない（選んだ面に効くボタンは、画面の下の列にある）。
## 見つからない・読めないステージの面は、絵のかわりに「？」、名前の所に「！」付きのわけを出す（勝手に外さない）。

const ROW_HEIGHT: float = 62.0
const THUMB_SIZE: Vector2 = Vector2(52.0, 36.0)
const NUMBER_WIDTH: float = 52.0
const NAME_WIDTH: float = 560.0
const SEPARATION: int = 10
## 行の中身の、左右と上下のすきま（px）。
const MARGIN: Vector2 = Vector2(8.0, 2.0)
const SELECTED_MARK: String = "▶"
const NUMBER_FORMAT: String = "%s %d"
## 遊べない面の、名前の所に出す字。%s は、ファイルの名前か、ステージの名前。
const MISSING_FORMAT: String = "！見つかりません（%s）"
const BROKEN_FORMAT: String = "！読めません（%s）"
const NOT_PLAYABLE_FORMAT: String = "%s ！まだ遊べません"

## この面のステージのファイル名。
var file_name: String = ""
var _number_label: Label = null
var _detail_label: Label = null


func _init(stage_file: String, entry: CustomStageStore.Entry, group: ButtonGroup) -> void:
	file_name = stage_file
	toggle_mode = true
	button_group = group
	custom_minimum_size.y = ROW_HEIGHT
	StageMakerStyle.style_button(self)
	var box: HBoxContainer = HBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override(&"separation", SEPARATION)
	add_child(box)
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	box.offset_left = MARGIN.x
	box.offset_right = -MARGIN.x
	box.offset_top = MARGIN.y
	box.offset_bottom = -MARGIN.y
	_number_label = MyStageSetUi.make_label("", MyStageSetUi.NAME_FONT_SIZE, Color.WHITE)
	_number_label.custom_minimum_size.x = NUMBER_WIDTH
	_number_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	box.add_child(_number_label)
	box.add_child(MyStageSetUi.make_thumb(entry, THUMB_SIZE))
	var texts: VBoxContainer = VBoxContainer.new()
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.add_theme_constant_override(&"separation", -4)
	box.add_child(texts)
	var is_ok: bool = entry != null and entry.error.is_empty() and StageEditProblem.for_play(entry.data).is_empty()
	var name_label: Label = MyStageSetUi.make_label(_name_text(entry), MyStageSetUi.NAME_FONT_SIZE,
			Color.WHITE if is_ok else MyStageSetUi.PROBLEM_COLOR)
	name_label.name = "NameLabel"
	MyStageSetUi.fit_name(name_label, NAME_WIDTH)
	texts.add_child(name_label)
	_detail_label = MyStageSetUi.make_label("")
	_detail_label.name = "DetailLabel"
	texts.add_child(_detail_label)
	toggled.connect(func(_on: bool) -> void: _update_number())


## 面の番号（1 から）と、2行目の字を入れる。
func set_stage(number: int, detail: String) -> void:
	set_meta(&"number", number)
	_detail_label.text = detail
	_update_number()


func detail_text() -> String:
	return _detail_label.text


func _update_number() -> void:
	_number_label.text = NUMBER_FORMAT % [SELECTED_MARK if button_pressed else "", int(get_meta(&"number", 0))]


func _name_text(entry: CustomStageStore.Entry) -> String:
	if entry == null:
		return MISSING_FORMAT % file_name
	if not entry.error.is_empty():
		return BROKEN_FORMAT % file_name
	if not StageEditProblem.for_play(entry.data).is_empty():
		return NOT_PLAYABLE_FORMAT % entry.stage_name
	return entry.stage_name
