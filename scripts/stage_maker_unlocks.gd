class_name StageMakerUnlocks
extends RefCounted
## ステージメイクで使えるもの（敵の色と、置ける台数の上限）を、本編の進み具合から決める。
## ・色: 本編で、その色が初めて出てくる面をクリアしたら置ける（自分が戦ったことのある敵だけを置けるように）。
##   初めて出てくる面は、ステージファイルの「ふつう」の配置から数える（表を手で書くと、面の敵を入れかえたときにずれるため）。
## ・上限: はじめは 8 台。最後の面をクリアすると 12 台（本編を最後まで遊んだごほうび）。
## 進み具合は、今のセーブ（いちばん先に着いた面と、最後の面をクリアしたか）から計算する（別のファイルは作らない）。
## もらったステージは、使えない色や台数が入っていても開ける・遊べる（制限するのは「置くこと」だけ）。

## はじめから置ける色。灰は 1 面、茶は 2 面が初登場で、何もクリアしていないと 1 色も置けなくなるため、この 2 色は最初から。
const ALWAYS_UNLOCKED: Array[String] = ["gray", "brown"]
## 「全部の面をクリアした」とみなすときの、着いた面（開発用の切りかえと確認用シーンで使う。どの面よりも先）。
const EVERY_STAGE: int = 9999

## 色ごとの、初めて出てくる面（"blue": 5 など）。本編に出てこない色は入らない（その色は、全部クリアするまで置けない）。
static var _first_stages: Dictionary[String, int] = {}

## いちばん先に着いた面と、最後の面をクリアしたか。
var reached_stage: int = GameStart.FIRST_STAGE
var cleared_all: bool = false


func _init(stage: int = GameStart.FIRST_STAGE, all_cleared: bool = false) -> void:
	reached_stage = stage
	cleared_all = all_cleared


## セーブ（path のファイル）から作る。
static func from_save(path: String) -> StageMakerUnlocks:
	var save: SaveData = SaveData.new(path)
	save.read()
	return StageMakerUnlocks.new(save.reached_stage, save.cleared_all)


## 何でも使えるもの（開発用の切りかえと、確認用シーンのため）。
static func everything() -> StageMakerUnlocks:
	return StageMakerUnlocks.new(EVERY_STAGE, true)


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
## 本編に出てこない色は、最後の面の番号にする（全部クリアすると使えるため）。
func locked_colors() -> Dictionary[String, int]:
	var locked: Dictionary[String, int] = {}
	var firsts: Dictionary[String, int] = first_stages()
	for type: String in Constants.ENEMY_LABELS:
		if not is_unlocked(type):
			locked[type] = firsts.get(type, StageLoader.count_stages())
	return locked
