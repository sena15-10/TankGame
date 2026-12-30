class_name NetPlay
extends Node
## Wi-Fi の2人で、同じ面の戦車を合わせる（仕様書 8-1）。両方の機械が同じ面を作ってから使う。
## ・ホスト: 面をいつもどおり動かす。2P の自機だけ、届いた操作（NetInput）で動かす。戦車の様子を送る
## ・参加する側: 自分の操作を送る。戦車は自分では動かさず、届いた様子のとおりに見せる
## 動かすのをホストだけにするのは、敵がくじで動くので、別々に動かすと2人の画面が食いちがうため。
## 弾・地雷・壁などの出来事は、子の NetBattle が合わせる。
## 例: 2P が右へ倒す → ホストの 2P が右へ動く → その位置が届いて、2P の画面でも右へ動く。

## 1秒に送る回数。間は、参加する側がなめらかにつなぐ。
const SENDS_PER_SECOND: float = 30.0
const SEND_SECONDS: float = 1.0 / SENDS_PER_SECOND
## 参加する人の番号（いまは 2 人だけ）。
const GUEST_NUMBER: int = 2
## 1台ぶんの数: 番号・x・y・車体の向き・砲台の向き・姿と音の様子2つ（Tank.get_view_look）。
const TANK_VALUES: int = 7
## start の session を省いたときの値。前の面の次の番号にする。
const NEXT_SESSION: int = -1

## 参加する側の、自分の操作の読み方（キーボード・パッド・タッチ）。
var reader: PlayerInput = PlayerInput.for_player(1, 1)
var _room: NetRoom = null
var _battle: NetBattle = null
## いまの面の通し番号。前の面の操作や様子がおくれて届いたら、捨てられるように、いっしょに送る。
var _session: int = 0
var _world: World = null
var _hosting: bool = false
var _guest_input: NetInput = null
## 番号 → 戦車。番号は、自機・敵の順に面へ置いた順番（どちらの機械でも同じになる）。
var _tanks: Dictionary[int, Tank] = {}
## 番号 → [前の様子, 次の様子]（参加する側）。Vector4 は x・y・車体の向き・砲台の向き。
var _views: Dictionary[int, Array] = {}
var _blend: float = 1.0
var _send_left: float = 0.0
var _fire_count: int = 0
var _mine_count: int = 0
var _was_firing: bool = false
## 撃ったときのねらいと、それを送り続ける残りの時間（秒）。タッチでは、指を離すとねらいがすぐ消えるので、残しておかないと、
## 「撃つ」だけが届いて、ホストが前の向きのまま撃ってしまう。
var _shot_aim: Vector2 = Vector2.ZERO
var _shot_aim_left: float = 0.0


func _init(room: NetRoom) -> void:
	name = "NetPlay"
	_room = room
	_battle = NetBattle.new(room)
	add_child(_battle)
	# 人が入れかわったら、どちらの機械も 0 から数え直す（番号がずれたままだと、何も届かなくなるため）。
	_room.members_changed.connect(_reset_sessions)


## 面を合わせ始める。world は、両方で同じ面データから build したもの。
## session は面の通し番号で、両方で同じにする。省くと、start を呼んだ回数になる（1つの部屋で、両方が同じ回数だけ呼ぶ）。
## 参加する側が少しおくれて呼んでもよい。それまでの出来事は、NetBattle が取っておく。
func start(world: World, session: int = NEXT_SESSION) -> void:
	_session = _session + 1 if session == NEXT_SESSION else session
	_world = world
	_send_left = 0.0
	# 前の面で押した回数を残すと、次の面のはじめに、押していない1発が出てしまう。
	_fire_count = 0
	_mine_count = 0
	_was_firing = false
	_shot_aim_left = 0.0
	_hosting = _room.state == NetRoom.State.HOSTING
	_tanks.clear()
	_views.clear()
	_blend = 1.0
	for player: Player in world.players:
		_tanks[_tanks.size()] = player
	for child: Node in world.get_children():
		if child is Tank and not child is Player:
			_tanks[_tanks.size()] = child as Tank
	_battle.start(world, _tanks, _session)
	if _hosting:
		_guest_input = NetInput.new()
		if world.players.size() >= GUEST_NUMBER:
			world.players[GUEST_NUMBER - 1].input = _guest_input
		return
	for id: int in _tanks:
		_tanks[id].set_physics_process(false)
		var state: Vector4 = _tanks[id].get_view_state()
		_views[id] = [state, state]
	for player: Player in world.players:
		# エイム線は、自分の戦車にだけ出す。
		player.input = reader if player.player_number == _room.my_number() else NetInput.new()
		# 物理を止めた戦車は自分では付け直さないので、ここで。1P には、操作を入れかえる前の線が出たままになる。
		player.update_aim_line()


func stop() -> void:
	_battle.stop()
	if not _hosting:
		# もう様子が届かないので、走っていた戦車の音が鳴り続けないように。
		for id: int in _tanks:
			var tank: Tank = _live_tank(id)
			if tank != null:
				tank.stop_move_sound()
	_world = null
	_tanks.clear()
	_views.clear()


func _reset_sessions() -> void:
	# 面もはずす。番号だけ 0 に戻すと、入り直した人の古い面と、ホストの古い面が、同じ番号でつながってしまうため。
	_battle.reset()
	stop()
	_session = 0


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_world) or _room.members.size() < GUEST_NUMBER:
		return
	if not _hosting:
		_shot_aim_left = maxf(_shot_aim_left - delta, 0.0)
		if _world.can_process():
			_read_own_input()
		else:
			_rest_input()
		_show_tanks(delta)
	_send_left -= delta
	if _send_left > 0.0:
		return
	_send_left += SEND_SECONDS
	if _hosting:
		_take_tanks.rpc_id(_room.members[GUEST_NUMBER - 1], _session, _pack_tanks())
	else:
		_take_input.rpc_id(NetRoom.HOST_ID, _session, reader.move, _aim_to_send(), reader.fire_held,
				_fire_count, _mine_count)


## 送らないフレームに押しても数えられるよう、操作は毎フレーム読む。
func _read_own_input() -> void:
	for id: int in _tanks:
		var own: Player = _live_tank(id) as Player
		if own == null or own.player_number != _room.my_number():
			continue
		reader.read(own)
		own.update_aim_line()
		if reader.fire_held and not _was_firing:
			_fire_count += 1
			_shot_aim = reader.aim_direction
			_shot_aim_left = NetInput.SHOT_KEEP_SECONDS
		_was_firing = reader.fire_held
		if reader.mine_pressed:
			_mine_count += 1


## 送るねらい。いまねらっていなくても、撃ったばかりなら、撃ったときのねらいにする。
func _aim_to_send() -> Vector2:
	if reader.aim_direction.is_zero_approx() and _shot_aim_left > 0.0:
		return _shot_aim
	return reader.aim_direction


## 面が止まっている間（開始表示など）に押した分は送らない。送ると、動き出したとたんに1発出てしまうため。
func _rest_input() -> void:
	reader.move = Vector2.ZERO
	reader.fire_held = false
	reader.mine_pressed = false
	_was_firing = false


func _pack_tanks() -> PackedFloat32Array:
	var values: PackedFloat32Array = PackedFloat32Array()
	for id: int in _tanks:
		var tank: Tank = _live_tank(id)
		if tank == null:
			continue
		var state: Vector4 = tank.get_view_state()
		var look: Vector2 = tank.get_view_look()
		values.append_array(PackedFloat32Array([float(id), state.x, state.y, state.z, state.w, look.x, look.y]))
	return values


## 前に届いた様子から、次の様子まで、送る間隔をかけて動かす（30 回/秒でも、がたつかないように）。
func _show_tanks(delta: float) -> void:
	_blend = minf(_blend + delta / SEND_SECONDS, 1.0)
	for id: int in _views:
		var tank: Tank = _live_tank(id)
		if tank != null:
			tank.show_view_state(_mix(_views[id][0], _views[id][1], _blend))


func _mix(from: Vector4, to: Vector4, weight: float) -> Vector4:
	return Vector4(lerpf(from.x, to.x, weight), lerpf(from.y, to.y, weight),
			lerp_angle(from.z, to.z, weight), lerp_angle(from.w, to.w, weight))


## 番号の戦車。もう撃破されていれば null。
func _live_tank(id: int) -> Tank:
	var tank: Variant = _tanks.get(id)
	if not is_instance_valid(tank) or (tank as Tank).is_queued_for_deletion():
		return null
	return tank as Tank


# --- 通信の関数（中身を変えたら NetRoom.NET_VERSION を 1 ふやす）---

## 参加する側 → ホスト。古い操作があとから届いたら捨てる（unreliable_ordered）。
@rpc("any_peer", "call_remote", "unreliable_ordered")
func _take_input(session: int, move: Vector2, aim: Vector2, held: bool, fire_count: int,
		mine_count: int) -> void:
	# 部屋に入れていない相手の操作や、前の面の操作では、動かさない。
	if (_hosting and session == _session and _guest_input != null
			and _room.members.has(multiplayer.get_remote_sender_id())):
		_guest_input.receive(move, aim, held, fire_count, mine_count)


## ホスト → 参加する側。いる戦車ぜんぶの様子。入っていない番号の戦車は、撃破されたということ。
@rpc("authority", "call_remote", "unreliable_ordered")
func _take_tanks(session: int, values: PackedFloat32Array) -> void:
	# 前の面の様子を使うと、そこで撃破されていた番号の戦車が、新しい面で爆発してしまう。
	if _hosting or session != _session or not is_instance_valid(_world):
		return
	# こわれた並びも同じ。「入っていない＝撃破」と読みちがえないよう、まるごと捨てる。
	if values.size() % TANK_VALUES != 0 or not NetBattle.are_sane(values):
		return
	var seen: Dictionary[int, bool] = {}
	for start_at: int in range(0, values.size() - TANK_VALUES + 1, TANK_VALUES):
		var id: int = int(values[start_at])
		if not _views.has(id):
			continue
		seen[id] = true
		var shown: Vector4 = _mix(_views[id][0], _views[id][1], _blend)
		_views[id] = [shown, Vector4(values[start_at + 1], values[start_at + 2], values[start_at + 3],
				values[start_at + 4])]
		var seen_tank: Tank = _live_tank(id)
		if seen_tank != null:
			seen_tank.show_view_look(Vector2(clampf(values[start_at + 5], 0.0, 1.0), values[start_at + 6]))
	_blend = 0.0
	for id: int in _views.keys():
		# 撃破の知らせを受けたゲームが、その場で stop() を呼ぶこともあるので、まだあるかも見る。
		if seen.has(id) or not _views.has(id):
			continue
		var tank: Tank = _live_tank(id)
		if tank != null:
			# 爆発と「×」の跡が、つなぎの途中の位置でなく、最後に届いた位置に出るように。
			tank.show_view_state(_views[id][1])
			# 撃破の爆発・音・残りの数は、いつものしくみにまかせる。
			tank.take_hit()
			# ミスで面が止まったあとに届いても、爆発は最後まで見せる（World.freeze と同じ決まり）。
			if is_instance_valid(_world) and _world.process_mode == Node.PROCESS_MODE_DISABLED:
				_world.freeze()
		_views.erase(id)
