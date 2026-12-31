class_name MyStageSetBar
extends HBoxContainer
## ステージ集を作る画面（MyStageSetEditor）の、下のボタンの列（仕様書 8-2「ステージ集」）。選んでいる面に効く。
## 左から「2面目:」[▲上へ][▼下へ]「クリアで残機」[－] +0 [＋] [編集][外す]、右はしに [＋ 面を入れる]。
## はし（いちばん上の面・+0 など）でも、ボタンは押せるままにする（押せなくすると、キーの選択が消えるため）。
## 押したら、画面のほうが、下の行でわけを知らせる。面が1つもない間だけ、[＋ 面を入れる] のほかを押せなくする。

## [▲上へ]（step = -1）か [▼下へ]（+1）が押された。
signal move_pressed(step: int)
## クリアで残機の [－]（step = -1）か [＋]（+1）が押された。
signal bonus_pressed(step: int)
signal remove_pressed
## [編集] が押された（選んでいる面のステージを、編集画面で直す）。
signal edit_pressed
signal add_pressed
signal clear_pressed

const STAGE_FORMAT: String = "%d面目:"
const NO_STAGE_TEXT: String = ""
const UP_TEXT: String = "▲上へ"
const DOWN_TEXT: String = "▼下へ"
const BONUS_LABEL: String = "クリアで残機"
const BONUS_FORMAT: String = "+%d"
const MINUS_TEXT: String = "－"
const PLUS_TEXT: String = "＋"
const REMOVE_TEXT: String = "外す"
const ADD_TEXT: String = "＋ 面を入れる"
const STAGE_LABEL_WIDTH: float = 56.0
const MOVE_SIZE: Vector2 = Vector2(74.0, 46.0)
const STEP_SIZE: Vector2 = Vector2(46.0, 46.0)
const VALUE_WIDTH: float = 40.0
const REMOVE_SIZE: Vector2 = Vector2(60.0, 46.0)
const ADD_SIZE: Vector2 = Vector2(148.0, 46.0)
const SEPARATION: int = 6
const UP_HINT: String = "上へ＝この面を、1つ前にする"
const DOWN_HINT: String = "下へ＝この面を、1つ後ろにする"
const BONUS_HINT: String = "この面をクリアしたときに、ふえる残機"
const REMOVE_HINT: String = "外す＝この面を、ステージ集から外す（ステージは消えない）"
const ADD_HINT: String = "面を入れる＝作ったステージを、いちばん後ろに入れる"

var add_button: Button = null
## 「記録を見る」のときに、「＋ 面を入れる」のかわりに出す「記録を消す」。
var clear_button: Button = null
var _stage_label: Label = null
var _value_label: Label = null
## 選んでいる面に効くボタン（左から）。
var _stage_buttons: Array[Button] = []


func _init() -> void:
	name = "Bar"
	add_theme_constant_override(&"separation", SEPARATION)
	_stage_label = MyStageSetUi.make_caption(NO_STAGE_TEXT)
	_stage_label.custom_minimum_size.x = STAGE_LABEL_WIDTH
	add_child(_stage_label)
	_add_stage_button("UpButton", UP_TEXT, MOVE_SIZE, UP_HINT, func() -> void: move_pressed.emit(-1))
	_add_stage_button("DownButton", DOWN_TEXT, MOVE_SIZE, DOWN_HINT, func() -> void: move_pressed.emit(1))
	add_child(MyStageSetUi.make_caption(BONUS_LABEL))
	_add_stage_button("BonusMinusButton", MINUS_TEXT, STEP_SIZE, BONUS_HINT, func() -> void: bonus_pressed.emit(-1))
	_value_label = MyStageSetUi.make_label("", MyStageSetUi.NAME_FONT_SIZE, Color.WHITE)
	_value_label.name = "BonusValue"
	_value_label.custom_minimum_size.x = VALUE_WIDTH
	_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_value_label)
	_add_stage_button("BonusPlusButton", PLUS_TEXT, STEP_SIZE, BONUS_HINT, func() -> void: bonus_pressed.emit(1))
	_add_stage_button("EditButton", MyStageSetTexts.EDIT_TEXT, REMOVE_SIZE, MyStageSetTexts.EDIT_HINT,
			func() -> void: edit_pressed.emit())
	_add_stage_button("RemoveButton", REMOVE_TEXT, REMOVE_SIZE, REMOVE_HINT, func() -> void: remove_pressed.emit())
	var gap: Control = Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(gap)
	add_button = MyStageSetUi.make_button("AddButton", ADD_TEXT, ADD_SIZE)
	add_button.pressed.connect(func() -> void: add_pressed.emit())
	MyStageHint.describe(add_button, ADD_HINT)
	add_child(add_button)
	clear_button = MyStageSetUi.make_button("ClearButton", MyStageSetStats.CLEAR_TEXT, ADD_SIZE)
	clear_button.pressed.connect(func() -> void: clear_pressed.emit())
	MyStageHint.describe(clear_button, MyStageSetStats.CLEAR_HINT)
	clear_button.hide()
	add_child(clear_button)


## 選んでいる面（number は 1 から。面がなければ 0）と、その面の「クリアで残機」を出す。
func show_stage(number: int, bonus: int) -> void:
	var has_stage: bool = number > 0
	_stage_label.text = STAGE_FORMAT % number if has_stage else NO_STAGE_TEXT
	_value_label.text = BONUS_FORMAT % bonus if has_stage else ""
	for button: Button in _stage_buttons:
		button.disabled = not has_stage
		# 押せないときは、キーの選択が止まらないようにする。
		button.focus_mode = Control.FOCUS_ALL if has_stage else Control.FOCUS_NONE


## キーで選べるボタン（左から）。
func buttons() -> Array[Button]:
	var pressable: Array[Button] = []
	for button: Button in _stage_buttons:
		if not button.disabled:
			pressable.append(button)
	pressable.append(right_button())
	return pressable


## 右はしのボタン（「ならべる」では「＋ 面を入れる」、「記録を見る」では「記録を消す」）。
func right_button() -> Button:
	return clear_button if clear_button.visible else add_button


func set_stats_mode(stats: bool) -> void:
	add_button.visible = not stats
	clear_button.visible = stats


func _add_stage_button(node_name: String, text: String, button_size: Vector2, hint: String, action: Callable) -> void:
	var button: Button = MyStageSetUi.make_button(node_name, text, button_size)
	button.pressed.connect(action)
	MyStageHint.describe(button, hint)
	add_child(button)
	_stage_buttons.append(button)
