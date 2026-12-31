class_name StageSetGame
extends "res://scripts/game.gd"
## ステージ集（作ったステージを順番に並べたもの）を、本編のように続けて遊ぶ画面（仕様書 8-2「ステージ集」）。
## 遊ぶステージ集のファイルは GameStart.stage_set_path、始める面は GameStart.stage_number。
## 本編と同じ流れ（開始表示・一時停止・CLEAR・MISS・GAME OVER・リザルト）を使い、ちがう所だけを、ここで変える:
## ・面は、ステージ集に並べた順。面の呼び方は「STAGE 3」で、開始表示に、そのステージの名前も出す
## ・残機は、ステージ集で決めた数から始まり、面ごとに決めた数だけ、クリアで増える（StageSetLives）
## ・ミスのやり直しは本編と同じ（倒した敵は出てこない）。残機が 0 で GAME OVER
## ・敵は置いたとおりで、人数に合わせて足さない。強さは、いつも「ふつう」（作ったステージを1つ遊ぶときと同じ）
## ・本編のセーブ・称号・メダルには残さない。いちばん先まで着いた面と、面ごとの遊んだ回数・やられた回数を、
##   ステージ集の記録（StageSetRecord）に残す。回数は、面が CLEAR か MISS で終わるたびに足す（途中でやめた回は数えない）
## ・本編のセーブ・称号・メダルには残さないが、最後の面までクリアしたことは、ステージ集の記録に残す
## ・GAME OVER のリザルトの左のボタンは、着いた面からやり直す（残機は最初の数にもどる）。1面目からは、ステージ集の画面で選ぶ
## ・やめたときと、リザルトの「ステージ集へ」では、タイトルに出すステージ集の画面へもどる
## シーン（scenes/stage_set_game.tscn）は main.tscn と同じ中身で、スクリプトだけがちがう。

const LEAVE_TEXT: String = "ステージ集へ"
const LEAVE_ARMED_TEXT: String = "もう一度押すとステージ集へ"
## リザルトの左のボタンの字。GAME OVER のあとは、着いた面（%d に面の番号）から。全部クリアしたあとは、1面目から。
## 面の呼び方は、ステージ集の画面と同じ「3面目」（遊んでいる間の画面は、本編と同じ「STAGE 3」）。
const RETRY_FROM_TEXT: String = "%d面目からやり直す"
const RETRY_FIRST_TEXT: String = "はじめから"
## 読めなかったときに出す文（ステージ集や、中のステージのファイルが消されたときなど）。
const UNREADABLE_TEXT: String = "ステージを読めませんでした"
const STAGE_LABEL: String = "STAGE %d"

## 作ったステージのフォルダと、ステージ集の記録のファイル。確認用シーンでは、本物にさわらないよう別の場所にする。
var stage_folder: String = CustomStageStore.DEFAULT_FOLDER
var set_record_path: String = StageSetRecord.DEFAULT_PATH

var _stage_set: StageSet = null
## いまの面の、ステージの名前（開始表示に出す）。
var _stage_name: String = ""
## ファイルを読めなくて終わったか（リザルトを出さずに、ステージ集の画面へもどる）。
var _unreadable: bool = false


func _ready() -> void:
	_stage_set = StageSetStore.new().read(GameStart.stage_set_path).stage_set
	if _stage_set == null:
		_stage_set = StageSet.new()
	_lives = StageSetLives.new(_stage_set)
	_result_screen.set_leave_text(LEAVE_TEXT)
	_pause_menu.set_leave_text(LEAVE_TEXT, LEAVE_ARMED_TEXT)
	super()


func _count_stages() -> int:
	return _stage_set.stage_count()


func _load_stage(number: int) -> StageData:
	_stage_name = ""
	if number < 1 or number > _stage_set.stage_count():
		_unreadable = true
		return null
	var path: String = stage_folder.path_join(_stage_set.stage_files[number - 1])
	var parsed: CustomStageFile.Parsed = CustomStageStore.new(stage_folder).read(path)
	# 敵のいないステージはクリアできないので、始めない（ステージ集の画面でも、遊べなくしてある）。
	if not parsed.error.is_empty() or not StageEditProblem.for_play(parsed.data).is_empty():
		_unreadable = true
		return null
	_stage_name = parsed.stage_name
	return StageEdit.make_play_data(parsed.data)


func _stage_label(number: int) -> String:
	return STAGE_LABEL % number


func _game_difficulty() -> Difficulty.Level:
	return Difficulty.DEFAULT_LEVEL


func _players_for_enemies(_number: int) -> int:
	return GameStart.MIN_PLAYERS


## 新しい面に着いたら、ステージ集の記録に残す（ミスのやり直しでは、同じ面なので書かない）。
func _start_stage(stage_number: int, keep_defeated: bool = false) -> void:
	if not keep_defeated:
		_record().record_reached(GameStart.stage_set_path.get_file(), stage_number)
	super(stage_number, keep_defeated)


## 面をクリアした回を、遊んだ回数に足す。
func _celebrate_clear() -> void:
	_record_try(false)
	super()


## やられた回を、遊んだ回数とやられた回数に足す（ミスが決まったときだけ。クリアのあとの流れ弾などは数えない）。
func _on_player_destroyed() -> void:
	if _phase == Phase.PLAYING:
		_record_try(true)
	super()


func _record_try(lost: bool) -> void:
	if _stage_number >= 1 and _stage_number <= _stage_set.stage_count():
		_record().record_try(GameStart.stage_set_path.get_file(), _stage_set.stage_files[_stage_number - 1], lost)


## 本編の面ではないので、ヒントと「NEW!」は出さない。かわりに、ヒントの所に、そのステージの名前を出す。
func _show_intro(_keep_defeated: bool) -> void:
	_stage_intro.show_enemies(_stage_data, _stage_name)
	_touch_hud.show_stage_lives(_lives.count)


## 本編のセーブには書かない（着いた面は、_start_stage でステージ集の記録に残してある）。
func _save_progress(_stage: int) -> void:
	pass


## 最後の面までクリアしたことは、本編のセーブではなく、ステージ集の記録に残す（ステージ集の一覧に「全部クリア！」と出す）。
func _save_all_clear() -> void:
	_record().set_cleared(GameStart.stage_set_path.get_file(), true)


func _finish_game(end_phase: Phase, message: String) -> void:
	super(end_phase, UNREADABLE_TEXT if _unreadable else message)


## リザルトの左のボタンで、どの面から始め直すかを決めてから出す。読めなかったときは、見せる記録がないので、
## リザルトは出さずにステージ集の画面へもどる。
func _show_result() -> void:
	if _unreadable:
		_on_title_selected()
		return
	var from_first: bool = _stats.cleared_all
	GameStart.stage_number = GameStart.FIRST_STAGE if from_first else _stats.reached_stage
	_result_screen.set_retry_text(RETRY_FIRST_TEXT if from_first else RETRY_FROM_TEXT % _stats.reached_stage)
	super()


func _on_title_selected() -> void:
	GameStart.opens_stage_sets = true
	super()


func _record() -> StageSetRecord:
	return StageSetRecord.new(set_record_path)
