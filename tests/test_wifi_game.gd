extends Node
## Wi-Fi の2人のゲームの流れ（NetFlow・NetHostGame・NetGuestGame）の確認用シーン（仕様書 8-1）。
## この機械の中で、ホスト（左）と 2P（右）の本物のゲーム画面を2つ同時に動かし、面の始まり・クリア・ミス・
## GAME OVER・ALL CLEAR・リザルト・やり直しが、両方で同じに進むかを見る。確かめ終わると「出力」に1行で結果を出す。
## 本物のセーブと記録は使わない（確認用のファイルは、終わったら消す）。
## 2つの画面は GameStart と切りかえの幕（ScreenWipe）を1つずつしか持てないので、同じものをいっしょに使う。

const LOCAL: String = "127.0.0.1"
const TEST_PORT: int = NetRoom.PORT + 105
## ホストと 2P の、セーブと記録のファイル。
const SAVE_PATHS: Array[String] = ["user://test_wifi_game_host.cfg", "user://test_wifi_game_guest.cfg"]
const RECORD_PATHS: Array[String] = ["user://test_wifi_game_host_run.cfg", "user://test_wifi_game_guest_run.cfg"]
const HOST: int = 0
const GUEST: int = 1
const WAIT_SECONDS: float = 12.0
const SETTLE_SECONDS: float = 0.3
const SLOW_SECONDS: float = 1.5
## 2P の面だけを止めておく時間（秒）と、動き出したあとの弾の差の上限（弾が進む時間で数える）。
const FREEZE_SECONDS: float = 0.5
const MAX_GAP_SECONDS: float = 0.1
## 本編の外周の壁ぎわの、まわりに何もない所からまっすぐ撃つための、弾の出る場所。
const FREE_SPOT: Vector2 = Vector2(80.0, 48.0)
const TIME_SCALE: float = 2.0

var _sides: Array[SubViewport] = []
var _nets: Array[NetHolder] = []
var _games: Array[NetGame] = [null, null]
var _results: PackedStringArray = PackedStringArray()


## 決めた操作を出す 2P。
class FixedInput extends PlayerInput:
	var next_move: Vector2 = Vector2.ZERO
	var next_fire: bool = false

	func read(_tank: Node2D) -> void:
		move = next_move
		fire_held = next_fire


func _ready() -> void:
	_remove_files()
	Engine.time_scale = TIME_SCALE
	for index: int in 2:
		_make_side(index)
	await get_tree().process_frame
	await _join()
	await _run_checks()
	Engine.time_scale = 1.0
	_remove_files()
	print("Wi-Fi のゲームの流れの確認: ", " / ".join(_results))
	if DisplayServer.get_name() == "headless":
		for game: NetGame in _games:
			game.queue_free()
		await _wait(1.0)
		get_tree().quit()


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _run_checks() -> void:
	await _check_slow_start()
	await _check_intro_input()
	await _check_own_tank()
	await _check_frozen_guest()
	_check_debug_keys()
	await _check_one_dead_and_clear()
	_check_throttle()
	await _check_miss_and_retry()
	await _check_game_over()
	await _check_retry()
	await _check_all_clear()
	_check_files()
	await _check_bad_messages()
	await _check_mismatch()
	await _check_no_answer()


## 2P の画面を開くのがおくれても、ホストは開始表示を始めずに待ち、そろってから同時に始まる。
func _check_slow_start() -> void:
	GameStart.mode = GameStart.Mode.NEW_GAME
	GameStart.stage_number = GameStart.FIRST_STAGE
	GameStart.course = RunRecord.Course.MAIN
	GameStart.difficulty = Difficulty.Level.EASY
	_open(HOST)
	await _wait(NetHostGame.WAIT_NOTICE_SECONDS + SLOW_SECONDS)
	var waited: bool = (_is_phase(HOST, NetGame.Phase.INTRO) and _games[HOST]._phase_timer.is_stopped()
			and not _world(HOST).can_process() and _games[HOST]._hint_label.text == NetHostGame.TEXT_WAIT_GUEST
			and _nets[GUEST].flow.has_start())
	_open(GUEST)
	await _wait_until(func() -> bool: return _games[GUEST]._stage_intro.visible)
	var shown: bool = (_games[HOST]._stage_intro.visible and _games[HOST]._hint_label.text.is_empty()
			and _message(GUEST) == "STAGE 1" and _message(HOST) == "STAGE 1")
	_add("おそい 2P を待つ", waited and shown and _games[GUEST]._difficulty == Difficulty.Level.EASY)


## 開始表示の間に押した「撃つ」は、動き出したときに出ない。
func _check_intro_input() -> void:
	var input: FixedInput = _nets[GUEST].play.reader as FixedInput
	input.next_fire = true
	await _wait(SETTLE_SECONDS)
	input.next_fire = false
	await _wait(SETTLE_SECONDS)
	var was_intro: bool = _is_phase(HOST, NetGame.Phase.INTRO)
	var bullets: Array[int] = [0]
	_world(HOST).child_entered_tree.connect(func(child: Node) -> void: bullets[0] += 1 if child is Bullet else 0)
	var playing: bool = await _wait_playing()
	await _wait(SETTLE_SECONDS)
	_add("開始表示の間の操作", was_intro and playing and bullets[0] == 0 and _world(GUEST).can_process())


## 2P は自分の戦車を動かし、上の列の「地雷」も自分のものを出す。BGM も鳴っている。
func _check_own_tank() -> void:
	var input: FixedInput = _nets[GUEST].play.reader as FixedInput
	var tank: Player = _world(HOST).players[1]
	var before: Vector2 = tank.position
	input.next_move = Vector2.DOWN
	await _wait(SETTLE_SECONDS)
	input.next_move = Vector2.ZERO
	await _wait(SETTLE_SECONDS)
	var moved: bool = before.distance_to(tank.position) > 1.0
	var guest_tank: Player = _world(GUEST).players[1]
	var gap: float = guest_tank.position.distance_to(tank.position)
	tank.try_place_mine()
	await _wait(SETTLE_SECONDS)
	var mines: Array[bool] = [_status(HOST).ends_with("地雷 2"), _status(GUEST).ends_with("地雷 1")]
	_world(HOST).remove_bullets_and_mines()
	_add("自分の戦車", moved and gap <= 1.0 and mines == [true, true] and _games[GUEST]._own_player() == guest_tank
			and _games[GUEST]._bgm._player.playing, "ずれ %.2f px・地雷 %s" % [gap, mines])


## 2P の面だけが止まっている間に出た弾も、動き出したら、ホストの弾と同じ所を飛ぶ。
func _check_frozen_guest() -> void:
	_world(GUEST).process_mode = Node.PROCESS_MODE_DISABLED
	var bullet: Bullet = Tank.BULLET_SCENE.instantiate() as Bullet
	bullet.setup(FREE_SPOT, Vector2.RIGHT, 1)
	_world(HOST).add_child(bullet)
	await _wait(FREEZE_SECONDS)
	_world(GUEST).process_mode = Node.PROCESS_MODE_INHERIT
	await _wait(SETTLE_SECONDS * 0.5)
	var shown: Bullet = null
	for child: Node in _world(GUEST).get_children():
		if child is Bullet:
			shown = child as Bullet
	var gap: float = INF
	if shown != null and is_instance_valid(bullet):
		gap = shown.position.distance_to(bullet.position)
	_world(HOST).remove_bullets_and_mines()
	_add("止まっていた 2P の弾", gap <= Bullet.SPEED * MAX_GAP_SECONDS, "差 %.1f px" % gap)


## 確認用のキー（面の切り替え・無敵）は、どちらでも効かない。
func _check_debug_keys() -> void:
	for game: NetGame in _games:
		for keycode: Key in [KEY_PAGEDOWN, KEY_PAGEUP, KEY_F2] as Array[Key]:
			var key: InputEventKey = InputEventKey.new()
			key.physical_keycode = keycode
			key.pressed = true
			game._unhandled_key_input(key)
	_add("確認用のキー", _both(func(index: int) -> bool:
		return (_games[index]._stage_number == 1 and _is_phase(index, NetGame.Phase.PLAYING)
				and not _games[index]._invincible)))


## 1人だけ撃破されても続き、クリアすると、残機が増えて、両方が次の面へ進む。やられた 2P も復帰する。
func _check_one_dead_and_clear() -> void:
	# 次のクリアが5面目になるようにする。
	_games[HOST]._lives._clears = Lives.CLEARS_PER_BONUS - 1
	_world(HOST).players[1].take_hit()
	await _wait(SETTLE_SECONDS)
	_add("1人だけ撃破", _both(func(index: int) -> bool:
		return _is_phase(index, NetGame.Phase.PLAYING) and _world(index).players.size() == 1)
			and _status(GUEST).ends_with("地雷 0"))
	_destroy_enemies(100)
	await _wait(SETTLE_SECONDS)
	_add("クリアと残機", _both(func(index: int) -> bool:
		return (_message(index) == "CLEAR" and _games[index]._hint_label.text == "残機 +1"
				and _games[index]._lives.count == Lives.START_COUNT + 1 and _world(index).enemies_left == 0
				and not _games[index]._bgm._player.playing)))
	var playing: bool = await _wait_playing()
	_add("次の面", playing and _both(func(index: int) -> bool:
		return (_games[index]._stage_number == 2 and _world(index).players.size() == 2
				and _status(index).contains("残機 4"))))


## 返事の速さがばらついても、戦車の様子や操作を、ENet が自分からへらさない（へらすと、倒した敵が 2P の画面に残る）。
func _check_throttle() -> void:
	_add("様子をへらさない", _both(func(index: int) -> bool:
		var peer: ENetMultiplayerPeer = _nets[index].multiplayer.multiplayer_peer as ENetMultiplayerPeer
		var other: ENetPacketPeer = peer.get_peer(_nets[index].multiplayer.get_peers()[0])
		return (int(other.get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE)) == ENetPacketPeer.PACKET_THROTTLE_SCALE
				and int(other.get_statistic(ENetPacketPeer.PEER_PACKET_THROTTLE_DECELERATION)) == 0)))


## 2人とも撃破されるとミス。同じ面を、倒した敵を外してやり直す。
func _check_miss_and_retry() -> void:
	var enemies: int = _world(HOST).enemies_left
	_destroy_enemies(1)
	await _wait(SETTLE_SECONDS)
	_destroy_players()
	await _wait(SETTLE_SECONDS)
	_add("ミス", _both(func(index: int) -> bool:
		return (_message(index) == "MISS" and _games[index]._lives.count == Lives.START_COUNT
				and not _world(index).can_process() and _world(index).players.is_empty())))
	var playing: bool = await _wait_playing()
	_add("やり直し", playing and enemies > 1 and _both(func(index: int) -> bool:
		return (_games[index]._stage_number == 2 and _world(index).enemies_left == enemies - 1
				and _world(index).players.size() == 2)), "敵 %d → %d" % [enemies, _world(GUEST).enemies_left])


## 残機がなくなると GAME OVER。そのあと、両方に同じ数のリザルトが出て、2P は「やり直す」を選べない。
func _check_game_over() -> void:
	_games[HOST]._lives.count = 1
	_destroy_players()
	await _wait_until(func() -> bool: return _message(GUEST) == ResultScreen.HEADING_GAME_OVER)
	var over: bool = _both(func(index: int) -> bool: return _message(index) == ResultScreen.HEADING_GAME_OVER)
	await _wait_until(func() -> bool: return _games[GUEST]._result_screen.visible)
	_add("GAME OVER", over and _is_same_result(ResultScreen.HEADING_GAME_OVER), _result_text(GUEST))
	var screen: ResultScreen = _games[GUEST]._result_screen
	_add("2P のリザルト", not screen._retry_button.visible and _games[HOST]._result_screen._retry_button.visible
			and screen._run_note_label.text == ResultScreen.WAIT_HOST_TEXT and screen._title_button.visible)


## ホストが「やり直す」を選ぶと、両方がはじめの面から始まる。
func _check_retry() -> void:
	_games[HOST]._result_screen._retry_button.pressed.emit()
	var playing: bool = await _wait_playing()
	_add("やり直す", playing and _both(func(index: int) -> bool:
		return (_games[index]._stage_number == 1 and _games[index]._lives.count == Lives.START_COUNT
				and not _games[index]._result_screen.visible)))


## 最後の面をクリアすると、両方で ALL CLEAR とリザルト。
func _check_all_clear() -> void:
	_games[HOST]._start_stage(_games[HOST]._stage_count)
	await _wait_until(func() -> bool: return _games[GUEST]._stage_number == _games[HOST]._stage_count)
	var playing: bool = await _wait_playing()
	_destroy_enemies(100)
	await _wait(SETTLE_SECONDS)
	var clear: bool = _both(func(index: int) -> bool: return _message(index) == ResultScreen.HEADING_ALL_CLEAR)
	await _wait_until(func() -> bool: return _games[GUEST]._result_screen.visible)
	_add("ALL CLEAR", playing and clear and _is_same_result(ResultScreen.HEADING_ALL_CLEAR), _result_text(GUEST))


## セーブと記録は、ホストの機械にだけ残る。
func _check_files() -> void:
	var save: SaveData = SaveData.new(SAVE_PATHS[HOST])
	save.read()
	var guest_files: Array[bool] = [FileAccess.file_exists(SAVE_PATHS[GUEST]), FileAccess.file_exists(RECORD_PATHS[GUEST])]
	_add("セーブ", save.reached_stage >= 2 and save.cleared_all and FileAccess.file_exists(RECORD_PATHS[HOST])
			and guest_files == [false, false], "ホスト %d 面・2P のファイル %s" % [save.reached_stage, guest_files])


## こわれた知らせ・前の面の知らせ・2P からの勝手な返事では、何も進まない。
func _check_bad_messages() -> void:
	_games[HOST]._result_screen._retry_button.pressed.emit()
	var playing: bool = await _wait_playing()
	var flow: NetFlow = _nets[HOST].flow
	var guest: int = _nets[HOST].room.members[1]
	var step: int = NetFlow.Step.MISS
	_nets[HOST].room.mail.post(guest, NetMail.Topic.STEP, [flow._session - 1, step, PackedInt32Array([1])])
	_nets[HOST].room.mail.post(guest, NetMail.Topic.STEP, [flow._session, step, PackedInt32Array()])
	_nets[HOST].room.mail.post(guest, NetMail.Topic.STEP, [flow._session, step, PackedInt32Array([-1])])
	_nets[HOST].room.mail.post(guest, NetMail.Topic.STEP, [flow._session, 99, PackedInt32Array([1])])
	_nets[HOST].room.mail.post(guest, NetMail.Topic.START,
			[flow._session, PackedInt32Array([0, 1, 1, 3, 0]), PackedInt32Array(), ""])
	_nets[GUEST].room.mail.post(NetRoom.HOST_ID, NetMail.Topic.ANSWER, [flow._session, false])
	await _wait(SETTLE_SECONDS)
	_add("こわれた知らせ", playing and flow.has_guest() and _both(func(index: int) -> bool:
		return _is_phase(index, NetGame.Phase.PLAYING) and _games[index]._stage_number == 1))
	var bad: Array[PackedInt32Array] = [PackedInt32Array([0, 999, 1, 3, 0]), PackedInt32Array([7, 1, 1, 3, 0]),
			PackedInt32Array([0, 1, 9, 3, 0]), PackedInt32Array([0, 1, 1, 0, 0]), PackedInt32Array([0, 1])]
	var refused: bool = NetStart.unpack(1, PackedInt32Array([0, 1, 1, 3, 1]), PackedInt32Array([26, 0]), "") == null
	for rules: PackedInt32Array in bad:
		refused = refused and NetStart.unpack(1, rules, PackedInt32Array(), "") == null
	_add("ない面の決まり", refused)


## 面のファイルがちがうと、両方にわけを出して、部屋を閉じる。
func _check_mismatch() -> void:
	var messages: Array[String] = ["", ""]
	_nets[HOST].flow.guest_lost.connect(func(message: String) -> void: messages[HOST] = message, CONNECT_ONE_SHOT)
	_nets[GUEST].flow.host_lost.connect(func(message: String) -> void: messages[GUEST] += message)
	# 2P の画面が作る面と、しるしの合わない面を始める。
	var flow: NetFlow = _nets[HOST].flow
	var start: NetStart = NetStart.new()
	start.checksum = "ちがう面"
	flow.next_session()
	flow.send_start(start)
	await _wait_until(func() -> bool:
		return not messages[HOST].is_empty() and _nets[GUEST].room.state == NetRoom.State.IDLE)
	await _wait(NetFlow.LEAVE_SECONDS + SETTLE_SECONDS)
	_add("面がちがう", messages == [NetFlow.TEXT_DIFFERENT_STAGE, NetFlow.TEXT_DIFFERENT_STAGE]
			and _nets[HOST].room.state == NetRoom.State.IDLE
			and _both(func(index: int) -> bool:
				return (_games[index]._notice.mode == NetNotice.Mode.LOST and get_tree().paused
						and _games[index]._notice.message() == NetFlow.TEXT_DIFFERENT_STAGE))
			and not _world(GUEST).can_process(),
			str(messages).replace("\n", ""))


## 2P から返事がないまま時間がすぎたら、切れたことにする。「1人でつづける」で、1人の開始表示から始まる。
func _check_no_answer() -> void:
	for game: NetGame in _games:
		game.queue_free()
	await get_tree().process_frame
	get_tree().paused = false
	await _join()
	var messages: Array[String] = [""]
	_nets[HOST].flow.guest_lost.connect(func(message: String) -> void: messages[0] = message, CONNECT_ONE_SHOT)
	_open(HOST)
	await _wait(SETTLE_SECONDS)
	var waiting: bool = _nets[HOST].flow.is_waiting_guest()
	_nets[HOST].flow._ready_left = SETTLE_SECONDS
	await _wait_until(func() -> bool: return _games[HOST]._notice.mode == NetNotice.Mode.LOST)
	var asked: bool = _is_phase(HOST, NetGame.Phase.INTRO) and get_tree().paused
	_games[HOST]._notice.alone_selected.emit()
	await _wait_until(func() -> bool: return _is_phase(HOST, NetGame.Phase.PLAYING))
	_add("返事がない", waiting and asked and _world(HOST).players.size() == 1 and messages[0] == NetFlow.TEXT_GUEST_LEFT and _is_phase(HOST, NetGame.Phase.PLAYING)
			and _nets[HOST].room.state == NetRoom.State.IDLE and _nets[GUEST].room.state == NetRoom.State.IDLE
			and not _nets[GUEST].flow.has_start())
	_open(GUEST)


func _is_same_result(heading: String) -> bool:
	return _both(func(index: int) -> bool:
		return (_games[index]._result_screen.visible and _games[index]._result_screen._heading_label.text == heading
				and _result_text(index) == _result_text(HOST)))


func _result_text(index: int) -> String:
	var screen: ResultScreen = _games[index]._result_screen
	return "%s・%s・%s・%s・%s・%s" % [screen._stage_value.text, screen._kills_value.text, screen._misses_value.text,
			screen._play_time_value.text, screen._total_time_value.text, screen._rank_value.text]


## ホストの敵を count 台まで倒す。
func _destroy_enemies(count: int) -> void:
	for enemy: Enemy in _world(HOST).get_enemies().slice(0, count):
		enemy.take_hit()


func _destroy_players() -> void:
	for player: Player in _world(HOST).players.duplicate():
		player.take_hit()


## 両方が動き出すまで待つ。ホストの敵は、決めたことだけが起きるよう、すぐに止める。
func _wait_playing() -> bool:
	# クリアやミスの表示が終わるまでは、前の面のまま。
	await _wait_until(func() -> bool: return _is_phase(HOST, NetGame.Phase.INTRO))
	await _wait_until(func() -> bool: return _is_phase(HOST, NetGame.Phase.PLAYING))
	for enemy: Enemy in _world(HOST).get_enemies():
		enemy.set_physics_process(false)
	await _wait_until(func() -> bool: return _is_phase(GUEST, NetGame.Phase.PLAYING))
	return _both(func(index: int) -> bool: return _is_phase(index, NetGame.Phase.PLAYING))


func _both(check: Callable) -> bool:
	return bool(check.call(HOST)) and bool(check.call(GUEST))


func _is_phase(index: int, phase: NetGame.Phase) -> bool:
	return _games[index]._phase == phase


func _world(index: int) -> World:
	return _games[index]._world


func _message(index: int) -> String:
	return _games[index]._message_label.text


func _status(index: int) -> String:
	return _games[index]._status_label.text


func _open(index: int) -> void:
	var path: String = NetHolder.HOST_SCENE_PATH if index == HOST else NetHolder.GUEST_SCENE_PATH
	var game: NetGame = (load(path) as PackedScene).instantiate() as NetGame
	game.net = _nets[index]
	game.save_path = SAVE_PATHS[index]
	game.record_path = RECORD_PATHS[index]
	_games[index] = game
	_sides[index].add_child(game)


func _join() -> void:
	_nets[HOST].room.host_room(TEST_PORT)
	_nets[GUEST].room.join_room(LOCAL, TEST_PORT)
	await _wait_until(func() -> bool: return _nets[GUEST].room.state == NetRoom.State.JOINED)


func _make_side(index: int) -> void:
	var container: SubViewportContainer = SubViewportContainer.new()
	container.name = "Side%d" % index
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
	net.play.reader = FixedInput.new()
	side.add_child(net)
	_sides.append(side)
	_nets.append(net)


func _remove_files() -> void:
	for path: String in SAVE_PATHS + RECORD_PATHS:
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
