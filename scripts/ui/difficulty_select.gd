class_name DifficultySelect
extends Control
## 難易度をえらぶ画面（仕様書 4-3 の 1・4-5）。タイトル画面の「はじめから」と「面をえらぶ（テスト用）」のあとに、
## タイトル画面の上に重ねて出す。難易度のボタンは Difficulty.LABELS の順（やさしい・ふつう・むずかしい）に作る
## （難易度の名前を、difficulty.gd の1か所だけに書いておくため）。
## 選んだ難易度はシグナルで知らせるだけにして、何面からどう始めるかはタイトル画面が決める。

## 難易度が選ばれた（画面はもう閉じてある）。
signal difficulty_selected(level: Difficulty.Level)
## 「もどる」か Esc で、選ばずに閉じた。
signal cancelled

## 難易度のボタンの大きさ（px）と文字の大きさ。タイトル画面の4つのボタンにそろえる。
const LEVEL_BUTTON_SIZE: Vector2 = Vector2(240.0, 46.0)
const LEVEL_BUTTON_FONT_SIZE: int = 22
## ボタンのノード名の後ろにつける言葉（例: ふつうは NormalButton）。
const BUTTON_NAME_SUFFIX: String = "Button"
## タッチで遊ぶときのボタンの大きさ・文字の大きさ・すきま（指で押しやすく、となりを押しにくい。仕様書 4-1）。
const TOUCH_BUTTON_SIZE: Vector2 = Vector2(420.0, 76.0)
const TOUCH_FONT_SIZE: int = 30
const TOUCH_SEPARATION: int = 22
## タッチのとき、前に選んだ難易度のボタンに書くひとこと（キーで選ぶ印がないので、どれを選んだかを字でも見せる）。
const PREVIOUS_NOTE: String = "前回"

## 一度でも難易度を選んだか（選ぶ前から「前回」と出さないように）。
static var _chosen: bool = false

## 難易度 → そのボタン。
var _level_buttons: Dictionary[Difficulty.Level, Button] = {}
var _touch_kit: TouchMenuKit = null
## 難易度を決めた知らせを出しているさいちゅうか（タイトルが、画面がふさがるまで出しなおすときに、印を変えないため）。
var _deciding: bool = false

@onready var _level_list: VBoxContainer = %LevelList
@onready var _back_button: Button = %BackButton


func _ready() -> void:
	var focus_order: Array[Control] = []
	for level: Difficulty.Level in Difficulty.LABELS:
		var button: Button = Button.new()
		button.name = Difficulty.KEYS[level].to_pascal_case() + BUTTON_NAME_SUFFIX
		button.text = Difficulty.LABELS[level]
		button.custom_minimum_size = LEVEL_BUTTON_SIZE
		button.add_theme_font_size_override("font_size", LEVEL_BUTTON_FONT_SIZE)
		button.pressed.connect(_on_level_button_pressed.bind(level))
		_level_list.add_child(button)
		_level_buttons[level] = button
		focus_order.append(button)
	focus_order.append(_back_button)
	_back_button.pressed.connect(_cancel)
	# 後ろのタイトル画面のボタンへ選択が移らないよう、選択をこの画面の中で回す。
	_link_focus(focus_order)
	_touch_kit = TouchMenuKit.new(self, _cancel, $Content)
	_touch_kit.look.hide_in_touch([_back_button, $Content/HintLabel] as Array[CanvasItem])
	var buttons: Array[Button] = []
	buttons.assign(_level_buttons.values())
	_touch_kit.look.enlarge(buttons, TOUCH_BUTTON_SIZE, TOUCH_FONT_SIZE)
	_touch_kit.look.spread(_level_list, TOUCH_SEPARATION)
	add_child(_touch_kit)


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_ESCAPE:
		# 先に「使い終わった」にしておく。同じ Esc が、ほかの画面で使われないように。
		get_viewport().set_input_as_handled()
		_cancel()


## 画面を出し、level のボタンを選んだ状態にする（前に選んだ難易度なら、Enter だけで同じ難易度で始められる）。
## 知らない難易度のときは、ふつうを選んでおく。
func open(level: Difficulty.Level) -> void:
	show()
	var button: Button = _level_buttons.get(level, _level_buttons[Difficulty.DEFAULT_LEVEL])
	button.grab_focus()
	if _deciding:
		return
	_touch_kit.look.clear_marks()
	if _chosen:
		_touch_kit.look.mark(button, PREVIOUS_NOTE)


func _on_level_button_pressed(level: Difficulty.Level) -> void:
	_chosen = true
	hide()
	_deciding = true
	difficulty_selected.emit(level)
	_deciding = false


func _cancel() -> void:
	hide()
	cancelled.emit()


## controls を上から順に、上下（と Tab）で次・前へ移るようにつなぐ。端まで行ったら反対の端へ戻る。
## 左右は、その場にとどまるようにする（何もつながないと、左右にある後ろの画面のボタンへ移ってしまうため）。
static func _link_focus(controls: Array[Control]) -> void:
	var count: int = controls.size()
	for i: int in count:
		var current: Control = controls[i]
		var next_path: NodePath = current.get_path_to(controls[(i + 1) % count])
		var previous_path: NodePath = current.get_path_to(controls[(i + count - 1) % count])
		current.focus_neighbor_bottom = next_path
		current.focus_neighbor_top = previous_path
		current.focus_next = next_path
		current.focus_previous = previous_path
		current.focus_neighbor_left = ^"."
		current.focus_neighbor_right = ^"."
