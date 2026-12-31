extends Node
## ステージ集の一覧と「遊ぶ」の流れ（scripts/ui/my_stage_sets_host.gd など。仕様書 8-2「ステージ集」）の確認用。
## 自分でステージとステージ集のファイルを作り、一覧の画面（MyStages）を中で動かして、次のことを自動で調べて OK / NG を出す:
## ・切りかえ: ←→ で「ステージ集」を選ぶと、すぐステージ集の一覧に変わり、「▶」が付く。もどすと、ステージの一覧
## ・一覧: 新しいものほど上、読めないファイルは最後。面の数・残機・着いた面・人数と、遊べないわけが出る
## ・新しく作る: 名前の窓（はじめは「わたしのステージ集」）で作ると、ファイルができて、作る画面が開く
## ・名前: 行の「名前」で、ステージ集の名前だけが変わる
## ・遊ぶ: 着いた面が 1面目なら、すぐ始まる。先まで着いていたら「どこから始める？」と聞く。全部クリアのあとは「1面目から」を選んでおく
## ・人数: 2人で遊べるステージ集は、人数を聞く。Esc で「どこから始める？」へもどる
## ・キー: Tab と矢印キーで、画面の外（後ろのタイトル）へ出ない。下の行に、選んだボタンの説明が出る
## ・タッチ: タッチに変わると、切りかえが消えて、ステージの一覧にもどる
## 本物の保存場所はよごさないよう、確認用の場所を使い、終わったら消す。

const FOLDER: String = "user://test_my_stage_sets_stages"
const SET_FOLDER: String = "user://test_my_stage_sets"
const RECORD_PATH: String = "user://test_my_stage_sets_records.cfg"
const STAGE_NAMES: Array[String] = ["赤い門", "川の橋", "迷路"]
const WINDOW: Vector2i = Vector2i(1248, 864)

var _stages: MyStages = null
var _played: Array = []


func _ready() -> void:
	TouchControls.active = false
	get_window().size = WINDOW
	WideFrame.install(get_tree())
	TouchControls.install(get_tree())
	TouchTexts.install(get_tree())
	_clean()
	# 1面目と2面目は 2人でも遊べる。3面目は 1人用。4つ目は、敵がいなくて遊べない。
	for index: int in STAGE_NAMES.size():
		_write_stage("my_stage_%02d.txt" % (index + 1), STAGE_NAMES[index], 1, index < 2)
	_write_stage("my_stage_04.txt", "からっぽ", 0, false)
	_write_set("set_01.txt", "ぼうけん", 3, ["my_stage_01.txt", "my_stage_02.txt", "my_stage_03.txt"])
	_write_set("set_02.txt", "ふたり用", 2, ["my_stage_01.txt", "my_stage_02.txt"])
	_write_set("set_03.txt", "見つからない", 3, ["my_stage_01.txt", "my_stage_09.txt"])
	_write_set("set_04.txt", "まだ空", 3, [])
	_write_set("set_05.txt", "遊べない", 3, ["my_stage_04.txt"])
	var broken: FileAccess = FileAccess.open(SET_FOLDER.path_join("set_06.txt"), FileAccess.WRITE)
	broken.store_string("こわれた")
	broken.close()
	_stages = MyStages.new()
	_stages.folder = FOLDER
	_stages.set_folder = SET_FOLDER
	_stages.set_record_path = RECORD_PATH
	add_child(_stages)
	_stages.set_play_selected.connect(func(path: String, stage: int, players: int) -> void:
		_played = [path.get_file(), stage, players])
	var results: PackedStringArray = PackedStringArray()
	for item: Array in [["切りかえ", _check_tabs], ["一覧", _check_list], ["新しく作る", _check_new], ["名前", _check_rename],
			["遊ぶ", _check_play], ["人数", _check_players], ["キー", _check_keys], ["タッチ", _check_touch]]:
		var ok: bool = await (item[1] as Callable).call()
		results.append("%s %s" % [item[0], "OK" if ok else "NG"])
	print("ステージ集の一覧の確認: " + " / ".join(results))
	var label: Label = Label.new()
	label.text = " / ".join(results)
	add_child(label)
	_stages.hide()
	_clean()
	TouchControls.active = false


func _check_tabs() -> bool:
	_stages.open("")
	await _frames(3)
	var tabs: Array[Node] = _host().tabs.get_children()
	var first: bool = (tabs[0] as Button).text == "▶ ステージ" and (tabs[1] as Button).text == "ステージ集" \
			and not _page().visible and _stages._list.visible
	(tabs[0] as Button).grab_focus()
	await _press(KEY_RIGHT)
	await _frames(2)
	var switched: bool = (tabs[1] as Button).text == "▶ ステージ集" and (tabs[0] as Button).text == "ステージ" \
			and _page().is_visible_in_tree() and not _stages._list.visible and not _stages._new_button.visible \
			and _focused() == tabs[1]
	if not switched:
		print("  切りかえ: 字 %s %s・一覧 %s %s %s・選択 %s" % [(tabs[1] as Button).text, (tabs[0] as Button).text,
				_page().is_visible_in_tree(), _stages._list.visible, _stages._new_button.visible, _focus_name()])
	await _press(KEY_LEFT)
	await _frames(2)
	var back: bool = _stages._list.visible and _stages._new_button.visible and not _page().visible and _focused() == tabs[0]
	if not (first and switched and back):
		print("  切りかえ: はじめ %s・ステージ集へ %s・もどす %s（%s）" % [first, switched, back, _focus_name()])
	return first and switched and back


func _check_list() -> bool:
	StageSetRecord.new(RECORD_PATH).record_reached("set_01.txt", 2)
	_stages.open_sets("")
	await _frames(3)
	var names: Array[String] = []
	var details: Dictionary[String, String] = {}
	for row: Node in _page()._rows.get_children():
		var labels: Array[Node] = row.find_children("*", "Label", true, false)
		names.append((row.find_child("NameLabel", true, false) as Label).text)
		details[names[-1]] = (row.find_child("DetailLabel", true, false) as Label).text \
				if row.find_child("DetailLabel", true, false) != null else (labels[-1] as Label).text
	var order: bool = names == ["遊べない", "まだ空", "見つからない", "ふたり用", "ぼうけん", "set_06.txt"]
	var texts: bool = details.get("ぼうけん") == "全 3面 ・ 残機 3 ・ 2面目まで" \
			and details.get("ふたり用") == "全 2面 ・ 残機 2 ・ 1面目まで ・ 2人まで" \
			and details.get("見つからない") == "！2面目が見つかりません" and details.get("まだ空") == "！面がまだありません" \
			and details.get("遊べない") == "！1面目は、まだ遊べません" and str(details.get("set_06.txt")).begins_with("！読めません")
	var missing: MyStageSetRow = _row("set_03.txt")
	var buttons: bool = missing.play_button.disabled and missing.play_button.visible and missing.buttons().size() == 2 \
			and _row("set_01.txt").buttons().size() == 3 and _page().rows_with_buttons().size() == 5
	var focus: bool = _focused() == _page().new_button
	if not (order and texts and buttons and focus):
		print("  一覧: 並び %s %s・字 %s %s・ボタン %s・選択 %s" % [order, names, texts, details, buttons, _focus_name()])
	return order and texts and buttons and focus


func _check_new() -> bool:
	_page().new_button.pressed.emit()
	await _frames(3)
	var dialog: MyStageRename = _stages._rename
	var edit: LineEdit = dialog.find_child("NameEdit", true, false) as LineEdit
	var asked: bool = dialog.visible and dialog.title == "新しいステージ集" and edit.text == "わたしのステージ集" \
			and edit.get_selected_text() == edit.text and dialog.get_ok_button().text == "作る"
	edit.text = "あたらしい集"
	dialog.get_ok_button().pressed.emit()
	await _frames(4)
	var parsed: StageSet.Parsed = StageSetStore.new(SET_FOLDER).read(SET_FOLDER.path_join("set_07.txt"))
	var made: bool = parsed.stage_set != null and parsed.stage_set.set_name == "あたらしい集" \
			and parsed.stage_set.stage_count() == 0 and parsed.stage_set.start_lives == StageSet.DEFAULT_START_LIVES
	var editor: MyStageSetEditor = _host().editor
	var opened: bool = editor.visible and (editor.find_child("NameLabel", true, false) as Label).text == "あたらしい集"
	# やめたときは、ファイルを作らない。
	editor.close()
	await _frames(3)
	var back: bool = not editor.visible and _focused() == _row("set_07.txt").edit_button
	_page().new_button.pressed.emit()
	await _frames(3)
	dialog.get_cancel_button().pressed.emit()
	await _frames(3)
	var cancelled: bool = not dialog.visible and not FileAccess.file_exists(SET_FOLDER.path_join("set_08.txt"))
	if not (asked and made and opened and back and cancelled):
		print("  新しく作る: 窓 %s・ファイル %s・作る画面 %s・もどる %s（%s）・やめる %s" % [asked, made, opened, back,
				_focus_name(), cancelled])
	return asked and made and opened and back and cancelled


func _check_rename() -> bool:
	_row("set_01.txt").rename_button.pressed.emit()
	await _frames(3)
	var dialog: MyStageRename = _stages._rename
	var edit: LineEdit = dialog.find_child("NameEdit", true, false) as LineEdit
	var asked: bool = dialog.visible and edit.text == "ぼうけん" and dialog.title == "名前を変える"
	edit.text = "　大ぼうけん "
	dialog.get_ok_button().pressed.emit()
	await _frames(4)
	var read: StageSet = StageSetStore.new(SET_FOLDER).read(SET_FOLDER.path_join("set_01.txt")).stage_set
	var saved: bool = read != null and read.set_name == "大ぼうけん" and read.stage_count() == 3 and read.start_lives == 3
	var row: MyStageSetRow = _row("set_01.txt")
	var listed: bool = (row.find_child("NameLabel", true, false) as Label).text == "大ぼうけん" and _focused() == row.play_button
	if not (asked and saved and listed):
		print("  名前: 窓 %s・保存 %s・一覧 %s（%s）" % [asked, saved, listed, _focus_name()])
	return asked and saved and listed


func _check_play() -> bool:
	var record: StageSetRecord = StageSetRecord.new(RECORD_PATH)
	# 3面目は 1人用なので、人数は聞かない。着いた面が 2面目なので、どこからかを聞く。
	_played = []
	_row("set_01.txt").play_button.pressed.emit()
	await _frames(3)
	var choice: MyChoiceDialog = _host()._choice
	var texts: Array[String] = _choice_texts()
	var asked: bool = choice.visible and texts == ["2面目から", "1面目から", "やめる"] and _focus_name() == "Choice0" \
			and _played.is_empty()
	await _press(KEY_ENTER)
	await _frames(2)
	var from_reached: bool = _played == ["set_01.txt", 2, 1] and not choice.visible
	# やめる（Esc）と、何も始まらず、選択が「遊ぶ」にもどる。
	_played = []
	_row("set_01.txt").play_button.grab_focus()
	_row("set_01.txt").play_button.pressed.emit()
	await _frames(3)
	await _press(KEY_ESCAPE)
	await _frames(2)
	var cancelled: bool = not choice.visible and _played.is_empty() and _focused() == _row("set_01.txt").play_button \
			and _stages.visible
	# 全部クリアのあとは、「1面目から」を選んでおく。
	record = StageSetRecord.new(RECORD_PATH)
	record.set_cleared("set_01.txt", true)
	_stages.open_sets(SET_FOLDER.path_join("set_01.txt"))
	await _frames(3)
	var detail: String = (_row("set_01.txt").find_child("DetailLabel", true, false) as Label).text
	_row("set_01.txt").play_button.pressed.emit()
	await _frames(3)
	var cleared: bool = detail == "全 3面 ・ 残機 3 ・ 全部クリア！" and _focus_name() == "Choice1"
	await _press(KEY_ENTER)
	await _frames(2)
	cleared = cleared and _played == ["set_01.txt", 1, 1]
	if not (asked and from_reached and cancelled and cleared):
		print("  遊ぶ: 聞く %s %s・着いた面から %s %s・やめる %s・全部クリア %s「%s」" % [asked, texts, from_reached, _played,
				cancelled, cleared, detail])
	return asked and from_reached and cancelled and cleared


func _check_players() -> bool:
	# 着いた面が 1面目なら、どこからかは聞かずに、人数を聞く。
	_played = []
	GameStart.player_count = 1
	_row("set_02.txt").play_button.pressed.emit()
	await _frames(4)
	var select: PlayerSelect = _host()._play._player_select
	var direct: bool = select != null and select.visible and not _host()._choice.visible and select.max_players == 2 \
			and not _stages._content.visible
	select.players_selected.emit(2)
	await _frames(2)
	var started: bool = _played == ["set_02.txt", 1, 2] and _stages._content.visible
	select.hide()
	# 先まで着いていたら、どこから → 人数。人数で Esc を押すと、どこからへもどる。
	StageSetRecord.new(RECORD_PATH).record_reached("set_02.txt", 2)
	_played = []
	_row("set_02.txt").play_button.pressed.emit()
	await _frames(3)
	await _press(KEY_ENTER)
	await _frames(3)
	var second: bool = select.visible and not _host()._choice.visible
	select.cancelled.emit()
	select.hide()
	await _frames(3)
	var back: bool = _host()._choice.visible and _played.is_empty() and _stages._content.visible
	_host()._choice.close()
	if not (direct and started and second and back):
		print("  人数: すぐ人数 %s・始まる %s %s・どこからのあと %s・Esc でもどる %s" % [direct, started, _played, second, back])
	return direct and started and second and back


func _check_keys() -> bool:
	_stages.open_sets("")
	await _frames(3)
	var inside: bool = true
	var seen: Dictionary[String, bool] = {}
	for step: int in 24:
		await _press(KEY_TAB if step < 16 else KEY_DOWN)
		inside = inside and _focused() != null and _stages.is_ancestor_of(_focused())
		seen[_focus_name()] = true
	var reached: bool = seen.has("BackButton") and seen.has("Tab1") and seen.has("NewSetButton") and seen.has("PlayButton")
	_row("set_02.txt").play_button.grab_focus()
	await _frames(2)
	var hint: String = (_stages.find_child("Hint", true, false) as Label).text
	var told: bool = hint.begins_with("遊ぶ＝このステージ集を、つづけて遊ぶ ・ 矢印キー")
	await _press(KEY_LEFT)
	await _press(KEY_LEFT)
	var left: bool = _focused() == _row("set_02.txt").rename_button
	await _press(KEY_ESCAPE)
	await _frames(2)
	var closed: bool = not _stages.visible
	if not (inside and reached and told and left and closed):
		print("  キー: 外へ出ない %s・回る %s %s・説明 %s「%s」・左 %s・Esc %s" % [inside, reached, seen.keys(), told, hint, left, closed])
	return inside and reached and told and left and closed


func _check_touch() -> bool:
	_stages.open_sets("")
	await _frames(3)
	_row("set_01.txt").edit_button.pressed.emit()
	await _frames(3)
	var open: bool = _host().editor.visible
	TouchControls.active = true
	await _frames(6)
	var closed: bool = not _host().editor.visible and not _page().visible and not _host().tabs.is_visible_in_tree() \
			and _stages._list.visible and _stages._new_button.visible and _stages._content.visible
	# タッチのままでは、ステージ集の一覧は開かない。
	_stages.open_sets("")
	await _frames(3)
	var stays: bool = not _page().visible and _stages._list.visible
	TouchControls.active = false
	await _frames(6)
	var pc: bool = _host().tabs.is_visible_in_tree() and (_host().tabs.get_child(0) as Button).button_pressed
	if not (open and closed and stays and pc):
		print("  タッチ: 開く %s・閉じる %s・開かない %s・PC にもどる %s" % [open, closed, stays, pc])
	return open and closed and stays and pc


func _host() -> MyStageSetsHost:
	return _stages._sets


func _page() -> MyStageSetPage:
	return _stages._sets.page


func _row(file_name: String) -> MyStageSetRow:
	return _page().row_for(SET_FOLDER.path_join(file_name))


func _choice_texts() -> Array[String]:
	var texts: Array[String] = []
	for button: Node in _host()._choice.find_children("*", "Button", true, false):
		texts.append((button as Button).text)
	return texts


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


func _write_stage(file_name: String, stage_name: String, enemies: int, two_players: bool) -> void:
	var data: StageData = StageEdit.make_new()
	for index: int in enemies:
		StageEdit.place_enemy(data, "gray", Vector2i(22, 3 + index * 3), 8)
	if two_players:
		StageEdit.place(data, StageEdit.Part.START_2, Vector2i(2, 11))
	CustomStageStore.new(FOLDER).write(FOLDER.path_join(file_name), data, stage_name)


## ステージ集を書く。保存した日時の順（新しいものほど上）を確かめられるよう、ファイルごとに日時をずらす。
func _write_set(file_name: String, title: String, lives: int, files: Array[String]) -> void:
	var stage_set: StageSet = StageSet.new()
	stage_set.set_name = title
	stage_set.start_lives = lives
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
