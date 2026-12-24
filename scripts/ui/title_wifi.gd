class_name TitleWifi
extends Node
## タイトルの「Wi-Fi で2人」（仕様書 8-1）。部屋の画面（WifiLobby）を出し、2人そろってからゲームの画面へ移るまでを受け持つ。
## ホスト: 部屋を作る → 2P が入る → はじめる → 難易度（タイトルの画面を使う）→ ゲーム
## 参加する側: 部屋に入る → ホストが始めると、合図が届いてゲームへ移る
## タイトルの _ready で子に足す。通信のノード（NetHolder）は、部屋の画面を開いたときにはじめて作る。

## ホストが「はじめる」を押した。continues は、セーブの「つづきから」か。
signal start_requested(continues: bool)
## 難易度をえらんでいる間に 2P がいなくなった（部屋の画面にもどしてある）。
signal interrupted
## 部屋の画面を「もどる」で閉じた。
signal cancelled
## 参加する側: ホストが始めたので、この画面へ移る。
signal leave_requested(scene_path: String)

const TEXT_GUEST_LEFT: String = "2P が部屋を出ました"

var lobby: WifiLobby = null
var _title: Control = null
var _net: NetHolder = null
## ホストが「はじめる」を押して、難易度をえらんでいる間か。
var _choosing: bool = false


func _init(title: Control) -> void:
	name = "TitleWifi"
	_title = title


func _ready() -> void:
	# どこから来ても、タイトルにもどったら部屋は残さない（知らない間に、だれかが入ってこないように）。
	NetHolder.close_current()


## 部屋の画面を出す。continue_text は「つづきから」のボタンの字（空なら出さない）。
func open(continue_text: String) -> void:
	if lobby == null:
		_net = NetHolder.install(get_tree())
		lobby = WifiLobby.new(_net.room, _net.finder)
		lobby.start_requested.connect(_on_start_requested.bind(false))
		lobby.continue_requested.connect(_on_start_requested.bind(true))
		lobby.cancelled.connect(cancelled.emit)
		_net.flow.start_arrived.connect(_on_start_arrived)
		_net.flow.host_lost.connect(_on_host_lost)
		_title.add_child(lobby)
		# 部屋の画面が、人数の変わった文を出したあとで受けとる（足した1行が消えないように）。
		_net.room.members_changed.connect(_on_members_changed)
	lobby.continue_text = continue_text
	lobby.open()


## ホストとして始めるところか（「はじめる」を押してから、ゲームの画面へ移るまで）。
func is_choosing() -> bool:
	return _choosing


## 難易度の画面から「もどる」で、部屋の画面にもどる。2P は入ったまま。
func reopen() -> void:
	_choosing = false
	lobby.show_room()


## ホストの始め方が決まった。もう、ほかの人が部屋を見つけられないようにする。移る画面を返す。
func take_host_scene() -> String:
	_choosing = false
	_net.finder.stop()
	return NetHolder.HOST_SCENE_PATH


func _on_start_requested(continues: bool) -> void:
	_choosing = true
	# 「つづきから」はすぐ始まるので、画面がふさがるまで出したままにする（後ろのタイトルが一瞬見えないように）。
	lobby.visible = continues
	start_requested.emit(continues)


func _on_members_changed() -> void:
	if _choosing and not _net.room.is_full():
		reopen()
		lobby.add_message(TEXT_GUEST_LEFT)
		interrupted.emit()


## タイトルが消えたあとも残る通信のノードにつなぐので、シグナルの emit を直接つながず、消えれば外れる関数で受ける。
func _on_start_arrived() -> void:
	leave_requested.emit(NetHolder.GUEST_SCENE_PATH)


## 面のファイルがちがうときは、部屋が閉じる前に知らせが来るので、わけを出してもどす。
func _on_host_lost(message: String) -> void:
	if lobby.page == WifiLobby.Page.GUEST:
		lobby.show_closed(message)
