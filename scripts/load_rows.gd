class_name LoadRows
extends RefCounted
## タイトルの「ロード」に並べる行を集める（仕様書 4-3）。つづきから遊べるものを、1行に1つ:
## ・本編: 難易度ごとの、いちばん先の面（1 面をクリアしたことがある難易度だけ）
## ・本編・強化あり: 難易度ごとの、いちばん先まで着いたゲーム（PowerUpSave）
## ・ステージ集: 途中まで進んだもの（2面目より先に着いていて、まだ最後までクリアしていないもの）
## 並べる順は、さいごに先へ進んだ本編の難易度 → ほかの難易度（やさしい・ふつう・むずかしい）→ 強化あり → ステージ集（ファイル名の順）。

## 1行ぶん。set_path が空なら本編（level の難易度のつづき）、空でなければステージ集（stage 面目から）。
class Row:
	extends RefCounted
	var text: String = ""
	var level: Difficulty.Level = Difficulty.DEFAULT_LEVEL
	var set_path: String = ""
	## 本編の「強化あり」のつづきか。
	var power_ups: bool = false
	var stage: int = GameStart.FIRST_STAGE


## 本編の行の文字。%s に難易度の名前、%d に始める面。
const MAIN_FORMAT: String = "本編・%s　STAGE %d から"
const POWER_UP_FORMAT: String = "本編・%s（強化あり）　STAGE %d から"
## ステージ集の行の文字。%s に名前、%d に始める面と、全部の面の数。
const SET_FORMAT: String = "ステージ集「%s」　%d面目から（全%d面）"


## 本編の行。save_path はセーブのファイル、stage_count は本編の面の数。
static func main_rows(save_path: String, stage_count: int) -> Array[Row]:
	var rows: Array[Row] = []
	var save: SaveData = SaveData.new(save_path)
	save.read()
	for level: Difficulty.Level in save.levels_in_progress():
		var row: Row = Row.new()
		row.level = level
		row.stage = save.continue_stage_for(level, stage_count)
		row.text = MAIN_FORMAT % [Difficulty.LABELS[level], row.stage]
		rows.append(row)
	return rows


## 「強化あり」の行。save_path は本編のセーブのファイル（強化ありのセーブは、そのとなりにある）。
static func power_up_rows(save_path: String, stage_count: int) -> Array[Row]:
	var rows: Array[Row] = []
	var save: PowerUpSave = PowerUpSave.new(save_path)
	for level: Difficulty.Level in Difficulty.KEYS:
		var slot: PowerUpSave.Slot = save.read(level)
		if not slot.can_continue():
			continue
		var row: Row = Row.new()
		row.level = level
		row.power_ups = true
		row.stage = mini(slot.stage, stage_count)
		row.text = POWER_UP_FORMAT % [Difficulty.LABELS[level], row.stage]
		rows.append(row)
	return rows


## ステージ集の行。遊べないステージ集（面のファイルがなくなったなど）は並べない。
static func set_rows(set_folder: String, stage_folder: String, record_path: String) -> Array[Row]:
	var rows: Array[Row] = []
	var record: StageSetRecord = StageSetRecord.new(record_path)
	var stages: Dictionary[String, CustomStageStore.Entry] = StageSetCheck.index_stages(stage_folder)
	for entry: StageSetStore.Entry in StageSetStore.new(set_folder).list():
		if entry.stage_set == null or not StageSetCheck.problem(entry.stage_set, stages).is_empty():
			continue
		var reached: int = record.reached_stage(entry.file_name, entry.stage_set.stage_count())
		if reached <= GameStart.FIRST_STAGE or record.is_cleared(entry.file_name):
			continue
		var row: Row = Row.new()
		row.set_path = entry.path
		row.stage = reached
		row.text = SET_FORMAT % [entry.stage_set.set_name, reached, entry.stage_set.stage_count()]
		rows.append(row)
	return rows
