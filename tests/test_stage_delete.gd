extends Node
## 作ったステージを消す機能（scripts/custom_stage_delete.gd・scripts/ui/my_stage_delete.gd。仕様書 8-2）の確認用。
## 自分でステージとステージ集のファイルを作り、一覧の画面（MyStages）を中で動かして、次のことを自動で調べて OK / NG を出す:
## ・ボタン: どの行にも、いちばん左に「消す」がある。読めないファイルの行は「消す」だけ。下の行に説明が出る
## ・聞く: 「「名前」を消しますか？」と聞き、はじめは「やめる」を選んでおく。やめると、何も消えない
## ・消す: ファイルと行が消え、となりの行（下、なければ上）を選ぶ。ほかのステージは残る
## ・ステージ集: 入っているステージ集の名前を先に出す。消すと、ステージ集から外れ、着いた面・全部クリア・回数を直す
## ・読めないファイル: 読めないファイルも消せる
## ・最後の1つ: 全部消すと、「まだありません」の文が出て、「＋ 新しく作る」を選ぶ
## ・タッチ: タッチのときも「消す」が出て、指で押しやすい大きさ。窓のボタンも大きい。行の字はボタンに重ならない
## 本物の保存場所はよごさないよう、確認用の場所を使い、終わったら消す。

const FOLDER: String = "user://test_stage_delete_stages"
const SET_FOLDER: String = "user://test_stage_delete_sets"
const RECORD_PATH: String = "user://test_stage_delete_records.cfg"
const NAMES: Array[String] = ["赤い門", "川の橋", "迷路", "ひろば"]
const BROKEN_FILE: String = "my_stage_09.txt"
const WINDOW: Vector2i = Vector2i(1248, 864)
## 指で押すボタンの、いちばん小さい高さ（仕様書 4-1）。
const TOUCH_MIN_HEIGHT: float = 72.0

var _stages: MyStages = null


func _ready() -> void:
	TouchControls.active = false
	get_window().size = WINDOW
	WideFrame.install(get_tree())
	TouchControls.install(get_tree())
	TouchTexts.install(get_tree())
	_clean()
	_stages = MyStages.new()
	_stages.folder = FOLDER
	_stages.set_folder = SET_FOLDER
	_stages.set_record_path = RECORD_PATH
	add_child(_stages)
	var results: PackedStringArray = PackedStringArray()
	for item: Array in [["ボタン", _check_buttons], ["聞く", _check_ask], ["消す", _check_delete], ["ステージ集", _check_sets],
			["読めないファイル", _check_broken], ["最後の1つ", _check_last], ["タッチ", _check_touch]]:
		_write_all()
		_stages.open("")
		await _frames(4)
		var ok: bool = await (item[1] as Callable).call()
		results.append("%s %s" % [item[0], "OK" if ok else "NG"])
	print("作ったステージを消す機能の確認: " + " / ".join(results))
	var label: Label = Label.new()
	label.text = " / ".join(results)
	add_child(label)
	_stages.hide()
	_clean()
	TouchControls.active = false


func _check_buttons() -> bool:
	var row: MyStageRow = _row(1)
	var broken: MyStageRow = _stages._list.rows_with_buttons()[-1]
	var placed: bool = row.buttons() == ([row.delete_button, row.rename_button, row.edit_button, row.play_button] as Array[Button]) \
			and row.delete_button.text == "消す" and row.delete_button.global_position.x < row.rename_button.global_position.x \
			and broken.entry.file_name == BROKEN_FILE and broken.buttons() == ([broken.delete_button] as Array[Button])
	row.delete_button.grab_focus()
	await _frames(2)
	var hint: String = (_stages.find_child("Hint", true, false) as Label).text
	var told: bool = hint.begins_with("消す＝このステージを消す（元にもどせない）")
	# 行の字が、ボタンの下にもぐらない。
	var fits: bool = _texts_fit(row)
	if not (placed and told and fits):
		print("  ボタン: 並び %s・説明 %s「%s」・字が収まる %s" % [placed, told, hint, fits])
	return placed and told and fits


func _check_ask() -> bool:
	var row: MyStageRow = _row(2)
	row.delete_button.grab_focus()
	await _press(KEY_ENTER)
	await _frames(3)
	var texts: Array[String] = _choice_texts()
	var asked: bool = _choice().visible and texts == ["「川の橋」を消しますか？", "消すと、元にもどせません", "消す", "やめる"] \
			and _focus_name() == "CancelChoice"
	# はじめに選んである「やめる」で Enter を押しても、消えない。
	await _press(KEY_ENTER)
	await _frames(3)
	var kept: bool = not _choice().visible and FileAccess.file_exists(_path(2)) and _focused() == row.delete_button
	# Esc は、窓だけを閉じる（一覧は閉じない）。
	row.delete_button.pressed.emit()
	await _frames(3)
	await _press(KEY_ESCAPE)
	await _frames(3)
	var escaped: bool = not _choice().visible and _stages.visible and FileAccess.file_exists(_path(2))
	if not (asked and kept and escaped):
		print("  聞く: 窓 %s %s（%s）・やめる %s・Esc %s" % [asked, texts, _focus_name(), kept, escaped])
	return asked and kept and escaped


func _check_delete() -> bool:
	# 並びは、新しい順（04・03・02・01・読めない 09）。03 を消すと、下の 02 を選ぶ。
	await _delete(_row(3))
	var gone: bool = not FileAccess.file_exists(_path(3)) and _row(3) == null and _stages._list.rows_with_buttons().size() == 4 \
			and FileAccess.file_exists(_path(2)) and FileAccess.file_exists(_path(4))
	var next: bool = _focused() == _row(2).play_button and _stages.visible
	# いちばん下の行（読めない 09）を消すと、上の 01 を選ぶ。
	await _delete(_stages._list.rows_with_buttons()[-1])
	var upper: bool = _focused() == _row(1).play_button and not FileAccess.file_exists(FOLDER.path_join(BROKEN_FILE))
	if not (gone and next and upper):
		print("  消す: 消える %s・下を選ぶ %s・上を選ぶ %s（%s）" % [gone, next, upper, _focus_name()])
	return gone and next and upper


func _check_sets() -> bool:
	_write_set("set_01.txt", "ぼうけん", ["my_stage_01.txt", "my_stage_02.txt", "my_stage_03.txt"])
	_write_set("set_02.txt", "ふたつめ", ["my_stage_02.txt"])
	_write_set("set_03.txt", "かんけいなし", ["my_stage_04.txt"])
	var record: StageSetRecord = StageSetRecord.new(RECORD_PATH)
	record.record_reached("set_01.txt", 3)
	record.set_cleared("set_01.txt", true)
	record.set_cleared("set_03.txt", true)
	for lost: bool in [true, false, true] as Array[bool]:
		record.record_try("set_01.txt", "my_stage_02.txt", lost)
	record.record_try("set_01.txt", "my_stage_01.txt", true)
	var one: String = MyStageDelete.note(CustomStageDelete.sets_using(SET_FOLDER, "my_stage_01.txt"))
	_row(2).delete_button.pressed.emit()
	await _frames(3)
	var texts: Array[String] = _choice_texts()
	var told: bool = one == "ステージ集「ぼうけん」からも外れます。\n消すと、元にもどせません" \
			and texts[1] == "ステージ集「ぼうけん」など 2 つからも外れます。\n消すと、元にもどせません"
	(_choice().find_child("Choice0", true, false) as Button).pressed.emit()
	await _frames(4)
	var store: StageSetStore = StageSetStore.new(SET_FOLDER)
	var first: StageSet = store.read(SET_FOLDER.path_join("set_01.txt")).stage_set
	var second: StageSet = store.read(SET_FOLDER.path_join("set_02.txt")).stage_set
	var third: StageSet = store.read(SET_FOLDER.path_join("set_03.txt")).stage_set
	var removed: bool = first.stage_files == ["my_stage_01.txt", "my_stage_03.txt"] and second.stage_count() == 0 \
			and third.stage_files == ["my_stage_04.txt"]
	record = StageSetRecord.new(RECORD_PATH)
	# 着いた面（3面目）より前の面が外れたので、着いた面は 2面目。回数は、消したステージの分だけ消える。
	var fixed: bool = record.reached_stage("set_01.txt", 2) == 2 and not record.is_cleared("set_01.txt") \
			and record.tries("set_01.txt", "my_stage_02.txt") == 0 and record.losses("set_01.txt", "my_stage_02.txt") == 0 \
			and record.tries("set_01.txt", "my_stage_01.txt") == 1 and record.is_cleared("set_03.txt")
	# 同じ番号で作り直しても、前のステージ集には入らない。
	_write_stage(2, "あたらしい面")
	var fresh: bool = not store.read(SET_FOLDER.path_join("set_01.txt")).stage_set.has_stage("my_stage_02.txt")
	if not (told and removed and fixed and fresh):
		print("  ステージ集: 知らせ %s「%s」%s・外れる %s %s・記録 %s・作り直し %s" % [told, one, texts, removed, first.stage_files,
				fixed, fresh])
	return told and removed and fixed and fresh


func _check_broken() -> bool:
	var broken: MyStageRow = _stages._list.rows_with_buttons()[-1]
	broken.delete_button.pressed.emit()
	await _frames(3)
	var asked: bool = _choice_texts()[0] == "「%s」を消しますか？" % BROKEN_FILE
	(_choice().find_child("Choice0", true, false) as Button).pressed.emit()
	await _frames(4)
	var gone: bool = not FileAccess.file_exists(FOLDER.path_join(BROKEN_FILE)) and _stages._list.rows_with_buttons().size() == 4
	if not (asked and gone):
		print("  読めないファイル: 聞く %s %s・消える %s" % [asked, _choice_texts(), gone])
	return asked and gone


func _check_last() -> bool:
	for step: int in NAMES.size() + 1:
		await _delete(_stages._list.rows_with_buttons()[0])
	var empty: bool = DirAccess.get_files_at(FOLDER).is_empty() and _stages._empty_label.visible and not _stages._list.visible \
			and _focused() == _stages._new_button
	if not empty:
		print("  最後の1つ: 残り %s・文 %s・選択 %s" % [DirAccess.get_files_at(FOLDER), _stages._empty_label.visible, _focus_name()])
	return empty


func _check_touch() -> bool:
	TouchControls.active = true
	await _frames(8)
	var row: MyStageRow = _row(4)
	var shown: bool = row.delete_button.is_visible_in_tree() and not row.rename_button.visible \
			and row.buttons() == ([row.delete_button, row.edit_button, row.play_button] as Array[Button]) \
			and row.delete_button.size.y >= TOUCH_MIN_HEIGHT and row.delete_button.size.x >= TOUCH_MIN_HEIGHT
	var fits: bool = _texts_fit(row) and row.play_button.get_global_rect().end.x <= _stages.get_global_rect().end.x
	var detail: String = (row.find_children("*", "Label", true, false)[1] as Label).text
	row.delete_button.pressed.emit()
	await _frames(3)
	var tall: bool = _choice().visible
	for button: Node in _choice().find_children("*", "Button", true, false):
		# 字の色が、ボタンの地の色と、はっきりちがう（暗い地に暗い字にならない）。
		var box: StyleBoxFlat = (button as Button).get_theme_stylebox(&"normal") as StyleBoxFlat
		var contrast: float = absf((button as Button).get_theme_color(&"font_color").get_luminance()
				- (box.bg_color.get_luminance() if box != null else 0.0))
		tall = tall and (button as Button).size.y >= TOUCH_MIN_HEIGHT and contrast >= 0.4
	# 左上の「もどる」で一覧ごと閉じたら、次に開いたときに、窓は出ていない。
	_stages._back()
	_stages.open("")
	await _frames(3)
	tall = tall and not _choice().visible and FileAccess.file_exists(_path(4))
	row = _row(4)
	row.delete_button.pressed.emit()
	await _frames(3)
	(_choice().find_child("Choice0", true, false) as Button).pressed.emit()
	await _frames(4)
	var gone: bool = not FileAccess.file_exists(_path(4)) and _stages.visible
	TouchControls.active = false
	await _frames(8)
	# PC にもどすと、年も出る。
	var pc_detail: String = (_row(1).find_children("*", "Label", true, false)[1] as Label).text
	var texts: bool = detail.begins_with("敵 1台 ・ 1人用 ・ ") and detail.length() == pc_detail.length() - MyStageRow.TOUCH_TIME_SKIP
	if not (shown and fits and tall and gone and texts):
		print("  タッチ: 出る %s（%s）・字が収まる %s・窓のボタン %s・消える %s・字 %s「%s」「%s」" % [shown, row.delete_button.size,
				fits, tall, gone, texts, detail, pc_detail])
	return shown and fits and tall and gone and texts


## row の「消す」を押して、窓の「消す」を選ぶ。
func _delete(row: MyStageRow) -> void:
	row.delete_button.grab_focus()
	row.delete_button.pressed.emit()
	await _frames(3)
	(_choice().find_child("Choice0", true, false) as Button).pressed.emit()
	await _frames(4)


## 行の名前と中身の字が、切れずに全部出ていて、左はしのボタンに重ならないか。
func _texts_fit(row: MyStageRow) -> bool:
	for node: Node in row.find_children("*", "Label", true, false):
		var label: Label = node as Label
		# タッチでは出さない行（入っているステージ集の名前）は、調べない。
		if not label.visible:
			continue
		var width: float = label.get_theme_font(&"font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				label.get_theme_font_size(&"font_size")).x
		if width > label.size.x + 1.0 or label.get_global_rect().end.x > row.delete_button.global_position.x + 1.0:
			return false
	return true


func _choice() -> MyChoiceDialog:
	return _stages._sets.choice_dialog()


## 窓の字（題名・説明・ボタン）。
func _choice_texts() -> Array[String]:
	var texts: Array[String] = []
	for node: Node in _choice().find_child("Box", true, false).get_children():
		texts.append(str(node.get(&"text")))
	return texts


func _row(number: int) -> MyStageRow:
	for row: MyStageRow in _stages._list.rows_with_buttons():
		if row.entry.path == _path(number):
			return row
	return null


func _path(number: int) -> String:
	return FOLDER.path_join("my_stage_%02d.txt" % number)


func _focused() -> Control:
	return get_viewport().gui_get_focus_owner()


func _focus_name() -> String:
	return String(_focused().name) if _focused() != null else "なし"


func _press(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		await _frames(1)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


## 01〜04 のステージと、読めない 09 を書き直す。ステージ集と記録は消す。
func _write_all() -> void:
	_clean()
	for index: int in NAMES.size():
		_write_stage(index + 1, NAMES[index])
	var broken: FileAccess = FileAccess.open(FOLDER.path_join(BROKEN_FILE), FileAccess.WRITE)
	broken.store_string("name=こわれた\nabc\n")
	broken.close()


func _write_stage(number: int, stage_name: String) -> void:
	var data: StageData = StageEdit.make_new()
	StageEdit.place_enemy(data, "gray", Vector2i(22, 3), 8)
	CustomStageStore.new(FOLDER).write(_path(number), data, stage_name)


func _write_set(file_name: String, title: String, files: Array[String]) -> void:
	var stage_set: StageSet = StageSet.new()
	stage_set.set_name = title
	for stage_file: String in files:
		stage_set.add_stage(stage_file, 1)
	StageSetStore.new(SET_FOLDER).write(SET_FOLDER.path_join(file_name), stage_set)


func _clean() -> void:
	for folder: String in [FOLDER, SET_FOLDER]:
		if DirAccess.dir_exists_absolute(folder):
			for file_name: String in DirAccess.get_files_at(folder):
				DirAccess.remove_absolute(folder.path_join(file_name))
			DirAccess.remove_absolute(folder)
	if FileAccess.file_exists(RECORD_PATH):
		DirAccess.remove_absolute(RECORD_PATH)
