class_name NetGame
extends "res://scripts/game.gd"
## Wi-Fi の2人のゲーム画面で、ホスト（NetHostGame）と参加する側（NetGuestGame）に共通すること（仕様書 8-1）。
## 1台で遊ぶときの game.gd に「もし Wi-Fi なら」を増やさないよう、受けついだ別のスクリプトに分けてある。
## 一時停止（NetPause）と、相手が止めた・切れたときのお知らせ（NetNotice）も、ここでまとめて画面に出す。

## 部屋などをまとめたもの。ふだんは root の下のものを使う（確認用シーンは、先に入れておく）。
var net: NetHolder = null
var _notice: NetNotice = null
## タイトルへもどるところか。自分から部屋を出るので、このあとの「切れた」などは出さない。
var _is_leaving: bool = false
## このゲームの前に選んでいた人数。終わったら元にもどす（タイトルの人数の画面が「2人」を選んだまま開かないように）。
var _count_before: int = GameStart.MIN_PLAYERS


func _ready() -> void:
	if net == null:
		net = NetHolder.install(get_tree())
	_count_before = GameStart.player_count
	GameStart.player_count = NetRoom.MAX_MEMBERS
	# スペシャルの色えらびとランダムな敵は、Wi-Fi では使わない。前に遊んだときの設定が残っていても、入らないように。
	if GameStart.mode == GameStart.Mode.SPECIAL:
		GameStart.mode = GameStart.Mode.TRIAL
	_notice = NetNotice.new()
	_notice.title_selected.connect(_on_title_selected)
	$Hud.add_child(_notice)
	net.pause.changed.connect(_update_pause)
	_connect_flow()
	super()
	# この画面を開いている間に、相手が止めていたとき。
	_update_pause()


func _process(delta: float) -> void:
	super(delta)
	# 自分の戦車がなくなっても、相手が戦っている間は、タッチの「II」で止めたりやめたりできるように。
	if _phase == Phase.PLAYING and _own_player() == null:
		TouchControls.note_watching()


## NetFlow の知らせにつなぐ。はじめの面は super の _ready の中で作るので、その前に呼ぶ（そこで面がちがうと分かったり、
## 2P がいなかったりしても、お知らせを出せるように）。
func _connect_flow() -> void:
	pass


func _exit_tree() -> void:
	GameStart.player_count = _count_before
	# ゲームごと終わるときは、先に消えていることがある。
	if is_instance_valid(net):
		net.play.stop()


## アプリを離れたときと、「横向きにしてください」（TouchTexts）で止まったときは、相手も止める。もどっても、
## 「つづける」を押すまでは始まらない。
func _notification(what: int) -> void:
	if not is_node_ready() or not is_instance_valid(net):
		return
	if (what == NOTIFICATION_APPLICATION_PAUSED
			or (what == NOTIFICATION_PAUSED and TouchTexts.is_notice_shown())):
		if _is_pausable() and not _is_leaving:
			net.pause.request(true, true)
	elif what == NOTIFICATION_UNPAUSED and _must_stay_paused():
		# 横向きにもどったときなどに、ほかの部品が動かしても、2人の一時停止が終わるまでは止めておく。
		_keep_paused.call_deferred()


## アプリを離れた・縦向きにしたことを、相手にも知らせる場面か。
func _is_pausable() -> bool:
	return _is_game_running()


## 自分が止める。止めてよいかと、どちらが先かは、ホストが決める。
func _pause() -> void:
	if not net.room.is_full():
		super()
	elif _is_game_running() and not _is_leaving:
		get_viewport().set_input_as_handled()
		net.pause.request(true)


func _resume() -> void:
	if net.room.is_full():
		net.pause.request(false)
	else:
		super()


## 止めている人が変わった。自分が止めているなら一時停止の画面、相手だけならお知らせを出す。
func _update_pause() -> void:
	if _is_leaving or not net.room.is_full() or _notice.mode == NetNotice.Mode.LOST:
		return
	if not net.pause.is_own():
		_pause_menu.close()
	elif not _pause_menu.visible:
		_pause_menu.continue_label = _continue_label()
		_pause_menu.open()
	if net.pause.is_paused() and not net.pause.is_own():
		_notice.show_pause(net.pause.other_number())
	else:
		_notice.close()
	get_tree().paused = net.pause.is_paused()


## 通信が切れた。ゲームを止めて、わけと、これからどうするかを出す。
func _show_lost(message: String, can_go_on: bool) -> void:
	_pause_menu.close()
	_notice.show_lost(message, can_go_on)
	get_tree().paused = true


## 少しあとに呼ばれるので、その間に2人の一時停止が終わっていないかを、もう一度見る。
func _keep_paused() -> void:
	if _must_stay_paused():
		get_tree().paused = true


func _must_stay_paused() -> bool:
	return is_inside_tree() and not _is_leaving and (_notice.mode == NetNotice.Mode.LOST or net.pause.is_paused())


func _on_title_selected() -> void:
	_is_leaving = true
	super()
	net.close()


## 確認用の面の切り替えと無敵は、片方の機械だけで変わると画面が食いちがうので、Wi-Fi では使わない。
func _debug_change_stage(_step: int) -> void:
	pass


func _debug_toggle_invincible() -> void:
	pass
