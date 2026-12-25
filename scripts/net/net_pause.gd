class_name NetPause
extends Node
## Wi-Fi の2人の一時停止を合わせる（仕様書 8-1）。どちらが止めても両方が止まり、止めた人が動かす。
## 決めるのはホストだけ。2P は ASK_PAUSE でたのみ、ホストの答え（PAUSE）が届いてから止まる。同時に押しても、
## ホストに先に届いたほうだけが「止めた人」になるので、2人の画面で食いちがわない。
## 例: 2P が Esc → ホストが「2P が止めている」と決める → 1P の画面に「2P が一時停止しています」。
## 面の番号（session）は付けない。止めるのは面ごとの出来事ではなく、切りかえの間に押した分も効くようにするため。

## 止めている人が変わった。
signal changed

## ホスト: いま止めてよいか（ゲームの画面が入れる。GAME OVER やリザルトの間は、止めても意味がない）。
var allows_pause: Callable = Callable()
var _room: NetRoom = null
## 止めている人（1P なら 1 のけた、2P なら 2 のけた。2人とも止めていることもある）。
var _holders: int = 0


func _init(room: NetRoom) -> void:
	name = "NetPause"
	_room = room
	_room.members_changed.connect(_on_members_changed)
	_room.mail.listen(NetMail.Topic.ASK_PAUSE, [TYPE_BOOL, TYPE_BOOL], _take_ask)
	_room.mail.listen(NetMail.Topic.PAUSE, [TYPE_INT], _take_holders)


## 自分が止める（wants が true）・動かす。forced は、相手がもう止めていても、自分も止めておくとき（アプリを離れたときなど。
## もどる前に、相手だけで動かしてしまわないように）。
func request(wants: bool, forced: bool = false) -> void:
	if not _room.is_full():
		return
	if _room.state == NetRoom.State.HOSTING:
		_decide(_room.my_number(), wants, forced)
	elif _room.state == NetRoom.State.JOINED:
		_room.mail.post(NetRoom.HOST_ID, NetMail.Topic.ASK_PAUSE, [wants, forced])
		_room.flush()


func is_paused() -> bool:
	return _holders != 0


## 自分が止めているか。
func is_own() -> bool:
	return _holders & _bit(_room.my_number()) != 0


## 止めている相手の番号（2 なら 2P）。相手が止めていなければ 0。
func other_number() -> int:
	for number: int in range(1, NetRoom.MAX_MEMBERS + 1):
		if number != _room.my_number() and _holders & _bit(number) != 0:
			return number
	return 0


static func _bit(number: int) -> int:
	return 1 << (number - 1) if number > 0 else 0


func _decide(number: int, wants: bool, forced: bool) -> void:
	var next: int = _holders
	if not wants:
		next &= ~_bit(number)
	elif allows_pause.is_valid() and bool(allows_pause.call()) and (_holders == 0 or forced):
		next |= _bit(number)
	if next == _holders:
		return
	_holders = next
	_room.mail.post(_room.members[NetPlay.GUEST_NUMBER - 1], NetMail.Topic.PAUSE, [_holders])
	# アプリを離れるときは、このあとすぐ動かなくなるので、いま送り出す。
	_room.flush()
	changed.emit()


func _on_members_changed() -> void:
	if not _room.is_full() and _holders != 0:
		_holders = 0
		changed.emit()


# --- NetMail で届く知らせ（中身を変えたら NetRoom.NET_VERSION を 1 ふやす）---

## 参加する側 → ホスト。
func _take_ask(wants: bool, forced: bool) -> void:
	var number: int = _room.members.find(multiplayer.get_remote_sender_id()) + 1
	if _room.state == NetRoom.State.HOSTING and number > 1:
		_decide(number, wants, forced)


## ホスト → 参加する側。
func _take_holders(holders: int) -> void:
	if _room.state != NetRoom.State.JOINED or holders < 0 or holders >= 1 << NetRoom.MAX_MEMBERS:
		return
	_holders = holders
	changed.emit()
