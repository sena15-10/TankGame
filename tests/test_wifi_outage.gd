extends "res://tests/test_wifi_battle.gd"
## Wi-Fi の2人で、通信がなくなる・とぎれる・片方の機械が一瞬止まるときの確認用シーン（仕様書 8-1）。
## 2つのゲームの間に「悪い Wi-Fi」（bad_wifi.gd）をはさむ。通信の待ち時間は本物の時計で進むので、--fixed-fps では使えない。
## 終わるまで 1分ほどかかる。

const BadWifi: GDScript = preload("res://tests/bad_wifi.gd")
const OUTAGE_PORT: int = NetRoom.PORT + 123
## 部屋が切れてはいけない、とぎれの長さ（秒）。
const SHORT_CUTS: Array[float] = [4.0, 5.5]
## 弾と地雷を見る、とぎれの長さ（秒）と、もどってから、とぎれた間の出来事が出そろうまでの上限（秒）。
const BATTLE_CUT: float = 3.0
const RECOVER_SECONDS: float = 0.5
## 本当にいなくなった相手に気づくまでの時間（秒）の、下と上。
const NOTICE_SECONDS: Vector2 = Vector2(6.0, 12.0)
## 通信がなくなる中で送る知らせの数と間（秒）、使うまでの時間の上限（秒。通信のおくれをふくむ）。
const LETTER_COUNT: int = 100
const LETTER_SECONDS: float = 0.03
const MAX_LETTER_SECONDS: float = 0.6
## 片方の弾だけを止める時間（秒）と、直ったあとの差の上限（弾が進む時間で数える。通信のおくれをふくむ）。
const STALL_SECONDS: float = 0.5
const MAX_STALL_GAP_SECONDS: float = 0.1
## とぎれている間に置く地雷。飛んでいる弾と戦車に当たらない所。
const MINE_SPOT: Vector2 = Vector2(560.0, 120.0)
## 長くまっすぐ飛べる向きと、何度も跳ね返る向き。
const LONG_ANGLE: float = 0.3
const BOUNCE_ANGLE: float = 0.9

var _wifi: BadWifi = BadWifi.new()


func _ready() -> void:
	_wifi.open(_join_port(), _port())
	add_child(_wifi)
	super()


func _port() -> int:
	return OUTAGE_PORT


func _join_port() -> int:
	return OUTAGE_PORT + 1


func _run_checks() -> void:
	await _check_letters()
	for stalled: int in 2:
		await _check_stall(stalled)
		await _check_stalled_path(stalled)
	await _check_battle_cut()
	for seconds: float in SHORT_CUTS:
		await _check_short_cut(seconds)
	await _check_vanished()
	print("Wi-Fi のとぎれの確認: ", " / ".join(_results))


## 2割がなくなり、順番も入れかわる Wi-Fi でも、知らせは両方の向きで、抜けず・重ならず・順番どおりに、早く届く。
func _check_letters() -> void:
	_wifi.delay = 0.06
	_wifi.jitter = 0.04
	_wifi.loss = 0.2
	var arrived: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
	var sent_msec: PackedInt32Array = PackedInt32Array()
	var slowest: Array[int] = [0]
	for index: int in 2:
		# ここでは流れ（NetFlow）を使わないので、その知らせの受け取り手を借りる。
		_rooms[index].mail.listen(NetMail.Topic.STEP, [TYPE_INT], func(number: int) -> void:
			arrived[index].append(number)
			slowest[0] = maxi(slowest[0], Time.get_ticks_msec() - sent_msec[number]))
	for number: int in LETTER_COUNT:
		sent_msec.append(Time.get_ticks_msec())
		for index: int in 2:
			_rooms[index].mail.post(_rooms[index].members[1 - index], NetMail.Topic.STEP, [number])
		await _wait(LETTER_SECONDS)
	await _wait(MAX_LETTER_SECONDS)
	var expected: PackedInt32Array = PackedInt32Array(range(LETTER_COUNT))
	_add("順番どおり", arrived == [expected, expected] and slowest[0] <= int(MAX_LETTER_SECONDS * 1000.0),
			"いちばんおそい %d ミリ秒" % slowest[0])
	_wifi.delay = 0.0
	_wifi.jitter = 0.0
	_wifi.loss = 0.0


## 片方の機械だけが止まって弾がずれても、跳ね返る前に直る。stalled は止まるほう（0 ならホスト）。
func _check_stall(stalled: int) -> void:
	var bullet: Bullet = _fire(Bullet.SPEED, LONG_ANGLE)
	var from: Vector2 = bullet.position
	await _wait_until(func() -> bool: return _bullet(1) != null)
	await _wait(SETTLE_SECONDS)
	var shown: Bullet = _bullet(1)
	if shown == null:
		_add("止まる前の弾", false)
		return
	var stopped: Bullet = _bullet(stalled)
	stopped.set_physics_process(false)
	# 本当に止まった機械は、弾の場所も送らない・受け取らない。
	_plays[0]._battle.set_physics_process(false)
	var trail: PackedVector2Array = PackedVector2Array()
	for frame: int in int(STALL_SECONDS * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
	var before: float = shown.position.distance_to(bullet.position)
	stopped.set_physics_process(true)
	_plays[0]._battle.set_physics_process(true)
	for frame: int in Engine.physics_ticks_per_second:
		await get_tree().physics_frame
		trail.append(shown.position)
	var gap: float = shown.position.distance_to(bullet.position)
	var backward: float = 0.0
	for index: int in range(1, trail.size()):
		backward = maxf(backward, (trail[index - 1] - trail[index]).dot(bullet.direction))
	var off_path: float = _get_off_path(trail, [from, from + bullet.direction * 2000.0])
	_add("%sが止まる" % ["ホスト", "2P"][stalled], before >= Bullet.SPEED * STALL_SECONDS * 0.6
			and gap <= Bullet.SPEED * MAX_STALL_GAP_SECONDS and backward <= 0.0 and off_path <= MAX_OFF_PATH
			and bullet.get_bounces_left() == TEST_BOUNCES, "差 %.1f → %.1f px" % [before, gap])
	_worlds[0].remove_bullets_and_mines()
	await _wait(SETTLE_SECONDS)


## 跳ね返る高速弾の間に止まっても、直すときに角を切らず、壁にも入らない。
func _check_stalled_path(stalled: int) -> void:
	var bullet: Bullet = _fire(FAST_SPEED, BOUNCE_ANGLE)
	var path: Array[Vector2] = _record_path(bullet)
	await _wait_until(func() -> bool: return _bullet(1) != null)
	await _wait(SETTLE_SECONDS)
	var stopped: Bullet = _bullet(stalled)
	if stopped == null:
		_add("止まる前の弾", false)
		return
	var trail: PackedVector2Array = PackedVector2Array()
	stopped.set_physics_process(false)
	_plays[0]._battle.set_physics_process(false)
	var frame: int = 0
	while _bullet(1) != null:
		if frame == int(STALL_SECONDS * Engine.physics_ticks_per_second):
			stopped.set_physics_process(true)
			_plays[0]._battle.set_physics_process(true)
		frame += 1
		if is_instance_valid(bullet):
			trail.append(_bullet(1).position)
		await get_tree().physics_frame
	var off_path: float = _get_off_path(trail, path)
	_add("止まっても同じ道", path.size() == TEST_BOUNCES + 2 and off_path <= MAX_OFF_PATH, "道から %.2f px" % off_path)


## とぎれている間に、弾が消え、新しい弾と地雷が出て、壁が壊れても、もどったらすぐに同じになる。
func _check_battle_cut() -> void:
	var old: Bullet = _fire(Bullet.SPEED, LONG_ANGLE)
	await _wait(SETTLE_SECONDS)
	var shown_before: bool = _count(1, "Bullet") == 1
	_wifi.cut(BATTLE_CUT)
	await _wait(SETTLE_SECONDS)
	old.queue_free()
	# とぎれが終わるころにも、まだ飛んでいる弾。
	await _wait(SETTLE_SECONDS)
	var bullet: Bullet = _fire(Bullet.SPEED, LONG_ANGLE)
	_place_mine(MINE_SPOT)
	NetBattleHost.list_walls(_worlds[0])[0].destroy(MINE_SPOT)
	# もどる少し前に見る（ちょうど終わりに見ると、もう届き始めていることがある）。
	await _wait(BATTLE_CUT - SETTLE_SECONDS * 3.0)
	var hidden: bool = _count(1, "Mine") == 0 and _count(1, "BreakableWall") == 2
	await _wait(SETTLE_SECONDS + RECOVER_SECONDS)
	var same: bool = (_count(1, "Bullet") == 1 and _count(1, "Mine") == 1 and _count(1, "BreakableWall") == 1)
	var gap: float = _bullet(1).position.distance_to(bullet.position) if same and is_instance_valid(bullet) else INF
	_add("とぎれのあとの弾", shown_before and hidden and same and gap <= Bullet.SPEED * MAX_STALL_GAP_SECONDS,
			"差 %.1f px" % gap)
	_worlds[0].remove_bullets_and_mines()
	await _wait(SETTLE_SECONDS)


## とぎれが短ければ、部屋は切れない。
func _check_short_cut(seconds: float) -> void:
	_wifi.cut(seconds)
	# 切れるなら、とぎれが始まってから NOTICE_SECONDS の間に切れる。
	await _wait(NOTICE_SECONDS.y)
	_add("%.1f 秒のとぎれ" % seconds, _rooms[0].is_full() and _rooms[1].is_full())


## 相手が本当にいなくなったら、どちらも、長く待たせずに気づく。
func _check_vanished() -> void:
	var noticed: Array[float] = [0.0, 0.0]
	var from: int = Time.get_ticks_msec()
	for index: int in 2:
		_rooms[index].members_changed.connect(func() -> void:
			noticed[index] = float(Time.get_ticks_msec() - from) / 1000.0, CONNECT_ONE_SHOT)
	_wifi.cut(NOTICE_SECONDS.y * 2.0)
	var limit: int = from + int(NOTICE_SECONDS.y * 1000.0) + 1000
	while noticed.has(0.0) and Time.get_ticks_msec() < limit:
		await get_tree().process_frame
	_add("いなくなった相手", noticed.min() >= NOTICE_SECONDS.x and noticed.max() <= NOTICE_SECONDS.y,
			"%.1f 秒・%.1f 秒" % [noticed[0], noticed[1]])
