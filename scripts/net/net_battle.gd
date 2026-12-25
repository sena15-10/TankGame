class_name NetBattle
extends Node
## Wi-Fi の2人で、弾・地雷・壊れる壁・爆発を合わせる（仕様書 8-1）。NetPlay が子に持つ。
## ホストの面で起きた出来事（NetBattleHost が見つける）を、起きた順に送り、参加する側で見せる（NetBattleView）。
## 戦車の位置とちがい、出来事は1つでも抜けると弾が残り続けたりするので、必ず順番どおりに届く知らせ（NetMail）を使う。
## 例: ホストで弾が出る → BULLET → 参加する側で、同じ所から同じ弾が飛ぶ → ホストで消える → GONE → 消える。
## 弾は参加する側でも自分で飛ぶが、どちらかの機械が一瞬止まると、止まった分だけずれる。そこで、ときどきホストの弾の場所も送り、
## ずれていれば直す（こちらは1つ抜けても次で直るので、届かなくてもよい通信にする）。

## 出来事の種類。右は、いっしょに送る数の並び。種類や並びを変えたら NetRoom.NET_VERSION を 1 ふやす。
enum Event {
	BULLET,  ## 弾が出た: 番号・x・y・向きx・向きy・速さ・跳ね返れる回数・撃った戦車の番号（分からなければ -1）
	BOUNCE,  ## 弾が跳ね返った: 番号・残り回数・x・y・新しい向きx・向きy
	MINE,  ## 地雷が置かれた: 番号・置いた戦車の番号・x・y
	GONE,  ## 弾か地雷が、そのまま消えた: 番号
	EXPLODE,  ## 地雷が爆発した: 番号
	WALL,  ## 壊れる壁が壊れた: 壁の番号・爆風の中心x・y
	EFFECT,  ## その場かぎりの絵や音: 種類（Effect）・x・y・向きx・向きy
	RUN,  ## 面が動いている（1）・止まっている（0。一時停止や、ミスが決まったとき）
}
enum Effect { MUZZLE, FIRE_SOUND, FIRE_FAST_SOUND, BURST, CANCEL }

const VALUE_COUNTS: Dictionary[Event, int] = {
	Event.BULLET: 8, Event.BOUNCE: 6, Event.MINE: 4, Event.GONE: 1, Event.EXPLODE: 1,
	Event.WALL: 3, Event.EFFECT: 5, Event.RUN: 1,
}
## 面の用意ができるまで取っておく出来事の数の上限（こわれた相手が送り続けても、メモリを使い切らないように）。
const MAX_WAITING: int = 1000
const MSEC_PER_SECOND: float = 1000.0
## 弾の場所を送る間（秒）。
const SYNC_SECONDS: float = 0.2
## 弾1つぶんの数: 番号・残り回数・x・y。
const SYNC_VALUES: int = 4
## 届いた数（場所・向き・番号など）の大きさの上限。面は 832×576 なので、これより大きい数は、こわれた知らせだけ。
## 使うと、弾をとても遠くまで飛ばそうとして、画面が動かなくなる。
const MAX_VALUE: float = 100000.0


## 面の用意ができる前に届いた出来事。
class Waiting extends RefCounted:
	var session: int
	var event: Event
	var values: PackedFloat32Array
	var arrived_msec: int


var _room: NetRoom = null
var _session: int = 0
var _host: NetBattleHost = null
var _view: NetBattleView = null
var _waiting: Array[Waiting] = []
var _sync_left: float = 0.0


func _init(room: NetRoom) -> void:
	name = "NetBattle"
	_room = room
	# 一時停止の間も動かして、面が止まったことを相手に知らせる。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_room.mail.listen(NetMail.Topic.BATTLE, [TYPE_INT, TYPE_INT, TYPE_PACKED_FLOAT32_ARRAY], _take_event)


## 面を合わせ始める。session は面の通し番号で、両方の機械で同じ。前の面の出来事が、おくれて届いたと分かるように使う。
func start(world: World, tanks: Dictionary[int, Tank], session: int) -> void:
	stop()
	_session = session
	if _room.state == NetRoom.State.HOSTING:
		_host = NetBattleHost.new(world, tanks, send)
		return
	_view = NetBattleView.new(world, tanks)
	var waiting: Array[Waiting] = _waiting
	_waiting = []
	# 待たせた出来事は、届いた時刻のとおりに早送りする。出来事と出来事の間の時間だけ弾と地雷を進ませるので、
	# 途中で跳ね返った弾も、ホストの面が止まっていた時間も、そのまま合う。
	var shown_msec: int = 0
	for item: Waiting in waiting:
		if item.session == session:
			_view.advance(float(item.arrived_msec - shown_msec) / MSEC_PER_SECOND)
			shown_msec = item.arrived_msec
			_view.apply(item.event, item.values)
		elif item.session > session:
			_waiting.append(item)
	_view.advance(float(Time.get_ticks_msec() - shown_msec) / MSEC_PER_SECOND)


func stop() -> void:
	if _host != null:
		_host.stop()
	_host = null
	_view = null


## 部屋の人が入れかわったとき。番号を数え直すので、取っておいた出来事も使わない。
func reset() -> void:
	if _view != null:
		# もう「消えた」の知らせは来ないので、残すと、地雷がいつまでも点滅して鳴り続けるため。
		_view.clear()
	stop()
	_session = 0
	_waiting.clear()


func _physics_process(delta: float) -> void:
	if _host != null:
		_host.check_running()
		_sync_left -= delta
		if _sync_left <= 0.0:
			_sync_left = SYNC_SECONDS
			_send_bullets()
	elif _view != null:
		_view.keep_up(delta)


func _send_bullets() -> void:
	var values: PackedFloat32Array = _host.pack_bullets()
	if not values.is_empty() and _room.is_full():
		_take_bullets.rpc_id(_room.members[NetPlay.GUEST_NUMBER - 1], _session, values)


## ホスト: 参加する側へ送る。
func send(event: Event, values: PackedFloat32Array) -> void:
	# 面を片づける途中（木から外れたあと）や、相手がいないときは送れない。
	if is_inside_tree() and _room.state == NetRoom.State.HOSTING and _room.is_full():
		_room.mail.post(_room.members[NetPlay.GUEST_NUMBER - 1], NetMail.Topic.BATTLE, [_session, event, values])


## 数の並びが、その種類の決まりどおりか。値の中身（番号があるかなど）は NetBattleView が確かめる。
static func is_valid(event: int, values: PackedFloat32Array) -> bool:
	return VALUE_COUNTS.has(event) and values.size() == VALUE_COUNTS[event as Event] and are_sane(values)


## どの数も、本当のゲームで出る大きさか。
static func are_sane(values: PackedFloat32Array) -> bool:
	for value: float in values:
		# 「大きければ」と書くと、数でない値（NAN）が通ってしまう。
		if not absf(value) <= MAX_VALUE:
			return false
	return true


# --- 通信の関数と、NetMail で届く知らせ（中身を変えたら NetRoom.NET_VERSION を 1 ふやす）---

## ホスト → 参加する側。いま飛んでいる弾の場所。古いものがあとから届いたら捨てる（unreliable_ordered）。
@rpc("authority", "call_remote", "unreliable_ordered")
func _take_bullets(session: int, values: PackedFloat32Array) -> void:
	if (_room.state == NetRoom.State.JOINED and session == _session and _view != null
			and values.size() % SYNC_VALUES == 0 and are_sane(values)):
		_view.follow(values)


## ホスト → 参加する側。
func _take_event(session: int, event: int, values: PackedFloat32Array) -> void:
	if _room.state != NetRoom.State.JOINED or not is_valid(event, values):
		return
	if session == _session and _view != null:
		_view.apply(event as Event, values)
	elif session > _session and _waiting.size() < MAX_WAITING:
		# ホストのほうが先に次の面を始めた。こちらの用意ができたら見せる。
		var item: Waiting = Waiting.new()
		item.session = session
		item.event = event as Event
		item.values = values
		item.arrived_msec = Time.get_ticks_msec()
		_waiting.append(item)
