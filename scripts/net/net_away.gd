class_name NetAway
extends Node
## スマホで、アプリを少しの間離れても（電話・通知など）、部屋が切れないようにする（仕様書 8-1）。
## 離れたアプリは動かなくなり、返事をしなくなる。ふだんは 10 秒ほどで「切れた」ことになるので（NetRoom.LOST_MSEC）、離れる前に相手へ知らせ、
## もどるまで、両方で長く待つ。ゲームを止めるのは NetPause が受け持つ。

var _room: NetRoom = null
var _own_away: bool = false
var _other_away: bool = false


func _init(room: NetRoom) -> void:
	name = "NetAway"
	_room = room
	_room.members_changed.connect(_on_members_changed)


## どちらかが離れているか。
func is_anyone_away() -> bool:
	return _own_away or _other_away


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
			_take_away.rpc_id(id, is_away)
	# このあとすぐアプリが動かなくなるので、いま送り出す。
	_room.flush()


func _update() -> void:
	_room.set_patient(is_anyone_away())


func _on_members_changed() -> void:
	if not _room.is_full():
		_own_away = false
		_other_away = false


# --- 通信の関数（中身を変えたら NetRoom.NET_VERSION を 1 ふやす）---

## どちらからも送る。
@rpc("any_peer", "call_remote", "reliable")
func _take_away(is_away: bool) -> void:
	if _room.is_full() and _room.members.has(multiplayer.get_remote_sender_id()):
		_other_away = is_away
		_update()
