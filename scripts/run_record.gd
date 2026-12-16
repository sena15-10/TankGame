class_name RunRecord
extends RefCounted
## 通しの記録。「はじめから」で最初の面から始め、「つづきから」を使わずに、どこまでたどり着いたかを
## 難易度ごとに user://records.cfg に書いておく。記録には称号（RunTitles）がつく。
## 「つづきから」のセーブ（SaveData・save.cfg）とはファイルを分けた。あちらは「次はどこから始めるか」、
## こちらは「1 回の通しでどこまで行けたか」で、意味がちがうため。
## 本編とエクストラは、ファイルの中の欄（セクション）を分けて書く。エクストラを作るときは、
## RunRecord.new(Course.EXTRA) で同じ仕組みを使う（エクストラも「つづきから」が無く、毎回最初の面から通しで遊ぶ）。
## 例: ふつうで 23 面でゲームオーバー → [main] の normal_reached_stage=23。そのあと 15 面で終わっても 23 のまま。

## どのコースの記録か。
enum Course {
	MAIN,  ## 本編
	EXTRA,  ## エクストラ（まだゲームに無い）
}

const DEFAULT_PATH: String = "user://records.cfg"
## ファイルの欄の名前。番号ではなく名前で書く（コースの並びを変えても、前の記録を読めるように）。
const COURSE_KEYS: Dictionary[Course, String] = {
	Course.MAIN: "main",
	Course.EXTRA: "extra",
}
## 難易度の名前（easy など）のうしろにつけて、項目の名前にする（例: normal_reached_stage）。
const REACHED_STAGE_SUFFIX: String = "_reached_stage"
const ALL_CLEAR_SUFFIX: String = "_all_clear"
## 記録が無いときの、たどり着いた面。
const NO_RECORD: int = 0

## 難易度ごとの、たどり着いたいちばん先の面（記録が無ければ NO_RECORD）。
var reached_stages: Dictionary[Difficulty.Level, int] = {}
## 難易度ごとの、最後の面までクリアしたか。
var all_clears: Dictionary[Difficulty.Level, bool] = {}
var _course: Course = Course.MAIN
var _path: String = DEFAULT_PATH


## path: 読み書きするファイル。確認用シーンでは、本物の記録を書きかえないよう別のファイルにする。
func _init(course: Course = Course.MAIN, path: String = DEFAULT_PATH) -> void:
	_course = course
	_path = path
	_clear()


## たどり着いた面 reached_stage と、最後までクリアしたか all_clear から、クリアした面の数を返す
## （例: 23 面でゲームオーバーなら 22 面、50 面をクリアしたら 50 面）。
static func cleared_count(reached_stage: int, all_clear: bool) -> int:
	if reached_stage <= NO_RECORD:
		return 0
	return reached_stage if all_clear else reached_stage - 1


## 画面に出す「どこまで行ったか」の文字（例: 「23面まで」「全面クリア」）。
static func reach_text(reached_stage: int, all_clear: bool) -> String:
	return "全面クリア" if all_clear else "%d面まで" % reached_stage


## ファイルから読む。ファイルが無い・壊れているときは、記録なしとみなす。
func read() -> void:
	_clear()
	var file: ConfigFile = ConfigFile.new()
	if file.load(_path) != OK:
		return
	var section: String = COURSE_KEYS[_course]
	for level: Difficulty.Level in Difficulty.KEYS:
		var key: String = Difficulty.KEYS[level]
		var value: Variant = file.get_value(section, key + REACHED_STAGE_SUFFIX, NO_RECORD)
		# 手で書きかえられて数でなくなっていたら、記録なしにする。
		if typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT:
			reached_stages[level] = maxi(int(value), NO_RECORD)
		var clear_value: Variant = file.get_value(section, key + ALL_CLEAR_SUFFIX, false)
		all_clears[level] = clear_value is bool and clear_value and reached_stages[level] > NO_RECORD


## ほかのコースの欄を消さないよう、ファイルを読み直してから、このコースの欄だけを書きかえる。
func write() -> Error:
	var file: ConfigFile = ConfigFile.new()
	# 無い・壊れたファイルなら、空から書く。
	file.load(_path)
	var section: String = COURSE_KEYS[_course]
	for level: Difficulty.Level in Difficulty.KEYS:
		var key: String = Difficulty.KEYS[level]
		file.set_value(section, key + REACHED_STAGE_SUFFIX, reached_stages[level])
		file.set_value(section, key + ALL_CLEAR_SUFFIX, all_clears[level])
	return file.save(_path)


func has_record(level: Difficulty.Level) -> bool:
	return reached_stages[level] > NO_RECORD


func has_any_record() -> bool:
	for level: Difficulty.Level in Difficulty.KEYS:
		if has_record(level):
			return true
	return false


## 難易度 level で、クリアした面の数。
func cleared_stages(level: Difficulty.Level) -> int:
	return cleared_count(reached_stages[level], all_clears[level])


## 難易度 level の記録の称号。
func title_name(level: Difficulty.Level) -> String:
	return RunTitles.name_for(cleared_stages(level), all_clears[level])


## タイトル画面に出す記録の難易度。いちばん多くの面をクリアした難易度で、同じなら難しいほう。
## 記録が 1 つも無ければ、ふつう（先に has_any_record() で確かめること）。
func best_level() -> Difficulty.Level:
	var best: Difficulty.Level = Difficulty.DEFAULT_LEVEL
	var best_cleared: int = -1
	for level: Difficulty.Level in Difficulty.KEYS:
		if not has_record(level):
			continue
		var cleared: int = cleared_stages(level)
		# Difficulty.KEYS はやさしい順に並んでいるので、同じ数なら後（難しいほう）で上書きする。
		if cleared >= best_cleared:
			best = level
			best_cleared = cleared
	return best


## 1 回の通しの結果を記録する（先に read() しておくこと）。今までの記録より多くの面をクリアしたとき
## （記録が無いときも）だけ書いて true を返す。書けなかったときは警告を出す。
## 例: 記録が「23面まで」のとき、15 面で終わっても書かずに false、30 面で終わったら書いて true。
func record_run(level: Difficulty.Level, reached_stage: int, all_clear: bool) -> bool:
	if reached_stage <= NO_RECORD:
		return false
	if has_record(level) and cleared_count(reached_stage, all_clear) <= cleared_stages(level):
		return false
	reached_stages[level] = reached_stage
	all_clears[level] = all_clear
	if write() != OK:
		push_warning("通しの記録を書けなかった: " + _path)
	return true


func _clear() -> void:
	for level: Difficulty.Level in Difficulty.KEYS:
		reached_stages[level] = NO_RECORD
		all_clears[level] = false
