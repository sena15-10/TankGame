extends Node
## ステージ集で遊ぶ画面（scenes/stage_set_game.tscn。仕様書 8-2「ステージ集」）の確認用。
## 自分でステージとステージ集のファイルを作り、画面を中で動かして、次のことを自動で調べて OK / NG を出す（早送りで 20 秒ほど）:
## ・始まる: 「STAGE 1」とステージの名前と敵の色が出る。残機は、ステージ集で決めた数。難易度はいつも「ふつう」
## ・次の面: クリアすると、決めた数だけ残機が増えて知らされ、次の面が始まる。着いた面が記録に残る
## ・ミス: 残機が1つ減り、倒した敵は出てこないで、同じ面をやり直す
## ・ゲームオーバー: 残機が 0 で GAME OVER。リザルトの左のボタンは「STAGE 2 からやり直す」で、押すと、その面から最初の残機で始まる
## ・全クリア: 最後の面をクリアすると ALL CLEAR（最後の面では残機は増えない）。左のボタンは「はじめから」で、押すと 1面目から
## ・途中から: 始める面を決めて始めると、その面から、最初の残機で始まる
## ・ステージ集へ: 一時停止とリザルトの「ステージ集へ」で、タイトルにステージ集の画面を出す印が付く
## ・読めない: ステージ集か、中のステージのファイルがなければ、知らせてからステージ集の画面へもどる
## ・回数: 面が CLEAR か MISS で終わるたびに、遊んだ回数（MISS なら、やられた回数も）が増える。途中でやめた回は数えない
## ・記録しない: 本編のセーブと記録のファイルを作らない

const GAME_SCENE: PackedScene = preload("res://scenes/stage_set_game.tscn")
## 本物のステージ・セーブ・記録・設定にさわらないよう、確認用の場所を使う。
const FOLDER: String = "user://test_stage_set_game"
const SET_FOLDER: String = "user://test_stage_set_game_sets"
const SAVE_PATH: String = "user://test_stage_set_game_save.cfg"
const RECORD_PATH: String = "user://test_stage_set_game_records.cfg"
const SET_RECORD_PATH: String = "user://test_stage_set_game_set_records.cfg"
const SETTINGS_PATH: String = "user://test_stage_set_game_settings.cfg"
const STAGE_NAMES: Array[String] = ["はじまりの広場", "穴の橋", "ボスの部屋"]
const ENEMY_CELLS: Array[Vector2i] = [Vector2i(22, 3), Vector2i(22, 8), Vector2i(22, 14)]
const MAX_ENEMIES: int = 8
const START_LIVES: int = 2
## 面ごとの、クリアで増える残機（最後の面の分は、ゲームが終わるので使われない）。
const BONUSES: Array[int] = [2, 0, 5]
const AUTO_TIME_SCALE: float = 4.0
const PC_WINDOW: Vector2i = Vector2i(1248, 864)
## 表示が切りかわるのを待つ上限（ゲームの中の秒）。
const WAIT_TIMEOUT: float = 10.0
const LABEL_POSITION: Vector2 = Vector2(8.0, 540.0)

var _label: Label = null
var _game: StageSetGame = null
var _set_path: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	TouchControls.active = false
	Bullet.hits_allies = true
	get_window().size = PC_WINDOW
	WideFrame.install(get_tree())
	TouchControls.install(get_tree())
	TouchTexts.install(get_tree())
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 120
	add_child(layer)
	_label = Label.new()
	_label.position = LABEL_POSITION
	layer.add_child(_label)
	_clean()
	GameStart.difficulty = Difficulty.Level.HARD
	Engine.time_scale = AUTO_TIME_SCALE
	for index: int in STAGE_NAMES.size():
		_write_stage("my_stage_%02d.txt" % (index + 1), STAGE_NAMES[index])
	_set_path = _write_set("set_01.txt", START_LIVES, ["my_stage_01.txt", "my_stage_02.txt", "my_stage_03.txt"])
	var results: PackedStringArray = PackedStringArray()
	for item: Array in [["始まる", _check_start], ["次の面", _check_next], ["ミス", _check_miss],
			["ゲームオーバー", _check_game_over], ["全クリア", _check_all_clear], ["途中から", _check_from_middle],
			["ステージ集へ", _check_leave], ["読めない", _check_unreadable], ["回数", _check_counts],
			["記録しない", _check_no_records]]:
		var ok: bool = await (item[1] as Callable).call()
		results.append("%s %s" % [item[0], "OK" if ok else "NG"])
	_label.text = "ステージ集で遊ぶ画面の確認: " + " / ".join(results)
	print(_label.text)
	_free_game()
	_clean()
	_reset_statics()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	_reset_statics()


func _check_start() -> bool:
	_start_game(_set_path, 1)
	var title_shown: bool = _message() == "STAGE 1"
	var intro: StageIntro = _game.get_node("Hud/StageIntro") as StageIntro
	var texts: Array[String] = _label_texts(intro)
	var intro_shown: bool = intro.visible and texts.has("灰×1") and texts.has("茶×2") and texts.has(STAGE_NAMES[0])
	var status: String = _status()
	var lives_shown: bool = status == "STAGE 1    残機 %d    敵 %d    地雷 2" % [START_LIVES, ENEMY_CELLS.size()]
	var normal: bool = _game._difficulty == Difficulty.Level.NORMAL
	var playing: bool = await _wait_for(_is_playing)
	var ok: bool = title_shown and intro_shown and lives_shown and normal and playing
	if not ok:
		print("  始まる: 「%s」・開始表示 %s %s・残機「%s」・ふつう %s・動き出す %s" % [
				_message(), intro_shown, texts, status, normal, playing])
	return ok


## 1面目（クリアで +2）をクリアする。
func _check_next() -> bool:
	_destroy_enemies()
	await _frames(2)
	var clear_text: bool = _message() == "CLEAR"
	var hint: String = (_game.get_node("Hud/HintLabel") as Label).text
	var told: bool = hint.contains(str(BONUSES[0])) and _game._lives.count == START_LIVES + BONUSES[0]
	var next: bool = await _wait_for(func() -> bool: return _message() == "STAGE 2")
	var named: bool = _label_texts(_game.get_node("Hud/StageIntro")).has(STAGE_NAMES[1])
	var reached: int = StageSetRecord.new(SET_RECORD_PATH).reached_stage("set_01.txt", 3)
	var ok: bool = clear_text and told and next and named and reached == 2
	if not ok:
		print("  次の面: CLEAR %s・知らせ「%s」残機 %d・次の面 %s・名前 %s・着いた面 %d" % [
				clear_text, hint, _game._lives.count, next, named, reached])
	return ok


## 2面目で、1台倒してからミスする。
func _check_miss() -> bool:
	if not await _wait_for(_is_playing):
		return false
	var before: int = _game._lives.count
	_world().get_enemies()[0].take_hit()
	await _frames(2)
	_world().player.take_hit()
	await _frames(2)
	var missed: bool = _message() == "MISS" and _game._lives.count == before - 1
	var restarted: bool = await _wait_for(func() -> bool: return _message() == "STAGE 2")
	var kept: bool = _world().get_enemies().size() == ENEMY_CELLS.size() - 1
	var ok: bool = missed and restarted and kept and _status().contains("残機 %d" % (before - 1))
	if not ok:
		print("  ミス: MISS %s（残機 %d）・やり直し %s・倒した敵は出ない %s「%s」" % [
				missed, _game._lives.count, restarted, kept, _status()])
	return ok


## 残機がなくなるまでミスする。左のボタンで、着いた面（2面目）から最初の残機で始まる。
func _check_game_over() -> bool:
	while _game._lives.count > 0:
		if not await _wait_for(_is_playing):
			print("  ゲームオーバー: 始まらない（「%s」）" % _message())
			return false
		_world().player.take_hit()
		await _frames(2)
		if _game._lives.count > 0:
			await _wait_for(func() -> bool: return _message() == "STAGE 2")
	var shown: bool = await _wait_for(func() -> bool: return _result().visible)
	var heading: String = (_result().get_node("%HeadingLabel") as Label).text
	var buttons: Array[String] = [_retry_button().text, _title_button().text]
	var stage_text: String = (_result().get_node("%StageValue") as Label).text
	var texts_ok: bool = heading == "GAME OVER" and buttons == ["2面目からやり直す", StageSetGame.LEAVE_TEXT] \
			and stage_text == "STAGE 2"
	var fits: bool = _text_width(_retry_button()) <= _retry_button().size.x - 16.0
	var not_cleared: bool = not StageSetRecord.new(SET_RECORD_PATH).is_cleared("set_01.txt")
	_retry_button().pressed.emit()
	var restarted: bool = await _wait_for(func() -> bool: return _message() == "STAGE 2" and not _result().visible)
	var fresh: bool = _game._lives.count == START_LIVES and _world().get_enemies().size() == ENEMY_CELLS.size() \
			and _game._stats.misses == 0
	var ok: bool = shown and texts_ok and fits and restarted and fresh and not_cleared
	if not ok:
		print("  ゲームオーバー: リザルト %s・見出し「%s」・ボタン %s（収まる %s）・面「%s」・やり直し %s・残機 %d 敵 %d" % [
				shown, heading, buttons, fits, stage_text, restarted, _game._lives.count, _world().get_enemies().size()])
	return ok


## 2面目・3面目をクリアする。3面目は最後なので、+5 と決めてあっても増えない。
func _check_all_clear() -> bool:
	await _wait_for(_is_playing)
	_destroy_enemies()
	var third: bool = await _wait_for(func() -> bool: return _message() == "STAGE 3")
	await _wait_for(_is_playing)
	var before: int = _game._lives.count
	_destroy_enemies()
	await _frames(2)
	var all_clear: bool = _message() == "ALL CLEAR" and _game._lives.count == before
	var shown: bool = await _wait_for(func() -> bool: return _result().visible)
	var heading: String = (_result().get_node("%HeadingLabel") as Label).text
	var retry_text: String = _retry_button().text
	_retry_button().pressed.emit()
	var restarted: bool = await _wait_for(func() -> bool: return _message() == "STAGE 1" and not _result().visible)
	var reached: int = StageSetRecord.new(SET_RECORD_PATH).reached_stage("set_01.txt", 3)
	var ok: bool = third and all_clear and shown and heading == "ALL CLEAR" and retry_text == StageSetGame.RETRY_FIRST_TEXT \
			and restarted and _game._lives.count == START_LIVES and reached == 3 \
			and StageSetRecord.new(SET_RECORD_PATH).is_cleared("set_01.txt")
	if not ok:
		print("  全クリア: 3面目 %s・ALL CLEAR %s「%s」・見出し「%s」・ボタン「%s」・1面目から %s・残機 %d・着いた面 %d" % [
				third, all_clear, _message(), heading, retry_text, restarted, _game._lives.count, reached])
	return ok


func _check_from_middle() -> bool:
	_start_game(_set_path, 3)
	var ok: bool = _message() == "STAGE 3" and _game._lives.count == START_LIVES \
			and _label_texts(_game.get_node("Hud/StageIntro")).has(STAGE_NAMES[2])
	# ない面の番号は、近いほうの端の面にする。
	_start_game(_set_path, 9)
	var clamped: bool = _message() == "STAGE 3"
	if not (ok and clamped):
		print("  途中から: 3面目から %s・9 と入れると「%s」" % [ok, _message()])
	return ok and clamped


func _check_leave() -> bool:
	_start_game(_set_path, 1)
	await _wait_for(_is_playing)
	var button: Button = _game.get_node("Hud/PauseMenu/%TitleButton") as Button
	_game._pause()
	var pause_text: String = button.text
	button.pressed.emit()
	var paused_leave: bool = pause_text == StageSetGame.LEAVE_TEXT and _take_leave_mark()
	get_tree().paused = false
	_start_game(_write_set("set_02.txt", 1, ["my_stage_01.txt"]), 1)
	await _wait_for(_is_playing)
	_world().player.take_hit()
	await _wait_for(func() -> bool: return _result().visible)
	_title_button().pressed.emit()
	var result_leave: bool = _take_leave_mark()
	if not (paused_leave and result_leave):
		print("  ステージ集へ: 一時停止 %s「%s」・リザルト %s" % [paused_leave, pause_text, result_leave])
	return paused_leave and result_leave


## ステージ集のファイルがない・面が1つもない・とちゅうの面のファイルがない。
func _check_unreadable() -> bool:
	var ok: bool = true
	var empty: String = _write_set("set_03.txt", 3, [])
	for path: String in [SET_FOLDER.path_join("set_99.txt"), empty]:
		_start_game(path, 1)
		var told: bool = _message() == StageSetGame.UNREADABLE_TEXT
		var left: bool = await _wait_for(func() -> bool: return GameStart.opens_stage_sets)
		var no_result: bool = not _result().visible
		_take_leave_mark()
		if not (told and left and no_result):
			print("  読めない: %s 知らせる %s「%s」・もどる %s・リザルトを出さない %s" % [path.get_file(), told, _message(), left, no_result])
			ok = false
	_start_game(_write_set("set_04.txt", 3, ["my_stage_01.txt", "my_stage_77.txt"]), 1)
	await _wait_for(_is_playing)
	_destroy_enemies()
	var told_next: bool = await _wait_for(func() -> bool: return _message() == StageSetGame.UNREADABLE_TEXT)
	var left_next: bool = await _wait_for(func() -> bool: return GameStart.opens_stage_sets)
	_take_leave_mark()
	if not (told_next and left_next):
		print("  読めない: とちゅうの面 知らせる %s「%s」・もどる %s" % [told_next, _message(), left_next])
	return ok and told_next and left_next


func _check_no_records() -> bool:
	var ok: bool = not FileAccess.file_exists(SAVE_PATH) and not FileAccess.file_exists(RECORD_PATH) \
			and not GameStart.saves_progress() and FileAccess.file_exists(SET_RECORD_PATH)
	if not ok:
		print("  記録しない: セーブか記録のファイルができている（か、ステージ集の記録がない）")
	return ok


## ステージ集 path を、面 stage_number から始める。
## 1面目で1回ミスしてからクリアし、2面目は途中でやめる。
func _check_counts() -> bool:
	var path: String = _write_set("set_05.txt", 2, ["my_stage_01.txt", "my_stage_02.txt"])
	_start_game(path, 1)
	await _wait_for(_is_playing)
	_world().player.take_hit()
	await _frames(2)
	var after_miss: Array[int] = _counts("my_stage_01.txt")
	await _wait_for(func() -> bool: return _message() == "STAGE 1")
	await _wait_for(_is_playing)
	_destroy_enemies()
	await _frames(2)
	var after_clear: Array[int] = _counts("my_stage_01.txt")
	# クリアが決まったあとにやられても、数えない。
	_world().player.take_hit()
	await _frames(2)
	var after_late_hit: Array[int] = _counts("my_stage_01.txt")
	await _wait_for(func() -> bool: return _message() == "STAGE 2")
	await _wait_for(_is_playing)
	_game._pause()
	(_game.get_node("Hud/PauseMenu/%TitleButton") as Button).pressed.emit()
	get_tree().paused = false
	_take_leave_mark()
	var after_quit: Array[int] = _counts("my_stage_02.txt")
	var ok: bool = after_miss == [1, 1] and after_clear == [2, 1] and after_late_hit == [2, 1] and after_quit == [0, 0]
	if not ok:
		print("  回数: ミス %s・クリア %s・クリアのあと %s・途中でやめる %s" % [after_miss, after_clear, after_late_hit, after_quit])
	return ok


## set_05.txt の、stage_file の面の [遊んだ回数, やられた回数]。
func _counts(stage_file: String) -> Array[int]:
	var record: StageSetRecord = StageSetRecord.new(SET_RECORD_PATH)
	return [record.tries("set_05.txt", stage_file), record.losses("set_05.txt", stage_file)]


func _start_game(path: String, stage_number: int) -> void:
	_free_game()
	GameStart.mode = GameStart.Mode.STAGE_SET
	GameStart.course = RunRecord.Course.MAIN
	GameStart.stage_number = stage_number
	GameStart.player_count = GameStart.MIN_PLAYERS
	GameStart.stage_set_path = path
	_game = GAME_SCENE.instantiate() as StageSetGame
	# このノードは「いつも動く」なので、そのままだと画面も止まらなくなる。画面は止まるようにしておく。
	_game.process_mode = Node.PROCESS_MODE_PAUSABLE
	_game.save_path = SAVE_PATH
	_game.record_path = RECORD_PATH
	_game.stage_folder = FOLDER
	_game.set_record_path = SET_RECORD_PATH
	add_child(_game)
	(_game.get_node("Hud/PauseMenu") as PauseMenu).settings_path = SETTINGS_PATH


func _free_game() -> void:
	if _game != null:
		remove_child(_game)
		_game.queue_free()
		_game = null


## 「ステージ集の画面を出す」印が付いたかを返し、印を消す。
func _take_leave_mark() -> bool:
	var marked: bool = GameStart.opens_stage_sets
	GameStart.opens_stage_sets = false
	_free_game()
	return marked


## 敵3台（灰1・茶2）のステージを書く。
func _write_stage(file_name: String, stage_name: String) -> void:
	var data: StageData = StageEdit.make_new()
	for index: int in ENEMY_CELLS.size():
		StageEdit.place_enemy(data, "gray" if index == 0 else "brown", ENEMY_CELLS[index], MAX_ENEMIES)
	var error: String = CustomStageStore.new(FOLDER).write(FOLDER.path_join(file_name), data, stage_name)
	if not error.is_empty():
		print("  書けない: ", error)


func _write_set(file_name: String, start_lives: int, files: Array[String]) -> String:
	var stage_set: StageSet = StageSet.new()
	stage_set.set_name = "ためしのステージ集"
	stage_set.start_lives = start_lives
	for index: int in files.size():
		stage_set.add_stage(files[index], BONUSES[index])
	var path: String = SET_FOLDER.path_join(file_name)
	var error: String = StageSetStore.new(SET_FOLDER).write(path, stage_set)
	if not error.is_empty():
		print("  書けない: ", error)
	return path


func _world() -> World:
	return _game.get_node_or_null("World") as World


func _result() -> ResultScreen:
	return _game.get_node("Hud/ResultScreen") as ResultScreen


func _retry_button() -> Button:
	return _result().get_node("%RetryButton") as Button


func _title_button() -> Button:
	return _result().get_node("%TitleButton") as Button


func _message() -> String:
	return (_game.get_node("Hud/MessageLabel") as Label).text


func _text_width(control: Control) -> float:
	return control.get_theme_font("font").get_string_size(str(control.get("text")), HORIZONTAL_ALIGNMENT_LEFT, -1,
			control.get_theme_font_size("font_size")).x


func _status() -> String:
	return (_game.get_node("Hud/StatusLabel") as Label).text


func _label_texts(root: Node) -> Array[String]:
	var texts: Array[String] = []
	for node: Node in root.find_children("*", "Label", true, false):
		if (node as Label).is_visible_in_tree() and not (node as Label).text.is_empty():
			texts.append((node as Label).text)
	return texts


func _is_playing() -> bool:
	return _world() != null and _world().process_mode != Node.PROCESS_MODE_DISABLED and _message().is_empty() \
			and is_instance_valid(_world().player)


func _destroy_enemies() -> void:
	for enemy: Enemy in _world().get_enemies():
		enemy.take_hit()


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


## condition が true になるまで待つ。WAIT_TIMEOUT（ゲームの中の秒）たっても変わらなければ false。
func _wait_for(condition: Callable) -> bool:
	var waited: float = 0.0
	while not (condition.call() as bool):
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
		if waited > WAIT_TIMEOUT:
			return false
	return true


func _reset_statics() -> void:
	GameStart.mode = GameStart.Mode.TRIAL
	GameStart.difficulty = Difficulty.DEFAULT_LEVEL
	GameStart.player_count = GameStart.MIN_PLAYERS
	GameStart.stage_number = GameStart.FIRST_STAGE
	GameStart.stage_set_path = ""
	GameStart.opens_stage_sets = false
	TouchControls.active = false


func _clean() -> void:
	for folder: String in [FOLDER, SET_FOLDER]:
		if DirAccess.dir_exists_absolute(folder):
			for file_name: String in DirAccess.get_files_at(folder):
				DirAccess.remove_absolute(folder.path_join(file_name))
			DirAccess.remove_absolute(folder)
	for path: String in [SAVE_PATH, RECORD_PATH, SET_RECORD_PATH, SETTINGS_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
