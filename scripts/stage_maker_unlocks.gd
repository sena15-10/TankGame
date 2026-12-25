class_name StageMakerUnlocks
extends RefCounted
## ステージメイクで使えるもの（敵の色と、置ける台数の上限）を、本編の進み具合から決める。
## ・色: 本編で、その色が初めて出てくる面をクリアしたら置ける（自分が戦ったことのある敵だけを置けるように）。
##   初めて出てくる面は、ステージファイルの「ふつう」の配置から数える（表を手で書くと、面の敵を入れかえたときにずれるため）。
## ・上限: はじめは 8 台。最後の面をクリアすると 12 台（本編を最後まで遊んだごほうび）。
## ・エクストラだけの色（ダークレッド）: 本編を全部クリアしても置けず、エクストラの最後の面（EX-10）をクリアしたら置ける。
##   エクストラでしか戦わない敵なので、そこまで遊んだごほうびにする。
## 進み具合は、今のセーブ（いちばん先に着いた面と、最後の面をクリアしたか）と、通しの記録（エクストラをクリアしたか）から計算する。
## もらったステージは、使えない色や台数が入っていても開ける・遊べる（制限するのは「置くこと」だけ）。

## はじめから置ける色。灰は 1 面、茶は 2 面が初登場で、何もクリアしていないと 1 色も置けなくなるため、この 2 色は最初から。
const ALWAYS_UNLOCKED: Array[String] = ["gray", "brown"]
## エクストラをクリアするまで置けない色。
const EXTRA_ONLY: Array[String] = ["darkred"]
## locked_colors で「エクストラをクリアすると使える」を表す値（面の番号の代わり）。
const EXTRA_CLEAR_STAGE: int = -1
## 使えるようになる面の呼び方。%d に面の番号が入る（例: 「5 面」）。
const STAGE_TEXT_FORMAT: String = "%d 面"
## エクストラの最後の面の呼び方。
const EXTRA_CLEAR_TEXT: String = "EX-10"
## 「全部の面をクリアした」とみなすときの、着いた面（開発用の切りかえと確認用シーンで使う。どの面よりも先）。
const EVERY_STAGE: int = 9999

## 色ごとの、初めて出てくる面（"blue": 5 など）。本編に出てこない色は入らない（その色は、全部クリアするまで置けない）。
static var _first_stages: Dictionary[String, int] = {}

## いちばん先に着いた面と、最後の面をクリアしたか。
var reached_stage: int = GameStart.FIRST_STAGE
var cleared_all: bool = false
## エクストラの最後の面まで、どれかの難易度でクリアしたか。
var extra_cleared: bool = false


func _init(stage: int = GameStart.FIRST_STAGE, all_cleared: bool = false, extra_all_cleared: bool = false) -> void:
	reached_stage = stage
	cleared_all = all_cleared
	extra_cleared = extra_all_cleared


## セーブ（path のファイル）と通しの記録（record_path のファイル）から作る。
static func from_save(path: String, record_path: String = RunRecord.DEFAULT_PATH) -> StageMakerUnlocks:
	var save: SaveData = SaveData.new(path)
	save.read()
	return StageMakerUnlocks.new(save.reached_stage, save.cleared_all, CourseStages.is_extra_cleared(record_path, path))


## 何でも使えるもの（開発用の切りかえと、確認用シーンのため）。
static func everything() -> StageMakerUnlocks:
	return StageMakerUnlocks.new(EVERY_STAGE, true, true)


## 色ごとの、初めて出てくる面。はじめて呼んだときに、ステージファイルを全部読んで数える。
static func first_stages() -> Dictionary[String, int]:
	if _first_stages.is_empty():
		for stage: int in range(GameStart.FIRST_STAGE, StageLoader.count_stages() + 1):
			var data: StageData = StageLoader.load_stage(StageLoader.stage_path(stage), Difficulty.Level.NORMAL)
			if data == null:
				continue
			for type: String in data.enemy_types:
				if not _first_stages.has(type):
					_first_stages[type] = stage
	return _first_stages


## type の色を置けるか。
func is_unlocked(type: String) -> bool:
	if EXTRA_ONLY.has(type):
		return extra_cleared
	if ALWAYS_UNLOCKED.has(type) or cleared_all:
		return true
	var firsts: Dictionary[String, int] = first_stages()
	# 初登場の面をクリアした ＝ その次の面に着いた。
	return firsts.has(type) and reached_stage > firsts[type]


## 「元のステージを借りる」で借りられる、いちばん先の面。着いたことのある面まで（最後の面をクリアしたら全部）。
## まだ見ていない面の地形や敵を、ステージメイクで先に見てしまわないように。
func last_borrowable_stage() -> int:
	return StageLoader.count_stages() if cleared_all else reached_stage


## 置ける敵の台数の上限。
func max_enemies() -> int:
	return StageEdit.MAX_ENEMIES_FULL if cleared_all else StageEdit.MAX_ENEMIES


## まだ使えない色と、その色が使えるようになる面（「5 面をクリアすると使えます」と出すため）。
## 本編に出てこない色は、最後の面の番号にする（全部クリアすると使えるため）。エクストラだけの色は EXTRA_CLEAR_STAGE。
func locked_colors() -> Dictionary[String, int]:
	var locked: Dictionary[String, int] = {}
	var firsts: Dictionary[String, int] = first_stages()
	for type: String in Constants.ENEMY_LABELS:
		if is_unlocked(type):
			continue
		locked[type] = EXTRA_CLEAR_STAGE if EXTRA_ONLY.has(type) else firsts.get(type, StageLoader.count_stages())
	return locked


## locked_colors の値を、画面に出す呼び方にする（例: 5 は「5 面」、EXTRA_CLEAR_STAGE は「EX-10」）。
static func unlock_text(stage: int) -> String:
	return EXTRA_CLEAR_TEXT if stage == EXTRA_CLEAR_STAGE else STAGE_TEXT_FORMAT % stage
