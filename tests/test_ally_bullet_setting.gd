extends Node2D
## 設定の「自分と味方の弾」（仕様書 4-1）の確認用。始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・当たる: はじめの値。自機の弾が、自分にも味方にも当たる。砲身の先の味方にも当たる
## ・当たらない: 自機の弾が、自分と味方を通りぬけて飛び続ける。自分から弾にぶつかっても平気。砲身の先に味方がいても、
## 　味方に当たらずに弾が出る（ふつうの自機と、散弾の戦車の両方）
## ・変わらないもの: 「当たらない」でも、自機の弾は敵に当たり、敵の弾は自機と敵に当たり、地雷の爆発は自機と味方に当たり、
## 　自機の弾どうしは相殺する
## ・途中で変える: 飛んでいる弾にも、変えた設定がすぐ効く（「当たる」にもどしたときも）。「当たらない」に変えたすぐあと、
## 　弾がまだ気づく前のコマに、自分から弾に入ってもやられない
## ・練習の説明: 「跳ね返った自分の弾に当たってもやられる」の注意は、「当たる」のときだけ出る

enum Check { WAITING, OK, NG }

const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const RIDE_PLAYER_SCENE: PackedScene = preload("res://scenes/ride_player.tscn")
const ENEMY_SCENE: PackedScene = preload("res://scenes/enemy_gray.tscn")
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
const MINE_SCENE: PackedScene = preload("res://scenes/mine.tscn")
const FAN_TYPE: String = "orange"
const TARGET_POSITION: Vector2 = Vector2(400.0, 288.0)
## 弾を出す所から相手までの長さ（px）と、弾が相手を通りこすまで待つ物理のコマ数。
const SHOT_DISTANCE: float = 60.0
const FLY_FRAMES: int = 45
## 弾が相手に届く前のコマ数（設定を途中で変えるときに待つ）。
const HALF_WAY_FRAMES: int = 5
## 砲身の先に重なる近さ（px）。
const MUZZLE_GAP: float = 34.0
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)

var _label: Label = null


func _ready() -> void:
	_label = Label.new()
	_label.position = LABEL_POSITION
	add_child(_label)
	Bullet.hits_allies = true
	var hit: Check = _result(await _check_hit(), "当たる")
	Bullet.hits_allies = false
	var passed: Check = _result(await _check_pass(), "当たらない")
	var others: Check = _result(await _check_others(), "変わらないもの")
	var change: Check = _result(await _check_change(), "途中で変える")
	# 確認で変えた設定を、本物の設定にもどしておく。
	var real_settings: GameSettings = GameSettings.new()
	real_settings.read()
	real_settings.apply()
	_label.text = "自分と味方の弾の確認: 当たる %s / 当たらない %s / 変わらないもの %s / 途中で変える %s" % [
			CHECK_PLAIN[hit], CHECK_PLAIN[passed], CHECK_PLAIN[others], CHECK_PLAIN[change]]
	print(_label.text)


func _check_hit() -> bool:
	var player: Player = _add_player(1, TARGET_POSITION)
	await _frames(2)
	var bullet: Bullet = _shoot(false)
	await _frames(FLY_FRAMES)
	var by_bullet: bool = _is_down(player) and not is_instance_valid(bullet)
	await _clear()
	var muzzle: bool = await _muzzle_hits_ally(_add_player(1, TARGET_POSITION)) == [true, 0]
	var warned: bool = _ricochet_guide().contains(TutorialSteps.OWN_BULLET_WARNING)
	return (_expect(by_bullet, "弾が当たる") and _expect(muzzle, "砲身の先の味方に当たる")
			and _expect(warned, "練習の説明に注意が出る"))


func _check_pass() -> bool:
	var player: Player = _add_player(1, TARGET_POSITION)
	await _frames(2)
	var bullet: Bullet = _shoot(false)
	await _frames(FLY_FRAMES)
	var ok: bool = _expect(not _is_down(player) and is_instance_valid(bullet)
			and bullet.position.x > TARGET_POSITION.x + SHOT_DISTANCE * 0.5, "弾が通りぬける")
	await _clear()
	# 自機のほうから、止まっている弾（速さ 0）に入っていく。
	player = _add_player(1, TARGET_POSITION)
	bullet = _add_bullet(TARGET_POSITION + Vector2(SHOT_DISTANCE, 0.0), Vector2.RIGHT, false, 0.0)
	await _frames(2)
	player.set_physics_process(false)
	for i: int in FLY_FRAMES:
		player.move_tank(Vector2.RIGHT, get_physics_process_delta_time())
		await get_tree().physics_frame
	ok = _expect(not _is_down(player) and is_instance_valid(bullet)
			and player.position.x > bullet.position.x, "自分から入っても通りぬける") and ok
	await _clear()
	ok = _expect(await _muzzle_hits_ally(_add_player(1, TARGET_POSITION)) == [false, 1], "砲身の先の味方") and ok
	var fan: RidePlayer = RIDE_PLAYER_SCENE.instantiate() as RidePlayer
	fan.ride_type = FAN_TYPE
	fan.position = TARGET_POSITION
	add_child(fan)
	var result: Array = await _muzzle_hits_ally(fan)
	ok = _expect(not _ricochet_guide().contains(TutorialSteps.OWN_BULLET_WARNING)
			and not _ricochet_guide().is_empty(), "練習の説明に注意が出ない") and ok
	return _expect(result[0] == false and (result[1] as int) > 1, "散弾の砲身の先の味方 %s" % [result]) and ok


func _check_others() -> bool:
	var enemy: Tank = _add_enemy(TARGET_POSITION)
	await _frames(2)
	_shoot(false)
	await _frames(FLY_FRAMES)
	var ok: bool = _expect(_is_down(enemy), "自機の弾が敵に当たる")
	await _clear()
	enemy = _add_enemy(TARGET_POSITION)
	await _frames(2)
	_shoot(true)
	await _frames(FLY_FRAMES)
	ok = _expect(_is_down(enemy), "敵の弾が敵に当たる") and ok
	await _clear()
	var player: Player = _add_player(1, TARGET_POSITION)
	await _frames(2)
	_shoot(true)
	await _frames(FLY_FRAMES)
	ok = _expect(_is_down(player), "敵の弾が自機に当たる") and ok
	await _clear()
	player = _add_player(1, TARGET_POSITION)
	var ally: Player = _add_player(2, TARGET_POSITION + Vector2(0.0, MUZZLE_GAP))
	var mine: Mine = MINE_SCENE.instantiate() as Mine
	mine.position = TARGET_POSITION
	mine.setup(player)
	add_child(mine)
	await _frames(2)
	mine.explode()
	await _frames(FLY_FRAMES)
	ok = _expect(_is_down(player) and _is_down(ally), "地雷が自分と味方に当たる") and ok
	await _clear()
	var one: Bullet = _shoot(false)
	var other: Bullet = _add_bullet(TARGET_POSITION, Vector2.LEFT, false)
	await _frames(FLY_FRAMES)
	ok = _expect(not is_instance_valid(one) and not is_instance_valid(other), "弾どうしの相殺") and ok
	await _clear()
	return ok


func _check_change() -> bool:
	var ok: bool = true
	for hits: bool in [true, false]:
		Bullet.hits_allies = not hits
		var player: Player = _add_player(1, TARGET_POSITION)
		await _frames(2)
		_shoot(false)
		await _frames(HALF_WAY_FRAMES)
		Bullet.hits_allies = hits
		await _frames(FLY_FRAMES)
		ok = _expect(_is_down(player) == hits, "飛んでいる弾（当たる %s に変える）" % hits) and ok
		await _clear()
	# 「当たらない」に変えたすぐあとは、弾がまだ気づいていない（弾の物理のコマが来ていない）。その間に自分から弾に
	# 入っても、やられない。弾を止めたままにして、気づく前のコマを続ける。
	Bullet.hits_allies = true
	var runner: Player = _add_player(1, TARGET_POSITION)
	var still: Bullet = _add_bullet(TARGET_POSITION + Vector2(SHOT_DISTANCE, 0.0), Vector2.RIGHT, false, 0.0)
	await _frames(2)
	runner.set_physics_process(false)
	still.set_physics_process(false)
	Bullet.hits_allies = false
	for i: int in FLY_FRAMES:
		runner.move_tank(Vector2.RIGHT, get_physics_process_delta_time())
		await get_tree().physics_frame
	ok = _expect(not _is_down(runner) and is_instance_valid(still) and not still.is_queued_for_deletion(),
			"変えたすぐあとに自分から入る") and ok
	await _clear()
	return ok


## 練習（あそびかた）の、跳ね返りの段の説明。
func _ricochet_guide() -> String:
	return TutorialSteps.guide(TutorialSteps.Step.RICOCHET)


## shooter のすぐ右に味方を置いて撃つ。[味方が倒れたか, 出た弾の数] を返す。
func _muzzle_hits_ally(shooter: Player) -> Array:
	var ally: Player = _add_player(2, shooter.position + Vector2(MUZZLE_GAP, 0.0))
	await _frames(2)
	# 操作（マウス）で砲台が動かないように止めてから、味方のほうへ向けて撃つ。
	shooter.set_physics_process(false)
	shooter.aim_turret_at(ally.global_position)
	shooter.try_fire()
	var bullets: int = get_tree().get_nodes_in_group(Bullet.GROUP).size()
	await _frames(FLY_FRAMES)
	var result: Array = [_is_down(ally), bullets]
	await _clear()
	return result


## 相手の左から、相手へ向けて弾を出す。
func _shoot(from_enemy: bool) -> Bullet:
	return _add_bullet(TARGET_POSITION - Vector2(SHOT_DISTANCE, 0.0), Vector2.RIGHT, from_enemy)


func _add_bullet(at: Vector2, direction: Vector2, from_enemy: bool, speed: float = Bullet.SPEED) -> Bullet:
	var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
	bullet.setup(at, direction, Bullet.MAX_BOUNCES, speed)
	bullet.from_enemy = from_enemy
	add_child(bullet)
	return bullet


func _add_player(number: int, at: Vector2) -> Player:
	var player: Player = PLAYER_SCENE.instantiate() as Player
	player.player_number = number
	player.position = at
	add_child(player)
	return player


## 動かない・撃たない敵（弾の当たり方だけを調べるため）。
func _add_enemy(at: Vector2) -> Tank:
	var enemy: Tank = ENEMY_SCENE.instantiate() as Tank
	enemy.position = at
	add_child(enemy)
	enemy.set_physics_process(false)
	return enemy


func _is_down(tank: Variant) -> bool:
	return not is_instance_valid(tank) or (tank as Tank).is_queued_for_deletion() \
			or ((tank as Tank).get("_is_destroyed") as bool)


func _clear() -> void:
	for child: Node in get_children():
		if child is Tank or child is Bullet or child is Mine:
			child.queue_free()
	await _frames(2)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _expect(ok: bool, what: String) -> bool:
	if not ok:
		print("    だめ: %s" % what)
	return ok


func _result(ok: bool, label: String) -> Check:
	if not ok:
		print("  %s: NG" % label)
	return Check.OK if ok else Check.NG
