class_name ResultScreen
extends Control
## リザルト画面（仕様書 4-3 の 5）。ゲームオーバーか最後の面のクリアのあとに、記録と2つのボタンを出す。
## 次にどこへ進むかは game.gd が決めるので、ここはボタンが押されたことをシグナルで知らせるだけ。

## 「やり直す」が押された。
signal retry_selected
## 「タイトルへ」が押された。
signal title_selected

const HEADING_GAME_OVER: String = "GAME OVER"
const HEADING_ALL_CLEAR: String = "ALL CLEAR"

@onready var _heading_label: Label = %HeadingLabel
@onready var _stage_value: Label = %StageValue
@onready var _kills_value: Label = %KillsValue
@onready var _misses_value: Label = %MissesValue
@onready var _play_time_value: Label = %PlayTimeValue
@onready var _total_time_value: Label = %TotalTimeValue
@onready var _retry_button: Button = %RetryButton
@onready var _title_button: Button = %TitleButton


func _ready() -> void:
	_retry_button.pressed.connect(retry_selected.emit)
	_title_button.pressed.connect(title_selected.emit)


## stats の記録を表示して、画面を出す。
func show_result(stats: GameStats) -> void:
	_heading_label.text = HEADING_ALL_CLEAR if stats.cleared_all else HEADING_GAME_OVER
	_stage_value.text = "STAGE %d" % stats.reached_stage
	_kills_value.text = "%d 台" % stats.enemies_destroyed
	_misses_value.text = "%d 回" % stats.misses
	_play_time_value.text = GameStats.format_time(stats.play_seconds)
	_total_time_value.text = GameStats.format_time(stats.total_seconds)
	show()
	# マウスを使わなくても Enter ですぐ選べるよう、「やり直す」を選んでおく。
	_retry_button.grab_focus()
