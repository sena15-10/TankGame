class_name FoeTuning
extends RefCounted
## スペシャルモードの「敵の強さ」（仕様書 4-7）。
## ・そのまま: 面と難易度のとおり
## ・自動で強くする: 本編の「強化あり」と同じ決まり（EnemyBoosts。6・21・36面から、色ごとに1つずつ上がる）
## ・自分で決める: 下の5つを、全部の色に同じ割合で掛ける。足し算にしないのは、もとが 0 の性能（動かない・よけない）を
##   0 のまま残して、色の個性をこわさないため
## 難易度の分を入れたあとの数に掛けて、上限で止める。もう上限以上の数は、強くしても変えない。
## 赤の撃つ間隔は変えない（「4発撃って1拍休む」リズムが、赤の攻略のコツなので）。

enum Mode { SAME, AUTO, CUSTOM }
enum Stat { AIM, DODGE, BULLET_SPEED, MOVE, RAPID }

const MODE_LABELS: Array[String] = ["そのまま", "自動で強くする", "自分で決める"]
const LABELS: Array[String] = ["ねらい撃ち", "よける", "弾の速さ", "移動", "連射"]
const LEVEL_LABELS: Array[String] = ["かなり弱く", "少し弱く", "そのまま", "少し強く", "かなり強く"]
const SAME_LEVEL: int = 2
const DEFAULT_LEVELS: Array[int] = [SAME_LEVEL, SAME_LEVEL, SAME_LEVEL, SAME_LEVEL, SAME_LEVEL]
const DESCRIPTIONS: Array[String] = [
	"撃てるときに、実際に撃ってくる割合です", "飛んできた弾を、よける割合です（動かない敵は、よけません）",
	"敵の弾が飛ぶ速さです", "敵が動く速さです（動かない敵は、動かないまま）",
	"次の弾を撃つまでの間です（赤のリズム撃ちは、変わりません）",
]
## 段ごとの割合（Stat の順）。連射は撃つ間隔に掛けるので、強いほど小さい。
const RATES: Array[Array] = [
	[0.5, 0.75, 1.0, 1.25, 1.5],
	[0.5, 0.75, 1.0, 1.25, 1.5],
	[0.8, 0.9, 1.0, 1.1, 1.2],
	[0.8, 0.9, 1.0, 1.1, 1.2],
	[1.4, 1.2, 1.0, 0.85, 0.7],
]
const PROPERTIES: Array[StringName] = [&"aim_fire_rate", &"dodge_rate", &"bullet_speed", &"move_speed", &"fire_interval"]
const MAX_AIM: float = 0.95
const MAX_DODGE: float = 0.90
const MAX_BULLET_SPEED: float = 12.0 * Constants.TILE_SIZE
## 橙だけは、高速弾の見た目（8 マス/秒から）にならない所で止める。
const MAX_ORANGE_BULLET_SPEED: float = 7.9 * Constants.TILE_SIZE
const MAX_MOVE: float = 5.0 * Constants.TILE_SIZE
const MIN_INTERVAL: float = 0.14
const RHYTHM_TYPE: String = "red"
const ORANGE_TYPE: String = "orange"
const SAVE_SECTION: String = "foe"


## 「自分で決める」の、色ごとの性能の上書き（難易度の強化も入っている）。World.build にそのまま渡せる。
static func make_overrides(types: Array[String], levels: Array[int], difficulty: Difficulty,
		level: Difficulty.Level) -> Dictionary[String, Dictionary]:
	var overrides: Dictionary[String, Dictionary] = difficulty.get_stat_overrides(level).duplicate(true)
	for type: String in types:
		var data: TankStats = RideTank.enemy_stats(type)
		if data == null:
			continue
		var base: Dictionary = difficulty.get_stat_overrides(level).get(type, {})
		var stats: TankStats = Difficulty.make_overridden_stats(data, base)
		var changed: Dictionary = base.duplicate()
		for stat: int in RATES.size():
			if levels[stat] == SAME_LEVEL:
				continue
			var now: float = float(stats.get(PROPERTIES[stat]))
			if stat == Stat.AIM and not Difficulty.fixes_aim_fire_rate(base):
				# 上書きしたねらい撃ち率には難易度の倍率を掛けない決まりなので、掛けたあとの数にしてから変える。
				now = minf(now * difficulty.get_aim_fire_rate_scale(level), 1.0)
			changed[PROPERTIES[stat]] = tuned(type, stat as Stat, now, levels[stat])
		overrides[type] = changed
	return overrides


## 性能 stat の今の数 now を、level の段に変えた数。
static func tuned(type: String, stat: Stat, now: float, level: int) -> float:
	var next: float = now * float(RATES[stat][level])
	if stat == Stat.RAPID:
		if type == RHYTHM_TYPE:
			return now
		return next if level <= SAME_LEVEL else minf(now, maxf(next, MIN_INTERVAL))
	return next if level <= SAME_LEVEL else maxf(now, minf(next, _limit(type, stat)))


static func _limit(type: String, stat: Stat) -> float:
	match stat:
		Stat.AIM:
			return MAX_AIM
		Stat.DODGE:
			return MAX_DODGE
		Stat.MOVE:
			return MAX_MOVE
	return MAX_ORANGE_BULLET_SPEED if type == ORANGE_TYPE else MAX_BULLET_SPEED


## 前に決めた敵の強さ。mode はどの選び方か。ファイルがおかしければ「そのまま」。
static func read_mode(path: String) -> Mode:
	var config: ConfigFile = ConfigFile.new()
	if config.load(path) != OK:
		return Mode.SAME
	var mode: Variant = config.get_value(SAVE_SECTION, "mode", Mode.SAME)
	return clampi(mode as int, Mode.SAME, Mode.CUSTOM) as Mode if mode is int else Mode.SAME


static func read_levels(path: String) -> Array[int]:
	var levels: Array[int] = DEFAULT_LEVELS.duplicate()
	var config: ConfigFile = ConfigFile.new()
	if config.load(path) != OK:
		return levels
	var saved: Variant = config.get_value(SAVE_SECTION, "levels", [])
	if saved is Array and (saved as Array).size() == levels.size():
		for index: int in levels.size():
			if (saved as Array)[index] is int:
				levels[index] = clampi((saved as Array)[index] as int, 0, LEVEL_LABELS.size() - 1)
	return levels


static func write(path: String, mode: Mode, levels: Array[int]) -> Error:
	var config: ConfigFile = ConfigFile.new()
	config.load(path)
	config.set_value(SAVE_SECTION, "mode", int(mode))
	config.set_value(SAVE_SECTION, "levels", levels)
	return config.save(path)
