class_name EnemyBook
extends Control
## 敵戦車ずかん（全 15 色）。出会った敵の性能・説明文・攻略ヒントを見て、BGM を試聴できる。
## タイトル画面や確認用シーンの上に重ねて出し、「もどる」か Esc で閉じる。

signal closed

const SCREEN_SIZE: Vector2 = Vector2(832.0, 576.0)
const GRID_COLUMNS: int = 5
const CELL_SIZE: Vector2 = Vector2(146.0, 62.0)
const CELL_ICON_SIZE: Vector2 = Vector2(32.0, 32.0)
const DETAIL_ICON_SIZE: Vector2 = Vector2(46.0, 46.0)
const SILHOUETTE_COLOR: Color = Color(0.22, 0.22, 0.25)
const BG_DIM: Color = Color(0.06, 0.06, 0.08, 0.90)
const PANEL_BG: Color = Color(0.14, 0.13, 0.12, 0.98)
const CELL_BG: Color = Color(0.16, 0.15, 0.14)
const CELL_SELECTED_BG: Color = Color(0.24, 0.22, 0.19)
const PANEL_BORDER: Color = Color(0.55, 0.48, 0.38)
const SELECTED_BORDER: Color = Color(1.0, 0.85, 0.30)
const TEXT_MAIN: Color = Color(0.95, 0.94, 0.90)
const TEXT_SUB: Color = Color(0.78, 0.78, 0.76)
const TEXT_HINT: Color = Color(1.0, 0.86, 0.42)
const TEXT_LOCKED: Color = Color(0.62, 0.62, 0.65)

## 遭遇記録を読むファイル。確認用シーンでは本番と別ファイルにする。
var save_path: String = EnemyBookSave.DEFAULT_PATH

var _save: EnemyBookSave = null
var _bgm: BgmLayers = null
var _playing_type: String = ""
var _selected_type: String = Constants.ENEMY_ORDER[0]
var _cells: Dictionary[String, Button] = {}
var _count_label: Label = null
var _detail_icon_holder: CenterContainer = null
var _name_label: Label = null
var _stats_label: Label = null
var _desc_label: Label = null
var _hint_label: Label = null
var _bgm_button: Button = null


func _ready() -> void:
	size = SCREEN_SIZE
	_bgm = BgmLayers.new()
	add_child(_bgm)
	_build_ui()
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
	root.position = Vector2(28.0, 18.0)
	root.size = Vector2(SCREEN_SIZE.x - 56.0, SCREEN_SIZE.y - 36.0)
	root.add_theme_constant_override(&"separation", 12)
	add_child(root)
	_build_header(root)
	_build_grid(root)
	_build_detail_panel(root)


func _build_header(parent: VBoxContainer) -> void:
	var header: HBoxContainer = HBoxContainer.new()
	header.add_theme_constant_override(&"separation", 16)
	parent.add_child(header)
	header.add_child(_make_label("敵戦車ずかん", 28, TEXT_MAIN))
	_count_label = _make_label("", 20, TEXT_HINT)
	_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_count_label)
	var back: Button = Button.new()
	back.name = "BackButton"
	back.text = "もどる (Esc)"
	back.custom_minimum_size = Vector2(140.0, 40.0)
	back.add_theme_font_size_override(&"font_size", 18)
	back.pressed.connect(close)
	header.add_child(back)


func _build_grid(parent: VBoxContainer) -> void:
	var grid: GridContainer = GridContainer.new()
	grid.columns = GRID_COLUMNS
	grid.add_theme_constant_override(&"h_separation", 10)
	grid.add_theme_constant_override(&"v_separation", 10)
	parent.add_child(grid)
	for type: String in Constants.ENEMY_ORDER:
		var cell: Button = Button.new()
		cell.name = "BookCell_%s" % type
		cell.custom_minimum_size = CELL_SIZE
		cell.pressed.connect(_select_type.bind(type))
		cell.focus_entered.connect(_select_type.bind(type))
		grid.add_child(cell)
		_cells[type] = cell


func _build_detail_panel(parent: VBoxContainer) -> void:
	var panel: PanelContainer = PanelContainer.new()
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override(&"panel", _make_box(PANEL_BG, PANEL_BORDER, 2, 10, 14))
	parent.add_child(panel)
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", 8)
	panel.add_child(vbox)
	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override(&"separation", 14)
	vbox.add_child(top)
	_detail_icon_holder = CenterContainer.new()
	_detail_icon_holder.custom_minimum_size = DETAIL_ICON_SIZE
	top.add_child(_detail_icon_holder)
	_name_label = _make_label("", 24, TEXT_MAIN)
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_name_label)
	_bgm_button = Button.new()
	_bgm_button.name = "BgmPreviewButton"
	_bgm_button.custom_minimum_size = Vector2(210.0, 42.0)
	_bgm_button.add_theme_font_size_override(&"font_size", 17)
	_bgm_button.pressed.connect(_on_bgm_pressed)
	top.add_child(_bgm_button)
	_stats_label = _make_label("", 17, TEXT_SUB)
	vbox.add_child(_stats_label)
	_desc_label = _make_label("", 18, TEXT_MAIN, true)
	vbox.add_child(_desc_label)
	_hint_label = _make_label("", 18, TEXT_HINT, true)
	vbox.add_child(_hint_label)


func _refresh_grid() -> void:
	_count_label.text = "発見 %d / %d" % [_save.seen_count(), Constants.ENEMY_ORDER.size()]
	for type: String in Constants.ENEMY_ORDER:
		var cell: Button = _cells[type]
		_clear_children(cell)
		var seen: bool = _save.is_seen(type)
		var row: HBoxContainer = HBoxContainer.new()
		row.position = Vector2(10.0, 0.0)
		row.size = Vector2(CELL_SIZE.x - 16.0, CELL_SIZE.y)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override(&"separation", 8)
		var icon: StageIntro.TankIcon = _make_icon(type, seen, CELL_ICON_SIZE)
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(icon)
		var lbl: Label = _make_label(Constants.ENEMY_LABELS[type] if seen else "???", 17,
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
		var is_sel: bool = t == type
		var box: StyleBoxFlat = _make_box(CELL_SELECTED_BG if is_sel else CELL_BG,
				SELECTED_BORDER if is_sel else PANEL_BORDER, 2 if is_sel else 1, 8, 0)
		_cells[t].add_theme_stylebox_override(&"normal", box)
		_cells[t].add_theme_stylebox_override(&"hover", box)
		_cells[t].add_theme_stylebox_override(&"focus", box)
	_update_detail(type)


func _update_detail(type: String) -> void:
	_clear_children(_detail_icon_holder)
	var seen: bool = _save != null and _save.is_seen(type)
	_detail_icon_holder.add_child(_make_icon(type, seen, DETAIL_ICON_SIZE))
	if not seen:
		_name_label.text = "？？？"
		_stats_label.text = ""
		_desc_label.text = "ステージで出会うと、この戦車の情報が解放されます。"
		_hint_label.text = ""
		_bgm_button.disabled = true
		_bgm_button.text = "♪ 未解放"
		return
	var info: Dictionary = EnemyBookData.entry(type)
	_name_label.text = "%s：%s（初登場：%s）" % [
		Constants.ENEMY_LABELS[type], info.get("title", ""), info.get("first", ""),
	]
	_stats_label.text = _format_stats(RideTank.enemy_stats(type))
	_desc_label.text = str(info.get("desc", ""))
	_hint_label.text = "攻略ヒント：%s" % str(info.get("hint", ""))
	_bgm_button.disabled = false
	_update_bgm_button_text()


func _format_stats(stats: TankStats) -> String:
	if stats == null:
		return ""
	var tile: float = float(Constants.TILE_SIZE)
	var move_text: String = "動かない" if stats.move_speed <= 0.0 else "速さ %.1f マス/秒" % (stats.move_speed / tile)
	var extra: String = "・3方向撃ち" if stats.fan_shots > 1 else ""
	return "%s ／ 弾速 %.1f ／ 同時弾 %d ／ 跳ね返り %d回 ／ 地雷 %d個%s" % [
		move_text, stats.bullet_speed / tile, stats.max_bullets, stats.max_bounces, stats.max_mines, extra,
	]


func _on_bgm_pressed() -> void:
	if _playing_type == _selected_type:
		_stop_bgm()
		return
	# 3台ぶん渡すことで、ベース（低い音）も含めたその色のフル BGM 層を聴けるようにする。
	_bgm.play([_selected_type, _selected_type, _selected_type], 3)
	_playing_type = _selected_type
	_update_bgm_button_text()


func _stop_bgm() -> void:
	_playing_type = ""
	if _bgm != null:
		_bgm.stop()
	if _bgm_button != null and not _bgm_button.disabled:
		_update_bgm_button_text()


func _update_bgm_button_text() -> void:
	var bgm_title: String = EnemyBookData.bgm_name(_selected_type)
	_bgm_button.text = "■ 停止（%s）" % bgm_title if _playing_type == _selected_type else "♪ 試聴（%s）" % bgm_title


func _make_icon(type: String, seen: bool, icon_size: Vector2) -> StageIntro.TankIcon:
	var front: Color = World.get_enemy_color(type) if seen else SILHOUETTE_COLOR
	var rear: Color = World.get_enemy_rear_color(type) if seen else SILHOUETTE_COLOR
	var icon: StageIntro.TankIcon = StageIntro.TankIcon.new(front, rear)
	icon.custom_minimum_size = icon_size
	return icon


func _clear_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free()


func _make_label(text: String, font_size: int, color: Color, wrapped: bool = false) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	if wrapped:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _make_box(bg: Color, border: Color, border_w: int, radius: int, pad: int) -> StyleBoxFlat:
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = bg
	box.border_color = border
	box.set_border_width_all(border_w)
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(pad)
	return box
