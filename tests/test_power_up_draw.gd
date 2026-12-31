extends Control
## 「強化あり」のパーツの表と、候補のくじの確認用（仕様書 4-8）。次のことを自動で調べて OK / NG を出す:
## ・ちがう型: はじめの候補3つは、ちがう型から1つずつ
## ・型の出方: 1つ持っていると、1つ目は持っている型、2つ目は持っていない型から出る
## ・同じくじ: 同じゲーム・同じ面なら、何回引いても同じ候補。ゲームが変わると、変わる
## ・上限: Lv2 まで取ったパーツは出ない。全部取ると、候補は 0
## ・性能: パーツを取ると、弾・地雷・移動の数が仕様書のとおり変わり、もとのデータは変わらない
## ・めずらしさ: レアは10面から、だいたい3回に1回。設定で自分の弾が当たらないときは、リターンガードが出ない
## ・おまけ: 10・20・30・40面で1つずつ、同じものは出ない。ゴーストアイは30面まで、ラッキークローバーは20面まで
## ・もらう面: 5・10・…・45面だけ（50面では選ばない）

const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const SEED_COUNT: int = 300
const STAGE_COUNT: int = 50
const FONT_SIZE: int = 18

var _results: PackedStringArray = PackedStringArray()
var _failed: bool = false


func _ready() -> void:
	_check("ちがう型", _check_first_groups())
	_check("型の出方", _check_owned_groups())
	_check("同じくじ", _check_same_draw())
	_check("上限", _check_max_level())
	_check("性能", _check_stats())
	_check("もらう面", _check_stages())
	_check("めずらしさ", _check_rarity())
	_check("おまけ", _check_extras())
	var label: Label = Label.new()
	label.text = "\n".join(_results)
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	add_child(label)
	print("パーツのくじの確認: " + " / ".join(_results))
	print("結果: " + ("NG" if _failed else "全部 OK"))


func _check(check_name: String, ok: bool) -> void:
	_results.append("%s %s" % [check_name, "OK" if ok else "NG"])
	_failed = _failed or not ok


func _check_first_groups() -> bool:
	for run_seed: int in SEED_COUNT:
		var groups: Dictionary[PowerUps.Group, bool] = {}
		for id: StringName in PowerUpDraw.draw(PowerUps.new(), 5, run_seed):
			groups[PowerUps.PARTS[id].group] = true
		if groups.size() != PowerUpDraw.CANDIDATE_COUNT:
			return false
	return true


func _check_owned_groups() -> bool:
	var power_ups: PowerUps = PowerUps.new()
	power_ups.add(PowerUps.MORE_MINES)
	for run_seed: int in SEED_COUNT:
		var ids: Array[StringName] = PowerUpDraw.draw(power_ups, 10, run_seed)
		if ids.size() != PowerUpDraw.CANDIDATE_COUNT or not power_ups.has_group(PowerUps.PARTS[ids[0]].group) \
				or power_ups.has_group(PowerUps.PARTS[ids[1]].group):
			return false
	return true


func _check_same_draw() -> bool:
	var changed: bool = false
	var first: Array[StringName] = PowerUpDraw.draw(PowerUps.new(), 5, 0)
	for run_seed: int in SEED_COUNT:
		var ids: Array[StringName] = PowerUpDraw.draw(PowerUps.new(), 5, run_seed)
		if ids != PowerUpDraw.draw(PowerUps.new(), 5, run_seed):
			return false
		changed = changed or ids != first
	return changed


func _check_max_level() -> bool:
	var power_ups: PowerUps = PowerUps.new()
	power_ups.add(PowerUps.FAST_TANK)
	power_ups.add(PowerUps.FAST_TANK)
	power_ups.add(PowerUps.FAST_TANK)
	if power_ups.level_of(PowerUps.FAST_TANK) != 2:
		return false
	for run_seed: int in SEED_COUNT:
		if PowerUpDraw.draw(power_ups, 45, run_seed).has(PowerUps.FAST_TANK):
			return false
	for id: StringName in PowerUps.PARTS:
		while power_ups.can_add(id):
			power_ups.add(id)
	return PowerUpDraw.draw(power_ups, 45, 1).is_empty()


func _check_stats() -> bool:
	var power_ups: PowerUps = PowerUps.new()
	for id: StringName in [PowerUps.BOUNCE_BULLET, PowerUps.FAST_BULLET, PowerUps.MORE_MINES, PowerUps.FAST_TANK]:
		power_ups.add(id)
		power_ups.add(id)
	var stats: TankStats = power_ups.make_stats(PLAYER_STATS)
	return stats.max_bounces == 3 and stats.max_mines == 4 and is_equal_approx(stats.move_speed, 124.8) \
			and is_equal_approx(stats.bullet_speed, 237.44) and PLAYER_STATS.max_mines == 2 \
			and power_ups.next_label(PowerUps.FAST_TANK) != ""


func _check_rarity() -> bool:
	var rares: int = 0
	for run_seed: int in SEED_COUNT:
		if _has_rarity(PowerUpDraw.draw(PowerUps.new(), 5, run_seed), PowerUps.Rarity.RARE):
			return false
		if _has_rarity(PowerUpDraw.draw(PowerUps.new(), 10, run_seed), PowerUps.Rarity.RARE):
			rares += 1
	Bullet.hits_allies = false
	var guarded: bool = PowerUps.new().is_offered(PowerUps.RETURN_GUARD)
	Bullet.hits_allies = true
	return absf(float(rares) / float(SEED_COUNT) - PowerUpDraw.RARE_RATE) < 0.08 and not guarded


func _check_extras() -> bool:
	var seen: Dictionary[StringName, bool] = {}
	for run_seed: int in SEED_COUNT:
		var power_ups: PowerUps = PowerUps.new()
		for stage: int in range(1, STAGE_COUNT + 1):
			var id: StringName = PowerUpDraw.draw_extra(power_ups, stage, STAGE_COUNT, run_seed)
			if (id != &"") != (stage in [10, 20, 30, 40]) or power_ups.has_extra(id):
				return false
			if id == PowerUps.GHOST_EYE and stage > 30 or id == PowerUps.LUCKY_CLOVER and stage > 20:
				return false
			if id != &"":
				power_ups.extras.append(id)
				seen[id] = true
	var lucky: PowerUps = PowerUps.new()
	lucky.extras.append(PowerUps.LUCKY_CLOVER)
	var rares: int = 0
	for run_seed: int in SEED_COUNT:
		if _has_rarity(PowerUpDraw.draw(lucky, 10, run_seed), PowerUps.Rarity.RARE):
			rares += 1
	return seen.size() == PowerUps.EXTRAS.size() and absf(float(rares) / float(SEED_COUNT) - 0.5) < 0.09


func _has_rarity(ids: Array[StringName], rarity: PowerUps.Rarity) -> bool:
	return ids.any(func(id: StringName) -> bool: return PowerUps.PARTS[id].rarity == rarity)


func _check_stages() -> bool:
	var stages: Array[int] = []
	for stage: int in range(1, STAGE_COUNT + 1):
		if PowerUpDraw.has_choice(stage, STAGE_COUNT):
			stages.append(stage)
	return stages == ([5, 10, 15, 20, 25, 30, 35, 40, 45] as Array[int])
