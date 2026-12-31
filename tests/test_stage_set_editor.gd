extends Node
## ステージ集を作る画面（scripts/ui/my_stage_set_editor.gd。仕様書 8-2「ステージ集」）の確認用。
## 自分でステージとステージ集のファイルを作り、一覧の画面（MyStages）から作る画面を開いて、次のことを自動で調べて OK / NG を出す:
## ・開く: 名前・最初の残機・面の行（クリアで残機と、ミスなしのときの残機）が出て、1面目を選んでいる
## ・残機: 最初の残機は 1〜9。変えるとすぐ保存する。はしでは変えずに、知らせを出す
## ・クリアで残機: +0〜+3。さいごの面では変えずに、知らせを出す
## ・入れかえ: 上へ・下へで順番が変わり、クリアで残機もいっしょに動く。はしでは知らせ。着いた面と「全部クリア」を直す
## ・外す: ステージ集から外れるが、ステージのファイルは残る。全部外すと、「＋ 面を入れる」だけが選べる
## ・入れる: 窓に、作ったステージが並ぶ。入っているものと遊べないものは選べない。続けて入れられる。50面まで
## ・名前と消す: 名前を変えられる。消すと、ファイルと記録が消えて、一覧にもどる
## ・遊ぶ: 遊べるときだけ始まる。遊べないときは、わけを出す
## ・記録: 「記録を見る」で、面の行が「11回 遊んで、7回 やられた（64%）」に変わる。% は 5回遊んでから。いちばんやられた面
##   1つに印を付け、残機をふやす所のおすすめを出す。1つの面だけ・全部の面の記録を消せる
## ・キー: Tab と矢印キーで画面の外へ出ない。行で Enter → 下の列、下の列で ↑ → 行。押したあとも選択が残る。Esc で一覧へ
## 本物の保存場所はよごさないよう、確認用の場所を使い、終わったら消す。

const FOLDER: String = "user://test_stage_set_editor_stages"
const SET_FOLDER: String = "user://test_stage_set_editor_sets"
const RECORD_PATH: String = "user://test_stage_set_editor_records.cfg"
const SET_FILE: String = "set_01.txt"
const FILES: Array[String] = ["my_stage_01.txt", "my_stage_02.txt", "my_stage_03.txt"]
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
	for index: int in FILES.size():
		_write_stage(FILES[index], ["赤い門", "川の橋", "迷路"][index], 1)
	_write_stage("my_stage_04.txt", "からっぽ", 0)
	_stages = MyStages.new()
	_stages.folder = FOLDER
	_stages.set_folder = SET_FOLDER
	_stages.set_record_path = RECORD_PATH
	add_child(_stages)
	_stages.set_play_selected.connect(func(path: String, stage: int, players: int) -> void:
		_played = [path.get_file(), stage, players])
	var results: PackedStringArray = PackedStringArray()
	for item: Array in [["開く", _check_open], ["残機", _check_lives], ["クリアで残機", _check_bonus], ["入れかえ", _check_move],
			["外す", _check_remove], ["入れる", _check_add], ["名前と消す", _check_rename_delete], ["遊ぶ", _check_play],
			["記録", _check_stats], ["キー", _check_keys]]:
		var ok: bool = await (item[1] as Callable).call()
		results.append("%s %s" % [item[0], "OK" if ok else "NG"])
	print("ステージ集を作る画面の確認: " + " / ".join(results))
	var label: Label = Label.new()
	label.text = " / ".join(results)
	add_child(label)
	_stages.hide()
	_clean()


func _check_open() -> bool:
	await _open(FILES, [1, 0, 0], 3)
	var top: bool = _text("NameLabel") == "ためし" and _text("LivesValue") == "3" and _text("Caption") == "面の順番（全 3面）" \
			and _text("Notice") == "変えると、すぐ保存されます"
	var details: Array[String] = _details()
	var rows: bool = details == ["クリアで残機 +1 ・ ミスなしなら 3 で始まる", "クリアで残機 +0 ・ ミスなしなら 4 で始まる",
			"さいごの面 ・ ミスなしなら 4 で始まる"] and _row_names() == ["赤い門", "川の橋", "迷路"]
	var selected: bool = _editor().selected_index() == 0 and _focused() == _editor()._view.rows.get_child(0) \
			and _text("BonusValue") == "+1" and _editor()._view.bar._stage_label.text == "1面目:"
	if not (top and rows and selected):
		print("  開く: 上 %s・行 %s %s %s・選択 %s（%s）" % [top, rows, details, _row_names(), selected, _focus_name()])
	return top and rows and selected


func _check_lives() -> bool:
	_button("LivesPlusButton").pressed.emit()
	var up: bool = _text("LivesValue") == "4" and _read().start_lives == 4 and _details()[0].ends_with("ミスなしなら 4 で始まる")
	for i: int in 3:
		_button("LivesMinusButton").pressed.emit()
	var low: bool = _text("LivesValue") == "1" and _read().start_lives == 1
	_button("LivesMinusButton").pressed.emit()
	var stopped: bool = _text("LivesValue") == "1" and _text("Notice") == "最初の残機は 1〜9 です" and _read().start_lives == 1
	for i: int in 9:
		_button("LivesPlusButton").pressed.emit()
	var high: bool = _text("LivesValue") == "9" and _text("Notice") == "最初の残機は 1〜9 です" and _read().start_lives == 9
	# 残機は 9 より増えないので、ミスなしのときの数も 9 で止まる。
	var capped: bool = _details()[1] == "クリアで残機 +0 ・ ミスなしなら 9 で始まる"
	if not (up and low and stopped and high and capped):
		print("  残機: ふやす %s・へらす %s・下のはし %s・上のはし %s・9 で止まる %s %s" % [up, low, stopped, high, capped, _details()])
	return up and low and stopped and high and capped


func _check_bonus() -> bool:
	await _open(FILES, [1, 0, 0], 3)
	_select(1)
	for i: int in 3:
		_button("BonusPlusButton").pressed.emit()
	var up: bool = _text("BonusValue") == "+3" and _read().bonuses == [1, 3, 0] \
			and _details()[2] == "さいごの面 ・ ミスなしなら 7 で始まる" and _editor().selected_index() == 1
	_button("BonusPlusButton").pressed.emit()
	var top: bool = _text("BonusValue") == "+3" and _text("Notice") == "クリアで残機は +0〜+3 です"
	for i: int in 3:
		_button("BonusMinusButton").pressed.emit()
	var down: bool = _text("BonusValue") == "+0" and _text("Notice") == "変えると、すぐ保存されます" and _read().bonuses == [1, 0, 0]
	_button("BonusMinusButton").pressed.emit()
	var bottom: bool = _text("Notice") == "クリアで残機は +0〜+3 です" and _read().bonuses == [1, 0, 0]
	_select(2)
	_button("BonusPlusButton").pressed.emit()
	var last: bool = _text("Notice") == "さいごの面は、クリアしても残機はふえません" and _read().bonuses == [1, 0, 0]
	if not (up and top and down and bottom and last):
		print("  クリアで残機: ふやす %s・上のはし %s・へらす %s・下のはし %s・さいごの面 %s（%s）" % [up, top, down, bottom, last,
				_text("Notice")])
	return up and top and down and bottom and last


func _check_move() -> bool:
	await _open(FILES, [1, 0, 0], 3)
	var record: StageSetRecord = StageSetRecord.new(RECORD_PATH)
	record.record_reached(SET_FILE, 2)
	record.set_cleared(SET_FILE, true)
	_button("UpButton").pressed.emit()
	var top: bool = _text("Notice") == "いちばん上です" and _read().stage_files == FILES
	# 着いた面（2面目）を前へ出すと、まだクリアしていない面が前に来るので、着いた面は 1面目になる。
	_button("DownButton").pressed.emit()
	var read: StageSet = _read()
	var moved: bool = read.stage_files == [FILES[1], FILES[0], FILES[2]] and read.bonuses == [0, 1, 0] \
			and _row_names() == ["川の橋", "赤い門", "迷路"] and _editor().selected_index() == 1 and _text("BonusValue") == "+1" \
			and _details() == ["クリアで残機 +0 ・ ミスなしなら 3 で始まる", "クリアで残機 +1 ・ ミスなしなら 3 で始まる",
			"さいごの面 ・ ミスなしなら 4 で始まる"]
	record = StageSetRecord.new(RECORD_PATH)
	var fixed: bool = record.reached_stage(SET_FILE, 3) == 1 and not record.is_cleared(SET_FILE) \
			and _text("Notice") == "変えると、すぐ保存されます。いちばん先は 1面目になりました"
	_button("DownButton").pressed.emit()
	_button("DownButton").pressed.emit()
	var bottom: bool = _text("Notice") == "いちばん下です" and _read().stage_files == [FILES[1], FILES[2], FILES[0]] \
			and _editor().selected_index() == 2 and _details()[2] == "さいごの面 ・ ミスなしなら 3 で始まる"
	if not (top and moved and fixed and bottom):
		print("  入れかえ: 上のはし %s・下へ %s %s・記録 %s（%s）・下のはし %s %s" % [top, moved, _details(), fixed, _text("Notice"),
				bottom, _read().stage_files])
	return top and moved and fixed and bottom


func _check_remove() -> bool:
	await _open(FILES, [1, 2, 0], 3)
	var record: StageSetRecord = StageSetRecord.new(RECORD_PATH)
	record.set_reached(SET_FILE, 3)
	record.set_cleared(SET_FILE, true)
	_button("RemoveButton").pressed.emit()
	await _frames(2)
	var read: StageSet = _read()
	record = StageSetRecord.new(RECORD_PATH)
	var removed: bool = read.stage_files == [FILES[1], FILES[2]] and read.bonuses == [2, 0] and _row_names() == ["川の橋", "迷路"] \
			and _editor().selected_index() == 0 and FileAccess.file_exists(FOLDER.path_join(FILES[0])) \
			and _text("Caption") == "面の順番（全 2面）"
	var fixed: bool = record.reached_stage(SET_FILE, 2) == 2 and not record.is_cleared(SET_FILE) \
			and _text("Notice") == "外しました。ステージは消えていません。いちばん先は 2面目になりました"
	_button("RemoveButton").pressed.emit()
	_button("RemoveButton").grab_focus()
	_button("RemoveButton").pressed.emit()
	await _frames(2)
	var empty: bool = _read().stage_count() == 0 and _editor()._view.empty_label.visible and not _editor()._view.scroll.visible \
			and _editor()._view.bar.buttons().size() == 1 and _button("RemoveButton").disabled and _focus_name() == "AddButton" \
			and _editor().selected_index() == -1 and _text("BonusValue") == ""
	if not (removed and fixed and empty):
		print("  外す: 外れる %s・記録 %s（%s）・全部外す %s（%s）" % [removed, fixed, _text("Notice"), empty, _focus_name()])
	return removed and fixed and empty


func _check_add() -> bool:
	await _open([FILES[0]], [0], 3)
	StageSetRecord.new(RECORD_PATH).set_cleared(SET_FILE, true)
	_button("AddButton").pressed.emit()
	await _frames(3)
	var picker: MyStageSetPicker = _editor()._picker
	var texts: Array[String] = []
	var open_count: int = 0
	for index: int in picker._list.item_count:
		texts.append(picker._list.get_item_text(index))
		open_count += 0 if picker._list.is_item_disabled(index) else 1
	var listed: bool = picker.visible and picker._list.item_count == 4 and open_count == 2 \
			and texts.has("赤い門（入っています）") and texts.has("からっぽ（まだ遊べません）")
	# 続けて2つ入れる。入れても窓は閉じず、次の入れられる行を選ぶ。全部入れたら、「入れる」を押せなくする。
	picker.get_ok_button().pressed.emit()
	await _frames(2)
	var stays: bool = picker.visible and _read().stage_count() == 2 and not picker.get_ok_button().disabled
	picker.get_ok_button().pressed.emit()
	await _frames(2)
	var read: StageSet = _read()
	var added: bool = read.stage_count() == 3 and read.stage_files[0] == FILES[0] and read.has_stage(FILES[1]) \
			and read.has_stage(FILES[2]) and read.bonuses == [0, 0, 0] and picker.get_ok_button().disabled \
			and _editor()._view.rows.get_child_count() == 3 and _editor().selected_index() == 2 \
			and not StageSetRecord.new(RECORD_PATH).is_cleared(SET_FILE)
	picker.hide()
	_button("AddButton").pressed.emit()
	await _frames(2)
	var all_added: bool = not picker.visible and _text("Notice") == "入れられるステージは、もう全部入っています"
	# 50面あるステージ集には、入れられない。
	var many: Array[String] = []
	for index: int in StageSet.EDIT_MAX_STAGES:
		many.append("my_stage_%02d.txt" % (index + 10))
	await _open(many, [], 3)
	_button("AddButton").pressed.emit()
	await _frames(2)
	var full: bool = not picker.visible and _text("Notice") == "50面までです" and _editor()._view.rows.get_child_count() == 50
	if not (listed and stays and added and all_added and full):
		print("  入れる: 窓 %s %s・閉じない %s・入る %s %s・全部入れた %s・50面 %s（%s）" % [listed, texts, stays, added,
				_read().stage_files, all_added, full, _text("Notice")])
	return listed and stays and added and all_added and full


func _check_rename_delete() -> bool:
	await _open(FILES, [0, 0, 0], 3)
	_button("RenameButton").pressed.emit()
	await _frames(3)
	var dialog: MyStageRename = _stages._rename
	var edit: LineEdit = dialog.find_child("NameEdit", true, false) as LineEdit
	var asked: bool = dialog.visible and edit.text == "ためし"
	edit.text = "本番"
	dialog.get_ok_button().pressed.emit()
	await _frames(3)
	var name_changed: bool = _text("NameLabel") == "本番" and _read().set_name == "本番" and _read().stage_count() == 3 \
			and _editor().visible
	StageSetRecord.new(RECORD_PATH).record_reached(SET_FILE, 3)
	# 「消す」は、はじめは「やめる」を選んでおく（まちがえて Enter を押しても、消えないように）。
	_button("DeleteButton").grab_focus()
	_button("DeleteButton").pressed.emit()
	await _frames(3)
	var choice: MyChoiceDialog = _stages._sets._choice
	var asks: bool = choice.visible and _focus_name() == "CancelChoice"
	await _press(KEY_ENTER)
	await _frames(2)
	var kept: bool = not choice.visible and _editor().visible and FileAccess.file_exists(SET_FOLDER.path_join(SET_FILE)) \
			and _focus_name() == "DeleteButton"
	_button("DeleteButton").pressed.emit()
	await _frames(3)
	(choice.find_child("Choice0", true, false) as Button).pressed.emit()
	await _frames(3)
	var deleted: bool = not FileAccess.file_exists(SET_FOLDER.path_join(SET_FILE)) and not _editor().visible \
			and _stages._sets.page.is_visible_in_tree() and StageSetRecord.new(RECORD_PATH).reached_stage(SET_FILE, 3) == 1 \
			and FileAccess.file_exists(FOLDER.path_join(FILES[0])) and _focus_name() == "NewSetButton"
	if not (asked and name_changed and asks and kept and deleted):
		print("  名前と消す: 窓 %s・名前 %s・聞く %s・やめる %s・消す %s（%s）" % [asked, name_changed, asks, kept, deleted, _focus_name()])
	return asked and name_changed and asks and kept and deleted


func _check_play() -> bool:
	await _open([FILES[0], "my_stage_09.txt"], [0, 0], 3)
	_played = []
	_button("PlayButton").pressed.emit()
	await _frames(2)
	var blocked: bool = _played.is_empty() and _text("Notice") == "！2面目が見つかりません。外すか、入れ直してください" \
			and _row_names()[1] == "！見つかりません（my_stage_09.txt）"
	_select(1)
	_button("RemoveButton").pressed.emit()
	await _frames(2)
	_button("PlayButton").pressed.emit()
	await _frames(3)
	var started: bool = _played == [SET_FILE, 1, 1]
	if not (blocked and started):
		print("  遊ぶ: 止める %s（%s）%s・始まる %s %s" % [blocked, _text("Notice"), _row_names(), started, _played])
	return blocked and started


func _check_stats() -> bool:
	await _open(FILES, [0, 0, 0], 3)
	var record: StageSetRecord = StageSetRecord.new(RECORD_PATH)
	record.record_reached(SET_FILE, 3)
	for item: Array in [[FILES[0], 13, 2], [FILES[1], 11, 7], [FILES[2], 3, 1]]:
		for index: int in int(item[1]):
			record.record_try(SET_FILE, str(item[0]), index < int(item[2]))
	var plain: bool = _details()[0].begins_with("クリアで残機") and _button("AddButton").visible and not _button("ClearButton").visible \
			and _button("Mode0").text == "▶ ならべる"
	# キーで「記録を見る」を選ぶと、すぐ切りかわる。
	_button("Mode1").grab_focus()
	await _frames(2)
	var shown: bool = _details() == ["13回 遊んで、2回 やられた（15%）", "11回 遊んで、7回 やられた（64%） ← いちばんやられた面",
			"3回 遊んで、1回 やられた"] and _text("Caption") == "遊んだ記録（このパソコンで、このステージ集を遊んだ分だけ）" \
			and _text("Notice") == "残機をふやすなら、1面目の「クリアで残機」がおすすめ" and _button("Mode1").text == "▶ 記録を見る" \
			and _button("ClearButton").visible and not _button("AddButton").visible and _focus_name() == "Mode1"
	# 数字を見ながら、その場で「クリアで残機」を直せる。
	_select(0)
	_button("BonusPlusButton").pressed.emit()
	var edits: bool = _read().bonuses == [1, 0, 0] and _details()[0] == "13回 遊んで、2回 やられた（15%）" and _text("BonusValue") == "+1"
	# 順番を変えても、回数は面に付いていく。
	_button("DownButton").pressed.emit()
	var follows: bool = _details()[1] == "13回 遊んで、2回 やられた（15%）" and _details()[0].ends_with("← いちばんやられた面") \
			and _text("Notice") == "残機をふやすなら、「最初の残機」がおすすめ"
	# 「記録を消す」は、はじめは「やめる」を選んでおく。選んでいる面だけ消す。
	_button("ClearButton").grab_focus()
	_button("ClearButton").pressed.emit()
	await _frames(3)
	var choice: MyChoiceDialog = _stages._sets._choice
	var texts: Array[String] = []
	for button: Node in choice.find_children("*", "Button", true, false):
		texts.append((button as Button).text)
	var asks: bool = choice.visible and texts == ["2面目の記録だけ消す", "全部の面の記録を消す", "やめる"] and _focus_name() == "CancelChoice"
	(choice.find_child("Choice0", true, false) as Button).pressed.emit()
	await _frames(3)
	record = StageSetRecord.new(RECORD_PATH)
	var one: bool = _details()[1] == "まだ遊んでいません" and _details()[0].begins_with("11回") and record.tries(SET_FILE, FILES[0]) == 0 \
			and record.tries(SET_FILE, FILES[1]) == 11 and _text("Notice") == "2面目の記録を消しました" and _focus_name() == "ClearButton"
	_button("ClearButton").pressed.emit()
	await _frames(3)
	(choice.find_child("Choice1", true, false) as Button).pressed.emit()
	await _frames(3)
	record = StageSetRecord.new(RECORD_PATH)
	var all: bool = _details() == ["まだ遊んでいません", "まだ遊んでいません", "まだ遊んでいません"] \
			and _text("Notice") == "全部の面の記録を消しました" and record.tries(SET_FILE, FILES[1]) == 0 \
			and record.reached_stage(SET_FILE, 3) == 3
	# 「ならべる」にもどすと、元の字にもどる。開き直すと、いつも「ならべる」から。
	_button("Mode1").grab_focus()
	await _press(KEY_LEFT)
	await _frames(2)
	var back: bool = _focus_name() == "Mode0" and _details()[0].begins_with("クリアで残機") and _button("AddButton").visible \
			and _text("Caption") == "面の順番（全 3面）"
	_button("Mode1").grab_focus()
	await _frames(2)
	_editor().open(SET_FOLDER.path_join(SET_FILE))
	await _frames(2)
	var reopened: bool = _details()[0].begins_with("クリアで残機") and _button("Mode0").text == "▶ ならべる" and _button("AddButton").visible
	if not (plain and shown and edits and follows and asks and one and all and back and reopened):
		print("  記録: はじめ %s・見る %s %s「%s」・直せる %s・付いていく %s・聞く %s %s・1つ消す %s・全部消す %s・もどす %s・開き直す %s（%s）" % [
				plain, shown, _details(), _text("Notice"), edits, follows, asks, texts, one, all, back, reopened, _focus_name()])
	return plain and shown and edits and follows and asks and one and all and back and reopened


func _check_keys() -> bool:
	await _open(FILES, [0, 0, 0], 3)
	var inside: bool = true
	var seen: Dictionary[String, bool] = {}
	for step: int in 30:
		await _press(KEY_TAB if step < 16 else [KEY_DOWN, KEY_RIGHT][step % 2])
		inside = inside and _focused() != null and _editor().is_ancestor_of(_focused())
		seen[_focus_name()] = true
	var reached: bool = seen.has("BackButton") and seen.has("LivesPlusButton") and seen.has("AddButton") and seen.has("UpButton")
	# 行で ↓ → 次の行。Enter → 下の列。下の列で押しても選択は残り、↑ で、選んでいた行へもどる。
	(_editor()._view.rows.get_child(0) as Control).grab_focus()
	await _press(KEY_DOWN)
	var second: bool = _editor().selected_index() == 1 and _focused() == _editor()._view.rows.get_child(1)
	await _press(KEY_ENTER)
	await _frames(1)
	var to_bar: bool = _focus_name() == "UpButton" and _editor().selected_index() == 1
	await _press(KEY_RIGHT)
	await _press(KEY_ENTER)
	await _frames(1)
	var stays: bool = _focus_name() == "DownButton" and _editor().selected_index() == 2 \
			and _read().stage_files == [FILES[0], FILES[2], FILES[1]]
	await _press(KEY_UP)
	var to_row: bool = _focused() == _editor()._view.rows.get_child(2)
	var hint: String = ""
	_button("RemoveButton").grab_focus()
	await _frames(2)
	if _stages.find_child("Hint", true, false) != null:
		hint = (_stages.find_child("Hint", true, false) as Label).text
	await _press(KEY_ESCAPE)
	await _frames(3)
	var closed: bool = not _editor().visible and _stages.visible and _stages._sets.page.is_visible_in_tree() \
			and _focused() == _stages._sets.page.row_for(SET_FOLDER.path_join(SET_FILE)).play_button
	await _press(KEY_ESCAPE)
	await _frames(2)
	var left: bool = not _stages.visible
	if not (inside and reached and second and to_bar and stays and to_row and closed and left):
		print("  キー: 外へ出ない %s・回る %s %s・↓ %s・Enter %s・押しても残る %s・↑ %s・Esc %s（%s）・もう1回 %s・説明「%s」" % [inside,
				reached, seen.keys(), second, to_bar, stays, to_row, closed, _focus_name(), left, hint])
	return inside and reached and second and to_bar and stays and to_row and closed and left


## ステージ集のファイルを書き直して、作る画面を開く。記録は消す。
func _open(files: Array[String], bonuses: Array[int], lives: int) -> void:
	var stage_set: StageSet = StageSet.new()
	stage_set.set_name = "ためし"
	stage_set.start_lives = lives
	for index: int in files.size():
		stage_set.add_stage(files[index], bonuses[index] if index < bonuses.size() else 0)
	StageSetStore.new(SET_FOLDER).write(SET_FOLDER.path_join(SET_FILE), stage_set)
	StageSetRecord.new(RECORD_PATH).clear(SET_FILE)
	_stages.open_sets("")
	await _frames(2)
	_editor().open(SET_FOLDER.path_join(SET_FILE))
	await _frames(3)


func _editor() -> MyStageSetEditor:
	return _stages._sets.editor


func _read() -> StageSet:
	return StageSetStore.new(SET_FOLDER).read(SET_FOLDER.path_join(SET_FILE)).stage_set


func _button(node_name: String) -> Button:
	return _editor().find_child(node_name, true, false) as Button


func _text(node_name: String) -> String:
	return (_editor().find_child(node_name, true, false) as Label).text


func _select(index: int) -> void:
	(_editor()._view.rows.get_child(index) as Control).grab_focus()


func _details() -> Array[String]:
	var details: Array[String] = []
	for row: Node in _editor()._view.rows.get_children():
		details.append((row as MyStageSetStageRow).detail_text())
	return details


func _row_names() -> Array[String]:
	var names: Array[String] = []
	for row: Node in _editor()._view.rows.get_children():
		names.append((row.find_child("NameLabel", true, false) as Label).text)
	return names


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


func _write_stage(file_name: String, stage_name: String, enemies: int) -> void:
	var data: StageData = StageEdit.make_new()
	for index: int in enemies:
		StageEdit.place_enemy(data, "gray", Vector2i(22, 3 + index * 3), 8)
	CustomStageStore.new(FOLDER).write(FOLDER.path_join(file_name), data, stage_name)


func _clean() -> void:
	for folder: String in [FOLDER, SET_FOLDER]:
		if DirAccess.dir_exists_absolute(folder):
			for file_name: String in DirAccess.get_files_at(folder):
				DirAccess.remove_absolute(folder.path_join(file_name))
			DirAccess.remove_absolute(folder)
	if FileAccess.file_exists(RECORD_PATH):
		DirAccess.remove_absolute(RECORD_PATH)
