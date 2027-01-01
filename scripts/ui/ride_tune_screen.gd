class_name RideTuneScreen
extends Control
## スペシャルモードで、自分の戦車の性能と、敵の強さを決める画面（仕様書 4-7）。色をえらんだあとに、RideSelect が上に重ねて出す。
## ・1段目「自分の戦車」: えらんだ色の性能が、横に並んだ四角で出る。矢印で変えると、左の「ためし撃ち」もすぐ変わる
## ・2段目「敵の強さ」: そのまま・自動で強くする・自分で決める から1つ
## 変えずに「つぎへ」「決定」と進めば、選んだ色の性能のまま、面のデータどおりの敵と戦う。
## 決めた中身はこの画面が持ち、ファイル（special.cfg）にも残す。ゲームへ渡すのは、タイトル画面がする。

## 2段とも決めた（画面はもう閉じてある）。
signal finished
## 1段目で「もどる」か Esc を押した（画面はもう閉じてある）。
signal cancelled

enum Page { RIDE, FOES }

const HEADINGS: Array[String] = ["戦車の性能を決める", "敵の強さを決める"]
const GO_TEXTS: Array[String] = ["つぎへ", "決定"]
const RESET_TEXT: String = "もとの値にもどす"
const BASE_FORMAT: String = "%s をもとに"
const CHANGED_FORMAT: String = "変えた所 %d"
const UNCHANGED_TEXT: String = "もとの性能のまま"
const SUMMARY_FORMAT: String = "自分の戦車：%sの性能（%s）　　敵の強さ：%s"
const SUB_NOTE_FORMAT: String = "%sのもとの値：%s%s"
const KEY_HINT: String = "↑↓ えらぶ　←→ 変える\nEnter すすむ　Esc もどる"
const MODE_NOTES: Array[String] = [
	"本編と同じ強さの敵と戦います", "敵の色ごとに、性能が1つ上がります。面が進むほど、大きく上がります",
	"全部の色の敵に、同じ割合でかかります",
]
const MODE_SUB_NOTES: Array[String] = [
	"難易度は、このあとえらびます", "本編の「強化あり」と同じです。どの性能が上がったかは、一時停止で見られます",
	"動かない・よけないなど、色ごとの個性はそのまま残ります",
]
const NAME_FONT_SIZE: int = 19
const NAME_NOTE_FONT_SIZE: int = 14
const MARGIN: float = 16.0
const TOP: float = 70.0
const GO_WIDTH: float = 236.0
const ROWS_LEFT: float = 286.0
const ROW_STEP: float = 45.0
const FOE_ROW_STEP: float = 56.0
## 行が順にすべり込むときの、1行ごとのおくれ（秒）。
const APPEAR_STEP: float = 0.025

## 前に決めた中身を残すファイル。確認用シーンでは、別のファイルにする。
var tuning_path: String = RideTuning.DEFAULT_PATH
var ride_levels: Array[int] = []
var foe_mode: FoeTuning.Mode = FoeTuning.Mode.SAME
var foe_levels: Array[int] = FoeTuning.DEFAULT_LEVELS.duplicate()
var page: Page = Page.RIDE

var _type: String = ""
var _base: Array[int] = []
var _caps: Array[int] = []
var _unlocks: StageMakerUnlocks = null
var _content: Control = Control.new()
var _backdrop: TuneBackdrop = TuneBackdrop.new()
var _try_view: RideTryView = RideTryView.new()
var _name_plate: Control = Control.new()
var _preview: FoePreview = FoePreview.new()
var _ride_rows: Array[TuneRow] = []
var _foe_rows: Array[TuneRow] = []
var _mode_buttons: Array[Button] = []
var _back_button: Button = null
var _reset_button: Button = null
var _go_button: Button = null
var _kit: TouchMenuKit = null


func _init() -> void:
	name = "RideTuneScreen"
	hide()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dimmer: ColorRect = ColorRect.new()
	dimmer.name = "Dimmer"
	dimmer.color = TuneBackdrop.DIM_COLOR
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dimmer)
	_content.name = "Content"
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.size = WideFrame.GAME_SIZE
	add_child(_content)
	_name_plate.name = "NamePlate"
	_name_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_name_plate.draw.connect(_draw_name_plate)
	for part: Control in [_backdrop, _try_view, _name_plate, _preview] as Array[Control]:
		_content.add_child(part)
	for stat: RideTuning.Stat in RideTuning.VALUES:
		_ride_rows.append(_add_row("RideRow%d" % stat, TuneGlyph.RIDE_KINDS[stat], RideTuning.LABELS[stat], RideTuning.UNITS[stat],
				RideTuning.VALUES[stat].size(), _on_ride_level_requested.bind(stat), _refresh_note))
	for stat: int in FoeTuning.LABELS.size():
		_foe_rows.append(_add_row("FoeRow%d" % stat, TuneGlyph.FOE_KINDS[stat], FoeTuning.LABELS[stat], "", FoeTuning.LEVEL_LABELS.size(),
				_on_foe_level_requested.bind(stat), _refresh_note))
	for mode: int in FoeTuning.MODE_LABELS.size():
		var button: Button = _add_button("ModeButton%d" % mode, FoeTuning.MODE_LABELS[mode], _set_mode.bind(mode), HudButton.Look.CHOICE)
		# 左右のキーで動かすだけで選べて、Enter は行と同じく「すすむ」にする。
		button.focus_entered.connect(_set_mode.bind(mode))
		button.gui_input.connect(_on_mode_input.bind(button))
		_mode_buttons.append(button)
	_back_button = _add_button("BackButton", "もどる", go_back)
	_reset_button = _add_button("ResetButton", RESET_TEXT, _reset)
	_go_button = _add_button("GoButton", "", go_next, HudButton.Look.PRIMARY)
	_kit = TouchMenuKit.new(self, go_back, _content)
	_kit.look.hide_in_touch([_back_button] as Array[CanvasItem])
	_kit.touch_changed.connect(func(_touch: bool) -> void: _arrange())
	add_child(_kit)


## 画面を出す。at_foes なら「敵の強さ」から（相手をえらぶ段から、もどってきたとき）。
func open(type: String, unlocks: StageMakerUnlocks, at_foes: bool = false) -> void:
	_type = type
	_unlocks = unlocks
	_base = RideTuning.base_levels(type)
	_caps = RideTuning.caps(unlocks)
	ride_levels = RideTuning.read(tuning_path, type, _caps)
	foe_mode = FoeTuning.read_mode(tuning_path)
	foe_levels = FoeTuning.read_levels(tuning_path)
	_preview.show_types(RideTank.ridable_types(unlocks))
	show()
	_show_page(Page.FOES if at_foes else Page.RIDE)


## 「つぎへ」「決定」。
func go_next() -> void:
	if page == Page.RIDE:
		_show_page(Page.FOES)
		return
	RideTuning.write(tuning_path, _type, ride_levels)
	FoeTuning.write(tuning_path, foe_mode, foe_levels)
	hide()
	finished.emit()


func go_back() -> void:
	if page == Page.FOES:
		_show_page(Page.RIDE)
		return
	RideTuning.write(tuning_path, _type, ride_levels)
	hide()
	cancelled.emit()


## 決めた中身を、1行で書いたもの（相手をえらぶ画面に出す）。
func summary() -> String:
	return SUMMARY_FORMAT % [Constants.ENEMY_LABELS[_type],
			CHANGED_FORMAT % _changed_count() if _changed_count() > 0 else UNCHANGED_TEXT, FoeTuning.MODE_LABELS[foe_mode]]


func _changed_count() -> int:
	var changed: int = 0
	for index: int in _base.size():
		changed += int(ride_levels[index] != _base[index])
	return changed


func ride_row(stat: RideTuning.Stat) -> TuneRow:
	return _ride_rows[stat]


func foe_row(stat: FoeTuning.Stat) -> TuneRow:
	return _foe_rows[stat]


func _show_page(new_page: Page) -> void:
	page = new_page
	_backdrop.step = int(page) + 1
	_backdrop.heading = HEADINGS[page]
	_go_button.text = GO_TEXTS[page]
	_arrange()
	_refresh(false)
	_kit.lock()
	for index: int in _ride_rows.size():
		_ride_rows[index].appear(APPEAR_STEP * float(index))
	for index: int in _foe_rows.size():
		_foe_rows[index].appear(APPEAR_STEP * float(index))
	if page == Page.RIDE:
		_ride_rows[0].grab_focus()
	else:
		_mode_buttons[foe_mode].grab_focus()
	_refresh_note()


func _on_ride_level_requested(level: int, stat: RideTuning.Stat) -> void:
	var before: Array[int] = ride_levels.duplicate()
	var message: String = RideTuning.change(ride_levels, stat, level, _caps[stat])
	_sound(ride_levels != before)
	_refresh(true)
	_refresh_note()
	if level > _caps[stat] and level < RideTuning.VALUES[stat].size():
		message = RideTuning.locked_text(stat, _unlocks, _caps[stat])
	if not message.is_empty():
		_backdrop.show_note(_backdrop.note, message, true)


func _on_foe_level_requested(level: int, stat: int) -> void:
	var next: int = clampi(level, 0, FoeTuning.LEVEL_LABELS.size() - 1)
	_sound(next != foe_levels[stat])
	foe_levels[stat] = next
	_refresh(true)
	_refresh_note()


func _sound(changed: bool) -> void:
	UiSound.play(UiSound.Kind.MOVE if changed else UiSound.Kind.DENY)


func _on_mode_input(event: InputEvent, button: Button) -> void:
	if event.is_action_pressed(&"ui_accept"):
		button.accept_event()
		go_next()


func _set_mode(mode: int) -> void:
	foe_mode = mode as FoeTuning.Mode
	_arrange()
	_refresh(false)
	_refresh_note()


func _reset() -> void:
	if page == Page.RIDE:
		ride_levels = _base.duplicate()
	else:
		foe_levels = FoeTuning.DEFAULT_LEVELS.duplicate()
	_refresh(true)
	_refresh_note()


## いまの中身を、行・ためし撃ち・敵の例に映す。
func _refresh(animate: bool) -> void:
	for stat: RideTuning.Stat in RideTuning.VALUES:
		_ride_rows[stat].show_level(ride_levels[stat], _base[stat], _caps[stat],
				RideTuning.value_text(stat, ride_levels[stat]), animate)
	for stat: int in _foe_rows.size():
		_foe_rows[stat].show_level(foe_levels[stat], FoeTuning.SAME_LEVEL, FoeTuning.LEVEL_LABELS.size() - 1,
				FoeTuning.LEVEL_LABELS[foe_levels[stat]], animate)
	for index: int in _mode_buttons.size():
		_mode_buttons[index].set_pressed_no_signal(index == foe_mode)
	_try_view.show_stats(RideTuning.make_stats(_type, ride_levels), RideTuning.has_smart_aim(_type, ride_levels))
	_reset_button.disabled = (ride_levels == _base if page == Page.RIDE else foe_levels == FoeTuning.DEFAULT_LEVELS)
	_name_plate.queue_redraw()


## 下の板に、選んでいる性能の説明を出す。
func _refresh_note() -> void:
	if not is_visible_in_tree():
		return
	if page == Page.RIDE:
		for stat: RideTuning.Stat in RideTuning.VALUES:
			if _ride_rows[stat].has_focus():
				_backdrop.show_note(RideTuning.describe(stat, ride_levels[stat]), SUB_NOTE_FORMAT % [
						Constants.ENEMY_LABELS[_type], RideTuning.value_text(stat, _base[stat]), RideTuning.UNITS[stat]])
		return
	_backdrop.show_note(MODE_NOTES[foe_mode], MODE_SUB_NOTES[foe_mode])
	for stat: int in _foe_rows.size():
		if _foe_rows[stat].has_focus():
			_preview.stat = stat as FoeTuning.Stat
			_backdrop.show_note(FoeTuning.DESCRIPTIONS[stat], MODE_SUB_NOTES[foe_mode])
	_preview.mode = foe_mode
	_preview.level = foe_levels[_preview.stat]
	_preview.queue_redraw()


## 部品を並べる。PC は左に絵・右に行を1列、タッチは指で押しやすいように、大きな行を2列にして、絵は出さない。
func _arrange() -> void:
	var touch: bool = _kit.is_touch()
	var ride: bool = page == Page.RIDE
	var custom: bool = not ride and foe_mode == FoeTuning.Mode.CUSTOM
	var width: float = WideFrame.GAME_SIZE.x
	_try_view.visible = ride and not touch
	_name_plate.visible = ride and not touch
	_preview.visible = not ride and not (touch and custom)
	_reset_button.visible = ride or custom
	_backdrop.header_left = 118.0 if touch else MARGIN
	_backdrop.note_rect = Rect2(118.0, 68.0, width - 118.0 - MARGIN, 56.0) if touch else Rect2(MARGIN, 436.0, width - MARGIN * 2.0, 56.0)
	_backdrop.hint = "" if touch else KEY_HINT
	_backdrop.hint_left = 390.0 if custom else 186.0
	_backdrop.queue_redraw()
	_name_plate.position = Vector2(MARGIN, TOP)
	_name_plate.size = Vector2(RideTryView.VIEW_SIZE.x, 46.0)
	_try_view.position = Vector2(MARGIN, TOP + 50.0)
	_place_rows(_ride_rows, ride, touch, TOP if not touch else 134.0, ROW_STEP)
	_place_rows(_foe_rows, custom, touch, 146.0 if not touch else 218.0, FOE_ROW_STEP)
	var mode_top: float = 134.0 if touch else TOP
	var mode_size: Vector2 = Vector2((width - MARGIN * 4.0) / 3.0, 76.0 if touch else 60.0)
	for index: int in _mode_buttons.size():
		_mode_buttons[index].visible = not ride
		_put(_mode_buttons[index], Rect2(Vector2(MARGIN + (mode_size.x + MARGIN) * float(index), mode_top), mode_size))
	var preview_top: float = mode_top + mode_size.y + 16.0
	_preview.position = Vector2(MARGIN, preview_top)
	_preview.size = Vector2(RideTryView.VIEW_SIZE.x if custom else width - MARGIN * 2.0, (480.0 if touch else 426.0) - preview_top)
	var bottom: Vector2 = Vector2(490.0, 76.0) if touch else Vector2(508.0, 52.0)
	_put(_back_button, Rect2(MARGIN, bottom.x, 150.0, bottom.y))
	_put(_reset_button, Rect2(MARGIN, bottom.x, 300.0, bottom.y) if touch else Rect2(MARGIN, TOP + 302.0, RideTryView.VIEW_SIZE.x, 48.0))
	if custom and not touch:
		_put(_reset_button, Rect2(182.0, bottom.x, 190.0, bottom.y))
	_put(_go_button, Rect2(width - MARGIN - GO_WIDTH, bottom.x, GO_WIDTH, bottom.y))
	_link_focus()


func _place_rows(rows: Array[TuneRow], shown: bool, touch: bool, top: float, step: float) -> void:
	for index: int in rows.size():
		var row: TuneRow = rows[index]
		row.visible = shown
		row.set_style(TuneRow.Style.TALL if touch else TuneRow.Style.WIDE)
		row.position = Vector2(ROWS_LEFT, top + step * float(index))
		if touch:
			row.position = Vector2(MARGIN + float(index % 2) * (TuneRow.TALL_SIZE.x + 12.0), top + floorf(float(index) * 0.5) * 88.0)


static func _put(button: Button, rect: Rect2) -> void:
	button.position = rect.position
	button.custom_minimum_size = rect.size
	button.size = rect.size


## 上下のキーで、見えている部品を上から順に回す。左右は、行では値を変えるので、ボタンどうしだけをつなぐ。
func _link_focus() -> void:
	var column: Array[Control] = []
	if page == Page.RIDE:
		column.assign(_ride_rows)
	else:
		column.append(_mode_buttons[foe_mode])
		if foe_mode == FoeTuning.Mode.CUSTOM:
			column.append_array(_foe_rows)
	column.append(_go_button)
	FocusChain.column(column)
	var modes: Array[Control] = []
	for button: Button in _mode_buttons:
		FocusChain.link(button, _go_button, column[1])
		modes.append(button)
	FocusChain.row(modes)
	var buttons: Array[Control] = []
	for button: Button in [_back_button, _reset_button, _go_button] as Array[Button]:
		if button.visible and not button.disabled:
			FocusChain.link(button, column[-2], column[0])
			buttons.append(button)
	FocusChain.row(buttons)


func _draw_name_plate() -> void:
	HudArt.draw_plate(_name_plate, Rect2(Vector2.ZERO, _name_plate.size - Vector2(8.0, 0.0)), 8.0, TuneBackdrop.HEADER_COLOR,
			RideTank.body_colors(_type)[0].lightened(0.25))
	var colors: Array[Color] = RideTank.body_colors(_type)
	HudArt.draw_tank(_name_plate, Vector2(30.0, 23.0), 36.0, colors[0], colors[1])
	var note: String = CHANGED_FORMAT % _changed_count() if _changed_count() > 0 else ""
	var note_left: float = _name_plate.size.x - 14.0 - HudArt.text_width(note, NAME_NOTE_FONT_SIZE)
	var base_text: String = BASE_FORMAT % Constants.ENEMY_LABELS[_type]
	HudArt.draw_text(_name_plate, base_text, Vector2(56.0, 30.0),
			HudArt.fit_size(base_text, NAME_FONT_SIZE, note_left - 66.0), Color.WHITE)
	HudArt.draw_text(_name_plate, note, Vector2(note_left, 29.0), NAME_NOTE_FONT_SIZE, HudArt.GOLD)


func _add_row(row_name: String, glyph: TuneGlyph.Kind, title: String, unit: String, count: int, change: Callable, focused: Callable) -> TuneRow:
	var row: TuneRow = TuneRow.new(glyph, title, unit, count)
	row.name = row_name
	row.level_requested.connect(change)
	row.accepted.connect(go_next)
	row.focus_entered.connect(focused)
	_content.add_child(row)
	return row


func _add_button(button_name: String, text: String, action: Callable, look: HudButton.Look = HudButton.Look.PLAIN) -> Button:
	var button: HudButton = HudButton.new(look)
	button.name = button_name
	button.text = text
	button.pressed.connect(action)
	button.focus_entered.connect(_refresh_note)
	_content.add_child(button)
	return button
