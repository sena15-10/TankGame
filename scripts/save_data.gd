class_name SaveData
extends RefCounted
## セーブ（仕様書 F-18）。面をクリアしてたどり着いた、いちばん先の面を user://save.cfg に書いておく。
## タイトル画面の「つづきから」で、その面から始められる（残機は 3 から）。
## 「はじめから」で遊び直しても記録は戻らない（いちばん先の面だけを覚えておく）。
## その面にたどり着いたときの難易度もいっしょに書く（Wi-Fi の「つづきから」は、その難易度で遊ぶ）。
## 難易度ごとの、いちばん先の面も書く。タイトルの「ロード」で、どの難易度のつづきから遊ぶかを選べる（仕様書 4-3）。
## 最後の面をクリアしたら、その印（cleared_all）も書く。最後の面は次の面がなく、reached_stage では
## 「着いた」と「クリアした」を見分けられないため（ステージメイクで、敵を 12 台まで置けるようになる）。

const DEFAULT_PATH: String = "user://save.cfg"
const SECTION: String = "progress"
const KEY_REACHED_STAGE: String = "reached_stage"
const KEY_DIFFICULTY: String = "difficulty"
const KEY_CLEARED_ALL: String = "cleared_all"
const KEY_EXTRA_CLEARED: String = "extra_cleared"
## 難易度ごとの、いちばん先の面のキー。%s に難易度の名前（easy など）が入る。
const KEY_LEVEL_REACHED_FORMAT: String = "reached_%s"
## さいごに先へ進んだ難易度のキー（「ロード」で、いちばん上に出して選んでおく）。
const KEY_LAST_PLAYED: String = "last_played"

## たどり着いたいちばん先の面。記録がないときは 1 面で、1 面をクリアすると 2 になる。
var reached_stage: int = GameStart.FIRST_STAGE
## reached_stage にたどり着いたときの難易度。記録がないときは、ふつう。
var difficulty: Difficulty.Level = Difficulty.DEFAULT_LEVEL
## 最後の面をクリアしたことがあるか。
var cleared_all: bool = false
## エクストラの最後の面をクリアしたことがあるか（ダークレッドを使えるようにする印）。通しの記録（RunRecord）とは別に
## 持つ。設定の「自分と味方の弾」が「当たらない」の回は記録に入らないが、クリアしたことは残すため。
var extra_cleared: bool = false
## 難易度 → その難易度でたどり着いた、いちばん先の面（記録がなければ 1 面）。
var reached_by_level: Dictionary[Difficulty.Level, int] = {}
## さいごに先へ進んだ難易度。
var last_played: Difficulty.Level = Difficulty.DEFAULT_LEVEL
var _path: String = DEFAULT_PATH


## path: 読み書きするファイル。確認用シーンでは、本物の記録を書きかえないよう別のファイルにする。
func _init(path: String = DEFAULT_PATH) -> void:
	_path = path


## ファイルから読む。ファイルが無い・壊れているときは、記録なし（1 面・ふつう）とみなす。
## （「load」という名前にすると、組み込みの load() と同じ名前になってまぎらわしいので read にした）
func read() -> void:
	reached_stage = GameStart.FIRST_STAGE
	difficulty = Difficulty.DEFAULT_LEVEL
	cleared_all = false
	extra_cleared = false
	last_played = Difficulty.DEFAULT_LEVEL
	for level: Difficulty.Level in Difficulty.KEYS:
		reached_by_level[level] = GameStart.FIRST_STAGE
	var file: ConfigFile = ConfigFile.new()
	if file.load(_path) != OK:
		return
	var extra_value: Variant = file.get_value(SECTION, KEY_EXTRA_CLEARED, false)
	extra_cleared = extra_value is bool and extra_value
	# 印を書く前のセーブ（書いていない）や、手で書きかえられて true 以外になっていたら、クリアしていないとみなす。
	var cleared_value: Variant = file.get_value(SECTION, KEY_CLEARED_ALL, false)
	cleared_all = cleared_value is bool and cleared_value
	var value: Variant = file.get_value(SECTION, KEY_REACHED_STAGE, GameStart.FIRST_STAGE)
	# 手で書きかえられて数でなくなっていたら記録なしにし、1 より小さい数は 1 にそろえる。
	if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
		reached_stage = maxi(int(value), GameStart.FIRST_STAGE)
	# 難易度は名前（easy など）で書いてある。どんな値も文字にしてから名前を探すので、難易度を書く前の
	# セーブ（書いていない）や、手で書きかえられた知らない名前・文字でない値は、ふつうになる。
	difficulty = Difficulty.from_key(str(file.get_value(SECTION, KEY_DIFFICULTY, Difficulty.KEY_NORMAL)))
	for level: Difficulty.Level in Difficulty.KEYS:
		var level_value: Variant = file.get_value(SECTION, KEY_LEVEL_REACHED_FORMAT % Difficulty.KEYS[level], 0)
		if typeof(level_value) == TYPE_INT or typeof(level_value) == TYPE_FLOAT:
			reached_by_level[level] = maxi(int(level_value), GameStart.FIRST_STAGE)
	# 難易度ごとの面を書く前のセーブは、いちばん先の面を、その難易度の面とみなす。
	reached_by_level[difficulty] = maxi(reached_by_level[difficulty], reached_stage)
	last_played = Difficulty.from_key(str(file.get_value(SECTION, KEY_LAST_PLAYED, Difficulty.KEYS[difficulty])))


func write() -> Error:
	var file: ConfigFile = ConfigFile.new()
	file.set_value(SECTION, KEY_REACHED_STAGE, reached_stage)
	# 番号ではなく名前で書く（難易度の並びを変えても、前のセーブを読めるように）。
	file.set_value(SECTION, KEY_DIFFICULTY, Difficulty.KEYS.get(difficulty, Difficulty.KEY_NORMAL))
	file.set_value(SECTION, KEY_CLEARED_ALL, cleared_all)
	file.set_value(SECTION, KEY_EXTRA_CLEARED, extra_cleared)
	for level: Difficulty.Level in reached_by_level:
		file.set_value(SECTION, KEY_LEVEL_REACHED_FORMAT % Difficulty.KEYS[level], reached_by_level[level])
	file.set_value(SECTION, KEY_LAST_PLAYED, Difficulty.KEYS.get(last_played, Difficulty.KEY_NORMAL))
	return file.save(_path)


## 「つづきから」で始められる記録があるか（1 面をクリアしたことがあるか）。
## 1 面にしか着いていないなら、「はじめから」と同じなので押せなくてよい。
func can_continue() -> bool:
	return reached_stage > GameStart.FIRST_STAGE


## 面 stage に難易度 level でたどり着いたことを記録する。今までの記録より先のときだけ書く
## （先に read() しておくこと）。難易度も、いちばん先の面にたどり着いたときの難易度にする
## （例: ふつうで 6 面まで進んだあと、むずかしいで 3 面まで遊んでも、記録は「6 面・ふつう」のまま）。
## 難易度ごとの面は、その難易度での記録より先のときに書く（「ロード」で、難易度ごとのつづきから遊べるように）。
func record_reached(stage: int, level: Difficulty.Level) -> Error:
	var changed: bool = false
	if stage > reached_for(level):
		reached_by_level[level] = stage
		last_played = level
		changed = true
	if stage > reached_stage:
		reached_stage = stage
		difficulty = level
		changed = true
	return write() if changed else OK


## 難易度 level でたどり着いた、いちばん先の面（記録がなければ 1 面）。
func reached_for(level: Difficulty.Level) -> int:
	return reached_by_level.get(level, GameStart.FIRST_STAGE)


## 難易度 level の「つづき」で始める面。ステージファイルの数より先にはしない。
func continue_stage_for(level: Difficulty.Level, stage_count: int) -> int:
	return clampi(reached_for(level), GameStart.FIRST_STAGE, maxi(stage_count, GameStart.FIRST_STAGE))


## つづきから遊べる難易度（1 面をクリアしたことがある難易度）。さいごに先へ進んだ難易度を先頭にし、
## あとは やさしい・ふつう・むずかしい の順。
func levels_in_progress() -> Array[Difficulty.Level]:
	var levels: Array[Difficulty.Level] = []
	if reached_for(last_played) > GameStart.FIRST_STAGE:
		levels.append(last_played)
	for level: Difficulty.Level in Difficulty.KEYS:
		if level != last_played and reached_for(level) > GameStart.FIRST_STAGE:
			levels.append(level)
	return levels


## 「つづきから」で始める面。ステージファイルの数より先にはしない（面のファイルを減らしたときのため）。
func continue_stage(stage_count: int) -> int:
	return clampi(reached_stage, GameStart.FIRST_STAGE, maxi(stage_count, GameStart.FIRST_STAGE))


## 最後の面をクリアしたことを記録する（先に read() しておくこと）。もう記録してあれば書かない。
func record_all_clear() -> Error:
	if cleared_all:
		return OK
	cleared_all = true
	return write()


## エクストラの最後の面をクリアしたことを記録する（先に read() しておくこと）。もう記録してあれば書かない。
func record_extra_clear() -> Error:
	if extra_cleared:
		return OK
	extra_cleared = true
	return write()
