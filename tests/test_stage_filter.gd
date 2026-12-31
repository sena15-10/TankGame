extends Node
## 作ったステージのしぼりこみ（StageFilter・StageFilterBar・MyStages・MyStageSetPicker。仕様書 8-2）の確認用。
## 自分でステージとステージ集のファイルを作って、次のことを自動で調べて OK / NG を出す:
## ・数える: 「すべて」「どこにも入っていない」「ステージ集」と、名前の字（大文字・小文字は分けない）で、合うステージが決まる。
## 　なくなったステージ集をえらんでいたら、「すべて」にもどる
## ・行: 一覧の行に、入っているステージ集の名前が出る（2つに入っていれば両方。入っていなければ「入っていない」）
## ・しぼる: えらびと、さがす欄で、行がへる。合うものがなければ、わけが出る。さがす欄を選んだままで、行だけが変わる
## ・窓: 「面を入れる」の窓でも、しぼりこめる。開き直すと「すべて」にもどる
## ・キー: 「＋ 新しく作る」から → で、えらび、さがす欄へ移る。↓ で、いちばん上の行へ移る
## ・タッチ: タッチでは、しぼりこみの段と、行のステージ集の名前が消え、しぼりこみは「すべて」にもどる。PC にもどすと出る
## 本物の保存場所はよごさないよう、確認用の場所を使い、終わったら消す。

const FOLDER: String = "user://test_stage_filter_stages"
const SET_FOLDER: String = "user://test_stage_filter_sets"
const RECORD_PATH: String = "user://test_stage_filter_records.cfg"
## ステージのファイルと名前。01 と 02 は「冒険」に、02 は「おまけ」にも入れる。03 と 04 は、どこにも入れない。
const NAMES: Dictionary[String, String] = {
	"my_stage_01.txt": "赤い門",
	"my_stage_02.txt": "川の橋",
	"my_stage_03.txt": "Boss の部屋",
	"my_stage_04.txt": "赤い川",
}
const SET_A: String = "set_01.txt"
const SET_B: String = "set_02.txt"

var _stages: MyStages = null


func _ready() -> void:
	TouchControls.active = false
	WideFrame.install(get_tree())
	TouchControls.install(get_tree())
	TouchTexts.install(get_tree())
	_clean()
	for file_name: String in NAMES:
		var data: StageData = StageEdit.make_new()
		StageEdit.place_enemy(data, "gray", Vector2i(22, 3), 8)
		CustomStageStore.new(FOLDER).write(FOLDER.path_join(file_name), data, NAMES[file_name])
	_write_set(SET_A, "冒険", ["my_stage_01.txt", "my_stage_02.txt"])
	_write_set(SET_B, "おまけ", ["my_stage_02.txt"])
	_stages = MyStages.new()
	_stages.folder = FOLDER
	_stages.set_folder = SET_FOLDER
	_stages.set_record_path = RECORD_PATH
	add_child(_stages)
	var results: PackedStringArray = PackedStringArray()
	for item: Array in [["数える", _check_logic], ["行", _check_rows], ["しぼる", _check_filter], ["窓", _check_picker],
			["キー", _check_keys], ["タッチ", _check_touch]]:
		var ok: bool = await (item[1] as Callable).call()
		results.append("%s %s" % [item[0], "OK" if ok else "NG"])
	print("ステージのしぼりこみの確認: " + " / ".join(results))
	var label: Label = Label.new()
	label.text = " / ".join(results)
	add_child(label)
	_stages.hide()
	TouchControls.active = false
	_clean()


func _check_logic() -> bool:
	var filter: StageFilter = StageFilter.new()
	filter.read_sets(SET_FOLDER)
	var all: bool = _matched(filter) == ["my_stage_01.txt", "my_stage_02.txt", "my_stage_03.txt", "my_stage_04.txt"] \
			and not filter.is_active()
	filter.choice = StageFilter.UNUSED
	var unused: bool = _matched(filter) == ["my_stage_03.txt", "my_stage_04.txt"] and filter.is_active()
	filter.choice = SET_A
	var in_set: bool = _matched(filter) == ["my_stage_01.txt", "my_stage_02.txt"]
	filter.query = " 川 "
	var both: bool = _matched(filter) == ["my_stage_02.txt"]
	filter.choice = StageFilter.ALL
	var word: bool = _matched(filter) == ["my_stage_02.txt", "my_stage_04.txt"]
	filter.query = "boss"
	var letters: bool = _matched(filter) == ["my_stage_03.txt"]
	filter.query = ""
	var labels: bool = filter.label_of("my_stage_01.txt") == "ステージ集: 冒険" \
			and filter.label_of("my_stage_02.txt") == "ステージ集: 冒険・おまけ" \
			and filter.label_of("my_stage_03.txt") == StageFilter.UNUSED_LABEL
	# えらんでいたステージ集がなくなったら、「すべて」にもどる。
	filter.choice = "set_09.txt"
	filter.read_sets(SET_FOLDER)
	var stale: bool = filter.choice == StageFilter.ALL
	if not (all and unused and in_set and both and word and letters and labels and stale):
		print("  数える: すべて %s・入っていない %s・ステージ集 %s・両方 %s・字 %s・英字 %s・行の字 %s・なくなった %s" % [
				all, unused, in_set, both, word, letters, labels, stale])
	return all and unused and in_set and both and word and letters and labels and stale


func _check_rows() -> bool:
	_stages.open("")
	await _frames(12)
	var texts: Dictionary[String, String] = {}
	for row: MyStageRow in _stages._list.rows_with_buttons():
		var label: Label = row.find_child("SetsLabel", true, false) as Label
		texts[row.entry.file_name] = label.text if label != null and label.is_visible_in_tree() else ""
	var ok: bool = texts == {"my_stage_01.txt": "ステージ集: 冒険", "my_stage_02.txt": "ステージ集: 冒険・おまけ",
			"my_stage_03.txt": StageFilter.UNUSED_LABEL, "my_stage_04.txt": StageFilter.UNUSED_LABEL} \
			and _bar().is_visible_in_tree() and _bar().option.item_count == 4 \
			and _bar().option.get_item_text(2) == "「冒険」に入っている"
	if not ok:
		print("  行: %s・段 %s・えらび %d" % [texts, _bar().is_visible_in_tree(), _bar().option.item_count])
	return ok


func _check_filter() -> bool:
	_choose(1)
	await _frames(6)
	var unused: bool = _shown() == ["my_stage_03.txt", "my_stage_04.txt"]
	_choose(3)
	await _frames(6)
	var in_set: bool = _shown() == ["my_stage_02.txt"]
	_choose(0)
	_bar().search.grab_focus()
	_type("赤")
	await _frames(6)
	var word: bool = _shown() == ["my_stage_01.txt", "my_stage_04.txt"] \
			and get_viewport().gui_get_focus_owner() == _bar().search
	_type("どこにもない名前")
	await _frames(6)
	var none: bool = _shown().is_empty() and not _stages._list.visible and _stages._empty_label.visible \
			and _stages._empty_label.text == MyStages.NO_MATCH_TEXT and _bar().is_visible_in_tree()
	_type("")
	await _frames(6)
	var back: bool = _shown().size() == NAMES.size() and _stages._list.visible and not _stages._empty_label.visible
	# しぼりこんだまま開き直しても、しぼりこみは残る（名前を変えた・消したあとも、同じ見え方のままに）。
	_choose(2)
	_stages.open("")
	await _frames(12)
	var kept: bool = _shown() == ["my_stage_01.txt", "my_stage_02.txt"] and _bar().option.selected == 2
	_choose(0)
	await _frames(6)
	if not (unused and in_set and word and none and back and kept):
		print("  しぼる: 入っていない %s・ステージ集 %s・字 %s・なし %s・もどす %s・残る %s（%s）" % [unused, in_set, word, none,
				back, kept, _shown()])
	return unused and in_set and word and none and back and kept


func _check_picker() -> bool:
	var picker: MyStageSetPicker = MyStageSetPicker.new()
	add_child(picker)
	var stage_set: StageSet = StageSetStore.new(SET_FOLDER).read(SET_FOLDER.path_join(SET_B)).stage_set
	picker.ask(stage_set, StageSetCheck.index_stages(FOLDER), SET_FOLDER)
	await _frames(3)
	var list: ItemList = picker.find_child("StageList", true, false) as ItemList
	var all: bool = list.item_count == NAMES.size()
	picker.filter_bar.option.select(1)
	picker.filter_bar.option.item_selected.emit(1)
	# 窓は新しい順に並ぶので、順番は見ないで、入っているものだけを比べる。
	var picked: Array[String] = picker._files.duplicate()
	picked.sort()
	var unused: bool = list.item_count == 2 and picked == (["my_stage_03.txt", "my_stage_04.txt"] as Array[String])
	picker.filter_bar.search.text = "部屋"
	picker.filter_bar.search.text_changed.emit("部屋")
	var word: bool = list.item_count == 1 and list.is_selected(0) and not picker.get_ok_button().disabled
	picker.filter_bar.search.text = "ない"
	picker.filter_bar.search.text_changed.emit("ない")
	var none: bool = list.item_count == 1 and list.get_item_text(0) == MyStageSetPicker.EMPTY_TEXT \
			and picker.get_ok_button().disabled
	picker.hide()
	picker.ask(stage_set, StageSetCheck.index_stages(FOLDER), SET_FOLDER)
	await _frames(3)
	var reset: bool = list.item_count == NAMES.size() and picker.filter_bar.option.selected == 0 \
			and picker.filter_bar.search.text.is_empty()
	picker.hide()
	picker.queue_free()
	if not (all and unused and word and none and reset):
		print("  窓: すべて %s・入っていない %s・字 %s・なし %s・開き直す %s" % [all, unused, word, none, reset])
	return all and unused and word and none and reset


func _check_keys() -> bool:
	_stages.open("")
	await _frames(12)
	var new_button: Button = _stages._new_button
	var first: Button = _stages._list.rows_with_buttons()[0].main_button()
	var ok: bool = new_button.find_valid_focus_neighbor(SIDE_RIGHT) == _bar().option \
			and _bar().option.find_valid_focus_neighbor(SIDE_RIGHT) == _bar().search \
			and _bar().option.find_valid_focus_neighbor(SIDE_LEFT) == new_button \
			and _bar().option.find_valid_focus_neighbor(SIDE_BOTTOM) == first \
			and _bar().search.find_valid_focus_neighbor(SIDE_BOTTOM) == first \
			and _bar().option.find_valid_focus_neighbor(SIDE_TOP) == new_button.find_valid_focus_neighbor(SIDE_TOP) \
			and new_button.find_next_valid_focus() == _bar().option and _bar().option.find_next_valid_focus() == _bar().search \
			and _bar().search.find_next_valid_focus() == _stages._list.rows_with_buttons()[0].buttons()[0]
	if not ok:
		print("  キー: NG（→ %s・Tab %s %s）" % [new_button.find_valid_focus_neighbor(SIDE_RIGHT), new_button.find_next_valid_focus(),
				_bar().search.find_next_valid_focus()])
	return ok


func _check_touch() -> bool:
	_choose(1)
	await _frames(6)
	TouchControls.active = true
	await _frames(10)
	var touch: bool = not _bar().is_visible_in_tree() and _shown().size() == NAMES.size() \
			and not _bar().filter.is_active() and _visible_set_labels() == 0
	TouchControls.active = false
	await _frames(10)
	var pc: bool = _bar().is_visible_in_tree() and _bar().option.selected == 0 and _visible_set_labels() == NAMES.size()
	if not (touch and pc):
		print("  タッチ: タッチ %s（段 %s・行 %d・名前 %d）・PC %s（段 %s・名前 %d）" % [touch, _bar().is_visible_in_tree(),
				_shown().size(), _visible_set_labels(), pc, _bar().is_visible_in_tree(), _visible_set_labels()])
	return touch and pc


func _bar() -> StageFilterBar:
	return _stages._filter_bar


## えらびの index 番目をえらぶ（人がえらんだときと同じ知らせを出す）。
func _choose(index: int) -> void:
	_bar().option.select(index)
	_bar().option.item_selected.emit(index)


## さがす欄の字を text にする（人が打ったときと同じ知らせを出す）。
func _type(text: String) -> void:
	_bar().search.text = text
	_bar().search.text_changed.emit(text)


## 一覧に出ている行のファイル名（名前の順）。
func _shown() -> Array[String]:
	var files: Array[String] = []
	if _stages._list.visible:
		for row: MyStageRow in _stages._list.rows_with_buttons():
			files.append(row.entry.file_name)
	files.sort()
	return files


func _visible_set_labels() -> int:
	var count: int = 0
	for row: MyStageRow in _stages._list.rows_with_buttons():
		var label: Label = row.find_child("SetsLabel", true, false) as Label
		if label != null and label.is_visible_in_tree():
			count += 1
	return count


func _matched(filter: StageFilter) -> Array[String]:
	var files: Array[String] = []
	for entry: CustomStageStore.Entry in CustomStageStore.new(FOLDER).list():
		if filter.matches(entry):
			files.append(entry.file_name)
	files.sort()
	return files


func _write_set(file_name: String, title: String, files: Array[String]) -> void:
	var stage_set: StageSet = StageSet.new()
	stage_set.set_name = title
	for stage_file: String in files:
		stage_set.add_stage(stage_file)
	StageSetStore.new(SET_FOLDER).write(SET_FOLDER.path_join(file_name), stage_set)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _clean() -> void:
	for folder: String in [FOLDER, SET_FOLDER] as Array[String]:
		if DirAccess.dir_exists_absolute(folder):
			for file_name: String in DirAccess.get_files_at(folder):
				DirAccess.remove_absolute(folder.path_join(file_name))
			DirAccess.remove_absolute(folder)
	if FileAccess.file_exists(RECORD_PATH):
		DirAccess.remove_absolute(RECORD_PATH)
