extends Node
## Wi-Fi の2人の弾・地雷・壁合わせ（NetBattle）の確認用シーン（仕様書 8-1）。
## この機械の中で、ホスト（左）と 2P（右）の2つのゲームを同時に動かし、ホストで起こしたことが 2P の画面でも起きるかを見る。
## 確かめ終わると「出力」に1行で結果を出す。
## おくれ・一時停止・切れたときの確認は test_wifi_late（このスクリプトの続き）にある。

const LOCAL: String = "127.0.0.1"
const TEST_PORT: int = NetRoom.PORT + 103
const WAIT_SECONDS: float = 6.0
const SETTLE_SECONDS: float = 0.3
## 2つの画面の弾の差の上限（弾が進む時間で数える。3フレームぶん）と、弾がホストの道からそれてよい幅（px）。
const MAX_GAP_SECONDS: float = 0.05
const MAX_OFF_PATH: float = 1.0
## 2P がおくれて始めたときの、差の上限（秒）。待った時間は時計で測るので、面を作った直後の重いフレームで
## ホストの面が時計よりおくれるぶん、少し広くとる。
const MAX_LATE_GAP_SECONDS: float = 0.12
const FAST_SPEED: float = 384.0
const TEST_BOUNCES: int = 3
## わざと通信をおくらせるときの、弾の知らせごとのおくれ（秒）。出る・跳ね返り3回・消えるの順。
## 2P の弾が、ホストより後ろにいるときと、前にいるときの両方が起きるように、長い・短いをまぜる。
const LATE_SECONDS: Array[float] = [0.12, 0.0, 0.15, 0.02, 0.05]
const WALL_CELL: Vector2i = Vector2i(12, 8)
## まわりに戦車も壁もない所。
const FREE_SPOT: Vector2 = Vector2(400.0, 432.0)
## 大きすぎる値を送る確認が、これより長くかかったら、早送りが終わらずに固まっている（秒）。
const FAR_LIMIT_SECONDS: float = 5.0
## 弾の知らせの「撃った戦車の番号」に入れる、「分からない」の値（NetBattleHost と同じ）。
const NO_SHOOTER: float = -1.0
## 「だれの弾か」で撃つ向き（1P・2P・敵の順）。敵（灰）は右の壁のすぐそばにいるので、右へ撃つと、弾を消すのが
## 少しおくれただけで、跳ね返った弾が灰自身に当たる。左へ撃たせる。
const OWNER_AIMS: Array[float] = [0.0, 0.0, PI]
const STAGE_LINES: PackedStringArray = [
	"##########################",
	"#........................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"#..........~~............#",
	"#........................#",
	"#.P......................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"##########################",
]

var _sides: Array[SubViewport] = []
var _rooms: Array[NetRoom] = []
var _plays: Array[NetPlay] = []
var _worlds: Array[World] = []
var _results: PackedStringArray = PackedStringArray()


## 何も押さない 2P。
class IdleInput extends PlayerInput:
	func read(_tank: Node2D) -> void:
		pass


func _ready() -> void:
	for index: int in 2:
		_make_side(index)
	_rooms[0].host_room(_port())
	_rooms[1].join_room(LOCAL, _join_port())
	await _wait_until(func() -> bool: return _rooms[1].state == NetRoom.State.JOINED)
	_plays[1].reader = IdleInput.new()
	_build_worlds()
	for index: int in 2:
		_plays[index].start(_worlds[index])
	await _wait(SETTLE_SECONDS)
	await _run_checks()
	if DisplayServer.get_name() == "headless":
		# 音が鳴ったまま終わると、終わるときに警告が出るので、先に面を片づけて鳴り終わるのを待つ。
		for world: World in _worlds:
			world.queue_free()
		await _wait(1.0)
		get_tree().quit()


## 使う番号。受けつぐシーンは別の番号にする（まとめて確かめるとき、同時に動いてもぶつからないように）。
func _port() -> int:
	return TEST_PORT


## 2P が入りに行く番号。間に「悪い Wi-Fi」をはさむ確認用シーンだけ、ホストとちがう番号にする。
func _join_port() -> int:
	return _port()


func _run_checks() -> void:
	await _check_bounce("弾", Bullet.SPEED)
	await _check_bounce("高速弾", FAST_SPEED)
	await _check_cancel()
	await _check_jitter()
	await _check_harmless()
	await _check_owner()
	await _check_mines()
	await _check_silent_removal()
	await _check_look()
	await _check_freeze()
	await _check_bad_values()
	await _check_owner_gone()
	await _check_next_stage()
	print("Wi-Fi の弾・地雷・壁合わせの確認: ", " / ".join(_results))


## 3回跳ね返る弾が、角を切らずに同じ道を通り、最後はどちらからも消える。煙・発射音・最後の小爆発も1つずつ出る。
func _check_bounce(label: String, speed: float) -> void:
	var puffs: Array[int] = [0, 0]
	var bursts: Array[int] = [0, 0]
	var sounds: Array[int] = [0]
	var fire_stream: AudioStream = Sfx.FIRE_FAST if speed > Bullet.FAST_MIN_SPEED else Sfx.FIRE
	for index: int in 2:
		_worlds[index].child_entered_tree.connect(func(child: Node) -> void:
			if child is Vfx and (child as Vfx)._mode == Vfx.Mode.MUZZLE_PUFF:
				puffs[index] += 1
			elif child is BulletExplosion:
				bursts[index] += 1)
	# 音は、2つの面のぶんがどちらも、このシーンのすぐ下に出る（Sfx.play）。
	var count_sound: Callable = func(child: Node) -> void:
		if child is AudioStreamPlayer and (child as AudioStreamPlayer).stream == fire_stream:
			sounds[0] += 1
	child_entered_tree.connect(count_sound)
	var bullet: Bullet = _fire(speed, 0.9)
	var path: Array[Vector2] = _record_path(bullet)
	var trail: PackedVector2Array = PackedVector2Array()
	await _wait_until(func() -> bool: return _count(1, "Bullet") == 1)
	var fast_look: bool = _bullet(1) != null and _bullet(1).is_fast() == (speed > Bullet.FAST_MIN_SPEED)
	var gap: float = 0.0
	while is_instance_valid(bullet) and _bullet(1) != null:
		gap = maxf(gap, bullet.position.distance_to(_bullet(1).position))
		trail.append(_bullet(1).position)
		await get_tree().physics_frame
	await _wait(SETTLE_SECONDS)
	child_entered_tree.disconnect(count_sound)
	_add(label + "の絵と音", puffs == [1, 1] and bursts == [1, 1] and sounds[0] == 2,
			"煙 %s・小爆発 %s・発射音 %d" % [puffs, bursts, sounds[0]])
	var off_path: float = _get_off_path(trail, path)
	_add(label, fast_look and path.size() == TEST_BOUNCES + 2 and gap <= speed * MAX_GAP_SECONDS
			and off_path <= MAX_OFF_PATH and _count(0, "Bullet") == 0 and _count(1, "Bullet") == 0,
			"跳ね返り %d・差 %.1f px・道から %.2f px" % [path.size() - 2, gap, off_path])


## 向かい合わせの2発が、どちらの画面でも消えて、相殺の絵が1つずつ出る。
func _check_cancel() -> void:
	var effects: Array[int] = [0, 0]
	for index: int in 2:
		_worlds[index].child_entered_tree.connect(func(child: Node) -> void:
			if child is Vfx and (child as Vfx)._mode == Vfx.Mode.BULLET_CANCEL:
				effects[index] += 1)
	for side: float in [-1.0, 1.0]:
		var bullet: Bullet = Tank.BULLET_SCENE.instantiate() as Bullet
		bullet.setup(Vector2(400.0 + 60.0 * side, 480.0), Vector2(-side, 0.0))
		_worlds[0].add_child(bullet)
	await _wait(SETTLE_SECONDS * 2.0)
	_add("相殺", effects == [1, 1] and _count(0, "Bullet") == 0 and _count(1, "Bullet") == 0)


## 知らせがばらばらにおくれて届いても、道からそれない。ホストの面の出来事を、おくらせて 2P の面に見せる。
func _check_jitter() -> void:
	_plays[0]._battle.stop()
	var late: Array[Dictionary] = []
	var view: NetBattleView = NetBattleView.new(_worlds[1], _plays[1]._tanks)
	var last_due: Array[int] = [0]
	var delays: Array[float] = LATE_SECONDS.duplicate()
	var watcher: NetBattleHost = NetBattleHost.new(_worlds[0], _plays[0]._tanks,
			func(event: NetBattle.Event, values: PackedFloat32Array) -> void:
				# 順番は変えない（reliable と同じ）。
				var delay: float = 0.0 if event == NetBattle.Event.EFFECT else float(delays.pop_front())
				last_due[0] = maxi(last_due[0], Time.get_ticks_msec() + int(delay * 1000.0))
				late.append({"due": last_due[0], "event": event, "values": values}))
	var bullet: Bullet = _fire(FAST_SPEED, 0.9)
	var path: Array[Vector2] = _record_path(bullet)
	var trail: PackedVector2Array = PackedVector2Array()
	while is_instance_valid(bullet) or not late.is_empty():
		while not late.is_empty() and int(late[0]["due"]) <= Time.get_ticks_msec():
			view.apply(late[0]["event"], late[0]["values"])
			late.pop_front()
		var shown: Bullet = _bullet(1)
		if shown != null:
			trail.append(shown.position)
		await get_tree().physics_frame
	await get_tree().physics_frame
	watcher.stop()
	var off_path: float = _get_off_path(trail, path)
	var longest_step: float = 0.0
	for index: int in range(1, trail.size()):
		longest_step = maxf(longest_step, trail[index - 1].distance_to(trail[index]))
	# 1フレームで進む長さは、追いつくときの速さ（1.5 倍）まで。
	var step_limit: float = FAST_SPEED * (1.0 + NetBullet.CATCH_UP_RATE) / Engine.physics_ticks_per_second
	_add("おくれ", _count(1, "Bullet") == 0 and off_path <= MAX_OFF_PATH and longest_step <= step_limit + 1.0,
			"道から %.2f px・1フレーム %.1f px" % [off_path, longest_step])
	_plays[0]._battle.start(_worlds[0], _plays[0]._tanks, _plays[0]._session)


## 2P の画面の弾は、戦車に重なっても倒さず、自分も消えない。
func _check_harmless() -> void:
	var tank: Tank = _worlds[1].players[1]
	var values: PackedFloat32Array = [9000.0, tank.position.x - 40.0, tank.position.y, 1.0, 0.0, Bullet.SPEED, 1.0, NO_SHOOTER]
	_send(NetBattle.Event.BULLET, values)
	await _wait(SETTLE_SECONDS * 2.0)
	var passed: bool = _bullet(1) != null and _bullet(1).position.x > tank.position.x
	_send(NetBattle.Event.GONE, [9000.0])
	await _wait(SETTLE_SECONDS)
	_add("2P の弾は当たらない", passed and _alive(tank) and _count(1, "Bullet") == 0)


## 2P の画面でも、自機の弾には撃った人の色の目印が付き、敵の弾には付かない（仕様書 5-2）。
func _check_owner() -> void:
	var looks: Array[bool] = []
	# ホストの 1P・2P・敵（灰）の順に1発ずつ撃たせて、2P の画面の弾の色を見る。
	var shooters: Array[Tank] = [_worlds[0].players[0], _worlds[0].players[1], _worlds[0].get_enemies()[1]]
	# 1P の色は、2P の画面に出ている 1P の戦車の色（車体の絵に掛けている色）とくらべる。
	var colors: Array[Color] = [(_worlds[1].players[0].get(&"_body_sprite") as Sprite2D).modulate,
			Player.PLAYER_COLORS[NetPlay.GUEST_NUMBER], Color.TRANSPARENT]
	for index: int in shooters.size():
		shooters[index]._fire_cooldown = 0.0
		shooters[index]._turret.global_rotation = OWNER_AIMS[index]
		shooters[index].try_fire()
		await _wait_until(func() -> bool: return _count(1, "Bullet") == 1)
		var host_bullet: Bullet = _bullet(0)
		var shown: Bullet = _bullet(1)
		looks.append(host_bullet != null and shown != null and host_bullet.aura_color.is_equal_approx(colors[index])
				and _has_mark(shown, colors[index]))
		if host_bullet != null:
			host_bullet.queue_free()
		await _wait_until(func() -> bool: return _count(1, "Bullet") == 0)
	# 知らない番号・敵の番号・番号なしでは、目印を付けない（こわれた知らせでも止まらない）。
	var plain: bool = true
	for shooter: float in [99.0, 2.0, NO_SHOOTER]:
		_send(NetBattle.Event.BULLET, [9100.0, 100.0, 100.0, 1.0, 0.0, Bullet.SPEED, 1.0, shooter])
		await _wait_until(func() -> bool: return _count(1, "Bullet") == 1)
		plain = plain and _bullet(1) != null and _has_mark(_bullet(1), Color.TRANSPARENT)
		_send(NetBattle.Event.GONE, [9100.0])
		await _wait_until(func() -> bool: return _count(1, "Bullet") == 0)
	_add("だれの弾か", looks == [true, true, true] and plain and colors[0].a > 0.0 and colors[0] != colors[1],
			"1P・2P・敵 %s・知らない番号 %s" % [looks, plain])


## 撃った人の戦車が、2P の画面ではもういないとき（通信がとぎれている間に撃破されたあと、弾の知らせが届いたとき）も、
## その人の色の目印が付く。2P の画面の戦車を消すので、面を作り直す確認（次の面）のすぐ前に行う。
func _check_owner_gone() -> void:
	var gone: Player = _worlds[1].players[1]
	var color: Color = (gone.get(&"_body_sprite") as Sprite2D).modulate
	# 消えた戦車そのものを待つ関数にわたすとエラーになるので、番号で待つ。
	var gone_id: int = gone.get_instance_id()
	gone.queue_free()
	await _wait_until(func() -> bool: return not is_instance_id_valid(gone_id))
	_send(NetBattle.Event.BULLET, [9200.0, 100.0, 100.0, 1.0, 0.0, Bullet.SPEED, 1.0, 1.0])
	await _wait_until(func() -> bool: return _count(1, "Bullet") == 1)
	var marked: bool = _bullet(1) != null and color.a > 0.0 and _has_mark(_bullet(1), color)
	_send(NetBattle.Event.GONE, [9200.0])
	await _wait_until(func() -> bool: return _count(1, "Bullet") == 0)
	_add("いない人の弾", marked)


## bullet に、color の目印（BulletAura）が付いているか。color が透明なら、目印が付いていないか。
func _has_mark(bullet: Bullet, color: Color) -> bool:
	var mark: BulletAura = bullet.get_node_or_null(BulletAura.NODE_NAME) as BulletAura
	if color.a == 0.0:
		return mark == null and bullet.aura_color.a == 0.0
	return mark != null and mark.get_color().is_equal_approx(color) and bullet.aura_color.is_equal_approx(color)


## 地雷の数・点滅・爆発・誘爆・壁こわしが、同じになる。
func _check_mines() -> void:
	var host_1p: Player = _worlds[0].players[0]
	var guest_1p: Player = _worlds[1].players[0]
	var explosions: Array[int] = [0, 0]
	for index: int in 2:
		_worlds[index].child_entered_tree.connect(func(child: Node) -> void:
			if child is Explosion:
				explosions[index] += 1)
	for offset: float in [-20.0, 20.0]:
		_place_mine(StageData.cell_to_position(WALL_CELL) + Vector2(offset, Constants.TILE_SIZE))
	await _wait(Mine.ARM_SECONDS + SETTLE_SECONDS)
	var host_mine: Mine = _find(0, "Mine") as Mine
	var guest_mine: Mine = _find(1, "Mine") as Mine
	var same_count: bool = (_count(1, "Mine") == 2 and guest_1p.get_mines_available() == host_1p.get_mines_available()
			and host_1p.get_mines_available() == host_1p.stats.max_mines - 2)
	var phase: float = absf(host_mine._elapsed - guest_mine._elapsed) if guest_mine != null else INF
	_add("地雷の数と点滅", same_count and phase <= MAX_GAP_SECONDS, "ずれ %.3f 秒" % phase)
	host_mine.explode()
	await _wait(SETTLE_SECONDS)
	var walls: Array[int] = [_count(0, "BreakableWall"), _count(1, "BreakableWall")]
	_add("爆発と壁", explosions == [2, 2] and walls == [0, 0] and _count(1, "Mine") == 0
			and guest_1p.get_mines_available() == host_1p.stats.max_mines and _worlds[1].enemies_left == 2,
			"爆発 %s・残りの壁 %s" % [explosions, walls])


## 面のクリアなどで消したときは、爆発せずに消える。2P が先に消していても、こわれない。
func _check_silent_removal() -> void:
	for clear_guest_first: bool in [false, true]:
		var effects: Array[int] = [0]
		var watch: Callable = func(child: Node) -> void:
			if child is Explosion or child is BulletExplosion:
				effects[0] += 1
		_fire(Bullet.SPEED, 0.9)
		_place_mine(FREE_SPOT)
		await _wait(SETTLE_SECONDS)
		var shown: bool = _count(1, "Bullet") == 1 and _count(1, "Mine") == 1
		_worlds[1].child_entered_tree.connect(watch)
		if clear_guest_first:
			_worlds[1].remove_bullets_and_mines()
		_worlds[0].remove_bullets_and_mines()
		await _wait(SETTLE_SECONDS)
		_worlds[1].child_entered_tree.disconnect(watch)
		_add("だまって消える", shown and effects[0] == 0 and _count(1, "Bullet") == 0 and _count(1, "Mine") == 0)


## 白が消える・現れる・エンジン音が変わる。
func _check_look() -> void:
	var host_white: EnemyGhost = _find(0, "EnemyGhost") as EnemyGhost
	var guest_white: EnemyGhost = _find(1, "EnemyGhost") as EnemyGhost
	host_white.modulate.a = 0.0
	host_white._is_retreating = true
	host_white._update_engine_sound()
	await _wait(SETTLE_SECONDS)
	var hidden: bool = guest_white.is_hidden() and guest_white.is_engine_low()
	host_white.modulate.a = 1.0
	host_white._is_retreating = false
	host_white._update_engine_sound()
	await _wait(SETTLE_SECONDS)
	_add("白", hidden and not guest_white.is_hidden() and not guest_white.is_engine_low())


## ホストの面が止まると、2P の画面の弾も止まり、動き出すと最後まで飛ぶ。
func _check_freeze() -> void:
	_fire(Bullet.SPEED, 0.9)
	await _wait(SETTLE_SECONDS)
	_worlds[0].freeze()
	await _wait(SETTLE_SECONDS)
	var before: Vector2 = _bullet(1).position
	await _wait(SETTLE_SECONDS)
	var stopped: bool = _bullet(1).position == before
	# 2P の面だけが止まっている間に、ホストで消えても、ちゃんと消える。
	_worlds[1].freeze()
	_worlds[0].process_mode = Node.PROCESS_MODE_INHERIT
	_place_mine(FREE_SPOT)
	await _wait(SETTLE_SECONDS)
	(_find(0, "Mine") as Mine).explode()
	_worlds[0].remove_bullets_and_mines()
	await _wait(SETTLE_SECONDS)
	var explosion: Explosion = _find(1, "Explosion") as Explosion
	_add("止まる", stopped and _count(1, "Bullet") == 0 and _count(1, "Mine") == 0
			and explosion != null and explosion.can_process())
	_worlds[1].process_mode = Node.PROCESS_MODE_INHERIT


## こわれた知らせでは、何も起きない。
func _check_bad_values() -> void:
	var before: int = _worlds[1].enemies_left
	_send(NetBattle.Event.BULLET, [1.0])
	_send(NetBattle.Event.BULLET, [9001.0, NAN, 0.0, 1.0, 0.0, 100.0, 1.0, NO_SHOOTER])
	_send(NetBattle.Event.BULLET, [9002.0, 100.0, 100.0, 0.0, 0.0, 100.0, 1.0, NO_SHOOTER])
	_send(NetBattle.Event.BOUNCE, [9003.0, 1.0, 0.0, 0.0, 1.0, 0.0])
	_send(NetBattle.Event.GONE, [-5.0])
	_send(NetBattle.Event.EXPLODE, [1e30])
	_send(NetBattle.Event.WALL, [500.0, 0.0, 0.0])
	_send(NetBattle.Event.WALL, [-1.0, 0.0, 0.0])
	_send(NetBattle.Event.EFFECT, [99.0, 0.0, 0.0, 0.0, 0.0])
	_send(NetBattle.Event.EFFECT, PackedFloat32Array())
	var guest: int = _rooms[0].members[1]
	_post_event(_plays[0]._session, 77, PackedFloat32Array([1.0]))
	_rooms[0].mail.post(guest, NetMail.Topic.BATTLE, [_plays[0]._session, "弾", 1.5])
	_rooms[0].mail.post(guest, NetMail.Topic.BATTLE, [])
	_rooms[0].mail._take_mail.rpc_id(guest, 999999, -3, [[NetMail.Topic.BATTLE]])
	_rooms[0].mail._take_mail.rpc_id(guest, 0, 1 << 60, [7, []])
	_plays[0]._battle._take_bullets.rpc_id(guest, _plays[0]._session, PackedFloat32Array([1.0, 2.0]))
	_plays[0]._battle._take_bullets.rpc_id(guest, _plays[0]._session, PackedFloat32Array([9000.0, 1e30, INF, 0.0]))
	_plays[0]._battle._take_bullets.rpc_id(guest, _plays[0]._session, PackedFloat32Array([9000.0, 1.0, 5.0, 0.0]))
	_plays[0]._take_tanks.rpc_id(guest, _plays[0]._session, PackedFloat32Array([1.0, 2.0]))
	_plays[0]._take_tanks.rpc_id(guest, _plays[0]._session, PackedFloat32Array([0.0, NAN, 0.0, 0.0, 0.0, 1.0, 0.0]))
	await _wait(SETTLE_SECONDS)
	_add("こわれた知らせ", _count(1, "Bullet") == 0 and _worlds[1].enemies_left == before
			and _worlds[1].players.size() == 2)
	await _check_far_values()


## 数としては正しいが、大きすぎる・小さすぎる値。弾を遠くまで飛ばそうとして、画面が固まらないか。
func _check_far_values() -> void:
	var started: int = Time.get_ticks_msec()
	var guest: int = _rooms[0].members[1]
	_send(NetBattle.Event.BULLET, [9010.0, 100.0, 100.0, 1.0, 0.0, 1e-30, 1.0, NO_SHOOTER])
	_send(NetBattle.Event.BULLET, [9011.0, 100.0, 100.0, 1.0, 0.0, 1.0, 1.0, NO_SHOOTER])
	await _wait(SETTLE_SECONDS)
	var shown: int = _count(1, "Bullet")
	_send(NetBattle.Event.BOUNCE, [9011.0, 0.0, 1e30, 100.0, 0.0, 1.0])
	_plays[0]._battle._take_bullets.rpc_id(guest, _plays[0]._session, PackedFloat32Array([9011.0, 1.0, 90000.0, 100.0]))
	await _wait(SETTLE_SECONDS)
	_send(NetBattle.Event.GONE, [9010.0])
	_send(NetBattle.Event.GONE, [9011.0])
	await _wait(SETTLE_SECONDS)
	var seconds: float = float(Time.get_ticks_msec() - started) / 1000.0
	_add("大きすぎる値", shown == 1 and _count(1, "Bullet") == 0 and seconds < FAR_LIMIT_SECONDS, "%.1f 秒" % seconds)


## 次の面へ。ホストが先に始めて撃った弾も届き、前の面の知らせは無視される。
func _check_next_stage() -> void:
	var old_session: int = _plays[0]._session
	for world: World in _worlds:
		world.get_parent().remove_child(world)
		world.queue_free()
	_build_worlds()
	_plays[0].start(_worlds[0])
	_fire(Bullet.SPEED, 0.9)
	_place_mine(FREE_SPOT)
	await _wait(SETTLE_SECONDS)
	_plays[1].start(_worlds[1])
	await get_tree().physics_frame
	var kept: bool = _count(1, "Bullet") == 1 and _count(1, "Mine") == 1
	var phase: float = absf((_find(0, "Mine") as Mine)._elapsed - (_find(1, "Mine") as Mine)._elapsed)
	var guest: int = _rooms[0].members[1]
	_post_event(old_session, NetBattle.Event.BULLET,
			PackedFloat32Array([9004.0, 100.0, 100.0, 1.0, 0.0, 100.0, 1.0, NO_SHOOTER]))
	_post_event(old_session, NetBattle.Event.WALL, PackedFloat32Array([0.0, 0.0, 0.0]))
	# 前の面の「戦車が1台もいない」様子。使うと、新しい面の戦車が全部爆発する。
	_plays[0]._take_tanks.rpc_id(guest, old_session, PackedFloat32Array())
	await _wait(SETTLE_SECONDS)
	_add("次の面", kept and phase <= MAX_LATE_GAP_SECONDS and _count(1, "Bullet") == 1 and _count(1, "BreakableWall") == 2
			and _worlds[1].players.size() == 2 and _worlds[1].enemies_left == 2, "ずれ %.3f 秒" % phase)


func _send(event: NetBattle.Event, values: PackedFloat32Array) -> void:
	_plays[0]._battle.send(event, values)


## 面の番号や種類がおかしい出来事も送れるよう、NetBattle.send を通さずに出す。
func _post_event(session: int, event: int, values: PackedFloat32Array) -> void:
	_rooms[0].mail.post(_rooms[0].members[1], NetMail.Topic.BATTLE, [session, event, values])


## ホストの 1P に、angle の向きへ1発撃たせる。
func _fire(speed: float, angle: float) -> Bullet:
	var tank: Player = _worlds[0].players[0]
	tank.stats = tank.stats.duplicate() as TankStats
	tank.stats.bullet_speed = speed
	tank.stats.max_bounces = TEST_BOUNCES
	tank._fire_cooldown = 0.0
	tank._turret.global_rotation = angle
	tank.try_fire()
	return _bullet(0)


## ホストの 1P に、at の場所へ地雷を置かせる。
func _place_mine(at: Vector2) -> void:
	var tank: Player = _worlds[0].players[0]
	var home: Vector2 = tank.position
	tank.position = at
	tank.try_place_mine()
	tank.position = home


## 弾の通る道（出た所・跳ね返った角・消えた所）を書きとめる配列。
func _record_path(bullet: Bullet) -> Array[Vector2]:
	var path: Array[Vector2] = [bullet.position]
	bullet.bounced.connect(func() -> void: path.append(bullet.position))
	bullet.tree_exiting.connect(func() -> void: path.append(bullet.position))
	return path


## trail の点が、ホストの弾の道（path）から、いちばん離れた長さ。角をななめに切ると大きくなる。
func _get_off_path(trail: PackedVector2Array, path: Array[Vector2]) -> float:
	var farthest: float = 0.0
	for point: Vector2 in trail:
		var nearest: float = INF
		for index: int in range(1, path.size()):
			nearest = minf(nearest, point.distance_to(
					Geometry2D.get_closest_point_to_segment(point, path[index - 1], path[index])))
		farthest = maxf(farthest, nearest)
	return farthest


func _bullet(index: int) -> Bullet:
	return _find(index, "Bullet") as Bullet


func _alive(tank: Variant) -> bool:
	return is_instance_valid(tank) and not (tank as Node).is_queued_for_deletion()


func _find(index: int, type: String) -> Node:
	for child: Node in _worlds[index].get_children():
		if _is_type(child, type) and not child.is_queued_for_deletion():
			return child
	return null


func _count(index: int, type: String) -> int:
	var count: int = 0
	for child: Node in _worlds[index].get_children():
		if _is_type(child, type) and not child.is_queued_for_deletion():
			count += 1
	return count


func _is_type(node: Node, type: String) -> bool:
	var script: Script = node.get_script() as Script
	while script != null:
		if script.get_global_name() == StringName(type):
			return true
		script = script.get_base_script()
	return false


func _build_worlds() -> void:
	_worlds.clear()
	for index: int in 2:
		var data: StageData = StageLoader.parse("\n".join(STAGE_LINES), "test_wifi_battle")
		data.player_starts = [data.player_cell, Vector2i(3, 14)]
		data.enemy_types = ["white", "gray"]
		data.enemy_cells = [Vector2i(22, 2), Vector2i(23, 3)]
		var world: World = World.new()
		world.name = "World"
		_sides[index].add_child(world)
		world.build(data, 1.0, 2)
		# 決めたことだけが起きるよう、ホストの戦車も自分では動かさない。
		for child: Node in world.get_children():
			if child is Tank:
				child.set_physics_process(false)
		_worlds.append(world)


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
	var room: NetRoom = NetRoom.new()
	room.name = "NetRoom"
	room.bind_address = LOCAL
	side.add_child(room)
	var play: NetPlay = NetPlay.new(room)
	side.add_child(play)
	_sides.append(side)
	_rooms.append(room)
	_plays.append(play)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## 通信は本物の時間で進むので、フレームの数でなく時計で待つ。
func _wait_until(condition: Callable) -> void:
	var limit: int = Time.get_ticks_msec() + int(WAIT_SECONDS * 1000.0)
	while not condition.call() and Time.get_ticks_msec() < limit:
		await get_tree().process_frame


func _add(label: String, ok: bool, note: String = "") -> void:
	_results.append("%s %s%s" % [label, "OK" if ok else "NG", "" if note.is_empty() else "（%s）" % note])
