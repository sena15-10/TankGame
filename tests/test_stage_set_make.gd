extends Node
## ステージ集の画面から、ステージを作る・直す流れ（StageSetMake・MyStageSetEditor・MyStages・Title。仕様書 8-2）の確認用。
## 自分でステージとステージ集のファイルを作って、次のことを自動で調べて OK / NG を出す:
## ・ボタン: 「＋ 新しく作る」は、ステージ集のファイルと空の場所を知らせる。「編集」は、選んでいる面のステージの場所を
## 　知らせる。ファイルがなくなった面の「編集」は、知らせずに、わけを出す。「記録を見る」の間は「＋ 新しく作る」を隠す
## ・入れる: 編集画面からもどるとき、保存したステージが、ステージ集のいちばん後ろに入る。「全部クリア」の印は消える。
## 　保存していない・もう入っている・ステージ集から来ていないときは、入れない
## ・もどる: もどったとき、ステージ集の画面が開き、入れた面が選ばれていて、「入れました」と出る
## ・タイトル: タイトルが、行き先（どのステージ集のために、どのステージを開くか）を覚える。ふつうの「＋ 新しく作る」では忘れる
## ・キー: 「＋ 新しく作る」へ、いちばん上の面から ↑ で行ける。↓ でもどる
## 本物の保存場所はよごさないよう、確認用の場所を使い、終わったら消す。

const FOLDER: String = "user://test_stage_set_make_stages"
const SET_FOLDER: String = "user://test_stage_set_make_sets"
const RECORD_PATH: String = "user://test_stage_set_make_records.cfg"
const SAVE_PATH: String = "user://test_stage_set_make_save.cfg"
const SETTINGS_PATH: String = "user://test_stage_set_make_settings.cfg"
const SET_FILE: String = "set_01.txt"
const FILES: Array[String] = ["my_stage_01.txt", "my_stage_02.txt"]
const NEW_FILE: String = "my_stage_03.txt"
const NEW_NAME: String = "新しい面"
const MISSING_FILE: String = "my_stage_44.txt"
const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")

var _stages: MyStages = null
var _made: Array = []


func _ready() -> void:
	TouchControls.active = false
	WideFrame.install(get_tree())
	TouchControls.install(get_tree())
	TouchTexts.install(get_tree())
	_clean()
	_write_stage(FILES[0], "赤い門")
	_write_stage(FILES[1], "川の橋")
	_write_stage(NEW_FILE, NEW_NAME)
	_stages = MyStages.new()
	_stages.folder = FOLDER
	_stages.set_folder = SET_FOLDER
	_stages.set_record_path = RECORD_PATH
	add_child(_stages)
	_stages.set_make_selected.connect(func(set_path: String, stage_path: String) -> void: _made = [set_path, stage_path])
	var results: PackedStringArray = PackedStringArray()
	for item: Array in [["ボタン", _check_buttons], ["入れる", _check_finish], ["もどる", _check_return],
			["キー", _check_keys], ["タイトル", _check_title]]:
		var ok: bool = await (item[1] as Callable).call()
		results.append("%s %s" % [item[0], "OK" if ok else "NG"])
	print("ステージ集からステージを作る確認: " + " / ".join(results))
	var label: Label = Label.new()
	label.text = " / ".join(results)
	add_child(label)
	StageSetMake.forget()
	GameStart.edit_stage_path = ""
	_clean()


func _check_buttons() -> bool:
	_write_set([FILES[0], MISSING_FILE, FILES[1]])
	_stages.open_sets("")
	await _frames(2)
	_editor().open(_set_path())
	await _frames(2)
	_button("MakeButton").pressed.emit()
	var make: bool = _made == [_set_path(), ""]
	_made = []
	_button("EditButton").pressed.emit()
	var edit: bool = _made == [_set_path(), FOLDER.path_join(FILES[0])]
	_made = []
	(_editor()._view.rows.get_child(1) as Button).grab_focus()
	await _frames(1)
	_button("EditButton").pressed.emit()
	var missing: bool = _made.is_empty() and _notice() == MyStageSetTexts.MISSING_NOTICE
	_editor()._view.modes.mode_changed.emit(true)
	await _frames(1)
	var hidden: bool = not _button("MakeButton").visible
	_editor()._view.modes.mode_changed.emit(false)
	await _frames(1)
	hidden = hidden and _button("MakeButton").visible
	if not (make and edit and missing and hidden):
		print("  ボタン: 作る %s / 編集 %s / ない面 %s（%s）/ 記録の間は隠す %s" % [make, edit, missing, _notice(), hidden])
	return make and edit and missing and hidden


func _check_finish() -> bool:
	_write_set(FILES)
	var record: StageSetRecord = StageSetRecord.new(RECORD_PATH)
	record.set_cleared(SET_FILE, true)
	# ステージ集から来ていないときは、何もしない。
	StageSetMake.forget()
	var plain: bool = not StageSetMake.finish(FOLDER.path_join(NEW_FILE), RECORD_PATH) and _read().stage_count() == 2
	# 保存していないとき・もう入っているときは、入れない（もどる先は、ステージ集の画面）。
	StageSetMake.begin(_set_path(), "")
	var unsaved: bool = StageSetMake.finish("", RECORD_PATH) and not StageSetMake.added and _read().stage_count() == 2
	StageSetMake.begin(_set_path(), FOLDER.path_join(FILES[0]))
	var same: bool = StageSetMake.finish(FOLDER.path_join(FILES[0]), RECORD_PATH) and not StageSetMake.added \
			and _read().stage_count() == 2 and GameStart.edit_stage_path == FOLDER.path_join(FILES[0])
	StageSetMake.begin(_set_path(), "")
	var added: bool = StageSetMake.finish(FOLDER.path_join(NEW_FILE), RECORD_PATH) and StageSetMake.added \
			and StageSetMake.stage_file == NEW_FILE and _read().stage_files == [FILES[0], FILES[1], NEW_FILE] \
			and _read().bonuses[2] == 0 and not StageSetRecord.new(RECORD_PATH).is_cleared(SET_FILE)
	if not (plain and unsaved and same and added):
		print("  入れる: 来ていない %s / 保存なし %s / 入っている %s / 入れる %s" % [plain, unsaved, same, added])
	return plain and unsaved and same and added


## _check_finish のつづき（NEW_FILE を入れたあと）。
func _check_return() -> bool:
	var path: String = StageSetMake.take_return()
	var once: bool = path == _set_path() and StageSetMake.take_return().is_empty()
	_stages.open_set_editor(path, StageSetMake.stage_file, StageSetMake.added)
	await _frames(3)
	var opened: bool = _editor().visible and _editor().selected_index() == 2 \
			and _notice() == MyStageSetTexts.ADDED_NOTICE_FORMAT % NEW_NAME
	# 直しただけ（入れていない）のときは、その面を選び、ふつうの知らせ。
	_stages.open_set_editor(path, FILES[1], false)
	await _frames(3)
	var edited: bool = _editor().selected_index() == 1 and _notice() == MyStageSetTexts.SAVED_NOTICE
	if not (once and opened and edited):
		print("  もどる: 1回だけ %s / 開く %s（%d・%s）/ 直しただけ %s" % [once, opened, _editor().selected_index(), _notice(), edited])
	return once and opened and edited


func _check_keys() -> bool:
	var make: Button = _button("MakeButton")
	var first: Control = _editor()._view.rows.get_child(0) as Control
	var ok: bool = first.find_valid_focus_neighbor(SIDE_TOP) == make and make.find_valid_focus_neighbor(SIDE_BOTTOM) == first \
			and make.find_valid_focus_neighbor(SIDE_TOP) == _button("LivesMinusButton") \
			and _button("LivesMinusButton").find_valid_focus_neighbor(SIDE_BOTTOM) == make \
			and make.find_valid_focus_neighbor(SIDE_RIGHT) == make
	if not ok:
		print("  キー: NG")
	return ok


func _check_title() -> bool:
	_stages.hide()
	var title: Title = TITLE_SCENE.instantiate() as Title
	title.game_scene_path = ""
	title.stage_maker_scene_path = ""
	title.settings_path = SETTINGS_PATH
	title.save_path = SAVE_PATH
	title.my_stages_folder = FOLDER
	title.stage_sets_folder = SET_FOLDER
	title.stage_set_record_path = RECORD_PATH
	add_child(title)
	await _frames(3)
	var stages: MyStages = title.get_node("MyStages") as MyStages
	stages.set_make_selected.emit(_set_path(), FOLDER.path_join(FILES[1]))
	var kept: bool = StageSetMake.target_set == _set_path() and GameStart.edit_stage_path == FOLDER.path_join(FILES[1])
	# ふつうの一覧の「＋ 新しく作る」では、ステージ集のことは忘れる（もどったときに、ステージ集に入れてしまわないように）。
	(stages.find_child("NewButton", true, false) as Button).pressed.emit()
	var forgot: bool = StageSetMake.target_set.is_empty() and GameStart.edit_stage_path.is_empty()
	title.queue_free()
	await _frames(2)
	if not (kept and forgot):
		print("  タイトル: 覚える %s / 忘れる %s" % [kept, forgot])
	return kept and forgot


func _editor() -> MyStageSetEditor:
	return _stages._sets.editor


func _button(node_name: String) -> Button:
	return _editor().find_child(node_name, true, false) as Button


func _notice() -> String:
	return (_editor().find_child("Notice", true, false) as Label).text


func _set_path() -> String:
	return SET_FOLDER.path_join(SET_FILE)


func _read() -> StageSet:
	return StageSetStore.new(SET_FOLDER).read(_set_path()).stage_set


func _write_set(files: Array[String]) -> void:
	var stage_set: StageSet = StageSet.new()
	stage_set.set_name = "ためし"
	for file_name: String in files:
		stage_set.add_stage(file_name, 1)
	StageSetStore.new(SET_FOLDER).write(_set_path(), stage_set)


func _write_stage(file_name: String, stage_name: String) -> void:
	var data: StageData = StageEdit.make_new()
	StageEdit.place_enemy(data, "gray", Vector2i(22, 3), 8)
	CustomStageStore.new(FOLDER).write(FOLDER.path_join(file_name), data, stage_name)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _clean() -> void:
	for folder: String in [FOLDER, SET_FOLDER]:
		if DirAccess.dir_exists_absolute(folder):
			for file_name: String in DirAccess.get_files_at(folder):
				DirAccess.remove_absolute(folder.path_join(file_name))
			DirAccess.remove_absolute(folder)
	for path: String in [RECORD_PATH, SAVE_PATH, SETTINGS_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
