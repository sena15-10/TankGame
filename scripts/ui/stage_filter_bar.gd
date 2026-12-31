class_name StageFilterBar
extends HBoxContainer
## 作ったステージの一覧と「面を入れる」の窓の、しぼりこみの段（仕様書 8-2）。左から、ステージ集でしぼるえらび
## （「すべてのステージ」「どこにも入っていない」「「名前」に入っている」）と、名前でさがす欄。
## 何でしぼるかは StageFilter が持つ。変わったら filter_changed で知らせるだけにして、並べ直すのは、使う画面がする。

## しぼりこみが変わった。
signal filter_changed

const ALL_TEXT: String = "すべてのステージ"
const UNUSED_TEXT: String = "どこにも入っていない"
const SET_FORMAT: String = "「%s」に入っている"
const SEARCH_PLACEHOLDER: String = "名前でさがす"
const OPTION_HINT: String = "しぼりこみ＝えらんだステージ集のステージだけを出す"
const SEARCH_HINT: String = "名前でさがす＝打った字が名前に入っているステージだけを出す"
## さがす字の長さの上限（ステージの名前と同じ）。
const SEARCH_MAX_LENGTH: int = 20
const OPTION_SIZE: Vector2 = Vector2(232.0, 46.0)
const SEARCH_SIZE: Vector2 = Vector2(210.0, 46.0)
const FONT_SIZE: int = 18
const SEPARATION: int = 10

var filter: StageFilter = StageFilter.new()
var option: OptionButton = OptionButton.new()
var search: LineEdit = LineEdit.new()
## えらびの行と同じ順番の、StageFilter.choice の値。
var _choices: Array[String] = []


func _init() -> void:
	name = "FilterBar"
	add_theme_constant_override(&"separation", SEPARATION)
	option.name = "FilterOption"
	option.custom_minimum_size = OPTION_SIZE
	# 長い名前のステージ集があっても、段の幅を広げない（入らない分は「…」になる）。
	option.fit_to_longest_item = false
	option.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	option.add_theme_font_size_override(&"font_size", FONT_SIZE)
	option.get_popup().add_theme_font_size_override(&"font_size", FONT_SIZE)
	StageMakerStyle.style_button(option)
	MyStageHint.describe(option, OPTION_HINT)
	option.item_selected.connect(_on_item_selected)
	add_child(option)
	search.name = "SearchEdit"
	search.custom_minimum_size = SEARCH_SIZE
	search.placeholder_text = SEARCH_PLACEHOLDER
	search.max_length = SEARCH_MAX_LENGTH
	search.clear_button_enabled = true
	search.add_theme_font_size_override(&"font_size", FONT_SIZE)
	MyStageHint.describe(search, SEARCH_HINT)
	search.text_changed.connect(_on_text_changed)
	add_child(search)


## set_folder のステージ集を読み直して、えらびを作り直す。えらんでいたものは、えらんだままにする。
func refresh(set_folder: String) -> void:
	filter.read_sets(set_folder)
	_choices = [StageFilter.ALL, StageFilter.UNUSED]
	option.clear()
	option.add_item(ALL_TEXT)
	option.add_item(UNUSED_TEXT)
	for set_file: String in filter.set_files:
		option.add_item(SET_FORMAT % filter.set_names[set_file])
		_choices.append(set_file)
	option.select(maxi(_choices.find(filter.choice), 0))
	if search.text != filter.query:
		search.text = filter.query


## しぼりこみを、やめる（「すべてのステージ」にして、さがす字を消す）。知らせは出さない。
func reset() -> void:
	filter.choice = StageFilter.ALL
	filter.query = ""
	search.text = ""
	if option.item_count > 0:
		option.select(0)


## キーの選択をつなぐ。beside（左どなりのボタン）と同じ上下へ移り、Tab は beside → えらび → さがす欄 → beside の次。
func link_focus(beside: Control) -> void:
	var upper: Control = beside.get_node(beside.focus_neighbor_top) as Control
	var lower: Control = beside.get_node(beside.focus_neighbor_bottom) as Control
	var after: Control = beside.get_node(beside.focus_next) as Control
	if after == option:
		after = search.get_node(search.focus_next) as Control
	var line: Array[Control] = [beside, option, search]
	for index: int in line.size():
		var control: Control = line[index]
		control.focus_neighbor_left = control.get_path_to(line[maxi(index - 1, 0)])
		control.focus_neighbor_right = control.get_path_to(line[mini(index + 1, line.size() - 1)])
		control.focus_neighbor_top = control.get_path_to(upper)
		control.focus_neighbor_bottom = control.get_path_to(lower)
		control.focus_previous = control.get_path_to(line[index - 1]) if index > 0 else control.focus_previous
		control.focus_next = control.get_path_to(line[index + 1] if index < line.size() - 1 else after)
	after.focus_previous = after.get_path_to(search)


func _on_item_selected(index: int) -> void:
	filter.choice = _choices[index]
	filter_changed.emit()


func _on_text_changed(text: String) -> void:
	filter.query = text
	filter_changed.emit()
