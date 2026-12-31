extends Node
## 難易度をえらぶ画面（仕様書 4-3 の 1・4-5）の確認用。タイトル画面を出し、次のことを自動で調べて OK / NG を出す:
## ・ボタン: 最初は出ていない。開くと「やさしい」「ふつう」「むずかしい」「もどる」が上から並ぶ
## ・最初の選択: まだ選んでいなければ「ふつう」、前に選んだ難易度があればその難易度が選ばれている
## ・選択のまわり: ↑↓ と Tab で4つのボタンを回り（端から反対の端へ）、←→ では動かない（後ろへ出ない）
## ・もどる: 「もどる」と Esc で閉じて、ひとつ前の人数をえらぶ画面へ戻る（そこでもう一度もどると、開いたボタン
##   （「はじめから」や面のボタン）へ選択が戻る）
## 「はじめから」や面のボタンを押したあとは、人数をえらぶ画面で「1人」を選んでから、難易度の画面を調べる
## （人数の画面のくわしい確認は test_player_select）
## ・はじめから / 面をえらぶ: 難易度を選ぶと、その難易度と面と始め方が GameStart に入り、合図が出る
## ・ゲーム: ゲームの画面が、選んだ難易度の倍率（やさしい ×0.5・ふつう ×1.0・むずかしい ×1.5）を敵に入れる
## 確認用なので、難易度を選んでもゲームの画面には移らない。調べ終わったら、自分でクリックや Enter も試せる。

enum Check { WAITING, OK, NG }

const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
## 仕様書 4-5 の名前（やさしい・ふつう・むずかしいの順）と、ねらい撃ち率の倍率。
const EXPECTED_LABELS: Array[String] = ["やさしい", "ふつう", "むずかしい"]
const EXPECTED_SCALES: Array[float] = [0.5, 1.0, 1.5]
const BACK_TEXT: String = "もどる"
## 人数をえらぶ画面で選ぶ人数のボタン（1人なら、モードの段を通らずに難易度の画面へ進む）。
const ONE_PLAYER_BUTTON: String = "PlayerSelect/%CountList/Players1Button"
const ONE_PLAYER_TEXT: String = "1人"
## 面をえらぶで押してみる面。
const PICK_STAGE: int = 3
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _title: Title = null
var _select: DifficultySelect = null
var _label: RichTextLabel = null
var _checks: Dictionary[String, Check] = {
	"ボタン": Check.WAITING, "最初の選択": Check.WAITING, "選択のまわり": Check.WAITING,
	"もどる": Check.WAITING, "はじめから": Check.WAITING, "面をえらぶ": Check.WAITING, "ゲーム": Check.WAITING,
}
## 合図と、そのときの難易度の記録（例: 「はじめから・むずかしい」「面 3・やさしい」）。自分で試したときも、
## 最後の1つを画面に出す。
var _signals: Array[String] = []
var _cancel_count: int = 0


func _ready() -> void:
	# タイトルを通らないときの難易度は、ふつう（ほかの確認で書きかえる前に見ておく）。
	var default_is_normal: bool = GameStart.difficulty == Difficulty.Level.NORMAL
	_title = TITLE_SCENE.instantiate() as Title
	# 確認用シーンに残って結果を見られるよう、ゲームへは移らない設定にする。
	_title.game_scene_path = ""
	add_child(_title)
	_select = _title.get_node("DifficultySelect") as DifficultySelect
	_title.start_selected.connect(func() -> void: _signals.append("はじめから・" + _level_text()))
	_title.stage_selected.connect(func(stage: int) -> void: _signals.append("面 %d・%s" % [stage, _level_text()]))
	_select.cancelled.connect(func() -> void: _cancel_count += 1)
	_make_hud()
	await get_tree().process_frame
	_record("ボタン", _check_buttons())
	var first_focus_ok: bool = _check_first_focus()
	_record("最初の選択", default_is_normal and first_focus_ok)
	_record("選択のまわり", _check_focus_loop())
	_record("もどる", _check_back())
	_record("はじめから", _check_start())
	_record("面をえらぶ", _check_stage_select())
	_record("ゲーム", _check_game())
	# 自分で試すときは、タイトルから動かしたときと同じ「ふつう・はじめから」の状態から始める。
	GameStart.mode = GameStart.Mode.TRIAL
	GameStart.stage_number = GameStart.FIRST_STAGE
	GameStart.difficulty = Difficulty.DEFAULT_LEVEL
	_signals.clear()
	print("難易度をえらぶ画面の確認: " + _summary(CHECK_PLAIN))


func _process(_delta: float) -> void:
	var last: String = _signals.back() if not _signals.is_empty() else "まだ選んでいない"
	_label.text = "難易度をえらぶ画面の確認   クリック / Enter で試せる（最後に選んだもの: %s）\n%s" % [
			last, _summary(CHECK_BBCODE)]


func _summary(words: Array[String]) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for key: String in _checks:
		parts.append("%s %s" % [key, words[_checks[key]]])
	return "   ".join(parts)


func _record(key: String, ok: bool) -> void:
	_checks[key] = Check.OK if ok else Check.NG


## 最初は出ておらず、開くと難易度のボタンが仕様書の順に並び、最後に「もどる」がある。
func _check_buttons() -> bool:
	var hidden_first: bool = not _select.visible
	_select.open(Difficulty.Level.NORMAL)
	var texts: Array[String] = []
	for button: Button in _buttons():
		texts.append(button.text)
	var expected: Array[String] = EXPECTED_LABELS.duplicate()
	expected.append(BACK_TEXT)
	_select.hide()
	return hidden_first and texts == expected


## 開いたときに選ばれている難易度: まだ選んでいなければ（GameStart がふつうのまま）「はじめから」でふつう、
## 前に選んだ難易度があればその難易度。知らない難易度を渡されたときは、ふつう。
func _check_first_focus() -> bool:
	var start_button: Button = _title.get_node("%StartButton") as Button
	_open_from(start_button)
	var ok: bool = _focused_text() == EXPECTED_LABELS[Difficulty.Level.NORMAL]
	_select.hide()
	for level: Difficulty.Level in Difficulty.LABELS:
		GameStart.difficulty = level
		_open_from(start_button)
		ok = ok and _focused_text() == EXPECTED_LABELS[level]
		_select.hide()
	GameStart.difficulty = Difficulty.DEFAULT_LEVEL
	# 実行中に作った、どの難易度でもない値（定数のまちがった値は、書いた時点でエラーになるため）。
	var level_count: int = Difficulty.Level.size()
	_select.open(level_count as Difficulty.Level)
	ok = ok and _focused_text() == EXPECTED_LABELS[Difficulty.Level.NORMAL]
	_select.hide()
	return ok


## キーを押して、選択が「やさしい → … → もどる → やさしい」と回り、←→ では動かないか。
func _check_focus_loop() -> bool:
	_select.open(Difficulty.Level.EASY)
	var steps: Array[Array] = [
		[KEY_UP, false, BACK_TEXT], [KEY_DOWN, false, EXPECTED_LABELS[0]], [KEY_DOWN, false, EXPECTED_LABELS[1]],
		[KEY_DOWN, false, EXPECTED_LABELS[2]], [KEY_DOWN, false, BACK_TEXT], [KEY_TAB, false, EXPECTED_LABELS[0]],
		[KEY_TAB, true, BACK_TEXT], [KEY_LEFT, false, BACK_TEXT], [KEY_RIGHT, false, BACK_TEXT],
		[KEY_UP, false, EXPECTED_LABELS[2]], [KEY_LEFT, false, EXPECTED_LABELS[2]],
		[KEY_RIGHT, false, EXPECTED_LABELS[2]],
	]
	var ok: bool = true
	for step: Array in steps:
		_push_key(step[0] as Key, true, false, step[1] as bool)
		ok = ok and _focused_text() == (step[2] as String)
	_select.hide()
	return ok


## 「もどる」と Esc で閉じて cancelled が出て、人数の画面へ戻る（1人を選んだので人数の段で、「1人」が選ばれている）。
## 人数の画面でもう一度もどると、開いたボタンへ選択が戻る。閉じている間の Esc や、
## Esc 以外のキー・キーでない入力・離したとき・押しっぱなしのくり返しでは、閉じない。
func _check_back() -> bool:
	var start_button: Button = _title.get_node("%StartButton") as Button
	var players: PlayerSelect = _title.get_node("PlayerSelect") as PlayerSelect
	_cancel_count = 0
	_open_from(start_button)
	(_title.get_node("DifficultySelect/%BackButton") as Button).pressed.emit()
	var ok: bool = (not _select.visible and _cancel_count == 1 and players.visible
			and _focused_text() == ONE_PLAYER_TEXT)
	(_title.get_node("PlayerSelect/%BackButton") as Button).pressed.emit()
	ok = ok and not players.visible and start_button.has_focus()
	_open_from(start_button)
	_push_key(KEY_A)
	_push_key(KEY_ESCAPE, false)
	_push_key(KEY_ESCAPE, true, true)
	# エンジンはキーの入力しか _unhandled_key_input に渡さないが、ほかの入力で直接呼ばれても閉じない。
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.pressed = true
	_select._unhandled_key_input(click)
	ok = ok and _select.visible and _cancel_count == 1
	_push_key(KEY_ESCAPE)
	ok = ok and not _select.visible and _cancel_count == 2 and players.visible
	# 人数の画面でも Esc で閉じて、「はじめから」へ選択が戻る。
	_push_key(KEY_ESCAPE)
	ok = ok and not players.visible and start_button.has_focus()
	_push_key(KEY_ESCAPE)
	return ok and _cancel_count == 2 and _signals.is_empty()


## 「はじめから」→ むずかしい: 1面・はじめから・むずかしいが GameStart に入り、start_selected が1回出る。
func _check_start() -> bool:
	_set_game_start(GameStart.Mode.STAGE_SELECT, PICK_STAGE, Difficulty.Level.EASY)
	var start_button: Button = _title.get_node("%StartButton") as Button
	_open_from(start_button)
	var waited: bool = _signals.is_empty()
	_press_level(Difficulty.Level.HARD)
	return (waited and _signals == ["はじめから・むずかしい"] and not _select.visible and start_button.has_focus()
			and _game_start_is(GameStart.Mode.NEW_GAME, GameStart.FIRST_STAGE, Difficulty.Level.HARD))


## 面をえらぶ → 3面 → やさしい: 3面・面えらび・やさしいが GameStart に入り、stage_selected が出る。
## 「もどる」で閉じたときは、押した面のボタンへ選択が戻る。
func _check_stage_select() -> bool:
	_signals.clear()
	(_title.get_node("%StageSelectButton") as Button).pressed.emit()
	var stage_button: Button = (_title.get_node("%StageGrid") as GridContainer).get_child(PICK_STAGE - 1) as Button
	stage_button.pressed.emit()
	_push_key(KEY_ESCAPE)
	var back_ok: bool = stage_button.has_focus() and _signals.is_empty()
	_open_from(stage_button)
	_press_level(Difficulty.Level.EASY)
	var ok: bool = (back_ok and _signals == ["面 %d・やさしい" % PICK_STAGE] and stage_button.has_focus()
			and _game_start_is(GameStart.Mode.STAGE_SELECT, PICK_STAGE, Difficulty.Level.EASY))
	(_title.get_node("%BackButton") as Button).pressed.emit()
	return ok


## 難易度ごとにゲームの画面を作り、置かれた敵すべてに、その難易度の倍率が入っているか。
## 敵の場所も、その難易度の配置（ステージファイルの enemies）と同じか（今の面はふつうの配置しか
## 書いていないので、どの難易度でも同じ場所になる。やさしい・むずかしいの配置を書けば、ちがいも確かめられる）。
## 面えらび（テスト用）の始め方にして、本物のセーブには書かない。
func _check_game() -> bool:
	var ok: bool = true
	for level: Difficulty.Level in Difficulty.LABELS:
		_set_game_start(GameStart.Mode.STAGE_SELECT, GameStart.FIRST_STAGE, level)
		var game: Node = MAIN_SCENE.instantiate()
		add_child(game)
		var enemies: Array[Enemy] = (game.get_node("World") as World).get_enemies()
		var positions: Array[Vector2] = []
		for enemy: Enemy in enemies:
			ok = ok and is_equal_approx(enemy.aim_fire_rate_scale, EXPECTED_SCALES[level])
			positions.append(enemy.position)
		var expected_positions: Array[Vector2] = []
		var data: StageData = StageLoader.load_stage(StageLoader.stage_path(GameStart.FIRST_STAGE), level)
		for cell: Vector2i in data.enemy_cells:
			expected_positions.append(StageData.cell_to_position(cell))
		positions.sort()
		expected_positions.sort()
		ok = ok and not enemies.is_empty() and positions == expected_positions
		remove_child(game)
		game.queue_free()
	return ok


## 難易度をえらぶ画面のボタンを、上から順に（難易度のボタン、「もどる」）。
func _buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	for node: Node in _select.find_children("*", "Button", true, false):
		buttons.append(node as Button)
	return buttons


func _focused_text() -> String:
	var focused: Button = get_viewport().gui_get_focus_owner() as Button
	return focused.text if focused != null else ""


## opener（「はじめから」や面のボタン）を押し、出てきた人数の画面で「1人」を選んで、難易度の画面を開く。
func _open_from(opener: Button) -> void:
	opener.pressed.emit()
	(_title.get_node(ONE_PLAYER_BUTTON) as Button).pressed.emit()


## level のボタンを押す（ボタンは、仕様書の名前で探す）。
func _press_level(level: Difficulty.Level) -> void:
	for button: Button in _buttons():
		if button.text == EXPECTED_LABELS[level]:
			button.pressed.emit()
	# 本編の「はじめから」の1人用では、このあと「強化なし」「強化あり」も選ぶ（仕様書 4-8）。
	var power_select: PowerModeSelect = _title.get_node("PowerModeSelect") as PowerModeSelect
	if power_select.visible:
		(power_select.get_node("Content/PlainButton") as Button).pressed.emit()


func _push_key(keycode: Key, pressed: bool = true, echo: bool = false, shift: bool = false) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = keycode
	event.physical_keycode = keycode
	event.pressed = pressed
	event.echo = echo
	event.shift_pressed = shift
	get_viewport().push_input(event)


func _set_game_start(mode: GameStart.Mode, stage: int, level: Difficulty.Level) -> void:
	GameStart.mode = mode
	GameStart.stage_number = stage
	GameStart.difficulty = level


func _game_start_is(mode: GameStart.Mode, stage: int, level: Difficulty.Level) -> bool:
	return GameStart.mode == mode and GameStart.stage_number == stage and GameStart.difficulty == level


func _level_text() -> String:
	return EXPECTED_LABELS[GameStart.difficulty]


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
