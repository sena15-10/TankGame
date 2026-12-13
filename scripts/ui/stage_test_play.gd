class_name StageTestPlay
extends Node2D
## ステージメイクのテストプレイ（仕様書 8-2）。作っている途中のステージを、その場で遊ぶ。
## 面の中身は、本編と同じ World をそのまま使う（敵の動きや弾を、本編と同じにするため）。
## ためすための機能なので、残機・セーブ・リザルトはなく、敵を全滅させる・自機がやられる・Esc のどれかで終わる。
## 終わったら finished を出すだけで、編集画面に戻す（面を片づける）のは、呼んだ側が stop() でする。
## 「みんなで遊ぶ（協力）」も、人数を変えてこれで遊ぶ。終わり方は同じで、全員やられたら MISS
## （置いたとおりの敵で遊ぶ。本編の協力プレイと違い、人数に合わせて敵は足さない。残機もない）。

## テストプレイが終わった。
signal finished(result: Result)

enum Result { CLEAR, MISS, QUIT }

const DIFFICULTY_DATA: Difficulty = preload("res://data/difficulty.tres")
const STATUS_TEXT: String = "テストプレイ   敵 %d   Esc: 編集にもどる"
## みんなで遊ぶときの上の表示。%d に人数と、残りの敵の数が入る。
const COOP_STATUS_TEXT: String = "みんなで遊ぶ（協力 %d人）   敵 %d   Esc: 編集にもどる"
## 2P からはゲームパッドで動かすので、足りないときは上の表示に付け足す。%d に足りない台数が入る。
## 止めはしない（あとからつないでも動かせるため。人数をえらぶ画面と同じ考え）。
const PAD_SHORT_TEXT: String = "   パッドが %d 台足りません"
const CLEAR_TEXT: String = "CLEAR"
const MISS_TEXT: String = "MISS"

## 始まる前に、面を止めたまま見せておく時間（秒）。どこに敵がいるかを見てから始められるように。
@export var ready_seconds: float = 1.0
## 「CLEAR」「MISS」を見せてから、編集画面に戻るまでの時間（秒）。
@export var end_seconds: float = 1.5

var world: World = null

## 遊んでいる人数（テストプレイは 1人）。
var player_count: int = GameStart.MIN_PLAYERS

var _result: Result = Result.QUIT
var _ended: bool = false

@onready var _status_label: Label = $Hud/StatusLabel
@onready var _message_label: Label = $Hud/MessageLabel
@onready var _timer: Timer = $Timer
@onready var _hud: CanvasLayer = $Hud


func _ready() -> void:
	_timer.timeout.connect(_on_timer_timeout)
	_hud.hide()


func is_playing() -> bool:
	return world != null


## data の面で遊び始める。data は遊ぶ用の写し（StageEdit.make_play_data）を渡す。
## count は遊ぶ人数（2人以上なら協力プレイ）。自機は data の player_starts の順に置く。
func start(data: StageData, count: int = GameStart.MIN_PLAYERS) -> void:
	stop()
	player_count = clampi(count, GameStart.MIN_PLAYERS, GameStart.MAX_PLAYERS)
	world = World.new()
	world.name = "World"
	add_child(world)
	world.build(data, DIFFICULTY_DATA.get_aim_fire_rate_scale(Difficulty.DEFAULT_LEVEL), player_count)
	world.all_players_destroyed.connect(_end.bind(Result.MISS, MISS_TEXT))
	world.enemy_destroyed.connect(_on_enemy_destroyed)
	# 始まる前の少しの間は、面の中身をまるごと止める。
	world.process_mode = Node.PROCESS_MODE_DISABLED
	_ended = false
	_message_label.text = ""
	_update_status()
	_hud.show()
	_timer.start(ready_seconds)


## 面を片づける（遊んでいなければ何もしない）。
func stop() -> void:
	_timer.stop()
	_hud.hide()
	if world == null:
		return
	remove_child(world)
	world.queue_free()
	world = null


func _unhandled_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if not is_playing() or key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_timer.stop()
		finished.emit(Result.QUIT)


func _on_enemy_destroyed(enemies_left: int) -> void:
	_update_status()
	if enemies_left <= 0:
		_end(Result.CLEAR, CLEAR_TEXT)


## 勝ち負けが決まった。面を止めて結果を少し見せてから、finished を出す。
## 先に決まったほうだけを使う（最後の敵と自機が同時にやられたときに、2回終わらないように）。
func _end(result: Result, message: String) -> void:
	if _ended:
		return
	_ended = true
	_result = result
	world.freeze()
	_message_label.text = message
	_timer.start(end_seconds)


func _on_timer_timeout() -> void:
	if _ended:
		finished.emit(_result)
	elif world != null:
		world.process_mode = Node.PROCESS_MODE_INHERIT


func _update_status() -> void:
	if player_count <= GameStart.MIN_PLAYERS:
		_status_label.text = STATUS_TEXT % world.enemies_left
		return
	var text: String = COOP_STATUS_TEXT % [player_count, world.enemies_left]
	# 1P はキーボード＋マウスなので、いるパッドは「人数 − 1」台。
	var short: int = player_count - GameStart.MIN_PLAYERS - Input.get_connected_joypads().size()
	if short > 0:
		text += PAD_SHORT_TEXT % short
	_status_label.text = text
