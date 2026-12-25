class_name NetAway
extends Node
## スマホで、アプリを少しの間離れても（電話・通知など）、部屋が切れないようにする（仕様書 8-1）。
## 離れたアプリは動かなくなり、返事をしなくなる。ふだんは 10 秒ほどで「切れた」ことになるので（NetRoom.LOST_MSEC）、離れる前に相手へ知らせ、
## もどるまで、両方で長く待つ。ゲームを止めるのは NetPause が受け持つ。

## もどってからも、これだけは長く待つ（ミリ秒）。離れていた間に送った分の返事は、もどってから届き始める。もどったとたんに
## 待つ時間を短くすると、その返事を読む前に「ずっと返事がない」とみなされて、切れてしまうため。
const RECOVER_MSEC: int = 5000

var _room: NetRoom = null
var _own_away: bool = false
var _other_away: bool = false
## いつまで長く待つか（Time.get_ticks_msec の時刻）。もどるのを待っている間と、ふだんは 0。
var _recover_until: int = 0


func _init(room: NetRoom) -> void:
	name = "NetAway"
	_room = room
	# 一時停止の間にもどってくるので、止まっていても時間を見る。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_room.members_changed.connect(_on_members_changed)
	_room.mail.listen(NetMail.Topic.AWAY, [TYPE_BOOL], _take_away)


## どちらかが離れているか。
func is_anyone_away() -> bool:
	return _own_away or _other_away


func _process(_delta: float) -> void:
	if _recover_until > 0 and Time.get_ticks_msec() >= _recover_until:
		_recover_until = 0
		_room.set_patient(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:
		_set_own(true)
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_set_own(false)


func _set_own(is_away: bool) -> void:
	if _own_away == is_away or not is_inside_tree() or not _room.is_full():
		return
	_own_away = is_away
	_update()
	for id: int in _room.members:
		if id != multiplayer.get_unique_id():
			_room.mail.post(id, NetMail.Topic.AWAY, [is_away])
	# このあとすぐアプリが動かなくなるので、いま送り出す。
	_room.flush()


func _update() -> void:
	_room.set_patient(true)
	_recover_until = 0 if is_anyone_away() else Time.get_ticks_msec() + RECOVER_MSEC


func _on_members_changed() -> void:
	if not _room.is_full():
		_own_away = false
		_other_away = false
		_recover_until = 0


# --- NetMail で届く知らせ（中身を変えたら NetRoom.NET_VERSION を 1 ふやす）---

## どちらからも送る。
func _take_away(is_away: bool) -> void:
	if _room.is_full() and _room.members.has(multiplayer.get_remote_sender_id()):
		_other_away = is_away
		_update()
