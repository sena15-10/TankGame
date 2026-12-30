extends Node
## Wi-Fi の2人の戦車合わせ（NetPlay・NetInput）の確認用シーン（仕様書 8-1）。
## この機械の中で、ホストと 2P の2つのゲームを同時に動かす。2つの面の物理がまざらないよう、別々の SubViewport に入れる。
## 左がホストの画面、右が 2P の画面。2P は決めた操作で動く。確かめ終わると「出力」に1行で結果を出す。

const LOCAL: String = "127.0.0.1"
const TEST_PORT: int = NetRoom.PORT + 102
const STAGE_PATH: String = "res://stages/stage_22.json"
const WAIT_SECONDS: float = 4.0
const MOVE_SECONDS: float = 0.4
## 一瞬だけねらって撃つ向き（度）と、撃つ間のフレーム数。送るのは2フレームに1回なので、奇数だけあけて、送る番と
## 重なるときと、ずれるときの両方を試す。
const QUICK_SHOT_DEGREES: Array[float] = [45.0, 135.0, 60.0]
const QUICK_SHOT_FRAMES: int = 31
## 止まったあとの、2つの画面の位置の差の上限（px）。
const MAX_GAP: float = 1.0


## 決めた操作を出す 2P。
class FixedInput extends PlayerInput:
	var next_mine: bool = false
	## 次の1フレームだけ、この向きをねらって撃つ（タッチで、すばやくさわって離したときのまね）。
	var quick_shot: Vector2 = Vector2.ZERO
	var _was_quick: bool = false

	func read(_tank: Node2D) -> void:
		mine_pressed = next_mine
		next_mine = false
		if _was_quick:
			aim_direction = Vector2.ZERO
			fire_held = false
		_was_quick = not quick_shot.is_zero_approx()
		if _was_quick:
			aim_direction = quick_shot
			fire_held = true
			quick_shot = Vector2.ZERO


func _ready() -> void:
	var worlds: Array[World] = []
	var rooms: Array[NetRoom] = []
	var plays: Array[NetPlay] = []
	for index: int in 2:
		var side: SubViewport = _make_side(index)
		var room: NetRoom = NetRoom.new()
		room.name = "NetRoom"
		room.bind_address = LOCAL
		side.add_child(room)
		var play: NetPlay = NetPlay.new(room)
		side.add_child(play)
		var world: World = World.new()
		side.add_child(world)
		world.build(StageLoader.load_stage(STAGE_PATH, Difficulty.DEFAULT_LEVEL), 1.0, 2)
		world.hold_enemy_fire(WAIT_SECONDS * 10.0)
		rooms.append(room)
		plays.append(play)
		worlds.append(world)
	rooms[0].host_room(TEST_PORT)
	rooms[1].join_room(LOCAL, TEST_PORT)
	await _wait_until(func() -> bool: return rooms[1].state == NetRoom.State.JOINED)
	var input: FixedInput = FixedInput.new()
	plays[1].reader = input
	for index: int in 2:
		plays[index].start(worlds[index])
	await get_tree().physics_frame
	await get_tree().physics_frame
	# 2P の画面のエイム線は、2P 自身の戦車にだけ出る（1P のに出すと、2P のカーソルへの線になってしまう）。
	var own_line: bool = (worlds[1].players[1]._aim_line.visible and not worlds[1].players[0]._aim_line.visible
			and worlds[1].players[1]._aim_line.dot_color == Player.PLAYER_COLORS[2]
			and worlds[1].players[0]._aim_line.dot_color != Player.PLAYER_COLORS[2])
	var host_2p: Player = worlds[0].players[1]
	var guest_2p: Player = worlds[1].players[1]
	var results: PackedStringArray = PackedStringArray()
	results.append(_result("エイム線", own_line))

	var start_x: float = host_2p.position.x
	input.move = Vector2.RIGHT
	# 2P のすぐ上は壁で、砲身の先が壁に入ると撃てないので、下をねらう。
	input.aim_direction = Vector2.DOWN * 100.0
	await get_tree().create_timer(MOVE_SECONDS).timeout
	input.move = Vector2.ZERO
	await get_tree().create_timer(MOVE_SECONDS).timeout
	var host_view: Vector4 = host_2p.get_view_state()
	var guest_view: Vector4 = guest_2p.get_view_state()
	var gap: float = Vector2(host_view.x, host_view.y).distance_to(Vector2(guest_view.x, guest_view.y))
	results.append(_result("動く", host_2p.position.x > start_x + Constants.TILE_SIZE * 0.5 and gap <= MAX_GAP,
			"%.0f px 動いた・差 %.2f px" % [host_2p.position.x - start_x, gap]))
	results.append(_result("向き", absf(angle_difference(host_view.w, Vector2.DOWN.angle())) < 0.01
			and absf(angle_difference(guest_view.w, host_view.w)) < 0.01))

	# タッチで一瞬だけさわったときのように、ねらいも「撃つ」も1フレームで消えても、ホストは、その向きへ撃つ。
	# 弾はすぐ壁などに当たって消えることがあるので、残っている弾でなく、出たときの向きを集める。
	var shots: Array[float] = []
	worlds[0].child_entered_tree.connect(func(child: Node) -> void:
		if child is Bullet:
			shots.append(rad_to_deg((child as Bullet).direction.angle())))
	for degrees: float in QUICK_SHOT_DEGREES:
		input.quick_shot = Vector2.from_angle(deg_to_rad(degrees)) * 100.0
		for frame: int in QUICK_SHOT_FRAMES:
			await get_tree().physics_frame
	await get_tree().create_timer(MOVE_SECONDS).timeout
	var quick_ok: bool = shots.size() == QUICK_SHOT_DEGREES.size()
	for index: int in mini(shots.size(), QUICK_SHOT_DEGREES.size()):
		quick_ok = quick_ok and absf(shots[index] - QUICK_SHOT_DEGREES[index]) < 1.0
	results.append(_result("一瞬のねらい", quick_ok, "%s 度" % [shots.map(func(at: float) -> int: return roundi(at))]))

	# 1フレームだけの「撃つ」と「地雷」が、ちょうど1つずつ出る。
	shots.clear()
	input.aim_direction = Vector2.DOWN * 100.0
	input.fire_held = true
	input.next_mine = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	input.fire_held = false
	await get_tree().create_timer(MOVE_SECONDS).timeout
	results.append(_result("地雷", host_2p.get_mines_available() == host_2p.stats.max_mines - 1))
	results.append(_result("撃つ", shots.size() == 1, "%d 発" % shots.size()))

	# 敵がホストで撃破されると、2P の画面でも消えて、残りの数が合う。
	worlds[0].get_enemies()[0].take_hit()
	await _wait_until(func() -> bool: return worlds[1].enemies_left == worlds[0].enemies_left)
	results.append(_result("撃破", worlds[1].enemies_left == worlds[0].enemies_left
			and worlds[1].destroyed_enemy_cells == worlds[0].destroyed_enemy_cells))

	# 走っている途中で切れたら、ホストの 2P は止まる。
	input.move = Vector2.LEFT
	await get_tree().create_timer(MOVE_SECONDS).timeout
	rooms[1].leave()
	await get_tree().create_timer(NetInput.SILENCE_SECONDS + 0.2).timeout
	results.append(_result("切れたら止まる", host_2p.velocity.is_zero_approx()))
	print("Wi-Fi の戦車合わせの確認: ", " / ".join(results))
	if DisplayServer.get_name() == "headless":
		# 走行音などが鳴ったまま終わると、終わるときに警告が出るので、先に面を片づける。
		for world: World in worlds:
			world.queue_free()
		await get_tree().create_timer(MOVE_SECONDS).timeout
		get_tree().quit()


func _make_side(index: int) -> SubViewport:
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
	return side


## 通信は本物の時間で進むので、フレームの数でなく時計で待つ。
func _wait_until(condition: Callable) -> void:
	var limit: int = Time.get_ticks_msec() + int(WAIT_SECONDS * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < limit:
		await get_tree().process_frame


func _result(label: String, ok: bool, note: String = "") -> String:
	return "%s %s%s" % [label, "OK" if ok else "NG", "" if note.is_empty() else "（%s）" % note]
