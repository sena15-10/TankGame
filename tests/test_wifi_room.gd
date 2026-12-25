extends Node
## Wi-Fi の部屋（NetRoom・NetFinder・WifiLobby）の確認用シーン（仕様書 8-1）。
## はじめに、この機械の中だけ（127.0.0.1）で部屋を作り、入る・いっぱい・出る・版ちがい・ホストが終わる・部屋さがしを
## 自動で確かめる。終わると部屋の画面を出すので、2台で F6 で動かせば、本物の Wi-Fi でもつながるか試せる。
## 1つの機械で何人分も動かすため、枝（A・B・C）ごとに別の MultiplayerAPI を使う。

const LOCAL: String = "127.0.0.1"
## 遊んでいるゲームとぶつからない番号。
const TEST_PORT: int = NetRoom.PORT + 100
const FINDER_PORT: int = NetRoom.PORT + 101
const WAIT_SECONDS: float = 4.0

var _messages: Dictionary[NetRoom, String] = {}


func _ready() -> void:
	var host: NetRoom = _make_room("A")
	var guest: NetRoom = _make_room("B")
	var third: NetRoom = _make_room("C")
	var results: PackedStringArray = PackedStringArray()

	host.host_room(TEST_PORT)
	guest.join_room(LOCAL, TEST_PORT)
	await _wait_until(func() -> bool: return guest.state == NetRoom.State.JOINED)
	results.append(_result("入る", host.members.size() == 2 and guest.members == host.members
			and host.my_number() == 1 and guest.my_number() == 2))

	third.join_room(LOCAL, TEST_PORT)
	await _wait_until(func() -> bool: return _messages.has(third))
	results.append(_result("いっぱい", _messages.get(third, "") == NetRoom.TEXT_FULL
			and host.members.size() == 2 and guest.state == NetRoom.State.JOINED))

	guest.leave()
	await _wait_until(func() -> bool: return host.members.size() == 1)
	results.append(_result("出る", host.members.size() == 1 and not _messages.has(guest)))

	# 版のちがう相手のまね: つながったあとに言う版だけを変える。
	third.multiplayer.connected_to_server.disconnect(third._on_connected)
	third.multiplayer.connected_to_server.connect(func() -> void:
		third._say_hello.rpc_id(NetRoom.HOST_ID, NetRoom.NET_VERSION + 1))
	_messages.clear()
	third.join_room(LOCAL, TEST_PORT)
	await _wait_until(func() -> bool: return _messages.has(third))
	results.append(_result("版ちがい", _messages.get(third, "") == NetRoom.TEXT_VERSION and host.members.size() == 1))
	results.append(_result("言い続ける相手", await _check_stubborn(third)))

	guest.join_room(LOCAL, TEST_PORT)
	await _wait_until(func() -> bool: return guest.state == NetRoom.State.JOINED)
	var rejoined: bool = guest.state == NetRoom.State.JOINED
	host.leave()
	await _wait_until(func() -> bool: return _messages.has(guest))
	results.append(_result("ホストが終わる", rejoined and _messages.get(guest, "") == NetRoom.TEXT_HOST_LEFT
			and guest.members.is_empty()))

	results.append(_result("部屋さがし", await _check_finder()))
	results.append(_result("画面", await _check_lobby()))
	print("Wi-Fi の部屋の確認: ", " / ".join(results))
	# 画面のない自動の確認では、ここで終わる（通信は本物の時間で進むので、フレーム数では終わりを決められない）。
	if DisplayServer.get_name() == "headless":
		get_tree().quit()


func _check_finder() -> bool:
	var answerer: NetFinder = NetFinder.new()
	var searcher: NetFinder = NetFinder.new()
	for finder: NetFinder in [answerer, searcher] as Array[NetFinder]:
		finder.bind_address = LOCAL
		add_child(finder)
	searcher.targets = [LOCAL]
	var started: bool = answerer.start_answering(FINDER_PORT)
	searcher.start_searching(FINDER_PORT)
	await _wait_until(func() -> bool: return searcher.rooms.has(LOCAL))
	var found: bool = searcher.rooms.has(LOCAL)
	# 部屋がなくなったら、一覧からも消える。
	answerer.stop()
	await _wait_until(func() -> bool: return searcher.rooms.is_empty())
	var forgotten: bool = searcher.rooms.is_empty()
	answerer.queue_free()
	searcher.queue_free()
	return started and found and forgotten


## 画面は、この機械の中だけで部屋を作り、「はじめる」が2人そろうまで押せないことを見る。
func _check_lobby() -> bool:
	var room: NetRoom = _make_room("Lobby")
	var finder: NetFinder = NetFinder.new()
	finder.bind_address = LOCAL
	room.get_parent().add_child(finder)
	var lobby: WifiLobby = WifiLobby.new(room, finder)
	# 横長の画面やスマホでも試せるよう、ゲームの画面の箱に合わせてもらえる所（CanvasLayer のすぐ下）に置く。
	WideFrame.install(get_tree())
	TouchControls.install(get_tree())
	TouchTexts.install(get_tree())
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	layer.add_child(lobby)
	lobby.open()
	(lobby.find_child("MakeButton", true, false) as Button).pressed.emit()
	var start: Button = lobby.find_child("StartButton", true, false) as Button
	var alone: bool = lobby.page == WifiLobby.Page.HOST and start.is_visible_in_tree() and start.disabled
	var guest: NetRoom = _make_room("LobbyGuest")
	guest.join_room(LOCAL)
	await _wait_until(func() -> bool: return not start.disabled)
	var ready_to_start: bool = not start.disabled
	guest.leave()
	await _wait_until(func() -> bool: return start.disabled)
	var waits_again: bool = start.disabled
	lobby.back()
	var closed: bool = lobby.page == WifiLobby.Page.CHOOSE and room.state == NetRoom.State.IDLE
	# このあと人が試せるよう、どこからでも入れるようにしておく。
	room.bind_address = "*"
	finder.bind_address = "*"
	return alone and ready_to_start and waits_again and closed


## 断られても出ていかず、版を言い続ける相手も切るか（切らないと、席がずっとふさがる）。third は、ちがう版を言うようにしてある。
func _check_stubborn(third: NetRoom) -> bool:
	# NetRoom を通さずにつなぐと、断る文が届いても、自分からは出ていかない。
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	peer.create_client(LOCAL, TEST_PORT)
	third.multiplayer.multiplayer_peer = peer
	await _wait_until(func() -> bool: return not third.multiplayer.get_peers().is_empty())
	var came: bool = not third.multiplayer.get_peers().is_empty()
	await _wait_until(func() -> bool:
		if third.multiplayer.get_peers().is_empty():
			return true
		third._say_hello.rpc_id(NetRoom.HOST_ID, NetRoom.NET_VERSION + 1)
		return false)
	var cut: bool = third.multiplayer.get_peers().is_empty()
	peer.close()
	third.multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	return came and cut


func _make_room(branch_name: String) -> NetRoom:
	var branch: Node = Node.new()
	branch.name = branch_name
	add_child(branch)
	get_tree().set_multiplayer(MultiplayerAPI.create_default_interface(), branch.get_path())
	var room: NetRoom = NetRoom.new()
	room.name = "NetRoom"
	room.bind_address = LOCAL
	room.closed.connect(func(message: String) -> void: _messages[room] = message)
	branch.add_child(room)
	return room


## 通信は本物の時間で進むので、フレームの数でなく時計で待つ。
func _wait_until(condition: Callable) -> void:
	var limit: int = Time.get_ticks_msec() + int(WAIT_SECONDS * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < limit:
		await get_tree().process_frame


func _result(label: String, ok: bool) -> String:
	return "%s %s" % [label, "OK" if ok else "NG"]
