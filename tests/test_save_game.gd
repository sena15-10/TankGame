extends Node
## セーブ（つづきから）の確認用（仕様書 F-18）のうち、本編（scenes/main.tscn）。データとタイトルは test_save で調べる。
## 始まるとすぐ、本編を早送りで動かして、次のことを自動で調べて OK / NG を出す（10 秒ほど）:
## ・つづきから: 記録の面と難易度で、残機 3 で始まる（タイトルで最後に選んだ難易度は使わない）。
##   次の面も同じ難易度で、GAME OVER のあとの「やり直す」も、そのときの記録の面から同じ難易度で
## ・クリアでセーブ: 「はじめから」で面をクリアすると、次の面がそのときの難易度といっしょに記録される。
##   「面をえらぶ（テスト用）」と、タイトルを通らない本編では記録しない
## 難易度は、敵に入っているねらい撃ち率の倍率（やさしい ×0.5・むずかしい ×1.5。仕様書 4-5）で見分ける。
## 本物のセーブ（user://save.cfg）は使わない。確認用のファイルは、終わったら消す。
## 調べ終わると、タイトルを通らない本編としてそのまま遊べる（記録はしない）。

enum Check { WAITING, OK, NG }

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const TEST_PATH: String = "user://test_save_game.cfg"
## 「つづきから」を始める面と、そのときの難易度（セーブに書いておく）と、その難易度の倍率（仕様書 4-5）。
const CONTINUE_STAGE: int = 3
const CONTINUE_LEVEL: Difficulty.Level = Difficulty.Level.HARD
const CONTINUE_SCALE: float = 1.5
## タイトルで最後に選んだことにする難易度（「つづきから」では使わないはず）。「はじめから」はこの難易度で遊ぶ。
const TITLE_LEVEL: Difficulty.Level = Difficulty.Level.EASY
const CLEAR_TEXT: String = "CLEAR"
const STATUS_STAGE_KEY: String = "STAGE"
const STATUS_LIVES_KEY: String = "残機"
## 本編を動かす間だけ、時間を早送りする倍率（開始表示やクリア表示を待つ時間を短くするため）。
const AUTO_TIME_SCALE: float = 4.0
## 表示が切りかわるのを待つ上限（ゲームの中の秒）。いちばん長い待ちは、クリア表示 2 秒＋開始表示 2 秒。
const WAIT_TIMEOUT: float = 6.0
## 本編の表示（CanvasLayer の 1 番）より手前に、確認の結果を出す。
const PANEL_LAYER: int = 2
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _main: Node2D = null
var _label: RichTextLabel = null
## 上から順に: つづきから、クリアでセーブ。メモは、NG のときにどこでちがったかを見るために出す。
var _checks: Array[Check] = [Check.WAITING, Check.WAITING]
var _notes: Array[String] = ["-", "-"]


func _ready() -> void:
	_make_hud()
	Engine.time_scale = AUTO_TIME_SCALE
	_checks[0] = Check.OK if await _check_continue() else Check.NG
	_checks[1] = Check.OK if await _check_clear_saves() else Check.NG
	Engine.time_scale = 1.0
	_remove_test_file()
	print("セーブ（本編）の確認: " + _summary(CHECK_PLAIN))


func _exit_tree() -> void:
	# 早送りの途中で閉じても、時間の速さを元に戻しておく。
	Engine.time_scale = 1.0


func _process(_delta: float) -> void:
	_label.text = "セーブ（本編）の確認（%d 倍の早送りで確かめる）\n%s" % [int(AUTO_TIME_SCALE), _summary(CHECK_BBCODE)]


func _summary(words: Array[String]) -> String:
	return "つづきから %s（%s）   クリアでセーブ %s（%s）" % [
			words[_checks[0]], _notes[0], words[_checks[1]], _notes[1]]


func _make_hud() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = PANEL_LAYER
	add_child(hud)
	# 本編の「STAGE・残機」の表示が画面の上にあるので、確認の結果は下に出す。
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), PANEL_HEIGHT)
	panel.position = Vector2(0.0, float(Constants.STAGE_ROWS * Constants.TILE_SIZE) - PANEL_HEIGHT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.position = panel.position + Vector2(TEXT_MARGIN, 2.0)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, 2.0)
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)


## 「つづきから」で記録の面から、記録の難易度で、残機 3 で始まること。その面をクリアすると次の面が
## 同じ難易度で記録され、次の面も同じ難易度で、そこで GAME OVER になって「やり直す」を押すと、その記録の
## 面から同じ難易度・残機 3 で始め直すこと。
func _check_continue() -> bool:
	var save: SaveData = SaveData.new(TEST_PATH)
	save.reached_stage = CONTINUE_STAGE
	save.difficulty = CONTINUE_LEVEL
	save.write()
	_start_main(GameStart.Mode.CONTINUE, TITLE_LEVEL)
	if not await _wait_for(_is_playing):
		_notes[0] = "面が始まらない"
		return false
	var start_stage: int = _status_number(STATUS_STAGE_KEY)
	var start_lives: int = _status_number(STATUS_LIVES_KEY)
	var start_scale: float = _enemy_scale()
	await _destroy_enemies()
	var saved: SaveData = _read_save()
	var next_scale: float = -1.0
	for miss: int in Lives.START_COUNT:
		if not await _wait_for(_is_playing):
			_notes[0] = "%d 回目のミスの前に、面が始まらない" % (miss + 1)
			return false
		# クリアしたあとの次の面（1 回目のミスの前）の難易度。
		if miss == 0:
			next_scale = _enemy_scale()
		(_main.get_node("World") as World).player.take_hit()
		await _wait_for(_has_message)
	var result_screen: ResultScreen = _main.get_node("Hud/ResultScreen") as ResultScreen
	if not await _wait_for(func() -> bool: return result_screen.visible):
		_notes[0] = "GAME OVER のあと、リザルトが出ない"
		return false
	(result_screen.get_node("%RetryButton") as Button).pressed.emit()
	if not await _wait_for(_is_playing):
		_notes[0] = "やり直した面が始まらない"
		return false
	var retry_stage: int = _status_number(STATUS_STAGE_KEY)
	var retry_lives: int = _status_number(STATUS_LIVES_KEY)
	var retry_scale: float = _enemy_scale()
	_notes[0] = ("STAGE %d・残機 %d・倍率 %.1f で開始 → クリアで %d 面・%sを記録 → 次の面は倍率 %.1f"
			+ " → やり直すと STAGE %d・残機 %d・倍率 %.1f") % [start_stage, start_lives, start_scale,
			saved.reached_stage, Difficulty.LABELS[saved.difficulty], next_scale, retry_stage, retry_lives,
			retry_scale]
	return (start_stage == CONTINUE_STAGE and saved.reached_stage == CONTINUE_STAGE + 1
			and saved.difficulty == CONTINUE_LEVEL and retry_stage == saved.reached_stage
			and start_lives == Lives.START_COUNT and retry_lives == start_lives
			and is_equal_approx(start_scale, CONTINUE_SCALE) and is_equal_approx(next_scale, CONTINUE_SCALE)
			and is_equal_approx(retry_scale, CONTINUE_SCALE))


## 記録が無いところから「はじめから」（やさしい）で 1 面をクリアすると、2 面とやさしいが記録されること。
## 「面をえらぶ（テスト用）」と、タイトルを通らずに動かした本編（最後に動かし、そのまま遊べる）では記録しないこと。
func _check_clear_saves() -> bool:
	var saved: Array[int] = []
	var new_game_level: Difficulty.Level = Difficulty.DEFAULT_LEVEL
	for mode: GameStart.Mode in [GameStart.Mode.NEW_GAME, GameStart.Mode.STAGE_SELECT, GameStart.Mode.TRIAL]:
		_remove_test_file()
		# タイトルを通らない本編は、ふつう（タイトルの難易度をえらぶ画面を通らないため）。
		_start_main(mode, TITLE_LEVEL if mode != GameStart.Mode.TRIAL else Difficulty.DEFAULT_LEVEL)
		if not await _wait_for(_is_playing) or _status_number(STATUS_STAGE_KEY) != GameStart.FIRST_STAGE:
			_notes[1] = "1 面から始まらない"
			return false
		await _destroy_enemies()
		var save: SaveData = _read_save()
		# クリアにならなかったときは、記録を見ても意味がないので -1 にする。
		saved.append(save.reached_stage if _message() == CLEAR_TEXT else -1)
		if mode == GameStart.Mode.NEW_GAME:
			new_game_level = save.difficulty
	_notes[1] = "記録した面: はじめから %d・%s・面えらび %d・タイトルなし %d（1 は記録なし）" % [
			saved[0], Difficulty.LABELS[new_game_level], saved[1], saved[2]]
	return (saved[0] == GameStart.FIRST_STAGE + 1 and new_game_level == TITLE_LEVEL
			and saved[1] == GameStart.FIRST_STAGE and saved[2] == GameStart.FIRST_STAGE)


## 本編を作り直す。mode と level は、タイトル画面が GameStart に入れるのと同じ始め方と難易度（1 面から）。
func _start_main(mode: GameStart.Mode, level: Difficulty.Level) -> void:
	if _main != null:
		remove_child(_main)
		_main.queue_free()
	GameStart.mode = mode
	GameStart.stage_number = GameStart.FIRST_STAGE
	GameStart.difficulty = level
	_main = MAIN_SCENE.instantiate() as Node2D
	_main.set("save_path", TEST_PATH)
	add_child(_main)


## 確認用のセーブを読む（記録が無いときは 1 面・ふつう）。
func _read_save() -> SaveData:
	var save: SaveData = SaveData.new(TEST_PATH)
	save.read()
	return save


## いまの面の敵すべてに入っている、ねらい撃ち率の倍率。敵がいない・敵ごとにちがうときは -1。
func _enemy_scale() -> float:
	var scales: Array[float] = []
	for enemy: Enemy in (_main.get_node("World") as World).get_enemies():
		if not scales.has(enemy.aim_fire_rate_scale):
			scales.append(enemy.aim_fire_rate_scale)
	return scales[0] if scales.size() == 1 else -1.0


func _remove_test_file() -> void:
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)


## 開始表示が終わって、戦車が動ける間だけ true。
func _is_playing() -> bool:
	var world: World = _main.get_node_or_null("World") as World
	return (world != null and world.process_mode != Node.PROCESS_MODE_DISABLED
			and _message().is_empty() and is_instance_valid(world.player))


func _message() -> String:
	return (_main.get_node("Hud/MessageLabel") as Label).text


## 画面上部の表示（例: "STAGE 3    残機 3    敵 1    地雷 2"）から、key の次に書いてある数字を読む。
func _status_number(key: String) -> int:
	var text: String = (_main.get_node("Hud/StatusLabel") as Label).text
	return text.get_slice(key, 1).strip_edges().get_slice(" ", 0).to_int()


## 敵を全部撃破して、本編がクリアの表示を出すまで待つ。
func _destroy_enemies() -> void:
	for enemy: Enemy in (_main.get_node("World") as World).get_enemies():
		enemy.take_hit()
	await _wait_for(_has_message)


## 本編が「CLEAR」「MISS」などを出しているか（撃破したことが本編に伝わったか）。
func _has_message() -> bool:
	return not _message().is_empty()


## condition が true になるまで待つ。WAIT_TIMEOUT（ゲームの中の秒）たっても変わらなければ false。
func _wait_for(condition: Callable) -> bool:
	var waited: float = 0.0
	while not (condition.call() as bool):
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
		if waited > WAIT_TIMEOUT:
			return false
	return true
