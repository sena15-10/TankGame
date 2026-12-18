extends Control
## スペシャルモードの「ランダムな敵」の確認用。次のことを自動で調べて OK / NG を出す:
## ・色だけ: 敵の位置と台数は面のデータのままで、色だけが、くじに入る色（pool）の中から決まる
## ・同じくじ: 同じゲーム・同じ面なら、何回引いても同じ色。ゲームが変わると、色の並びが変わる
## ・かたより: たくさん引くと、くじに入る色がどれも出る
## ・乗れる色だけ: 12面に着いたセーブでは、まだ出会っていない色（白や黒など）が出ない
## ・やり直し: ゲームの中でミスしても、やり直した面の敵の色は同じ
## ・ふつうの相手: 「50面にいどむ」（ランダムでない）では、面のデータどおりの敵が出る
## 本物のセーブと記録はよごさないよう、確認用のファイルを使い、終わったら消す。

enum Check { WAITING, OK, NG }

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const TEST_SAVE_PATH: String = "user://test_random_enemies_save.cfg"
const TEST_RECORD_PATH: String = "user://test_random_enemies_records.cfg"
const RIDE_TYPE: String = "brown"
## 色だけが変わることを見る面（敵が 5 台いる 4面）と、ためしのくじのもと。
const SAMPLE_STAGE: int = 4
const SEED_A: int = 12345
const SEED_B: int = 67890
## 途中まで進んだセーブの、着いた面。
const REACHED_STAGE: int = 12
const AUTO_TIME_SCALE: float = 4.0
const WAIT_TIMEOUT: float = 12.0
const PANEL_LAYER: int = 2
const PANEL_HEIGHT: float = 132.0
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const SCREEN_WIDTH: float = 832.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = ["色だけ", "同じくじ", "かたより", "乗れる色だけ", "やり直し", "ふつうの相手"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _main: Node2D = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []


func _ready() -> void:
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_clean_up()
	_set_check(0, _check_colors_only())
	_set_check(1, _check_same_draw_types())
	_set_check(2, _check_spread())
	_set_check(3, _check_pool())
	_set_check(4, await _check_retry())
	_set_check(5, await _check_plain())
	_clean_up()
	_reset_game_start()
	var parts: PackedStringArray = PackedStringArray()
	var failed: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
		if _checks[index] != Check.OK:
			failed.append(CHECK_NAMES[index])
	print("ランダムな敵の確認: " + " / ".join(parts))
	_label.text = ("ランダムな敵の確認: %d 項目すべて OK" % CHECK_NAMES.size() if failed.is_empty()
			else "ランダムな敵の確認: NG（%s）" % "・".join(failed))


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	_reset_game_start()


func _check_colors_only() -> bool:
	var before: StageData = _load(SAMPLE_STAGE)
	var after: StageData = _load(SAMPLE_STAGE)
	var pool: Array[String] = RideTank.ridable_types(StageMakerUnlocks.everything())
	var changed: int = RandomEnemies.apply(after, pool, SEED_A)
	var in_pool: bool = true
	for type: String in after.enemy_types:
		in_pool = in_pool and pool.has(type)
	_notes[0] = "%d面 %s → %s（位置は%s）" % [SAMPLE_STAGE, ",".join(before.enemy_types),
			",".join(after.enemy_types), "同じ" if before.enemy_cells == after.enemy_cells else "ちがう"]
	return (changed == before.enemy_types.size() and after.enemy_types.size() == before.enemy_types.size()
			and before.enemy_cells == after.enemy_cells and in_pool)


func _check_same_draw_types() -> bool:
	var pool: Array[String] = RideTank.ridable_types(StageMakerUnlocks.everything())
	var same: bool = true
	var differs: int = 0
	var stages: int = StageLoader.count_stages()
	for stage: int in range(1, stages + 1):
		same = same and _draw_types(stage, pool, SEED_A) == _draw_types(stage, pool, SEED_A)
		differs += 1 if _draw_types(stage, pool, SEED_A) != _draw_types(stage, pool, SEED_B) else 0
	_notes[1] = "同じゲームでは %s・別のゲームでは %d 面中 %d 面で色がちがう" % ["同じ" if same else "ちがう", stages, differs]
	# 敵が 1 台の面は、たまたま同じ色になることがあるので、半分より多くの面でちがえばよい。
	return same and differs * 2 > stages


func _check_spread() -> bool:
	var pool: Array[String] = RideTank.ridable_types(StageMakerUnlocks.everything())
	var seen: Dictionary[String, int] = {}
	for stage: int in range(1, StageLoader.count_stages() + 1):
		for type: String in _draw_types(stage, pool, SEED_A):
			seen[type] = seen.get(type, 0) + 1
	var counts: PackedStringArray = PackedStringArray()
	for type: String in pool:
		counts.append("%s %d" % [Constants.ENEMY_LABELS[type], seen.get(type, 0)])
	_notes[2] = "50面ぶん引いた数: " + "・".join(counts)
	return seen.size() == pool.size()


func _check_pool() -> bool:
	_write_save(REACHED_STAGE, false)
	var pool: Array[String] = RandomEnemies.make_pool(TEST_SAVE_PATH, TEST_RECORD_PATH)
	var outside: PackedStringArray = PackedStringArray()
	for stage: int in range(1, StageLoader.count_stages() + 1):
		for type: String in _draw_types(stage, pool, SEED_B):
			if not pool.has(type) and not outside.has(type):
				outside.append(type)
	_notes[3] = "%d 面に着いたセーブのくじ %s・それ以外の色 %s" % [REACHED_STAGE, ",".join(pool),
			"なし" if outside.is_empty() else ",".join(outside)]
	return outside.is_empty() and pool.has("gray") and not pool.has("white") and not pool.has("black")


## ランダムな敵で 4面を始め、自機をわざと倒して、やり直した面の敵の色を見る。
func _check_retry() -> bool:
	_write_save(StageLoader.count_stages(), true)
	if not await _start_game(true):
		_notes[4] = "始められなかった"
		return false
	var first: Array[String] = _stage_types()
	(_main.get_node("World") as World).player.take_hit()
	# 「MISS」のあと、同じ面がもう一度始まるまで待つ。
	var retried: bool = await _wait_for(_shows_stage_name) and await _wait_for(_is_playing)
	var second: Array[String] = _stage_types() if retried else []
	var original: Array[String] = _load(SAMPLE_STAGE).enemy_types
	_end_game()
	_notes[4] = "面のデータ %s・1回目 %s・やり直し %s" % [",".join(original), ",".join(first), ",".join(second)]
	return retried and first == second and first.size() == original.size()


func _check_plain() -> bool:
	if not await _start_game(false):
		_notes[5] = "始められなかった"
		return false
	var types: Array[String] = _stage_types()
	var original: Array[String] = _load(SAMPLE_STAGE).enemy_types
	_end_game()
	_notes[5] = "面のデータ %s・出た敵 %s" % [",".join(original), ",".join(types)]
	return types == original


func _start_game(random_enemies: bool) -> bool:
	Engine.time_scale = AUTO_TIME_SCALE
	GameStart.course = RunRecord.Course.MAIN
	GameStart.mode = GameStart.Mode.SPECIAL
	GameStart.ride_type = RIDE_TYPE
	GameStart.random_enemies = random_enemies
	GameStart.stage_number = SAMPLE_STAGE
	GameStart.player_count = GameStart.MIN_PLAYERS
	GameStart.difficulty = Difficulty.Level.NORMAL
	_main = MAIN_SCENE.instantiate() as Node2D
	_main.set("save_path", TEST_SAVE_PATH)
	_main.set("record_path", TEST_RECORD_PATH)
	add_child(_main)
	move_child(_main, 0)
	return await _wait_for(_is_playing)


func _end_game() -> void:
	Engine.time_scale = 1.0
	remove_child(_main)
	_main.queue_free()
	_main = null


## いま遊んでいる面の、敵の色（ゲームが面を作るときに使ったデータ）。
func _stage_types() -> Array[String]:
	return (_main.get("_stage_data") as StageData).enemy_types.duplicate()


func _draw_types(stage: int, pool: Array[String], run_seed: int) -> Array[String]:
	var data: StageData = _load(stage)
	RandomEnemies.apply(data, pool, run_seed)
	return data.enemy_types


func _load(stage: int) -> StageData:
	return StageLoader.load_stage(StageLoader.stage_path(stage), Difficulty.Level.NORMAL)


func _write_save(stage: int, cleared: bool) -> void:
	var save: SaveData = SaveData.new(TEST_SAVE_PATH)
	save.read()
	save.reached_stage = stage
	save.cleared_all = cleared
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
