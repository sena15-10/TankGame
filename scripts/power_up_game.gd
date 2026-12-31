class_name PowerUpGame
extends "res://scripts/game.gd"
## 「強化あり」で本編の50面を遊ぶ画面（仕様書 4-8）。1人用。
## 本編と同じ流れを使い、ちがう所だけを、ここで変える:
## ・5・10・15…面をクリアすると、次の面へ進む前に、パーツのカードを1枚選ぶ（PowerUpDraw・PowerUpSelect）
## ・選んだパーツは次の面から効き、ミスしても、このゲームが終わるまで消えない
## ・残機は、25面までは本編と同じように増え、30面からはパーツとどちらかを選ぶ（PowerUpLives）
## ・本編のセーブ・称号・メダルには残さず、強化ありだけのセーブに残す（PowerUpSave）。「ロード」では、選んだパーツを
##   持って、着いた面から始める。カードを選ぶ前にやめたときは、選ぶ画面から始める
## シーン（scenes/power_up_game.tscn）は main.tscn と同じ中身で、スクリプトだけがちがう。


## リザルトに出す、強化ありだけの記録。%s に難易度の名前と、どこまで行ったかが入る。
const RECORD_TEXT: String = "強化あり（%s）の記録：%s"

## いま持っているパーツ。
var power_ups: PowerUps = PowerUps.new()
## 候補のくじのもと。ゲームを始めるたびに引き直す。
var _draw_seed: int = 0
## いまのクリアで増えた残機（選ぶ画面にも出す）。
var _gained_lives: int = 0
## いまのクリアでもらったおまけ（なければ空）。
var _gained_extra: StringName = &""
## ミスのあとのやり直しか（リベンジタイムが効く）。
var _is_retry: bool = false
## 面を始めるかわりに、前の面のカードを選ぶ画面から始めるか（選ぶ前にやめたゲームを、ロードしたとき）。
var _resumes_choice: bool = false
## いまの面の、敵の強化。
var _boosts: EnemyBoosts = null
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
	_resumes_choice = false
	if GameStart.continues_power_ups:
		var slot: PowerUpSave.Slot = _save().read(_game_difficulty())
		if slot.can_continue():
			power_ups.levels = slot.levels
			power_ups.barrier_left = slot.barrier_left
			power_ups.extras = slot.extras
			_draw_seed = slot.run_seed
			_resumes_choice = slot.choosing
	super()


func _first_stage() -> int:
	if GameStart.continues_power_ups:
		return clampi(_save().read(_game_difficulty()).stage, GameStart.FIRST_STAGE, _stage_count)
	return super()


## 確認用の面の切り替えで、選ぶ画面が残らないようにする。
func _start_stage(stage_number: int, keep_defeated: bool = false) -> void:
	_select.hide()
	if _resumes_choice:
		_resumes_choice = false
		_stage_number = stage_number - 1
		_stats.reached_stage = _stage_number
		_gained_lives = 0
		_gained_extra = &""
		_phase = Phase.CLEARED
		_result_screen.hide()
		_go_to_next_stage()
		return
	_is_retry = keep_defeated
	super(stage_number, keep_defeated)
	if _world != null and power_ups.has_extra(PowerUps.MINE_SCOPE):
		_world.add_child(MineScope.new())
	if _world != null and power_ups.has(PowerUps.SNIPE_SCAN):
		_world.add_child(EnemyAimLines.new(power_ups.level_of(PowerUps.SNIPE_SCAN)))


func _prepare_world() -> void:
	super()
	_world.power_ups = power_ups


## 敵のくじは、カードのくじと同じもとから、面と色ごとに引く（EnemyBoosts）。
func _stat_overrides() -> Dictionary[String, Dictionary]:
	_boosts = EnemyBoosts.new(_stage_data.enemy_types, _stage_number, _draw_seed, DIFFICULTY_DATA, _difficulty)
	if power_ups.has_extra(PowerUps.GHOST_EYE):
		var white: Dictionary = _boosts.overrides.get_or_add("white", {})
		white.merge(PowerUps.GHOST_EYE_STATS, true)
	return _boosts.overrides


func _enemy_boosts() -> EnemyBoosts:
	return _boosts


func _prepare_seconds() -> float:
	var seconds: float = super()
	if power_ups.has(PowerUps.FIRST_STRIKE):
		seconds += PowerUps.FIRST_STRIKE_SECONDS
	if _is_retry and power_ups.has_extra(PowerUps.REVENGE_TIME):
		seconds += PowerUps.REVENGE_SECONDS
	return seconds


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
	if _world != null:
		_world.process_mode = Node.PROCESS_MODE_DISABLED
	_show_message("", "")
	_select.open(_stage_number, power_ups, candidates, _lives.count, _gained_lives, life_card,
			_gained_extra)


func _on_card_selected(id: StringName) -> void:
	if id == PowerUpSelect.LIFE_ID:
		(_lives as PowerUpLives).add_card(_stage_number)
	else:
		power_ups.add(id)
	_update_status()
	_record_progress(_stage_number + 1, false)
	super._go_to_next_stage()


func _save() -> PowerUpSave:
	return PowerUpSave.new(save_path)


## 面をクリアしたら残す。カードを選ぶ面なら、選ぶ前だと書いておく。バリアをもどすのと、
## おまけをもらうのは、残す前に済ませる。
func _save_progress(stage: int) -> void:
	if PowerUpDraw.has_choice(stage - 1, _stage_count):
		power_ups.restore_barrier()
	_gained_extra = PowerUpDraw.draw_extra(power_ups, stage - 1, _stage_count, _draw_seed)
	if _gained_extra != &"":
		power_ups.extras.append(_gained_extra)
	_record_progress(stage, PowerUpDraw.has_choice(stage - 1, _stage_count))


func _record_progress(stage: int, choosing: bool) -> void:
	var slot: PowerUpSave.Slot = PowerUpSave.Slot.new()
	slot.stage = stage
	slot.choosing = choosing
	slot.run_seed = _draw_seed
	slot.levels = power_ups.levels
	slot.barrier_left = power_ups.barrier_left
	slot.extras = power_ups.extras
	if _save().record(_difficulty, slot) != OK:
		push_warning("強化ありのセーブができなかった: " + save_path)


func _save_all_clear() -> void:
	if _save().record_all_clear(_difficulty) != OK:
		push_warning("強化ありのセーブができなかった: " + save_path)


func _continue_label() -> String:
	var slot: PowerUpSave.Slot = _save().read(_difficulty)
	return _stage_label(mini(slot.stage, _stage_count)) if slot.can_continue() else ""


## 称号とメダルのかわりに、強化ありだけの「何面まで」をリザルトに出す。
func _record_run() -> ResultScreen.RunInfo:
	var info: ResultScreen.RunInfo = super()
	var slot: PowerUpSave.Slot = _save().read(_difficulty)
	info.net_note = RECORD_TEXT % [Difficulty.LABELS[_difficulty], RunRecord.reach_text(slot.stage, slot.cleared_all)]
	return info
