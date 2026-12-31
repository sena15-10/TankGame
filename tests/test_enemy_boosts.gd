extends Node
## 「強化あり」の敵の強化の確認用（仕様書 4-8）。次のことを自動で調べて OK / NG を出したあと、41面の一時停止の画面を
## 出したままにする（右に「この面の敵の強化」の表が出る）:
## ・はじめの面: 5面までは、何も上がらない
## ・1つだけ: くじの色は、上がる性能がいつも1つ。くじに入る性能は、どれも出る
## ・同じくじ: 同じゲームの同じ面なら、何度やっても同じ
## ・決まった色: 黒・灰＋茶・白は決まった数、ピンクと金は変わらない
## ・上限: ねらい撃ち率 95%・回避率 90% などをこえず、もとの数より下がることもない（全部の難易度・面・色）
## ・赤の反射: くじに当たった1周は、まっすぐ撃てる所でも跳ね返りでねらい、跳ね返る線がなければまっすぐ撃つ
## ・上げ幅: 上げる前とあとの数が、性能の上書きと合っている。字は「20% → 25%」「4回に1回」のように出る
## ・一時停止: 一時停止の画面に、強くなった色ごとの行と、上がった性能の数だけ札が出る。強くならない面と、
## 　「強化あり」でない遊び方では出ない。開始表示には、札を出さない

const DIFFICULTY_DATA: Difficulty = preload("res://data/difficulty.tres")
const TYPES: Array[String] = ["gray", "brown", "blue", "yellow", "lime", "purple", "red", "orange", "cyan",
		"graybrown", "white", "black", "pink", "gold"]
const NORMAL: Difficulty.Level = Difficulty.Level.NORMAL
const SEEDS: int = 60
const RED_SCENE: PackedScene = preload("res://scenes/enemy_red.tscn")
const PAUSE_SCENE: PackedScene = preload("res://scenes/ui/pause_menu.tscn")
const SHOWN_STAGE: int = 41
const SETTINGS_PATH: String = "user://test_enemy_boosts_settings.cfg"

var _results: PackedStringArray = PackedStringArray()
var _failed: bool = false


func _ready() -> void:
	_check("はじめの面", _make(5, 1).kinds.is_empty() and _make(6, 1).kinds.size() == 11)
	_check("1つだけ", _check_single())
	_check("同じくじ", _make(13, 7).overrides == _make(13, 7).overrides)
	_check("決まった色", _check_fixed())
	_check("上限", _check_limits())
	_check("赤の反射", await _check_bounce())
	_check("上げ幅", _check_changes())
	_check("一時停止", await _check_pause())
	print("敵の強化の確認: " + " / ".join(_results))
	print("結果: " + ("NG" if _failed else "全部 OK"))


func _make(stage: int, run_seed: int, level: Difficulty.Level = NORMAL) -> EnemyBoosts:
	return EnemyBoosts.new(TYPES, stage, run_seed, DIFFICULTY_DATA, level)


func _check_single() -> bool:
	var seen: Dictionary[String, Dictionary] = {}
	for run_seed: int in SEEDS:
		var boosts: EnemyBoosts = _make(13, run_seed)
		for type: String in EnemyBoosts.LOTTERY:
			if boosts.kinds[type].size() != 1 or boosts.overrides[type].size() != 1:
				return false
			var found: Dictionary = seen.get_or_add(type, {})
			found[boosts.kinds[type][0]] = true
	return EnemyBoosts.LOTTERY.keys().all(func(type: String) -> bool:
		return seen[type].size() == EnemyBoosts.LOTTERY[type].size())


func _check_fixed() -> bool:
	var ok: bool = true
	for row: Array in [[6, 0.615, 0.18], [21, 0.63, 0.16], [50, 0.645, 0.14]]:
		var boosts: EnemyBoosts = _make(row[0], 3)
		ok = ok and is_equal_approx(boosts.overrides["black"]["dodge_rate"], row[1]) and boosts.overrides["black"].size() == 1
		ok = ok and is_equal_approx(boosts.overrides["white"]["fire_interval"], row[2])
		ok = ok and boosts.overrides["white"]["max_bullets"] == 3 and boosts.overrides["white"].size() == 2
		ok = ok and not boosts.overrides.has("pink") and not boosts.overrides.has("gold")
	var late: Dictionary = _make(36, 3).overrides["graybrown"]
	return (ok and not _make(20, 3).overrides.has("graybrown") and late.size() == 2
			and is_equal_approx(late["aim_lead_ratio"], 0.4) and is_equal_approx(late["dodge_rate"], 0.84))


func _check_limits() -> bool:
	for level: Difficulty.Level in Difficulty.KEYS:
		var scale: float = DIFFICULTY_DATA.get_aim_fire_rate_scale(level)
		var plain: Dictionary[String, Dictionary] = DIFFICULTY_DATA.get_stat_overrides(level)
		for stage: int in [6, 21, 36]:
			for run_seed: int in SEEDS:
				var boosts: EnemyBoosts = _make(stage, run_seed, level)
				for type: String in TYPES:
					var before: TankStats = Difficulty.make_overridden_stats(EnemyBoosts._stats_of(type), plain.get(type, {}))
					var after: TankStats = Difficulty.make_overridden_stats(EnemyBoosts._stats_of(type), boosts.overrides.get(type, {}))
					var aim_before: float = _aim(before, plain.get(type, {}), scale)
					var aim_after: float = _aim(after, boosts.overrides.get(type, {}), scale)
					if aim_after < aim_before - 0.0001 or (aim_after > aim_before + 0.0001 and aim_after > 0.9501):
						return false
					if after.dodge_rate < before.dodge_rate or (after.dodge_rate > before.dodge_rate and after.dodge_rate > 0.9001):
						return false
					if after.bullet_speed < before.bullet_speed or after.bullet_speed > 384.01:
						return false
					if type == "orange" and after.bullet_speed > Bullet.FAST_MIN_SPEED:
						return false
	return true


func _aim(stats: TankStats, overrides: Dictionary, scale: float) -> float:
	return minf(stats.aim_fire_rate * (1.0 if Difficulty.fixes_aim_fire_rate(overrides) else scale), 1.0)


## 1面の自機のそばに赤を置く。まっすぐ撃てる所で、くじ 100% なら跳ね返り、0% ならまっすぐねらう。
func _check_bounce() -> bool:
	var bounced: Array[bool] = []
	for chance: float in [1.0, 0.0]:
		var world: World = World.new()
		add_child(world)
		var data: StageData = StageLoader.load_stage(StageLoader.stage_path(1), NORMAL)
		data.enemy_types.assign(["red"])
		data.enemy_cells.assign([data.player_cell + Vector2i(5, 0)])
		world.build(data, 1.0, 1, {"red": {"aim_fire_rate": 1.0, "rhythm_bounce_chance": chance, "move_speed": 0.0}})
		world.player.set_physics_process(false)
		var red: EnemyBerserker = world.get_enemies()[0] as EnemyBerserker
		for frame: int in 60:
			await get_tree().physics_frame
			if red.get_shots_left() > 0:
				break
		bounced.append(red.prefers_bounce() and red._has_ricochet_aim and not red._has_direct_aim)
		if chance == 0.0:
			bounced.append(red._has_direct_aim)
		else:
			# 跳ね返る線がない（弾が跳ね返らない）ときは、まっすぐ撃つ。
			red.stats.max_bounces = 0
			red._recalculate_ricochet_aim()
			red._recalculate_direct_aim()
			bounced.append(red._has_direct_aim)
		world.queue_free()
	return bounced == [true, true, false, true]


func _check_changes() -> bool:
	var ok: bool = true
	for run_seed: int in SEEDS:
		var boosts: EnemyBoosts = _make(13, run_seed)
		for type: String in boosts.kinds:
			var rows: Array = boosts.changes[type]
			ok = ok and rows.size() == boosts.kinds[type].size()
			for row: Array in rows:
				# 上げたあとの数は、性能の上書きに入っている数と同じ。上げる前より下がらない（連射だけは、間隔がちぢむ）。
				var after: float = row[2]
				ok = ok and boosts.overrides[type].values().any(func(value: Variant) -> bool: return is_equal_approx(float(value), after))
				ok = ok and (after < row[1] if row[0] == EnemyBoosts.Kind.RAPID else after > row[1])
	var texts: Array[String] = [EnemyBoosts.describe(EnemyBoosts.Kind.DODGE, 0.2, 0.25),
			EnemyBoosts.describe(EnemyBoosts.Kind.DODGE, 0.3, 0.315),
			EnemyBoosts.describe(EnemyBoosts.Kind.SPEED, 4.8 * Constants.TILE_SIZE, 5.04 * Constants.TILE_SIZE),
			EnemyBoosts.describe(EnemyBoosts.Kind.BOUNCE, 0.0, 0.25), EnemyBoosts.describe(EnemyBoosts.Kind.BULLETS, 1.0, 2.0),
			EnemyBoosts.describe(EnemyBoosts.Kind.MINES, 2.0, 3.0), EnemyBoosts.describe(EnemyBoosts.Kind.RAPID, 0.2, 0.18)]
	var expected: Array[String] = ["20% → 25%", "30% → 31.5%", "4.8 → 5.0", "4回に1回", "1発 → 2発", "2個 → 3個", "0.20秒 → 0.18秒"]
	if not ok or texts != expected:
		print("  上げ幅: 数 %s・字 %s" % [ok, texts])
	return ok and texts == expected


## 一時停止の画面に表が出るか。終わったら、41面の表を出したままにする。
func _check_pause() -> bool:
	var pause: PauseMenu = PAUSE_SCENE.instantiate() as PauseMenu
	pause.settings_path = SETTINGS_PATH
	add_child(pause)
	# 「強化あり」でない遊び方（null）と、まだ強くならない面では、出ない。
	pause.show_enemy_boosts(null)
	pause.open()
	var none: bool = pause.find_child("BoostsPanel", true, false) == null
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(SHOWN_STAGE), NORMAL)
	pause.show_enemy_boosts(EnemyBoosts.new(data.enemy_types, 3, 5, DIFFICULTY_DATA, NORMAL))
	var early: bool = not (pause.find_child("BoostsPanel", true, false) as Control).visible
	var boosts: EnemyBoosts = EnemyBoosts.new(data.enemy_types, SHOWN_STAGE, 5, DIFFICULTY_DATA, NORMAL)
	pause.show_enemy_boosts(boosts)
	await get_tree().process_frame
	await get_tree().process_frame
	var panel: Control = pause.find_child("BoostsPanel", true, false) as Control
	var badges: int = 0
	for rows: Array in boosts.changes.values():
		badges += rows.size()
	var shown: bool = panel.is_visible_in_tree() and panel.find_children("Row_*", "HBoxContainer", true, false).size() == boosts.changes.size() \
			and _count_badges(panel) == badges and badges > 0
	# 表は画面の中に入り、まん中のボタンに重ならない。設定画面より後ろにある。
	var buttons: Control = pause.get_node("Content") as Control
	var placed: bool = get_viewport().get_visible_rect().encloses(panel.get_global_rect()) \
			and not panel.get_global_rect().intersects(buttons.get_global_rect()) \
			and panel.get_index() < pause.get_node("SettingsScreen").get_index()
	# 開始表示には、札を出さない。
	var intro: StageIntro = StageIntro.new()
	add_child(intro)
	intro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	intro.show_enemies(data)
	var plain: bool = _count_badges(intro) == 0
	intro.queue_free()
	if not (none and early and shown and placed and plain):
		print("  一時停止: なし %s・はじめの面 %s・出る %s（札 %d/%d）・場所 %s %s・開始表示 %s" % [none, early, shown,
				_count_badges(panel), badges, placed, panel.get_global_rect(), plain])
	return none and early and shown and placed and plain


func _count_badges(parent: Node) -> int:
	var count: int = 0
	for node: Node in parent.find_children("*", "Control", true, false):
		if node is BoostBadge:
			count += 1
	return count


func _check(check_name: String, ok: bool) -> void:
	_results.append("%s %s" % [check_name, "OK" if ok else "NG"])
	_failed = _failed or not ok
