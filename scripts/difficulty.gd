class_name Difficulty
extends Resource
## 難易度（仕様書 4-5・F-12）。「やさしい」「ふつう」「むずかしい」の3段階。
## 弾の種類・撃ち方・動き方（敵の性格）は、どの難易度でも同じ。変わるのは次の3つだけ:
## ・面ごとの敵の種類と数: ステージファイルの enemies の easy・normal・hard（StageLoader が読む）
## ・ねらい撃ち率: data/enemy_色.tres の値は「ふつう」の値で、それに難易度の倍率を掛ける（EnemyAim が使う）
## ・むずかしいの強化: むずかしいだけ、色ごとに速さや回避率などの数値を少し上げる（hard_stat_overrides。
##   World が敵を置くときに apply_stat_overrides で上書きする）
## 倍率と上書きする数値は、遊びながら調整できるよう data/difficulty.tres に置く。難易度の名前（ファイルに書く名前と、
## 画面に出す名前）は、使う所ごとに書くとずれてしまうので、ここにまとめる。

enum Level {
	EASY,  ## やさしい
	NORMAL,  ## ふつう
	HARD,  ## むずかしい
}

## 選んでいないとき（タイトルを通らずに動かしたときや、難易度が書いていないセーブ）の難易度。
const DEFAULT_LEVEL: Level = Level.NORMAL
## ふつうの名前。ステージファイルで、その難易度の敵の配置が書いていないときに使う配置の名前でもある。
const KEY_NORMAL: String = "normal"
## ステージファイルの enemies と、セーブに書く名前。
const KEYS: Dictionary[Level, String] = {
	Level.EASY: "easy",
	Level.NORMAL: KEY_NORMAL,
	Level.HARD: "hard",
}
## 画面に出す名前。この並び（やさしい順）が、難易度を選ぶ画面のボタンの並びになる。
const LABELS: Dictionary[Level, String] = {
	Level.EASY: "やさしい",
	Level.NORMAL: "ふつう",
	Level.HARD: "むずかしい",
}

## 上書きする数値にこの項目（ねらい撃ち率）を書いた色は、その値をむずかしいでの値としてそのまま使い、
## 倍率を掛けない（仕様書 4-5。紫・ピンク）。
const AIM_FIRE_RATE_KEY: String = "aim_fire_rate"

## ねらい撃ち率の倍率（仕様書 4-5 の表）。掛けて 100% を超えた分は、使う側（EnemyAim）で 100% にする。
@export_range(0.0, 2.0, 0.05, "or_greater") var easy_aim_fire_rate_scale: float = 0.5
@export_range(0.0, 2.0, 0.05, "or_greater") var normal_aim_fire_rate_scale: float = 1.0
@export_range(0.0, 2.0, 0.05, "or_greater") var hard_aim_fire_rate_scale: float = 1.5
## むずかしいの強化（仕様書 4-5 の表）。キーは敵の種類の名前（"gray" など）、値は
## { TankStats の項目名: むずかしいでの値 }。書いていない色と項目は、ふつうの値のまま。
@export var hard_stat_overrides: Dictionary[String, Dictionary] = {}


## 名前（セーブに書いた "easy" など）から難易度を返す。知らない名前なら DEFAULT_LEVEL にする
## （セーブを手で書きかえられても、遊べなくならないように）。
static func from_key(key: String) -> Level:
	for level: Level in KEYS:
		if KEYS[level] == key:
			return level
	return DEFAULT_LEVEL


## level のねらい撃ち率の倍率。
func get_aim_fire_rate_scale(level: Level) -> float:
	match level:
		Level.EASY:
			return easy_aim_fire_rate_scale
		Level.HARD:
			return hard_aim_fire_rate_scale
		_:
			return normal_aim_fire_rate_scale


## level で上書きする、色ごとの性能（むずかしいだけ。ほかの難易度は空）。
func get_stat_overrides(level: Level) -> Dictionary[String, Dictionary]:
	if level == Level.HARD:
		return hard_stat_overrides
	var none: Dictionary[String, Dictionary] = {}
	return none


## enemy の性能を overrides（{ 項目名: 値 }）で上書きする。敵をツリーに入れる前に呼ぶ。
## 性能データ（.tres）はほかの敵と同じものを使っているので、写しを作ってから上書きする
## （元を書きかえると、同じ色のほかの敵や、ほかの難易度で遊ぶときまで変わってしまうため）。
## ねらい撃ち率を書いたときは、その値をそのまま使うように、倍率を 1 にする。
static func apply_stat_overrides(enemy: Enemy, overrides: Dictionary) -> void:
	if overrides.is_empty():
		return
	var stats: TankStats = enemy.stats.duplicate() as TankStats
	for key: Variant in overrides:
		var property: String = str(key)
		if not property in stats:
			push_error("難易度の上書きに、性能データに無い項目があります: %s" % property)
			continue
		stats.set(property, overrides[key])
	if overrides.has(AIM_FIRE_RATE_KEY):
		enemy.aim_fire_rate_scale = 1.0
	enemy.stats = stats
