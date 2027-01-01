class_name RideSelect
extends Control
## スペシャルモードで、乗る色と相手をえらぶ画面。タイトル画面の「スペシャル」のあとに、タイトル画面の上に重ねて出す。
## 1つの画面の中で段に分ける: まず乗る色（15色）、次に性能と敵の強さ（RideTuneScreen）、さいごに相手（50面にいどむ／ランダムな敵）。
## 乗れる色は、ステージメイクで置ける色と同じ決まり（StageMakerUnlocks）。まだ乗れない色も並べて、
## 選ぶと「◯ 面をクリアすると乗れます」と出す（先の楽しみが分かるように）。
## 選んだ結果はシグナルで知らせるだけにして、難易度えらびとゲームの開始はタイトル画面が決める。

## 色と相手が選ばれた（画面はもう閉じてある）。random_enemies が true なら「ランダムな敵」。
signal ride_selected(type: String, random_enemies: bool)
## 色の段で「もどる」か Esc を押して、選ばずに閉じた。
signal cancelled

enum Step {
	COLOR,  ## 乗る色をえらぶ段。
	TUNE,  ## 性能と敵の強さを決める段（RideTuneScreen が上に出る）。
	OPPONENT,  ## 相手をえらぶ段。
}

const COLOR_HEADING: String = "戦車の性能をえらぶ"
const OPPONENT_HEADING: String = "相手をえらぶ"
## 色のボタンのノード名。%s に色の名前が入る（例: 黄は RideButton_yellow）。
const COLOR_BUTTON_NAME: String = "RideButton_%s"
## 色の説明。%s に色の名前が入る。
const DETAIL_FORMAT: String = "%sの性能をもとにする"
const DETAIL_NEXT: String = "　（次の画面で、好きなように変えられます）"
const DETAIL_FAN: String = " ・ 3方向に撃つ"
const DETAIL_SMART_AIM: String = " ・ エイム線つき"
## まだ乗れない色の説明。%s に色の名前と、乗れるようになる面の呼び方（例: 5 面）が入る。
const LOCKED_FORMAT: String = "%s：%sをクリアすると選べます"
## 相手の説明（カードの説明は、この文を切れ目で改行したもの）。
const RANDOM_DETAIL: String = "50面の地形と敵の位置はそのままで、敵の色だけをくじで決めます"
const STAGES_DETAIL: String = "本編の50面を、決めた性能で1面から戦います"
const DETAIL_COLOR: Color = Color(1.0, 1.0, 1.0)
const LOCKED_DETAIL_COLOR: Color = Color(1.0, 0.82, 0.32)
## 説明の板（TuneBackdrop が描く）と、性能の棒の場所。
const NOTE_RECT: Rect2 = Rect2(16.0, 452.0, 800.0, 50.0)
const STRIP_POSITION: Vector2 = Vector2(16.0, 336.0)

## セーブと通しの記録のファイル（乗れる色を決める）。確認用シーンでは、別のファイルにする。
var save_path: String = SaveData.DEFAULT_PATH
var record_path: String = RunRecord.DEFAULT_PATH

var _step: Step = Step.COLOR
## 色の段で選んだ色。相手の段から「もどる」で戻ったときも、この色のボタンを選んでおく。
var _type: String = ""
var _unlocks: StageMakerUnlocks = null
## 色の名前 → そのボタン。
var _color_buttons: Dictionary[String, RidePickCard] = {}
## open で渡された、前に決めた色（いまも乗れるときだけ）。タッチのとき、その色のマスに「前回」と出す。
var _previous_type: String = ""
## タッチで遊ぶときの並べ方（大きな色のマス・性能の欄・相手のカード）。PC の並べ方は、このシーンのまま。
var _touch: RideSelectTouch = null
## PC の画面の地・見出し・段の印と、選んでいる色の性能の棒。
var _backdrop: TuneBackdrop = TuneBackdrop.new()
var _strip: RideStatsStrip = RideStatsStrip.new()
var _tune: RideTuneScreen = RideTuneScreen.new()

@onready var _content: Control = $Content
@onready var _heading_label: Label = %HeadingLabel
@onready var _color_grid: GridContainer = %ColorGrid
@onready var _opponent_list: HBoxContainer = %OpponentList
@onready var _stages_button: Button = %StagesButton
@onready var _random_button: Button = %RandomButton
@onready var _detail_label: Label = %DetailLabel
@onready var _back_button: Button = %BackButton


func _ready() -> void:
	_backdrop.note_rect = NOTE_RECT
	_backdrop.header_left = NOTE_RECT.position.x
	_content.add_child(_backdrop)
	_content.move_child(_backdrop, 0)
	_strip.position = STRIP_POSITION
	_content.add_child(_strip)
	for type: String in Constants.ENEMY_ORDER:
		if RideTank.can_ride(type):
			_add_color_button(type)
	_stages_button.pressed.connect(_on_opponent_pressed.bind(false))
	_random_button.pressed.connect(_on_opponent_pressed.bind(true))
	_stages_button.mouse_entered.connect(_stages_button.grab_focus)
	_random_button.mouse_entered.connect(_random_button.grab_focus)
	_back_button.pressed.connect(_go_back)
	_link_grid_focus()
	_touch = RideSelectTouch.new(self, _on_color_pressed, _on_opponent_pressed, _go_back)
	add_child(_touch)
	_tune.finished.connect(_show_step.bind(Step.OPPONENT))
	_tune.cancelled.connect(_show_step.bind(Step.COLOR))
	add_child(_tune)


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_ESCAPE:
		# 先に「使い終わった」にしておく。同じ Esc が、ほかの画面で使われないように。
		get_viewport().set_input_as_handled()
		if _step == Step.TUNE:
			_tune.go_back()
		else:
			_go_back()


## 画面を出す。type の色（前に選んだ色）が乗れるなら、その色を選んだ状態にする。
## at_opponent が true なら、相手の段から開く（難易度の画面の「もどる」で戻ってきたとき）。
func open(type: String = "", at_opponent: bool = false) -> void:
	_unlocks = StageMakerUnlocks.from_save(save_path, record_path)
	var locked: Dictionary[String, int] = _unlocks.locked_colors()
	for button_type: String in _color_buttons:
		_color_buttons[button_type].show_lock(StageMakerUnlocks.unlock_text(locked[button_type]) if locked.has(button_type) else "")
	_type = type if _color_buttons.has(type) and not locked.has(type) else Constants.ENEMY_ORDER[0]
	# 難易度の画面からもどって相手の段で開くときは、いま選んだばかりの色なので「前回」は変えない。
	_previous_type = _previous_type if at_opponent else (type if type == _type else "")
	_tune.hide()
	show()
	_show_step(Step.OPPONENT if at_opponent else Step.COLOR)


## 性能と敵の強さを決める画面（決めた中身を、タイトル画面が読む）。
func tune_screen() -> RideTuneScreen:
	return _tune


func _add_color_button(type: String) -> void:
	var colors: Array[Color] = RideTank.body_colors(type)
	var button: RidePickCard = RidePickCard.new(type, colors[0], colors[1])
	button.name = COLOR_BUTTON_NAME % type
	button.pressed.connect(_on_color_pressed.bind(type))
	button.focus_entered.connect(_on_color_focused.bind(type))
	button.mouse_entered.connect(button.grab_focus)
	_color_grid.add_child(button)
	_color_buttons[type] = button


func _show_step(step: Step) -> void:
	_step = step
	var is_color: bool = step == Step.COLOR
	_heading_label.text = COLOR_HEADING if is_color else OPPONENT_HEADING
	_backdrop.heading = _heading_label.text
	_backdrop.step = 0 if is_color else TuneBackdrop.STEP_LABELS.size() - 1
	_backdrop.queue_redraw()
	_strip.visible = is_color
	_color_grid.visible = is_color
	_opponent_list.visible = not is_color
	# 「もどる」は2つの段で使うので、段が変わるたびに、上下のつなぎ先をその段のボタンに変える。
	if is_color:
		var buttons: Array[Node] = _color_grid.get_children()
		_link_back_button(buttons[buttons.size() - 1] as Control, buttons[0] as Control)
		_color_buttons[_type].grab_focus()
		# もう選んであるボタンだと「選ばれた」の合図が出ないので、説明はここでも出しておく。
		_on_color_focused(_type)
	else:
		_link_back_button(_stages_button, _stages_button)
		_stages_button.grab_focus()
		_show_detail(_tune.summary(), DETAIL_COLOR)
	_touch.show_step(is_color, _type, _previous_type, _unlocks)


func _on_color_focused(type: String) -> void:
	var label: String = Constants.ENEMY_LABELS[type]
	var locked: Dictionary[String, int] = _unlocks.locked_colors() if _unlocks != null else {}
	_strip.show_type("" if locked.has(type) else type)
	if locked.has(type):
		_show_detail(LOCKED_FORMAT % [label, StageMakerUnlocks.unlock_text(locked[type])], LOCKED_DETAIL_COLOR)
		return
	# 数は上の棒に出ているので、ここは名前と、ほかの色にない特ちょうだけにする。
	var text: String = DETAIL_FORMAT % label
	if RideTank.make_stats(type).fan_shots > 1:
		text += DETAIL_FAN
	if RideTank.has_smart_aim(type):
		text += DETAIL_SMART_AIM
	text += DETAIL_NEXT
	_show_detail(text, DETAIL_COLOR)


func _show_detail(text: String, color: Color) -> void:
	_detail_label.text = text
	_detail_label.add_theme_color_override("font_color", color)


## まだ乗れない色は、押しても進まない（説明は、選んだときに出してある）。
func _on_color_pressed(type: String) -> void:
	if _unlocks == null or not _unlocks.is_unlocked(type):
		return
	_type = type
	_open_tune(false)


func _on_opponent_pressed(random_enemies: bool) -> void:
	hide()
	ride_selected.emit(_type, random_enemies)


## 性能を決める画面を、いちばん手前に出す。
func _open_tune(at_foes: bool) -> void:
	_step = Step.TUNE
	move_child(_tune, -1)
	_tune.open(_type, _unlocks, at_foes)


## 相手の段からは敵の強さの段へ、色の段からはタイトル画面へ戻る。
func _go_back() -> void:
	if _step == Step.OPPONENT:
		_open_tune(true)
		return
	hide()
	cancelled.emit()


## 色のボタンを、ならんだ形のまま上下左右でたどれるようにつなぐ（端まで行ったら反対の端へ）。
## 何もつながないと、端から後ろのタイトル画面のボタンへ選択が移ってしまうため。
## いちばん下の段の下と、いちばん上の段の上は「もどる」。
func _link_grid_focus() -> void:
	var buttons: Array[Node] = _color_grid.get_children()
	var columns: int = _color_grid.columns
	var count: int = buttons.size()
	for index: int in count:
		var button: Control = buttons[index] as Control
		var row_start: int = index - index % columns
		var row_size: int = mini(columns, count - row_start)
		var left: Control = buttons[row_start + (index - row_start + row_size - 1) % row_size] as Control
		var right: Control = buttons[row_start + (index - row_start + 1) % row_size] as Control
		var up: Control = buttons[index - columns] as Control if index >= columns else _back_button
		var down: Control = buttons[index + columns] as Control if index + columns < count else _back_button
		button.focus_neighbor_left = button.get_path_to(left)
		button.focus_neighbor_right = button.get_path_to(right)
		button.focus_neighbor_top = button.get_path_to(up)
		button.focus_neighbor_bottom = button.get_path_to(down)
		button.focus_next = button.get_path_to(buttons[(index + 1) % count] as Control)
		button.focus_previous = button.get_path_to(buttons[(index + count - 1) % count] as Control)
	_back_button.focus_neighbor_left = ^"."
	_back_button.focus_neighbor_right = ^"."
	# 相手の段は、2枚のカードを左右で、カードと「もどる」を上下で行き来する。
	FocusChain.row([_stages_button, _random_button] as Array[Control])
	FocusChain.link(_stages_button, _back_button, _back_button)
	FocusChain.link(_random_button, _back_button, _back_button)


## 「もどる」の上と下（と Tab の前と次）を、above と below につなぐ。
func _link_back_button(above: Control, below: Control) -> void:
	_back_button.focus_neighbor_top = _back_button.get_path_to(above)
	_back_button.focus_previous = _back_button.get_path_to(above)
	_back_button.focus_neighbor_bottom = _back_button.get_path_to(below)
	_back_button.focus_next = _back_button.get_path_to(below)
