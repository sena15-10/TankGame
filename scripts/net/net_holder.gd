class_name NetHolder
extends Node
## Wi-Fi の2人で使うノード（部屋・部屋さがし・戦車合わせ・流れ合わせ・一時停止・離れたとき）をまとめて持つ。
## いちばん上（root）のすぐ下に置く。タイトルからゲームへ場面を切りかえても、つながったままにするためと、
## どちらの機械でも同じ場所（同じパス）にするため（Godot は、相手の同じ場所のノードに命令を届ける）。
## 使い方: NetHolder.install(get_tree()) で、使うときにはじめて作る。やめるときは close()。

## ホストと参加する側の、ゲームの画面。main.tscn と同じ中身で、スクリプトだけがちがう。
const HOST_SCENE_PATH: String = "res://scenes/net_host_game.tscn"
const GUEST_SCENE_PATH: String = "res://scenes/net_guest_game.tscn"

static var _current: NetHolder = null

var room: NetRoom = null
var finder: NetFinder = null
var play: NetPlay = null
var flow: NetFlow = null
var pause: NetPause = null
var away: NetAway = null


## いるものを返し、いなければ作る。作ったときは、同じフレームの終わりに root に入る（画面の _ready の間は、
## root に子を足せないため）。部屋を作る・入るのは、そのあとにする。
static func install(tree: SceneTree) -> NetHolder:
	if not is_instance_valid(_current):
		_current = NetHolder.new()
		tree.root.add_child.call_deferred(_current)
	return _current


## もう作ってあれば、部屋を閉じる（なければ何もしない）。
static func close_current() -> void:
	if is_instance_valid(_current) and _current.is_inside_tree():
		_current.close()


func _init() -> void:
	name = "NetHolder"
	room = NetRoom.new()
	room.name = "NetRoom"
	finder = NetFinder.new()
	finder.name = "NetFinder"
	play = NetPlay.new(room)
	flow = NetFlow.new(room)
	pause = NetPause.new(room)
	away = NetAway.new(room)
	# 止まっている間は 2P も面を作らないので、返事を待つ時間も数えない。
	flow.is_held = func() -> bool: return pause.is_paused() or away.is_anyone_away()
	for child: Node in [room, finder, play, flow, pause, away] as Array[Node]:
		add_child(child)


## 部屋を出て、さがすのもやめる。何度呼んでもよい。
func close() -> void:
	room.leave()
	finder.stop()
