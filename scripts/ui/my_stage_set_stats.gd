class_name MyStageSetStats
extends HBoxContainer
## ステージ集を作る画面（MyStageSetEditor）の「ならべる／記録を見る」の切りかえと、遊んだ記録の字
## （仕様書 8-2「ステージ集」の「遊んだ記録」）。
## 「記録を見る」にすると、面の行の2行目が「11回 遊んで、7回 やられた（64%）」に変わる。
## ・数は、そのパソコンで、そのステージ集を遊んだ分だけ（StageSetRecord）
## ・遊んだ回数が少ないうちは、割合がかたよるので、% を出さない（PERCENT_MIN_TRIES 回から出す）
## ・いちばんやられた面 1つだけに印を付け、知らせの行に、残機をふやす所のおすすめを出す

## 切りかえた（shows_stats は「記録を見る」か）。
signal mode_changed(shows_stats: bool)

const MODE_TEXTS: Array[String] = ["ならべる", "記録を見る"]
const MODE_HINTS: Array[String] = ["ならべる＝面の順番と残機を決める", "記録を見る＝面ごとに、何回やられたかを見る"]
const MODE_SIZE: Vector2 = Vector2(170.0, 44.0)
const CAPTION: String = "遊んだ記録（このパソコンで、このステージ集を遊んだ分だけ）"
const NO_TRY_TEXT: String = "まだ遊んでいません"
const COUNT_FORMAT: String = "%d回 遊んで、%d回 やられた"
const PERCENT_FORMAT: String = "（%d%%）"
const WORST_MARK: String = " ← いちばんやられた面"
## % と「いちばんやられた面」の印を出し始める、遊んだ回数。
const PERCENT_MIN_TRIES: int = 5
const HINT_BONUS_FORMAT: String = "残機をふやすなら、%d面目の「クリアで残機」がおすすめ"
const HINT_START_TEXT: String = "残機をふやすなら、「最初の残機」がおすすめ"
const CLEAR_TEXT: String = "記録を消す"
const CLEAR_HINT: String = "記録を消す＝遊んだ回数とやられた回数を、0 にもどす"
const CLEAR_TITLE: String = "記録を消しますか？"
const CLEAR_NOTE: String = "消えるのは回数だけです。着いた面は残ります"
const CLEAR_ONE_FORMAT: String = "%d面目の記録だけ消す"
const CLEAR_ALL_TEXT: String = "全部の面の記録を消す"
const CLEARED_ONE_FORMAT: String = "%d面目の記録を消しました"
const CLEARED_ALL_NOTICE: String = "全部の面の記録を消しました"

var _buttons: Array[Button] = []


func _init() -> void:
	name = "Modes"
	add_theme_constant_override(&"separation", MyStageSetBar.SEPARATION)
	var group: ButtonGroup = ButtonGroup.new()
	for index: int in MODE_TEXTS.size():
		var button: Button = MyStageSetUi.make_button("Mode%d" % index, MODE_TEXTS[index], MODE_SIZE)
		button.toggle_mode = true
		button.button_group = group
		button.toggled.connect(_on_toggled.bind(index))
		# キーで選んだら、Enter を押さなくても、すぐ切りかえる（一覧の「ステージ／ステージ集」と同じ）。
		button.focus_entered.connect(func() -> void: button.button_pressed = true)
		MyStageHint.describe(button, MODE_HINTS[index])
		add_child(button)
		_buttons.append(button)
	set_mode(false)


func shows_stats() -> bool:
	return _buttons[1].button_pressed


## 切りかえを、知らせ（mode_changed）なしで合わせる。
func set_mode(stats: bool) -> void:
	_buttons[1 if stats else 0].set_pressed_no_signal(true)
	_buttons[0 if stats else 1].set_pressed_no_signal(false)
	_update_marks()


func buttons() -> Array[Button]:
	return _buttons


## 面の行の2行目。is_worst なら、後ろに印を付ける。
static func detail(tries: int, losses: int, is_worst: bool) -> String:
	if tries <= 0:
		return NO_TRY_TEXT
	var text: String = COUNT_FORMAT % [tries, mini(losses, tries)]
	if tries >= PERCENT_MIN_TRIES:
		text += PERCENT_FORMAT % roundi(100.0 * mini(losses, tries) / tries)
	return text + (WORST_MARK if is_worst else "")


## いちばんやられた面（0 から。なければ -1）。PERCENT_MIN_TRIES 回以上遊んで、1回以上やられた面のうち、
## やられた割合がいちばん高い面。同じなら前の面。
static func worst_index(stage_set: StageSet, record: StageSetRecord, set_file: String) -> int:
	var worst: int = -1
	var worst_rate: float = 0.0
	for index: int in stage_set.stage_count():
		var tries: int = record.tries(set_file, stage_set.stage_files[index])
		var losses: int = mini(record.losses(set_file, stage_set.stage_files[index]), tries)
		if tries < PERCENT_MIN_TRIES or losses <= 0:
			continue
		var rate: float = float(losses) / tries
		if rate > worst_rate:
			worst = index
			worst_rate = rate
	return worst


## 知らせの行に出す、残機をふやす所のおすすめ。いちばんやられた面がなければ空。
## その面の前の面の「クリアで残機」をすすめる（1面目なら、「最初の残機」）。
static func hint(worst: int) -> String:
	if worst < 0:
		return ""
	return HINT_START_TEXT if worst == 0 else HINT_BONUS_FORMAT % worst


## 「記録を消す」の窓を出す。number は選んでいる面（1 から。面がなければ 0）、stage_file はそのファイル。
## 消したら done を、知らせの文つきで呼ぶ。
static func ask_clear(choice: MyChoiceDialog, record: StageSetRecord, set_file: String, number: int, stage_file: String,
		done: Callable) -> void:
	var choices: Array[String] = [CLEAR_ALL_TEXT]
	if number > 0:
		choices.push_front(CLEAR_ONE_FORMAT % number)
	choice.ask(CLEAR_TITLE, CLEAR_NOTE, choices, choices.size(), func(index: int) -> void:
		var one: bool = number > 0 and index == 0
		record.clear_counts(set_file, stage_file if one else "")
		done.call(CLEARED_ONE_FORMAT % number if one else CLEARED_ALL_NOTICE))


func _on_toggled(pressed: bool, index: int) -> void:
	_update_marks()
	if pressed:
		mode_changed.emit(index == 1)


func _update_marks() -> void:
	for index: int in _buttons.size():
		_buttons[index].text = (MyStageSetsHost.TAB_MARK if _buttons[index].button_pressed else "") + MODE_TEXTS[index]
