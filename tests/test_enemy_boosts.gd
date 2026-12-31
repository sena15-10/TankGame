extends Node
## 「強化あり」の敵の強化の確認用（仕様書 4-8）。次のことを自動で調べて OK / NG を出したあと、41面の開始表示を出したままにする:
## ・はじめの面: 5面までは、何も上がらない
## ・1つだけ: くじの色は、上がる性能がいつも1つ。くじに入る性能は、どれも出る
## ・同じくじ: 同じゲームの同じ面なら、何度やっても同じ
## ・決まった色: 黒・灰＋茶・白は決まった数、ピンクと金は変わらない
## ・上限: ねらい撃ち率 95%・回避率 90% などをこえず、もとの数より下がることもない（全部の難易度・面・色）
## ・赤の反射: くじに当たった1周は、まっすぐ撃てる所でも跳ね返りでねらい、跳ね返る線がなければまっすぐ撃つ

const DIFFICULTY_DATA: Difficulty = preload("res://data/difficulty.tres")
const TYPES: Array[String] = ["gray", "brown", "blue", "yellow", "lime", "purple", "red", "orange", "cyan",
		"graybrown", "white", "black", "pink", "gold"]
const NORMAL: Difficulty.Level = Difficulty.Level.NORMAL
const SEEDS: int = 60
const RED_SCENE: PackedScene = preload("res://scenes/enemy_red.tscn")

var _results: PackedStringArray = PackedStringArray()
var _failed: bool = false


func _ready() -> void:
	_check("はじめの面", _make(5, 1).kinds.is_empty() and _make(6, 1).kinds.size() == 11)
	_check("1つだけ", _check_single())
	_check("同じくじ", _make(13, 7).overrides == _make(13, 7).overrides)
	_check("決まった色", _check_fixed())
	_check("上限", _check_limits())
	_check("赤の反射", await _check_bounce())
	print("敵の強化の確認: " + " / ".join(_results))
	print("結果: " + ("NG" if _failed else "全部 OK"))
	_show_intro()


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


func _show_intro() -> void:
	var intro: StageIntro = StageIntro.new()
	add_child(intro)
	intro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(41), NORMAL)
	intro.show_enemies(data, "", [], true, EnemyBoosts.new(data.enemy_types, 41, 5, DIFFICULTY_DATA, NORMAL))


func _check(check_name: String, ok: bool) -> void:
	_results.append("%s %s" % [check_name, "OK" if ok else "NG"])
	_failed = _failed or not ok
