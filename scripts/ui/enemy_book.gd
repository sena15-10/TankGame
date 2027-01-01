class_name EnemyBook
extends Control
## 敵戦車ずかん（全 15 色）。出会った敵の一覧と詳細パネル（EnemyBookDetail）、BGM 試聴を管理する。
## タイトル画面や確認用シーンの上に重ねて出し、「もどる」か Esc で閉じる。

signal closed

const SCREEN_SIZE: Vector2 = Vector2(832.0, 576.0)
const ROOT_MARGIN: Vector2 = Vector2(28.0, 18.0)
const ROOT_SEPARATION: int = 12
const HEADER_SEPARATION: int = 16
const TITLE_FONT_SIZE: int = 28
const COUNT_FONT_SIZE: int = 20
const BACK_BUTTON_SIZE: Vector2 = Vector2(140.0, 40.0)
const BACK_FONT_SIZE: int = 18
const GRID_COLUMNS: int = 5
const GRID_SEPARATION: int = 10
const CELL_SIZE: Vector2 = Vector2(146.0, 62.0)
const CELL_ICON_SIZE: Vector2 = Vector2(32.0, 32.0)
const CELL_ROW_LEFT: float = 10.0
const CELL_ROW_MARGIN_RIGHT: float = 6.0
const CELL_ROW_SEPARATION: int = 8
const CELL_FONT_SIZE: int = 17
const CELL_CORNER_RADIUS: int = 8
const SILHOUETTE_COLOR: Color = Color(0.22, 0.22, 0.25)
const BG_DIM: Color = Color(0.06, 0.06, 0.08, 0.90)
const CELL_BG: Color = Color(0.16, 0.15, 0.14)
const CELL_SELECTED_BG: Color = Color(0.24, 0.22, 0.19)
const CELL_BORDER: Color = Color(0.55, 0.48, 0.38)
const SELECTED_BORDER: Color = Color(1.0, 0.85, 0.30)
const TEXT_MAIN: Color = Color(0.95, 0.94, 0.90)
const TEXT_HINT: Color = Color(1.0, 0.86, 0.42)
const TEXT_LOCKED: Color = Color(0.62, 0.62, 0.65)
## BGM 試聴時に渡す敵台数（ベース層も含めたフル構成で聴けるように 3 台ぶんにする）。
const BGM_PREVIEW_COUNT: int = 3

## 敵の色ペア（[front, rear]）のキャッシュ。図鑑を開くたびに敵シーンを生成し直さないため。
static var _color_cache: Dictionary[String, Array] = {}

## 遭遇記録を読むファイル。確認用シーンでは本番と別ファイルにする。
var save_path: String = EnemyBookSave.DEFAULT_PATH

var _save: EnemyBookSave = null
var _bgm: BgmLayers = null
var _playing_type: String = ""
var _selected_type: String = Constants.ENEMY_ORDER[0]
var _cells: Dictionary[String, Button] = {}
var _cell_style_normal: StyleBoxFlat = null
var _cell_style_selected: StyleBoxFlat = null
var _count_label: Label = null
var _back_button: Button = null
var _detail: EnemyBookDetail = null


func _ready() -> void:
	size = SCREEN_SIZE
	_bgm = BgmLayers.new()
	add_child(_bgm)
	_cell_style_normal = _make_cell_box(CELL_BG, CELL_BORDER, 1)
	_cell_style_selected = _make_cell_box(CELL_SELECTED_BG, SELECTED_BORDER, 2)
	_build_ui()
	_link_focus()
	hide()


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


## 図鑑を開く。記録を読み直して一覧と詳細を更新する。
func open(initial_type: String = "") -> void:
	_save = EnemyBookSave.new(save_path)
	_save.read()
	_stop_bgm()
	_refresh_grid()
	_selected_type = initial_type if _cells.has(initial_type) else Constants.ENEMY_ORDER[0]
	_select_type(_selected_type)
	show()
	_cells[_selected_type].grab_focus()


## 図鑑を閉じる。試聴中の BGM も止める。
func close() -> void:
	_stop_bgm()
	hide()
	closed.emit()


## いま試聴中の敵の色（止まっていれば ""）。確認用シーンで調べる。
func playing_bgm_type() -> String:
	return _playing_type


func _build_ui() -> void:
	var dim: ColorRect = ColorRect.new()
	dim.color = BG_DIM
	dim.size = SCREEN_SIZE
	add_child(dim)
	var root: VBoxContainer = VBoxContainer.new()
	root.position = ROOT_MARGIN
	root.size = SCREEN_SIZE - ROOT_MARGIN * 2.0
	root.add_theme_constant_override(&"separation", ROOT_SEPARATION)
	add_child(root)
	_build_header(root)
	_build_grid(root)
	_detail = EnemyBookDetail.new()
	_detail.bgm_pressed.connect(_on_bgm_pressed)
	root.add_child(_detail)


func _build_header(parent: VBoxContainer) -> void:
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override(&"separation", HEADER_SEPARATION)
	parent.add_child(header)
	header.add_child(_make_label("敵戦車ずかん", TITLE_FONT_SIZE, TEXT_MAIN))
	_count_label = _make_label("", COUNT_FONT_SIZE, TEXT_HINT)
	_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_count_label)
	_back_button = Button.new()
	_back_button.name = "BackButton"
	_back_button.text = "もどる (Esc)"
	_back_button.custom_minimum_size = BACK_BUTTON_SIZE
	_back_button.add_theme_font_size_override(&"font_size", BACK_FONT_SIZE)
	_back_button.pressed.connect(close)
	header.add_child(_back_button)


func _build_grid(parent: VBoxContainer) -> void:
	var grid: GridContainer = GridContainer.new()
	grid.columns = GRID_COLUMNS
	grid.add_theme_constant_override(&"h_separation", GRID_SEPARATION)
	grid.add_theme_constant_override(&"v_separation", GRID_SEPARATION)
	parent.add_child(grid)
	for type: String in Constants.ENEMY_ORDER:
		var cell: Button = Button.new()
		cell.name = "BookCell_%s" % type
		cell.custom_minimum_size = CELL_SIZE
		cell.pressed.connect(_select_type.bind(type))
		cell.focus_entered.connect(_select_type.bind(type))
		grid.add_child(cell)
		_cells[type] = cell


## 5×3 グリッドと「もどる」「BGM試聴」の間でフォーカスを閉じ込め、後ろのタイトル画面へ逃げないようにする。
func _link_focus() -> void:
	var count: int = Constants.ENEMY_ORDER.size()
	var bgm_btn: Button = _detail.bgm_button()
	for i: int in count:
		var btn: Button = _cells[Constants.ENEMY_ORDER[i]]
		var row_start: int = i - i % GRID_COLUMNS
		var row_size: int = mini(GRID_COLUMNS, count - row_start)
		var left: Button = _cells[Constants.ENEMY_ORDER[row_start + (i - row_start + row_size - 1) % row_size]]
		var right: Button = _cells[Constants.ENEMY_ORDER[row_start + (i - row_start + 1) % row_size]]
		var up: Control = _cells[Constants.ENEMY_ORDER[i - GRID_COLUMNS]] if i >= GRID_COLUMNS else _back_button
		var down: Control = _cells[Constants.ENEMY_ORDER[i + GRID_COLUMNS]] if i + GRID_COLUMNS < count else bgm_btn
		btn.focus_neighbor_left = btn.get_path_to(left)
		btn.focus_neighbor_right = btn.get_path_to(right)
		btn.focus_neighbor_top = btn.get_path_to(up)
		btn.focus_neighbor_bottom = btn.get_path_to(down)
	var first_cell: Button = _cells[Constants.ENEMY_ORDER[0]]
	var last_cell: Button = _cells[Constants.ENEMY_ORDER[count - 1]]
	_back_button.focus_neighbor_left = ^"."
	_back_button.focus_neighbor_right = ^"."
	_back_button.focus_neighbor_top = _back_button.get_path_to(bgm_btn)
	_back_button.focus_neighbor_bottom = _back_button.get_path_to(first_cell)
	bgm_btn.focus_neighbor_left = ^"."
	bgm_btn.focus_neighbor_right = ^"."
	bgm_btn.focus_neighbor_top = bgm_btn.get_path_to(last_cell)
	bgm_btn.focus_neighbor_bottom = bgm_btn.get_path_to(_back_button)


func _refresh_grid() -> void:
	_count_label.text = "発見 %d / %d" % [_save.seen_count(), Constants.ENEMY_ORDER.size()]
	for type: String in Constants.ENEMY_ORDER:
		var cell: Button = _cells[type]
		for child: Node in cell.get_children():
			cell.remove_child(child)
			child.queue_free()
		var seen: bool = _save.is_seen(type)
		var colors: Array = _enemy_colors(type, seen)
		var row: HBoxContainer = HBoxContainer.new()
		row.position = Vector2(CELL_ROW_LEFT, 0.0)
		row.size = Vector2(CELL_SIZE.x - CELL_ROW_LEFT - CELL_ROW_MARGIN_RIGHT, CELL_SIZE.y)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override(&"separation", CELL_ROW_SEPARATION)
		var icon: StageIntro.TankIcon = StageIntro.TankIcon.new(colors[0] as Color, colors[1] as Color)
		icon.custom_minimum_size = CELL_ICON_SIZE
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)
		var lbl: Label = _make_label(Constants.ENEMY_LABELS[type] if seen else "???", CELL_FONT_SIZE,
				TEXT_MAIN if seen else TEXT_LOCKED)
		lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(lbl)
		cell.add_child(row)


func _select_type(type: String) -> void:
	var changed: bool = _selected_type != type
	_selected_type = type
	if changed and not _playing_type.is_empty():
		_stop_bgm()
	for t: String in _cells:
		var box: StyleBoxFlat = _cell_style_selected if t == type else _cell_style_normal
		_cells[t].add_theme_stylebox_override(&"normal", box)
		_cells[t].add_theme_stylebox_override(&"hover", box)
		_cells[t].add_theme_stylebox_override(&"focus", box)
	var seen: bool = _save != null and _save.is_seen(type)
	var colors: Array = _enemy_colors(type, seen)
	_detail.show_enemy(type, seen, colors[0] as Color, colors[1] as Color, _playing_type == type)


func _on_bgm_pressed() -> void:
	if _playing_type == _selected_type:
		_stop_bgm()
		return
	var types: Array[String] = []
	for _i: int in BGM_PREVIEW_COUNT:
		types.append(_selected_type)
	_bgm.play(types, BGM_PREVIEW_COUNT)
	_playing_type = _selected_type
	_detail.update_bgm_button(_selected_type, true)


func _stop_bgm() -> void:
	_playing_type = ""
	if _bgm != null:
		_bgm.stop()
	if _detail != null:
		_detail.update_bgm_button(_selected_type, false)


func _enemy_colors(type: String, seen: bool) -> Array:
	if not seen:
		return [SILHOUETTE_COLOR, SILHOUETTE_COLOR]
	if not _color_cache.has(type):
		_color_cache[type] = [World.get_enemy_color(type), World.get_enemy_rear_color(type)]
	return _color_cache[type]


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	return label


func _make_cell_box(bg: Color, border: Color, border_w: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_w)
	box.set_corner_radius_all(CELL_CORNER_RADIUS)
	return box
