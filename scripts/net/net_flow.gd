class_name NetFlow
extends Node
## Wi-Fi の2人で、ゲームの流れ（面の始まり・クリア・ミス・リザルト）を合わせる（仕様書 8-1）。
## 決めるのはホストだけ。ここは知らせを送り、受け取った知らせを確かめて合図にする。画面に出すのは
## NetHostGame と NetGuestGame。
## 面の始まり: ホストが send_start → 参加する側が同じ面を作って answer(true) → ホストの guest_ready →
## ホストが send_step(INTRO) → 両方で開始表示。用意が早い機械が、おそい機械を待つ。
## 同じ「必ず順番どおりに届く」知らせ（NetMail）を使うので、PLAY（動き出す）は、そのあとの弾の知らせ（NetBattle）より必ず先に届く。

## ホスト: 参加する側の用意ができた。
signal guest_ready
## ホスト: ゲームの途中で、2P がいなくなった（または、いっしょに遊べないと分かった）。部屋はこのあと閉じる。
## message は、そのまま画面に出せる文。
signal guest_lost(message: String)
## 参加する側: ホストが面を始めた（中身は take_start で受け取る）。ゲームの画面をまだ開いていなければ、
## NetHolder.GUEST_SCENE_PATH を開く合図になる。
signal start_arrived
## 参加する側: 流れが進んだ。values の並びは VALUE_COUNTS。
signal step_arrived(step: Step, values: PackedInt32Array)
## 参加する側: 続けられなくなった（ホストが切れた・面のファイルがちがう）。ゲームの画面を開く前にも出る。
signal host_lost(message: String)

## 流れの段。右は、いっしょに送る数の並び。種類や並びを変えたら NetRoom.NET_VERSION を 1 ふやす。
enum Step {
	INTRO,  ## 開始表示を始める: なし
	PLAY,  ## 動き出す: なし
	CLEAR,  ## 面をクリアした: 残機・増えた残機
	MISS,  ## 2人とも撃破された: 残機
	GAME_OVER,  ## なし
	ALL_CLEAR,  ## なし
	RESULT,  ## リザルト: 着いた面・倒した敵・ミス・プレイ時間（秒）・合計時間（秒）・全クリアか・称号を出すか
}
const VALUE_COUNTS: Dictionary[Step, int] = {
	Step.INTRO: 0, Step.PLAY: 0, Step.CLEAR: 2, Step.MISS: 1, Step.GAME_OVER: 0, Step.ALL_CLEAR: 0, Step.RESULT: 7,
}
## 参加する側の用意を待つ時間（秒）。はじめの面は画面を開くところから始まるので、おそいスマホでも間に合う長さにする。
const READY_SECONDS: float = 20.0
## 面がちがうと分かってから部屋を出るまでの時間（秒）。わけを知らせる返事が、先に届くように。
const LEAVE_SECONDS: float = 0.5
const TEXT_GUEST_LEFT: String = "2P との通信が切れました"
const TEXT_DIFFERENT_STAGE: String = "2人のゲームの面がちがいます。\n両方を同じ版にしてください"

## ホスト: 返事を待つ時間を数えない間は true を返すもの（一時停止・アプリを離れたとき。NetHolder が入れる）。
var is_held: Callable = Callable()
var _room: NetRoom = null
## いまの面の通し番号。ホストが面を始めるたびに 1 ふやす。
var _session: int = 0
## Wi-Fi のゲームの途中か（はじめの面を始めてから、部屋を出るまで）。
var _in_game: bool = false
## ホスト: 参加する側の用意を待つ残り時間（秒）。待っていなければ 0。
var _ready_left: float = 0.0
## 参加する側: 届いたが、まだ作り始めていない面。
var _start: NetStart = null
## 参加する側: 面がちがったので、これから部屋を出る残り時間（秒）。
var _leave_left: float = 0.0
## 参加する側: わけをもう知らせたか。このあと部屋が閉じても、わけを「切れました」で上書きしない。
var _told_lost: bool = false


func _init(room: NetRoom) -> void:
	name = "NetFlow"
	_room = room
	# 一時停止の間も、待つのをあきらめたり、切れたことを知らせたりできるように。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_room.members_changed.connect(_on_members_changed)
	_room.closed.connect(_on_closed)
	_room.mail.listen(NetMail.Topic.START,
			[TYPE_INT, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_STRING], _take_start)
	_room.mail.listen(NetMail.Topic.ANSWER, [TYPE_INT, TYPE_BOOL], _take_answer)
	_room.mail.listen(NetMail.Topic.STEP, [TYPE_INT, TYPE_INT, TYPE_PACKED_INT32_ARRAY], _take_step)


func _process(delta: float) -> void:
	if _ready_left > 0.0 and not (is_held.is_valid() and bool(is_held.call())):
		_ready_left -= delta
		if _ready_left <= 0.0:
			# 返事がないので、切れたことにする（このあと members_changed が来る）。
			_room.drop_member(_guest_id())
	if _leave_left > 0.0:
		_leave_left -= delta
		if _leave_left <= 0.0:
			_room.leave()
			_told_lost = false


func is_hosting() -> bool:
	return _room.state == NetRoom.State.HOSTING


## ホスト: いっしょに遊んでいる 2P がいるか。
func has_guest() -> bool:
	return is_hosting() and _room.is_full()


func is_waiting_guest() -> bool:
	return _ready_left > 0.0


## いまの面の通し番号（NetPlay.start に渡す）。
func session() -> int:
	return _session


## ホスト: 次の面の通し番号を決める。NetPlay.start を先に呼べるよう、send_start と分けてある。
func next_session() -> int:
	_session += 1
	return _session


## ホスト: 面の決まりを送り、用意ができるのを待ち始める。
func send_start(start: NetStart) -> void:
	_in_game = true
	_ready_left = READY_SECONDS
	_room.mail.post(_guest_id(), NetMail.Topic.START,
			[_session, start.pack_rules(), start.pack_cells(), start.checksum])


## ホスト: 流れが進んだことを知らせる。2P がいなければ何もしない。
func send_step(step: Step, values: Array[int] = []) -> void:
	if _in_game and has_guest():
		_room.mail.post(_guest_id(), NetMail.Topic.STEP, [_session, step, PackedInt32Array(values)])


## 参加する側: 始める面がまだ残っているか。
func has_start() -> bool:
	return _start != null


## 参加する側: 始める面を受け取る（1回だけ）。なければ null。
func take_start() -> NetStart:
	var start: NetStart = _start
	_start = null
	return start


## 参加する側: 面を作った。matches が false なら、面がちがうことを両方に知らせて、部屋を出る。
func answer(matches: bool) -> void:
	if _room.state != NetRoom.State.JOINED:
		return
	_room.mail.post(NetRoom.HOST_ID, NetMail.Topic.ANSWER, [_session, matches])
	if not matches:
		_leave_left = LEAVE_SECONDS
		_end_as_guest(TEXT_DIFFERENT_STAGE)


func _guest_id() -> int:
	return _room.members[NetPlay.GUEST_NUMBER - 1] if _room.is_full() else 0


func _on_members_changed() -> void:
	if _room.state == NetRoom.State.IDLE:
		# 次に入る部屋では、ホストの番号が 1 から始まることもある。
		_session = 0
		_in_game = false
		_ready_left = 0.0
		_leave_left = 0.0
		_start = null
		return
	if _in_game and is_hosting() and not _room.is_full():
		_end_as_host(TEXT_GUEST_LEFT)
	elif not _in_game and _leave_left <= 0.0:
		# 新しい部屋に入った。前の部屋で知らせたわけは、もう関係ない。
		_told_lost = false


## 部屋も閉じる。開けたままだと、途中の面に知らない人が入ってきてしまうため。
func _end_as_host(message: String) -> void:
	_in_game = false
	_ready_left = 0.0
	# 切れた知らせの中でつなぎを片づけると、読んでいる途中のものがなくなるので、少しあとにする。
	_room.leave.call_deferred()
	guest_lost.emit(message)


func _on_closed(message: String) -> void:
	if not _told_lost:
		host_lost.emit(message)
	_told_lost = false


func _end_as_guest(message: String) -> void:
	_in_game = false
	_start = null
	_told_lost = true
	host_lost.emit(message)


# --- NetMail で届く知らせ（中身を変えたら NetRoom.NET_VERSION を 1 ふやす）---

## ホスト → 参加する側。この面を作って、answer で返事をする。
func _take_start(new_session: int, rules: PackedInt32Array, cells: PackedInt32Array, checksum: String) -> void:
	if _room.state != NetRoom.State.JOINED or new_session <= _session or _leave_left > 0.0:
		return
	_session = new_session
	_in_game = true
	_start = NetStart.unpack(new_session, rules, cells, checksum)
	if _start == null:
		# こちらにない面や難易度。版の番号が同じでも、面のファイルがちがうと起きる。
		answer(false)
		return
	start_arrived.emit()


## 参加する側 → ホスト。
func _take_answer(answered_session: int, matches: bool) -> void:
	if (not is_waiting_guest() or answered_session != _session
			or multiplayer.get_remote_sender_id() != _guest_id()):
		return
	_ready_left = 0.0
	if matches:
		guest_ready.emit()
	else:
		_end_as_host(TEXT_DIFFERENT_STAGE)


## ホスト → 参加する側。
func _take_step(step_session: int, step: int, values: PackedInt32Array) -> void:
	if (_room.state != NetRoom.State.JOINED or not _in_game or step_session != _session
			or not VALUE_COUNTS.has(step)):
		return
	if values.size() != VALUE_COUNTS[step as Step]:
		return
	for value: int in values:
		if value < 0:
			return
	step_arrived.emit(step as Step, values)
