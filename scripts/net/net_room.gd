class_name NetRoom
extends Node
## 同じ Wi-Fi の中で、いっしょに遊ぶ「部屋」（仕様書 8-1）。ホストが部屋を作り、ほかの人が入る。
## ここが受け持つのは、つなぐ・版を確かめる・何P かを決める・切れたことを知らせる、まで。
## 戦車や弾を合わせるしくみは、別のノードに分ける（下の「通信の関数」を増やさないため）。
## 例: PC が host_room() → スマホが join_room("192.168.1.23") → 版が同じなら、両方で members が [1, スマホの番号]。
## 使い方: どの機械でも同じ場所（同じ名前）に置く（Godot は、相手の同じ場所のノードに命令を届けるため）。

## 部屋にいる人が変わった（ホストの members と、入っている人の members は同じになる）。
## 部屋を出た・切れたときも、だれもいなくなったので出す（面を合わせるしくみが、片づけられるように）。
signal members_changed
## 部屋に入れた（参加する側だけ）。
signal joined
## 部屋に入れなかった・部屋が終わった。message は、そのまま画面に出せる文。
signal closed(message: String)

enum State { IDLE, HOSTING, JOINING, JOINED }

## 通信の決まりの版。通信の中身を変えたら 1 ふやす（ちがう版どうしで遊んで、画面がずれないように）。
const NET_VERSION: int = 5
const PORT: int = 28460
## 部屋の人数の上限。まず 2 人で作る。
const MAX_MEMBERS: int = 2
## 上限より多くつなげる数。「いっぱいです」と伝えるには、いちどつながる必要があるため。
const EXTRA_CONNECTIONS: int = 2
## 入ろうとしてから、あきらめるまでの時間（秒）。
const JOIN_TIMEOUT: float = 6.0
## 断った相手や、版を言ってこない相手を、切るまでの時間（秒）。断る文が届くだけの間をあける。
const KICK_SECONDS: float = 1.0
const HELLO_SECONDS: float = 5.0
const HOST_ID: int = 1
## 急に電源が切れた・Wi-Fi から外れたとき、何も届かなくなってから、切れたことにするまでの時間（ミリ秒）。長すぎると、
## 動かない相手と戦い続けることになる。短すぎると、6 秒くらいまでの Wi-Fi のとぎれや、面を作るのに時間のかかる、
## おそいスマホで切れてしまう。時間を見るのは NetMail。ENet にまかせると、間を2倍ずつ延ばして聞き直すときにしか見ないので、
## もう通信がもどっているのに切れたり、いなくなった相手に 13 秒たっても気づかなかったりする。
const LOST_MSEC: int = 10000
## 相手がアプリを離れている間は、これだけ待つ（ミリ秒）。
const PATIENT_MSEC: int = 60000
## 返事がないとき、待つ時間を何倍まで延ばしながら送り直すか（ENet のもとの値と同じ）。
const RESEND_LIMIT: int = 32
## ENet は、返事の来る速さがばらつくと、戦車の様子のような「届かなくてもよい通信」を、自分からへらして送らなくなる。
## 小さい通信を決まった回数しか送らないので、へらさない（へらすと、2P の画面の戦車が止まって見えたり、倒した敵が残ったりする）。
## 見直す間（ミリ秒。ENet のもとの値と同じ）・1回にふやす量（同じく）・1回にへらす量。
const THROTTLE_MSEC: int = 5000
const THROTTLE_UP: int = 2
const THROTTLE_DOWN: int = 0

const TEXT_CANNOT_HOST: String = "部屋を作れませんでした。\nこのゲームを2つ開いていないか確かめてください"
const TEXT_CANNOT_JOIN: String = "部屋が見つかりませんでした。\n同じ Wi-Fi か、アドレスが合っているか確かめてください"
const TEXT_NO_ANSWER: String = "部屋から返事がありません。\n両方のゲームを同じ版にしてください"
const TEXT_HOST_LEFT: String = "ホストとの通信が切れました"
const TEXT_VERSION: String = "ゲームの版がちがいます。\n両方を同じ版にしてください"
const TEXT_FULL: String = "この部屋は、もういっぱいです"

var state: State = State.IDLE
## 部屋にいる人の通信の番号。並び順が 1P・2P になる（ホストがいつも 1P）。
var members: Array[int] = []
## 待ち受ける場所。"*" はどこからでも。確認用シーンは、この機械の中だけ（127.0.0.1）にする。
var bind_address: String = "*"
## 部屋の人へ、順番どおりに必ず届ける知らせ。
var mail: NetMail = NetMail.new(self)
var _join_left: float = 0.0
## つながったが、まだ部屋に入れていない相手 → 切るまでの残り（秒）。
var _pending: Dictionary[int, float] = {}


func _init() -> void:
	add_child(mail)


func _ready() -> void:
	# 一時停止の間も、通信が切れたことに気づけるように。
	process_mode = Node.PROCESS_MODE_ALWAYS
	# 話すのはホストとだけなので、参加する人どうしの中継は止める（切れたばかりの相手にも送ろうとして、エラーが出るため）。
	(multiplayer as SceneMultiplayer).server_relay = false
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_close.bind(TEXT_CANNOT_JOIN))
	multiplayer.server_disconnected.connect(_close.bind(TEXT_HOST_LEFT))


func _exit_tree() -> void:
	leave()


func _process(delta: float) -> void:
	if state == State.JOINING:
		_join_left -= delta
		if _join_left <= 0.0:
			var connected: bool = (multiplayer.multiplayer_peer.get_connection_status()
					== MultiplayerPeer.CONNECTION_CONNECTED)
			_close(TEXT_NO_ANSWER if connected else TEXT_CANNOT_JOIN)
	for id: int in _pending.keys():
		_pending[id] -= delta
		if _pending[id] <= 0.0:
			_pending.erase(id)
			_disconnect(id)


## 部屋を作る。作れなければ closed で理由を知らせて false。
func host_room(port: int = PORT) -> bool:
	leave()
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	peer.set_bind_ip(bind_address)
	if peer.create_server(port, MAX_MEMBERS - 1 + EXTRA_CONNECTIONS) != OK:
		closed.emit(TEXT_CANNOT_HOST)
		return false
	multiplayer.multiplayer_peer = peer
	state = State.HOSTING
	members = [HOST_ID]
	members_changed.emit()
	return true


## address の部屋に入る。入れたら joined、だめなら closed を出す。
func join_room(address: String, port: int = PORT) -> void:
	leave()
	var peer: ENetMultiplayerPeer = ENetMultiplayerPeer.new()
	if not address.is_valid_ip_address() or peer.create_client(address, port) != OK:
		closed.emit(TEXT_CANNOT_JOIN)
		return
	multiplayer.multiplayer_peer = peer
	state = State.JOINING
	_join_left = JOIN_TIMEOUT


## 部屋を出る（ホストなら部屋を終わりにする）。自分で出たときは closed を出さない。
func leave() -> void:
	if state == State.IDLE:
		return
	state = State.IDLE
	members.clear()
	_pending.clear()
	multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	members_changed.emit()


## 自分が何P か（1 から）。部屋にいなければ 0。
func my_number() -> int:
	return members.find(multiplayer.get_unique_id()) + 1 if state != State.IDLE else 0


## ホスト: id の人を部屋から出す（返事がないときなど）。
func drop_member(id: int) -> void:
	if state != State.HOSTING or not members.has(id) or id == HOST_ID:
		return
	# 切れた知らせを待たずに外す。待つ間に、もう切った相手へ様子を送ると、エラーが出るため。
	members.erase(id)
	_disconnect(id)
	_send_members()


## 何も届かなくなったので、id の人とは切れたことにする（NetMail が気づいたとき）。
func give_up(id: int) -> void:
	if state == State.HOSTING:
		drop_member(id)
	elif state == State.JOINED:
		_close(TEXT_HOST_LEFT)


## 送る前のものを、いますぐ送り出す（アプリを離れるときなど、次のフレームが来ないかもしれないとき）。
func flush() -> void:
	var peer: ENetMultiplayerPeer = multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer != null and peer.host != null:
		mail.send_now()
		peer.host.flush()


## 返事がなくても、長く待つ（patient が true）か、ふだんどおりに切れたことにするか。
func set_patient(patient: bool) -> void:
	mail.lost_msec = PATIENT_MSEC if patient else LOST_MSEC


## ENet が自分から切れたことにするまでの時間。部屋にいる間は、NetMail より先に切らないよう、いちばん長くしておく。
func _set_enet_timeout(id: int, msec: int) -> void:
	var peer: ENetMultiplayerPeer = multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer != null and multiplayer.get_peers().has(id):
		peer.get_peer(id).set_timeout(RESEND_LIMIT, msec, msec)


func _disconnect(id: int) -> void:
	# 返事のない相手の席が、長くふさがったままにならないように（次の人が入れなくなるため）。
	_set_enet_timeout(id, int(KICK_SECONDS * 1000.0))
	multiplayer.multiplayer_peer.disconnect_peer(id)


func is_full() -> bool:
	return members.size() >= MAX_MEMBERS


func _close(message: String) -> void:
	if state == State.IDLE:
		return
	leave()
	closed.emit(message)


func _on_peer_connected(id: int) -> void:
	var peer: ENetMultiplayerPeer = multiplayer.multiplayer_peer as ENetMultiplayerPeer
	peer.get_peer(id).throttle_configure(THROTTLE_MSEC, THROTTLE_UP, THROTTLE_DOWN)
	_set_enet_timeout(id, PATIENT_MSEC)
	if state == State.HOSTING:
		_pending[id] = HELLO_SECONDS


func _on_peer_disconnected(id: int) -> void:
	_pending.erase(id)
	if state == State.HOSTING and members.has(id):
		members.erase(id)
		_send_members()


func _on_connected() -> void:
	_say_hello.rpc_id(HOST_ID, NET_VERSION)


## 入れてよい人みんなに、いまの並びを知らせる（断る途中の人には送らない）。
func _send_members() -> void:
	for id: int in members:
		if id != HOST_ID:
			_take_members.rpc_id(id, PackedInt32Array(members))
	set_patient(false)
	members_changed.emit()


# --- 通信の関数 ---
# この3つは、名前・引数・種類を変えない。変えると、古い版の相手に「版がちがいます」と伝えられなくなる。

## 参加する側 → ホスト。自分の版を伝えて、入れてもらう。
@rpc("any_peer", "call_remote", "reliable")
func _say_hello(version: int) -> void:
	var id: int = multiplayer.get_remote_sender_id()
	if state != State.HOSTING or members.has(id):
		return
	if version != NET_VERSION or is_full():
		_refuse.rpc_id(id, TEXT_VERSION if version != NET_VERSION else TEXT_FULL)
		# 何度言ってきても、切る時刻を先へ延ばさない（ずっと席をふさがれないように）。
		_pending[id] = minf(_pending.get(id, KICK_SECONDS), KICK_SECONDS)
		return
	_pending.erase(id)
	members.append(id)
	_send_members()


## ホスト → 参加する側。いま部屋にいる人の並び。
@rpc("authority", "call_remote", "reliable")
func _take_members(ids: PackedInt32Array) -> void:
	if state != State.JOINING and state != State.JOINED:
		return
	members.assign(Array(ids))
	var first: bool = state == State.JOINING
	state = State.JOINED
	set_patient(false)
	if first:
		joined.emit()
	members_changed.emit()


## ホスト → 参加する側。入れないわけ。
@rpc("authority", "call_remote", "reliable")
func _refuse(message: String) -> void:
	_close(message)
