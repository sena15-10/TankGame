extends Node
## 通しの記録と称号の確認用。始まるとすぐ、次のことを自動で調べて OK / NG を出す（本編を早送りで動かすので 20 秒ほど）:
## ・データ: 記録より多くの面をクリアしたときだけ書きかえる。難易度ごとに別に持つ。全面クリアを覚える。
##   本編とエクストラは別の欄で、片方を書いてももう片方は消えない。無い・壊れたファイルは記録なし
## ・称号: 5 面クリアごとに上がり、最後の面までクリアすると「英雄」
## ・タイトル: 記録が無いと「称号：なし…」。あると、いちばん先まで行った難易度（同じなら難しいほう）の称号が出る
## ・本編: 「はじめから」で GAME OVER になると記録され、リザルトに称号と「記録更新！」が出る。「やり直す」で
##   同じ面で終わっても記録更新にならない。「つづきから」では記録せず、記録に入らないことを知らせる
## ・途中でやめる: 「CLEAR」の表示中に一時停止から「タイトルへ」でやめると、その面もクリアした数に入れて記録する。
##   遊んでいる途中で窓を閉じても記録する。前の記録より手前でやめても記録は減らない。「つづきから」では記録しない
## ・自分の弾が「当たらない」: 戦っている間に一度でも「当たらない」にしたら記録せず、わけをリザルトに出す（セーブは残す）。
##   「やり直す」で「当たる」なら、また記録する
## 本物の記録（user://records.cfg）とセーブ（user://save.cfg）は使わない。確認用のファイルは、終わったら消す。

enum Check { WAITING, OK, NG }

const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const TEST_PATH: String = "user://test_run_record.cfg"
const TEST_SAVE_PATH: String = "user://test_run_record_save.cfg"
## 手で書きかえられたような記録と、読んだあとのふつうの到達面。
const BROKEN_FILES: Dictionary[String, int] = {
	"[main]\nnormal_reached_stage=\"abc\"\n": RunRecord.NO_RECORD,
	"[main]\nnormal_reached_stage=-3\n": RunRecord.NO_RECORD,
	"[main]\nnormal_reached_stage=4.0\n": 4,
	"[extra]\nnormal_reached_stage=5\n": RunRecord.NO_RECORD,
	"こわれた": RunRecord.NO_RECORD,
}
## クリアした面の数（全面クリアなら -1）と、つくはずの称号。
const TITLE_CASES: Dictionary[int, String] = {
	0: "見習い", 4: "見習い", 5: "二等兵", 22: "伍長", 25: "軍曹", 49: "大尉", 100: "大尉", -1: "英雄",
}
## 「つづきから」の確認で、セーブに書いておく面。
const CONTINUE_STAGE: int = 3
## 「当たらない」にしておくコマ数。
const PASS_FRAMES: int = 3
const AUTO_TIME_SCALE: float = 4.0
const WAIT_TIMEOUT: float = 8.0
const PANEL_LAYER: int = 2
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 80.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _label: RichTextLabel = null
var _main: Node2D = null
## 上から順に: データ、称号、タイトル、本編、途中でやめる、自分の弾が「当たらない」。
var _checks: Array[Check] = [
	Check.WAITING, Check.WAITING, Check.WAITING, Check.WAITING, Check.WAITING, Check.WAITING,
]
var _game_note: String = "-"
var _quit_note: String = "-"


func _ready() -> void:
	_make_hud()
	_checks[0] = _result(_check_data())
	_checks[1] = _result(_check_titles())
	_checks[2] = _result(_check_title_screen())
	Engine.time_scale = AUTO_TIME_SCALE
	_checks[3] = _result(await _check_game())
	_checks[4] = _result(await _check_quit())
	_checks[5] = _result(await _check_pass_allies())
	Bullet.hits_allies = true
	Engine.time_scale = 1.0
	_remove_files()
	GameStart.mode = GameStart.Mode.TRIAL
	print("通しの記録の確認: " + _summary(CHECK_PLAIN))


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _process(_delta: float) -> void:
	_label.text = "通しの記録と称号の確認\n" + _summary(CHECK_BBCODE)


func _summary(words: Array[String]) -> String:
	return "データ %s   称号 %s   タイトル %s   本編 %s（%s）   途中でやめる %s（%s）   弾が当たらない %s" % [
			words[_checks[0]], words[_checks[1]], words[_checks[2]], words[_checks[3]], _game_note,
			words[_checks[4]], _quit_note, words[_checks[5]]]


func _result(ok: bool) -> Check:
	return Check.OK if ok else Check.NG


func _make_hud() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = PANEL_LAYER
	add_child(hud)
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


func _check_data() -> bool:
	_remove_files()
	var record: RunRecord = _read(RunRecord.Course.MAIN)
	var ok: bool = not record.has_any_record()
	# 23 面で終わる → 記録。15 面で終わる → 書きかえない。30 面で終わる → 書きかえる。
	ok = record.record_run(Difficulty.Level.NORMAL, 23, false) and ok
	ok = not record.record_run(Difficulty.Level.NORMAL, 15, false) and ok
	ok = record.record_run(Difficulty.Level.NORMAL, 30, false) and ok
	# 同じ 30 面でも、ゲームオーバー（29 面クリア）から全面クリア（30 面クリア）になれば書きかえる。
	ok = record.record_run(Difficulty.Level.NORMAL, 30, true) and ok
	ok = record.record_run(Difficulty.Level.HARD, 1, false) and ok
	var loaded: RunRecord = _read(RunRecord.Course.MAIN)
	ok = (ok and loaded.reached_stages[Difficulty.Level.NORMAL] == 30 and loaded.all_clears[Difficulty.Level.NORMAL]
			and loaded.cleared_stages(Difficulty.Level.NORMAL) == 30
			and loaded.reached_stages[Difficulty.Level.HARD] == 1 and loaded.cleared_stages(Difficulty.Level.HARD) == 0
			and not loaded.has_record(Difficulty.Level.EASY))
	# エクストラを書いても、本編の記録は消えない。エクストラは本編の記録を読まない。
	var extra: RunRecord = _read(RunRecord.Course.EXTRA)
	ok = ok and not extra.has_any_record()
	ok = extra.record_run(Difficulty.Level.EASY, 4, false) and ok
	ok = ok and _read(RunRecord.Course.MAIN).reached_stages[Difficulty.Level.NORMAL] == 30
	ok = ok and _read(RunRecord.Course.EXTRA).reached_stages[Difficulty.Level.EASY] == 4
	for text: String in BROKEN_FILES:
		_write_text(text)
		var broken: RunRecord = _read(RunRecord.Course.MAIN)
		if broken.reached_stages[Difficulty.Level.NORMAL] != BROKEN_FILES[text]:
			push_error("壊れた記録を読むと %d 面になった: %s" % [
					broken.reached_stages[Difficulty.Level.NORMAL], text.c_escape()])
			ok = false
	return ok


func _check_titles() -> bool:
	var ok: bool = true
	for cleared: int in TITLE_CASES:
		var title_name: String = RunTitles.name_for(50, true) if cleared < 0 else RunTitles.name_for(cleared, false)
		if title_name != TITLE_CASES[cleared]:
			push_error("%d 面クリアの称号が %s になった" % [cleared, title_name])
			ok = false
	return ok


func _check_title_screen() -> bool:
	_remove_files()
	var ok: bool = _record_text() == Title.NO_RECORD_TEXT
	var record: RunRecord = _read(RunRecord.Course.MAIN)
	record.record_run(Difficulty.Level.EASY, 30, false)
	record.record_run(Difficulty.Level.NORMAL, 23, false)
	ok = ok and _record_text() == "称号：軍曹（やさしい・30面まで）"
	# むずかしいでも 29 面クリアに並んだら、難しいほうを出す。
	record.record_run(Difficulty.Level.HARD, 30, false)
	ok = ok and _record_text() == "称号：軍曹（むずかしい・30面まで）"
	record.record_run(Difficulty.Level.NORMAL, 50, true)
	ok = ok and _record_text() == "称号：英雄（ふつう・全面クリア）"
	if not ok:
		push_error("タイトルの称号の文字: " + _record_text())
	return ok


## 確認用の記録を読んだタイトル画面の、称号の文字。
func _record_text() -> String:
	var title: Title = TITLE_SCENE.instantiate() as Title
	title.game_scene_path = ""
	title.save_path = TEST_SAVE_PATH
	title.record_path = TEST_PATH
	add_child(title)
	var text: String = (title.get_node("%RecordLabel") as Label).text
	remove_child(title)
	title.queue_free()
	return text


func _check_game() -> bool:
	_remove_files()
	# 「はじめから」（むずかしい）で 1 面のまま GAME OVER → 記録され、記録更新。
	_start_main(GameStart.Mode.NEW_GAME, Difficulty.Level.HARD)
	var result_screen: ResultScreen = await _game_over()
	if result_screen == null:
		_game_note = "はじめからの GAME OVER のあと、リザルトが出ない"
		return false
	var first: String = _result_texts(result_screen)
	var saved: RunRecord = _read(RunRecord.Course.MAIN)
	var ok: bool = (first == "見習い/記録更新！" and saved.reached_stages[Difficulty.Level.HARD] == 1
			and not saved.has_record(Difficulty.Level.NORMAL))
	# 「やり直す」で同じ 1 面で終わる → 記録はされるが、更新ではない。
	(result_screen.get_node("%RetryButton") as Button).pressed.emit()
	result_screen = await _game_over()
	var retry: String = _result_texts(result_screen) if result_screen != null else "出ない"
	ok = ok and retry == "見習い/"
	# 「つづきから」（3 面から）で終わる → 記録しない。
	var save: SaveData = SaveData.new(TEST_SAVE_PATH)
	save.reached_stage = CONTINUE_STAGE
	save.difficulty = Difficulty.Level.NORMAL
	save.write()
	_start_main(GameStart.Mode.CONTINUE, Difficulty.Level.HARD)
	result_screen = await _game_over()
	var continued: String = _result_texts(result_screen) if result_screen != null else "出ない"
	saved = _read(RunRecord.Course.MAIN)
	ok = (ok and continued == "-/" + ResultScreen.NOT_COUNTED_TEXT
			and not saved.has_record(Difficulty.Level.NORMAL))
	_game_note = "はじめから %s → やり直す %s → つづきから %s" % [first, retry, continued]
	return ok


func _check_quit() -> bool:
	_remove_files()
	# 1 面をクリアして「CLEAR」が出ている間にやめる → 2 面まで（1 面クリア）。
	_start_main(GameStart.Mode.NEW_GAME, Difficulty.Level.NORMAL)
	if not await _wait_for(_is_playing):
		_quit_note = "面が始まらない"
		return false
	for enemy: Enemy in (_main.get_node("World") as World).get_enemies():
		enemy.take_hit()
	var cleared: bool = await _wait_for(func() -> bool: return _message() == "CLEAR")
	await _quit_to_title()
	var after_clear: int = _read(RunRecord.Course.MAIN).reached_stages[Difficulty.Level.NORMAL]
	# もう一度はじめから遊び、1 面の途中でやめる → 前の記録（2 面まで）のまま。
	_start_main(GameStart.Mode.NEW_GAME, Difficulty.Level.NORMAL)
	await _wait_for(_is_playing)
	await _quit_to_title()
	var after_worse: int = _read(RunRecord.Course.MAIN).reached_stages[Difficulty.Level.NORMAL]
	# 遊んでいる途中で窓を閉じる（閉じるときに Godot が送る知らせだけを送り、本当には閉じない）。
	_start_main(GameStart.Mode.NEW_GAME, Difficulty.Level.HARD)
	await _wait_for(_is_playing)
	_main.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	var after_close: int = _read(RunRecord.Course.MAIN).reached_stages[Difficulty.Level.HARD]
	# 「つづきから」の途中でやめる → 記録しない。
	var save: SaveData = SaveData.new(TEST_SAVE_PATH)
	save.reached_stage = CONTINUE_STAGE
	save.difficulty = Difficulty.Level.EASY
	save.write()
	_start_main(GameStart.Mode.CONTINUE, Difficulty.Level.EASY)
	await _wait_for(_is_playing)
	await _quit_to_title()
	var after_continue: int = _read(RunRecord.Course.MAIN).reached_stages[Difficulty.Level.EASY]
	_quit_note = "CLEAR 中 %d面・手前でやめる %d面・窓を閉じる %d面・つづきから %d面" % [
			after_clear, after_worse, after_close, after_continue]
	return (cleared and after_clear == 2 and after_worse == 2 and after_close == 1
			and after_continue == RunRecord.NO_RECORD)


func _check_pass_allies() -> bool:
	_remove_files()
	# 戦いの途中で、設定を「当たらない」にして、すぐ「当たる」にもどす → この回は記録しない。1 面はクリアして、セーブは残る。
	_start_main(GameStart.Mode.NEW_GAME, Difficulty.Level.NORMAL)
	if not await _wait_for(_is_playing):
		return false
	Bullet.hits_allies = false
	for i: int in PASS_FRAMES:
		await get_tree().process_frame
	Bullet.hits_allies = true
	for enemy: Enemy in (_main.get_node("World") as World).get_enemies():
		enemy.take_hit()
	await _wait_for(func() -> bool: return _message() == "CLEAR")
	var result_screen: ResultScreen = await _game_over()
	var texts: String = _result_texts(result_screen) if result_screen != null else "出ない"
	var save: SaveData = SaveData.new(TEST_SAVE_PATH)
	save.read()
	var ok: bool = (texts == "-/" + ResultScreen.PASSED_ALLIES_TEXT and save.reached_stage == 2
			and not _read(RunRecord.Course.MAIN).has_any_record())
	if not ok:
		print("  弾が当たらない: リザルト %s・セーブ %d面" % [texts, save.reached_stage])
	if result_screen == null:
		return false
	(result_screen.get_node("%RetryButton") as Button).pressed.emit()
	result_screen = await _game_over()
	var retry: String = _result_texts(result_screen) if result_screen != null else "出ない"
	# スマホでアプリをはなれて、そこまでを記録したあとで「当たらない」にする → 記録した分は残り、リザルトでそう知らせる。
	_remove_files()
	_start_main(GameStart.Mode.NEW_GAME, Difficulty.Level.NORMAL)
	if not await _wait_for(_is_playing):
		return false
	_main.call("_save_run_so_far")
	Bullet.hits_allies = false
	for i: int in PASS_FRAMES:
		await get_tree().process_frame
	Bullet.hits_allies = true
	result_screen = await _game_over()
	var kept: String = _result_texts(result_screen) if result_screen != null else "出ない"
	var kept_ok: bool = (kept == "-/%s\n%s" % [ResultScreen.PASSED_ALLIES_TEXT, ResultScreen.SAVED_BEFORE_TEXT]
			and _read(RunRecord.Course.MAIN).has_any_record())
	if not kept_ok or retry != "見習い/記録更新！":
		print("  弾が当たらない: やり直す %s・はなれたあと %s" % [retry, kept])
	return ok and retry == "見習い/記録更新！" and kept_ok


## 本編を一時停止して「タイトルへ」を押す。画面の切り替えで、この確認用シーンまで消されないよう、
## 切り替える間だけ「いまのシーン」から外しておき、出てきたタイトル画面を片づける。
func _quit_to_title() -> void:
	var tree: SceneTree = get_tree()
	_main.call("_pause")
	tree.current_scene = null
	(_main.get_node("Hud/PauseMenu/%TitleButton") as Button).pressed.emit()
	await _wait_for(func() -> bool: return tree.current_scene != null)
	if tree.current_scene != null:
		tree.current_scene.queue_free()
	tree.current_scene = self


## リザルトの「称号/お知らせ」（称号の行が出ていなければ -）。
func _result_texts(result_screen: ResultScreen) -> String:
	var rank: Label = result_screen.get_node("%RankValue") as Label
	var note: Label = result_screen.get_node("%RunNoteLabel") as Label
	return "%s/%s" % [rank.text if rank.visible else "-", note.text if note.visible else ""]


## 面が始まるのを待ってから自機を残機の数だけ撃破し、リザルトが出るまで待つ。出なければ null。
func _game_over() -> ResultScreen:
	var result_screen: ResultScreen = _main.get_node("Hud/ResultScreen") as ResultScreen
	for miss: int in Lives.START_COUNT:
		if not await _wait_for(_is_playing):
			return null
		(_main.get_node("World") as World).player.take_hit()
		await _wait_for(func() -> bool: return not _message().is_empty())
	if not await _wait_for(func() -> bool: return result_screen.visible):
		return null
	return result_screen


func _start_main(mode: GameStart.Mode, level: Difficulty.Level) -> void:
	# タイトル画面を通ると、本物の設定（user://settings.cfg）が Bullet.hits_allies に入る。本物の設定が「当たらない」でも
	# 記録の確認が変わらないよう、ゲームを始めるたびに「当たる」にしておく。
	Bullet.hits_allies = true
	if _main != null:
		remove_child(_main)
		_main.queue_free()
	GameStart.mode = mode
	GameStart.stage_number = GameStart.FIRST_STAGE
	GameStart.difficulty = level
	GameStart.player_count = GameStart.MIN_PLAYERS
	_main = MAIN_SCENE.instantiate() as Node2D
	_main.set("save_path", TEST_SAVE_PATH)
	_main.set("record_path", TEST_PATH)
	add_child(_main)


func _is_playing() -> bool:
	var world: World = _main.get_node_or_null("World") as World
	return (world != null and world.process_mode != Node.PROCESS_MODE_DISABLED
			and _message().is_empty() and is_instance_valid(world.player))


func _message() -> String:
	return (_main.get_node("Hud/MessageLabel") as Label).text


func _wait_for(condition: Callable) -> bool:
	var waited: float = 0.0
	while not (condition.call() as bool):
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
		if waited > WAIT_TIMEOUT:
			return false
	return true


func _read(course: RunRecord.Course) -> RunRecord:
	var record: RunRecord = RunRecord.new(course, TEST_PATH)
	record.read()
	return record


func _write_text(text: String) -> void:
	var file: FileAccess = FileAccess.open(TEST_PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _remove_files() -> void:
	for path: String in [TEST_PATH, TEST_SAVE_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
