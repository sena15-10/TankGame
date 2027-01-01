class_name EnemyBoosts
extends RefCounted
## 「強化あり」の、敵の強くなり方（仕様書 4-8）。6面から、面ごと・色ごとに、上げる性能を1つだけくじで決める。
## 白・黒・灰＋茶は、くじを引かず、決まった性能だけを上げる。ピンクと金は、何も上げない。
## ・くじは「ゲームごとの数（run_seed）・面・色」から決める。ミスのやり直しやロードでも変わらないので、覚えて作戦を立てられる
## ・難易度の分を入れたあとの数に足して、上限で止める。いまが上限以上の数は変えず、くじにも入れない
## 結果は、難易度の強化（Difficulty.get_stat_overrides）と同じ「色 → 性能の上書き」の形なので、World.build にそのまま渡せる。

enum Kind { AIM, DODGE, SPEED, BOUNCE, BULLETS, MINES, LEAD, RAPID }

## 一時停止の画面の札（BoostBadge）に出す名前。
const LABELS: Dictionary[Kind, String] = {
	Kind.AIM: "ねらい", Kind.DODGE: "よける", Kind.SPEED: "弾速", Kind.BOUNCE: "反射",
	Kind.BULLETS: "弾+1", Kind.MINES: "地雷+1", Kind.LEAD: "先読み", Kind.RAPID: "連射",
}
## 段が変わる面（この面から）。
const TIER_FIRST_STAGES: Array[int] = [6, 21, 36]
## くじを引く色と、くじに入る性能。
const LOTTERY: Dictionary[String, Array] = {
	"gray": [Kind.AIM, Kind.SPEED],
	"blue": [Kind.AIM, Kind.SPEED],
	"lime": [Kind.AIM, Kind.SPEED],
	"cyan": [Kind.AIM, Kind.SPEED],
	"brown": [Kind.AIM, Kind.DODGE, Kind.SPEED],
	"orange": [Kind.AIM, Kind.DODGE, Kind.SPEED],
	"purple": [Kind.DODGE, Kind.SPEED],
	"red": [Kind.AIM, Kind.BOUNCE, Kind.SPEED],
	"yellow": [Kind.BULLETS, Kind.MINES],
}
## くじを引かず、いつも上げる色と性能。
const FIXED: Dictionary[String, Array] = {
	"black": [Kind.DODGE],
	"graybrown": [Kind.LEAD, Kind.DODGE],
	"white": [Kind.RAPID, Kind.BULLETS],
}
## 段ごとの上げ幅（6面から・21面から・36面から）。
const RATE_STEPS: Array[float] = [0.05, 0.10, 0.15]
const RED_AIM_STEPS: Array[float] = [0.10, 0.20, 0.30]
const SPEED_RATES: Array[float] = [1.05, 1.10, 1.15]
const RED_BOUNCE_CHANCES: Array[float] = [0.25, 1.0 / 3.0, 0.5]
const BLACK_DODGE_STEPS: Array[float] = [0.015, 0.03, 0.045]
const GRAYBROWN_DODGE_STEPS: Array[float] = [0.0, 0.02, 0.04]
const GRAYBROWN_LEAD_STEPS: Array[float] = [0.0, 0.05, 0.10]
const WHITE_INTERVALS: Array[float] = [0.18, 0.16, 0.14]
## 上限。弾の速さは 12 マス/秒、橙だけは高速弾の見た目（8 マス/秒から）にならない 7.9 マス/秒。
const MAX_AIM: float = 0.95
const MAX_DODGE: float = 0.90
const MAX_LEAD: float = 1.0
const MAX_SPEED: float = 12.0 * Constants.TILE_SIZE
const MAX_ORANGE_SPEED: float = 7.9 * Constants.TILE_SIZE
## 一時停止の画面に出す、上げ幅の書き方（describe）。
const RANGE_FORMAT: String = "%s → %s"
const PERCENT_FORMAT: String = "%d%%"
const FINE_PERCENT_FORMAT: String = "%.1f%%"
const SPEED_FORMAT: String = "%.1f"
const BOUNCE_FORMAT: String = "%d回に1回"
const BULLETS_FORMAT: String = "%d発"
const MINES_FORMAT: String = "%d個"
const SECONDS_FORMAT: String = "%.2f秒"
## 割合を 1% きざみで書いてよい、ずれの大きさ（これよりずれていたら、小数1けたまで書く。黒の +1.5% など）。
const WHOLE_PERCENT_ERROR: float = 0.05

## 色 → 性能の上書き（難易度の強化も入っている）。
var overrides: Dictionary[String, Dictionary] = {}
## 色 → 上がった性能。上がっていない色は入れない。
var kinds: Dictionary[String, Array] = {}
## 色 → 上がった性能ごとの [性能, 上げる前の数, 上げたあとの数]。一時停止の画面に、上げ幅を出すのに使う。
var changes: Dictionary[String, Array] = {}
## 上げ幅の段（0 から）。まだ上がらない面では -1。
var tier: int = -1


## types は、この面に出る敵の色。difficulty は、難易度の倍率と強化のデータ。
func _init(types: Array[String], stage_number: int, run_seed: int, difficulty: Difficulty,
		level: Difficulty.Level) -> void:
	overrides = difficulty.get_stat_overrides(level).duplicate(true)
	tier = tier_of(stage_number)
	if tier < 0:
		return
	for type: String in types:
		if kinds.has(type) or not (LOTTERY.has(type) or FIXED.has(type)):
			continue
		var base: Dictionary = overrides.get(type, {})
		var stats: TankStats = Difficulty.make_overridden_stats(_stats_of(type), base)
		var scale: float = 1.0 if Difficulty.fixes_aim_fire_rate(base) else difficulty.get_aim_fire_rate_scale(level)
		var options: Dictionary[Kind, Dictionary] = {}
		for kind: Kind in LOTTERY.get(type, FIXED.get(type, [])):
			var change: Dictionary = _change(type, kind, stats, scale, tier)
			if not change.is_empty():
				options[kind] = change
		var picked: Array = options.keys()
		if LOTTERY.has(type) and picked.size() > 1:
			var rng: RandomNumberGenerator = RandomNumberGenerator.new()
			rng.seed = hash([run_seed, stage_number, type])
			picked = [picked[rng.randi_range(0, picked.size() - 1)]]
		if picked.is_empty():
			continue
		kinds[type] = picked
		var rows: Array = []
		for kind: Kind in picked:
			for property: StringName in options[kind]:
				# ねらい撃ち率は、難易度の倍率を掛けたあとの数に足している（_change）ので、前の数も同じにそろえる。
				var before: float = float(stats.get(property)) * (scale if property == &"aim_fire_rate" else 1.0)
				rows.append([kind, before, float(options[kind][property])])
			base.merge(options[kind], true)
		changes[type] = rows
		overrides[type] = base


## 面が、上げ幅のどの段か（0 から）。まだ上げない面なら -1。
static func tier_of(stage_number: int) -> int:
	var tier_index: int = -1
	for first: int in TIER_FIRST_STAGES:
		if stage_number >= first:
			tier_index += 1
	return tier_index


## 一時停止の画面に出す、上げ幅の字（例: 「60% → 65%」）。弾の速さはマス/秒。赤の反射は、もとが「なし」なので、
## 当たる割合だけを書く。
static func describe(kind: Kind, before: float, after: float) -> String:
	match kind:
		Kind.AIM, Kind.DODGE, Kind.LEAD:
			return RANGE_FORMAT % [_percent(before), _percent(after)]
		Kind.SPEED:
			return RANGE_FORMAT % [SPEED_FORMAT % (before / Constants.TILE_SIZE), SPEED_FORMAT % (after / Constants.TILE_SIZE)]
		Kind.BOUNCE:
			return BOUNCE_FORMAT % roundi(1.0 / after)
		Kind.BULLETS:
			return RANGE_FORMAT % [BULLETS_FORMAT % roundi(before), BULLETS_FORMAT % roundi(after)]
		Kind.MINES:
			return RANGE_FORMAT % [MINES_FORMAT % roundi(before), MINES_FORMAT % roundi(after)]
		Kind.RAPID:
			return RANGE_FORMAT % [SECONDS_FORMAT % before, SECONDS_FORMAT % after]
	return ""


static func _percent(rate: float) -> String:
	var percent: float = rate * 100.0
	if absf(percent - roundf(percent)) < WHOLE_PERCENT_ERROR:
		return PERCENT_FORMAT % roundi(percent)
	return FINE_PERCENT_FORMAT % percent


## 性能 kind を上げたときの上書き。上がらない（もう上限・この段ではまだ）なら空。
static func _change(type: String, kind: Kind, stats: TankStats, aim_scale: float, tier_index: int) -> Dictionary:
	match kind:
		Kind.AIM:
			# 上書きしたねらい撃ち率には難易度の倍率を掛けない決まりなので、掛けたあとの数に足して書く。
			return _raised(&"aim_fire_rate", stats.aim_fire_rate * aim_scale,
					(RED_AIM_STEPS if type == "red" else RATE_STEPS)[tier_index], MAX_AIM)
		Kind.DODGE:
			var steps: Array[float] = RATE_STEPS
			if type == "black":
				steps = BLACK_DODGE_STEPS
			elif type == "graybrown":
				steps = GRAYBROWN_DODGE_STEPS
			return _raised(&"dodge_rate", stats.dodge_rate, steps[tier_index], MAX_DODGE)
		Kind.LEAD:
			return _raised(&"aim_lead_ratio", stats.aim_lead_ratio, GRAYBROWN_LEAD_STEPS[tier_index], MAX_LEAD)
		Kind.SPEED:
			return _raised(&"bullet_speed", stats.bullet_speed, stats.bullet_speed * (SPEED_RATES[tier_index] - 1.0),
					MAX_ORANGE_SPEED if type == "orange" else MAX_SPEED)
		Kind.BOUNCE:
			return {&"rhythm_bounce_chance": RED_BOUNCE_CHANCES[tier_index]}
		Kind.BULLETS:
			return {&"max_bullets": stats.max_bullets + 1}
		Kind.MINES:
			return {&"max_mines": stats.max_mines + 1}
		Kind.RAPID:
			return {&"fire_interval": WHITE_INTERVALS[tier_index]}
	return {}


static func _raised(property: StringName, now: float, step: float, limit: float) -> Dictionary:
	if step <= 0.0 or now >= limit:
		return {}
	return {property: minf(now + step, limit)}


## 色 type の、データどおりの性能。
static func _stats_of(type: String) -> TankStats:
	var enemy: Enemy = World.ENEMY_SCENES[type].instantiate() as Enemy
	var stats: TankStats = enemy.stats
	enemy.free()
	return stats
