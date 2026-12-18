extends Control
## スペシャルモード（敵の色の戦車に乗って本編の面を戦う）を始める仕組みの確認用。
## 次のことを自動で調べて OK / NG を出す:
## ・乗る: スペシャルで始めると、1P が選んだ色の戦車（RidePlayer）になり、性能もその色になる
## ・次の面: 面をクリアして次の面へ進んでも、同じ色のまま
## ・セーブしない: スペシャルで遊んでも、本編の「つづきから」のセーブは変わらない
## ・記録しない: スペシャルで遊んでも、通しの記録（称号・メダルのもと）は増えない
## ・もどる: そのあと「はじめから」で始めると、ふつうの自機にもどる（選んだ色が残らない）
## 本物のセーブと記録はよごさないよう、確認用のファイルを使い、終わったら消す。

enum Check { WAITING, OK, NG }

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const TEST_SAVE_PATH: String = "user://test_ride_game_save.cfg"
const TEST_RECORD_PATH: String = "user://test_ride_game_records.cfg"
## 乗る色。黄にするのは、地雷 4 個という、ふつうの自機（2 個）と見分けやすい性能があるため。
const RIDE_TYPE: String = "yellow"
## 本編のセーブに書いておく、着いた面（スペシャルで遊んでも、この値のままかを見る）。
const MAIN_REACHED_STAGE: int = 23
## 通しで遊ぶ面の数（1面 → 2面）。
const PLAY_STAGES: int = 2
const AUTO_TIME_SCALE: float = 4.0
const WAIT_TIMEOUT: float = 12.0
const PANEL_LAYER: int = 2
const PANEL_HEIGHT: float = 120.0
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const SCREEN_WIDTH: float = 832.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = ["乗る", "次の面", "セーブしない", "記録しない", "もどる"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _main: Node2D = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []
## 各面で 1P が乗っていた色（RidePlayer でなければ "ふつう"）と、地雷の数。
var _seen_types: PackedStringArray = PackedStringArray()
var _seen_mines: PackedInt32Array = PackedInt32Array()


func _ready() -> void:
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_clean_up()
	_write_save(MAIN_REACHED_STAGE)
	GameStart.ride_type = RIDE_TYPE
	var played: bool = await _play(GameStart.Mode.SPECIAL, PLAY_STAGES)
	var want_mines: int = RideTank.make_stats(RIDE_TYPE).max_mines
	_notes[0] = "1面の 1P は %s・地雷 %d 個（%s は %d 個）" % [_seen_at(0), _mines_at(0), RIDE_TYPE, want_mines]
	_set_check(0, played and _seen_at(0) == RIDE_TYPE and _mines_at(0) == want_mines)
	_notes[1] = "2面の 1P は %s" % _seen_at(1)
	_set_check(1, played and _seen_at(1) == RIDE_TYPE)
	_set_check(2, played and _check_save_kept())
	_set_check(3, played and _check_no_record())
	# ride_type は残したまま「はじめから」で始める（タイトルで色を選んだあとに、ふつうのゲームを始めた形）。
	_seen_types.clear()
	_seen_mines.clear()
	var replayed: bool = await _play(GameStart.Mode.NEW_GAME, 1)
	_notes[4] = "「はじめから」の 1P は %s" % _seen_at(0)
	_set_check(4, replayed and _seen_at(0) == "ふつう")
	_clean_up()
	_reset_game_start()
	var parts: PackedStringArray = PackedStringArray()
	var failed: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
		if _checks[index] != Check.OK:
			failed.append(CHECK_NAMES[index])
	print("スペシャルモードの始め方の確認: " + " / ".join(parts))
	_label.text = ("スペシャルモードの始め方の確認: %d 項目すべて OK" % CHECK_NAMES.size() if failed.is_empty()
			else "スペシャルモードの始め方の確認: NG（%s）" % "・".join(failed))


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	_reset_game_start()


## mode で 1面から始め、stages 面ぶん、敵を倒して進む。各面で 1P が何に乗っていたかを覚える。
func _play(mode: GameStart.Mode, stages: int) -> bool:
	Engine.time_scale = AUTO_TIME_SCALE
	GameStart.course = RunRecord.Course.MAIN
	GameStart.mode = mode
	GameStart.stage_number = GameStart.FIRST_STAGE
	GameStart.player_count = GameStart.MIN_PLAYERS
	GameStart.difficulty = Difficulty.Level.NORMAL
	_main = MAIN_SCENE.instantiate() as Node2D
	_main.set("save_path", TEST_SAVE_PATH)
	_main.set("record_path", TEST_RECORD_PATH)
	add_child(_main)
	move_child(_main, 0)
	var ok: bool = true
	for stage: int in range(1, stages + 1):
		if not await _wait_for(_is_playing):
			ok = false
			break
		var world: World = _main.get_node("World") as World
		var ride: RidePlayer = world.player as RidePlayer
		_seen_types.append(ride.ride_type if ride != null else "ふつう")
		_seen_mines.append(world.player.stats.max_mines)
		for enemy: Enemy in world.get_enemies():
			enemy.take_hit()
		if not await _wait_for(_shows_clear):
			ok = false
			break
		# 次の面の開始表示に変わるまで待つ（同じ「CLEAR」を 2 回数えないように）。
		if stage < stages and not await _wait_for(_shows_stage_name):
			ok = false
			break
	Engine.time_scale = 1.0
	remove_child(_main)
	_main.queue_free()
	_main = null
	return ok


func _check_save_kept() -> bool:
	var save: SaveData = SaveData.new(TEST_SAVE_PATH)
	save.read()
	_notes[2] = "遊んだあとの本編のセーブ %d 面（はじめ %d 面）" % [save.reached_stage, MAIN_REACHED_STAGE]
	return save.reached_stage == MAIN_REACHED_STAGE


func _check_no_record() -> bool:
	var record: RunRecord = RunRecord.new(RunRecord.Course.MAIN, TEST_RECORD_PATH)
	record.read()
	_notes[3] = "通しの記録 %s" % ("あり" if record.has_any_record() else "なし")
	return not record.has_any_record()


func _seen_at(index: int) -> String:
	return _seen_types[index] if index < _seen_types.size() else "（進めなかった）"


func _mines_at(index: int) -> int:
	return _seen_mines[index] if index < _seen_mines.size() else -1


func _write_save(stage: int) -> void:
	var save: SaveData = SaveData.new(TEST_SAVE_PATH)
	save.read()
	save.reached_stage = stage
	save.write()


func _is_playing() -> bool:
	var world: World = _main.get_node_or_null("World") as World
	return (world != null and world.process_mode != Node.PROCESS_MODE_DISABLED
			and (_main.get_node("Hud/MessageLabel") as Label).text.is_empty())


func _shows_stage_name() -> bool:
	return (_main.get_node("Hud/MessageLabel") as Label).text.begins_with("STAGE")


func _shows_clear() -> bool:
	return (_main.get_node("Hud/MessageLabel") as Label).text == "CLEAR"


func _wait_for(condition: Callable) -> bool:
	var waited: float = 0.0
	while not (condition.call() as bool):
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
		if waited > WAIT_TIMEOUT:
			return false
	return true


func _reset_game_start() -> void:
	GameStart.mode = GameStart.Mode.TRIAL
	GameStart.ride_type = ""
	GameStart.random_enemies = false


func _set_check(index: int, ok: bool) -> void:
	_checks[index] = Check.OK if ok else Check.NG
	_label.text = "\n".join(PackedStringArray(CHECK_NAMES.map(func(check_name: String) -> String:
		var at: int = CHECK_NAMES.find(check_name)
		return "%s: %s（%s）" % [check_name, CHECK_TEXT[_checks[at]], _notes[at]])))


func _make_panel() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = PANEL_LAYER
	add_child(layer)
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	panel.custom_minimum_size.y = PANEL_HEIGHT
	layer.add_child(panel)
	_label = Label.new()
	_label.position = Vector2(TEXT_MARGIN, TEXT_MARGIN)
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size.x = SCREEN_WIDTH - TEXT_MARGIN * 2.0
	panel.add_child(_label)


func _clean_up() -> void:
	for path: String in [TEST_SAVE_PATH, TEST_RECORD_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
