extends Control
## キー配置を変える設定の確認用。始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・はじめの配置: 上下左右が W S A D、撃つが左クリック、地雷が右クリックとスペース
## ・変える: 「地雷 2」を E キーにすると、E で地雷の操作になり、スペースでは地雷の操作にならない
## ・入れかえ: 「上」に S を入れると、S だった「下」が W になる（同じキーが2つの操作に入らない）
## ・使えないキー: Esc とホイールの回転は割り当てられない
## ・保存: ファイルに書いて読み直すと、同じ配置と音量になる
## ・こわれたファイル: 読めない値はその操作だけ、同じキーが2つあるときは全部、はじめの配置になる
## ・画面: 設定画面でボタンを押してからキーを押すと割り当たり、Esc でやめられ、「もどす」で戻る
## 調べ終わると、下に出る設定画面を手でさわれる（本物の設定は書きかえない）。

enum Check { WAITING, OK, NG }

const SETTINGS_SCREEN_SCENE: PackedScene = preload("res://scenes/ui/settings_screen.tscn")
## 本物の設定を書きかえないよう、確認用のファイルを使う。
const TEST_PATH: String = "user://test_key_bindings.cfg"
const BROKEN_PATH: String = "user://test_key_bindings_broken.cfg"
## SLOTS の番号（scripts/key_bindings.gd と同じ順番）。
const SLOT_UP: int = 0
const SLOT_DOWN: int = 1
const SLOT_FIRE: int = 4
const SLOT_MINE_2: int = 6
const DEFAULT_TEXTS: Array[String] = ["W", "S", "A", "D", "左クリック", "右クリック", "Space"]
## 保存を調べるときの音量（%）。キー配置と一緒に書いても、音量が残ることを確かめる。
const SAVED_BGM: int = 30
## 入力を送ってから、画面が受け取るまでに待つフレーム数。
const INPUT_FRAMES: int = 3
const FONT_SIZE: int = 13
const TEXT_POSITION: Vector2 = Vector2(8.0, 4.0)
const CHECK_NAMES: Array[String] = [
	"はじめの配置", "変える", "入れかえ", "使えないキー", "保存", "こわれたファイル", "画面",
]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _label: Label = null
var _screen: SettingsScreen = null
var _checks: Array[Check] = []
var _notes: Array[String] = []


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_screen = SETTINGS_SCREEN_SCENE.instantiate() as SettingsScreen
	add_child(_screen)
	_label = Label.new()
	_label.position = TEXT_POSITION
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	add_child(_label)
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	_set_check(0, _check_defaults())
	_set_check(1, _check_change())
	_set_check(2, _check_swap())
	_set_check(3, _check_reserved())
	_set_check(4, _check_save())
	_set_check(5, _check_broken())
	_set_check(6, await _check_screen())
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	print("キー配置の確認: " + " / ".join(parts))
	# 調べ終わったら、はじめの配置の設定画面を手でさわれるようにする。
	# 結果は1行にまとめる（項目ごとの行は、設定画面と重なって読みにくいため。くわしい結果は出力に出ている）。
	var failed: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		if _checks[index] != Check.OK:
			failed.append(CHECK_NAMES[index])
	_label.text = ("キー配置の確認: %d 項目すべて OK" % CHECK_NAMES.size() if failed.is_empty()
			else "キー配置の確認: NG（%s）" % "・".join(failed))
	KeyBindings.new().apply()
	_screen.open(GameSettings.new(TEST_PATH))


func _exit_tree() -> void:
	# 確認で変えた操作を、はじめの配置に戻しておく。
	KeyBindings.new().apply()


func _check_defaults() -> bool:
	var keys: KeyBindings = KeyBindings.new()
	var texts: Array[String] = _texts(keys)
	_notes[0] = "・".join(texts)
	return texts == DEFAULT_TEXTS


func _check_change() -> bool:
	var keys: KeyBindings = KeyBindings.new()
	keys.assign(SLOT_MINE_2, _key_code(KEY_E))
	keys.apply()
	var with_e: bool = _is_action(_key_event(KEY_E), &"place_mine")
	var with_space: bool = _is_action(_key_event(KEY_SPACE), &"place_mine")
	var with_right_click: bool = _is_action(_mouse_event(MOUSE_BUTTON_RIGHT), &"place_mine")
	var move_kept: bool = _is_action(_key_event(KEY_W), &"move_up")
	_notes[1] = "地雷 2 を E に → E: %s、スペース: %s、右クリック: %s" % [
			_yes_no(with_e), _yes_no(with_space), _yes_no(with_right_click)]
	return with_e and not with_space and with_right_click and move_kept


func _check_swap() -> bool:
	var keys: KeyBindings = KeyBindings.new()
	keys.assign(SLOT_UP, _key_code(KEY_S))
	keys.apply()
	var texts: Array[String] = _texts(keys)
	_notes[2] = "上に S → 上 %s・下 %s" % [texts[SLOT_UP], texts[SLOT_DOWN]]
	return (texts[SLOT_UP] == "S" and texts[SLOT_DOWN] == "W"
			and _is_action(_key_event(KEY_S), &"move_up") and not _is_action(_key_event(KEY_S), &"move_down")
			and _is_action(_key_event(KEY_W), &"move_down"))


func _check_reserved() -> bool:
	var escape_code: String = KeyBindings.event_to_code(_key_event(KEY_ESCAPE))
	var wheel_code: String = KeyBindings.event_to_code(_mouse_event(MOUSE_BUTTON_WHEEL_UP))
	var keys: KeyBindings = KeyBindings.new()
	keys.assign(SLOT_FIRE, "%s%d" % [KeyBindings.KEY_PREFIX, KEY_ESCAPE])
	var fire_text: String = KeyBindings.code_to_text(keys.codes[SLOT_FIRE])
	_notes[3] = "Esc: %s、ホイールの回転: %s、撃つに Esc → %s のまま" % [
			"使えない" if escape_code.is_empty() else "使える",
			"使えない" if wheel_code.is_empty() else "使える", fire_text]
	return escape_code.is_empty() and wheel_code.is_empty() and fire_text == DEFAULT_TEXTS[SLOT_FIRE]


func _check_save() -> bool:
	var settings: GameSettings = GameSettings.new(TEST_PATH)
	settings.bgm_volume = SAVED_BGM
	settings.keys.assign(SLOT_MINE_2, _key_code(KEY_E))
	settings.keys.assign(SLOT_FIRE, "%s%d" % [KeyBindings.MOUSE_PREFIX, MOUSE_BUTTON_MIDDLE])
	var error: Error = settings.write()
	var loaded: GameSettings = GameSettings.new(TEST_PATH)
	loaded.read()
	_notes[4] = "読み直し → 撃つ %s・地雷 2 %s・BGM %d%%" % [
			KeyBindings.code_to_text(loaded.keys.codes[SLOT_FIRE]),
			KeyBindings.code_to_text(loaded.keys.codes[SLOT_MINE_2]), loaded.bgm_volume]
	return error == OK and loaded.keys.codes == settings.keys.codes and loaded.bgm_volume == SAVED_BGM


func _check_broken() -> bool:
	# 1つだけ読めない値: その操作だけ、はじめの配置になる。
	var file: ConfigFile = ConfigFile.new()
	file.set_value(KeyBindings.SECTION, "move_up", "こわれた値")
	file.set_value(KeyBindings.SECTION, "fire", 12345)
	file.set_value(KeyBindings.SECTION, "place_mine_2", _key_code(KEY_E))
	file.save(BROKEN_PATH)
	var partly: GameSettings = GameSettings.new(BROKEN_PATH)
	partly.read()
	var partly_texts: Array[String] = _texts(partly.keys)
	# 同じキーが2つの操作にある: 全部、はじめの配置になる。
	file.set_value(KeyBindings.SECTION, "move_up", _key_code(KEY_E))
	file.save(BROKEN_PATH)
	var doubled: GameSettings = GameSettings.new(BROKEN_PATH)
	doubled.read()
	_notes[5] = "読めない値 → 上 %s・撃つ %s・地雷 2 %s、同じキーが2つ → 地雷 2 %s" % [
			partly_texts[SLOT_UP], partly_texts[SLOT_FIRE], partly_texts[SLOT_MINE_2],
			_texts(doubled.keys)[SLOT_MINE_2]]
	return (partly_texts[SLOT_UP] == "W" and partly_texts[SLOT_FIRE] == "左クリック"
			and partly_texts[SLOT_MINE_2] == "E" and _texts(doubled.keys) == DEFAULT_TEXTS)


## 設定画面でボタンを押し、キーを送って、割り当てと表示が変わること。
func _check_screen() -> bool:
	var settings: GameSettings = GameSettings.new(TEST_PATH)
	settings.keys.reset()
	_screen.open(settings)
	var button: Button = _screen.find_child("KeyButton%d" % SLOT_MINE_2, true, false) as Button
	if button == null:
		_notes[6] = "操作のボタンが見つからない"
		return false
	var shown: bool = button.text == DEFAULT_TEXTS[SLOT_MINE_2]
	# Esc でやめる: 割り当ては変わらず、設定画面も閉じない。
	button.pressed.emit()
	await _wait_frames(INPUT_FRAMES)
	var waiting: bool = button.text == SettingsScreen.WAITING_TEXT
	await _press_key(KEY_ESCAPE)
	var cancelled: bool = button.text == DEFAULT_TEXTS[SLOT_MINE_2] and _screen.visible
	# E を押す: 地雷 2 が E になり、ゲームの操作にもすぐ反映される。
	button.pressed.emit()
	await _wait_frames(INPUT_FRAMES)
	await _press_key(KEY_E)
	var assigned: bool = button.text == "E" and _is_action(_key_event(KEY_E), &"place_mine")
	# 「もどす」ではじめの配置に戻る。
	(_screen.find_child("ResetKeysButton", true, false) as Button).pressed.emit()
	await _wait_frames(INPUT_FRAMES)
	var reset_done: bool = (button.text == DEFAULT_TEXTS[SLOT_MINE_2]
			and _is_action(_key_event(KEY_SPACE), &"place_mine"))
	_screen.close()
	_notes[6] = "ボタンを押す: %s、Esc: %s、E を押す: %s、もどす: %s" % [
			"待つ" if waiting else "待たない", "やめる" if cancelled else "やめない",
			"E になる" if assigned else "変わらない", "戻る" if reset_done else "戻らない"]
	return shown and waiting and cancelled and assigned and reset_done


func _press_key(key: Key) -> void:
	var event: InputEventKey = _key_event(key)
	event.pressed = true
	Input.parse_input_event(event)
	await _wait_frames(INPUT_FRAMES)
	var release: InputEventKey = _key_event(key)
	Input.parse_input_event(release)
	await _wait_frames(INPUT_FRAMES)


func _wait_frames(frames: int) -> void:
	for frame: int in frames:
		await get_tree().process_frame


func _texts(keys: KeyBindings) -> Array[String]:
	var texts: Array[String] = []
	for code: String in keys.codes:
		texts.append(KeyBindings.code_to_text(code))
	return texts


static func _key_code(key: Key) -> String:
	return "%s%d" % [KeyBindings.KEY_PREFIX, key]


static func _key_event(key: Key) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = key
	return event


static func _mouse_event(button: MouseButton) -> InputEventMouseButton:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	event.button_index = button
	return event


static func _is_action(event: InputEvent, action: StringName) -> bool:
	return InputMap.event_is_action(event, action)


static func _yes_no(value: bool) -> String:
	return "効く" if value else "効かない"


func _set_check(index: int, ok: bool) -> void:
	_checks[index] = Check.OK if ok else Check.NG
	_update_label()


func _update_label() -> void:
	var lines: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		lines.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	_label.text = "\n".join(lines)
