class_name NetFinder
extends Node
## 同じ Wi-Fi の中の部屋（NetRoom）を、アドレスを打たずに見つける。
## さがす側が Wi-Fi 全体に「部屋ある？」と送り、部屋を作っている機械だけが「あるよ」と返す。
## さがす側から送るのは、スマホは電池のために、全体あての通信を受け取らないことがあるため
## （返事はその人あてなので届く）。それでも見つからない Wi-Fi のために、アドレスを打つ方法も残してある。

## 見つけた部屋が変わった。
signal rooms_changed

const PORT: int = NetRoom.PORT + 1
const QUESTION: String = "TANK_ROOM?"
const ANSWER: String = "TANK_ROOM!"
const EVERYONE: String = "255.255.255.255"
## たずねる間と、返事が来なくなった部屋を消すまでの時間（秒）。
const ASK_SECONDS: float = 1.0
const FORGET_SECONDS: float = 3.5
## 1フレームに読む数の上限（変な通信がたくさん来ても、画面が止まらないように）。
const MAX_PACKETS: int = 16

## 見つけた部屋のアドレス → 返事が来てからの時間（秒）。
var rooms: Dictionary[String, float] = {}
## たずねる先。
var targets: Array[String] = [EVERYONE]
var bind_address: String = "*"
var _socket: PacketPeerUDP = null
var _answering: bool = false
var _port: int = PORT
var _ask_left: float = 0.0


func _exit_tree() -> void:
	stop()


## 部屋を作った側: たずねられたら返事をする。始められなければ false（アドレスを打てば入れる）。
func start_answering(port: int = PORT) -> bool:
	stop()
	_socket = PacketPeerUDP.new()
	if _socket.bind(port, bind_address) != OK:
		_socket = null
		return false
	_answering = true
	return true


## 入る側: 部屋をさがし続ける。
func start_searching(port: int = PORT) -> void:
	stop()
	_socket = PacketPeerUDP.new()
	_socket.set_broadcast_enabled(true)
	if _socket.bind(0, bind_address) != OK:
		_socket = null
		return
	_answering = false
	_port = port
	_ask_left = 0.0


func stop() -> void:
	if _socket != null:
		_socket.close()
		_socket = null
	rooms.clear()


func _process(delta: float) -> void:
	if _socket == null:
		return
	_read()
	if _answering:
		return
	for address: String in rooms.keys():
		rooms[address] += delta
		if rooms[address] > FORGET_SECONDS:
			rooms.erase(address)
			rooms_changed.emit()
	_ask_left -= delta
	if _ask_left <= 0.0:
		_ask_left = ASK_SECONDS
		for target: String in targets:
			_send(QUESTION, target, _port)


func _read() -> void:
	for i: int in MAX_PACKETS:
		if _socket.get_available_packet_count() <= 0:
			return
		var text: String = _socket.get_packet().get_string_from_ascii()
		var address: String = _socket.get_packet_ip()
		if _answering and text == QUESTION:
			_send(ANSWER, address, _socket.get_packet_port())
		elif not _answering and text == ANSWER:
			var is_new: bool = not rooms.has(address)
			rooms[address] = 0.0
			if is_new:
				rooms_changed.emit()


func _send(text: String, address: String, port: int) -> void:
	if _socket.set_dest_address(address, port) == OK:
		_socket.put_packet(text.to_ascii_buffer())


## この機械の、家の中のアドレス（例: "192.168.1.23"）。いちばんありそうなものから並べる。
## 192.168 を先にするのは、家の Wi-Fi に多く、172 は PC の中だけの仮のつなぎ口のことが多いため。
static func local_addresses() -> Array[String]:
	var found: Array[String] = []
	for start: String in ["192.168.", "10.", "172."]:
		for address: String in IP.get_local_addresses():
			if address.begins_with(start) and not found.has(address):
				found.append(address)
	return found
