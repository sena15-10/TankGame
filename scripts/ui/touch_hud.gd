class_name TouchHud
extends Control
## タッチで遊ぶとき（スマホなど）の、ゲーム中の表示（仕様書 4-1）。小さな画面で戦いに集中できるよう、
## 戦っている間は上の「STAGE・残機・敵・地雷」の列を隠し、必要なときだけ出す。
## ・面の始まり: 「STAGE n」の上に、残機を自機の戦車の絵で並べる
## ・ミス: 「MISS」の下に残機の絵を並べ、1つを消して減ったことを見せる
## ・敵を倒したとき: 右の帯（狭ければ右上）に「敵 のこり n」を少しだけ出す（白は消えて見えなくなるため）
## ・一時停止: 上に、隠していた列をそのまま出す
## PC の表示は変えない。タッチでないときは何もせず、上の列も元のまま出す。
## 使い方: game.gd が Hud に足し、面の始まり・ミス・敵を倒したときに知らせる。

## 残機の絵の列を、画面のまん中からどれだけずらすか（px）。始まりは「STAGE n」の帯の上、ミスは「MISS」の帯の下。
const INTRO_ROW_OFFSET_Y: float = -168.0
const MISS_ROW_OFFSET_Y: float = 122.0
const LIVES_CAPTION: String = "残機"
const ROW_SEPARATION: int = 8
const FONT_SIZE: int = 24
const FONT_OUTLINE_SIZE: int = 6
const TEXT_COLOR: Color = Color(1.0, 1.0, 1.0)
const OUTLINE_COLOR: Color = Color(0.0, 0.0, 0.0)
## 自機の絵の色（1P の車体の色）。
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
## ミスのとき、減る1つを消しはじめるまでの時間と、消える長さ（秒）。「MISS」を読んでから減るのが分かるように。
const MISS_LOSE_DELAY: float = 0.35
const MISS_LOSE_SECONDS: float = 0.45
## 「敵 のこり」の文字と、出す長さ（秒）。
const ENEMIES_CAPTION: String = "敵 のこり"
const TOAST_FADE_IN: float = 0.12
const TOAST_HOLD: float = 1.2
const TOAST_FADE_OUT: float = 0.4
const TOAST_CAPTION_SIZE: int = 18
const TOAST_NUMBER_SIZE: int = 40
const TOAST_SIZE: Vector2 = Vector2(120.0, 92.0)
## 帯やゲームの画面のはしからのすきま（px）。
const EDGE_MARGIN: float = 12.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.55)
const PANEL_RADIUS: int = 10
## 一時停止のときに上に出す列。
const PAUSE_BAR_FONT_SIZE: int = 22
const PAUSE_BAR_TOP: float = 12.0
const PAUSE_BAR_PADDING: Vector2 = Vector2(20.0, 6.0)

enum LivesMode { NONE, INTRO, MISS }

var _status_label: Label = null
var _pause_menu: Control = null
var _stage_intro: Control = null
var _touch: bool = false
var _status_was_visible: bool = true
var _lives_mode: LivesMode = LivesMode.NONE
var _lives_row: HBoxContainer = HBoxContainer.new()
var _toast: PanelContainer = PanelContainer.new()
var _toast_number: Label = null
var _toast_tween: Tween = null
var _pause_bar: PanelContainer = PanelContainer.new()
var _pause_bar_label: Label = null


func _init(status_label: Label, pause_menu: Control, stage_intro: Control) -> void:
	name = "TouchHud"
	_status_label = status_label
	_pause_menu = pause_menu
	_stage_intro = stage_intro
	# 一時停止の間も、上の列を出せるようにする。
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lives_row.add_theme_constant_override("separation", ROW_SEPARATION)
	_lives_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lives_row.hide()
	add_child(_lives_row)
	var toast_box: VBoxContainer = VBoxContainer.new()
	toast_box.alignment = BoxContainer.ALIGNMENT_CENTER
	toast_box.add_child(_make_label(ENEMIES_CAPTION, TOAST_CAPTION_SIZE))
	_toast_number = _make_label("", TOAST_NUMBER_SIZE)
	toast_box.add_child(_toast_number)
	_toast.add_child(toast_box)
	_toast.custom_minimum_size = TOAST_SIZE
	_setup_panel(_toast)
	add_child(_toast)
	_pause_bar_label = _make_label("", PAUSE_BAR_FONT_SIZE)
	_pause_bar.add_child(_pause_bar_label)
	_setup_panel(_pause_bar, PAUSE_BAR_PADDING)
	add_child(_pause_bar)


## 面の始まり。「STAGE n」の上に、残機を絵で並べる（開始表示が消えたら消す）。
func show_stage_lives(lives: int) -> void:
	_fill_lives(lives)
	_lives_mode = LivesMode.INTRO
	_place_lives(INTRO_ROW_OFFSET_Y)


## ミス。「MISS」の下に、ミスする前の残機を並べ、1つを消す。seconds たったら列ごと消す
## （GAME OVER の文字や、やり直しの開始表示に残らないように）。
func show_miss(lives_after: int, seconds: float) -> void:
	_fill_lives(lives_after + 1)
	_lives_mode = LivesMode.MISS
	_place_lives(MISS_ROW_OFFSET_Y)
	var lost: Control = _lives_row.get_child(_lives_row.get_child_count() - 1) as Control
	var tween: Tween = create_tween()
	tween.tween_interval(MISS_LOSE_DELAY)
	tween.tween_property(lost, "modulate:a", 0.0, MISS_LOSE_SECONDS)
	tween.tween_interval(maxf(seconds - MISS_LOSE_DELAY - MISS_LOSE_SECONDS, 0.0))
	tween.tween_callback(_end_miss)


## 敵を倒したとき。のこりの台数を少しだけ出す。
func show_enemies_left(enemies_left: int) -> void:
	_toast_number.text = str(enemies_left)
	if _toast_tween != null:
		_toast_tween.kill()
	_toast.modulate.a = 0.0
	_toast_tween = create_tween()
	_toast_tween.tween_property(_toast, "modulate:a", 1.0, TOAST_FADE_IN)
	_toast_tween.tween_interval(TOAST_HOLD)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, TOAST_FADE_OUT)


func _process(_delta: float) -> void:
	var touch: bool = TouchTexts.prefers_touch()
	if touch != _touch:
		_touch = touch
		# PC にもどしたら、上の列を元のとおりに出す（タッチにする前に隠れていたら、隠れたまま）。
		if touch:
			_status_was_visible = _status_label.visible
			_status_label.hide()
		else:
			_status_label.visible = _status_was_visible
	if _lives_mode == LivesMode.INTRO and not _stage_intro.visible:
		_lives_mode = LivesMode.NONE
	_lives_row.visible = touch and _lives_mode != LivesMode.NONE
	_toast.visible = touch and _toast.modulate.a > 0.0
	var settings: CanvasItem = _pause_menu.get_node_or_null("SettingsScreen") as CanvasItem
	_pause_bar.visible = touch and _pause_menu.visible and not (settings != null and settings.visible)
	if _toast.visible:
		_place_toast()
	if _pause_bar.visible:
		_pause_bar_label.text = _status_label.text.strip_edges()
		_pause_bar.reset_size()
		_pause_bar.position = Vector2((size.x - _pause_bar.size.x) * 0.5, PAUSE_BAR_TOP)


func _fill_lives(count: int) -> void:
	for child: Node in _lives_row.get_children():
		_lives_row.remove_child(child)
		child.queue_free()
	_lives_row.add_child(_make_label(LIVES_CAPTION, FONT_SIZE))
	var color: Color = PLAYER_STATS.body_color
	for i: int in count:
		_lives_row.add_child(StageIntro.BandTankIcon.new(color, color, StageIntro.SMALL_SIDE))


func _place_lives(offset_y: float) -> void:
	_lives_row.reset_size()
	var row_size: Vector2 = _lives_row.get_combined_minimum_size()
	_lives_row.position = (size - row_size) * 0.5 + Vector2(0.0, offset_y)


## 右の帯のまん中の上のほう。帯が狭ければ、ゲームの画面の右上。
func _place_toast() -> void:
	var band: float = WideFrame.game_rect(get_viewport()).position.x
	var toast_size: Vector2 = _toast.get_combined_minimum_size()
	if band >= toast_size.x + EDGE_MARGIN * 2.0:
		_toast.position = Vector2(size.x + (band - toast_size.x) * 0.5, EDGE_MARGIN)
	else:
		_toast.position = Vector2(size.x - toast_size.x - EDGE_MARGIN, EDGE_MARGIN)


func _end_miss() -> void:
	if _lives_mode == LivesMode.MISS:
		_lives_mode = LivesMode.NONE


func _make_label(text: String, font_size: int) -> Label:
	var label: Label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", TEXT_COLOR)
	label.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	label.add_theme_constant_override("outline_size", FONT_OUTLINE_SIZE)
	return label


func _setup_panel(panel: PanelContainer, padding: Vector2 = Vector2.ZERO) -> void:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = PANEL_COLOR
	style.set_corner_radius_all(PANEL_RADIUS)
	style.content_margin_left = padding.x
	style.content_margin_right = padding.x
	style.content_margin_top = padding.y
	style.content_margin_bottom = padding.y
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.modulate.a = 0.0 if panel == _toast else 1.0
	panel.hide()
