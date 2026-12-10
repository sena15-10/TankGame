class_name StageMaker
extends Control
## ステージメイクの編集画面（仕様書 8-2）。マス目に部品を置いて、ステージを作る。
## 今できるのは土台だけ: 木の壁・赤い壁・穴・スタート位置（1P〜4P）を置く・消す。
## 左クリックで置く、右クリックで消す、押したまま動かすと続けて置く（消す）。数字キー 1〜7 でも部品を選べる。
## 置く・消すときの決まりは scripts/stage_edit.gd にまとめてある。
## 壁・赤い壁・穴・床は、本編と同じ Stage で描く（見た目を本編と同じにするため）。
## 本編はステージが画面いっぱいなので、ここではステージを少し縮めて上に出し、空いた下に部品の欄を置く
## （欄をステージに重ねると、下になったマスが見えず、置けなくなるため）。

## 「もどる」か Esc が押された（title_scene_path が空のときは、シーンを切り替えずにこの合図だけを出す）。
signal back_selected

## 部品の欄に出す名前。StageEdit.Part と同じ順番。数字キーの番号（1 から）も、この順番。
const PART_LABELS: Array[String] = ["木の壁", "赤い壁", "穴", "1P", "2P", "3P", "4P"]
## スタート位置の印の色（仕様書 8-1: 1P 青緑、2P 桃、3P 金色、4P 紺）。
const START_COLORS: Array[Color] = [
	Color(0.2, 0.75, 0.7), Color(0.95, 0.45, 0.7), Color(0.9, 0.75, 0.2), Color(0.15, 0.2, 0.5),
]
## スタート位置の印（丸）の半径と縁の太さ（px）、文字の大きさ。
const START_RADIUS: float = 12.0
const START_OUTLINE_WIDTH: float = 2.0
const START_OUTLINE_COLOR: Color = Color(0.05, 0.05, 0.05)
const START_FONT_SIZE: int = 13
## マウスが乗っているマスに出す枠の色と太さ（px）。
const CURSOR_COLOR: Color = Color(1.0, 1.0, 1.0, 0.9)
const CURSOR_WIDTH: float = 2.0
const PART_BUTTON_SIZE: Vector2 = Vector2(86.0, 34.0)
const PART_FONT_SIZE: int = 16
const NO_CELL: Vector2i = StageEdit.NO_CELL

## 「もどる」で移るシーン。空にすると、シーンを切り替えずに back_selected だけを出す（確認用シーンのため）。
@export_file("*.tscn") var title_scene_path: String = "res://scenes/ui/title.tscn"

## 編集中のステージ。本編と同じ StageData で持つ。
var data: StageData = StageEdit.make_new()
## いま選んでいる部品。
var selected_part: StageEdit.Part = StageEdit.Part.WALL

var _part_buttons: Array[Button] = []
## 押したままのボタン（置いている最中・消している最中）と、最後に置いた（消した）マス。
var _placing: bool = false
var _erasing: bool = false
var _last_cell: Vector2i = NO_CELL
## マウスが乗っているマス（ステージの外なら NO_CELL）。
var _hover_cell: Vector2i = NO_CELL

@onready var _view: Node2D = $View
@onready var _stage: Stage = $View/Stage
@onready var _overlay: Node2D = $View/Overlay
@onready var _parts_box: HBoxContainer = %Parts
@onready var _back_button: Button = %BackButton


func _ready() -> void:
	_make_part_buttons()
	_back_button.pressed.connect(_go_back)
	_overlay.draw.connect(_draw_overlay)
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
		_go_back()
		return
	# 数字キー 1〜7 で部品を選ぶ。
	var number: int = key_event.physical_keycode - KEY_1
	if number >= 0 and number < PART_LABELS.size():
		select_part(number as StageEdit.Part)


## part を選ぶ（部品の欄のボタンも、その部品が押された見た目にする）。
func select_part(part: StageEdit.Part) -> void:
	selected_part = part
	for index: int in _part_buttons.size():
		_part_buttons[index].set_pressed_no_signal(index == int(part))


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
	if cell != _hover_cell:
		_hover_cell = cell
		_overlay.queue_redraw()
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
	for step: int in range(1 if steps > 0 else 0, steps + 1):
		var weight: float = float(step) / float(maxi(steps, 1))
		var between: Vector2i = Vector2i(Vector2(from).lerp(Vector2(cell), weight).round())
		if _erasing:
			changed = StageEdit.erase(data, between) or changed
		else:
			changed = StageEdit.place(data, selected_part, between) or changed
	_last_cell = cell
	if changed:
		_refresh()


## 画面の上の位置（px）を、ステージのマスに直す。ステージの外なら NO_CELL。
func _screen_to_cell(screen_position: Vector2) -> Vector2i:
	var cell: Vector2i = Vector2i((_view.to_local(screen_position) / float(Constants.TILE_SIZE)).floor())
	return cell if StageEdit.is_inside(cell) else NO_CELL


## ステージが変わったので、壁・穴と、スタート位置の印を描き直す。
func _refresh() -> void:
	_stage.build(data)
	_overlay.queue_redraw()


## スタート位置の印（色つきの丸と「1P」などの文字）と、マウスが乗っているマスの枠を描く。
func _draw_overlay() -> void:
	var font: Font = ThemeDB.fallback_font
	for index: int in data.player_starts.size():
		var cell: Vector2i = data.player_starts[index]
		if cell == NO_CELL:
			continue
		var center: Vector2 = StageData.cell_to_position(cell)
		_overlay.draw_circle(center, START_RADIUS + START_OUTLINE_WIDTH, START_OUTLINE_COLOR)
		_overlay.draw_circle(center, START_RADIUS, START_COLORS[index])
		var text: String = PART_LABELS[int(StageEdit.START_PARTS[index])]
		var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, START_FONT_SIZE)
		# 文字の位置は、文字の下の線（ベースライン）で決まるので、高さの半分から少し上げて真ん中にそろえる。
		var text_position: Vector2 = center + Vector2(-text_size.x / 2.0, font.get_ascent(START_FONT_SIZE) / 2.0 - 1.0)
		_overlay.draw_string_outline(font, text_position, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
				START_FONT_SIZE, 3, START_OUTLINE_COLOR)
		_overlay.draw_string(font, text_position, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, START_FONT_SIZE)
	if _hover_cell != NO_CELL:
		var tile: float = float(Constants.TILE_SIZE)
		_overlay.draw_rect(Rect2(Vector2(_hover_cell) * tile, Vector2(tile, tile)), CURSOR_COLOR, false, CURSOR_WIDTH)


## 部品ごとにボタンを作る（数が多いので、シーンではなくここで作る）。押したままの見た目で、選んでいる部品を表す。
func _make_part_buttons() -> void:
	var group: ButtonGroup = ButtonGroup.new()
	for index: int in PART_LABELS.size():
		var button: Button = Button.new()
		button.name = "PartButton%d" % index
		button.text = "%d %s" % [index + 1, PART_LABELS[index]]
		button.toggle_mode = true
		button.button_group = group
		# キーボードの選択は持たせない（数字キーで選ぶので。Space や Enter で、思わぬ部品に変わらないように）。
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = PART_BUTTON_SIZE
		button.add_theme_font_size_override(&"font_size", PART_FONT_SIZE)
		button.pressed.connect(select_part.bind(index as StageEdit.Part))
		_parts_box.add_child(button)
		_part_buttons.append(button)
	select_part(selected_part)


func _go_back() -> void:
	back_selected.emit()
	if not title_scene_path.is_empty():
		get_tree().change_scene_to_file(title_scene_path)
