class_name Medals
extends RefCounted
## メダル（勲章）。称号（RunTitles）とは別の「集めるもの」で、「はじめから」の通しの結果でもらえる。
## 色は進み具合で決まり、どの難易度でもらったかを星で表す（やさしい★・ふつう★★・むずかしい★★★）。
## 同じメダルを、前より難しい難易度でもう一度もらうと、星が増える（昇格）。
## 例: やさしいで本編を全クリア → 銅★と銀★。あとで、むずかしいでミス3回で全クリア → 銅・銀が★★★に上がり、金★★★を新しくもらう。
## 記録は通しの記録と同じ user://records.cfg に、[medals] の欄を分けて書く（RunRecord の欄は消さない）。

## メダルの種類。この並び（もらいやすい順）で画面に並べる。
enum Kind {
	BRONZE,  ## 銅: 本編を BRONZE_CLEARED_STAGES 面クリア
	SILVER,  ## 銀: 本編を全クリア
	GOLD,  ## 金: 本編を、ミス GOLD_MAX_MISSES 回以内で全クリア
	PLATINUM,  ## プラチナ: エクストラを全クリア
	RAINBOW,  ## 虹: エクストラを、ノーミスで全クリア
}

## 銅メダルに要る、本編でクリアした面の数（50面の半分）。
const BRONZE_CLEARED_STAGES: int = 25
## 金メダルで許される、ミスの回数（これ以下ならもらえる）。
const GOLD_MAX_MISSES: int = 5
## 虹メダルで許される、ミスの回数（ノーミス）。
const RAINBOW_MAX_MISSES: int = 0
## 画面に出す名前。
const NAMES: Dictionary[Kind, String] = {
	Kind.BRONZE: "銅メダル",
	Kind.SILVER: "銀メダル",
	Kind.GOLD: "金メダル",
	Kind.PLATINUM: "プラチナメダル",
	Kind.RAINBOW: "虹メダル",
}
## お知らせで、いくつかのメダルを 1 行にまとめるときの名前（例: 「銀・金メダル」）。
const SHORT_NAMES: Dictionary[Kind, String] = {
	Kind.BRONZE: "銅",
	Kind.SILVER: "銀",
	Kind.GOLD: "金",
	Kind.PLATINUM: "プラチナ",
	Kind.RAINBOW: "虹",
}
const NAME_SEPARATOR: String = "・"
## ファイルに書く名前。番号ではなく名前で書く（並びを変えても、前の記録を読めるように）。
const KEYS: Dictionary[Kind, String] = {
	Kind.BRONZE: "bronze",
	Kind.SILVER: "silver",
	Kind.GOLD: "gold",
	Kind.PLATINUM: "platinum",
	Kind.RAINBOW: "rainbow",
}
## もらい方の説明。%d には BRONZE_CLEARED_STAGES などの数が入る（数を変えても説明がずれないように）。
const HOW_TO_GET_FORMATS: Dictionary[Kind, String] = {
	Kind.BRONZE: "本編を%d面クリア",
	Kind.SILVER: "本編を全クリア",
	Kind.GOLD: "本編をミス%d回以内で全クリア",
	Kind.PLATINUM: "エクストラを全クリア",
	Kind.RAINBOW: "エクストラをノーミスで全クリア",
}
const SECTION: String = "medals"
## 持っていないメダルの、ファイルに書く値。
const NO_MEDAL_KEY: String = ""
## 星の文字。
const STAR_TEXT: String = "★"

## メダルごとの、もらったいちばん難しい難易度。持っていないメダルは入れない。
var levels: Dictionary[Kind, Difficulty.Level] = {}
var _path: String = RunRecord.DEFAULT_PATH


## path: 読み書きするファイル。確認用シーンでは、本物の記録を書きかえないよう別のファイルにする。
func _init(path: String = RunRecord.DEFAULT_PATH) -> void:
	_path = path


## 本編の通しの結果から、条件に合うメダルを返す（まだ持っているかは見ない）。
## 例: 30面でゲームオーバー（29面クリア）→ [銅]。全クリアでミス2回 → [銅, 銀, 金]。
static func earned_in_main(cleared_stages: int, all_clear: bool, misses: int) -> Array[Kind]:
	var kinds: Array[Kind] = []
	if all_clear or cleared_stages >= BRONZE_CLEARED_STAGES:
		kinds.append(Kind.BRONZE)
	if all_clear:
		kinds.append(Kind.SILVER)
		if misses <= GOLD_MAX_MISSES:
			kinds.append(Kind.GOLD)
	return kinds


## エクストラの通しの結果から、条件に合うメダルを返す。エクストラを作ったら、その通しの終わりで使う。
static func earned_in_extra(all_clear: bool, misses: int) -> Array[Kind]:
	var kinds: Array[Kind] = []
	if all_clear:
		kinds.append(Kind.PLATINUM)
		if misses <= RAINBOW_MAX_MISSES:
			kinds.append(Kind.RAINBOW)
	return kinds


## 難易度 level の星の数（やさしい 1、ふつう 2、むずかしい 3）。Difficulty.KEYS のやさしい順の並びで決める。
static func star_count(level: Difficulty.Level) -> int:
	return Difficulty.KEYS.keys().find(level) + 1


## 星の文字（例: ふつう → 「★★」）。
static func stars_text(level: Difficulty.Level) -> String:
	return STAR_TEXT.repeat(star_count(level))


## もらい方の説明（例: 「本編を25面クリア」）。
static func how_to_get(kind: Kind) -> String:
	match kind:
		Kind.BRONZE:
			return HOW_TO_GET_FORMATS[kind] % BRONZE_CLEARED_STAGES
		Kind.GOLD:
			return HOW_TO_GET_FORMATS[kind] % GOLD_MAX_MISSES
	return HOW_TO_GET_FORMATS[kind]


func has_medal(kind: Kind) -> bool:
	return levels.has(kind)


## ファイルから読む。ファイルが無い・壊れている・知らない難易度の名前のときは、そのメダルを持っていないとみなす。
func read() -> void:
	levels.clear()
	var file: ConfigFile = ConfigFile.new()
	if file.load(_path) != OK:
		return
	for kind: Kind in KEYS:
		var value: Variant = file.get_value(SECTION, KEYS[kind], NO_MEDAL_KEY)
		if not value is String:
			continue
		# Difficulty.from_key は知らない名前を「ふつう」にしてしまうので、ここでは名前が合うものだけ使う。
		for level: Difficulty.Level in Difficulty.KEYS:
			if Difficulty.KEYS[level] == value:
				levels[kind] = level


## ほかの欄（通しの記録）を消さないよう、ファイルを読み直してから、メダルの欄だけを書きかえる。
func write() -> Error:
	var file: ConfigFile = ConfigFile.new()
	# 無い・壊れたファイルなら、空から書く。
	file.load(_path)
	for kind: Kind in KEYS:
		file.set_value(SECTION, KEYS[kind], Difficulty.KEYS[levels[kind]] if has_medal(kind) else NO_MEDAL_KEY)
	return file.save(_path)


## 難易度 level の通しで条件に合ったメダル kinds を記録する（先に read() しておくこと）。
## 新しくもらったか、前より難しい難易度で取って星が増えたメダルだけを返し、そのときだけ書く。
## 例: 銀★★を持っていて、やさしいで全クリア → 銀は返さない（星は減らさない）。
func award(kinds: Array[Kind], level: Difficulty.Level) -> Array[Kind]:
	var changed: Array[Kind] = []
	for kind: Kind in kinds:
		if has_medal(kind) and star_count(levels[kind]) >= star_count(level):
			continue
		levels[kind] = level
		changed.append(kind)
	if not changed.is_empty() and write() != OK:
		push_warning("メダルを書けなかった: " + _path)
	return changed


## リザルト画面に出す、メダルのお知らせ。1 回の通しのメダルはどれも同じ難易度 level なので、
## 新しくもらったものと、星が増えたものに分けて、それぞれ 1 行にまとめる（行が増えすぎないように）。
## before は award する前に持っていたメダル（levels の写し）、changed は award が返したメダル。
## 例: 銅★を持っていて、むずかしいで全クリア → 「銅メダル ★★★に昇格！」「銀・金メダル★★★ 獲得！」
static func news_lines(changed: Array[Kind], level: Difficulty.Level,
		before: Dictionary[Kind, Difficulty.Level]) -> Array[String]:
	var new_names: PackedStringArray = []
	var upgraded_names: PackedStringArray = []
	for kind: Kind in changed:
		if before.has(kind):
			upgraded_names.append(SHORT_NAMES[kind])
		else:
			new_names.append(SHORT_NAMES[kind])
	var lines: Array[String] = []
	if not upgraded_names.is_empty():
		lines.append("%sメダル %sに昇格！" % [NAME_SEPARATOR.join(upgraded_names), stars_text(level)])
	if not new_names.is_empty():
		lines.append("%sメダル%s 獲得！" % [NAME_SEPARATOR.join(new_names), stars_text(level)])
	return lines
