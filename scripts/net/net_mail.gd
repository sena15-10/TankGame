class_name NetMail
extends Node
## 部屋の人へ、知らせを「1つも抜けず、出した順に」届ける。弾や地雷の出来事・面の流れ・一時停止に使う（仕様書 8-1）。NetRoom が子に持つ。
## Godot（ENet）にも同じ約束の送り方（reliable）があるが、届かないと、待つ時間を2倍ずつ延ばして送り直す。そのため、
## Wi-Fi が3秒とぎれると、もどってからも何秒も届かず、戦車は動くのに弾だけが止まって見えた。
## ここでは、「届いた」の返事が来るまで、まだのものをまとめて、いつも同じ短い間で送り直す。
## 例: 1・2・3 を出す → 2 の通信だけなくなる → 相手は 1 を使い、3 は取っておく → 少しあとに 2・3 がもう一度届く → 2、3 の順に使う。
## 出す知らせがないときも、ときどき返事だけを送る。それも来なくなったら、相手がいなくなったと分かる（lost_msec）。
## 返事は、2P の操作の通信（30 回/秒）には乗せず、自分で送る。操作は一時停止や面の切りかえの間は止まるので、
## 乗せると、その間の知らせがいつまでも「届いていない」ことになるため。

## 知らせの種類。種類や中身を変えたら NetRoom.NET_VERSION を 1 ふやす。
enum Topic { START, ANSWER, STEP, ASK_PAUSE, PAUSE, AWAY, BATTLE }

## 返事がないとき、送り直すまでの時間（ミリ秒）。面の速さ（time_scale）で変わらないよう、時計で測る。
const RESEND_MSEC: int = 100
## 出す知らせがなくても、これだけたったら返事を送る（ミリ秒）。
const BEAT_MSEC: int = 500
## 1回の通信に入れる大きさの目安（バイト）。大きすぎると、とちゅうで分けられて、1つなくなるだけで全部が届かなくなる。
const PACKET_BYTES: int = 1000
## 一度に送る通信の数の上限。長くとぎれて、たくさんたまったときに、細い Wi-Fi をふさがないように。
const MAX_PACKETS: int = 4
## 返事を待つ知らせの数の上限。ここまでたまったら、もう追いつけないので、切れたことにする。
const MAX_WAITING: int = 2000


## 相手1人ぶんの、出す知らせと届いた知らせ。
class Box extends RefCounted:
	## まだ「届いた」の返事がない知らせ（[種類, 値…]。古い順）と、それぞれの大きさ（バイト）。
	var queue: Array[Array] = []
	var sizes: Array[int] = []
	## queue の先頭の番号（知らせは 1 から数える）。
	var first: int = 1
	## 一度でも送った、いちばん新しい番号。
	var sent_number: int = 0
	var sent_msec: int = 0
	## まだ一度も送っていない知らせがあるか。
	var is_fresh: bool = false
	## ここまでは、抜けなく届いて使った、という番号。
	var received: int = 0
	## 前の番号より先に届いた知らせ（番号 → 知らせ）。
	var early: Dictionary[int, Array] = {}
	var owes_answer: bool = false
	## 最後に何か送った時刻と、最後に何か届いた時刻。
	var spoke_msec: int = 0
	var heard_msec: int = Time.get_ticks_msec()


## 種類ごとの受け取り手と、値の型（こわれた知らせで止まらないよう、渡す前に確かめる）。
class Listener extends RefCounted:
	var types: Array[int] = []
	var callable: Callable


## 何も届かなくなってから、切れたことにするまでの時間（ミリ秒）。NetRoom.set_patient で変える。
var lost_msec: int = NetRoom.LOST_MSEC
var _room: NetRoom = null
## 相手の通信の番号 → 箱。
var _boxes: Dictionary[int, Box] = {}
var _listeners: Dictionary[int, Listener] = {}


func _init(room: NetRoom) -> void:
	name = "NetMail"
	_room = room
	# 一時停止を知らせるのもここなので、止まっている間も送る。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_room.members_changed.connect(_on_members_changed)


## topic の知らせが届いたら callable を呼ぶ。types は値の型（TYPE_INT など）の並び。
## 呼ばれた中では、いつもの通信の関数と同じく、multiplayer.get_remote_sender_id() で送った人が分かる。
func listen(topic: Topic, types: Array[int], callable: Callable) -> void:
	var listener: Listener = Listener.new()
	listener.types = types
	listener.callable = callable
	_listeners[topic] = listener


## id の人へ出す。同じフレームで出したものは、フレームの終わりにまとめて送る。
func post(id: int, topic: Topic, values: Array) -> void:
	if not _room.members.has(id) or id == multiplayer.get_unique_id():
		return
	var box: Box = _box(id)
	if box.queue.size() >= MAX_WAITING:
		# 弾が出た合図の途中などで部屋を閉じると、面がおかしくなるので、少しあとにする。
		_room.give_up.call_deferred(id)
		return
	var letter: Array = [topic]
	letter.append_array(values)
	box.queue.append(letter)
	box.sizes.append(var_to_bytes(letter).size())
	box.is_fresh = true


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_msec()
	# 切れたことにすると箱がなくなるので、番号の写しで回す。
	for id: int in _boxes.keys():
		if _boxes.has(id) and now - _boxes[id].heard_msec > lost_msec:
			_room.give_up(id)
	send_now()


## 送るものがあれば、いま送る。
func send_now() -> void:
	for id: int in _boxes:
		_send(id, _boxes[id])


func _send(id: int, box: Box) -> void:
	var now: int = Time.get_ticks_msec()
	var sent: bool = false
	if not box.queue.is_empty():
		if now - box.sent_msec >= RESEND_MSEC:
			sent = _send_letters(id, box, MAX_PACKETS)
		elif box.is_fresh and _count_fitting(box, 0) == box.queue.size():
			# 出たばかりの知らせは待たせない。まだ返事のない前の知らせも付けて、なくなった分を早く埋める。
			# たまりすぎて1回に入らないときは、毎フレーム送ると多すぎるので、上の決まった間に送る。
			sent = _send_letters(id, box, 1)
	if sent:
		box.sent_msec = now
		box.is_fresh = false
	elif box.owes_answer or now - box.spoke_msec >= BEAT_MSEC:
		_take_mail.rpc_id(id, box.received, 0, [])
	else:
		return
	box.spoke_msec = now
	box.owes_answer = false


func _send_letters(id: int, box: Box, packets: int) -> bool:
	var at: int = 0
	for packet: int in packets:
		var count: int = _count_fitting(box, at)
		if count == 0:
			break
		_take_mail.rpc_id(id, box.received, box.first + at, box.queue.slice(at, at + count))
		at += count
	box.sent_number = maxi(box.sent_number, box.first + at - 1)
	return at > 0


## queue の from 番目から、1回の通信に入る数。大きすぎる知らせも、1つなら送る。
func _count_fitting(box: Box, from: int) -> int:
	var bytes: int = 0
	var count: int = 0
	while from + count < box.queue.size():
		bytes += box.sizes[from + count]
		if count > 0 and bytes > PACKET_BYTES:
			break
		count += 1
	return count


func _box(id: int) -> Box:
	if not _boxes.has(id):
		_boxes[id] = Box.new()
	return _boxes[id]


## 入った人の箱を作り（何も届かない時間を、いまから数える）、いなくなった人の箱は捨てる。入り直した人とは、1番から数え直す。
func _on_members_changed() -> void:
	for id: int in _boxes.keys():
		if not _room.members.has(id):
			_boxes.erase(id)
	for id: int in _room.members:
		if id != multiplayer.get_unique_id():
			_box(id)


## 相手は number までを使い終わった。
func _take_answer(box: Box, number: int) -> void:
	# まだ出していない番号は、こわれた返事。
	if number < box.first or number > box.sent_number:
		return
	var count: int = number - box.first + 1
	box.queue = box.queue.slice(count)
	box.sizes = box.sizes.slice(count)
	box.first = number + 1
	if box.first + box.queue.size() - 1 > box.sent_number:
		# 一度に送れなかった残りがある。通信はもどったので、次の間を待たずに続きを送る。
		box.sent_msec = 0


func _deliver(letter: Array) -> void:
	if letter.is_empty() or typeof(letter[0]) != TYPE_INT or not _listeners.has(letter[0]):
		return
	var listener: Listener = _listeners[letter[0]]
	var values: Array = letter.slice(1)
	if values.size() != listener.types.size():
		return
	for index: int in values.size():
		if typeof(values[index]) != listener.types[index]:
			return
	listener.callable.callv(values)


# --- 通信の関数（中身を変えたら NetRoom.NET_VERSION を 1 ふやす）---

## どちらからも送る。received は「ここまで届いた」の返事、first は letters の先頭の番号。letters が空なら、返事だけ。
@rpc("any_peer", "call_remote", "unreliable")
func _take_mail(received: int, first: int, letters: Array) -> void:
	var sender: int = multiplayer.get_remote_sender_id()
	# 参加する側が「部屋に入れた」の知らせより先に受け取った分は、返事をせずに捨てる（すぐに送り直されてくる）。
	if not _room.members.has(sender):
		return
	var box: Box = _box(sender)
	box.heard_msec = Time.get_ticks_msec()
	_take_answer(box, received)
	if letters.is_empty() or first < 1:
		return
	box.owes_answer = true
	for index: int in letters.size():
		var number: int = first + index
		if number > box.received and number <= box.received + MAX_WAITING:
			box.early[number] = letters[index] if letters[index] is Array else []
	# 知らせを使った中で部屋を出ると、箱がなくなる。そのあとの分は、もう使わない。
	while box.early.has(box.received + 1) and _boxes.get(sender) == box:
		box.received += 1
		var letter: Array = box.early[box.received]
		box.early.erase(box.received)
		_deliver(letter)
