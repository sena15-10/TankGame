class_name Difficulty
extends Resource
## 難易度（仕様書 4-5・F-12）。「やさしい」「ふつう」「むずかしい」の3段階。
## 戦車の性能（速さ・弾数・弾の種類）と動き方は、どの難易度でも同じ。変わるのは次の2つだけ:
## ・面ごとの敵の種類と数: ステージファイルの enemies の easy・normal・hard（StageLoader が読む）
## ・ねらい撃ち率: data/enemy_色.tres の値は「ふつう」の値で、それに難易度の倍率を掛ける（EnemyAim が使う）
## 倍率は、遊びながら調整できるよう data/difficulty.tres に置く。難易度の名前（ファイルに書く名前と、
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

## ねらい撃ち率の倍率（仕様書 4-5 の表）。掛けて 100% を超えた分は、使う側（EnemyAim）で 100% にする。
@export_range(0.0, 2.0, 0.05, "or_greater") var easy_aim_fire_rate_scale: float = 0.5
@export_range(0.0, 2.0, 0.05, "or_greater") var normal_aim_fire_rate_scale: float = 1.0
@export_range(0.0, 2.0, 0.05, "or_greater") var hard_aim_fire_rate_scale: float = 1.5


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
