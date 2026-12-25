class_name CourseStages
extends RefCounted
## 本編とエクストラステージの、面のちがいをまとめる（どのファイルを読むか・面の呼び方・床・記録の文字・遊べるか）。
## エクストラステージは、本編の 50 面をクリアすると遊べるおまけの 10 面（EX-1〜EX-10）。
## 「つづきから」は無く、毎回 EX-1 から通しで遊ぶ。どこまで行ったかは、通しの記録（RunRecord）の
## エクストラの欄に、本編とは別に残す。
## 例: エクストラの 3 面目は stages/extra/ex_03.json を読み、開始表示に「EX-3」と出す。
##     床はエクストラだけの「こわれた道路」、赤い壁は道路工事のバリケード（ExtraRoadStyle。壁は黒い壁）。

## 本編の面の呼び方。%d に面の番号が入る。
const MAIN_LABEL_FORMAT: String = "STAGE %d"
## エクストラのステージファイルと、面の呼び方。%d に面の番号（1〜）が入る。
const EXTRA_STAGE_PATH_FORMAT: String = "res://stages/extra/ex_%02d.json"
const EXTRA_LABEL_FORMAT: String = "EX-%d"
## 通しの記録の「どこまで行ったか」の文字。%s に面の呼び方が入る（例: 「EX-7まで」）。
const REACH_TEXT_FORMAT: String = "%sまで"
const ALL_CLEAR_TEXT: String = "全面クリア"


## course の stage_number 面目のステージファイル。
static func stage_path(course: RunRecord.Course, stage_number: int) -> String:
	if course == RunRecord.Course.EXTRA:
		return EXTRA_STAGE_PATH_FORMAT % stage_number
	return StageLoader.stage_path(stage_number)


## course の面の数。1 面目から続き番号で並んでいるファイルを数える（面を足してもコードを直さずに済むように）。
static func count_stages(course: RunRecord.Course) -> int:
	var count: int = 0
	while FileAccess.file_exists(stage_path(course, count + 1)):
		count += 1
	return count


## 画面に出す面の呼び方（例: 本編の 23 面は「STAGE 23」、エクストラの 3 面目は「EX-3」）。
static func label(course: RunRecord.Course, stage_number: int) -> String:
	if course == RunRecord.Course.EXTRA:
		return EXTRA_LABEL_FORMAT % stage_number
	return MAIN_LABEL_FORMAT % stage_number


## 通しの記録の「どこまで行ったか」の文字（例: 「EX-7まで」「全面クリア」）。本編は RunRecord.reach_text と同じ。
static func reach_text(course: RunRecord.Course, reached_stage: int, all_clear: bool) -> String:
	if course != RunRecord.Course.EXTRA:
		return RunRecord.reach_text(reached_stage, all_clear)
	return ALL_CLEAR_TEXT if all_clear else REACH_TEXT_FORMAT % label(course, reached_stage)


## 読みこんだ面の見た目を、コースに合わせる。本編は面の番号で床が決まるので何もしない。
## エクストラは、どの面もエクストラだけの床にする（面の番号は 1〜10 なので、そのままだと木の板になる）。
static func apply_look(course: RunRecord.Course, data: StageData) -> void:
	if course == RunRecord.Course.EXTRA:
		data.floor_area = ExtraRoadStyle.FLOOR_AREA


## エクストラを遊べるか（本編の最後の面をクリアしたか。セーブ save_path の印を見る）。
static func is_extra_open(save_path: String = SaveData.DEFAULT_PATH) -> bool:
	var save: SaveData = SaveData.new(save_path)
	save.read()
	return save.cleared_all


## エクストラの最後の面まで、どれかの難易度でクリアしたか。ステージメイクでダークレッドを置けるようにするのに使う。
## 通しの記録（record_path）か、セーブ（save_path）の印の、どちらかにあればよい。記録に入らない回（設定の
## 「自分と味方の弾」が「当たらない」）のクリアは、セーブの印にだけ残るため。
static func is_extra_cleared(record_path: String = RunRecord.DEFAULT_PATH,
		save_path: String = SaveData.DEFAULT_PATH) -> bool:
	var save: SaveData = SaveData.new(save_path)
	save.read()
	if save.extra_cleared:
		return true
	var record: RunRecord = RunRecord.new(RunRecord.Course.EXTRA, record_path)
	record.read()
	for level: Difficulty.Level in Difficulty.KEYS:
		if record.all_clears[level]:
			return true
	return false
