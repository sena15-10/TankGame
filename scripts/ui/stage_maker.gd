class_name StageMaker
extends Control
## ステージメイクの編集画面（仕様書 8-2）。マス目に部品を置いて、ステージを作る。
## 今できること: 木の壁・赤い壁・穴・スタート位置（1P〜4P）・敵（色を選ぶ）を置く・消す（まわりの壁は変えられない）。
## 左クリックで置く、右クリックで消す、押したまま動かすと続けて置く（消す）。数字キー 1〜7 でも部品を選べる。
## 置く・消すときの決まりは scripts/stage_edit.gd にまとめてある。置けなかったときは、理由を下の行に出す。
## 作りかけのステージがあるときは、「もどる」の前に確かめる（うっかり消さないように。保存は、あとの手順で作る）。
## 壁・赤い壁・穴・床は、本編と同じ Stage で描く（見た目を本編と同じにするため）。スタート位置と敵の印は Overlay が描く。
## 本編はステージが画面いっぱいなので、ここではステージを少し縮めて上に出し、空いた下に部品の欄を置く
## （欄をステージに重ねると、下になったマスが見えず、置けなくなるため）。

## 「もどる」か Esc が押された（title_scene_path が空のときは、シーンを切り替えずにこの合図だけを出す）。
signal back_selected

## 部品の欄に出す名前。StageEdit.Part と同じ順番。数字キーの番号（1 から）も、この順番。
const PART_LABELS: Array[String] = ["木の壁", "赤い壁", "穴", "1P", "2P", "3P", "4P"]
const PART_BUTTON_SIZE: Vector2 = Vector2(86.0, 34.0)
const PART_FONT_SIZE: int = 16
## 敵の色のボタンの大きさ（幅は名前が1文字のとき。名前が長い色は、そのぶん広げる）と、
## 中に出す戦車の絵の大きさ（px）、色の名前の文字の大きさ。
const ENEMY_BUTTON_SIZE: Vector2 = Vector2(52.0, 30.0)
const ENEMY_ICON_SIZE: Vector2 = Vector2(18.0, 18.0)
const ENEMY_ICON_MARGIN: float = 5.0
const ENEMY_FONT_SIZE: int = 11
## 台数の表示の色。上限まで置いたら、もう置けないことが分かるように赤くする。
const COUNT_COLOR: Color = Color(0.9, 0.9, 0.9)
const COUNT_FULL_COLOR: Color = Color(1.0, 0.4, 0.35)
const NO_CELL: Vector2i = StageEdit.NO_CELL

## 「もどる」で移るシーン。空にすると、シーンを切り替えずに back_selected だけを出す（確認用シーンのため）。
@export_file("*.tscn") var title_scene_path: String = "res://scenes/ui/title.tscn"
## 置ける敵の台数の上限。はじめは 8 台（仕様書 8-2）。本編を進めると増やす（切りかえは、あとの手順で作る）。
@export_range(1, StageEdit.MAX_ENEMIES_FULL) var max_enemies: int = StageEdit.MAX_ENEMIES:
	set(value):
		max_enemies = value
		if is_node_ready():
			_update_count()

## 編集中のステージ。本編と同じ StageData で持つ。
var data: StageData = StageEdit.make_new()
## いま選んでいる部品。敵の色を選んでいる間（selected_enemy が空でない間）は使わない。
var selected_part: StageEdit.Part = StageEdit.Part.WALL
## いま選んでいる敵の種類（"gray" など）。壁などの部品を選んでいる間は StageEdit.NO_ENEMY。
var selected_enemy: String = StageEdit.NO_ENEMY

var _part_buttons: Array[Button] = []
var _enemy_buttons: Dictionary[String, Button] = {}
## 押したままのボタン（置いている最中・消している最中）と、最後に置いた（消した）マス。
var _placing: bool = false
var _erasing: bool = false
var _last_cell: Vector2i = NO_CELL
## 開いてから、ステージを1回でも変えたか（変えていなければ、確かめずにもどる）。
var _changed: bool = false

@onready var _view: Node2D = $View
@onready var _stage: Stage = $View/Stage
@onready var _overlay: StageMakerOverlay = $View/Overlay
@onready var _parts_box: HBoxContainer = %Parts
@onready var _enemies_box: HBoxContainer = %Enemies
@onready var _count_label: Label = %EnemyCount
@onready var _back_button: Button = %BackButton
@onready var _hint: StageMakerHint = %HintLabel
@onready var _back_dialog: ConfirmationDialog = %BackDialog


func _ready() -> void:
	_make_buttons()
	_back_button.pressed.connect(_ask_back)
	_back_dialog.confirmed.connect(_go_back)
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	var button_event: InputEventMouseButton = event as InputEventMouseButton
	if button_event != null:
		_on_mouse_button(button_event)
		return
	var motion_event: InputEventMouseMotion = event as InputEventMouseMotion
	if motion_event != null:
		_on_mouse_motion(motion_event)
		return
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_ask_back()
		return
	# 数字キー 1〜7 で部品を選ぶ。
	var number: int = key_event.physical_keycode - KEY_1
	if number >= 0 and number < PART_LABELS.size():
		select_part(number as StageEdit.Part)


## part を選ぶ（部品の欄のボタンも、その部品が押された見た目にする）。
func select_part(part: StageEdit.Part) -> void:
	selected_part = part
	selected_enemy = StageEdit.NO_ENEMY
	_update_buttons()


## 敵の種類（"gray" など）を選ぶ。
func select_enemy(type: String) -> void:
	if not _enemy_buttons.has(type):
		return
	selected_enemy = type
	_update_buttons()


## マス cell の中心の、画面の上での位置（px）。確認用シーンが、そこをクリックするのに使う。
func cell_to_screen(cell: Vector2i) -> Vector2:
	return _view.to_global(StageData.cell_to_position(cell))


func _on_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index != MOUSE_BUTTON_LEFT and event.button_index != MOUSE_BUTTON_RIGHT:
		return
	var is_left: bool = event.button_index == MOUSE_BUTTON_LEFT
	if not event.pressed:
		if is_left:
			_placing = false
		else:
			_erasing = false
		return
	# 置くと消すを同時にはしない。あとから押したほうだけにする。
	_placing = is_left
	_erasing = not is_left
	_last_cell = NO_CELL
	_apply_to(_screen_to_cell(event.position))


func _on_mouse_motion(event: InputEventMouseMotion) -> void:
	var cell: Vector2i = _screen_to_cell(event.position)
	_overlay.hover_cell = cell
	if _placing or _erasing:
		_apply_to(cell)


## cell に、いまの操作（置く・消す）をする。押したまま速く動かしてもマスが飛ばないよう、
## 前のマスから cell までの間のマスにも、同じ操作をする。
func _apply_to(cell: Vector2i) -> void:
	if cell == NO_CELL or cell == _last_cell:
		return
	var from: Vector2i = cell if _last_cell == NO_CELL else _last_cell
	var steps: int = maxi(absi(cell.x - from.x), absi(cell.y - from.y))
	var changed: bool = false
	# 置けなかった・消せなかった理由（ドラッグで何マスも通ったときは、最後の理由）。
	var problem: String = StageEditProblem.NONE
	for step: int in range(1 if steps > 0 else 0, steps + 1):
		var weight: float = float(step) / float(maxi(steps, 1))
		var between: Vector2i = Vector2i(Vector2(from).lerp(Vector2(cell), weight).round())
		var done: bool = false
		var reason: String = StageEditProblem.NONE
		if _erasing:
			reason = StageEditProblem.for_erase(between)
			done = StageEdit.erase(data, between)
		elif selected_enemy != StageEdit.NO_ENEMY:
			reason = StageEditProblem.for_enemy(data, between, max_enemies)
			done = StageEdit.place_enemy(data, selected_enemy, between, max_enemies)
		else:
			reason = StageEditProblem.for_place(data, selected_part, between)
			done = StageEdit.place(data, selected_part, between)
		changed = changed or done
		if not done and not reason.is_empty():
			problem = reason
	_last_cell = cell
	if changed:
		_changed = true
		_refresh()
	if not problem.is_empty():
		_hint.show_problem(problem)
	elif changed:
		_hint.clear_problem()


## 画面の上の位置（px）を、ステージのマスに直す。ステージの外なら NO_CELL。
func _screen_to_cell(screen_position: Vector2) -> Vector2i:
	var cell: Vector2i = Vector2i((_view.to_local(screen_position) / float(Constants.TILE_SIZE)).floor())
	return cell if StageEdit.is_inside(cell) else NO_CELL


## ステージが変わったので、壁・穴と、スタート位置の印を描き直す。
func _refresh() -> void:
	_stage.build(data)
	_overlay.show_data(data)
	_update_count()


func _update_count() -> void:
	var count: int = data.enemy_cells.size()
	_count_label.text = "敵 %d / %d" % [count, max_enemies]
	_count_label.add_theme_color_override(&"font_color", COUNT_FULL_COLOR if count >= max_enemies else COUNT_COLOR)


func _update_buttons() -> void:
	var enemy_selected: bool = selected_enemy != StageEdit.NO_ENEMY
	for index: int in _part_buttons.size():
		_part_buttons[index].set_pressed_no_signal(not enemy_selected and index == int(selected_part))
	for type: String in _enemy_buttons:
		_enemy_buttons[type].set_pressed_no_signal(type == selected_enemy)


## 部品と敵の色のボタンを作る（数が多いので、シーンではなくここで作る）。押したままの見た目で、選んでいるものを表す。
func _make_buttons() -> void:
	for index: int in PART_LABELS.size():
		var button: Button = _make_button("PartButton%d" % index, PART_BUTTON_SIZE, PART_FONT_SIZE)
		button.text = "%d %s" % [index + 1, PART_LABELS[index]]
		button.pressed.connect(select_part.bind(index as StageEdit.Part))
		_parts_box.add_child(button)
		_part_buttons.append(button)
	for type: String in Constants.ENEMY_LABELS:
		# 絵を左、色の名前を右に出す（白と灰など、絵だけでは見分けにくい色があるため）。
		# 名前が長い色（灰＋茶など）は、名前が絵に重ならないよう、2文字目からのぶんだけボタンを広げる。
		var label: String = Constants.ENEMY_LABELS[type]
		var button_size: Vector2 = ENEMY_BUTTON_SIZE + Vector2(float((label.length() - 1) * ENEMY_FONT_SIZE), 0.0)
		var button: Button = _make_button("EnemyButton_%s" % type, button_size, ENEMY_FONT_SIZE)
		button.text = label
		button.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var icon: Control = StageMakerOverlay.make_enemy_icon(type, ENEMY_ICON_SIZE)
		icon.position = Vector2(ENEMY_ICON_MARGIN, (ENEMY_BUTTON_SIZE.y - ENEMY_ICON_SIZE.y) * 0.5)
		button.add_child(icon)
		button.pressed.connect(select_enemy.bind(type))
		_enemies_box.add_child(button)
		_enemy_buttons[type] = button
	_update_buttons()


func _make_button(button_name: String, button_size: Vector2, font_size: int) -> Button:
	var button: Button = Button.new()
	button.name = button_name
	button.toggle_mode = true
	# キーボードの選択は持たせない（数字キーで選ぶので。Space や Enter で、思わぬ部品に変わらないように）。
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = button_size
	button.add_theme_font_size_override(&"font_size", font_size)
	return button


## 「もどる」か Esc。作りかけのステージがあるときは、もどる前に確かめる（もどると消えるため）。
func _ask_back() -> void:
	if not _changed:
		_go_back()
	elif not _back_dialog.visible:
		_back_dialog.popup_centered()
		# Enter をうっかり押しても消えないよう、はじめは「つづける」を選んでおく。
		_back_dialog.get_cancel_button().grab_focus()


func _go_back() -> void:
	back_selected.emit()
	if not title_scene_path.is_empty():
		get_tree().change_scene_to_file(title_scene_path)
