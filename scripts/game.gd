extends Node2D
## ゲーム全体の流れ: 開始表示 → プレイ → クリア / ミス → 次の面 / やり直し / 終了 → リザルト。
## Wi-Fi の2人では、これを土台にした NetHostGame（ホスト）と NetGuestGame（参加する側）を使う（scripts/net/）。
## ステージメイクで作ったステージで遊ぶときは、MyStageGame を使う（scripts/my_stage_game.gd）。

enum Phase {
	INTRO,  ## 「STAGE n」と、敵の色アイコンと台数を表示中。誰も動けない。
	PLAYING,
	CLEARED,  ## 「CLEAR」を表示中。
	MISSED,  ## 自機が撃破された直後。
	GAME_OVER,  ## 「GAME OVER」を表示中。このあとリザルトを出す。
	ALL_CLEAR,  ## 「ALL CLEAR」を表示中。このあとリザルトを出す。
	RESULT,  ## リザルト画面を表示中。ボタンが押されるまで待つ。
}

const INTRO_SECONDS: float = 2.0
## じゅんびタイム（秒）。開始表示が終わってからこの時間は、敵は弾を撃たない（仕様書 4-2）。
const PREPARE_SECONDS: float = 1.5
const CLEAR_SECONDS: float = 2.0
## 自機が撃破されてから、やり直し（または GAME OVER）までの時間。面を止めたまま、爆発を見せるため。
const MISS_SECONDS: float = 1.5
## 「GAME OVER」「ALL CLEAR」を見せてから、リザルト画面を出すまでの時間。
const RESULT_DELAY_SECONDS: float = 2.0
const TITLE_SCENE_PATH: String = "res://scenes/ui/title.tscn"
## ミス表示（仕様書 4-3）。自機が撃破されてから、やり直し（または GAME OVER）までの間に出す。
const MISS_TEXT: String = "MISS"
## 5 面クリアして残機が増えたときに、「CLEAR」の下に出す。
const BONUS_LIFE_TEXT: String = "残機 +%d"
## 難易度ごとの、ねらい撃ち率の倍率（仕様書 4-5）。
const DIFFICULTY_DATA: Difficulty = preload("res://data/difficulty.tres")
## 確認用の無敵が入っているときに、画面上部の表示の後ろに足す。ふつうに遊んでいると思いこまないように出す。
const INVINCIBLE_STATUS_TEXT: String = "    無敵（F2）"
## 画面上部の表示の、残機の所（残機のない遊び方では出さない）。
const LIVES_STATUS_TEXT: String = "    残機 %d"
## それぞれの場面で出す、大きな帯の種類。
const BANNER_KINDS: Dictionary[Phase, StageBanner.Kind] = {
	Phase.INTRO: StageBanner.Kind.INTRO,
	Phase.CLEARED: StageBanner.Kind.CLEAR,
	Phase.MISSED: StageBanner.Kind.MISS,
	Phase.GAME_OVER: StageBanner.Kind.GAME_OVER,
	Phase.ALL_CLEAR: StageBanner.Kind.ALL_CLEAR,
}

## セーブのファイル。確認用シーンでは、本物の記録を書きかえないよう別のファイルにする。
var save_path: String = SaveData.DEFAULT_PATH
## 通しの記録（称号）のファイル。確認用シーンでは、本物の記録を書きかえないよう別のファイルにする。
var record_path: String = RunRecord.DEFAULT_PATH

var _phase: Phase = Phase.INTRO
var _stage_number: int = 1
## 面の数。stages/ にあるステージファイルを数えて決める。
var _stage_count: int = 0
## このゲームの難易度。新しく始めるときに決め、どの面も同じ難易度で遊ぶ。
var _difficulty: Difficulty.Level = Difficulty.DEFAULT_LEVEL
## 残機。数え方（3 から始まり、5 面クリアごとに +1、最大 9）は scripts/lives.gd にまとめてある。
var _lives: Lives = Lives.new()
var _world: World = null
## 敵の数と種類で変わる BGM（層の方式。仕様書 11-1）。
var _bgm: BgmLayers = null
## いまの面のはじめの敵の数（協力プレイで足した敵も入れる）と、面の敵（ミスの前に倒れた敵は外したもの）。
## BGM の層を、残っている敵の数と色で決めるのに使う。
var _stage_enemy_count: int = 0
var _stage_data: StageData = null
var _stats: GameStats = GameStats.new()
## ミスが決まる前に倒れた敵の開始マス。ミスのあと同じ面をやり直すときだけ、この敵を置かない（仕様書 4-2）。
## 次の面・新しいゲーム・確認用の面の切り替えでは空にして、すべての敵を置く。
var _defeated_cells: Array[Vector2i] = []
## 確認用の無敵（F2 キーで入れる・切る）。面を作り直すと自機も作り直されるので、ここで覚えておいて引きつぐ。
var _invincible: bool = false
## このゲームを通しの記録（称号）に入れるか。「はじめから」で最初の面から始めたときだけ入れ、
## 確認用の面の切り替え（PageUp / PageDown）で面を飛ばしたら、入れない。
var _counts_as_run: bool = false
## 設定の「自分と味方の弾」を「当たらない」にして戦ったので、通しの記録から外したか（リザルトで知らせる）。
var _passed_allies: bool = false
## このゲームのとちゅう（スマホでアプリを離れたとき）に、もう記録した分のお知らせ。リザルトでまとめて出すために覚えておく。
var _saved_new_record: bool = false
var _saved_medal_news: Array[String] = []
## 「ランダムな敵」（スペシャルモード）のくじのもと。ゲームを始めるたびに引き直す（RandomEnemies）。
var _random_seed: int = 0
## スペシャルの「自動で強くする」の、いまの面の敵の強化。ほかの遊び方では null。
var _special_boosts: EnemyBoosts = null
## タッチで遊ぶときの表示（戦っている間は上の列を隠し、始まり・ミス・敵を倒したときだけ出す。仕様書 4-1）。
var _touch_hud: TouchHud = null
## 上の列の絵と、開始・クリア・ミスなどの大きな帯。
var _status_bar: StatusBar = null
var _banner: StageBanner = null
## 自機が置ける地雷の数。撃破されて自機がいなくなっても、上の列の絵の数が変わらないよう覚えておく。
var _max_mines: int = 0

@onready var _status_label: Label = $Hud/StatusLabel
@onready var _message_label: Label = $Hud/MessageLabel
@onready var _hint_label: Label = $Hud/HintLabel
@onready var _phase_timer: Timer = $PhaseTimer
@onready var _stage_intro: StageIntro = $Hud/StageIntro
@onready var _result_screen: ResultScreen = $Hud/ResultScreen
@onready var _pause_menu: PauseMenu = $Hud/PauseMenu


func _ready() -> void:
	_phase_timer.timeout.connect(_on_phase_timer_timeout)
	_result_screen.retry_selected.connect(func() -> void: ScreenWipe.run(self, _start_new_game))
	_result_screen.title_selected.connect(_on_title_selected)
	_pause_menu.resume_selected.connect(_resume)
	_pause_menu.title_selected.connect(_on_title_selected)
	# 設定で BGM の音量を耳で決められるよう、設定を開いている間は、こもらせない。
	_pause_menu.settings_toggled.connect(func(is_open: bool) -> void: _bgm.set_muffled(not is_open))
	_bgm = BgmLayers.new()
	_bgm.name = "BgmLayers"
	add_child(_bgm)
	_status_bar = StatusBar.new(_status_label)
	_banner = StageBanner.new(_message_label, _hint_label, _stage_intro)
	$Hud.add_child(_banner)
	# 帯が画面を暗くしても、上の列はいつもの明るさで読めるよう、いちばん後ろに置く。
	$Hud.move_child(_banner, 0)
	_touch_hud = TouchHud.new(_status_label, _pause_menu, _stage_intro)
	$Hud.add_child(_touch_hud)
	_stage_count = _count_stages()
	_start_new_game()


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	match key_event.physical_keycode:
		KEY_ESCAPE:
			_pause()
		KEY_PAGEDOWN:
			_debug_change_stage(1)
		KEY_PAGEUP:
			_debug_change_stage(-1)
		KEY_F2:
			_debug_toggle_invincible()


## ゲームパッドのスタートボタンでも一時停止する（仕様書 4-1。2P からはパッドで遊ぶため）。
func _unhandled_input(event: InputEvent) -> void:
	var button_event: InputEventJoypadButton = event as InputEventJoypadButton
	if button_event != null and button_event.pressed and button_event.button_index == JOY_BUTTON_START:
		_pause()


## 遊んでいる途中で窓を閉じたときも、そこまでの通しの記録を残す。
## スマホでアプリを離れたとき（電話に出た、ホームにもどったなど）は、もどったときにすぐ戦いが始まらないよう、一時停止にする。
## そのままアプリが消されると窓を閉じる知らせは来ないので、記録も先に残しておく。
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_record_run()
	elif what == NOTIFICATION_APPLICATION_PAUSED and is_node_ready():
		_save_run_so_far()
		# もう止まっているとき（一時停止・縦向きの注意）は、開いている画面をそのままにする。
		if not get_tree().paused:
			_pause()


func _process(delta: float) -> void:
	if _is_game_running():
		_stats.add_time(delta, _phase == Phase.PLAYING)
	# 設定は一時停止の画面でも変えられるので、始めるときだけでなく、戦っている間ずっと見る。
	if _counts_as_run and _phase == Phase.PLAYING and not Bullet.hits_allies:
		_counts_as_run = false
		_passed_allies = true
	# 置ける地雷の数は置く・爆発するたびに変わるので、表示を毎フレーム更新する。
	_update_status()


## 新しくゲームを始める（リザルトの「やり直す」も、ここから同じ始め方で始め直す）。残機は本編 3、エクストラ 5 から（Lives）。
func _start_new_game() -> void:
	_lives.reset(GameStart.course)
	_stats.reset()
	_difficulty = _game_difficulty()
	_random_seed = RandomEnemies.make_run_seed()
	var first_stage: int = _first_stage()
	_counts_as_run = GameStart.mode == GameStart.Mode.NEW_GAME and first_stage == GameStart.FIRST_STAGE
	_passed_allies = false
	_saved_new_record = false
	_saved_medal_news.clear()
	_start_stage(first_stage)


## 遊べる面の数。
func _count_stages() -> int:
	return CourseStages.count_stages(GameStart.course)


## 面 stage_number のデータを、ファイルから読む。読めなければ null。
func _load_stage(stage_number: int) -> StageData:
	return StageLoader.load_stage(CourseStages.stage_path(GameStart.course, stage_number), _difficulty)


## 画面に出す、面の呼び方（例: 「STAGE 12」「EX-3」）。
func _stage_label(stage_number: int) -> String:
	return CourseStages.label(GameStart.course, stage_number)


## 残機があるか。無い遊び方（MyStageGame）では、ミスしても減らさず、画面にも出さない。
func _has_lives() -> bool:
	return true


## このゲームの難易度。ふだんは、タイトルの難易度をえらぶ画面で選んだ難易度。「ロード」のつづきは、そこで選んだ
## 難易度。Wi-Fi の「つづきから」は、セーブしてある難易度（いちばん先の面にたどり着いたときの難易度）。
func _game_difficulty() -> Difficulty.Level:
	if GameStart.mode != GameStart.Mode.CONTINUE or GameStart.continues_chosen_level:
		return GameStart.difficulty
	var save: SaveData = SaveData.new(save_path)
	save.read()
	return save.difficulty


## このゲームを始める面。ふだんは、タイトルが GameStart に入れた面（「はじめから」は 1面、「面をえらぶ（テスト用）」は
## 選んだ面。面が無い番号なら、近いほうの端の面）。「つづきから」は、セーブしてあるいちばん先の面
## （「やり直す」のときも読み直すので、このゲームで先に進んでいれば、その面から）。
func _first_stage() -> int:
	if GameStart.mode == GameStart.Mode.CONTINUE:
		var save: SaveData = SaveData.new(save_path)
		save.read()
		return save.continue_stage_for(_game_difficulty(), _stage_count)
	return clampi(GameStart.stage_number, GameStart.FIRST_STAGE, maxi(_stage_count, GameStart.FIRST_STAGE))


## 面 stage にたどり着いたことを、いまの難易度といっしょにセーブする。
## セーブしない始め方（確認用シーンや面えらび）のときは書かない。
func _save_progress(stage: int) -> void:
	if not GameStart.saves_progress():
		return
	var save: SaveData = SaveData.new(save_path)
	save.read()
	if save.record_reached(stage, _difficulty) != OK:
		push_warning("セーブできなかった: " + save_path)


## 最後の面をクリアしたことをセーブする（ステージメイクで、敵を 12 台まで置けるようにするため）。
## セーブしない始め方（確認用シーンや面えらび）のときは書かない。
## エクストラは進み具合をセーブしないが、通しで最後までクリアしたことだけは残す（ダークレッドを使えるようにする印）。
## 設定の「自分と味方の弾」が「当たらない」で記録に入らない回でも、クリアはクリアなので残す。
func _save_all_clear() -> void:
	var is_extra_run: bool = GameStart.course == RunRecord.Course.EXTRA and (_counts_as_run or _passed_allies)
	if not GameStart.saves_progress() and not is_extra_run:
		return
	var save: SaveData = SaveData.new(save_path)
	save.read()
	var error: Error = save.record_extra_clear() if is_extra_run else save.record_all_clear()
	if error != OK:
		push_warning("セーブできなかった: " + save_path)


## 確認用: エディタから実行したときだけ、前後の面へ切り替える（最後の面の次は1面に戻る）。
func _debug_change_stage(step: int) -> void:
	if not OS.has_feature("editor") or _stage_count <= 0:
		return
	_phase_timer.stop()
	# GAME OVER の後でも続けて確かめられるよう、残機が無ければ最初の数に戻す。
	if _lives.is_empty():
		_lives.reset(GameStart.course)
	_counts_as_run = false
	_passed_allies = false
	_start_stage(wrapi(_stage_number + step, 1, _stage_count + 1))


## 確認用: エディタから実行したときだけ、自機の無敵を入れる・切る（倒れずに面の最後まで確かめるため）。
## 書き出したゲームでは何もしないので、仕様書 4-2 の一撃ルールは変わらない。
func _debug_toggle_invincible() -> void:
	if not OS.has_feature("editor"):
		return
	_invincible = not _invincible
	_apply_invincible()
	_update_status()


## いまの自機（協力プレイでは全員）に、無敵の入・切を伝える。面を作り直したときも呼んで、新しい自機に引きつぐ。
func _apply_invincible() -> void:
	if _world == null:
		return
	for each_player: Player in _world.players:
		if is_instance_valid(each_player):
			each_player.invincible = _invincible


## 面を最初から作り直し、開始表示を出す。keep_defeated が true（ミスのあとのやり直し）のときだけ、
## ミスが決まる前に倒れた敵を置かない（仕様書 4-2）。残りの敵は、ステージファイルの最初の位置から始める。
func _start_stage(stage_number: int, keep_defeated: bool = false) -> void:
	if not keep_defeated:
		_defeated_cells.clear()
	_stage_number = stage_number
	_stats.reached_stage = stage_number
	# 確認用の面の切り替え（PageUp / PageDown）で ALL CLEAR から戻ったときに、見出しが残らないようにする。
	_stats.cleared_all = false
	_result_screen.hide()
	# 開始のジングルと重ならないよう、開始表示の間は BGM を止めておく。
	_stop_bgm()
	if _world != null:
		remove_child(_world)
		_world.queue_free()
		_world = null

	var data: StageData = _load_stage(stage_number)
	if data == null:
		_stage_intro.hide()
		_finish_game(Phase.GAME_OVER, "%s ERROR" % _stage_label(stage_number))
		_update_status()
		return
	CourseStages.apply_look(GameStart.course, data)
	# 「ランダムな敵」では、敵の色だけをくじで決め直す。協力プレイの足し算や、倒れた敵を外すより先に行う。
	if GameStart.uses_random_enemies():
		RandomEnemies.apply(data, RandomEnemies.make_pool(save_path, record_path), _random_seed)
	# 協力プレイでは、人数に合わせて敵を足す（仕様書 8-1）。
	# 倒れた敵を外すより先に足すのは、足した敵もミスの前に倒れたら、やり直しで出てこないようにするため
	# （足す位置は毎回同じなので、開始マスで見分けられる）。
	CoopEnemies.add(data, _players_for_enemies(stage_number))
	# 「残り1台」の BGM の層は、はじめから1台の面では入れないので、倒れた敵を外す前の数を覚えておく（仕様書 11-1）。
	_stage_enemy_count = data.enemy_types.size()
	# 開始表示の台数と画面上部の「敵 N」も、外したあとの残りの数になる。
	data.remove_enemies_at(_defeated_cells)
	_stage_data = data

	_world = World.new()
	_world.name = "World"
	add_child(_world)
	_prepare_world()
	_world.build(data, DIFFICULTY_DATA.get_aim_fire_rate_scale(_difficulty),
			clampi(GameStart.player_count, GameStart.MIN_PLAYERS, GameStart.MAX_PLAYERS),
			_stat_overrides())
	_apply_invincible()
	# 協力プレイでは、全員撃破されたときだけミスにする（仕様書 8-1）。1人がやられても、残りの人で続けられ、
	# やられた人は次の面（ミスしたときは、やり直しの面）で復帰する。残機も、ミスのときに1つだけ減る。
	_world.all_players_destroyed.connect(_on_player_destroyed)
	_world.enemy_destroyed.connect(_on_enemy_destroyed)
	# 開始表示の間は、面の中身をまるごと止める。
	_world.process_mode = Node.PROCESS_MODE_DISABLED

	_phase = Phase.INTRO
	_show_message(_stage_label(stage_number), "")
	_begin_intro(keep_defeated)


## 作る前の面に、自機の決まりを入れる。
func _prepare_world() -> void:
	# スペシャルモードでは、1P が選んだ色の戦車に乗る（それ以外は空で、ふつうの自機）。
	_world.ride_type = GameStart.active_ride_type()
	_world.ride_levels = GameStart.ride_levels


## 面 stage_number に、何人ぶんの敵を置くか（Wi-Fi で、とちゅうから1人になった面だけ、遊ぶ人数とちがう）。
func _players_for_enemies(_stage: int) -> int:
	return GameStart.player_count


## 作った面の開始表示を始める。_start_stage と分けるのは、Wi-Fi の2人では、相手の用意ができるまで待ってから
## 始めるため。
func _begin_intro(keep_defeated: bool) -> void:
	_show_message(_stage_label(_stage_number), "")
	_show_intro(keep_defeated)
	_update_status()
	Sfx.play(self, Sfx.STAGE_START, -3.0, 0.0)
	_phase_timer.start(INTRO_SECONDS)


## 開始表示の、面の呼び方のほかに出すもの（敵の色と台数・ヒント・「NEW!」と、タッチのときの残機）。
func _show_intro(keep_defeated: bool) -> void:
	# その面で初めて役に立つ知識があれば、開始表示に出す（仕様書 4-2。例: 4面の同士討ち）。ヒントは本編の面だけ。
	var hint: String = StageHints.get_hint(_stage_number) if GameStart.course == RunRecord.Course.MAIN else ""
	# その面で初めて出てくる敵には「NEW!」を付ける。ミスのやり直しでは、動かさずに、はじめから付けておく。
	_stage_intro.show_enemies(_stage_data, hint,
			NewEnemies.find(GameStart.course, _stage_number, _difficulty, _stage_data), not keep_defeated)
	_touch_hud.show_stage_lives(_lives.count)


func _on_phase_timer_timeout() -> void:
	match _phase:
		Phase.INTRO:
			_world.process_mode = Node.PROCESS_MODE_INHERIT
			# じゅんびタイム: 動き始めてからしばらくは、敵に弾を撃たせない。
			_world.hold_enemy_fire(_prepare_seconds())
			_phase = Phase.PLAYING
			_stage_intro.hide()
			_show_message("", "")
			_play_bgm()
		Phase.CLEARED:
			_go_to_next_stage()
		Phase.MISSED:
			if _lives.is_empty():
				_finish_game(Phase.GAME_OVER, ResultScreen.HEADING_GAME_OVER)
			else:
				ScreenWipe.run(self, _start_stage.bind(_stage_number, true))
		Phase.GAME_OVER, Phase.ALL_CLEAR:
			_show_result()


## 敵の色ごとの、性能の上書き（むずかしいの強化と、スペシャルモードの「敵の強さ」）。
func _stat_overrides() -> Dictionary[String, Dictionary]:
	_special_boosts = null
	if GameStart.mode == GameStart.Mode.SPECIAL:
		match GameStart.foe_mode:
			FoeTuning.Mode.AUTO:
				_special_boosts = EnemyBoosts.new(_stage_data.enemy_types, _stage_number, _random_seed, DIFFICULTY_DATA, _difficulty)
				return _special_boosts.overrides
			FoeTuning.Mode.CUSTOM:
				return FoeTuning.make_overrides(_stage_data.enemy_types, GameStart.foe_levels, DIFFICULTY_DATA, _difficulty)
	return DIFFICULTY_DATA.get_stat_overrides(_difficulty)


## 一時停止の画面に上げ幅を出す、敵の強化（「強化あり」と、スペシャルの「自動で強くする」だけ）。ふだんは null。
func _enemy_boosts() -> EnemyBoosts:
	return _special_boosts


## じゅんびタイムの長さ（秒）。
func _prepare_seconds() -> float:
	return PREPARE_SECONDS


## クリア表示のあと、次の面へ進む（「強化あり」では、先にパーツを選ぶ）。
func _go_to_next_stage() -> void:
	ScreenWipe.run(self, _start_stage.bind(_stage_number + 1))


func _on_enemy_destroyed(enemies_left: int) -> void:
	if _is_game_running():
		_stats.enemies_destroyed += 1
	_update_status()
	if _phase == Phase.PLAYING and enemies_left > 0:
		_touch_hud.show_enemies_left(enemies_left)
	if _phase == Phase.PLAYING:
		_bgm.update(_remaining_enemy_types())
	# ミスが先に決まっていたら、その後に敵が全滅してもクリアにしない。
	if _phase != Phase.PLAYING or enemies_left > 0:
		return
	_celebrate_clear()
	if _stage_number >= _stage_count:
		# 最後の面ではゲームが終わるので、残機は増やさない（増やしても使う面がない）。
		_stats.cleared_all = true
		_save_all_clear()
		_finish_game(Phase.ALL_CLEAR, ResultScreen.HEADING_ALL_CLEAR)
	else:
		# 5 面クリアするごとに残機が増える（本編は 1、30 面から先は 2、エクストラは 3。仕様書 4-2）。
		# 増えた数は「CLEAR」の下に出して知らせる。
		var bonus_lives: int = _lives.add_clear(_stage_number)
		# 次の面から「つづきから」で始められるよう、クリアしたその場でセーブする（仕様書 F-18）。
		_save_progress(_stage_number + 1)
		_show_clear(bonus_lives)
		# 画面をふさぐ時間もこの中に入れて、次の面が出るまでの時間を変えない。
		_phase_timer.start(CLEAR_SECONDS - ScreenWipe.CLOSE_SECONDS)
	_update_status()


## クリアが決まったときの片づけと音。
func _celebrate_clear() -> void:
	# クリアが決まった後に流れ弾や地雷でミスにならないよう、弾と地雷を消す。
	_world.remove_bullets_and_mines()
	_stop_bgm()
	Sfx.play(self, Sfx.STAGE_CLEAR, -3.0, 0.0)


func _show_clear(bonus_lives: int) -> void:
	_phase = Phase.CLEARED
	_show_message("CLEAR", BONUS_LIFE_TEXT % bonus_lives if bonus_lives > 0 else "")


func _on_player_destroyed() -> void:
	if _phase != Phase.PLAYING:
		return
	# ミスが決まった時点までに倒れた敵だけを覚える。同じフレームで自機より後に倒れた敵は、やり直すと出てくる。
	# そうしないと、そこで最後の1台が倒れたとき、敵が0台の面になってクリアできなくなるため。
	_defeated_cells.append_array(_world.destroyed_enemy_cells)
	if _has_lives():
		_lives.lose_one()
	_stats.misses += 1
	_show_miss()
	# やり直すときは、画面をふさぐ時間もこの中に入れる（GAME OVER のときは、画面を切りかえない）。
	_phase_timer.start(MISS_SECONDS if _lives.is_empty() else MISS_SECONDS - ScreenWipe.CLOSE_SECONDS)


## ミス表示。このあと、残機があれば同じ面をやり直し、無ければ GAME OVER になる。
func _show_miss() -> void:
	_phase = Phase.MISSED
	# ミスが決まったら、敵・弾・地雷をその場で止める（自機の爆発だけは最後まで見せる）。
	# 止めないと、MISS 表示の間に敵が動いたり倒れたりして、何が起きたか分かりにくいため。
	_world.freeze()
	_show_message(MISS_TEXT, "")
	if _has_lives():
		_touch_hud.show_miss(_lives.count, MISS_SECONDS)
	_update_status()
	_stop_bgm()
	Sfx.play(self, Sfx.PLAYER_MISS, -3.0, 0.0)


## ゲームが終わる（GAME OVER / ALL CLEAR）前か。終わったあとの時間や、
## GAME OVER 表示の間に敵どうしで倒れた分は、記録に入れないために使う。
func _is_game_running() -> bool:
	return _phase != Phase.GAME_OVER and _phase != Phase.ALL_CLEAR and _phase != Phase.RESULT


## ゲームを終える。message を少し見せてから、リザルト画面を出す。
func _finish_game(end_phase: Phase, message: String) -> void:
	_phase = end_phase
	_show_message(message, "")
	_phase_timer.start(RESULT_DELAY_SECONDS)


func _show_result() -> void:
	_phase = Phase.RESULT
	_show_message("", "")
	# ボタンをクリックしたときに、後ろの自機が弾を撃ったり動いたりしないよう、面を止める。
	if _world != null:
		_world.process_mode = Node.PROCESS_MODE_DISABLED
	# タッチの「やり直す」には、どの面からやり直すかも書く（_start_new_game と同じ決め方）。
	_result_screen.show_result(_stats, _record_run(),
			_stage_label(_stats.reached_stage), _stage_label(_first_stage()))


## このゲームを通しの記録に入れて、リザルト画面に出す称号とお知らせを返す。
## 途中でやめるとき（一時停止から「タイトルへ」・窓を閉じる）も、そこまでの記録を残すために呼ぶ。
## 記録に入れないゲームでも、「つづきから」のときは、記録に入らないことを知らせる。
func _record_run() -> ResultScreen.RunInfo:
	var info: ResultScreen.RunInfo = ResultScreen.RunInfo.new()
	if not _counts_as_run:
		info.not_counted = GameStart.mode == GameStart.Mode.CONTINUE
		info.passed_allies = _passed_allies
		# スマホでアプリを離れたときに残した分（_save_run_so_far）は、そのあと記録に入らなくなっても残っている。
		# そのとき出るはずだったお知らせを、だまって捨てない。
		info.new_record = _saved_new_record
		info.medal_news = _saved_medal_news
		return info
	# 「CLEAR」の表示中にやめたときは、その面もクリアした数に入るよう、次の面に着いたことにする（セーブと同じ）。
	var reached_stage: int = _stats.reached_stage + (1 if _phase == Phase.CLEARED else 0)
	var record: RunRecord = RunRecord.new(GameStart.course, record_path)
	record.read()
	info.counted = true
	var cleared_stages: int = RunRecord.cleared_count(reached_stage, _stats.cleared_all)
	info.title_name = RunTitles.name_for(cleared_stages, _stats.cleared_all)
	info.new_record = record.record_run(_difficulty, reached_stage, _stats.cleared_all) or _saved_new_record
	info.medal_news = _saved_medal_news + _award_medals(cleared_stages)
	var medals: Medals = Medals.new(record_path)
	medals.read()
	var goal: Array = medals.next_goal(GameStart.course, cleared_stages, _stage_count, _difficulty)
	if not goal.is_empty():
		info.cleared_stages = cleared_stages
		info.next_medal_goal = goal[0]
		info.next_medal_name = goal[1]
	# 「やり直す」で同じゲームをもう一度記録しないよう、一度記録したら外す（やり直すと、また入れる）。
	_counts_as_run = false
	return info


## 通しを続けたまま、そこまでの記録を残す。もどってきて先へ進めば、リザルトなどでもう一度記録する
## （例: 12 面で電話に出て、そのあと 15 面で終わる → 15 面の記録になり、「記録更新！」も出る）。
func _save_run_so_far() -> void:
	if not _counts_as_run:
		return
	var info: ResultScreen.RunInfo = _record_run()
	_saved_new_record = info.new_record
	_saved_medal_news = info.medal_news
	_counts_as_run = true


## この通し（cleared_stages 面クリア）で条件に合ったメダルを記録して、新しくもらったか星が増えたメダルのお知らせを返す
## （例: むずかしいで全クリア、ミス2回 → 「銅・銀・金・プラチナ・虹メダル★★★ 獲得！」）。
func _award_medals(cleared_stages: int) -> Array[String]:
	var medals: Medals = Medals.new(record_path)
	medals.read()
	var before: Dictionary[Medals.Kind, Difficulty.Level] = medals.levels.duplicate()
	# エクストラの全クリアで、本編のメダルまでもらえてしまわないよう、コースで条件を分ける。
	var earned: Array[Medals.Kind] = []
	if GameStart.course == RunRecord.Course.EXTRA:
		earned = Medals.earned_in_extra(_stats.cleared_all, _stats.misses)
	else:
		earned = Medals.earned_in_main(cleared_stages, _stats.cleared_all, _stats.misses)
	var changed: Array[Medals.Kind] = medals.award(earned, _difficulty)
	return Medals.news_lines(changed, _difficulty, before)


## 一時停止（仕様書 4-1）。面もタイマーも効果音もまとめて止まり、記録の時間も進まない
## （止めている間は、このノードの _process も呼ばれないため）。
## BGM だけは、こもらせて小さく流し続ける（BgmMuffle。仕様書 11-1）。
## GAME OVER やリザルトの間は、止めても意味がないので止めない。
func _pause() -> void:
	if not _is_game_running():
		return
	get_viewport().set_input_as_handled()
	get_tree().paused = true
	_pause_menu.continue_label = _continue_label()
	_pause_menu.show_enemy_boosts(_enemy_boosts())
	_pause_menu.open()


## いまタイトルへもどったら「つづきから」で始まる面の呼び方（例: 「STAGE 12」）。セーブしない遊び方なら空。
## セーブは面をクリアしたときだけなので、面のとちゅうでやめると、その面のはじめからになる（タッチの一時停止で、
## 「タイトルへ」の下に出す）。まだ1面もクリアしていなければ、タイトルの「つづきから」は押せないので空にする。
func _continue_label() -> String:
	if not GameStart.saves_progress():
		return ""
	var save: SaveData = SaveData.new(save_path)
	save.read()
	if save.reached_for(_difficulty) <= GameStart.FIRST_STAGE:
		return ""
	return CourseStages.label(GameStart.course, save.continue_stage_for(_difficulty, _stage_count))


func _resume() -> void:
	_pause_menu.close()
	get_tree().paused = false


func _on_title_selected() -> void:
	# 途中でやめても、そこまでの記録を残す（リザルトから来たときは、もう記録してあるので何もしない）。
	_record_run()
	_bgm.fade_out(ScreenWipe.CLOSE_SECONDS)
	ScreenWipe.change_scene(self, TITLE_SCENE_PATH)


## BGM を頭から流す。層の音量は、いま残っている敵で決める（ミスのやり直しでは、倒れた敵は入らない）。
func _play_bgm() -> void:
	_bgm.play(_remaining_enemy_types(), _stage_enemy_count)


func _stop_bgm() -> void:
	if _bgm != null:
		_bgm.stop()


## いまの面で残っている敵の色（"gray" など）。面の敵から、この面で倒れた敵を外したもの。
func _remaining_enemy_types() -> Array[String]:
	var types: Array[String] = []
	if _stage_data == null or _world == null:
		return types
	for index: int in _stage_data.enemy_types.size():
		if not _world.destroyed_enemy_cells.has(_stage_data.enemy_cells[index]):
			types.append(_stage_data.enemy_types[index])
	return types


func _show_message(message: String, hint: String) -> void:
	_message_label.text = message
	_hint_label.text = hint
	_banner.present(BANNER_KINDS.get(_phase, StageBanner.Kind.NONE), message, hint)


func _update_status() -> void:
	var enemies_left: int = _world.enemies_left if _world != null else 0
	var mines_available: int = 0
	var own_player: Player = _own_player()
	if own_player != null:
		mines_available = own_player.get_mines_available()
		_max_mines = own_player.stats.max_mines
	# 地雷の数は 1P のもの。協力プレイで全員ぶん並べると、上部の表示が長くなりすぎるため。
	var lives_text: String = LIVES_STATUS_TEXT % _lives.count if _has_lives() else ""
	_status_label.text = "%s%s    敵 %d    地雷 %d" % [
			_stage_label(_stage_number), lives_text, enemies_left, mines_available]
	if _invincible:
		_status_label.text += INVINCIBLE_STATUS_TEXT
	_status_bar.show_status(_stage_label(_stage_number), _lives.count if _has_lives() else -1, mines_available, _max_mines,
			INVINCIBLE_STATUS_TEXT.strip_edges() if _invincible else "")
	_show_enemy_icons()


## 上の列に、この面の敵を1台ずつ出す。倒れた敵は、開始マスで見分ける。
func _show_enemy_icons() -> void:
	var types: Array[String] = []
	var alive: Array[bool] = []
	if _stage_data != null and _world != null:
		types = _stage_data.enemy_types
		for cell: Vector2i in _stage_data.enemy_cells:
			alive.append(not _world.destroyed_enemy_cells.has(cell))
	_status_bar.show_enemies(types, alive)


## 画面上部の「地雷」の数を出す自機（1P）。撃破されていれば null。
func _own_player() -> Player:
	return _world.player if _world != null and is_instance_valid(_world.player) else null
