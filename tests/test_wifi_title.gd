extends Node
## 「Wi-Fi で2人」を、本物のタイトルからゲームまで通して確かめるシーン（仕様書 8-1）。
## 人数の画面 → 部屋の画面 → 難易度 → ゲーム → タイトル、と本物の画面の切りかえで進む。相手の機械のかわりは、
## この機械の中（127.0.0.1）の、もう1つの枝（Peer）で動かす。終わると「出力」に1行で結果を出す。
## 画面を切りかえても消えないよう、はじめに自分を root の下へ移す。
## 本物のセーブ・記録・設定は使わない（出てきた画面に、_ready の前に確認用のファイルを入れる）。

const LOCAL: String = "127.0.0.1"
const TEST_PORT: int = NetRoom.PORT + 111
const TITLE_PATH: String = "res://scenes/ui/title.tscn"
const SAVE_PATH: String = "user://test_wifi_title_save.cfg"
const RECORD_PATH: String = "user://test_wifi_title_run.cfg"
const SETTINGS_PATH: String = "user://test_wifi_title_settings.cfg"
const PEER_PATH: String = "user://test_wifi_title_peer.cfg"
const SAVED_STAGE: int = 4
## 本編にない面の番号。
const MISSING_STAGE: int = 999
const WAIT_SECONDS: float = 12.0
const SETTLE_SECONDS: float = 0.4

var _side: SubViewport = null
var _peer: NetHolder = null
var _peer_game: NetGame = null
var _results: PackedStringArray = PackedStringArray()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_remove_files()
	get_tree().node_added.connect(_on_node_added)
	_move_to_root.call_deferred()


func _move_to_root() -> void:
	reparent(get_tree().root)
	get_tree().current_scene = null
	_make_peer()
	_net().room.bind_address = LOCAL
	_net().finder.bind_address = LOCAL
	await _wait(SETTLE_SECONDS)
	await _run_checks()
	_remove_files()
	print("タイトルから Wi-Fi の2人の確認: ", " / ".join(_results))
	if DisplayServer.get_name() == "headless":
		get_tree().quit()


func _run_checks() -> void:
	await _open_title()
	await _check_buttons()
	await _check_host_lobby()
	await _check_host_game()
	await _check_guest_game()
	await _check_refused_start()
	await _check_left_while_opening()
	await _check_continue()


## 「Wi-Fi で2人」は、PC でもタッチでも出て、ブラウザ版では出ない。「もどる」で、1つずつタイトルまでもどる。
func _check_buttons() -> void:
	_title()._start_button.pressed.emit()
	var select: PlayerSelect = _title()._player_select
	var pc: bool = select.visible and select._wifi_button.is_visible_in_tree()
	select._back_button.pressed.emit()
	TouchControls.active = true
	await _wait(SETTLE_SECONDS)
	_title()._start_button.pressed.emit()
	var solo: bool = Input.get_connected_joypads().is_empty()
	var touch: bool = (select.visible and select._wifi_button.visible
			and select._count_buttons[2].visible != solo)
	# 出したままマウスに持ちかえると、2人からのボタンも出る。
	TouchControls.active = false
	await _wait(SETTLE_SECONDS)
	touch = touch and select._count_buttons[2].is_visible_in_tree()
	select._back()
	TouchControls.active = true
	await _wait(SETTLE_SECONDS)
	PlayerSelect.wifi_available = false
	_title()._start_button.pressed.emit()
	# ブラウザ版のスマホは、これまでどおり人数の画面を出さない。
	var web: bool = not select._wifi_button.is_visible_in_tree() and select.visible != solo
	_title()._difficulty_select.hide()
	select.hide()
	TouchControls.active = false
	await _wait(SETTLE_SECONDS)
	# PC のブラウザでは、人数の画面は出て、「Wi-Fi で2人」だけがない。
	_title()._start_button.pressed.emit()
	web = web and select.visible and select._count_buttons[2].visible and not select._wifi_button.visible
	select._back_button.pressed.emit()
	PlayerSelect.wifi_available = true
	_add("ボタン", pc and touch and web)
	_open_lobby()
	var lobby: WifiLobby = _title()._wifi.lobby
	var opened: bool = lobby.visible and not select.visible and not lobby._continue_button.visible
	lobby.back()
	_add("もどる", opened and not lobby.visible and select.visible)
	select._back()


## ホスト: 2P が入ると「はじめる」が押せる。難易度の「もどる」では部屋が残り、2P が出たら部屋の画面にもどる。
func _check_host_lobby() -> void:
	var lobby: WifiLobby = _make_room()
	var alone: bool = lobby._start_button.disabled
	await _join_peer()
	var ready_to_start: bool = not lobby._start_button.disabled and lobby._start_button.has_focus()
	lobby._start_button.pressed.emit()
	var level: DifficultySelect = _title()._difficulty_select
	var asked: bool = level.visible and not lobby.visible
	level._back_button.pressed.emit()
	var kept: bool = lobby.visible and _net().room.is_full() and not lobby._start_button.disabled
	lobby._start_button.pressed.emit()
	_peer.room.leave()
	await _wait_until(func() -> bool: return not level.visible)
	_add("部屋と難易度", alone and ready_to_start and asked and kept and lobby.visible
			and lobby._info.text.contains(TitleWifi.TEXT_GUEST_LEFT) and lobby._start_button.disabled
			and _net().room.state == NetRoom.State.HOSTING)


## ホスト: 難易度をえらぶと両方のゲームが始まる。一時停止から「タイトルへ」で、部屋が終わり、相手にもわけが出る。
func _check_host_game() -> void:
	await _join_peer()
	_title()._wifi.lobby._start_button.pressed.emit()
	_title()._difficulty_select._level_buttons[Difficulty.Level.EASY].pressed.emit()
	await _wait_until(func() -> bool: return _peer.flow.has_start())
	_open_peer(NetHolder.GUEST_SCENE_PATH)
	await _wait_until(func() -> bool: return _game() != null and _game()._phase == NetGame.Phase.PLAYING)
	var playing: bool = (_game() is NetHostGame and _game()._difficulty == Difficulty.Level.EASY
			and _game()._world.players.size() == 2)
	await _wait_until(func() -> bool: return _peer_game._phase == NetGame.Phase.PLAYING)
	_add("ホストで始める", playing and _peer_game._phase == NetGame.Phase.PLAYING
			and GameStart.mode == GameStart.Mode.NEW_GAME)
	_game()._pause()
	await _wait(SETTLE_SECONDS)
	_game()._pause_menu.title_selected.emit()
	await _wait_until(func() -> bool: return _peer_game._notice.mode == NetNotice.Mode.LOST)
	var told: bool = _peer_game._notice.message() == NetRoom.TEXT_HOST_LEFT
	_close_peer()
	_add("ホストがやめる", told and await _is_clean_title())


## 参加する側: ホストが始めると、部屋の画面からゲームへ移る。ホストが切れたら、お知らせの「タイトルへ」でもどる。
func _check_guest_game() -> void:
	_remove_files()
	var lobby: WifiLobby = await _enter_peer_room()
	var joined: bool = lobby.page == WifiLobby.Page.GUEST
	_open_peer(NetHolder.HOST_SCENE_PATH)
	# 本物の2台では、相手のゲームが、こちらの人数を変えることはない。
	GameStart.player_count = GameStart.MIN_PLAYERS
	await _wait_until(func() -> bool: return _game() != null and _game()._phase == NetGame.Phase.PLAYING)
	_add("参加して始める", joined and _game() is NetGuestGame and _game()._own_player().player_number == 2)
	_close_peer()
	_peer.room.leave()
	await _wait_until(func() -> bool: return _game()._notice.mode == NetNotice.Mode.LOST)
	var told: bool = get_tree().paused and _game()._notice.message() == NetRoom.TEXT_HOST_LEFT
	_game()._notice._title_button.pressed.emit()
	_add("ホストが切れてもどる", told and await _is_clean_title() and not FileAccess.file_exists(SAVE_PATH)
			and not FileAccess.file_exists(RECORD_PATH))


## 参加する側: ホストの始めた面がこちらにないときは、部屋の画面にわけを出したままにする（すぐあとに部屋が閉じても、
## 「切れました」で上書きしない）。そのあと入った部屋が切れたら、ふつうに「切れました」を出す。
func _check_refused_start() -> void:
	var lobby: WifiLobby = await _enter_peer_room()
	var start: NetStart = NetStart.new()
	start.stage_number = MISSING_STAGE
	_peer.flow.next_session()
	_peer.flow.send_start(start)
	await _wait_until(func() -> bool: return _net().room.state == NetRoom.State.IDLE)
	await _wait(SETTLE_SECONDS)
	var told: bool = lobby.page == WifiLobby.Page.CHOOSE and lobby._info.text == NetFlow.TEXT_DIFFERENT_STAGE
	lobby.back()
	_title()._player_select._back()
	lobby = await _enter_peer_room()
	_peer.room.leave()
	await _wait_until(func() -> bool: return lobby.page == WifiLobby.Page.CHOOSE)
	_add("ない面で始まる", told and lobby._info.text == NetRoom.TEXT_HOST_LEFT)
	lobby.back()
	_title()._player_select._back()


func _enter_peer_room() -> WifiLobby:
	_peer.room.host_room(TEST_PORT)
	_open_lobby()
	var lobby: WifiLobby = _title()._wifi.lobby
	lobby._search_button.pressed.emit()
	lobby._join(LOCAL)
	await _wait_until(func() -> bool: return lobby.page == WifiLobby.Page.GUEST)
	return lobby


## ホスト: ゲームの画面に切りかえている間に 2P がいなくなっても、わけを出して、そこからタイトルへもどれる。
func _check_left_while_opening() -> void:
	_make_room()
	await _join_peer()
	_title()._wifi.lobby._start_button.pressed.emit()
	_title()._difficulty_select._level_buttons[Difficulty.Level.EASY].pressed.emit()
	_peer.room.leave()
	await _wait_until(func() -> bool: return _game() != null and _game()._notice.mode == NetNotice.Mode.LOST)
	var told: bool = _game()._notice._alone_button.visible and _game()._notice.message() == NetFlow.TEXT_GUEST_LEFT
	await _wait_until(func() -> bool: return not is_instance_valid(ScreenWipe._current))
	_game()._notice._title_button.pressed.emit()
	_add("切りかえの間に切れる", told and await _is_clean_title())


## ホスト: 部屋の画面の「つづきから」で、セーブの面から、セーブの難易度で2人で始まる。1人の「つづきから」は変わらない。
func _check_continue() -> void:
	var save: SaveData = SaveData.new(SAVE_PATH)
	save.record_reached(SAVED_STAGE, Difficulty.Level.HARD)
	await _open_title()
	var lobby: WifiLobby = _make_room()
	var shown: bool = lobby._continue_button.visible and lobby._continue_button.disabled
	await _join_peer()
	lobby._continue_button.pressed.emit()
	await _wait_until(func() -> bool: return _peer.flow.has_start())
	_open_peer(NetHolder.GUEST_SCENE_PATH)
	await _wait_until(func() -> bool: return _peer_game._phase == NetGame.Phase.PLAYING)
	_add("つづきから", shown and _both_on(SAVED_STAGE, Difficulty.Level.HARD))
	_close_peer()
	_game()._on_title_selected()
	await _is_clean_title()


func _both_on(stage_number: int, level: Difficulty.Level) -> bool:
	for game: NetGame in [_game(), _peer_game] as Array[NetGame]:
		if (game == null or game._stage_number != stage_number or game._difficulty != level
				or game._world.players.size() != 2):
			return false
	return true


## タイトルにもどって、部屋も一時停止も残っていないか。
func _is_clean_title() -> bool:
	await _wait_until(func() -> bool: return _title() != null and not is_instance_valid(ScreenWipe._current))
	return (_title() != null and not get_tree().paused and _net().room.state == NetRoom.State.IDLE
			and GameStart.player_count == GameStart.MIN_PLAYERS)


func _open_title() -> void:
	get_tree().change_scene_to_file(TITLE_PATH)
	await get_tree().scene_changed
	await _wait(SETTLE_SECONDS)


func _open_lobby() -> void:
	_title()._start_button.pressed.emit()
	_title()._player_select._wifi_button.pressed.emit()
	_title()._wifi.lobby.port = TEST_PORT


func _make_room() -> WifiLobby:
	_open_lobby()
	_title()._wifi.lobby._make_button.pressed.emit()
	return _title()._wifi.lobby


func _join_peer() -> void:
	_peer.room.join_room(LOCAL, TEST_PORT)
	await _wait_until(func() -> bool: return _peer.room.state == NetRoom.State.JOINED)


func _open_peer(scene_path: String) -> void:
	# 本物の2台とちがって GameStart を1つしか持てないので、始め方はホスト側のものをそのまま使う。
	_peer_game = (load(scene_path) as PackedScene).instantiate() as NetGame
	_peer_game.net = _peer
	_peer_game.save_path = PEER_PATH
	_peer_game.record_path = PEER_PATH
	_side.add_child(_peer_game)


func _close_peer() -> void:
	var count: int = GameStart.player_count
	_side.remove_child(_peer_game)
	GameStart.player_count = count
	_peer_game.queue_free()
	_peer_game = null
	get_tree().paused = false


func _title() -> Title:
	return get_tree().current_scene as Title


func _game() -> NetGame:
	return get_tree().current_scene as NetGame


func _net() -> NetHolder:
	return NetHolder.install(get_tree())


## 出てきた画面に、_ready の前に確認用のファイルを入れる。
func _on_node_added(node: Node) -> void:
	if node is Title:
		(node as Title).save_path = SAVE_PATH
		(node as Title).record_path = RECORD_PATH
		(node as Title).settings_path = SETTINGS_PATH
	elif node is NetGame and node != _peer_game:
		(node as NetGame).save_path = SAVE_PATH
		(node as NetGame).record_path = RECORD_PATH
	elif node is PauseMenu:
		(node as PauseMenu).settings_path = SETTINGS_PATH


func _make_peer() -> void:
	_side = SubViewport.new()
	_side.name = "Peer"
	_side.process_mode = Node.PROCESS_MODE_PAUSABLE
	_side.world_2d = World2D.new()
	_side.size = Vector2i(832, 576)
	add_child(_side)
	get_tree().set_multiplayer(MultiplayerAPI.create_default_interface(), _side.get_path())
	_peer = NetHolder.new()
	_peer.room.bind_address = LOCAL
	_side.add_child(_peer)


func _remove_files() -> void:
	for path: String in [SAVE_PATH, RECORD_PATH, SETTINGS_PATH, PEER_PATH] as Array[String]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## 通信は本物の時間で進むので、フレームの数でなく時計で待つ。
func _wait_until(condition: Callable) -> void:
	var limit: int = Time.get_ticks_msec() + int(WAIT_SECONDS * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < limit:
		await get_tree().process_frame


func _add(label: String, ok: bool) -> void:
	_results.append("%s %s" % [label, "OK" if ok else "NG"])
