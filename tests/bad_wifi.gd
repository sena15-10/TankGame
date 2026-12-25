extends Node
## 確認用の「悪い Wi-Fi」。2P とホストの間に入って、通信をおくらせる・なくす・とぎれさせる（この機械の中だけで動く）。
## 使い方: open(2P が入る番号, ホストの番号) のあと、2P は「2P が入る番号」の部屋に入る。

const LOCAL: String = "127.0.0.1"
const MSEC_PER_SECOND: float = 1000.0

## 片道のおくれ（秒）と、そのばらつき（秒。これだけ早くも、おそくもなる）。
var delay: float = 0.0
var jitter: float = 0.0
## 通信がなくなる割合（0〜1）。
var loss: float = 0.0
var _guest_side: PacketPeerUDP = PacketPeerUDP.new()
var _host_side: PacketPeerUDP = PacketPeerUDP.new()
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _cut_until: int = 0
## これから届けるもの。
var _flying: Array[Flying] = []


class Flying extends RefCounted:
	var due: int
	var to: PacketPeerUDP
	var data: PackedByteArray


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# いつも同じところで通信がなくなるように。
	_rng.seed = 1


func open(guest_port: int, host_port: int) -> void:
	_guest_side.bind(guest_port, LOCAL)
	_host_side.bind(0, LOCAL)
	_host_side.set_dest_address(LOCAL, host_port)


## これから seconds 秒の間、どちら向きの通信も全部なくす。
func cut(seconds: float) -> void:
	_cut_until = Time.get_ticks_msec() + int(seconds * MSEC_PER_SECOND)


func _process(_delta: float) -> void:
	while _guest_side.get_available_packet_count() > 0:
		var data: PackedByteArray = _guest_side.get_packet()
		if _guest_side.get_packet_port() > 0:
			_guest_side.set_dest_address(LOCAL, _guest_side.get_packet_port())
			_carry(data, _host_side)
	while _host_side.get_available_packet_count() > 0:
		_carry(_host_side.get_packet(), _guest_side)
	var now: int = Time.get_ticks_msec()
	for item: Flying in _flying.duplicate():
		if item.due <= now:
			item.to.put_packet(item.data)
			_flying.erase(item)


func _carry(data: PackedByteArray, to: PacketPeerUDP) -> void:
	var now: int = Time.get_ticks_msec()
	if now < _cut_until or _rng.randf() < loss:
		return
	var item: Flying = Flying.new()
	item.due = now + int(maxf(delay + _rng.randf_range(-jitter, jitter), 0.0) * MSEC_PER_SECOND)
	item.to = to
	item.data = data
	_flying.append(item)
