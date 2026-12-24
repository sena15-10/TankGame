class_name NetPlay
extends Node
## Wi-Fi の2人で、同じ面の戦車を合わせる（仕様書 8-1）。両方の機械が同じ面を作ってから使う。
## ・ホスト: 面をいつもどおり動かす。2P の自機だけ、届いた操作（NetInput）で動かす。戦車の様子を送る
## ・参加する側: 自分の操作を送る。戦車は自分では動かさず、届いた様子のとおりに見せる
## 動かすのをホストだけにするのは、敵がくじで動くので、別々に動かすと2人の画面が食いちがうため。
## 例: 2P が右へ倒す → ホストの 2P が右へ動く → その位置が届いて、2P の画面でも右へ動く。

## 1秒に送る回数。間は、参加する側がなめらかにつなぐ。
const SENDS_PER_SECOND: float = 30.0
const SEND_SECONDS: float = 1.0 / SENDS_PER_SECOND
## 参加する人の番号（いまは 2 人だけ）。
const GUEST_NUMBER: int = 2
## 1台ぶんの数: 番号・x・y・車体の向き・砲台の向き。
const TANK_VALUES: int = 5

## 参加する側の、自分の操作の読み方（キーボード・パッド・タッチ）。
var reader: PlayerInput = PlayerInput.for_player(1, 1)
var _room: NetRoom = null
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


func _init(room: NetRoom) -> void:
	name = "NetPlay"
	_room = room


## 面を合わせ始める。world は、両方で同じ面データから build したもの。
func start(world: World) -> void:
	_world = world
	_hosting = _room.state == NetRoom.State.HOSTING
	_tanks.clear()
	_views.clear()
	_blend = 1.0
	for player: Player in world.players:
		_tanks[_tanks.size()] = player
	for child: Node in world.get_children():
		if child is Tank and not child is Player:
			_tanks[_tanks.size()] = child as Tank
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


func stop() -> void:
	_world = null
	_tanks.clear()
	_views.clear()


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_world) or _room.members.size() < GUEST_NUMBER:
		return
	if not _hosting:
		_read_own_input()
		_show_tanks(delta)
	_send_left -= delta
	if _send_left > 0.0:
		return
	_send_left += SEND_SECONDS
	if _hosting:
		_take_tanks.rpc_id(_room.members[GUEST_NUMBER - 1], _pack_tanks())
	else:
		_take_input.rpc_id(NetRoom.HOST_ID, reader.move, reader.aim_direction, reader.fire_held,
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
		_was_firing = reader.fire_held
		if reader.mine_pressed:
			_mine_count += 1


func _pack_tanks() -> PackedFloat32Array:
	var values: PackedFloat32Array = PackedFloat32Array()
	for id: int in _tanks:
		var tank: Tank = _live_tank(id)
		if tank == null:
			continue
		var state: Vector4 = tank.get_view_state()
		values.append_array(PackedFloat32Array([float(id), state.x, state.y, state.z, state.w]))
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
func _take_input(move: Vector2, aim: Vector2, held: bool, fire_count: int, mine_count: int) -> void:
	# 部屋に入れていない相手の操作では、動かさない。
	if _hosting and _guest_input != null and _room.members.has(multiplayer.get_remote_sender_id()):
		_guest_input.receive(move, aim, held, fire_count, mine_count)


## ホスト → 参加する側。いる戦車ぜんぶの様子。入っていない番号の戦車は、撃破されたということ。
@rpc("authority", "call_remote", "unreliable_ordered")
func _take_tanks(values: PackedFloat32Array) -> void:
	if _hosting or not is_instance_valid(_world):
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
	_blend = 0.0
	for id: int in _views.keys():
		if seen.has(id):
			continue
		_views.erase(id)
		var tank: Tank = _live_tank(id)
		if tank != null:
			# 撃破の爆発・音・残りの数は、いつものしくみにまかせる。
			tank.take_hit()
