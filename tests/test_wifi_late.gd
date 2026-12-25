extends "res://tests/test_wifi_battle.gd"
## Wi-Fi の2人で、知らせがおくれた・2P の用意がおくれた・一時停止した・切れたときの確認用シーン（仕様書 8-1）。
## 2つのゲームの作り方と、調べる道具は test_wifi_battle と同じものを使う。

const LATE_PORT: int = NetRoom.PORT + 113
## 2P の弾を、わざとホストの弾からずらす長さ（px）。後ろへと、横へ。
const SHIFT_BACK: float = 60.0
const SHIFT_SIDE: float = 20.0
## ずらした弾が、跳ね返りの知らせのあと、追いつくまでに待つ時間（秒）。
const CATCH_UP_SECONDS: float = 0.5
## 壊れる壁のすぐ下。ここから上へ撃つ（右の壁に当たる）。
const UNDER_WALL: Vector2 = Vector2(400.0, 350.0)
const RUN_SECONDS: float = 0.9


func _port() -> int:
	return LATE_PORT


func _run_checks() -> void:
	_check_engine_sound()
	_check_fan_events()
	await _check_bounce_fix()
	_check_late_wall()
	await _check_pause()
	await _check_late_start()
	await _check_disconnect()
	print("Wi-Fi のおくれ・一時停止・切断の確認: ", " / ".join(_results))


## 走っている戦車の様子が1フレームおくれても、走行音は最初の1回しか鳴り始めない。止まれば、少しあとに止まる。
func _check_engine_sound() -> void:
	var tank: Tank = _worlds[1].players[0]
	var home: Vector4 = tank.get_view_state()
	var state: Vector4 = home
	var starts: int = 0
	for frame: int in 60:
		var was_playing: bool = tank._move_sfx.playing
		# 3回に1回は、新しい様子が届かず、前と同じ場所のまま。
		if frame % 3 != 2:
			state.x += 1.0
		tank.show_view_state(state)
		if tank._move_sfx.playing and not was_playing:
			starts += 1
	var kept: bool = tank._move_sfx.playing
	for frame: int in ceili(Tank.VIEW_STILL_SECONDS * Engine.physics_ticks_per_second) + 1:
		tank.show_view_state(state)
	_add("走行音", starts == 1 and kept and not tank._move_sfx.playing, "鳴り始め %d 回" % starts)
	tank.show_view_state(home)
	tank.stop_move_sound()


## 橙（敵と、橙に乗った自機）は、弾と煙を3つずつ、発射音を1つ知らせる。
func _check_fan_events() -> void:
	var enemy: Tank = World.ENEMY_SCENES["orange"].instantiate() as Tank
	var rider: RidePlayer = World.RIDE_PLAYER_SCENE.instantiate() as RidePlayer
	rider.ride_type = "orange"
	for tank: Tank in [enemy, rider] as Array[Tank]:
		tank.position = FREE_SPOT
		_worlds[0].add_child(tank)
		tank.set_physics_process(false)
		var counts: Dictionary[String, int] = {"弾": 0, "煙": 0, "音": 0}
		var watcher: NetBattleHost = NetBattleHost.new(_worlds[0], {0: tank},
				func(event: NetBattle.Event, values: PackedFloat32Array) -> void:
					if event == NetBattle.Event.BULLET:
						counts["弾"] += 1
					elif event == NetBattle.Event.EFFECT and int(values[0]) == NetBattle.Effect.MUZZLE:
						counts["煙"] += 1
					elif event == NetBattle.Event.EFFECT and int(values[0]) == NetBattle.Effect.FIRE_SOUND:
						counts["音"] += 1)
		tank.try_fire()
		watcher.stop()
		_add("橙の3発", counts["弾"] == 3 and counts["煙"] == 3 and counts["音"] == 1, str(counts))
		_worlds[0].remove_bullets_and_mines()
		_worlds[0].remove_child(tank)
		tank.queue_free()


## 2P の弾が、おくれたうえに、ちがう道を飛んでいても、跳ね返りの知らせで、ホストの弾に重なる。
func _check_bounce_fix() -> void:
	await _wait_until(func() -> bool: return _count(1, "Bullet") == 0)
	var bullet: Bullet = _fire(FAST_SPEED, 0.9)
	var bounces: Array[int] = [0]
	bullet.bounced.connect(func() -> void: bounces[0] += 1)
	await _wait_until(func() -> bool: return _count(1, "Bullet") == 1)
	await _wait(SETTLE_SECONDS)
	var shown: Bullet = _bullet(1)
	shown.position += (Vector2.RIGHT.rotated(0.9 + PI * 0.5) * SHIFT_SIDE
			- Vector2.RIGHT.rotated(0.9) * SHIFT_BACK)
	var before: float = shown.position.distance_to(bullet.position)
	await _wait_until(func() -> bool: return bounces[0] == 1)
	await _wait(CATCH_UP_SECONDS)
	var gap: float = shown.position.distance_to(bullet.position)
	_add("跳ね返りで直る", bounces[0] == 1 and before > SHIFT_BACK * 0.8 and gap <= FAST_SPEED * MAX_GAP_SECONDS,
			"差 %.1f → %.1f px" % [before, gap])
	_worlds[0].remove_bullets_and_mines()
	await _wait(SETTLE_SECONDS)


## 壁が壊れた知らせが、弾が壁に着いたあとに届いても、弾は壁のあった所を通りぬける。
## ただし、ホストでも、壊れる前にその壁で跳ね返っていた弾は、跳ね返ったままにする。
func _check_late_wall() -> void:
	var view: NetBattleView = _plays[1]._battle._view
	# 番号 → 跳ね返れる回数。1 と 2 はホストでは壁を通りぬけた弾、3 はホストでも跳ね返った弾。
	var bounces: Dictionary[int, int] = {8001: 1, 8002: 0, 8003: 1}
	for id: int in bounces:
		view.apply(NetBattle.Event.BULLET, [float(id), UNDER_WALL.x, UNDER_WALL.y, 0.0, -1.0, FAST_SPEED,
				float(bounces[id]), NO_SHOOTER])
		view._shown[id].set_physics_process(false)
	_step_shown(view, 15)
	var corner: Vector4 = (view._shown[8003] as NetBullet)._made_turns[0]
	var bounced: bool = view._shown[8001].position.y > corner.y + 1.0
	view.apply(NetBattle.Event.BOUNCE, [8003.0, 0.0, corner.x, corner.y, corner.z, corner.w])
	view.apply(NetBattle.Event.WALL, [1.0, UNDER_WALL.x, UNDER_WALL.y])
	_step_shown(view, 30)
	var flown: float = 45.0 * FAST_SPEED / Engine.physics_ticks_per_second
	var gaps: Array[float] = []
	for id: int in [8001, 8002]:
		gaps.append(view._shown[id].position.distance_to(UNDER_WALL + Vector2.UP * flown))
	_add("壁のおくれ", bounced and maxf(gaps[0], gaps[1]) <= FAST_SPEED * MAX_GAP_SECONDS
			and view._shown[8003].position.y > corner.y, "差 %.1f px・%.1f px" % [gaps[0], gaps[1]])
	view.clear()


func _step_shown(view: NetBattleView, frames: int) -> void:
	for frame: int in frames:
		for id: int in view._shown:
			(view._shown[id] as NetBullet)._physics_process(1.0 / Engine.physics_ticks_per_second)


## ホストが一時停止すると、2P の画面の弾も止まる。2P のゲームは止めないよう、一時停止の間も動くようにしておく。
func _check_pause() -> void:
	_sides[1].process_mode = Node.PROCESS_MODE_ALWAYS
	var bullet: Bullet = _fire(Bullet.SPEED, 0.9)
	await _wait(SETTLE_SECONDS)
	get_tree().paused = true
	await _wait(SETTLE_SECONDS)
	var before: Vector2 = _bullet(1).position
	await _wait(SETTLE_SECONDS)
	var stopped: bool = _bullet(1).position == before
	get_tree().paused = false
	_sides[1].process_mode = Node.PROCESS_MODE_INHERIT
	await _wait(SETTLE_SECONDS)
	var gap: float = _bullet(1).position.distance_to(bullet.position)
	_add("一時停止", stopped and _bullet(1).position != before and gap <= Bullet.SPEED * MAX_GAP_SECONDS,
			"差 %.1f px" % gap)


## 2P の用意がおくれている間に、弾が跳ね返り、ホストの面が止まっても、始めたときに弾も地雷も同じ所に出る。
## 前の面で押した「撃つ」「地雷」は、次の面で出ない。
func _check_late_start() -> void:
	_plays[1].reader.fire_held = true
	_plays[1].reader.mine_pressed = true
	await get_tree().physics_frame
	await get_tree().physics_frame
	_plays[1].reader.fire_held = false
	_plays[1].reader.mine_pressed = false
	await _wait(SETTLE_SECONDS)
	var pressed: bool = _plays[0]._guest_input._fire_count > 0 and _plays[0]._guest_input._mine_count > 0
	for world: World in _worlds:
		world.get_parent().remove_child(world)
		world.queue_free()
	_build_worlds()
	_plays[0].start(_worlds[0])
	var bullet: Bullet = _fire(FAST_SPEED, 0.9)
	_place_mine(FREE_SPOT)
	await _wait(RUN_SECONDS)
	_worlds[0].freeze()
	await _wait(CATCH_UP_SECONDS)
	_plays[1].start(_worlds[1])
	var gaps: Array[float] = [_bullet(1).position.distance_to(bullet.position)]
	await _wait(SETTLE_SECONDS)
	_worlds[0].process_mode = Node.PROCESS_MODE_INHERIT
	await _wait(SETTLE_SECONDS)
	gaps.append(_bullet(1).position.distance_to(bullet.position))
	var phase: float = absf((_find(0, "Mine") as Mine)._elapsed - (_find(1, "Mine") as Mine)._elapsed)
	_add("おくれて始める", bullet.get_bounces_left() < TEST_BOUNCES and phase <= MAX_LATE_GAP_SECONDS
			and maxf(gaps[0], gaps[1]) <= FAST_SPEED * MAX_LATE_GAP_SECONDS,
			"弾の差 %.1f px・%.1f px、地雷のずれ %.3f 秒" % [gaps[0], gaps[1], phase])
	var input: NetInput = _plays[0]._guest_input
	_add("前の面の操作", pressed and input._fire_count == 0 and input._mine_count == 0)


## ホストがいなくなったら、2P の画面の弾と地雷は消え、走行音も止まる。
func _check_disconnect() -> void:
	var tank: Tank = _worlds[1].players[0]
	tank._move_sfx.play()
	var shown: bool = _count(1, "Bullet") == 1 and _count(1, "Mine") == 1 and tank._move_sfx.playing
	_rooms[0].leave()
	await _wait_until(func() -> bool: return _rooms[1].state == NetRoom.State.IDLE)
	await get_tree().physics_frame
	_add("切れたら片づける", shown and _count(1, "Bullet") == 0 and _count(1, "Mine") == 0
			and not tank._move_sfx.playing and _alive(tank) and _plays[1]._session == 0)
