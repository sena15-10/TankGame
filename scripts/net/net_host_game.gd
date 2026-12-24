class_name NetHostGame
extends NetGame
## Wi-Fi の2人の、ホスト（1P）のゲーム画面。流れは game.gd のまま動かし、進むたびに参加する側へ知らせる。
## 面を作ったら、参加する側の用意ができるのを待ってから、開始表示を始める。セーブと記録も、同じ画面の2人と同じ。

## 待つ時間がこれより長いときだけ、待っていることを出す（秒）。いつもの短い待ちで、文がちらつかないように。
const WAIT_NOTICE_SECONDS: float = 1.0
const TEXT_WAIT_GUEST: String = "2P の用意を待っています…"

var _is_retry: bool = false
## いまの面で、2P の用意を待った時間（秒）。
var _waited: float = 0.0


func _ready() -> void:
	super()
	net.flow.guest_ready.connect(_on_guest_ready)
	net.flow.guest_lost.connect(_on_guest_lost)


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
	if not net.flow.has_guest():
		super(keep_defeated)
		return
	_is_retry = keep_defeated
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
	# 1台を1人で使うので、1P は1人のときと同じく、1台目のパッドでも動かせる。
	_world.player.input = PlayerInput.for_player(1, 1)
	net.flow.send_start(start)


func _on_guest_ready() -> void:
	net.flow.send_step(NetFlow.Step.INTRO)
	super._begin_intro(_is_retry)


## 2P がいなくなった。いまは、待っていたら待つのをやめて、そのまま続ける
## （止めて「1人でつづける」をたずねる画面は、ここに足す）。
func _on_guest_lost(_message: String) -> void:
	if _phase == Phase.INTRO and _phase_timer.is_stopped():
		super._begin_intro(_is_retry)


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
