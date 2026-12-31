class_name StageSetCheck
extends RefCounted
## ステージ集を、いまある作ったステージと照らし合わせて調べる（仕様書 8-2「ステージ集」）。
## ステージ集はファイル名しか持たないので、遊べるか・何人で遊べるか・面の絵や名前は、ここで調べる。
## 画面（一覧・作る画面）が、何度も同じフォルダを読まなくてすむよう、ステージは先に1回だけ読んで渡す（index_stages）。

## 遊べないわけ。%d は面の番号（1 から）。
const NO_STAGES: String = "面がまだありません"
const MISSING_FORMAT: String = "%d面目が見つかりません"
const BROKEN_FORMAT: String = "%d面目が読めません"
const NOT_PLAYABLE_FORMAT: String = "%d面目は、まだ遊べません"


## フォルダ folder の作ったステージを読んで、ファイル名で引けるようにする。
static func index_stages(folder: String) -> Dictionary[String, CustomStageStore.Entry]:
	var stages: Dictionary[String, CustomStageStore.Entry] = {}
	for entry: CustomStageStore.Entry in CustomStageStore.new(folder).list():
		stages[entry.file_name] = entry
	return stages


## 面 index（0 から）が遊べないわけ。遊べるなら空。
static func stage_problem(stage_set: StageSet, index: int, stages: Dictionary[String, CustomStageStore.Entry]) -> String:
	var entry: CustomStageStore.Entry = stages.get(stage_set.stage_files[index])
	if entry == null:
		return MISSING_FORMAT % (index + 1)
	if not entry.error.is_empty():
		return BROKEN_FORMAT % (index + 1)
	if not StageEditProblem.for_play(entry.data).is_empty():
		return NOT_PLAYABLE_FORMAT % (index + 1)
	return ""


## ステージ集が遊べないわけ（面の順に見て、最初に見つけた1つ）。遊べるなら空。
static func problem(stage_set: StageSet, stages: Dictionary[String, CustomStageStore.Entry]) -> String:
	if stage_set.stage_count() == 0:
		return NO_STAGES
	for index: int in stage_set.stage_count():
		var found: String = stage_problem(stage_set, index, stages)
		if not found.is_empty():
			return found
	return ""


## 何人まで遊べるか（入っている全部の面の、スタート位置の数のいちばん少ない数）。遊べないステージ集では 1。
static func max_players(stage_set: StageSet, stages: Dictionary[String, CustomStageStore.Entry]) -> int:
	if not problem(stage_set, stages).is_empty():
		return GameStart.MIN_PLAYERS
	var players: int = GameStart.MAX_PLAYERS
	for file_name: String in stage_set.stage_files:
		players = mini(players, StageEditProblem.start_count(stages[file_name].data))
	return maxi(players, GameStart.MIN_PLAYERS)


## 1回もミスしないで来たとき、面 index（0 から）を始める残機（最初の残機に、前の面までの増える残機を足す。最大で止まる）。
static func lives_before(stage_set: StageSet, index: int) -> int:
	var lives: int = stage_set.start_lives
	for before: int in mini(index, stage_set.stage_count()):
		lives = mini(lives + stage_set.bonuses[before], Lives.MAX_COUNT)
	return lives
