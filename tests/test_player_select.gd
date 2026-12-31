extends Node
## 人数とモードをえらぶ画面（仕様書 4-3 の 1・8-1）の確認用。タイトル画面を出し、次のことを自動で調べて OK / NG を出す:
## ・ボタン: 最初は出ていない。「はじめから」で開くと「1人」〜「4人」「Wi-Fi で2人」「もどる」が上から並び、「1人」が選ばれている
## ・1人: 「1人」を選ぶと、モードの段を通らずに難易度の画面が出る。難易度を選ぶと、GameStart の人数が 1 になる
## ・2人: 「2人」を選ぶとモードの段になり、「協力プレイ」が選ばれ、「対戦プレイ」は灰色で押せない。
##   パッドが足りなければ注意が出る。協力プレイ → 難易度を選ぶと、GameStart の人数が 2 になり、合図が出る
## ・もどる: 難易度の「もどる」でモードの段へ、モードの「もどる」で人数の段（「2人」が選ばれている）へ、
##   人数の段の Esc で閉じて「はじめから」へ選択が戻る
## ・持ちかえ: タッチで「2人」を選び、モードの段でキーに持ちかえても、「もどる」から「協力プレイ」へ選択がもどれる
## ・前の人数: もう一度「はじめから」を押すと、前に選んだ「2人」が選ばれている
## ・つづきから: 「つづきから」は、前に選んだ人数にかかわらず 1人で始める
## ・ゲーム: ゲームの画面が、選んだ人数（2人）の自機を置く
## 確認用なので、選んでもゲームの画面には移らない。調べ終わったら、自分でクリックや Enter も試せる。

enum Check { WAITING, OK, NG }

const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const EXPECTED_TEXTS: Array[String] = ["1人", "2人", "3人", "4人", "Wi-Fi で2人", "もどる"]
const COUNT_BUTTON: String = "PlayerSelect/%%CountList/Players%dButton"
const NORMAL_LABEL: String = "ふつう"
## パッドが足りないときの注意に入っている言葉。
const PAD_SHORT_WORD: String = "足りません"
## 本物の設定・セーブを使わないよう、確認用のファイルを読ませる（読むだけで、書くことはない）。
const TEST_SETTINGS_PATH: String = "user://test_player_select_settings.cfg"
const TEST_SAVE_PATH: String = "user://test_player_select_save.cfg"
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _title: Title = null
var _players: PlayerSelect = null
var _difficulty: DifficultySelect = null
var _label: RichTextLabel = null
var _checks: Dictionary[String, Check] = {
	"ボタン": Check.WAITING, "1人": Check.WAITING, "2人": Check.WAITING, "もどる": Check.WAITING,
	"持ちかえ": Check.WAITING, "前の人数": Check.WAITING, "つづきから": Check.WAITING, "ゲーム": Check.WAITING,
}
## 合図（start_selected）が出た回数と、そのときの人数。
var _signals: Array[int] = []


func _ready() -> void:
	_title = TITLE_SCENE.instantiate() as Title
	# 確認用シーンに残って結果を見られるよう、ゲームへは移らない設定にする。
	_title.game_scene_path = ""
	_title.settings_path = TEST_SETTINGS_PATH
	_title.save_path = TEST_SAVE_PATH
	# 本物のステージ集の進み具合で、「ロード」が出たり消えたりしないように。
	_title.stage_sets_folder = "user://test_no_stage_sets"
	_title.stage_set_record_path = "user://test_no_stage_set_records.cfg"
	add_child(_title)
	_players = _title.get_node("PlayerSelect") as PlayerSelect
	_difficulty = _title.get_node("DifficultySelect") as DifficultySelect
	_title.start_selected.connect(func() -> void: _signals.append(GameStart.player_count))
	_make_hud()
	GameStart.player_count = GameStart.MIN_PLAYERS
	await get_tree().process_frame
	var start_button: Button = _title.get_node("%StartButton") as Button
	_record("ボタン", _check_buttons(start_button))
	_record("1人", _check_one(start_button))
	_record("2人", _check_two(start_button))
	_record("もどる", _check_back(start_button))
	_record("持ちかえ", await _check_switch(start_button))
	_record("前の人数", _check_remember(start_button))
	_record("つづきから", _check_continue())
	_record("ゲーム", await _check_game())
	# 自分で試すときは、タイトルから動かしたときと同じ状態から始める。
	GameStart.mode = GameStart.Mode.TRIAL
	GameStart.stage_number = GameStart.FIRST_STAGE
	GameStart.player_count = GameStart.MIN_PLAYERS
	_signals.clear()
	start_button.grab_focus()
	print("人数をえらぶ画面の確認: " + _summary(CHECK_PLAIN))


func _process(_delta: float) -> void:
	var last: String = "%d人" % _signals.back() if not _signals.is_empty() else "まだ選んでいない"
	_label.text = "人数をえらぶ画面の確認   クリック / Enter で試せる（最後に始めた人数: %s）\n%s" % [
			last, _summary(CHECK_BBCODE)]


func _check_buttons(start_button: Button) -> bool:
	var hidden_first: bool = not _players.visible
	start_button.pressed.emit()
	var texts: Array[String] = []
	for node: Node in _players.find_children("*", "Button", true, false):
		var button: Button = node as Button
		if button.is_visible_in_tree():
			texts.append(button.text)
	var ok: bool = (hidden_first and _players.visible and not _difficulty.visible
			and texts == EXPECTED_TEXTS and _focused_text() == EXPECTED_TEXTS[0])
	_players.hide()
	return ok


func _check_one(start_button: Button) -> bool:
	_signals.clear()
	start_button.pressed.emit()
	_count_button(1).pressed.emit()
	var ok: bool = not _players.visible and _difficulty.visible and _signals.is_empty()
	_press_difficulty(NORMAL_LABEL)
	return ok and _signals == [1] and GameStart.player_count == 1


func _check_two(start_button: Button) -> bool:
	_signals.clear()
	start_button.pressed.emit()
	_count_button(2).pressed.emit()
	var versus: Button = _players.get_node("%VersusButton") as Button
	var pad_text: String = (_players.get_node("%PadLabel") as Label).text
	# 1P はキーボード＋マウスなので、2人ならパッドが1台いる。
	var short: bool = Input.get_connected_joypads().size() < 1
	var ok: bool = (_players.visible and not _difficulty.visible and (_players.get_node("%ModeList") as Control).visible
			and _focused_text() == "協力プレイ" and versus.disabled and versus.focus_mode == Control.FOCUS_NONE
			and pad_text.contains(PAD_SHORT_WORD) == short)
	(_players.get_node("%CoopButton") as Button).pressed.emit()
	ok = ok and not _players.visible and _difficulty.visible and _signals.is_empty()
	_press_difficulty(NORMAL_LABEL)
	return ok and _signals == [2] and GameStart.player_count == 2


func _check_back(start_button: Button) -> bool:
	start_button.pressed.emit()
	_count_button(2).pressed.emit()
	(_players.get_node("%CoopButton") as Button).pressed.emit()
	(_difficulty.get_node("%BackButton") as Button).pressed.emit()
	var ok: bool = not _difficulty.visible and _players.visible and _focused_text() == "協力プレイ"
	(_players.get_node("%BackButton") as Button).pressed.emit()
	ok = ok and _players.visible and _focused_text() == "2人"
	_push_key(KEY_ESCAPE)
	return ok and not _players.visible and start_button.has_focus()


func _check_switch(start_button: Button) -> bool:
	start_button.pressed.emit()
	TouchControls.active = true
	await get_tree().process_frame
	await get_tree().process_frame
	_count_button(2).pressed.emit()
	TouchControls.active = false
	await get_tree().process_frame
	await get_tree().process_frame
	var back: Button = _players.get_node("%BackButton") as Button
	var coop: Button = _players.get_node("%CoopButton") as Button
	var ok: bool = (back.get_node(back.focus_neighbor_top) == coop and back.get_node(back.focus_neighbor_bottom) == coop
			and back.get_node(back.focus_next) == coop)
	_players.hide()
	return ok


func _check_remember(start_button: Button) -> bool:
	start_button.pressed.emit()
	var ok: bool = _focused_text() == "2人"
	_push_key(KEY_ESCAPE)
	return ok and GameStart.player_count == 2


## セーブが無いので「ロード」は出ていないが、行が選ばれたときの決め方だけを、合図を出して確かめる。
func _check_continue() -> bool:
	(_title.get_node("LoadScreen") as LoadScreen).row_selected.emit(LoadRows.Row.new())
	return GameStart.mode == GameStart.Mode.CONTINUE and GameStart.player_count == 1


func _check_game() -> bool:
	GameStart.mode = GameStart.Mode.STAGE_SELECT
	GameStart.stage_number = GameStart.FIRST_STAGE
	GameStart.player_count = 2
	var game: Node = MAIN_SCENE.instantiate()
	add_child(game)
	await get_tree().process_frame
	var count: int = (game.get_node("World") as World).players.size()
	remove_child(game)
	game.queue_free()
	return count == 2


func _count_button(count: int) -> Button:
	return _title.get_node(COUNT_BUTTON % count) as Button


func _press_difficulty(text: String) -> void:
	for node: Node in _difficulty.find_children("*", "Button", true, false):
		if (node as Button).text == text:
			(node as Button).pressed.emit()
	# 本編の「はじめから」の1人用では、このあと「強化なし」「強化あり」も選ぶ（仕様書 4-8）。
	var power_select: PowerModeSelect = _title.get_node("PowerModeSelect") as PowerModeSelect
	if power_select.visible:
		(power_select.get_node("Content/PlainButton") as Button).pressed.emit()


func _focused_text() -> String:
	var focused: Button = get_viewport().gui_get_focus_owner() as Button
	return focused.text if focused != null else ""


func _push_key(keycode: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = true
	get_viewport().push_input(event)


func _summary(words: Array[String]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for key: String in _checks:
		parts.append("%s %s" % [key, words[_checks[key]]])
	return "   ".join(parts)


func _record(key: String, ok: bool) -> void:
	_checks[key] = Check.OK if ok else Check.NG


func _make_hud() -> void:
	# タイトル画面より手前に結果を出す。
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = 2
	add_child(hud)
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), PANEL_HEIGHT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, 2.0)
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)
