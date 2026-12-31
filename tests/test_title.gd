extends Node
## タイトル画面の確認用。タイトル画面を出し、次のことを自動で調べて OK / NG を出す:
## ・ボタンが「はじめから」「スペシャル」「ステージメイク」「あそびかた」「設定」の順に5つある（上の段から、左から）
## ・5つとも押せて、「ロード」（つづきから遊べるものがないとき）は出ていない
## ・最初から「はじめから」が選ばれている（Enter ですぐ始められる）
## ・「はじめから」を押すと人数をえらぶ画面が出て、1人を選ぶと難易度をえらぶ画面が出て、難易度を選ぶと
##   start_selected が出る（人数の画面のくわしい確認は test_player_select、難易度は test_difficulty_select）
## 確認用なので、難易度を選んでもゲームには移らない。自分でクリックや Enter も試せる。

enum Check { WAITING, OK, NG }

const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
## 上から順に並んでいるはずのボタンのノード名と、文字の書き出し。
const EXPECTED_BUTTONS: Array[String] = [
	"StartButton", "SpecialButton", "StageMakeButton", "HowToPlayButton", "SettingsButton",
]
const EXPECTED_TEXTS: Array[String] = ["はじめから", "スペシャル", "ステージメイク", "あそびかた", "設定"]
## 上から順に、押せない（灰色）はずか。
const EXPECTED_DISABLED: Array[bool] = [false, false, false, false, false]
## 「はじめから」のあとに選んでみる難易度のボタンの文字（仕様書 4-5）。
const NORMAL_LABEL: String = "ふつう"
## 本物の設定を書きかえないよう、確認用のファイルを使う（読むだけで、書くことはない）。
const TEST_SETTINGS_PATH: String = "user://test_title_settings.cfg"
## セーブも、本物の記録の有る無しで結果が変わらないよう、作らないファイルを読ませる（「ロード」は出ない）。
## セーブがあるときの「ロード」は test_save と test_load_screen で調べる。
const TEST_SAVE_PATH: String = "user://test_title_save.cfg"
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]

var _title: Title = null
var _label: RichTextLabel = null
var _order_check: Check = Check.WAITING
var _enabled_check: Check = Check.WAITING
var _focus_check: Check = Check.WAITING
var _signal_check: Check = Check.WAITING
## 自分でクリック / Enter して、難易度まで選んだ回数（自動の確認で選んだ1回は数えない）。
var _manual_presses: int = 0
var _auto_pressing: bool = false


func _ready() -> void:
	_title = TITLE_SCENE.instantiate() as Title
	# 確認用シーンに残って結果を見られるよう、ゲームへは移らない設定にする。
	_title.game_scene_path = ""
	_title.stage_maker_scene_path = ""
	_title.tutorial_scene_path = ""
	_title.settings_path = TEST_SETTINGS_PATH
	_title.save_path = TEST_SAVE_PATH
	# 本物のステージ集の進み具合で、「ロード」が出たり消えたりしないように。
	_title.stage_sets_folder = "user://test_no_stage_sets"
	_title.stage_set_record_path = "user://test_no_stage_set_records.cfg"
	add_child(_title)
	_title.start_selected.connect(_on_start_selected)
	_make_hud()
	_check_buttons()
	# grab_focus() が効くのを待ってから、選ばれているボタンを調べる。
	await get_tree().process_frame
	_check_focus()
	_check_signal()
	# 画面を出さずに動かしたときも、結果が分かるように。
	print("タイトル画面の確認: ボタンの並び %s / 押せる・押せない %s / 最初の選択 %s / はじめからの合図 %s" % [
			Check.keys()[_order_check], Check.keys()[_enabled_check], Check.keys()[_focus_check],
			Check.keys()[_signal_check]])


func _process(_delta: float) -> void:
	_label.text = ("タイトル画面の確認   クリック / Enter で「はじめから」→ 難易度（%d 回選ばれた）\n"
			+ "ボタンの並び %s   押せる・押せない %s   最初の選択 %s   はじめからの合図 %s") % [
			_manual_presses, CHECK_BBCODE[_order_check], CHECK_BBCODE[_enabled_check],
			CHECK_BBCODE[_focus_check], CHECK_BBCODE[_signal_check]]


func _make_hud() -> void:
	# タイトル画面より手前に結果を出す。
	var hud: CanvasLayer = CanvasLayer.new()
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


func _check_buttons() -> void:
	var menu: Node = _title.get_node("Menu")
	var buttons: Array[Button] = []
	# 横にならべた段の中のボタンも、上の段から・左から順に見る。
	for child: Node in menu.find_children("*", "Button", true, false):
		var button: Button = child as Button
		# 隠れているボタン（本編をクリアするまで出ない「エクストラ」）は数えない。
		if button != null and button.visible:
			buttons.append(button)
	_order_check = Check.OK if buttons.size() == EXPECTED_BUTTONS.size() else Check.NG
	_enabled_check = _order_check
	for i: int in mini(buttons.size(), EXPECTED_BUTTONS.size()):
		var button: Button = buttons[i]
		if button.name != EXPECTED_BUTTONS[i] or not button.text.begins_with(EXPECTED_TEXTS[i]):
			_order_check = Check.NG
		var should_be_disabled: bool = EXPECTED_DISABLED[i]
		if button.disabled != should_be_disabled:
			_enabled_check = Check.NG
		# 押せないボタンに Enter や矢印キーの選択が止まらないこと。
		if should_be_disabled and button.focus_mode != Control.FOCUS_NONE:
			_enabled_check = Check.NG
	if (_title.get_node("%ContinueButton") as Button).visible:
		_enabled_check = Check.NG


func _check_focus() -> void:
	var start_button: Button = _title.get_node("Menu/StartButton") as Button
	_focus_check = Check.OK if start_button.has_focus() else Check.NG


func _check_signal() -> void:
	var start_button: Button = _title.get_node("Menu/StartButton") as Button
	var difficulty_select: Control = _title.get_node("DifficultySelect") as Control
	var player_select: Control = _title.get_node("PlayerSelect") as Control
	_auto_pressing = true
	start_button.pressed.emit()
	# 「はじめから」のあとは、まず人数の画面が出る（難易度の画面はまだ出ない）。
	var opened_first: bool = (player_select.visible and not difficulty_select.visible
			and _signal_check == Check.WAITING)
	(player_select.get_node("%CountList/Players1Button") as Button).pressed.emit()
	# 難易度を選ぶ前に合図が出ていたら NG（「はじめから」は、人数と難易度を選んでから始める）。
	opened_first = opened_first and difficulty_select.visible and _signal_check == Check.WAITING
	for node: Node in difficulty_select.find_children("*", "Button", true, false):
		if (node as Button).text == NORMAL_LABEL:
			(node as Button).pressed.emit()
	# 本編の「はじめから」の1人用では、このあと「強化なし」「強化あり」も選ぶ（仕様書 4-8）。
	var power_select: PowerModeSelect = _title.get_node("PowerModeSelect") as PowerModeSelect
	if power_select.visible:
		(power_select.get_node("Content/PlainButton") as Button).pressed.emit()
	_auto_pressing = false
	# _on_start_selected で OK になっていなければ、合図が出なかった。
	if not opened_first or _signal_check == Check.WAITING:
		_signal_check = Check.NG


func _on_start_selected() -> void:
	if _auto_pressing:
		_signal_check = Check.OK
	else:
		_manual_presses += 1
