class_name NetHostGame
extends NetGame
## Wi-Fi の2人の、ホスト（1P）のゲーム画面。流れは game.gd のまま動かし、進むたびに参加する側へ知らせる。
## 面を作ったら、参加する側の用意ができるのを待ってから、開始表示を始める。セーブと記録も、同じ画面の2人と同じ。

## 待つ時間がこれより長いときだけ、待っていることを出す（秒）。いつもの短い待ちで、文がちらつかないように。
const WAIT_NOTICE_SECONDS: float = 1.0
const TEXT_WAIT_GUEST: String = "2P の用意を待っています…"
## 終わったあと（リザルトなど）に 2P がいなくなったときの、リザルトのお知らせ。
const TEXT_RESULT_NOTE: String = "2P との通信が切れました。\n「やり直す」と、1人で始まります"

var _is_retry: bool = false
## いまの面で、2P の用意を待った時間（秒）。
var _waited: float = 0.0
## 2P がいなくなって、1人でつづけているか。
var _is_alone: bool = false
## 1人になった面の番号（まだなら 0）。この面をやり直すときだけ、敵の数は2人のときのままにする。
var _alone_stage: int = 0
## GAME OVER かリザルトの間に 2P がいなくなったか。
var _left_after_end: bool = false


func _connect_flow() -> void:
	net.flow.guest_ready.connect(_on_guest_ready)
	net.flow.guest_lost.connect(_on_guest_lost)
	net.pause.allows_pause = func() -> bool: return _is_game_running() and not _is_leaving
	_notice.alone_selected.connect(_go_on_alone)


func _exit_tree() -> void:
	super()
	# この画面がなくなったあと（次の部屋で待っている間など）に「止めたい」が届いても、消えた画面に聞かないように。
	# ゲームごと終わるときは、先に消えていることがある。
	if is_instance_valid(net):
		net.pause.allows_pause = Callable()


func _process(delta: float) -> void:
	super(delta)
	if net.flow.is_waiting_guest() and _phase == Phase.INTRO:
		_waited += delta
		if _waited >= WAIT_NOTICE_SECONDS:
			_hint_label.text = TEXT_WAIT_GUEST


func _start_stage(stage_number: int, keep_defeated: bool = false) -> void:
	# 先に見はりをやめる。前の面を片づけるときに消える弾まで知らせると、相手の画面だけで弾が先に消えるため。
	net.play.stop()
	super(stage_number, keep_defeated)


func _begin_intro(keep_defeated: bool) -> void:
	_is_retry = keep_defeated
	if _is_alone:
		super(keep_defeated)
		return
	# 1台を1人で使うので、1P は1人のときと同じく、1台目のパッドでも動かせる。このあと 2P がいないと分かって、
	# 「1人でつづける」ときも同じ。
	_world.player.input = PlayerInput.for_player(1, 1)
	if not net.flow.has_guest():
		# 画面を切りかえている間に、2P がいなくなった。
		net.close()
		_on_guest_lost(NetFlow.TEXT_GUEST_LEFT)
		return
	_waited = 0.0
	var start: NetStart = NetStart.new()
	start.course = GameStart.course
	start.stage_number = _stage_number
	start.difficulty = _difficulty
	start.lives = _lives.count
	start.is_retry = keep_defeated
	start.defeated_cells = _defeated_cells
	start.checksum = NetStart.make_checksum(_stage_data, _difficulty, DIFFICULTY_DATA)
	net.play.start(_world, net.flow.next_session())
	net.flow.send_start(start)


func _on_guest_ready() -> void:
	net.flow.send_step(NetFlow.Step.INTRO)
	super._begin_intro(_is_retry)


## 2P がいなくなった。遊んでいる間なら止めて、1人でつづけるかをたずねる。もう終わっていれば、リザルトで知らせるだけ。
func _on_guest_lost(message: String) -> void:
	if _is_leaving or _is_alone:
		return
	if _is_game_running():
		_show_lost(message, true)
		return
	_set_alone()
	_left_after_end = true
	if _phase == Phase.RESULT:
		_result_screen.set_net_note(TEXT_RESULT_NOTE)


func _set_alone() -> void:
	_is_alone = true
	_alone_stage = _stage_number
	GameStart.player_count = GameStart.MIN_PLAYERS


## 「1人でつづける」。2P の戦車を外して、止まった所から動かす。次の面からは1人の面になる。
func _go_on_alone() -> void:
	_set_alone()
	_notice.close()
	get_tree().paused = false
	for player: Player in _world.players.duplicate():
		if player.player_number != GameStart.MIN_PLAYERS:
			_world.remove_player(player)
	if _phase == Phase.INTRO and _phase_timer.is_stopped():
		# 2P の用意を待っていたところ。
		super._begin_intro(_is_retry)
	elif _phase == Phase.PLAYING and _world.players.is_empty():
		# 1P はもう撃破されていて、動かせる戦車がない。通信が切れたのは負けではないので、残機を減らさずに、
		# 残りの敵でこの面をやり直す。
		_defeated_cells.append_array(_world.destroyed_enemy_cells)
		_world.freeze()
		ScreenWipe.run(self, _start_stage.bind(_stage_number, true))


func _start_new_game() -> void:
	_alone_stage = 0
	_left_after_end = false
	super()


## 1人になった面をやり直すときも、2人のときに足した敵を置く。外すと、ほかの敵を先に倒していたとき、敵のいない
## 面になって、クリアできなくなるため。
func _players_for_enemies(stage_number: int) -> int:
	return NetRoom.MAX_MEMBERS if stage_number == _alone_stage else super(stage_number)


func _on_phase_timer_timeout() -> void:
	var was_intro: bool = _phase == Phase.INTRO
	super()
	if was_intro:
		net.flow.send_step(NetFlow.Step.PLAY)


func _on_enemy_destroyed(enemies_left: int) -> void:
	var was_playing: bool = _phase == Phase.PLAYING
	var lives_before: int = _lives.count
	super(enemies_left)
	if was_playing and _phase == Phase.CLEARED:
		net.flow.send_step(NetFlow.Step.CLEAR, [_lives.count, _lives.count - lives_before])


func _on_player_destroyed() -> void:
	var was_playing: bool = _phase == Phase.PLAYING
	super()
	if was_playing:
		net.flow.send_step(NetFlow.Step.MISS, [_lives.count])


func _finish_game(end_phase: Phase, message: String) -> void:
	super(end_phase, message)
	net.flow.send_step(NetFlow.Step.ALL_CLEAR if end_phase == Phase.ALL_CLEAR else NetFlow.Step.GAME_OVER)


func _show_result() -> void:
	# 記録すると _counts_as_run が外れるので、先に送る。
	net.flow.send_step(NetFlow.Step.RESULT, [_stats.reached_stage, _stats.enemies_destroyed, _stats.misses,
			floori(_stats.play_seconds), floori(_stats.total_seconds), 1 if _stats.cleared_all else 0,
			1 if _counts_as_run else 0])
	super()
	if _left_after_end:
		_result_screen.set_net_note(TEXT_RESULT_NOTE)
