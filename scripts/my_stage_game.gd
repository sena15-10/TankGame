class_name MyStageGame
extends "res://scripts/game.gd"
## ステージメイクで作ったステージを、はじめから終わりまで遊ぶ画面（仕様書 8-2「作ったステージで遊ぶ」）。
## 作ったステージの一覧（MyStages）の「遊ぶ」から来る。遊ぶファイルは GameStart.my_stage_path。
## 本編と同じ流れ（開始表示・一時停止・CLEAR・MISS・リザルト）と BGM を使い、ちがう所だけを、ここで変える:
## ・面は1つだけ。クリアしたら、ステージの名前・ミスの回数・クリアした回の時間をリザルトに出す
## ・残機はない。ミスしたら、倒した敵も元にもどして、何度でもはじめから挑む
## ・敵は置いたとおりで、人数に合わせて足さない。強さは、編集画面のテストプレイと同じ「ふつう」
## ・セーブ・称号・メダルには残さない（GameStart.Mode.MY_STAGE）
## ・やめたときと、リザルトの「ステージ一覧へ」では、タイトルに出す一覧へもどる
## シーン（scenes/my_stage_game.tscn）は main.tscn と同じ中身で、スクリプトだけがちがう。

const CLEAR_TEXT: String = "CLEAR"
## 読めなかったときに出す文（一覧を出したあとで、ファイルが消されたときなど）。
const UNREADABLE_TEXT: String = "ステージを読めませんでした"
## 一時停止とリザルトの「タイトルへ」のかわりの字と、タッチで1回押したときの字。
const LEAVE_TEXT: String = "ステージ一覧へ"
const LEAVE_ARMED_TEXT: String = "もう一度押すと一覧へ"
## 真ん中の大きな文字を、どこまで横に広げてよいか（px）。画面のはしに付かないよう、少しあける。
const MESSAGE_MAX_WIDTH: float = 780.0

var _stage_name: String = ""

## 真ん中の大きな文字の、ふだんの大きさ。
@onready var _message_font_size: int = _message_label.get_theme_font_size(&"font_size")


func _ready() -> void:
	_result_screen.use_for_my_stage(LEAVE_TEXT)
	_pause_menu.set_leave_text(LEAVE_TEXT, LEAVE_ARMED_TEXT)
	super()


func _count_stages() -> int:
	return 1


func _load_stage(_number: int) -> StageData:
	var parsed: CustomStageFile.Parsed = CustomStageStore.new().read(GameStart.my_stage_path)
	_stage_name = parsed.stage_name
	# 敵のいないステージはクリアできないので、始めない（一覧でも「遊ぶ」を押せなくしてある）。
	if not parsed.error.is_empty() or not StageEditProblem.for_play(parsed.data).is_empty():
		return null
	return StageEdit.make_play_data(parsed.data)


func _stage_label(_number: int) -> String:
	return _stage_name


func _has_lives() -> bool:
	return false


func _game_difficulty() -> Difficulty.Level:
	return Difficulty.DEFAULT_LEVEL


func _players_for_enemies(_number: int) -> int:
	return GameStart.MIN_PLAYERS


## ミスのやり直しでも、倒した敵を元にもどす（残機がないので、少しずつ減らして必ず勝ててしまわないように）。
## 時間も、そのたびに測り直す（リザルトに、クリアした回の時間を出すため）。
func _start_stage(stage_number: int, _keep_defeated: bool = false) -> void:
	_stats.play_seconds = 0.0
	super(stage_number)


## 本編の面ではないので、ヒントと「NEW!」は出さない。
func _show_intro(_keep_defeated: bool) -> void:
	_stage_intro.show_enemies(_stage_data)


## ステージの名前は20文字まで付けられるので、画面に入らない長さなら、入る大きさまで文字を小さくする。
func _show_message(message: String, hint: String) -> void:
	super(message, hint)
	var width: float = _message_label.get_theme_font(&"font").get_string_size(
			message, HORIZONTAL_ALIGNMENT_LEFT, -1, _message_font_size).x
	var fit: float = minf(MESSAGE_MAX_WIDTH / maxf(width, 1.0), 1.0)
	_message_label.add_theme_font_size_override(&"font_size", floori(_message_font_size * fit))


## 面は1つだけなので「ALL CLEAR」とは出さない。残機がないので、もう1つの終わり方は、ファイルを読めなかったときだけ。
func _finish_game(end_phase: Phase, _message: String) -> void:
	super(end_phase, CLEAR_TEXT if end_phase == Phase.ALL_CLEAR else UNREADABLE_TEXT)


## 読めなかったときは、見せる記録がないので、リザルトは出さずに一覧へもどる。
func _show_result() -> void:
	if _phase == Phase.ALL_CLEAR:
		super()
	else:
		_on_title_selected()


func _on_title_selected() -> void:
	GameStart.opens_my_stages = true
	super()
