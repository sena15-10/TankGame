class_name ResultScreen
extends Control
## リザルト画面（仕様書 4-3 の 5）。ゲームオーバーか最後の面のクリアのあとに、記録と2つのボタンを出す。
## 次にどこへ進むかは game.gd が決めるので、ここはボタンが押されたことをシグナルで知らせるだけ。

## 「やり直す」が押された。
signal retry_selected
## 「タイトルへ」が押された。
signal title_selected

const HEADING_GAME_OVER: String = "GAME OVER"
## 「やり直す」のかわりの字（set_retry_text）の、左右にあけるすきま（px）。
const RETRY_TEXT_PADDING: float = 20.0
const HEADING_ALL_CLEAR: String = "ALL CLEAR"
## 作ったステージをクリアしたとき（use_for_my_stage）の、見出し・記録の名前・「やり直す」のかわりの字。
const HEADING_MY_STAGE: String = "CLEAR"
const MY_STAGE_NAME_TEXT: String = "ステージ"
const MY_STAGE_TIME_TEXT: String = "クリアタイム"
const MY_STAGE_RETRY_TEXT: String = "もう一度"
## 通しの記録を更新したときのお知らせ。
const NEW_RECORD_TEXT: String = "記録更新！"
## 「つづきから」で遊んだゲームのお知らせ（通しの記録は、「はじめから」のゲームだけ）。
const NOT_COUNTED_TEXT: String = "「つづきから」の回は、通しの記録に入りません"
## 設定の「自分と味方の弾」を「当たらない」にして遊んだゲームのお知らせ。
const PASSED_ALLIES_TEXT: String = "自分の弾が「当たらない」の回は、記録に入りません"
## スマホでアプリをはなれたときに、そこまでの分をもう記録していた回に足す文（そのあとで「当たらない」にしたとき）。
const SAVED_BEFORE_TEXT: String = "アプリをはなれたときまでの分は、記録に入っています"


## Wi-Fi の 2P のお知らせ（「やり直す」を選べるのは、ホストだけ）。
const WAIT_HOST_TEXT: String = "ホストを待っています"


## 通しの記録（称号）について、リザルト画面に出すこと。game.gd が作って渡す。
class RunInfo:
	extends RefCounted
	## 通しの記録に入れたゲームか（「はじめから」で最初の面から遊んだか）。
	var counted: bool = false
	## このゲームの称号（counted のときだけ）。
	var title_name: String = ""
	## 今までの記録を超えたか（counted のときだけ）。
	var new_record: bool = false
	## 「つづきから」のゲームで、記録に入らないことを知らせるか。
	var not_counted: bool = false
	## 自分と味方の弾を「当たらない」にして遊んだので、記録に入らないことを知らせるか。
	var passed_allies: bool = false
	## 新しくもらったメダル・星が増えたメダルのお知らせ（例: 「銀メダル★★ 獲得！」）。1 つ 1 行で出す。
	var medal_news: Array[String] = []
	## 次のメダル（Medals.next_goal）: この通しでクリアした面の数・要る面の数（0 なら次がない）・メダルの名前。
	var cleared_stages: int = 0
	var next_medal_goal: int = 0
	var next_medal_name: String = ""
	## Wi-Fi の 2P の画面か。「やり直す」を出さず、ホストを待っていることを知らせる。
	var waits_for_host: bool = false
	## Wi-Fi の相手についてのお知らせ（「ホストを待っています」など。空なら出さない）。
	var net_note: String = ""

@onready var _heading_label: Label = %HeadingLabel
@onready var _stage_value: Label = %StageValue
@onready var _kills_value: Label = %KillsValue
@onready var _misses_value: Label = %MissesValue
@onready var _play_time_value: Label = %PlayTimeValue
@onready var _total_time_value: Label = %TotalTimeValue
@onready var _rank_name: Label = %RankName
@onready var _rank_value: Label = %RankValue
@onready var _run_note_label: Label = %RunNoteLabel
@onready var _retry_button: Button = %RetryButton
@onready var _title_button: Button = %TitleButton

## タッチで遊ぶときの並べ方（ResultScreenTouch）。
var _touch: ResultScreenTouch = null
## 記録の後ろの板と、次のメダルまでの線。
var _panel: ResultPanel = null
var _medal_progress: MedalProgress = MedalProgress.new()
var _run_info: RunInfo = null
## 作ったステージで遊ぶ画面用か（use_for_my_stage）。
var _for_my_stage: bool = false
## 「やり直す」の字を、遊ぶ画面が決めたか（set_retry_text）。やり直す面がもう書いてあるので、タッチでも足さない。
var _has_retry_text: bool = false


func _ready() -> void:
	_retry_button.pressed.connect(retry_selected.emit)
	_title_button.pressed.connect(title_selected.emit)
	var content: VBoxContainer = $Content
	_panel = ResultPanel.new(content, _heading_label, $Content/Records as GridContainer)
	add_child(_panel)
	move_child(_panel, content.get_index())
	content.add_child(_medal_progress)
	content.move_child(_medal_progress, _retry_button.get_parent().get_index())
	_heading_label.add_theme_font_override(&"font", HudArt.bold())
	_touch = ResultScreenTouch.new(self)
	add_child(_touch)
	_touch.kit.touch_changed.connect(func(_is_touch: bool) -> void: _update_number())
	# この画面を出している間は、タッチのスティックやボタンを隠す（画面のボタンと重ならないように）。
	visibility_changed.connect(func() -> void: TouchControls.set_covered(self, is_visible_in_tree()))
	tree_exiting.connect(func() -> void: TouchControls.set_covered(self, false))


## 作ったステージで遊ぶ画面（MyStageGame）用にする。面は1つだけで、残機も称号もないので、ステージの名前・ミスの回数・
## クリアした回の時間だけを出す。leave_text は「タイトルへ」のかわりの字（もどる先が、作ったステージの一覧のため）。
func use_for_my_stage(leave_text: String) -> void:
	_for_my_stage = true
	($Content/Records/StageName as Label).text = MY_STAGE_NAME_TEXT
	($Content/Records/PlayTimeName as Label).text = MY_STAGE_TIME_TEXT
	for label: Control in [$Content/Records/KillsName, _kills_value, $Content/Records/TotalTimeName,
			_total_time_value] as Array[Control]:
		label.hide()
	_title_button.text = leave_text
	_touch.use_for_my_stage(MY_STAGE_RETRY_TEXT)


## 「タイトルへ」のかわりの字にする（ステージ集で遊ぶ画面 StageSetGame は、もどる先がステージ集の画面のため）。
func set_leave_text(leave_text: String) -> void:
	_title_button.text = leave_text


## 「やり直す」のかわりの字にする（StageSetGame は、どの面からやり直すかをボタンに書く）。
func set_retry_text(retry_text: String) -> void:
	_has_retry_text = true
	_touch.set_retry_text(retry_text)
	# 長い字（「3面目からやり直す」）でも、字がボタンのふちに付かない幅にする。
	var width: float = _retry_button.get_theme_font(&"font").get_string_size(retry_text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			_retry_button.get_theme_font_size(&"font_size")).x
	_retry_button.custom_minimum_size.x = maxf(_retry_button.custom_minimum_size.x, width + RETRY_TEXT_PADDING * 2.0)


## stats の記録を表示して、画面を出す。run_info が無い（確認用シーンなど）ときは、称号の行を出さない。
## stage_label は、たどり着いた面の呼び方（エクストラなら「EX-3」。空なら「STAGE 23」のように出す）。
## retry_from は、「やり直す」で始める面の呼び方（タッチのときだけ、ボタンに書く。空なら書かない）。
func show_result(stats: GameStats, run_info: RunInfo = null, stage_label: String = "", retry_from: String = "") -> void:
	_heading_label.text = HEADING_ALL_CLEAR if stats.cleared_all else HEADING_GAME_OVER
	if _for_my_stage:
		_heading_label.text = HEADING_MY_STAGE
	_stage_value.text = stage_label if not stage_label.is_empty() else "STAGE %d" % stats.reached_stage
	_panel.cleared = stats.cleared_all or _for_my_stage
	_update_number()
	_kills_value.text = "%d 台" % stats.enemies_destroyed
	_misses_value.text = "%d 回" % stats.misses
	_play_time_value.text = GameStats.format_time(stats.play_seconds)
	_total_time_value.text = GameStats.format_time(stats.total_seconds)
	_show_run_info(run_info)
	_touch.set_retry_from("" if _for_my_stage or _has_retry_text else retry_from)
	show()
	# マウスを使わなくても Enter ですぐ選べるよう、「やり直す」を選んでおく。
	var waits_for_host: bool = run_info != null and run_info.waits_for_host
	_retry_button.visible = not waits_for_host
	(_title_button if waits_for_host else _retry_button).grab_focus()
	# 戦っていた指で、そのままボタンを押さないよう、タッチでは少しの間は押せなくする。
	_touch.kit.lock()


## PC では、着いた面の番号を、記録の左に大きく出す（同じ番号を2回書かないよう、記録の行は隠す）。
## 番号のない面（作ったステージ）と、ボタンが大きくて場所のないタッチでは、記録の行に書く。
func _update_number() -> void:
	var number: PackedStringArray = HudArt.split_label(_stage_value.text)
	if _touch.kit.is_touch():
		number = PackedStringArray()
	_panel.number = number
	_stage_value.visible = number.is_empty()
	($Content/Records/StageName as Label).visible = number.is_empty()
	($Content/Records as Control).size_flags_horizontal = SIZE_SHRINK_CENTER if number.is_empty() else SIZE_SHRINK_END
	_panel.queue_redraw()


## 出している間に、Wi-Fi の相手についてのお知らせを変える（show_result に run_info を渡したときだけ）。
func set_net_note(text: String) -> void:
	_run_info.net_note = text
	_show_run_info(_run_info)


func _show_run_info(run_info: RunInfo) -> void:
	_run_info = run_info
	var counted: bool = run_info != null and run_info.counted
	_rank_name.visible = counted
	_rank_value.visible = counted
	_rank_value.text = run_info.title_name if counted else ""
	var lines: PackedStringArray = []
	if counted and run_info.new_record:
		lines.append(NEW_RECORD_TEXT)
	elif run_info != null and run_info.not_counted:
		lines.append(NOT_COUNTED_TEXT)
	elif run_info != null and run_info.passed_allies:
		lines.append(PASSED_ALLIES_TEXT)
		# スマホでアプリを離れたときにもう記録した分があれば、それは残っていることを知らせる。
		if run_info.new_record or not run_info.medal_news.is_empty():
			lines.append(SAVED_BEFORE_TEXT)
	if run_info != null and not run_info.net_note.is_empty():
		lines.append(run_info.net_note)
	if run_info != null:
		lines.append_array(run_info.medal_news)
	var note: String = "\n".join(lines)
	_run_note_label.text = note
	_run_note_label.visible = not note.is_empty()
	# タッチでは、メダルのお知らせを、メダルの絵といっしょに出しなおす。
	var medal_news: Array[String] = []
	if run_info != null:
		medal_news = run_info.medal_news
	_touch.set_medal_news(medal_news)
	if run_info == null:
		_medal_progress.hide()
	else:
		_medal_progress.show_goal(run_info.cleared_stages, run_info.next_medal_goal, run_info.next_medal_name)
