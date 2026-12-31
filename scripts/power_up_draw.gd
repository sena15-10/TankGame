class_name PowerUpDraw
extends RefCounted
## 「強化あり」で、面をクリアしたあとに出すパーツの候補を、くじで選ぶ（仕様書 4-8）。
## ・1つ目は持っている型から、2つ目はまだ持っていない型から、3つ目はどの型からでも出す
##   （集めている型をのばすか、途中で作戦を変えるかを、いつでも選べるように）。はじめは、ちがう型から1つずつ
## ・3つ目は、10面のクリアからレア、20面のクリアから超レアに変わることがある
## ・くじは「ゲームごとの数（run_seed）」と「面の番号」から決める。ロードし直しても同じ候補になるので、
##   レアが出るまでやり直す遊び方はできない

const CANDIDATE_COUNT: int = 3
## パーツをもらえる面の間かく（5・10・15…面）。
const STAGE_INTERVAL: int = 5
const RARE_FIRST_STAGE: int = 10
const SUPER_RARE_FIRST_STAGE: int = 20
const RARE_RATE: float = 1.0 / 3.0
const SUPER_RARE_RATE: float = 0.1
## ラッキークローバーを持っているときの割合。
const LUCKY_RARE_RATE: float = 1.0 / 2.0
const LUCKY_SUPER_RARE_RATE: float = 1.0 / 7.0
## おまけをもらえる面の間かく（10・20・30・40面）。
const EXTRA_INTERVAL: int = 10
## この面のクリアまでしか出さないおまけ（あとでもらっても、使う面がほとんど残っていないため）。
const EXTRA_LAST_STAGES: Dictionary[StringName, int] = {PowerUps.GHOST_EYE: 30, PowerUps.LUCKY_CLOVER: 20}
const EXTRA_SEED_KEY: String = "extra"


## 面 stage_number をクリアすると、パーツを選べるか（最後の面は、使う先がないので選ばない）。
static func has_choice(stage_number: int, stage_count: int) -> bool:
	return stage_number < stage_count and stage_number % STAGE_INTERVAL == 0


## 面 stage_number のクリアでもらうおまけ。もらえない面では空。同じゲーム・同じ面なら、いつも同じ。
static func draw_extra(power_ups: PowerUps, stage_number: int, stage_count: int, run_seed: int) -> StringName:
	if stage_number >= stage_count or stage_number % EXTRA_INTERVAL != 0:
		return &""
	var ids: Array[StringName] = []
	for id: StringName in PowerUps.EXTRAS:
		if not power_ups.has_extra(id) and stage_number <= EXTRA_LAST_STAGES.get(id, stage_count):
			ids.append(id)
	if ids.is_empty():
		return &""
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([run_seed, EXTRA_SEED_KEY, stage_number])
	return ids[rng.randi_range(0, ids.size() - 1)]


## 面 stage_number のクリアで出す候補（3つまで。もう取れるパーツが少なければ、それだけ減る）。
static func draw(power_ups: PowerUps, stage_number: int, run_seed: int) -> Array[StringName]:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([run_seed, stage_number])
	var picked: Array[StringName] = []
	var has_any_group: bool = _normal_ids(power_ups, picked).any(
			func(id: StringName) -> bool: return power_ups.has_group(PowerUps.PARTS[id].group))
	# 1つ目。まだ何も持っていないうちは、どの型からでも。
	_pick(rng, picked, _normal_ids(power_ups, picked), func(id: StringName) -> bool:
		return not has_any_group or power_ups.has_group(PowerUps.PARTS[id].group))
	# 2つ目。1つ目と同じ型にもしない。
	_pick(rng, picked, _normal_ids(power_ups, picked), func(id: StringName) -> bool:
		return not power_ups.has_group(PowerUps.PARTS[id].group) and not _has_same_group(picked, id))
	# 3つ目。めずらしさのくじは、当たっても外れても1回だけ引く。
	var rarity: PowerUps.Rarity = _draw_rarity(rng, stage_number, power_ups.has_extra(PowerUps.LUCKY_CLOVER))
	var rares: Array[StringName] = _ids_of(power_ups, rarity, picked)
	if rarity != PowerUps.Rarity.NORMAL and not rares.is_empty():
		_pick(rng, picked, rares, func(_id: StringName) -> bool: return true)
	else:
		_pick(rng, picked, _normal_ids(power_ups, picked), func(id: StringName) -> bool:
			return has_any_group or not _has_same_group(picked, id))
	return picked


static func _draw_rarity(rng: RandomNumberGenerator, stage_number: int,
		is_lucky: bool) -> PowerUps.Rarity:
	var super_rate: float = LUCKY_SUPER_RARE_RATE if is_lucky else SUPER_RARE_RATE
	var rare_rate: float = LUCKY_RARE_RATE if is_lucky else RARE_RATE
	var roll: float = rng.randf()
	if stage_number >= SUPER_RARE_FIRST_STAGE:
		if roll < super_rate:
			return PowerUps.Rarity.SUPER_RARE
		roll -= super_rate
	if stage_number >= RARE_FIRST_STAGE and roll < rare_rate:
		return PowerUps.Rarity.RARE
	return PowerUps.Rarity.NORMAL


static func _normal_ids(power_ups: PowerUps, picked: Array[StringName]) -> Array[StringName]:
	return _ids_of(power_ups, PowerUps.Rarity.NORMAL, picked)


## めずらしさ rarity の、まだ取れて、候補にも入っていないパーツ。
static func _ids_of(power_ups: PowerUps, rarity: PowerUps.Rarity, picked: Array[StringName]) -> Array[StringName]:
	var ids: Array[StringName] = []
	for id: StringName in PowerUps.PARTS:
		if PowerUps.PARTS[id].rarity == rarity and power_ups.is_offered(id) and not picked.has(id):
			ids.append(id)
	return ids


static func _has_same_group(picked: Array[StringName], id: StringName) -> bool:
	return picked.any(func(other: StringName) -> bool:
		return PowerUps.PARTS[other].group == PowerUps.PARTS[id].group)


## ids のうち wanted に合うものから1つ選んで picked に足す。合うものがなければ、ids のどれかから選ぶ
## （候補が3つに足りなくなるより、ほかの型でも出すほうがよいため）。
static func _pick(rng: RandomNumberGenerator, picked: Array[StringName], ids: Array[StringName],
		wanted: Callable) -> void:
	var matching: Array[StringName] = ids.filter(wanted)
	var pool: Array[StringName] = matching if not matching.is_empty() else ids
	if not pool.is_empty():
		picked.append(pool[rng.randi_range(0, pool.size() - 1)])
