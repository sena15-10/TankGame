extends Node
## 作ったステージで遊ぶ画面（scenes/my_stage_game.tscn。仕様書 8-2）の確認用。
## 自分でステージのファイルを作り、画面を中で動かして、次のことを自動で調べて OK / NG を出す（早送りで 15 秒ほど）:
## ・始まる: ステージの名前と敵の色が出る。残機は出ない。置いた敵だけがいて、難易度はいつも「ふつう」
## ・色が多い: 敵が12色でも、色と台数の列が画面に入る（2行に分ける）。7色までは1行のまま
## ・ミス: 倒した敵も時間も元にもどって、はじめから。何度ミスしても GAME OVER にならない
## ・クリア: 「CLEAR」のあと、リザルトに、名前・ミスの回数・クリアした回だけの時間が出る。倒した敵などの行は出ない
## ・もう一度: ミスの回数が 0 にもどって、また始まる
## ・2人: スタート位置が2つのステージを2人で始めると、自機が2台。敵は足さない
## ・一覧へ: 一時停止とリザルトの「ステージ一覧へ」で、タイトルに一覧を出す印が付く。タッチの一時停止は2回押しで、字が収まる
## ・読めない: ファイルがなければ、知らせてから一覧へもどる
## ・長い名前: 20文字の名前でも、大きな文字とリザルトが画面に入る（PC とタッチ）
## ・記録しない: クリアしても、セーブと記録のファイルを作らない

enum Check { WAITING, OK, NG }

const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const GAME_SCENE: PackedScene = preload("res://scenes/my_stage_game.tscn")
## 本物のステージ・セーブ・記録・設定にさわらないよう、確認用の場所を使う。
const FOLDER: String = "user://test_my_stage_game"
const SAVE_PATH: String = "user://test_my_stage_game_save.cfg"
const RECORD_PATH: String = "user://test_my_stage_game_records.cfg"
const SETTINGS_PATH: String = "user://test_my_stage_game_settings.cfg"
const STAGE_NAME: String = "たろうの面"
const LONG_NAME: String = "とてもとても長い名前のステージその二十番"
const ENEMY_CELLS: Array[Vector2i] = [Vector2i(22, 3), Vector2i(22, 8), Vector2i(22, 14)]
const SECOND_START: Vector2i = Vector2i(2, 11)
const MAX_ENEMIES: int = 8
const AUTO_TIME_SCALE: float = 4.0
const PHONE_WINDOW: Vector2i = Vector2i(2340, 1080)
const PC_WINDOW: Vector2i = Vector2i(1248, 864)
## 表示が切りかわるのを待つ上限（ゲームの中の秒）。
const WAIT_TIMEOUT: float = 8.0
## 残機のある遊び方なら GAME OVER になる回数より、多くミスさせる。
const MISS_COUNT: int = Lives.START_COUNT + 1
## 地形の外わくのマス数の分だけ、文字を画面のはしから離す（px）。
const MESSAGE_WIDTH_LIMIT: float = 800.0
const LABEL_POSITION: Vector2 = Vector2(8.0, 540.0)

var _label: Label = null
var _game: MyStageGame = null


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
	# 前に選んだ難易度が何でも、作ったステージはいつも「ふつう」で遊ぶことを見る。
	GameStart.difficulty = Difficulty.Level.HARD
	Engine.time_scale = AUTO_TIME_SCALE
	var results: PackedStringArray = PackedStringArray()
	for item: Array in [["色が多い", _check_many_colors], ["始まる", _check_start], ["ミス", _check_misses], ["クリア", _check_clear],
			["もう一度", _check_retry], ["一覧へ", _check_leave], ["2人", _check_two_players],
			["読めない", _check_unreadable], ["長い名前", _check_long_name], ["記録しない", _check_no_records]]:
		var ok: bool = await (item[1] as Callable).call()
		results.append("%s %s" % [item[0], CHECK_PLAIN[Check.OK if ok else Check.NG]])
	_label.text = "作ったステージで遊ぶ画面の確認: " + " / ".join(results)
	print(_label.text)
	_free_game()
	_clean()
	_reset_statics()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false
	_reset_statics()


## 色が多いステージの開始表示。並ぶ順と台数はそのままで、どの行も画面に入り、「ステージの名前」にも重ならない。
func _check_many_colors() -> bool:
	var ok: bool = true
	# [色の数, 並べはじめる色（後ろの色ほど名前が長い）, 正しい行の数]
	for item: Array in [[7, 0, 1], [8, 0, 2], [12, 0, 2], [12, 3, 2]]:
		var data: StageData = StageEdit.make_new()
		var expected: Array[String] = []
		for index: int in item[0] as int:
			var type: String = Constants.ENEMY_ORDER[(item[1] as int) + index]
			StageEdit.place_enemy(data, type, Vector2i(8 + index, 5), StageEdit.MAX_ENEMIES_FULL)
			expected.append("%s×1" % Constants.ENEMY_LABELS[type])
		var path: String = _path("my_stage_05.txt")
		CustomStageStore.new(FOLDER).write(path, data, STAGE_NAME)
		_start_game(path, 1)
		await _frames(2)
		var intro: StageIntro = _game.get_node("Hud/StageIntro") as StageIntro
		var screen: Rect2 = WideFrame.game_rect(get_viewport()).grow(-StageIntro.SCREEN_MARGIN_X)
		var lines: Array[Rect2] = []
		for row: HBoxContainer in [intro._row, intro._second_row] as Array[HBoxContainer]:
			if row.get_child_count() > 0:
				lines.append(row.get_global_rect())
		var inside: bool = lines.all(func(line: Rect2) -> bool:
			return screen.encloses(line) and absf(line.get_center().x - screen.get_center().x) <= 1.0)
		var apart: bool = lines.size() < 2 or lines[1].position.y > lines[0].end.y
		if not (_label_texts(intro) == expected and lines.size() == item[2] and inside and apart):
			print("  色が多い: %d 色で %d 行・入る %s・重ならない %s %s・中身 %s" % [item[0], lines.size(), inside, apart, lines,
					_label_texts(intro)])
			ok = false
	return ok


func _check_start() -> bool:
	_start_game(_write_stage("my_stage_01.txt", STAGE_NAME, 1), 1)
	var name_shown: bool = _message() == STAGE_NAME
	var intro: StageIntro = _game.get_node("Hud/StageIntro") as StageIntro
	var enemies_shown: bool = intro.visible and _label_texts(intro) == ["灰×1", "茶×2"]
	var status: String = _status()
	var no_lives: bool = status == "%s    敵 %d    地雷 2" % [STAGE_NAME, ENEMY_CELLS.size()]
	var placed: bool = _world().get_enemies().size() == ENEMY_CELLS.size() and _world().players.size() == 1
	var normal: bool = _game._difficulty == Difficulty.Level.NORMAL
	var playing: bool = await _wait_for(_is_playing)
	var ok: bool = name_shown and enemies_shown and no_lives and placed and normal and playing
	if not ok:
		print("  始まる: 名前 %s・敵の色 %s %s・残機なし %s「%s」・置いたとおり %s・ふつう %s・動き出す %s" % [
				name_shown, enemies_shown, _label_texts(intro), no_lives, status, placed, normal, playing])
	return ok


## 1台倒してからミスする → はじめから（倒した敵ももどる）を、残機のある遊び方なら終わる回数より多くくり返す。
func _check_misses() -> bool:
	var ok: bool = true
	for index: int in MISS_COUNT:
		if not await _wait_for(_is_playing):
			print("  ミス: %d 回目に始まらない（「%s」）" % [index + 1, _message()])
			return false
		_world().get_enemies()[0].take_hit()
		await _frames(2)
		var left: int = _world().get_enemies().size()
		_world().player.take_hit()
		await _frames(2)
		var missed: bool = _message() == "MISS" and not _status().contains("残機")
		var restarted: bool = await _wait_for(func() -> bool: return _message() == STAGE_NAME)
		var back: bool = _world().get_enemies().size() == ENEMY_CELLS.size() and _game._stats.play_seconds == 0.0
		if not (left == ENEMY_CELLS.size() - 1 and missed and restarted and back):
			print("  ミス: %d 回目（敵 %d 台・MISS %s・やり直し %s・敵と時間がもどる %s）" % [index + 1, left, missed, restarted, back])
			ok = false
	return ok and _game._stats.misses == MISS_COUNT


func _check_clear() -> bool:
	if not await _wait_for(_is_playing):
		return false
	# クリアした回の時間だけが出ることを見るため、少しだけ戦ってから倒す（前の回の時間が足されていれば、もっと長い）。
	await _wait_for(func() -> bool: return _game._stats.play_seconds >= 1.0)
	_destroy_enemies()
	await _frames(2)
	var clear_text: bool = _message() == "CLEAR"
	var seconds: float = _game._stats.play_seconds
	var shown: bool = await _wait_for(func() -> bool: return _result().visible)
	var records: Node = _result().get_node("Content/Records")
	var texts: Array[String] = []
	for child: Node in records.get_children():
		if (child as Control).is_visible_in_tree():
			texts.append((child as Label).text)
	var expected: Array[String] = ["ステージ", STAGE_NAME, "ミス", "%d 回" % MISS_COUNT, "クリアタイム",
			GameStats.format_time(seconds)]
	var heading: String = (_result().get_node("%HeadingLabel") as Label).text
	var buttons: Array[String] = [_retry_button().text, _title_button().text]
	var ok: bool = clear_text and seconds < 2.0 and shown and heading == "CLEAR" and texts.size() == expected.size() \
			and texts.slice(0, 2) == expected.slice(0, 2) and texts.slice(3) == expected.slice(3) \
			and buttons == ["もう一度", MyStageGame.LEAVE_TEXT] and not (_result().get_node("%RankValue") as Label).visible
	if not ok:
		print("  クリア: CLEAR %s・時間 %.1f 秒・リザルト %s・見出し「%s」・記録 %s（正しくは %s）・ボタン %s" % [
				clear_text, seconds, shown, heading, texts, expected, buttons])
	return ok


func _check_retry() -> bool:
	_retry_button().pressed.emit()
	var started: bool = await _wait_for(_is_playing)
	var ok: bool = started and not _result().visible and _game._stats.misses == 0 \
			and _world().get_enemies().size() == ENEMY_CELLS.size()
	if not ok:
		print("  もう一度: 始まる %s・リザルトが消える %s・ミス %d" % [started, not _result().visible, _game._stats.misses])
	return ok


## 一時停止（PC は1回・タッチは2回押し）と、リザルトの「ステージ一覧へ」。
func _check_leave() -> bool:
	var pause: PauseMenu = _game.get_node("Hud/PauseMenu") as PauseMenu
	var button: Button = pause.get_node("%TitleButton") as Button
	_game._pause()
	var pc_text: String = button.text
	button.pressed.emit()
	var pc: bool = pc_text == MyStageGame.LEAVE_TEXT and _take_leave_mark()
	get_tree().paused = false
	# タッチ: 1回目は構えるだけ。字がボタンに収まるか、もどる先を「タイトル」と書いていないかも見る。
	_start_game(_path("my_stage_01.txt"), 1)
	await _set_touch(true)
	await _wait_for(_is_playing)
	_game._pause()
	await _frames(3)
	button = _game.get_node("Hud/PauseMenu/%TitleButton") as Button
	button.pressed.emit()
	await _frames(2)
	var armed: bool = button.text == MyStageGame.LEAVE_ARMED_TEXT and not GameStart.opens_my_stages
	var fits: bool = _text_width(button) <= button.size.x - 20.0
	await _wait_real(PauseMenuTouch.CONFIRM_MIN_SECONDS + 0.2)
	button.pressed.emit()
	var second: bool = _take_leave_mark()
	get_tree().paused = false
	await _set_touch(false)
	# リザルトから。
	_start_game(_path("my_stage_01.txt"), 1)
	await _wait_for(_is_playing)
	_destroy_enemies()
	await _wait_for(func() -> bool: return _result().visible)
	_title_button().pressed.emit()
	var result: bool = _take_leave_mark()
	var ok: bool = pc and armed and fits and second and result
	if not ok:
		print("  一覧へ: PC の一時停止 %s・タッチの1回目 %s・字が収まる %s・2回目 %s・リザルト %s" % [
				pc, armed, fits, second, result])
	return ok


func _check_two_players() -> bool:
	_start_game(_write_stage("my_stage_02.txt", STAGE_NAME, 2), 2)
	var world: World = _world()
	var ok: bool = world.players.size() == 2 and world.get_enemies().size() == ENEMY_CELLS.size() \
			and world.players[1].global_position == StageData.cell_to_position(SECOND_START)
	if not ok:
		print("  2人: 自機 %d 台・敵 %d 台" % [world.players.size(), world.get_enemies().size()])
	return ok


## ファイルがない・敵がいない。知らせてから、一覧へもどる印が付く。
func _check_unreadable() -> bool:
	var ok: bool = true
	var no_enemy: StageData = StageEdit.make_new()
	CustomStageStore.new(FOLDER).write(_path("my_stage_03.txt"), no_enemy, STAGE_NAME)
	for path: String in [_path("my_stage_99.txt"), _path("my_stage_03.txt")]:
		_start_game(path, 1)
		var told: bool = _message() == MyStageGame.UNREADABLE_TEXT and _message_width() <= MESSAGE_WIDTH_LIMIT
		var left: bool = await _wait_for(func() -> bool: return GameStart.opens_my_stages)
		var no_result: bool = not _result().visible
		_take_leave_mark()
		if not (told and left and no_result):
			print("  読めない: %s 知らせる %s「%s」・一覧へ %s・リザルトを出さない %s" % [
					path.get_file(), told, _message(), left, no_result])
			ok = false
	return ok


func _check_long_name() -> bool:
	var ok: bool = true
	var path: String = _write_stage("my_stage_04.txt", LONG_NAME, 1)
	for touch: bool in [false, true]:
		get_window().size = PHONE_WINDOW if touch else PC_WINDOW
		_start_game(path, 1)
		await _set_touch(touch)
		var fits: bool = _message() == LONG_NAME and _message_width() <= MESSAGE_WIDTH_LIMIT
		await _wait_for(_is_playing)
		_destroy_enemies()
		await _frames(2)
		var clear_size: int = _message_label().get_theme_font_size("font_size")
		await _wait_for(func() -> bool: return _result().visible)
		await _frames(3)
		var content: Rect2 = (_result().get_node("Content") as Control).get_global_rect()
		var inside: bool = WideFrame.game_rect(get_viewport()).grow(-8.0).encloses(content)
		var value: Label = _result().get_node("%StageValue") as Label
		var whole: bool = value.text == LONG_NAME and value.size.x >= _text_width(value)
		if not (fits and clear_size == 56 and inside and whole):
			print("  長い名前（%s）: 大きな文字 %s（%.0f px）・CLEAR の大きさ %d・リザルトが収まる %s %s・名前が全部 %s" % [
					"タッチ" if touch else "PC", fits, _message_width(), clear_size, inside, content, whole])
			ok = false
	await _set_touch(false)
	get_window().size = PC_WINDOW
	return ok


func _check_no_records() -> bool:
	var ok: bool = not FileAccess.file_exists(SAVE_PATH) and not FileAccess.file_exists(RECORD_PATH) \
			and not GameStart.saves_progress()
	if not ok:
		print("  記録しない: セーブか記録のファイルができている")
	return ok


## 作ったステージ path を、player_count 人で始める。
func _start_game(path: String, player_count: int) -> void:
	_free_game()
	GameStart.mode = GameStart.Mode.MY_STAGE
	GameStart.course = RunRecord.Course.MAIN
	GameStart.stage_number = GameStart.FIRST_STAGE
	GameStart.player_count = player_count
	GameStart.my_stage_path = path
	_game = GAME_SCENE.instantiate() as MyStageGame
	# このノードは「いつも動く」なので、そのままだと画面も止まらなくなる。画面は止まるようにしておく。
	_game.process_mode = Node.PROCESS_MODE_PAUSABLE
	_game.save_path = SAVE_PATH
	_game.record_path = RECORD_PATH
	add_child(_game)
	(_game.get_node("Hud/PauseMenu") as PauseMenu).settings_path = SETTINGS_PATH


func _free_game() -> void:
	if _game != null:
		remove_child(_game)
		_game.queue_free()
		_game = null


## 「一覧を出す」印が付いたかを返し、印を消す。画面の切りかえ（ScreenWipe）は、ふさがる前にゲームを消すと起きないので、
## この確認用シーンはそのまま残る。
func _take_leave_mark() -> bool:
	var marked: bool = GameStart.opens_my_stages
	GameStart.opens_my_stages = false
	_free_game()
	return marked


## 敵3台（灰1・茶2）のステージを書く。start_count は、置くスタート位置の数（1 か 2）。
func _write_stage(file_name: String, stage_name: String, start_count: int) -> String:
	var data: StageData = StageEdit.make_new()
	for index: int in ENEMY_CELLS.size():
		StageEdit.place_enemy(data, "gray" if index == 0 else "brown", ENEMY_CELLS[index], MAX_ENEMIES)
	if start_count > 1:
		StageEdit.place(data, StageEdit.Part.START_2, SECOND_START)
	var error: String = CustomStageStore.new(FOLDER).write(_path(file_name), data, stage_name)
	if not error.is_empty():
		print("  書けない: ", error)
	return _path(file_name)


func _path(file_name: String) -> String:
	return FOLDER.path_join(file_name)


func _set_touch(touch: bool) -> void:
	TouchControls.active = touch
	await _frames(4)


func _world() -> World:
	return _game.get_node_or_null("World") as World


func _result() -> ResultScreen:
	return _game.get_node("Hud/ResultScreen") as ResultScreen


func _retry_button() -> Button:
	return _result().get_node("%RetryButton") as Button


func _title_button() -> Button:
	return _result().get_node("%TitleButton") as Button


func _message_label() -> Label:
	return _game.get_node("Hud/MessageLabel") as Label


func _message() -> String:
	return _message_label().text


func _message_width() -> float:
	return _text_width(_message_label())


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


## 時間の速さに関係なく、画面の時計で seconds 秒待つ（タッチの2回押しの間は、速めても同じ速さで数えるため）。
func _wait_real(seconds: float) -> void:
	await get_tree().create_timer(seconds * Engine.time_scale, true).timeout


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
	GameStart.my_stage_path = ""
	GameStart.opens_my_stages = false
	TouchControls.active = false


func _clean() -> void:
	for file_name: String in DirAccess.get_files_at(FOLDER) if DirAccess.dir_exists_absolute(FOLDER) else PackedStringArray():
		DirAccess.remove_absolute(_path(file_name))
	DirAccess.remove_absolute(FOLDER)
	for path: String in [SAVE_PATH, RECORD_PATH, SETTINGS_PATH]:
		DirAccess.remove_absolute(path)
