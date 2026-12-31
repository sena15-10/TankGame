extends Node
## 作ったステージの名前を変える（MyStageRename。仕様書 8-2）の確認用。確認用のフォルダにステージを2つ作り、
## 一覧（MyStages）を開いて、次のことを自動で調べて OK / NG を出す:
## ・開く: 行の「名前」で窓が開き、いまの名前が入って、全部選ばれている。20 文字までしか打てない
## ・変える: 名前を打って「変える」で、ファイルの名前（my_stage_01.txt）と地図・敵はそのままで、名前だけが変わる。
## 　一覧にも新しい名前が出て、その行が選ばれている
## ・Enter: 名前を打って Enter でも決まる。前と後ろの空白（全角も）は取る
## ・空: 名前が空（空白だけ）のときは、窓を閉じずに、わけを出す。ファイルは変わらない
## ・やめる: 「やめる」で閉じると、何も変わらない
## ・同じ: 同じ名前のまま決めたときは、ファイルを書き直さない（保存した日時を変えないため）
## ・読めない: 窓を開いている間にファイルがなくなったら、窓を閉じずに、わけを出す
## ・タッチ: タッチのときは「名前」のボタンを出さない（スマホの画面は、まだ作っていない）
## 調べ終わったら、一覧をそのまま出しておくので、マウスで「名前」を押してためせる。

enum Check { WAITING, OK, NG }

const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const FIRST_FILE: String = "my_stage_01.txt"
const SECOND_FILE: String = "my_stage_02.txt"
const FIRST_NAME: String = "たろうの面"
const SECOND_NAME: String = "はなこの面"
const NEW_NAME: String = "あたらしい名前"
const ENTER_NAME: String = "エンターで決めた"
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)

var _label: Label = null
var _stages: MyStages = null
## 本物のステージにさわらないよう、確かめる間だけ使うフォルダ。
var _folder: String = ""


func _ready() -> void:
	_folder = "user://" + String(name).to_snake_case()
	TouchControls.active = false
	_clean()
	_write_stages()
	_stages = MyStages.new()
	_stages.folder = _folder
	add_child(_stages)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 120
	add_child(layer)
	_label = Label.new()
	_label.position = LABEL_POSITION
	layer.add_child(_label)
	_stages.open()
	await _frames(3)
	var results: PackedStringArray = PackedStringArray()
	for item: Array in [["開く", _check_open], ["変える", _check_change], ["Enter", _check_enter], ["空", _check_empty],
			["やめる", _check_cancel], ["同じ", _check_same], ["読めない", _check_missing], ["タッチ", _check_touch]]:
		var ok: bool = await (item[1] as Callable).call()
		results.append("%s %s" % [item[0], CHECK_PLAIN[Check.OK if ok else Check.NG]])
	_label.text = "名前を変える窓の確認: %s" % " / ".join(results)
	print(_label.text)
	_clean()
	_write_stages()
	_stages.open()


func _exit_tree() -> void:
	_clean()


func _check_open() -> bool:
	var row: MyStageRow = _row(FIRST_FILE)
	var shown: bool = row.rename_button.visible and row.buttons().has(row.rename_button)
	row.rename_button.pressed.emit()
	await _frames(2)
	var edit: LineEdit = _edit()
	var opened: bool = _dialog().visible and edit.text == FIRST_NAME and edit.get_selected_text() == FIRST_NAME \
			and edit.has_focus()
	var limit: bool = edit.max_length == CustomStageFile.MAX_NAME_LENGTH
	# 文字の数（「5/20」）、後ろの暗い幕、一覧と同じ大きさのボタン。
	var count: Label = _dialog().find_child("Count", true, false) as Label
	var counted: bool = count.text == "%d/%d" % [FIRST_NAME.length(), CustomStageFile.MAX_NAME_LENGTH]
	edit.text = "あ"
	edit.text_changed.emit(edit.text)
	counted = counted and count.text == "1/%d" % CustomStageFile.MAX_NAME_LENGTH
	var curtain: ColorRect = _dialog().get_parent().get_node("RenameCurtain") as ColorRect
	var dimmed: bool = curtain.visible
	var big: bool = _dialog().get_ok_button().size.y >= MyStageRename.BUTTON_SIZE.y \
			and _dialog().get_ok_button().text == MyStageRename.OK_TEXT
	_dialog().hide()
	await _frames(1)
	dimmed = dimmed and not curtain.visible
	var ok: bool = shown and opened and limit and counted and dimmed and big
	if not ok:
		print("  開く: ボタン %s・窓 %s（%s）・文字数 %s・数える %s（%s）・幕 %s・大きいボタン %s" % [shown, opened, edit.text,
				limit, counted, count.text, dimmed, big])
	return ok


func _check_change() -> bool:
	var before: CustomStageFile.Parsed = _read(FIRST_FILE)
	await _ask(FIRST_FILE)
	_edit().text = NEW_NAME
	_dialog().get_ok_button().pressed.emit()
	await _frames(4)
	var after: CustomStageFile.Parsed = _read(FIRST_FILE)
	var closed: bool = not _dialog().visible
	var name_ok: bool = after.error.is_empty() and after.stage_name == NEW_NAME
	# 名前のほかは、1文字も変わらない。
	var same_data: bool = CustomStageFile.to_text(after.data, FIRST_NAME) == CustomStageFile.to_text(before.data, FIRST_NAME)
	var files: PackedStringArray = DirAccess.get_files_at(_folder)
	var same_files: bool = files.size() == 2 and files.has(FIRST_FILE) and files.has(SECOND_FILE)
	var row: MyStageRow = _row(FIRST_FILE)
	var listed: bool = row != null and row._name_label.text == NEW_NAME and _row(SECOND_FILE)._name_label.text == SECOND_NAME
	var focused: bool = row != null and row.is_ancestor_of(get_viewport().gui_get_focus_owner())
	var ok: bool = closed and name_ok and same_data and same_files and listed and focused
	if not ok:
		print("  変える: 閉じる %s・名前 %s（%s）・中身 %s・ファイル %s %s・一覧 %s・選択 %s" % [closed, name_ok,
				after.stage_name, same_data, same_files, files, listed, focused])
	return ok


func _check_enter() -> bool:
	await _ask(SECOND_FILE)
	_edit().text = "  %s　 " % ENTER_NAME
	_edit().text_submitted.emit(_edit().text)
	await _frames(4)
	var ok: bool = not _dialog().visible and _read(SECOND_FILE).stage_name == ENTER_NAME
	if not ok:
		print("  Enter: 窓 %s・名前「%s」" % [_dialog().visible, _read(SECOND_FILE).stage_name])
	return ok


func _check_empty() -> bool:
	await _ask(FIRST_FILE)
	_edit().text = " 　 "
	_dialog().get_ok_button().pressed.emit()
	await _frames(2)
	var problem: String = _problem()
	var stays: bool = _dialog().visible and problem == "！" + MyStageRename.NO_NAME
	var unchanged: bool = _read(FIRST_FILE).stage_name == NEW_NAME
	_dialog().hide()
	# 次に開いたときは、前のわけが残っていない。
	await _ask(FIRST_FILE)
	var cleared: bool = _problem().is_empty()
	_dialog().hide()
	var ok: bool = stays and unchanged and cleared
	if not ok:
		print("  空: 開いたまま %s（%s）・変わらない %s・わけが消える %s" % [stays, problem, unchanged, cleared])
	return ok


func _check_cancel() -> bool:
	await _ask(FIRST_FILE)
	_edit().text = "やめた名前"
	_dialog().get_cancel_button().pressed.emit()
	await _frames(2)
	var ok: bool = not _dialog().visible and _read(FIRST_FILE).stage_name == NEW_NAME \
			and _row(FIRST_FILE)._name_label.text == NEW_NAME
	if not ok:
		print("  やめる: 窓 %s・名前 %s" % [_dialog().visible, _read(FIRST_FILE).stage_name])
	return ok


func _check_same() -> bool:
	# 書き直したかどうかは、ファイルを読めなくしておくと分かる（書き直せば、わけが出て窓が残る）。
	await _ask(FIRST_FILE)
	var path: String = _folder.path_join(FIRST_FILE)
	var text: String = FileAccess.get_file_as_string(path)
	FileAccess.set_read_only_attribute(path, true)
	_dialog().get_ok_button().pressed.emit()
	await _frames(3)
	var closed: bool = not _dialog().visible
	FileAccess.set_read_only_attribute(path, false)
	var ok: bool = closed and FileAccess.get_file_as_string(path) == text
	if not ok:
		print("  同じ: 閉じる %s（%s）" % [closed, _problem()])
	_dialog().hide()
	return ok


func _check_missing() -> bool:
	await _ask(SECOND_FILE)
	DirAccess.remove_absolute(_folder.path_join(SECOND_FILE))
	_edit().text = "もうない"
	_dialog().get_ok_button().pressed.emit()
	await _frames(2)
	var problem: String = _problem()
	var ok: bool = _dialog().visible and problem.begins_with("！このステージは読めません") \
			and not FileAccess.file_exists(_folder.path_join(SECOND_FILE))
	if not ok:
		print("  読めない: 窓 %s・わけ「%s」" % [_dialog().visible, problem])
	_dialog().hide()
	return ok


func _check_touch() -> bool:
	var list: MyStageList = _stages.get_node("Content/Scroll") as MyStageList
	var row: MyStageRow = _row(FIRST_FILE)
	list.set_touch(true)
	await _frames(2)
	var hidden: bool = not row.rename_button.visible and not row.buttons().has(row.rename_button) \
			and row.buttons().size() == 3
	list.set_touch(false)
	await _frames(2)
	var back: bool = row.rename_button.visible and row.buttons().size() == 4
	var ok: bool = hidden and back
	if not ok:
		print("  タッチ: 隠れる %s・PC にもどる %s" % [hidden, back])
	return ok


## file_name の行の「名前」を押して、窓が開くまで待つ。
func _ask(file_name: String) -> void:
	_row(file_name).rename_button.pressed.emit()
	await _frames(2)


func _dialog() -> MyStageRename:
	return _stages.get_node("RenameDialog") as MyStageRename


func _edit() -> LineEdit:
	return _dialog().find_child("NameEdit", true, false) as LineEdit


func _problem() -> String:
	return (_dialog().find_child("Problem", true, false) as Label).text


func _row(file_name: String) -> MyStageRow:
	for child: Node in _stages.get_node("Content/Scroll/Rows").get_children():
		var row: MyStageRow = child as MyStageRow
		if row.entry.file_name == file_name:
			return row
	return null


func _read(file_name: String) -> CustomStageFile.Parsed:
	return CustomStageStore.new(_folder).read(_folder.path_join(file_name))


func _write_stages() -> void:
	var store: CustomStageStore = CustomStageStore.new(_folder)
	var names: Array[String] = [FIRST_NAME, SECOND_NAME]
	for index: int in names.size():
		var data: StageData = StageEdit.make_new()
		for enemy: int in index + 2:
			StageEdit.place_enemy(data, "brown", Vector2i(12 + enemy, 5), StageEdit.MAX_ENEMIES)
		StageEdit.place(data, StageEdit.Part.WALL, Vector2i(6, 6 + index))
		var error: String = store.write(_folder.path_join("my_stage_%02d.txt" % (index + 1)), data, names[index])
		if not error.is_empty():
			print("  書けない: ", error)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(_folder):
		return
	for file_name: String in DirAccess.get_files_at(_folder):
		FileAccess.set_read_only_attribute(_folder.path_join(file_name), false)
		DirAccess.remove_absolute(_folder.path_join(file_name))
	DirAccess.remove_absolute(_folder)
