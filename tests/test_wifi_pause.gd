extends Node
## Wi-Fi の2人の、一時停止と、通信が切れたときの確認用シーン（仕様書 8-1）。
## この機械の中で、ホスト（左）と 2P（右）の本物のゲーム画面を2つ同時に動かし、どちらが止めても両方が止まって、止めた人が
## 動かせるか、どの場面で切れても、止まったままにならずに続けられるかを見る。終わると「出力」に1行で結果を出す。
## 2つの画面は「止めているか」（SceneTree.paused）を1つしか持てないので、2人とも止まる・動くことだけを見る。

const LOCAL: String = "127.0.0.1"
const TEST_PORT: int = NetRoom.PORT + 109
const HOST: int = 0
const GUEST: int = 1
const PATHS: Array[String] = ["user://test_wifi_pause_host.cfg", "user://test_wifi_pause_guest.cfg",
		"user://test_wifi_pause_host_run.cfg", "user://test_wifi_pause_guest_run.cfg"]
const WAIT_SECONDS: float = 12.0
const SETTLE_SECONDS: float = 0.3
const TIME_SCALE: float = 2.0

var _sides: Array[SubViewport] = []
var _nets: Array[NetHolder] = []
var _games: Array[NetGame] = [null, null]
var _results: PackedStringArray = PackedStringArray()


func _ready() -> void:
	# 止めている間も確かめ続ける（2つの画面は、いつもどおり止まるようにする）。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_remove_files()
	Engine.time_scale = TIME_SCALE
	for index: int in 2:
		_make_side(index)
	await get_tree().process_frame
	await _check_pause()
	await _check_leave()
	await _check_pause_while_waiting()
	await _check_guest_lost()
	await _check_first_dead()
	await _check_all_but_extra()
	await _check_guest_lost_result()
	await _check_host_lost()
	await _close_games()
	Engine.time_scale = 1.0
	_remove_files()
	print("Wi-Fi の一時停止と切断の確認: ", " / ".join(_results))
	if DisplayServer.get_name() == "headless":
		await _wait(1.0)
		get_tree().quit()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	get_tree().paused = false


## どちらが止めても両方が止まり、止めた人だけが動かせる。同時に押したら、ホストに先に届いたほうになる。
func _check_pause() -> void:
	await _start_games()
	for index: int in [HOST, GUEST] as Array[int]:
		_games[index]._pause()
		await _wait(SETTLE_SECONDS)
		var shown: bool = _is_paused_by(index)
		_games[1 - index]._pause()
		_games[1 - index]._resume()
		await _wait(SETTLE_SECONDS)
		var stays: bool = _is_paused_by(index)
		_games[index]._pause_menu.resume_selected.emit()
		await _wait(SETTLE_SECONDS)
		_add("%dP が止める" % (index + 1), shown and stays and _is_running())
	_games[GUEST]._pause()
	_games[HOST]._pause()
	await _wait(SETTLE_SECONDS)
	var host_first: bool = _is_paused_by(HOST)
	_games[HOST]._resume()
	await _wait(SETTLE_SECONDS)
	_add("同時に止める", host_first and _is_running())
	# 前の面の知らせや、いない番号の人が止めたという知らせでは、止まらない。
	_nets[HOST].flow._take_step.rpc_id(_nets[HOST].room.members[1], 0, 0, PackedInt32Array())
	_nets[HOST].pause._take_holders.rpc_id(_nets[HOST].room.members[1], 99)
	_nets[HOST].pause._take_holders.rpc_id(_nets[HOST].room.members[1], -1)
	await _wait(SETTLE_SECONDS)
	_add("こわれた知らせ", _is_running())


## アプリを離れると止まり、相手が先に動かしても、もどって「つづける」を押すまでは動かない。
func _check_leave() -> void:
	var ok: bool = true
	for index: int in [HOST, GUEST] as Array[int]:
		_games[1 - index]._pause()
		await _wait(SETTLE_SECONDS)
		for node: Node in [_games[index], _nets[index].away] as Array[Node]:
			node.notification(NOTIFICATION_APPLICATION_PAUSED)
		await _wait(SETTLE_SECONDS)
		var both: bool = (_games[HOST]._pause_menu.visible and _games[GUEST]._pause_menu.visible
				and _nets[HOST].away.is_anyone_away() and _nets[GUEST].away.is_anyone_away())
		_games[1 - index]._resume()
		await _wait(SETTLE_SECONDS)
		both = both and _is_paused_by(index)
		_nets[index].away.notification(NOTIFICATION_APPLICATION_RESUMED)
		_games[index]._resume()
		await _wait(SETTLE_SECONDS)
		ok = ok and both and _is_running() and not _nets[1 - index].away.is_anyone_away()
	_add("アプリを離れる", ok)


## 2P の用意を待っている間に止めても、待つ時間は数えず、動かせば始まる。
func _check_pause_while_waiting() -> void:
	await _close_games()
	await _join()
	_open(HOST)
	await _wait(SETTLE_SECONDS)
	_games[HOST]._pause()
	await _wait(SETTLE_SECONDS)
	var left: float = _nets[HOST].flow._ready_left
	await _wait(SETTLE_SECONDS)
	var held: bool = left > 0.0 and is_equal_approx(left, _nets[HOST].flow._ready_left)
	_open(GUEST)
	await _wait(SETTLE_SECONDS)
	var paused: bool = _is_paused_by(HOST)
	_games[HOST]._resume()
	_add("用意の間に止める", held and paused and await _wait_playing())


## どの場面で 2P が切れても、お知らせが出て止まり、「1人でつづける」で先へ進める。次の面は1人の面になる。
func _check_guest_lost() -> void:
	for scene: String in ["開始表示", "戦い", "クリア", "ミス", "1P の一時停止", "2P の一時停止", "切りかえ"] as Array[String]:
		await _start_games(scene != "開始表示")
		var enemies: int = _world(HOST).enemies_left
		match scene:
			"クリア", "切りかえ":
				_destroy_enemies(100)
			"ミス":
				for player: Player in _world(HOST).players.duplicate():
					player.take_hit()
			"1P の一時停止":
				_games[HOST]._pause()
			"2P の一時停止":
				_games[GUEST]._pause()
		await _wait(SETTLE_SECONDS)
		if scene == "切りかえ":
			await _wait_until(func() -> bool: return is_instance_valid(ScreenWipe._current))
		await _drop_guest()
		var shown: bool = (_notice(HOST).mode == NetNotice.Mode.LOST and get_tree().paused
				and _notice(HOST).message() == NetFlow.TEXT_GUEST_LEFT and _notice(HOST)._alone_button.visible
				and not _games[HOST]._pause_menu.visible and _nets[HOST].room.state == NetRoom.State.IDLE)
		_notice(HOST)._alone_button.pressed.emit()
		var going: bool = not get_tree().paused and not _notice(HOST).visible
		var next_stage: bool = scene == "クリア" or scene == "切りかえ"
		await _wait_until(func() -> bool:
			return _is_phase(HOST, NetGame.Phase.PLAYING) and (not next_stage or _games[HOST]._stage_number == 2))
		# 敵の数は、いまの面のとちゅうなら変わらず、次の面なら1人の面の数になる。
		var expected: int = _count_enemies(2) if next_stage and scene != "切りかえ" else enemies
		if scene == "切りかえ":
			expected = _world(HOST).enemies_left
		_games[HOST]._pause()
		var pauses: bool = _games[HOST]._pause_menu.visible and get_tree().paused
		_games[HOST]._resume()
		_add("切れる・" + scene, shown and going and pauses and not get_tree().paused
				and _world(HOST).players.size() == 1 and _world(HOST).player.player_number == 1
				and _world(HOST).enemies_left == expected,
				"敵 %d 台" % _world(HOST).enemies_left)


## 1P がもう撃破されているときに切れたら、残機を減らさずに、残りの敵でやり直す。
func _check_first_dead() -> void:
	await _start_games()
	var enemies: int = _world(HOST).enemies_left
	var lives: int = _games[HOST]._lives.count
	_world(HOST).players[0].take_hit()
	_destroy_enemies(1)
	await _wait(SETTLE_SECONDS)
	await _drop_guest()
	_notice(HOST)._alone_button.pressed.emit()
	await _wait_until(func() -> bool: return _is_phase(HOST, NetGame.Phase.INTRO))
	await _wait_until(func() -> bool: return _is_phase(HOST, NetGame.Phase.PLAYING))
	_add("1P がいないとき", _world(HOST).players.size() == 1 and _games[HOST]._lives.count == lives
			and _world(HOST).enemies_left == enemies - 1 and _games[HOST]._stats.misses == 0)


## 2人のときに足した敵だけが残った面でミスしても、その敵がいる面をやり直す（敵のいない面にならない）。
func _check_all_but_extra() -> void:
	await _start_games()
	_destroy_enemies(_world(HOST).enemies_left - 1)
	await _drop_guest()
	_notice(HOST)._alone_button.pressed.emit()
	_world(HOST).player.take_hit()
	await _wait_until(func() -> bool: return _is_phase(HOST, NetGame.Phase.INTRO))
	await _wait_until(func() -> bool: return _is_phase(HOST, NetGame.Phase.PLAYING))
	var retried: bool = _world(HOST).enemies_left == 1 and _games[HOST]._stage_number == 1
	_destroy_enemies(1)
	await _wait_until(func() -> bool: return _is_phase(HOST, NetGame.Phase.PLAYING) and _games[HOST]._stage_number == 2)
	_add("足した敵だけ残る", retried and _world(HOST).enemies_left == _count_enemies(2))


## リザルトの間に 2P が抜けたら、止めずにお知らせだけを出し、「やり直す」は1人で始まる。
func _check_guest_lost_result() -> void:
	await _start_games()
	_games[HOST]._lives.count = 1
	for player: Player in _world(HOST).players.duplicate():
		player.take_hit()
	await _wait_until(func() -> bool: return _games[GUEST]._result_screen.visible)
	await _drop_guest()
	var screen: ResultScreen = _games[HOST]._result_screen
	var told: bool = (screen.visible and screen._run_note_label.text.contains(NetHostGame.TEXT_RESULT_NOTE)
			and not _notice(HOST).visible and not get_tree().paused)
	screen._retry_button.pressed.emit()
	await _wait_until(func() -> bool: return _is_phase(HOST, NetGame.Phase.PLAYING))
	_add("切れる・リザルト", told and _world(HOST).players.size() == 1 and _world(HOST).enemies_left == _count_enemies(1))


## どの場面でホストが切れても、2P は止まって、わけと「タイトルへ」が出る。
func _check_host_lost() -> void:
	for scene: String in ["用意", "開始表示", "戦い", "クリア", "一時停止", "リザルト"] as Array[String]:
		if scene == "用意":
			# 2P の画面が開く前に、もう切れていた。
			await _close_games()
			await _join()
		else:
			await _start_games(scene != "開始表示")
		match scene:
			"クリア":
				_destroy_enemies(100)
			"一時停止":
				_games[GUEST]._pause()
			"リザルト":
				_games[HOST]._lives.count = 1
				for player: Player in _world(HOST).players.duplicate():
					player.take_hit()
				await _wait_until(func() -> bool: return _games[GUEST]._result_screen.visible)
		await _wait(SETTLE_SECONDS)
		if _games[HOST] != null:
			# 2つの画面が同じ「止めているか」を使うので、ホストの画面を先に片づける。
			_games[HOST].queue_free()
			_games[HOST] = null
		_nets[HOST].room.leave()
		await _wait_until(func() -> bool: return _nets[GUEST].room.state == NetRoom.State.IDLE)
		if scene == "用意":
			_open(GUEST)
		await _wait(SETTLE_SECONDS)
		var ok: bool = _nets[GUEST].room.state == NetRoom.State.IDLE
		if scene == "リザルト":
			var screen: ResultScreen = _games[GUEST]._result_screen
			ok = (ok and screen._run_note_label.text.contains(NetRoom.TEXT_HOST_LEFT) and screen._title_button.visible
					and not get_tree().paused)
		else:
			ok = (ok and _notice(GUEST).mode == NetNotice.Mode.LOST and get_tree().paused
					and _notice(GUEST).message() == NetRoom.TEXT_HOST_LEFT and _notice(GUEST)._title_button.visible
					and not _notice(GUEST)._alone_button.visible and not _games[GUEST]._pause_menu.visible)
		_add("ホストが切れる・" + scene, ok)


## index の人が止めていて、相手にはお知らせが出ている。
func _is_paused_by(index: int) -> bool:
	var other: int = 1 - index
	return (get_tree().paused and _games[index]._pause_menu.visible and not _notice(index).visible
			and not _games[other]._pause_menu.visible and _notice(other).mode == NetNotice.Mode.PAUSE
			and _notice(other).message() == NetNotice.TEXT_PAUSE % (index + 1)
			and not _notice(other)._alone_button.visible)


func _is_running() -> bool:
	return (not get_tree().paused and not _games[HOST]._pause_menu.visible and not _games[GUEST]._pause_menu.visible
			and not _notice(HOST).visible and not _notice(GUEST).visible)


## 本編の stage_number 面を1人で遊ぶときの敵の数。
func _count_enemies(stage_number: int) -> int:
	return StageLoader.load_stage(CourseStages.stage_path(RunRecord.Course.MAIN, stage_number),
			Difficulty.Level.EASY).enemy_types.size()


func _destroy_enemies(count: int) -> void:
	for enemy: Enemy in _world(HOST).get_enemies().slice(0, count):
		enemy.take_hit()


## 2P の機械が、急にいなくなる。
func _drop_guest() -> void:
	_nets[GUEST].room.leave()
	_games[GUEST].queue_free()
	_games[GUEST] = null
	await _wait_until(func() -> bool: return _nets[HOST].room.state == NetRoom.State.IDLE)
	await _wait(SETTLE_SECONDS)


## 1 面から2人で始める。playing なら動き出すまで、そうでなければ開始表示まで進める。
func _start_games(playing: bool = true) -> void:
	await _close_games()
	await _join()
	_open(HOST)
	_open(GUEST)
	await _wait_until(func() -> bool: return _games[GUEST]._stage_intro.visible)
	if playing:
		await _wait_playing()


func _wait_playing() -> bool:
	await _wait_until(func() -> bool: return _is_phase(HOST, NetGame.Phase.PLAYING))
	for enemy: Enemy in _world(HOST).get_enemies():
		enemy.set_physics_process(false)
	await _wait_until(func() -> bool: return _is_phase(GUEST, NetGame.Phase.PLAYING))
	return _is_phase(HOST, NetGame.Phase.PLAYING) and _is_phase(GUEST, NetGame.Phase.PLAYING)


func _close_games() -> void:
	for index: int in 2:
		if _games[index] != null:
			_games[index].queue_free()
			_games[index] = null
		_nets[index].close()
	get_tree().paused = false
	await _wait_until(func() -> bool: return not is_instance_valid(ScreenWipe._current))
	await _wait(SETTLE_SECONDS)
	get_tree().paused = false


func _is_phase(index: int, phase: NetGame.Phase) -> bool:
	return _games[index]._phase == phase


func _world(index: int) -> World:
	return _games[index]._world


func _notice(index: int) -> NetNotice:
	return _games[index]._notice


func _open(index: int) -> void:
	GameStart.mode = GameStart.Mode.NEW_GAME
	GameStart.stage_number = GameStart.FIRST_STAGE
	GameStart.course = RunRecord.Course.MAIN
	GameStart.difficulty = Difficulty.Level.EASY
	var path: String = NetHolder.HOST_SCENE_PATH if index == HOST else NetHolder.GUEST_SCENE_PATH
	var game: NetGame = (load(path) as PackedScene).instantiate() as NetGame
	game.net = _nets[index]
	game.save_path = PATHS[index]
	game.record_path = PATHS[index + 2]
	_games[index] = game
	_sides[index].add_child(game)


func _join() -> void:
	_nets[HOST].room.host_room(TEST_PORT)
	_nets[GUEST].room.join_room(LOCAL, TEST_PORT)
	await _wait_until(func() -> bool: return _nets[GUEST].room.state == NetRoom.State.JOINED)


func _make_side(index: int) -> void:
	var container: SubViewportContainer = SubViewportContainer.new()
	container.name = "Side%d" % index
	container.process_mode = Node.PROCESS_MODE_PAUSABLE
	container.stretch = true
	container.position = Vector2(416.0 * index, 0.0)
	container.size = Vector2(416.0, 288.0)
	add_child(container)
	var side: SubViewport = SubViewport.new()
	side.name = "Game"
	side.world_2d = World2D.new()
	side.size_2d_override = Vector2i(832, 576)
	side.size_2d_override_stretch = true
	container.add_child(side)
	get_tree().set_multiplayer(MultiplayerAPI.create_default_interface(), side.get_path())
	var net: NetHolder = NetHolder.new()
	net.room.bind_address = LOCAL
	side.add_child(net)
	_sides.append(side)
	_nets.append(net)


func _remove_files() -> void:
	for path: String in PATHS:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## 通信は本物の時間で進むので、フレームの数でなく時計で待つ。
func _wait_until(condition: Callable) -> void:
	var limit: int = Time.get_ticks_msec() + int(WAIT_SECONDS * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < limit:
		await get_tree().process_frame


func _add(label: String, ok: bool, note: String = "") -> void:
	_results.append("%s %s%s" % [label, "OK" if ok else "NG", "" if note.is_empty() else "（%s）" % note])
