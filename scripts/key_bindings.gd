class_name KeyBindings
extends RefCounted
## キー配置（どの操作を、どのキー・マウスのボタンで行うか）。設定画面で変えられ、設定のファイルに残る。
## 例: 「地雷 2」をスペースから E キーに変えると、E キーで地雷を置けるようになる。
## 変えられるのはキーボードとマウスだけ。ゲームパッドのボタンは、仕様書 4-1 の配置で固定
## （パッドは scripts/player_input.gd が、ボタンを直接読んでいる）。
##
## 割り当ては文字で持つ。キーは「key:番号」（キーの場所の番号。physical_keycode）、
## マウスのボタンは「mouse:番号」。キーを場所で覚えるのは、キーボードの種類が違っても同じ場所のキーで動くように。

const SECTION: String = "keys"
const KEY_PREFIX: String = "key:"
const MOUSE_PREFIX: String = "mouse:"
## 変えられる操作の一覧。同じ操作に2つ割り当てられるもの（地雷）は、2行に分ける。
## action は操作の名前（project.godot の [input]）、index はその操作の何番目の割り当てか、
## save_key は設定のファイルでの名前、label は設定画面に出す名前。
const SLOTS: Array[Dictionary] = [
	{"action": &"move_up", "index": 0, "save_key": "move_up", "label": "上"},
	{"action": &"move_down", "index": 0, "save_key": "move_down", "label": "下"},
	{"action": &"move_left", "index": 0, "save_key": "move_left", "label": "左"},
	{"action": &"move_right", "index": 0, "save_key": "move_right", "label": "右"},
	{"action": &"fire", "index": 0, "save_key": "fire", "label": "撃つ"},
	{"action": &"place_mine", "index": 0, "save_key": "place_mine", "label": "地雷 1"},
	{"action": &"place_mine", "index": 1, "save_key": "place_mine_2", "label": "地雷 2"},
]
## 画面のない動かし方（--headless）のときの、DisplayServer の名前。
const HEADLESS_DISPLAY: String = "headless"
## 割り当てられないキー。Esc は一時停止と「もどる」に使う。
const RESERVED_KEYS: Array[Key] = [KEY_ESCAPE]
## 割り当てられるマウスのボタンと、設定画面に出す名前。ホイールの回転は、押しっぱなしにできないので入れない。
const MOUSE_NAMES: Dictionary[int, String] = {
	MOUSE_BUTTON_LEFT: "左クリック",
	MOUSE_BUTTON_RIGHT: "右クリック",
	MOUSE_BUTTON_MIDDLE: "ホイールクリック",
	MOUSE_BUTTON_XBUTTON1: "マウスの横ボタン 1",
	MOUSE_BUTTON_XBUTTON2: "マウスの横ボタン 2",
}

## いまの割り当て。SLOTS と同じ順番。
var codes: Array[String] = []


func _init() -> void:
	reset()


## はじめの配置（project.godot の [input] に書いてある配置）に戻す。
func reset() -> void:
	codes = get_defaults()


## はじめの配置。project.godot の設定から読むので、ゲームの中で配置を変えたあとでも変わらない。
static func get_defaults() -> Array[String]:
	var defaults: Array[String] = []
	for slot: Dictionary in SLOTS:
		var setting: Dictionary = ProjectSettings.get_setting("input/%s" % slot["action"], {}) as Dictionary
		var events: Array = setting.get("events", []) as Array
		var index: int = slot["index"] as int
		defaults.append(event_to_code(events[index] as InputEvent) if index < events.size() else "")
	return defaults


## 設定のファイルから読む。書いていない・読めない値は、はじめの配置にする。
## 手で書きかえられて同じキーが2つの操作に入っていたら、どちらが動くか分からないので、全部はじめの配置に戻す。
func read(file: ConfigFile) -> void:
	reset()
	for index: int in SLOTS.size():
		var value: Variant = file.get_value(SECTION, SLOTS[index]["save_key"] as String, codes[index])
		if typeof(value) == TYPE_STRING and is_valid_code(value as String):
			codes[index] = value as String
	for index: int in codes.size():
		if codes.count(codes[index]) > 1:
			reset()
			return


func write(file: ConfigFile) -> void:
	for index: int in SLOTS.size():
		file.set_value(SECTION, SLOTS[index]["save_key"] as String, codes[index])


## いまの割り当てを、ゲームの操作（InputMap）に反映する。
func apply() -> void:
	var cleared: Array[StringName] = []
	for index: int in SLOTS.size():
		var action: StringName = SLOTS[index]["action"] as StringName
		if not InputMap.has_action(action):
			continue
		if not cleared.has(action):
			InputMap.action_erase_events(action)
			cleared.append(action)
		var event: InputEvent = code_to_event(codes[index])
		if event != null:
			InputMap.action_add_event(action, event)


## slot 番目の操作に code を割り当てる。ほかの操作がもう使っているキーなら、2つを入れかえる
## （同じキーで2つの操作が動かないように）。例: 「上」に S を入れると、S だった「下」が W になる。
func assign(slot: int, code: String) -> void:
	if not is_valid_code(code) or slot < 0 or slot >= codes.size():
		return
	var other: int = codes.find(code)
	if other >= 0 and other != slot:
		codes[other] = codes[slot]
	codes[slot] = code


## 押されたキー・マウスのボタンを、割り当ての文字にする。割り当てられないものは ""。
static func event_to_code(event: InputEvent) -> String:
	var key_event: InputEventKey = event as InputEventKey
	if key_event != null:
		var key: Key = key_event.physical_keycode
		return "" if key == KEY_NONE or RESERVED_KEYS.has(key) else "%s%d" % [KEY_PREFIX, key]
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	if mouse_event != null and MOUSE_NAMES.has(mouse_event.button_index):
		return "%s%d" % [MOUSE_PREFIX, mouse_event.button_index]
	return ""


## 割り当ての文字から、操作に登録するイベントを作る。読めない文字は null。
static func code_to_event(code: String) -> InputEvent:
	if not is_valid_code(code):
		return null
	if code.begins_with(KEY_PREFIX):
		var key_event: InputEventKey = InputEventKey.new()
		key_event.physical_keycode = code.trim_prefix(KEY_PREFIX).to_int() as Key
		return key_event
	var mouse_event: InputEventMouseButton = InputEventMouseButton.new()
	mouse_event.button_index = code.trim_prefix(MOUSE_PREFIX).to_int() as MouseButton
	return mouse_event


static func is_valid_code(code: String) -> bool:
	if code.begins_with(KEY_PREFIX):
		var number: String = code.trim_prefix(KEY_PREFIX)
		return number.is_valid_int() and number.to_int() > 0 and not RESERVED_KEYS.has(number.to_int() as Key)
	if code.begins_with(MOUSE_PREFIX):
		var number: String = code.trim_prefix(MOUSE_PREFIX)
		return number.is_valid_int() and MOUSE_NAMES.has(number.to_int())
	return false


## 設定画面に出す名前。例: "key:87" → "W"、"mouse:1" → "左クリック"。
static func code_to_text(code: String) -> String:
	if not is_valid_code(code):
		return "なし"
	if code.begins_with(MOUSE_PREFIX):
		return MOUSE_NAMES[code.trim_prefix(MOUSE_PREFIX).to_int()]
	var physical: Key = code.trim_prefix(KEY_PREFIX).to_int() as Key
	# キーの場所の番号を、いまのキーボードでそこに書いてある文字に直す（直せないときは場所の名前のまま）。
	# 画面のない動かし方（自動の確認）ではキーボードを調べられず、エラーが出るので、たずねない。
	var keycode: Key = KEY_NONE
	if DisplayServer.get_name() != HEADLESS_DISPLAY:
		keycode = DisplayServer.keyboard_get_keycode_from_physical(physical)
	return OS.get_keycode_string(keycode if keycode != KEY_NONE else physical)
