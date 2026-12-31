class_name PowerUpGame
extends "res://scripts/game.gd"
## 「強化あり」で本編の50面を遊ぶ画面（仕様書 4-8）。1人用。
## 本編と同じ流れを使い、ちがう所だけを、ここで変える:
## ・5・10・15…面をクリアすると、次の面へ進む前に、パーツのカードを1枚選ぶ（PowerUpDraw・PowerUpSelect）
## ・選んだパーツは次の面から効き、ミスしても、このゲームが終わるまで消えない
## ・残機は、25面までは本編と同じように増え、30面からはパーツとどちらかを選ぶ（PowerUpLives）
## ・本編のセーブ・称号・メダルには残さない（GameStart.Mode.POWER_UP）
## シーン（scenes/power_up_game.tscn）は main.tscn と同じ中身で、スクリプトだけがちがう。

## 自機のもとの性能。
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")

## いま持っているパーツ。
var power_ups: PowerUps = PowerUps.new()
## 候補のくじのもと。ゲームを始めるたびに引き直す。
var _draw_seed: int = 0
## いまのクリアで増えた残機（選ぶ画面にも出す）。
var _gained_lives: int = 0
var _select: PowerUpSelect = null


func _ready() -> void:
	_lives = PowerUpLives.new()
	_select = PowerUpSelect.new()
	_select.selected.connect(_on_card_selected)
	$Hud.add_child(_select)
	# 選んでいる間も一時停止できるので、一時停止の画面より後ろに置く。
	$Hud.move_child(_select, _pause_menu.get_index())
	super()


## 選んでいる間は、合計時間に入れない（ゆっくり考えても、記録が悪くならないように）。
func _process(delta: float) -> void:
	if not _select.visible:
		super(delta)


func _start_new_game() -> void:
	power_ups = PowerUps.new()
	_draw_seed = RandomEnemies.make_run_seed()
	super()


## 確認用の面の切り替えで、選ぶ画面が残らないようにする。
func _start_stage(stage_number: int, keep_defeated: bool = false) -> void:
	_select.hide()
	super(stage_number, keep_defeated)


func _prepare_world() -> void:
	super()
	_world.player_stats = power_ups.make_stats(PLAYER_STATS)


func _show_clear(bonus_lives: int) -> void:
	_gained_lives = bonus_lives
	super(bonus_lives)


func _go_to_next_stage() -> void:
	if not PowerUpDraw.has_choice(_stage_number, _stage_count):
		super()
		return
	var candidates: Array[StringName] = PowerUpDraw.draw(power_ups, _stage_number, _draw_seed)
	var life_card: int = (_lives as PowerUpLives).card_count(_stage_number)
	if candidates.is_empty() and life_card == 0:
		super()
		return
	# 選ぶためのクリックやキーで、後ろの自機が動いたり撃ったりしないよう、面を止める。
	_world.process_mode = Node.PROCESS_MODE_DISABLED
	_show_message("", "")
	_select.open(_stage_number, power_ups, candidates, _lives.count, _gained_lives, life_card)


func _on_card_selected(id: StringName) -> void:
	if id == PowerUpSelect.LIFE_ID:
		(_lives as PowerUpLives).add_card(_stage_number)
	else:
		power_ups.add(id)
	_update_status()
	super._go_to_next_stage()
