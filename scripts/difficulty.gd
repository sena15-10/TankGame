class_name Difficulty
extends Resource
## 難易度（仕様書 4-5・F-12）。「やさしい」「ふつう」「むずかしい」の3段階。
## 弾の種類・撃ち方・動き方（敵の性格）は、どの難易度でも同じ。変わるのは次の3つだけ:
## ・面ごとの敵の種類と数: ステージファイルの enemies の easy・normal・hard（StageLoader が読む）
## ・ねらい撃ち率: data/enemy_色.tres の値は「ふつう」の値で、それに難易度の倍率を掛ける（EnemyAim が使う）
## ・むずかしいの強化: むずかしいだけ、色ごとに速さや回避率などの数値を少し上げる（hard_stat_overrides。
##   World が敵を置くときに make_overridden_stats で作った写しを使う）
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


## stats を overrides（{ 項目名: 値 }）で上書きした写し。overrides が空なら stats をそのまま返す。
## 性能データ（.tres）はほかの敵と同じものを使っているので、写しを作ってから上書きする
## （元を書きかえると、同じ色のほかの敵や、ほかの難易度で遊ぶときまで変わってしまうため）。
## ここでは敵のクラス（Enemy）を使わない（World → Difficulty → Enemy → … と読み込みが輪になり、
## 読み込む順によっては Godot がクラスを見つけられなくなるため）。
static func make_overridden_stats(stats: TankStats, overrides: Dictionary) -> TankStats:
	if overrides.is_empty():
		return stats
	var copy: TankStats = stats.duplicate() as TankStats
	for key: Variant in overrides:
		var property: String = str(key)
		if not property in copy:
			push_error("難易度の上書きに、性能データに無い項目があります: %s" % property)
			continue
		copy.set(property, overrides[key])
	return copy


## overrides にねらい撃ち率が書いてあるか（書いてあれば、その値をそのまま使い、倍率は掛けない）。
static func fixes_aim_fire_rate(overrides: Dictionary) -> bool:
	return overrides.has(AIM_FIRE_RATE_KEY)
