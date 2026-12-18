extends Node
## メニューの効果音（UiSound）の確認用。始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・タイトル: 開いただけ（コードから選んだとき）は鳴らない。↓ で動いた、Enter で決めた、人数の画面の Esc でもどる。
##   どの画面も使わなかった Esc は鳴らない
## ・あとから足したボタン: 音のためのコードを書かなくても鳴る。「選ぶだけ」のボタンは、軽い「動いた」の音。
##   押せないボタンは「できない」。マウスで押したときは、選択が移る音と重ならず、「決めた」だけが鳴る
## ・窓: 確かめの窓は、OK なら決めた、「やめる」と Esc ならもどる
## ・一時停止: 本編で Esc を押して止めるともどる、もう一度 Esc でつづけると決めた
## ・つづけて: キーを押したままにしても、つながって鳴らない
## ・途切れない: 止めている間も鳴り、押したボタンの画面を消しても、最後まで鳴る
## ・音のファイル: 種類ごとに、決めた wav（assets/sfx/ui_*.wav）を鳴らす。「消した」は「置いた」と同じ音を、低く小さく鳴らす
## 調べ終わると、そのままタイトルの矢印キー・Enter・Esc で音を聞ける（ゲームには移らない）。

enum Check { WAITING, OK, NG }

const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
## 本物のセーブ・記録・設定を読み書きしないための、無いファイル。
const TEST_PATH: String = "user://test_ui_sound.cfg"
const KIND_NAMES: Dictionary[UiSound.Kind, String] = {
	UiSound.Kind.MOVE: "動いた", UiSound.Kind.DECIDE: "決めた", UiSound.Kind.BACK: "もどる",
	UiSound.Kind.DENY: "できない", UiSound.Kind.ERASE: "消した", UiSound.Kind.PLACE: "置いた",
}
const CHECK_NAMES: Array[String] = ["タイトル", "あとから足したボタン", "窓", "一時停止", "つづけて", "途切れない", "音のファイル"]
## 種類ごとに鳴らすはずの wav（仕様書 11-5）。取りちがえたら NG にする。
const EXPECTED_FILES: Dictionary[UiSound.Kind, String] = {
	UiSound.Kind.MOVE: "res://assets/sfx/ui_move.wav", UiSound.Kind.DECIDE: "res://assets/sfx/ui_decide.wav",
	UiSound.Kind.BACK: "res://assets/sfx/ui_back.wav", UiSound.Kind.DENY: "res://assets/sfx/ui_deny.wav",
	UiSound.Kind.ERASE: "res://assets/sfx/ui_place.wav", UiSound.Kind.PLACE: "res://assets/sfx/ui_place.wav",
}
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const BUTTON_POSITION: Vector2 = Vector2(40.0, 40.0)
const BUTTON_SIZE: Vector2 = Vector2(120.0, 40.0)
const LABEL_POSITION: Vector2 = Vector2(8.0, 548.0)
## 「できない」を続けて確かめるときに空ける時間（秒）と、本編の開始表示（2 秒）を待つ時間（秒）。
const DENY_WAIT_SECONDS: float = 0.45
const INTRO_WAIT_SECONDS: float = 2.2
## キーを押したままにするコマ数と、その間に鳴ってよい数（0.06 秒に1回まで）。
const REPEAT_FRAMES: int = 18
const MAX_REPEAT_SOUNDS: int = 6

## 鳴った音を順に並べたもの（例: "動いた・決めた"）。
var _heard: PackedStringArray = []
var _ok: bool = true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var title: Title = _open_title()
	await _wait_frames()
	var sound: UiSound = get_tree().root.get_node("UiSound") as UiSound
	sound.sound_played.connect(func(kind: UiSound.Kind) -> void: _heard.append(KIND_NAMES[kind]))
	var results: PackedStringArray = []
	var checks: Array[Callable] = [
		_check_title, _check_buttons, _check_dialog, _check_pause, _check_repeat.bind(title),
		_check_keep_playing.bind(sound), _check_files.bind(sound),
	]
	for index: int in checks.size():
		_ok = true
		await checks[index].call()
		results.append("%s %s" % [CHECK_NAMES[index], CHECK_PLAIN[Check.OK if _ok else Check.NG]])
	title.queue_free()
	_open_title()
	var label: Label = Label.new()
	label.position = LABEL_POSITION
	label.text = "メニューの効果音の確認: " + " / ".join(results)
	add_child(label)
	print(label.text)


func _exit_tree() -> void:
	get_tree().paused = false


func _open_title() -> Title:
	var title: Title = TITLE_SCENE.instantiate() as Title
	title.save_path = TEST_PATH
	title.record_path = TEST_PATH
	title.settings_path = TEST_PATH
	title.game_scene_path = ""
	title.tutorial_scene_path = ""
	title.stage_maker_scene_path = ""
	add_child(title)
	return title


func _check_files(sound: UiSound) -> void:
	for kind: UiSound.Kind in EXPECTED_FILES:
		var player: AudioStreamPlayer = sound._players.get(kind) as AudioStreamPlayer
		var path: String = player.stream.resource_path if player != null and player.stream != null else "なし"
		if path != EXPECTED_FILES[kind]:
			push_error("%s の音のファイルがちがう（%s）" % [KIND_NAMES[kind], path])
			_ok = false
	if UiSound.ERASE_PITCH >= 1.0 or UiSound.ERASE_VOLUME_DB >= UiSound.VOLUME_DB:
		push_error("「消した」が低く小さくなっていない（高さ %.2f・%.1f dB）" % [UiSound.ERASE_PITCH, UiSound.ERASE_VOLUME_DB])
		_ok = false


func _check_title() -> void:
	# 開いた直後は「はじめから」が選ばれているが、まだ何も鳴っていない。
	await _expect("タイトルを開いただけ", "")
	await _press(KEY_ESCAPE)
	await _expect("どの画面も使わない Esc", "")
	await _press(KEY_DOWN)
	await _expect("↓", "動いた")
	await _press(KEY_UP)
	await _press(KEY_ENTER)
	await _expect("↑ のあと Enter（人数の画面が開く）", "動いた・決めた")
	await _press(KEY_ESCAPE)
	await _expect("人数の画面で Esc", "もどる")


func _check_buttons() -> void:
	var normal: Button = _add_button("NewButton")
	var back: Button = _add_button("BackButton")
	var pick: Button = _add_button("PickButton")
	pick.toggle_mode = true
	normal.pressed.emit()
	await _expect("足したボタン", "決めた")
	back.pressed.emit()
	await _expect("足した「もどる」", "もどる")
	pick.pressed.emit()
	await _expect("足した「選ぶだけ」のボタン", "動いた")
	pick.hide()
	back.hide()
	await _click(BUTTON_POSITION + BUTTON_SIZE * 0.5)
	await _expect("足したボタンをクリック", "決めた")
	normal.disabled = true
	await _click(BUTTON_POSITION + BUTTON_SIZE * 0.5)
	await _expect("押せないボタンをクリック", "できない")
	for button: Button in [normal, back, pick]:
		button.queue_free()


func _check_dialog() -> void:
	var dialog: ConfirmationDialog = ConfirmationDialog.new()
	add_child(dialog)
	dialog.popup_centered()
	await _wait_frames()
	dialog.get_ok_button().pressed.emit()
	await _expect("窓の OK", "決めた")
	dialog.popup_centered()
	await _wait_frames()
	dialog.get_cancel_button().pressed.emit()
	await _expect("窓の「やめる」", "もどる")
	dialog.popup_centered()
	await _wait_frames()
	await _press(KEY_ESCAPE)
	await _expect("窓で Esc", "もどる")
	dialog.queue_free()


func _check_pause() -> void:
	GameStart.mode = GameStart.Mode.STAGE_SELECT
	GameStart.course = RunRecord.Course.MAIN
	GameStart.stage_number = GameStart.FIRST_STAGE
	var main: Node = MAIN_SCENE.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(main)
	await get_tree().create_timer(INTRO_WAIT_SECONDS).timeout
	await _press(KEY_ESCAPE)
	await _expect("Esc で止める", "もどる")
	await _press(KEY_ESCAPE)
	await _expect("Esc でつづける", "決めた")
	main.queue_free()
	await _wait_frames()


func _check_repeat(title: Title) -> void:
	# 本編を片づけたあとは、どのボタンも選ばれていないので、選び直してから押す。
	(title.get_node("%StartButton") as Button).grab_focus()
	for frame: int in REPEAT_FRAMES:
		get_viewport().push_input(_key_event(KEY_DOWN, true, frame > 0))
		await get_tree().process_frame
	get_viewport().push_input(_key_event(KEY_DOWN, false))
	await _wait_frames()
	if _heard.is_empty() or _heard.size() > MAX_REPEAT_SOUNDS:
		push_error("押したままの ↓ で %d 回鳴った" % _heard.size())
		_ok = false
	_heard.clear()


func _check_keep_playing(sound: UiSound) -> void:
	get_tree().paused = true
	var button: Button = _add_button("PauseButton")
	button.pressed.emit()
	await _expect("止めている間", "決めた")
	button.free()
	await _wait_frames()
	if not sound.is_playing(UiSound.Kind.DECIDE):
		push_error("押したボタンを消すと、決めた音が途切れた")
		_ok = false
	get_tree().paused = false


## これまでに鳴った音が expected と同じかを見て、次の確認のために空にする。
func _expect(what: String, expected: String) -> void:
	await _wait_frames()
	var heard: String = "・".join(_heard)
	_heard.clear()
	if heard != expected:
		push_error("%s の音がちがう（鳴った音: %s）" % [what, heard])
		_ok = false
	if expected == KIND_NAMES[UiSound.Kind.DENY]:
		await get_tree().create_timer(DENY_WAIT_SECONDS).timeout


func _add_button(button_name: String) -> Button:
	var button: Button = Button.new()
	button.name = button_name
	button.position = BUTTON_POSITION
	button.size = BUTTON_SIZE
	add_child(button)
	return button


func _key_event(key: Key, pressed: bool, echo: bool = false) -> InputEventKey:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = key
	event.physical_keycode = key
	event.pressed = pressed
	event.echo = echo
	return event


func _press(key: Key) -> void:
	for pressed: bool in [true, false]:
		get_viewport().push_input(_key_event(key, pressed))
		await _wait_frames()


func _click(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.global_position = at
		event.pressed = pressed
		get_viewport().push_input(event, true)
		await _wait_frames()


## 入力が届いて、UiSound が次のコマで鳴らすまで待つ。
func _wait_frames() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
