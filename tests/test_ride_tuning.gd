extends Node
## スペシャルの「性能を決める」「敵の強さを決める」の確認用（RideTuning・FoeTuning・RideTuneScreen。仕様書 4-7）。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す。そのあと画面が残るので、手でも試せる:
## ・もとの値: 15色とも、変えなければ性能が色のデータとまったく同じ
## ・上限: はじめから使える色だけのときは跳ね返り1回まで。全部使えると、どの性能もいちばん上の段まで開く
## ・3方向: 3方向にすると弾が3発になり、弾を3発より減らすと1方向にもどる
## ・残す: 決めた性能が色ごとにファイルに残り、上限が下がったら上限までで読む。こわれた値は、もとの値になる
## ・敵: 強くしても上限をこえない。もとが 0 の性能は 0 のまま。赤の撃つ間隔は変わらない。弱くもできる
## ・画面: 矢印・四角のクリック・左右のキーで変わり、上限で止まる。「もとの値にもどす」でもどる
## ・進む: 「つぎへ」「決定」で2段を通り、決めた中身が残る
## ・面: 決めた性能の自機と敵が、本物の面に出る（自動で強くするは、6面から上がる）

const CHECK_NAMES: Array[String] = ["もとの値", "上限", "3方向", "残す", "敵", "画面", "進む", "面"]
const TUNING_PATH: String = "user://test_ride_tuning.cfg"
const SAVE_PATH: String = "user://test_ride_tuning_save.cfg"
const RECORD_PATH: String = "user://test_ride_tuning_records.cfg"
const DIFFICULTY_DATA: Difficulty = preload("res://data/difficulty.tres")
const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const PICK_TYPE: String = "red"
## はじめから使える色。
const FIRST_TYPE: String = "gray"
const AUTO_STAGE: int = 6

var _screen: RideTuneScreen = RideTuneScreen.new()
var _all: StageMakerUnlocks = null
var _first: StageMakerUnlocks = null


func _ready() -> void:
	_clean_up()
	_first = _make_unlocks(1, false)
	_all = _make_unlocks(StageLoader.count_stages(), true)
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	_screen.tuning_path = TUNING_PATH
	layer.add_child(_screen)
	var results: Array[bool] = [_check_base(), _check_caps(), _check_fan(), _check_file(), _check_foes()]
	results.append(await _check_screen())
	results.append(await _check_flow())
	results.append(await _check_stage())
	var parts: PackedStringArray = PackedStringArray()
	for index: int in results.size():
		parts.append("%s %s" % [CHECK_NAMES[index], "OK" if results[index] else "NG"])
	print("性能を決める画面の確認: " + " / ".join(parts))
	_clean_up()
	GameStart.mode = GameStart.Mode.TRIAL
	GameStart.ride_type = ""
	GameStart.ride_levels = []
	GameStart.foe_mode = FoeTuning.Mode.SAME
	_screen.open(PICK_TYPE, _all)


func _exit_tree() -> void:
	_clean_up()


func _check_base() -> bool:
	var ok: bool = true
	for type: String in RideTank.ridable_types(_all):
		var levels: Array[int] = RideTuning.base_levels(type)
		var from: TankStats = RideTank.make_stats(type)
		# 1つだけ変えても、ほかの性能は色のデータのまま。
		var changed: Array[int] = levels.duplicate()
		changed[RideTuning.Stat.MINES] = 0
		for stats: TankStats in [RideTuning.make_stats(type, levels), RideTuning.make_stats(type, changed)] as Array[TankStats]:
			for stat: RideTuning.Stat in RideTuning.PROPERTIES:
				if stat != RideTuning.Stat.MINES:
					ok = ok and stats.get(RideTuning.PROPERTIES[stat]) == from.get(RideTuning.PROPERTIES[stat])
		# 段の値と、色のデータの値がずれていないこと（選べる値に、どの色の値も入っている）。
		for stat: RideTuning.Stat in RideTuning.PROPERTIES:
			var scale: float = float(Constants.TILE_SIZE) if stat <= RideTuning.Stat.BULLET_SPEED else 1.0
			var gap: float = absf(float(RideTuning.VALUES[stat][levels[stat]]) * scale - float(from.get(RideTuning.PROPERTIES[stat])))
			if gap > 0.05 * scale:
				print("  もとの値: %s の %s が、段の値とずれている" % [type, RideTuning.LABELS[stat]])
				ok = false
	return ok


func _check_caps() -> bool:
	var first: Array[int] = RideTuning.caps(_first)
	var all: Array[int] = RideTuning.caps(_all)
	var ok: bool = first[RideTuning.Stat.BOUNCES] == 1 and first[RideTuning.Stat.FAN] == 0 and first[RideTuning.Stat.AIM_LINE] == 0
	for stat: RideTuning.Stat in RideTuning.VALUES:
		ok = ok and all[stat] == RideTuning.VALUES[stat].size() - 1 and RideTuning.locked_text(stat, _all, all[stat]).is_empty()
	var text: String = RideTuning.locked_text(RideTuning.Stat.BOUNCES, _first, 1)
	if not (ok and text.contains("黄緑")):
		print("  上限: はじめ %s・全部 %s・「%s」" % [first, all, text])
	return ok and text.contains("黄緑")


func _check_fan() -> bool:
	var levels: Array[int] = RideTuning.base_levels("gray")
	var raised: String = RideTuning.change(levels, RideTuning.Stat.FAN, 1, 1)
	var three: bool = levels[RideTuning.Stat.BULLETS] == 2 and not raised.is_empty()
	var dropped: String = RideTuning.change(levels, RideTuning.Stat.BULLETS, 1, 5)
	return three and levels[RideTuning.Stat.FAN] == 0 and not dropped.is_empty()


func _check_file() -> bool:
	var levels: Array[int] = RideTuning.base_levels(PICK_TYPE)
	levels[RideTuning.Stat.BOUNCES] = 2
	RideTuning.write(TUNING_PATH, PICK_TYPE, levels)
	FoeTuning.write(TUNING_PATH, FoeTuning.Mode.CUSTOM, [0, 1, 2, 3, 4])
	var all: Array[int] = RideTuning.caps(_all)
	var kept: bool = RideTuning.read(TUNING_PATH, PICK_TYPE, all) == levels \
			and RideTuning.read(TUNING_PATH, "gray", all) == RideTuning.base_levels("gray") \
			and FoeTuning.read_mode(TUNING_PATH) == FoeTuning.Mode.CUSTOM \
			and FoeTuning.read_levels(TUNING_PATH) == ([0, 1, 2, 3, 4] as Array[int])
	var low: bool = RideTuning.read(TUNING_PATH, PICK_TYPE, RideTuning.caps(_first))[RideTuning.Stat.BOUNCES] == 1
	var config: ConfigFile = ConfigFile.new()
	config.set_value(RideTuning.SAVE_SECTION, PICK_TYPE, "こわれた値")
	config.set_value(FoeTuning.SAVE_SECTION, "mode", "こわれた値")
	config.save(TUNING_PATH)
	var broken: bool = RideTuning.read(TUNING_PATH, PICK_TYPE, all) == RideTuning.base_levels(PICK_TYPE) \
			and FoeTuning.read_mode(TUNING_PATH) == FoeTuning.Mode.SAME
	DirAccess.remove_absolute(TUNING_PATH)
	if not (kept and low and broken):
		print("  残す: 読み直し %s・上限まで %s・こわれた値 %s" % [kept, low, broken])
	return kept and low and broken


func _check_foes() -> bool:
	var types: Array[String] = RideTank.ridable_types(_all)
	var ok: bool = true
	for level: Difficulty.Level in Difficulty.Level.values():
		for raise: int in [0, 4]:
			var levels: Array[int] = [raise, raise, raise, raise, raise]
			var overrides: Dictionary[String, Dictionary] = FoeTuning.make_overrides(types, levels, DIFFICULTY_DATA, level)
			for type: String in types:
				var base: Dictionary = DIFFICULTY_DATA.get_stat_overrides(level).get(type, {})
				var before: TankStats = Difficulty.make_overridden_stats(RideTank.enemy_stats(type), base)
				var after: TankStats = Difficulty.make_overridden_stats(RideTank.enemy_stats(type), overrides[type])
				var aim: float = before.aim_fire_rate
				if not Difficulty.fixes_aim_fire_rate(base):
					aim = minf(aim * DIFFICULTY_DATA.get_aim_fire_rate_scale(level), 1.0)
				var good: bool = (is_zero_approx(before.move_speed) == is_zero_approx(after.move_speed)
						and is_zero_approx(before.dodge_rate) == is_zero_approx(after.dodge_rate)
						and after.aim_fire_rate <= maxf(aim, FoeTuning.MAX_AIM) and after.dodge_rate <= maxf(before.dodge_rate, FoeTuning.MAX_DODGE)
						and (type != FoeTuning.RHYTHM_TYPE or after.fire_interval == before.fire_interval))
				if raise == 4:
					good = good and after.bullet_speed >= before.bullet_speed and after.fire_interval <= before.fire_interval \
							and after.aim_fire_rate >= aim
				else:
					good = good and after.bullet_speed < before.bullet_speed and after.aim_fire_rate <= aim
				if not good:
					print("  敵: %s（%s・段 %d）がおかしい" % [type, Difficulty.LABELS[level], raise])
				ok = ok and good
	return ok


func _check_screen() -> bool:
	_screen.open(FIRST_TYPE, _first)
	await _wait(TouchMenuKit.LOCK_SECONDS + 0.1)
	var row: TuneRow = _screen.ride_row(RideTuning.Stat.MOVE)
	var start: int = row.level
	await _click(row, row.right_arrow().get_center())
	var arrow: bool = row.level == start + 1
	await _click(row, row.pill_rect(2).get_center())
	var pill: bool = row.level == 2
	await _key(KEY_LEFT)
	var key: bool = row.level == 1 and _screen.ride_levels[RideTuning.Stat.MOVE] == 1
	var bounces: TuneRow = _screen.ride_row(RideTuning.Stat.BOUNCES)
	await _click(bounces, bounces.pill_rect(2).get_center())
	var capped: bool = bounces.level == 1 and _note().contains("黄緑")
	await _key(KEY_DOWN)
	var down: bool = _screen.ride_row(RideTuning.Stat.MINES).has_focus()
	(_screen.get_node("Content/ResetButton") as Button).pressed.emit()
	var reset: bool = _screen.ride_levels == RideTuning.base_levels(FIRST_TYPE)
	if not (arrow and pill and key and capped and down and reset):
		print("  画面: 矢印 %s・四角 %s・キー %s・上限 %s（%s）・下 %s・もどす %s" % [arrow, pill, key, capped, _note(), down, reset])
	return arrow and pill and key and capped and down and reset


func _check_flow() -> bool:
	var finished: Array[bool] = [false]
	_screen.finished.connect(func() -> void: finished[0] = true, CONNECT_ONE_SHOT)
	_screen.open(PICK_TYPE, _all)
	_screen.ride_row(RideTuning.Stat.BOUNCES).level_requested.emit(2)
	await _wait(TouchMenuKit.LOCK_SECONDS + 0.1)
	await _key(KEY_ENTER)
	var foes: bool = _screen.page == RideTuneScreen.Page.FOES and not finished[0]
	await _wait(TouchMenuKit.LOCK_SECONDS + 0.1)
	await _key(KEY_RIGHT)
	await _key(KEY_RIGHT)
	var custom: bool = _screen.foe_mode == FoeTuning.Mode.CUSTOM and _screen.foe_row(FoeTuning.Stat.AIM).visible
	await _key(KEY_DOWN)
	await _key(KEY_RIGHT)
	await _key(KEY_ENTER)
	var done: bool = finished[0] and not _screen.visible
	_screen.open(PICK_TYPE, _all)
	var kept: bool = _screen.ride_levels[RideTuning.Stat.BOUNCES] == 2 and _screen.foe_mode == FoeTuning.Mode.CUSTOM \
			and _screen.foe_levels[FoeTuning.Stat.AIM] == 3
	_screen.hide()
	if not (foes and custom and done and kept):
		print("  進む: 敵の段 %s・自分で決める %s・決定 %s・残る %s" % [foes, custom, done, kept])
	return foes and custom and done and kept


func _check_stage() -> bool:
	GameStart.mode = GameStart.Mode.SPECIAL
	GameStart.ride_type = PICK_TYPE
	GameStart.ride_levels = RideTuning.base_levels(PICK_TYPE)
	GameStart.ride_levels[RideTuning.Stat.BOUNCES] = 2
	GameStart.difficulty = Difficulty.Level.NORMAL
	GameStart.foe_mode = FoeTuning.Mode.CUSTOM
	GameStart.foe_levels = [2, 2, 4, 2, 2]
	var main: Node2D = await _start_game(1)
	var world: World = main.get_node("World") as World
	var player: RidePlayer = world.player as RidePlayer
	var mine: bool = player != null and player.stats.max_bounces == 2
	var enemy: Enemy = world.get_enemies()[0]
	var faster: bool = enemy.stats.bullet_speed > RideTank.enemy_stats("gray").bullet_speed * 1.15
	var no_table: bool = main.call("_enemy_boosts") == null
	await _stop_game(main)
	GameStart.foe_mode = FoeTuning.Mode.AUTO
	main = await _start_game(AUTO_STAGE)
	var boosts: EnemyBoosts = main.call("_enemy_boosts") as EnemyBoosts
	var raised: bool = boosts != null and not boosts.kinds.is_empty()
	await _stop_game(main)
	GameStart.foe_mode = FoeTuning.Mode.SAME
	main = await _start_game(AUTO_STAGE)
	var same: bool = main.call("_enemy_boosts") == null
	await _stop_game(main)
	if not (mine and faster and no_table and raised and same):
		print("  面: 自機 %s・敵の弾 %s・表なし %s・自動 %s・そのまま %s" % [mine, faster, no_table, raised, same])
	return mine and faster and no_table and raised and same


## スペシャルのゲームを始めて、stage_number の面にする。
func _start_game(stage_number: int) -> Node2D:
	GameStart.course = RunRecord.Course.MAIN
	GameStart.player_count = GameStart.MIN_PLAYERS
	var main: Node2D = MAIN_SCENE.instantiate() as Node2D
	main.set("save_path", SAVE_PATH)
	main.set("record_path", RECORD_PATH)
	add_child(main)
	await _frames(3)
	if stage_number > 1:
		main.call("_start_stage", stage_number)
		await _frames(3)
	return main


func _stop_game(main: Node2D) -> void:
	main.queue_free()
	get_tree().paused = false
	await _frames(2)


func _note() -> String:
	return (_screen.get_node("Content/Backdrop") as TuneBackdrop).sub_note


func _make_unlocks(stage: int, cleared: bool) -> StageMakerUnlocks:
	var save: SaveData = SaveData.new(SAVE_PATH)
	save.reached_stage = stage
	save.cleared_all = cleared
	save.write()
	if cleared:
		return StageMakerUnlocks.new(stage, true, true)
	return StageMakerUnlocks.from_save(SAVE_PATH, RECORD_PATH)


func _click(row: Control, at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = get_tree().root.get_final_transform() * (row.get_global_transform_with_canvas() * at)
		Input.parse_input_event(event)
		await _frames(2)


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		Input.parse_input_event(event)
		await _frames(2)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _clean_up() -> void:
	for path: String in [TUNING_PATH, SAVE_PATH, RECORD_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
