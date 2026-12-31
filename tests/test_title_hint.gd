extends Node
## PC のタイトル画面の、使いやすさの確認用（TitleHint・TitleCursor・Title のボタンのつなぎ方）。始まるとすぐ、
## 次のことを自動で調べて OK / NG を出す:
## ・説明: 下の行に、選んでいるボタンの説明と、キーの使い方が出る。セーブがないときは「はじめから」が選ばれている
## ・乗せる: マウスを乗せたボタンが、そのまま選んでいるボタンになる。メダルは、説明だけ出る。セーブがないときは
## 　「ロード」が出ていない
## ・上下: いちばん上で ↑ を押すといちばん下の段へ、いちばん下の段で ↓ を押すといちばん上へ行く。←→ は、同じ段の
## 　となりへ移り、となりがなければ動かない
## ・つづき: セーブがあるときは、最初から「ロード」が選ばれている
## ・タッチ: タッチのときは、下の行は「タップで選ぶ」のまま（隠れる）。PC にもどすと、説明がまた出る

enum Check { WAITING, OK, NG }

const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const PLAIN_TEXT: String = "クリック または Enter で選ぶ"
## 本物の設定とセーブのファイルを書きかえないよう、確かめる間だけ使うファイル。
const SETTINGS_PATH: String = "user://test_title_hint_settings.cfg"
const SAVE_PATH: String = "user://test_title_hint_save.cfg"
const RECORD_PATH: String = "user://test_title_hint_record.cfg"
const STAGES_FOLDER: String = "user://test_title_hint_stages"
## つづきから始める面（どの面でもよい）。
const SAVED_STAGE: int = 7
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)
## だれも乗っていない、画面の左上のすみ。
const EMPTY_POINT: Vector2 = Vector2(4.0, 300.0)

var _label: Label = null
var _title: Title = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	TouchControls.active = false
	_clean()
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_label = Label.new()
	_label.position = LABEL_POSITION
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_label)
	await _open_title()
	var text: Check = _result(_check_text(), "説明")
	var hover: Check = _result(await _check_hover(), "乗せる")
	var up_down: Check = _result(_check_wrap(), "上下")
	var touch: Check = _result(await _check_touch(), "タッチ")
	var save: SaveData = SaveData.new(SAVE_PATH)
	save.read()
	save.record_reached(SAVED_STAGE, Difficulty.Level.NORMAL)
	await _open_title()
	var saved: Check = _result(_check_saved(), "つづき")
	_clean()
	_label.text = "タイトルの説明の確認: 説明 %s / 乗せる %s / 上下 %s / つづき %s / タッチ %s" % [
			CHECK_PLAIN[text], CHECK_PLAIN[hover], CHECK_PLAIN[up_down], CHECK_PLAIN[saved], CHECK_PLAIN[touch]]
	print(_label.text)


func _check_text() -> bool:
	var focused: bool = _focus() == _button("StartButton")
	var shown: bool = _hint().text == TitleHint.FIRST_START_TEXT + "\n" + TitleHint.KEYS_TEXT
	if not (focused and shown):
		print("  説明: 選んでいるのは %s、下の行は「%s」" % [_focus(), _hint().text])
	return focused and shown


func _check_hover() -> bool:
	await _move_mouse(_center(_button("SpecialButton")))
	var moved: bool = _focus() == _button("SpecialButton") and _shows(TitleHint.TEXTS["SpecialButton"])
	# つづきから遊べるものがないので、「ロード」は出ていない。
	var locked: bool = not _button("ContinueButton").visible
	await _move_mouse(_center(_title.get_node("MedalPanel/Rows/MedalRow") as Control))
	var medal: bool = _focus() == _button("SpecialButton") and _shows(TitleHint.TEXTS["MedalRow"])
	# マウスをどけると、選んでいるボタンの説明にもどる。
	await _move_mouse(EMPTY_POINT)
	var back: bool = _shows(TitleHint.TEXTS["SpecialButton"])
	if not (moved and locked and medal and back):
		print("  乗せる: 選ぶ %s / ロードなし %s / メダル %s / どける %s（下の行「%s」）" % [moved, locked, medal, back, _hint().text])
	return moved and locked and medal and back


func _check_wrap() -> bool:
	var first: Button = _button("StartButton")
	var last: Button = _button("SettingsButton")
	var how_to: Button = _button("HowToPlayButton")
	# いちばん下の段は「あそびかた」「設定」の2つ。上からは左の「あそびかた」へ入り、どちらからも ↓ でいちばん上へ。
	var wraps: bool = first.find_valid_focus_neighbor(SIDE_TOP) == how_to \
			and last.find_valid_focus_neighbor(SIDE_BOTTOM) == first \
			and how_to.find_valid_focus_neighbor(SIDE_BOTTOM) == first \
			and how_to.find_valid_focus_neighbor(SIDE_RIGHT) == last \
			and last.find_valid_focus_neighbor(SIDE_LEFT) == how_to \
			and last.find_valid_focus_neighbor(SIDE_TOP) == _button("StageMakeButton")
	# 出ていない「ロード」と「エクストラ」は、とばす。
	var skips: bool = first.find_valid_focus_neighbor(SIDE_BOTTOM) == _button("SpecialButton")
	var stays: bool = first.find_valid_focus_neighbor(SIDE_LEFT) == first \
			and last.find_valid_focus_neighbor(SIDE_RIGHT) == last
	if not (wraps and skips and stays):
		print("  上下: 回る %s / とばす %s / 左右は動かない %s" % [wraps, skips, stays])
	return wraps and skips and stays


func _check_touch() -> bool:
	TouchControls.active = true
	await _frames(3)
	var touch_text: bool = _hint().text == TouchTexts.TEXTS[PLAIN_TEXT] and not _hint().visible
	_button("StartButton").grab_focus()
	await _move_mouse(_center(_button("SpecialButton")))
	var stays: bool = _focus() != _button("SpecialButton")
	TouchControls.active = false
	await _move_mouse(EMPTY_POINT)
	await _frames(3)
	var pc_again: bool = _hint().visible and _hint().text.ends_with(TitleHint.KEYS_TEXT)
	if not (touch_text and stays and pc_again):
		print("  タッチ: 字 %s / 選ばない %s / PC にもどる %s（下の行「%s」）" % [touch_text, stays, pc_again, _hint().text])
	return touch_text and stays and pc_again


func _check_saved() -> bool:
	var focused: bool = _focus() == _button("ContinueButton")
	var shown: bool = _shows(TitleHint.TEXTS["ContinueButton"])
	var start_plain: bool = _button("StartButton").find_valid_focus_neighbor(SIDE_BOTTOM) == _button("ContinueButton")
	if not (focused and shown and start_plain):
		print("  つづき: 選んでいるのは %s、下の行は「%s」" % [_focus(), _hint().text])
	return focused and shown and start_plain


func _open_title() -> void:
	if _title != null:
		_title.queue_free()
		await _frames(2)
	_title = TITLE_SCENE.instantiate() as Title
	# 確認用シーンに残って結果を見られるよう、ほかの画面へは移らない設定にする。
	_title.game_scene_path = ""
	_title.stage_maker_scene_path = ""
	_title.tutorial_scene_path = ""
	_title.settings_path = SETTINGS_PATH
	_title.save_path = SAVE_PATH
	_title.record_path = RECORD_PATH
	_title.my_stages_folder = STAGES_FOLDER
	# 本物のステージ集の進み具合で、「ロード」が出たり消えたりしないように。
	_title.stage_sets_folder = "user://test_no_stage_sets"
	_title.stage_set_record_path = "user://test_no_stage_set_records.cfg"
	add_child(_title)
	await _move_mouse(EMPTY_POINT)
	await _frames(6)


func _shows(description: String) -> bool:
	return _hint().text == description + "\n" + TitleHint.KEYS_TEXT


func _hint() -> Label:
	return _title.get_node("HintLabel") as Label


func _button(node_name: String) -> Button:
	return _title.get_node("%" + node_name) as Button


func _focus() -> Control:
	return get_viewport().gui_get_focus_owner()


func _center(control: Control) -> Vector2:
	return control.get_global_rect().get_center()


## マウスを動かしたことにする（本物のマウスの場所は変えない）。
func _move_mouse(point: Vector2) -> void:
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = get_viewport().get_screen_transform() * point
	motion.global_position = motion.position
	Input.parse_input_event(motion)
	await _frames(3)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _clean() -> void:
	for path: String in [SETTINGS_PATH, SAVE_PATH, RECORD_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _result(ok: bool, label: String) -> Check:
	if not ok:
		print("  %s: NG" % label)
	return Check.OK if ok else Check.NG
