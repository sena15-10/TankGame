extends Node2D
## ゲーム全体の流れ: 開始表示 → プレイ → クリア / ミス → 次の面 / やり直し / 終了。

enum Phase {
	INTRO,  ## 「STAGE n」と、敵の色アイコンと台数を表示中。誰も動けない。
	PLAYING,
	CLEARED,  ## 「CLEAR」を表示中。
	MISSED,  ## 自機が撃破された直後。
	GAME_OVER,
	ALL_CLEAR,
}

const INTRO_SECONDS: float = 2.0
## じゅんびタイム（秒）。開始表示が終わってからこの時間は、敵は弾を撃たない（仕様書 4-2）。
const PREPARE_SECONDS: float = 1.5
const CLEAR_SECONDS: float = 2.0
## 自機が撃破されてから、やり直し（または GAME OVER）までの時間。爆発を見せるため。
const MISS_SECONDS: float = 1.5
const RESTART_HINT: String = "R キーで 1面からやり直す"
## ミス表示（仕様書 4-3）。自機が撃破されてから、やり直し（または GAME OVER）までの間に出す。
const MISS_TEXT: String = "MISS"
## 5 面クリアして残機が増えたときに、「CLEAR」の下に出す。
const BONUS_LIFE_TEXT: String = "残機 +1"

var _phase: Phase = Phase.INTRO
var _stage_number: int = 1
## 面の数。stages/ にあるステージファイルを数えて決める。
var _stage_count: int = 0
## 残機。数え方（3 から始まり、5 面クリアごとに +1、最大 9）は scripts/lives.gd にまとめてある。
var _lives: Lives = Lives.new()
var _world: World = null
## BGM を鳴らすプレイヤーと、いまの面の曲（Bgm.pick で決める。曲なしの面は null）。
var _bgm_player: AudioStreamPlayer = null
var _stage_bgm: AudioStream = null

@onready var _status_label: Label = $Hud/StatusLabel
@onready var _message_label: Label = $Hud/MessageLabel
@onready var _hint_label: Label = $Hud/HintLabel
@onready var _phase_timer: Timer = $PhaseTimer
@onready var _stage_intro: StageIntro = $Hud/StageIntro


func _ready() -> void:
	_phase_timer.timeout.connect(_on_phase_timer_timeout)
	_bgm_player = AudioStreamPlayer.new()
	_bgm_player.volume_db = Bgm.VOLUME_DB
	# 曲が最後まで流れたら、頭からもう一度流す（stop() で止めたときは finished は出ない）。
	_bgm_player.finished.connect(_bgm_player.play)
	add_child(_bgm_player)
	_stage_count = StageLoader.count_stages()
	_start_new_game()


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	match key_event.physical_keycode:
		KEY_R:
			if _phase == Phase.GAME_OVER or _phase == Phase.ALL_CLEAR:
				_start_new_game()
		KEY_PAGEDOWN:
			_debug_change_stage(1)
		KEY_PAGEUP:
			_debug_change_stage(-1)


func _process(_delta: float) -> void:
	# 置ける地雷の数は置く・爆発するたびに変わるので、表示を毎フレーム更新する。
	_update_status()


func _start_new_game() -> void:
	_lives.reset()
	_start_stage(1)


## 確認用: エディタから実行したときだけ、前後の面へ切り替える（最後の面の次は1面に戻る）。
func _debug_change_stage(step: int) -> void:
	if not OS.has_feature("editor") or _stage_count <= 0:
		return
	_phase_timer.stop()
	# GAME OVER の後でも続けて確かめられるよう、残機が無ければ最初の数に戻す。
	if _lives.is_empty():
		_lives.reset()
	_start_stage(wrapi(_stage_number + step, 1, _stage_count + 1))


## 面を最初から作り直し、開始表示を出す。
func _start_stage(stage_number: int) -> void:
	_stage_number = stage_number
	# 開始のジングルと重ならないよう、開始表示の間は BGM を止めておく。
	_stop_bgm()
	if _world != null:
		remove_child(_world)
		_world.queue_free()
		_world = null

	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(stage_number))
	if data == null:
		_phase = Phase.GAME_OVER
		_stage_intro.hide()
		_show_message("STAGE %d ERROR" % stage_number, RESTART_HINT)
		_update_status()
		return

	_world = World.new()
	_world.name = "World"
	add_child(_world)
	_world.build(data)
	_world.player_destroyed.connect(_on_player_destroyed)
	_world.enemy_destroyed.connect(_on_enemy_destroyed)
	# 開始表示の間は、面の中身をまるごと止める。
	_world.process_mode = Node.PROCESS_MODE_DISABLED
	_stage_bgm = Bgm.pick(data)

	_phase = Phase.INTRO
	_show_message("STAGE %d" % stage_number, "")
	# その面で初めて役に立つ知識があれば、開始表示に出す（仕様書 4-2。例: 4面の同士討ち）。
	_stage_intro.show_enemies(data, StageHints.get_hint(stage_number))
	_update_status()
	Sfx.play(self, Sfx.STAGE_START, -3.0, 0.0)
	_phase_timer.start(INTRO_SECONDS)


func _on_phase_timer_timeout() -> void:
	match _phase:
		Phase.INTRO:
			_world.process_mode = Node.PROCESS_MODE_INHERIT
			# じゅんびタイム: 動き始めてからしばらくは、敵に弾を撃たせない。
			_world.hold_enemy_fire(PREPARE_SECONDS)
			_phase = Phase.PLAYING
			_stage_intro.hide()
			_show_message("", "")
			_play_bgm()
		Phase.CLEARED:
			_start_stage(_stage_number + 1)
		Phase.MISSED:
			if _lives.is_empty():
				_phase = Phase.GAME_OVER
				_show_message("GAME OVER", RESTART_HINT)
			else:
				_start_stage(_stage_number)


func _on_enemy_destroyed(enemies_left: int) -> void:
	_update_status()
	# ミスが先に決まっていたら、その後に敵が全滅してもクリアにしない。
	if _phase != Phase.PLAYING or enemies_left > 0:
		return
	# クリアが決まった後に流れ弾や地雷でミスにならないよう、弾と地雷を消す。
	_world.remove_bullets_and_mines()
	_stop_bgm()
	Sfx.play(self, Sfx.STAGE_CLEAR, -3.0, 0.0)
	if _stage_number >= _stage_count:
		# 最後の面ではゲームが終わるので、残機は増やさない（増やしても使う面がない）。
		_phase = Phase.ALL_CLEAR
		_show_message("ALL CLEAR", RESTART_HINT)
	else:
		# 5 面クリアするごとに残機が 1 増える（仕様書 4-2）。増えたことは「CLEAR」の下に出して知らせる。
		var got_bonus_life: bool = _lives.add_clear()
		_phase = Phase.CLEARED
		_show_message("CLEAR", BONUS_LIFE_TEXT if got_bonus_life else "")
		_phase_timer.start(CLEAR_SECONDS)
	_update_status()


func _on_player_destroyed() -> void:
	if _phase != Phase.PLAYING:
		return
	_lives.lose_one()
	_phase = Phase.MISSED
	# ミス表示。このあと、残機があれば同じ面をやり直し、無ければ GAME OVER になる。
	_show_message(MISS_TEXT, "")
	_update_status()
	_stop_bgm()
	Sfx.play(self, Sfx.PLAYER_MISS, -3.0, 0.0)
	_phase_timer.start(MISS_SECONDS)


## いまの面の曲を頭から流す。曲が決まっていない面では何も流さない。
func _play_bgm() -> void:
	if _stage_bgm == null:
		return
	_bgm_player.stream = _stage_bgm
	_bgm_player.play()


func _stop_bgm() -> void:
	if _bgm_player != null:
		_bgm_player.stop()


func _show_message(message: String, hint: String) -> void:
	_message_label.text = message
	_hint_label.text = hint


func _update_status() -> void:
	var enemies_left: int = _world.enemies_left if _world != null else 0
	var mines_available: int = 0
	if _world != null and is_instance_valid(_world.player):
		mines_available = _world.player.get_mines_available()
	_status_label.text = "STAGE %d    残機 %d    敵 %d    地雷 %d" % [
			_stage_number, _lives.count, enemies_left, mines_available]
