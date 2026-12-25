class_name NetGuestGame
extends NetGame
## Wi-Fi の2人の、参加する側（2P）のゲーム画面。同じ表示・音・BGM を出すが、クリアやミスは自分では決めず、
## すべてホストの知らせ（NetFlow）で進む。セーブ・記録・メダルは書かない（通しの記録は、ホストの機械にだけ残る）。

const TEXT_WAIT_HOST: String = "ホストを待っています…"

## いま作っている面の決まり。
var _net_start: NetStart = null
## 次の面へ切りかえる幕を出し始めたか（ふさがったら _build_stage が呼ばれる）。
var _is_wiping: bool = false


func _ready() -> void:
	super()
	if net.room.state != NetRoom.State.JOINED and _notice.mode != NetNotice.Mode.LOST:
		# この画面に切りかえている間に、ホストがいなくなった。
		_on_host_lost(NetRoom.TEXT_HOST_LEFT)


func _connect_flow() -> void:
	net.flow.start_arrived.connect(_on_start_arrived)
	net.flow.step_arrived.connect(_on_step_arrived)
	net.flow.host_lost.connect(_on_host_lost)


func _process(delta: float) -> void:
	super(delta)
	# 切りかえの幕が動いている間は始められないので、始められるまで毎フレームためす。
	if net.flow.has_start() and not _is_wiping:
		_is_wiping = ScreenWipe.run(self, _build_stage)


## 縦向きのまま、ホストが「やり直す」を押した。この画面は止まっていて面を作れないので、待ってもらう
## （知らせないと、用意を待つ時間がすぎて、部屋から外されてしまう）。
func _on_start_arrived() -> void:
	if TouchTexts.is_notice_shown():
		net.pause.request(true, true)


## 届いた面を作り始める前に縦向きにしたときも、ホストに待ってもらう。
func _is_pausable() -> bool:
	return super() or net.flow.has_start()


## はじめの面は、この画面を開く前に届いている。画面の切りかえの幕の裏なので、すぐに作る。
func _start_new_game() -> void:
	_counts_as_run = false
	if net.flow.has_start():
		_build_stage()
	else:
		# ここから先は、届いたら _process が作る。
		_phase = Phase.RESULT
		_show_message("", TEXT_WAIT_HOST)


func _build_stage() -> void:
	_is_wiping = false
	_net_start = net.flow.take_start()
	if _net_start == null:
		return
	GameStart.course = _net_start.course
	_stage_count = CourseStages.count_stages(_net_start.course)
	_difficulty = _net_start.difficulty
	_lives.count = _net_start.lives
	_defeated_cells = _net_start.defeated_cells
	net.play.stop()
	_start_stage(_net_start.stage_number, _net_start.is_retry)


## 面を作り終わった。同じ面なら、ホストに用意ができたことを知らせて、開始表示の知らせを待つ。
func _begin_intro(_keep_defeated: bool) -> void:
	if NetStart.make_checksum(_stage_data, _difficulty, DIFFICULTY_DATA) != _net_start.checksum:
		net.flow.answer(false)
		return
	net.play.start(_world, _net_start.session)
	net.flow.answer(true)


func _on_step_arrived(step: NetFlow.Step, values: PackedInt32Array) -> void:
	if _world == null:
		return
	match step:
		NetFlow.Step.INTRO:
			super._begin_intro(_net_start.is_retry)
		NetFlow.Step.PLAY:
			if _phase == Phase.INTRO:
				super._on_phase_timer_timeout()
		NetFlow.Step.CLEAR:
			_lives.count = mini(values[0], Lives.MAX_COUNT)
			_celebrate_clear()
			_show_clear(values[1])
		NetFlow.Step.MISS:
			_lives.count = mini(values[0], Lives.MAX_COUNT)
			_show_miss()
		NetFlow.Step.GAME_OVER:
			super._finish_game(Phase.GAME_OVER, ResultScreen.HEADING_GAME_OVER)
		NetFlow.Step.ALL_CLEAR:
			_celebrate_clear()
			super._finish_game(Phase.ALL_CLEAR, ResultScreen.HEADING_ALL_CLEAR)
		NetFlow.Step.RESULT:
			_show_host_result(values)


## リザルト。数はホストが数えたものを出す（values の並びは NetFlow.Step.RESULT）。
func _show_host_result(values: PackedInt32Array) -> void:
	_phase = Phase.RESULT
	_show_message("", "")
	_world.process_mode = Node.PROCESS_MODE_DISABLED
	_stats.reached_stage = values[0]
	_stats.enemies_destroyed = values[1]
	_stats.misses = values[2]
	_stats.play_seconds = values[3]
	_stats.total_seconds = values[4]
	_stats.cleared_all = values[5] == 1
	var info: ResultScreen.RunInfo = ResultScreen.RunInfo.new()
	info.waits_for_host = true
	info.net_note = ResultScreen.WAIT_HOST_TEXT
	info.counted = values[6] == 1
	if info.counted:
		info.title_name = RunTitles.name_for(
				RunRecord.cleared_count(_stats.reached_stage, _stats.cleared_all), _stats.cleared_all)
	_result_screen.show_result(_stats, info, CourseStages.label(GameStart.course, _stats.reached_stage))


## 続けられなくなった。面を止めて、わけと「タイトルへ」を出す。リザルトは見たままにして、お知らせだけを変える。
func _on_host_lost(message: String) -> void:
	if _is_leaving:
		return
	if _result_screen.visible:
		_result_screen.set_net_note(message)
		return
	if _world != null:
		_world.freeze()
	_stop_bgm()
	_stage_intro.hide()
	_show_message("", "")
	_show_lost(message, false)


# --- 参加する側では決めないこと ---

func _on_phase_timer_timeout() -> void:
	pass


## 敵が倒れたら、残りの数と BGM だけを変える。面のクリアは、ホストの知らせを待つ。
func _on_enemy_destroyed(enemies_left: int) -> void:
	_update_status()
	if _phase == Phase.PLAYING and enemies_left > 0:
		_touch_hud.show_enemies_left(enemies_left)
		_bgm.update(_remaining_enemy_types())


func _on_player_destroyed() -> void:
	pass


## game.gd がこれを呼ぶのは、面のファイルが読めなかったときだけ（ゲームの終わりは、ホストの知らせで出す）。
func _finish_game(_end_phase: Phase, _message: String) -> void:
	net.flow.answer(false)


func _record_run() -> ResultScreen.RunInfo:
	return ResultScreen.RunInfo.new()


func _save_progress(_stage: int) -> void:
	pass


func _save_all_clear() -> void:
	pass


func _continue_label() -> String:
	return ""


## 上の列の「地雷」は、この画面で動かしている自分（2P）のもの。
func _own_player() -> Player:
	if _world == null:
		return null
	for each_player: Player in _world.players:
		if is_instance_valid(each_player) and each_player.player_number == net.room.my_number():
			return each_player
	return null
