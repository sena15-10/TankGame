extends Node
## 「強化あり」のパーツの効き目の確認用（仕様書 4-8）。パーツを持った自機を1面に置き、1つずつ調べて OK / NG を出す。

const LONG_COOLDOWN: float = 100.0

var _world: World = null
var _player: PowerUpPlayer = null
var _results: PackedStringArray = PackedStringArray()
var _failed: bool = false


func _ready() -> void:
	await _check_stats()
	await _check_trace_sight()
	await _check_big_blast()
	await _check_snipe_scan()
	print("パーツの効き目の確認: " + " / ".join(_results))
	print("結果: " + ("NG" if _failed else "全部 OK"))


func _check_stats() -> void:
	await _build({PowerUps.BOUNCE_BULLET: 2, PowerUps.FAST_BULLET: 1, PowerUps.MORE_MINES: 2, PowerUps.FAST_TANK: 1})
	var base: TankStats = load("res://data/player_stats.tres") as TankStats
	var stats: TankStats = _player.stats
	_check("性能の数", stats.max_bounces == base.max_bounces + 2 and is_equal_approx(stats.bullet_speed, base.bullet_speed * 1.2)
			and stats.max_mines == base.max_mines + 2 and is_equal_approx(stats.move_speed, base.move_speed * 1.15))


func _check_trace_sight() -> void:
	await _build({})
	var plain: bool = not (_player._aim_line as RideAimLine).shows_guide()
	await _build({PowerUps.TRACE_SIGHT: 1, PowerUps.BOUNCE_BULLET: 1})
	var guide: RideAimLine = _player._aim_line as RideAimLine
	# 砲口・跳ね返る点が2つ・止まる点。
	_check("トレースサイト", plain and guide.shows_guide() and guide.trace_path().size() == 4)


## 中心から 60px の敵は、ふつうの爆風（48px）では倒れず、Lv2（67px）では倒れる。
func _check_big_blast() -> void:
	var alive: Array[bool] = []
	for level: int in [0, 2]:
		await _build({PowerUps.BIG_BLAST: level} if level > 0 else {})
		var enemy: Enemy = _put_enemy(Vector2(60.0 + 13.0, 0.0))
		var mine: Mine = _place_mine()
		_player.position += Vector2(0.0, 200.0)
		await _frames(2)
		mine.explode()
		alive.append(is_instance_valid(enemy) and not enemy.is_queued_for_deletion())
	_check("メガブラスト", alive == [true, false])


## Lv1 は最初の壁まで、Lv2 は1回跳ね返った先まで。見せる時間が終わると消え、消えている白の線は出ない。
func _check_snipe_scan() -> void:
	await _build({})
	var enemy: Enemy = _world.get_enemies()[0]
	enemy.stats = enemy.stats.duplicate() as TankStats
	enemy.stats.max_bounces = 1
	var counts: Array[int] = []
	for level: int in [1, 2]:
		var lines: EnemyAimLines = EnemyAimLines.new(level)
		_world.add_child(lines)
		await _frames(2)
		counts.append(lines._dots_of(enemy).size())
		var shown: bool = lines._dots.size() > 0
		lines._elapsed = EnemyAimLines.SHOW_SECONDS[level - 1] + 0.1
		await _frames(2)
		if not shown or not lines._dots.is_empty():
			counts.append(-1)
		enemy.modulate.a = 0.0
		if not lines._dots_of(enemy).is_empty():
			counts.append(-1)
		enemy.modulate.a = 1.0
	_check("スナイプスキャン", counts.size() == 2 and counts[0] > 0 and counts[1] > counts[0])


## levels のパーツを持った自機を、1面に置く。敵は撃たず、動かない。
func _build(levels: Dictionary) -> void:
	if _world != null:
		_world.queue_free()
		await _frames(1)
	var power_ups: PowerUps = PowerUps.new()
	for id: StringName in levels:
		for count: int in levels[id]:
			power_ups.add(id)
	_world = World.new()
	add_child(_world)
	_world.power_ups = power_ups
	_world.build(StageLoader.load_stage(StageLoader.stage_path(1), Difficulty.Level.NORMAL))
	for enemy: Enemy in _world.get_enemies():
		enemy.set_physics_process(false)
	_player = _world.player as PowerUpPlayer
	_player.set_physics_process(false)
	await _frames(2)


## はじめの敵を、自機から offset の所に置く。
func _put_enemy(offset: Vector2) -> Enemy:
	var enemy: Enemy = _world.get_enemies()[0]
	enemy.position = _player.position + offset
	return enemy


func _place_mine() -> Mine:
	_player.try_place_mine()
	return get_tree().get_nodes_in_group(Mine.GROUP).back() as Mine


func _frames(count: int) -> void:
	for index: int in count:
		await get_tree().physics_frame


func _check(check_name: String, ok: bool) -> void:
	_results.append("%s %s" % [check_name, "OK" if ok else "NG"])
	_failed = _failed or not ok
