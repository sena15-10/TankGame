class_name Title
extends Control
## タイトル画面（仕様書 4-3 の 1）。「はじめから」「つづきから」「あそびかた」「ステージメイク」「設定」を並べる。
## まだ作っていないものも、完成形の並びが今から分かるように、灰色の押せないボタンとして置いておく
## （作ったら、title.tscn でそのボタンの disabled と focus_mode を戻し、ここで pressed をつなぐ）。
## 「ロード」（ノード名は ContinueButton）は、つづきから遊べるもの（LoadRows）があるときだけ出す。押すと、どれの
## つづきから遊ぶかをえらぶ画面（LoadScreen）を開く。
## エディタから動かしたときだけ、左下に「面をえらぶ（テスト用）」を出す。好きな面から遊んで確かめるための
## もので、書き出したゲームには出さない（仕様書のタイトル画面の4つの並びは変えない）。
## ゲームを起動すると最初に開く画面なので、保存しておいた音量もここで反映する。
## 「はじめから」と「面をえらぶ（テスト用）」は、人数とモードをえらぶ画面（PlayerSelect）→ 難易度をえらぶ画面
## （DifficultySelect）の順に選んでから始める（仕様書 4-3 の 1）。難易度の画面の「もどる」は、人数の画面へ戻る。
## 「はじめから」の1人用だけは、そのあとに「強化なし」「強化あり」（PowerModeSelect。仕様書 4-8）も選ぶ。
## 「ロード」のつづきは、セーブに人数を書いていないので、1人で始める。
## 人数の画面の「Wi-Fi で2人」は、部屋の画面（TitleWifi）で2人そろってから、難易度をえらんで始める。セーブの面から
## 2人で遊ぶときは、部屋の画面の「つづきから」を使う（仕様書 8-1）。
## タイトルの下に、通しの記録（「はじめから」で、つづきからを使わずに進めた面）の称号を出す。
## 右下には、集めたメダル（Medals）を並べる。上の段は本編のメダル、下の段はエクストラの勲章。
## 持っていないメダルは灰色の「？」になる。
## 本編の最後の面をクリアすると「つづきから」の下に「エクストラ」が出る（EX-1 から通しで遊ぶ。CourseStages）。
## エクストラの記録があれば、称号の下の行に出す。
## 「スペシャル」は、乗る色と相手をえらぶ画面（RideSelect）→ 難易度をえらぶ画面の順に選んで、1人で始める。
## 「ステージメイク」は、作ったステージの一覧（MyStages）を開く。そこから、作る・編集する・作ったステージで遊ぶ。
## どう始めるか（何面から・どのボタンで・何人で・どの難易度で）は、ゲームの画面へ移る前に GameStart に入れて渡す。

## 「はじめから」のあと、難易度が選ばれた（GameStart に始め方を入れたあと）。
signal start_selected
## 「ロード」で本編のつづきが選ばれた（Wi-Fi の部屋の「つづきから」でも出す）。
signal continue_selected
## 「あそびかた」が押された（遊び方の練習 scenes/ui/tutorial.tscn へ移る）。
signal how_to_play_selected
## 「ステージメイク」が押された。
signal stage_make_selected
## 「面をえらぶ（テスト用）」で、面と難易度が選ばれた（GameStart に始め方を入れたあと）。
signal stage_selected(stage_number: int)

## Wi-Fi の部屋の「つづきから」の文字。%d に始める面、%s に難易度の名前（つづきから遊ぶ難易度）が入る。
const CONTINUE_TEXT_FORMAT: String = "つづきから（STAGE %d・%s）"
## 通しの記録の称号の文字。%s に称号、難易度の名前、どこまで行ったか（例: 23面まで）が入る。
const RECORD_TEXT_FORMAT: String = "称号：%s（%s・%s）"
## エクストラの通しの記録の文字。%s に称号、難易度の名前、どこまで行ったか（例: EX-7まで）が入る。
const EXTRA_RECORD_TEXT_FORMAT: String = "エクストラ：%s（%s・%s）"
## 通しの記録がまだ無いときの文字。
const NO_RECORD_TEXT: String = "称号：まだなし"
## タイトル画面で静かに流し続ける BGM。
const TITLE_BGM: AudioStream = preload("res://assets/bgm/title_bgm.wav")
## 面を選ぶボタンの大きさ（px）と文字の大きさ。30面なら 10 個ずつ 3 段に並ぶ。
const STAGE_BUTTON_SIZE: Vector2 = Vector2(52.0, 40.0)
const STAGE_BUTTON_FONT_SIZE: int = 18

## ボタンを押して移るゲームのシーン。今は人数・モードを選ばず、1人で遊ぶ。
## 空にすると、シーンを切り替えずに合図（start_selected など）だけを出す（確認用シーンがタイトルに残るため）。
@export_file("*.tscn") var game_scene_path: String = "res://scenes/main.tscn"
## 「あそびかた」を押して移る練習のシーン。空にすると、シーンを切り替えずに合図だけを出す。
@export_file("*.tscn") var tutorial_scene_path: String = "res://scenes/ui/tutorial.tscn"
## 作ったステージの一覧の「＋ 新しく作る」と「編集」で移る編集画面のシーン。空にすると、シーンを切り替えない。
@export_file("*.tscn") var stage_maker_scene_path: String = "res://scenes/ui/stage_maker.tscn"
## 作ったステージの一覧の「遊ぶ」で移る、作ったステージで遊ぶ画面のシーン。空にすると、シーンを切り替えない。
@export_file("*.tscn") var my_stage_scene_path: String = "res://scenes/my_stage_game.tscn"
## ステージ集で遊ぶ画面（ステージ集の一覧の「遊ぶ」で進む）。
@export_file("*.tscn") var stage_set_scene_path: String = "res://scenes/stage_set_game.tscn"
## 「強化あり」で遊ぶ画面のシーン。
@export_file("*.tscn") var power_up_scene_path: String = "res://scenes/power_up_game.tscn"
## 音量の設定のファイル。確認用シーンでは、本物の設定を書きかえないよう別のファイルにする。
var settings_path: String = GameSettings.DEFAULT_PATH
## セーブのファイル。確認用シーンでは、本物の記録を使わないよう別のファイルにする。
var save_path: String = SaveData.DEFAULT_PATH
## 通しの記録のファイル。確認用シーンでは、本物の記録を使わないよう別のファイルにする。
var record_path: String = RunRecord.DEFAULT_PATH
## 作ったステージのフォルダ。確認用シーンでは、本物のステージを使わないよう別のフォルダにする。
var my_stages_folder: String = CustomStageStore.DEFAULT_FOLDER
## ステージ集のフォルダと、その記録のファイル。確認用シーンでは、本物を使わないよう別の場所にする。
var stage_sets_folder: String = StageSetStore.DEFAULT_FOLDER
var stage_set_record_path: String = StageSetRecord.DEFAULT_PATH
## 敵戦車ずかんの記録のファイル。確認用シーンでは、本物の記録を使わないよう別のファイルにする。
var enemy_book_path: String = EnemyBookSave.DEFAULT_PATH

## 難易度をえらぶ画面で難易度を選んだあとの始め方と、始める面（開いたボタンで決まる）と、人数の画面で選んだ人数。
var _pending_mode: GameStart.Mode = GameStart.Mode.NEW_GAME
var _pending_stage: int = GameStart.FIRST_STAGE
var _pending_course: RunRecord.Course = RunRecord.Course.MAIN
var _pending_players: int = GameStart.MIN_PLAYERS
## 難易度の画面で選んだ難易度（「強化なし」「強化あり」を選ぶ間、覚えておく）。
var _pending_level: Difficulty.Level = Difficulty.DEFAULT_LEVEL
var _bgm_player: AudioStreamPlayer = null
## 「Wi-Fi で2人」の、部屋からゲームへ移るまで。
var _wifi: TitleWifi = null
## 作ったステージの一覧。
var _my_stages: MyStages = null
## 「ロード」の画面。
var _load_screen: LoadScreen = null
## 「強化なし」か「強化あり」をえらぶ画面。
var _power_mode_select: PowerModeSelect = null
## 敵戦車ずかんのボタン（右上）と図鑑画面。
var _enemy_book_button: EnemyBookButton = null
var _enemy_book: EnemyBook = null

@onready var _menu: Control = $Menu
@onready var _start_button: Button = %StartButton
@onready var _continue_button: Button = %ContinueButton
@onready var _extra_button: Button = %ExtraButton
@onready var _special_button: Button = %SpecialButton
@onready var _record_label: Label = %RecordLabel
@onready var _medal_row: MedalRow = %MedalRow
@onready var _extra_medal_row: MedalRow = %ExtraMedalRow
@onready var _how_to_play_button: Button = %HowToPlayButton
@onready var _stage_make_button: Button = %StageMakeButton
@onready var _settings_button: Button = %SettingsButton
@onready var _settings_screen: SettingsScreen = $SettingsScreen
@onready var _stage_select_button: Button = %StageSelectButton
@onready var _stage_select_panel: Control = %StageSelectPanel
@onready var _stage_grid: GridContainer = %StageGrid
@onready var _back_button: Button = %BackButton
@onready var _difficulty_select: DifficultySelect = $DifficultySelect
@onready var _player_select: PlayerSelect = $PlayerSelect
@onready var _ride_select: RideSelect = $RideSelect
## 人数の画面を開いたボタン。人数の画面を閉じたときや、選び終わったときに、ここへ選択を戻す。
@onready var _return_focus: Button = _start_button


func _ready() -> void:
	# 日本語の文字が見つからないスマホでも、文字が出るように（ほかの画面を作る前に）。
	PhoneFont.install()
	# メニューの音は、ここで1回頼めば、あとで開くどの画面でも鳴る。
	UiSound.install(get_tree())
	# 横長の全画面などで、左右の黒い帯のかわりに飾りの枠を出す。
	WideFrame.install(get_tree())
	# スマホなどで、タッチで遊べるようにする（さわったときだけ出る）。
	TouchControls.install(get_tree())
	TouchTexts.install(get_tree())
	_start_button.pressed.connect(_on_start_button_pressed)
	_continue_button.pressed.connect(_on_continue_button_pressed)
	_extra_button.pressed.connect(_on_extra_button_pressed)
	_special_button.pressed.connect(_on_special_button_pressed)
	_how_to_play_button.pressed.connect(_on_how_to_play_button_pressed)
	_stage_make_button.pressed.connect(_on_stage_make_button_pressed)
	_settings_button.pressed.connect(_on_settings_button_pressed)
	_update_extra_button()
	_update_record_label()
	_update_medal_row()
	# 設定画面を閉じたら、選択を「設定」に戻す（Enter で続けて開け閉めできるように）。
	_settings_screen.closed.connect(_settings_button.grab_focus)
	_load_settings().apply()
	_start_bgm()
	_stage_select_button.visible = OS.has_feature("editor")
	_stage_select_button.pressed.connect(_open_stage_select)
	_back_button.pressed.connect(_close_stage_select)
	_stage_select_panel.hide()
	_player_select.players_selected.connect(_on_players_selected)
	_player_select.cancelled.connect(_on_player_select_cancelled)
	_player_select.wifi_selected.connect(_on_wifi_selected)
	_wifi = TitleWifi.new(self)
	_wifi.start_requested.connect(_on_wifi_start_requested)
	_wifi.interrupted.connect(_difficulty_select.hide)
	_wifi.cancelled.connect(func() -> void: _player_select.open(GameStart.player_count))
	_wifi.leave_requested.connect(_leave_to)
	add_child(_wifi)
	_ride_select.save_path = save_path
	_ride_select.record_path = record_path
	_ride_select.ride_selected.connect(_on_ride_selected)
	_ride_select.cancelled.connect(_on_player_select_cancelled)
	_difficulty_select.difficulty_selected.connect(_on_difficulty_selected)
	_difficulty_select.cancelled.connect(_on_difficulty_select_cancelled)
	_my_stages = MyStages.new()
	_my_stages.folder = my_stages_folder
	_my_stages.set_folder = stage_sets_folder
	_my_stages.set_record_path = stage_set_record_path
	_my_stages.play_selected.connect(_on_my_stage_play_selected)
	_my_stages.edit_selected.connect(_on_my_stage_edit_selected)
	_my_stages.set_play_selected.connect(_on_stage_set_play_selected)
	_my_stages.set_make_selected.connect(_on_set_make_selected)
	_my_stages.cancelled.connect(_stage_make_button.grab_focus)
	add_child(_my_stages)
	_load_screen = LoadScreen.new()
	_load_screen.row_selected.connect(_on_load_row_selected)
	_load_screen.cancelled.connect(func() -> void: _continue_button.grab_focus())
	add_child(_load_screen)
	_power_mode_select = PowerModeSelect.new()
	_power_mode_select.mode_selected.connect(_on_power_mode_selected)
	_power_mode_select.cancelled.connect(func() -> void: _difficulty_select.open(_pending_level))
	add_child(_power_mode_select)
	_setup_enemy_book()
	_update_continue_button()
	_link_menu_focus()
	# マウスを使わなくても Enter / Space ですぐ始められるよう、最初からボタンを選んでおく。
	# セーブがある人は「つづきから」（前の面へ Enter 1回で入れるように）、ない人は「はじめから」。
	(_start_button if _continue_button.disabled else _continue_button).grab_focus()
	# タッチで遊ぶときだけ、よく使うボタンを大きくし、ほかは ≡ メニューにまとめる（PC の並びは変えない）。
	add_child(TitleTouchLayout.new(self))
	# 作ったステージで遊び終わったときと、編集画面からもどってきたときは、一覧の続きから選べるようにする。
	if GameStart.opens_my_stages:
		GameStart.opens_my_stages = false
		_my_stages.open(GameStart.my_stage_path)
	if GameStart.opens_stage_sets:
		GameStart.opens_stage_sets = false
		_my_stages.open_sets(GameStart.stage_set_path)
	# ステージ集の画面から作った・直したステージの編集画面からもどったときは、そのステージ集の画面を出しなおす。
	var made_set: String = StageSetMake.take_return()
	if not made_set.is_empty():
		_my_stages.open_set_editor(made_set, StageSetMake.stage_file, StageSetMake.added)


func _on_start_button_pressed() -> void:
	# テスト用の面えらびのあとに、タイトルへ戻ってきた場合も、「はじめから」は 1面から始める。
	_open_player_select(GameStart.Mode.NEW_GAME, GameStart.FIRST_STAGE, _start_button)


## エクストラは、いつも EX-1 から「はじめから」と同じ始め方で遊ぶ（つづきからは無い）。
func _on_extra_button_pressed() -> void:
	_open_player_select(GameStart.Mode.NEW_GAME, GameStart.FIRST_STAGE, _extra_button,
			RunRecord.Course.EXTRA)


## スペシャルは、乗る色と相手を選んでから、難易度を選ぶ。人数は選ばず、1人で始める。
func _on_special_button_pressed() -> void:
	_pending_mode = GameStart.Mode.SPECIAL
	_pending_stage = GameStart.FIRST_STAGE
	_pending_course = RunRecord.Course.MAIN
	_pending_players = GameStart.MIN_PLAYERS
	_return_focus = _special_button
	# 前に選んだ色（まだ選んでいなければ、最初の色）を選んだ状態で開く。
	_ride_select.open(GameStart.ride_type)


func _on_ride_selected(type: String, random_enemies: bool) -> void:
	GameStart.ride_type = type
	GameStart.random_enemies = random_enemies
	var tune: RideTuneScreen = _ride_select.tune_screen()
	GameStart.ride_levels = tune.ride_levels.duplicate()
	GameStart.foe_mode = tune.foe_mode
	GameStart.foe_levels = tune.foe_levels.duplicate()
	_difficulty_select.open(GameStart.difficulty)


func _on_continue_button_pressed() -> void:
	_load_screen.open(_load_rows())


## いま、つづきから遊べるもの。ステージ集は PC だけ（タッチでは、ステージ集の画面を出さないため）。
func _load_rows() -> Array[LoadRows.Row]:
	var rows: Array[LoadRows.Row] = LoadRows.main_rows(save_path, StageLoader.count_stages())
	rows.append_array(LoadRows.power_up_rows(save_path, StageLoader.count_stages()))
	if not TouchTexts.prefers_touch():
		rows.append_array(LoadRows.set_rows(stage_sets_folder, my_stages_folder, stage_set_record_path))
	return rows


func _on_load_row_selected(row: LoadRows.Row) -> void:
	# ゲームへ移らない確認用シーンでは、画面を閉じる。移るときは、画面がふさがるまで出したままにする。
	if game_scene_path.is_empty():
		_load_screen.hide()
		(_continue_button if _continue_button.visible else _start_button).grab_focus()
	if not row.set_path.is_empty():
		_on_stage_set_play_selected(row.set_path, row.stage, GameStart.MIN_PLAYERS)
		return
	# 何面から始めるかは、ゲームの画面がセーブを読んで決める（「やり直す」のときも読み直すため）。
	GameStart.mode = GameStart.Mode.POWER_UP if row.power_ups else GameStart.Mode.CONTINUE
	GameStart.continues_power_ups = row.power_ups
	GameStart.continues_chosen_level = true
	GameStart.difficulty = row.level
	GameStart.course = RunRecord.Course.MAIN
	# セーブには人数を書いていないので、1人で始める（前に「はじめから」で選んだ人数を引きつがない）。
	GameStart.player_count = GameStart.MIN_PLAYERS
	continue_selected.emit()
	_change_to_game()


## 面を選ぶ画面を出す。ボタンは、ステージファイルの数だけ並べる（面を足せば、ボタンも増える）。
func _open_stage_select() -> void:
	if _stage_grid.get_child_count() == 0:
		for stage_number: int in range(1, StageLoader.count_stages() + 1):
			var button: Button = Button.new()
			button.text = str(stage_number)
			button.custom_minimum_size = STAGE_BUTTON_SIZE
			button.add_theme_font_size_override("font_size", STAGE_BUTTON_FONT_SIZE)
			button.pressed.connect(_on_stage_button_pressed.bind(stage_number, button))
			_stage_grid.add_child(button)
	_menu.hide()
	_stage_select_button.hide()
	_stage_select_panel.show()
	if _stage_grid.get_child_count() > 0:
		(_stage_grid.get_child(0) as Button).grab_focus()
	else:
		_back_button.grab_focus()


func _close_stage_select() -> void:
	_stage_select_panel.hide()
	_menu.show()
	_stage_select_button.show()
	_start_button.grab_focus()


func _on_stage_button_pressed(stage_number: int, button: Button) -> void:
	_open_player_select(GameStart.Mode.STAGE_SELECT, stage_number, button)


## 人数の画面を出す。人数と難易度を選んだら、mode の始め方で course の stage_number の面から始める。
## opener は画面を開いたボタンで、閉じたらそこへ選択を戻す。
func _open_player_select(mode: GameStart.Mode, stage_number: int, opener: Button,
		course: RunRecord.Course = RunRecord.Course.MAIN) -> void:
	_pending_mode = mode
	_pending_stage = stage_number
	_pending_course = course
	_return_focus = opener
	# 前に選んだ人数（まだ選んでいなければ、1人）を選んだ状態で開く。
	_player_select.open(GameStart.player_count)


func _on_players_selected(count: int) -> void:
	_pending_players = count
	# 前に選んだ難易度（まだ選んでいなければ、ふつう）を選んだ状態で開く。
	_difficulty_select.open(GameStart.difficulty)


## 「はじめから」から来たときだけ、部屋の画面に「つづきから」も出す（エクストラと面えらびには、つづきからが無い）。
func _on_wifi_selected() -> void:
	var from_start: bool = _pending_mode == GameStart.Mode.NEW_GAME and _pending_course == RunRecord.Course.MAIN
	var save: SaveData = SaveData.new(save_path)
	save.read()
	_wifi.open(CONTINUE_TEXT_FORMAT % [save.continue_stage(StageLoader.count_stages()),
			Difficulty.LABELS[save.difficulty]] if from_start and save.can_continue() else "")


## Wi-Fi のホストが「はじめる」か「つづきから」を押した。「つづきから」の難易度は、セーブしてあるもの。
func _on_wifi_start_requested(continues: bool) -> void:
	if continues:
		GameStart.mode = GameStart.Mode.CONTINUE
		GameStart.continues_chosen_level = false
		GameStart.course = RunRecord.Course.MAIN
		continue_selected.emit()
		_change_to_game()
	else:
		_difficulty_select.open(GameStart.difficulty)


func _on_player_select_cancelled() -> void:
	_return_focus.grab_focus()


func _on_difficulty_selected(level: Difficulty.Level) -> void:
	_pending_level = level
	# ここで「もどる」を続けて押しても、次に開いたときに、いま選んだ難易度が選ばれているようにする。
	GameStart.difficulty = level
	if _offers_power_ups():
		_power_mode_select.open()
	else:
		_start_pending_game(_pending_mode)


## 「強化あり」は、本編の「はじめから」を1人で遊ぶときだけ選べる（仕様書 4-8）。
func _offers_power_ups() -> bool:
	return (_pending_mode == GameStart.Mode.NEW_GAME and _pending_course == RunRecord.Course.MAIN
			and _pending_players == GameStart.MIN_PLAYERS and not _wifi.is_choosing())


func _on_power_mode_selected(with_power_ups: bool) -> void:
	_start_pending_game(GameStart.Mode.POWER_UP if with_power_ups else GameStart.Mode.NEW_GAME)


## 選び終わった難易度と人数で、mode の始め方のゲームを始める。
func _start_pending_game(mode: GameStart.Mode) -> void:
	var level: Difficulty.Level = _pending_level
	GameStart.mode = mode
	GameStart.continues_power_ups = false
	GameStart.stage_number = _pending_stage
	GameStart.course = _pending_course
	GameStart.difficulty = level
	# Wi-Fi の人数は、ゲームの画面（NetGame）が決める。
	if not _wifi.is_choosing():
		GameStart.player_count = _pending_players
	if game_scene_path.is_empty():
		# ゲームへ移らない確認用シーンでも続けて試せるよう、開いたボタンへ選択を戻しておく。
		_return_focus.grab_focus()
	# 画面がふさがるまで、選び終わった画面を出したままにする（後ろのボタンの並びが、一瞬見えないように）。
	elif _offers_power_ups():
		_power_mode_select.open()
	else:
		_difficulty_select.open(level)
	if _pending_mode == GameStart.Mode.STAGE_SELECT:
		stage_selected.emit(_pending_stage)
	else:
		start_selected.emit()
	_change_to_game()


## 難易度の画面の「もどる」は、ひとつ前の人数の画面へ戻る（2人以上ならモードの段へ）。
## スペシャルのときは、相手をえらぶ段へ戻る。
func _on_difficulty_select_cancelled() -> void:
	if _pending_mode == GameStart.Mode.SPECIAL:
		_ride_select.open(GameStart.ride_type, true)
		return
	if _wifi.is_choosing():
		_wifi.reopen()
		return
	_player_select.open(_pending_players, true)


func _change_to_game() -> void:
	if game_scene_path.is_empty():
		return
	if _wifi.is_choosing():
		_leave_to(_wifi.take_host_scene())
	else:
		_leave_to(power_up_scene_path if GameStart.mode == GameStart.Mode.POWER_UP else game_scene_path)


## ほかのシーンへ移る。BGM は、画面がふさがる間に小さくする（ぶつっと切れて聞こえないように）。
func _leave_to(scene_path: String) -> void:
	create_tween().tween_property(_bgm_player, ^"volume_db", BgmLayers.FADE_OUT_DB, ScreenWipe.CLOSE_SECONDS)
	ScreenWipe.change_scene(self, scene_path)


## つづきから遊べるものがあれば「ロード」を出す。無ければ消す（押せないボタンを、ずっと見せておかない）。
func _update_continue_button() -> void:
	var can_continue: bool = not _load_rows().is_empty()
	_continue_button.visible = can_continue
	_continue_button.disabled = not can_continue
	_continue_button.focus_mode = Control.FOCUS_ALL if can_continue else Control.FOCUS_NONE


## 本編の最後の面をクリアしていれば「エクストラ」を出す（「スペシャル」の左にならぶ。出る前は、スペシャルが横いっぱい）。
func _update_extra_button() -> void:
	_extra_button.visible = CourseStages.is_extra_open(save_path) and CourseStages.count_stages(RunRecord.Course.EXTRA) > 0


## 本編の通しの記録のうち、いちばん先まで行った難易度の称号を出す（例: 「称号：伍長（ふつう・23面まで）」）。
## エクストラの記録があれば、次の行に同じ形で出す（例: 「エクストラ：二等兵（ふつう・EX-7まで）」）。
func _update_record_label() -> void:
	var record: RunRecord = RunRecord.new(RunRecord.Course.MAIN, record_path)
	record.read()
	if not record.has_any_record():
		_record_label.text = NO_RECORD_TEXT
	else:
		var level: Difficulty.Level = record.best_level()
		_record_label.text = RECORD_TEXT_FORMAT % [record.title_name(level), Difficulty.LABELS[level],
				RunRecord.reach_text(record.reached_stages[level], record.all_clears[level])]
	var extra: RunRecord = RunRecord.new(RunRecord.Course.EXTRA, record_path)
	extra.read()
	if extra.has_any_record():
		var extra_level: Difficulty.Level = extra.best_level()
		_record_label.text += "\n" + EXTRA_RECORD_TEXT_FORMAT % [extra.title_name(extra_level),
				Difficulty.LABELS[extra_level], CourseStages.reach_text(RunRecord.Course.EXTRA,
				extra.reached_stages[extra_level], extra.all_clears[extra_level])]


## 通しの記録と同じファイルから、集めたメダルを読んで並べる。
func _update_medal_row() -> void:
	var medals: Medals = Medals.new(record_path)
	medals.read()
	_medal_row.set_medals(medals)
	_extra_medal_row.set_medals(medals)


## 上下キーを、押せるボタンだけで、段から段へ（はしからはしへ回るように）つなぐ。左右キーは、同じ段のとなりへ移り、
## となりがなければその場にとどまる（何もつながないと、左下やメダルの方へ選択が逃げて、選んでいるボタンの印が消えるため）。
func _link_menu_focus() -> void:
	var rows: Array[Array] = []
	for child: Node in _menu.get_children():
		var row: Array[Button] = []
		# 段は、ボタン1つか、ボタンを横にならべた入れもの。
		for node: Node in ([child] if child is Button else child.get_children()):
			var button: Button = node as Button
			if button != null and button.visible and not button.disabled:
				row.append(button)
		if not row.is_empty():
			rows.append(row)
	for row_index: int in rows.size():
		var row: Array = rows[row_index]
		var above: Array = rows[(row_index + rows.size() - 1) % rows.size()]
		var below: Array = rows[(row_index + 1) % rows.size()]
		for column: int in row.size():
			var button: Button = row[column]
			button.focus_neighbor_top = button.get_path_to(above[mini(column, above.size() - 1)])
			button.focus_neighbor_bottom = button.get_path_to(below[mini(column, below.size() - 1)])
			button.focus_neighbor_left = button.get_path_to(row[maxi(column - 1, 0)])
			button.focus_neighbor_right = button.get_path_to(row[mini(column + 1, row.size() - 1)])


func _on_how_to_play_button_pressed() -> void:
	how_to_play_selected.emit()
	if not tutorial_scene_path.is_empty():
		_leave_to(tutorial_scene_path)


func _on_stage_make_button_pressed() -> void:
	stage_make_selected.emit()
	_my_stages.open(GameStart.my_stage_path)


## path の作ったステージを、player_count 人で遊ぶ。難易度は選ばない（MyStageGame がいつも「ふつう」にする）。
func _on_my_stage_play_selected(path: String, player_count: int) -> void:
	GameStart.mode = GameStart.Mode.MY_STAGE
	GameStart.course = RunRecord.Course.MAIN
	GameStart.stage_number = GameStart.FIRST_STAGE
	GameStart.player_count = player_count
	GameStart.my_stage_path = path
	if not my_stage_scene_path.is_empty():
		_leave_to(my_stage_scene_path)


## path のステージ集を、stage_number 面目から、player_count 人で遊ぶ（StageSetGame）。
func _on_stage_set_play_selected(path: String, stage_number: int, player_count: int) -> void:
	GameStart.mode = GameStart.Mode.STAGE_SET
	GameStart.course = RunRecord.Course.MAIN
	GameStart.stage_number = stage_number
	GameStart.player_count = player_count
	GameStart.stage_set_path = path
	if not stage_set_scene_path.is_empty():
		_leave_to(stage_set_scene_path)


## path の作ったステージを編集画面で開く。空なら、新しいステージから始める。
func _on_my_stage_edit_selected(path: String) -> void:
	StageSetMake.forget()
	GameStart.edit_stage_path = path
	if not stage_maker_scene_path.is_empty():
		_leave_to(stage_maker_scene_path)


## ステージ集の画面から、ステージを作る・直す。編集画面で保存してもどると、そのステージ集に入っている（StageSetMake）。
func _on_set_make_selected(set_path: String, stage_path: String) -> void:
	StageSetMake.begin(set_path, stage_path)
	if not stage_maker_scene_path.is_empty():
		_leave_to(stage_maker_scene_path)


func _on_settings_button_pressed() -> void:
	_settings_screen.open(_load_settings())


func _setup_enemy_book() -> void:
	_enemy_book_button = EnemyBookButton.new()
	_enemy_book_button.position = Vector2(EnemyBook.SCREEN_SIZE.x - EnemyBookButton.BUTTON_SIZE.x - 20.0, 20.0)
	_enemy_book_button.pressed.connect(_on_enemy_book_button_pressed)
	add_child(_enemy_book_button)
	# 設定や人数選択などの重ねる画面の下に隠れるよう、Menu のすぐ後ろに置く。
	move_child(_enemy_book_button, _menu.get_index() + 1)
	_enemy_book = EnemyBook.new()
	_enemy_book.name = "EnemyBook"
	_enemy_book.save_path = enemy_book_path
	_enemy_book.closed.connect(_on_enemy_book_closed)
	add_child(_enemy_book)


func _on_enemy_book_button_pressed() -> void:
	if _bgm_player != null:
		_bgm_player.stream_paused = true
	_enemy_book.open()


func _on_enemy_book_closed() -> void:
	if _bgm_player != null:
		_bgm_player.stream_paused = false
	_enemy_book_button.grab_focus()


func _load_settings() -> GameSettings:
	var settings: GameSettings = GameSettings.new(settings_path)
	settings.read()
	return settings


## タイトル画面の静かな BGM を、BGM バスで最初からすき間なくくり返し流す。
func _start_bgm() -> void:
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.stream = Sfx.make_looping(TITLE_BGM)
	_bgm_player.bus = GameSettings.BUS_BGM
	add_child(_bgm_player)
	_bgm_player.play()


## 画面を外れるときは、タイトル BGM を止めて音を手放す。
func _exit_tree() -> void:
	if _bgm_player != null:
		_bgm_player.stop()
		_bgm_player.stream = null
