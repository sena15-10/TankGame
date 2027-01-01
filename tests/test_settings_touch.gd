extends Node
## タッチで遊ぶときの設定画面（SettingsTouch・仕様書 4-1）の確認用。始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・画面の行: タッチでは「画面」の行・元の「もどる」・キーの説明・キーの割り当てが隠れ、左上に大きな「もどる」が出る
## ・大きさ: 「−」「＋」は 76×76 以上、エイム線のボタンは高さ 76 以上（✓ と「いま」が字に重ならない幅）、
## 　数とおすすめの字は 22 以上。みぞのまだ入って
## 　いない所は、幕との明るさの差が 3 倍以上。横長（帯 208）でも 16:9（帯 96）でも、「もどる」とほかの部品（BGM・効果音の
## 　名前もふくむ）が重ならず、部品はゲームの画面の箱に収まる。「もどる」の下の字は、横長では出て、16:9 では出ない
## ・−＋: 指で押すと 10% ずつ変わってその場で保存し、100 と 0 で止まる（はしでは押せない見た目）。効果音も同じ
## ・おすすめ: 印がおすすめの音量（70%）の所にあり、みぞのその所を指で押すと 70% になる。下の字を押しても変わらない
## ・エイム線: いまの方にだけ印と「いま」が付き、もう一方を押すと設定が入れかわって保存され、印も移る
## ・影と光: 見出しの行のボタンも、ほかと同じ大きさ（切りかえは test_shadow_setting と test_light_setting）
## ・味方の弾: 「自分と味方の弾」も同じように入れかわって保存され、エイム線の印は消えない
## ・一時停止: 一時停止の画面の中の設定画面でも、保存した値と印が出て、＋で変わり、「もどる」で一時停止の画面にもどる
## ・PC にもどす: マウスを使ったことにすると、タイトルと一時停止の両方の設定画面が、タッチにする前とまったく同じ
## 　並べ方・見た目にもどる（画面の行も出る）。エイム線のボタンは PC の文、BGM は「70%（おすすめ）」のまま
## タッチかどうかは、画面をさわったときと同じく TouchControls.active で切りかえる。

enum Check { WAITING, OK, NG }

const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const PAUSE_SCENE: PackedScene = preload("res://scenes/ui/pause_menu.tscn")
## 横長のスマホ（左右の帯 208）と、16:9 のスマホ（帯 96）。
const WIDE_WINDOW: Vector2i = Vector2i(2340, 1080)
const NARROW_WINDOW: Vector2i = Vector2i(1920, 1080)
## 本物の設定とセーブのファイルを書きかえないよう、確かめる間だけ使うファイル（終わったら消す）。
const SETTINGS_PATH: String = "user://test_settings_touch_settings.cfg"
const SAVE_PATH: String = "user://test_settings_touch_save.cfg"
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)
const AFTER_LOCK_SECONDS: float = TouchMenuKit.LOCK_SECONDS + 0.15
const MIN_TAP_SIZE: float = 76.0
const MIN_TEXT_SIZE: int = 22
const MIN_BUTTON_TEXT_SIZE: int = 30
const MIN_CONTRAST: float = 3.0
## 選んでいる印と、ボタンの字の間にほしいすきま（px）。
const MARK_GAP: float = 12.0
## はしを通りこすだけ押す回数。
const PRESS_TO_END: int = 12
## タッチのときだけ足す部品の名前の書き出し（PC にもどしたら見えないこと。くらべるときは除く）。
const TOUCH_PREFIX: String = "Touch"
const SLIDER_ITEMS: Array[StringName] = [&"slider", &"grabber_area", &"grabber"]

var _label: Label = null
var _title: Title = null
var _screen: SettingsScreen = null
var _menu: PauseMenu = null
var _menu_screen: SettingsScreen = null
## 一時停止の画面が知らせた、設定画面を開いた（true）・閉じた（false）の順。
var _menu_toggles: Array[bool] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	TouchControls.active = false
	get_window().size = WIDE_WINDOW
	_remove_files()
	_title = TITLE_SCENE.instantiate() as Title
	_title.game_scene_path = ""
	_title.stage_maker_scene_path = ""
	_title.tutorial_scene_path = ""
	_title.settings_path = SETTINGS_PATH
	_title.save_path = SAVE_PATH
	# 本物と同じく窓のいちばん上に置く（WideFrame がゲームの画面の箱に合わせるため）。一時停止の画面は、ゲームの中と
	# 同じく CanvasLayer の下に置く。
	get_tree().root.add_child.call_deferred(_title)
	var hud: CanvasLayer = CanvasLayer.new()
	_menu = PAUSE_SCENE.instantiate() as PauseMenu
	_menu.settings_path = SETTINGS_PATH
	hud.add_child(_menu)
	get_tree().root.add_child.call_deferred(hud)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_label = Label.new()
	_label.position = LABEL_POSITION
	layer.add_child(_label)
	await _frames(6)
	_screen = _title.get_node("SettingsScreen") as SettingsScreen
	_menu_screen = _menu.get_node("SettingsScreen") as SettingsScreen
	_menu.settings_toggled.connect(func(is_open: bool) -> void: _menu_toggles.append(is_open))
	var before: Array = await _pc_snapshots()
	var lazy: bool = _touch_parts(_screen).is_empty() and _touch_parts(_menu_screen).is_empty()
	TouchControls.active = true
	await _frames(3)
	(_title.get_node("%SettingsButton") as Button).pressed.emit()
	await _wait(AFTER_LOCK_SECONDS)
	var row: Check = _result(_check_hidden(_screen), "画面の行")
	var size: Check = _result(await _check_size(), "大きさ")
	var step: Check = _result(await _check_step(), "−＋")
	var recommended: Check = _result(await _check_recommended(), "おすすめ")
	var aim: Check = _result(await _check_aim(), "エイム線")
	var pause: Check = _result(await _check_pause(), "一時停止")
	var pc: Check = _result(await _check_pc(before, lazy), "PC にもどす")
	_label.text = "タッチの設定画面の確認: 画面の行 %s / 大きさ %s / −＋ %s / おすすめ %s / エイム線 %s / 一時停止 %s / PC にもどす %s" % [
			CHECK_PLAIN[row], CHECK_PLAIN[size], CHECK_PLAIN[step], CHECK_PLAIN[recommended], CHECK_PLAIN[aim],
			CHECK_PLAIN[pause], CHECK_PLAIN[pc]]
	print(_label.text)
	_remove_files()
	# バスの音量とエイム線を、本物の設定にもどしておく。
	var real_settings: GameSettings = GameSettings.new()
	real_settings.read()
	real_settings.apply()


## PC のまま、タイトルと一時停止の設定画面を1回ずつ開き、並べ方を覚えて閉じる。
func _pc_snapshots() -> Array:
	(_title.get_node("%SettingsButton") as Button).pressed.emit()
	await _frames(2)
	var title_values: Array = _snapshot(_screen)
	_screen.close()
	_menu.open()
	(_menu.get_node("%SettingsButton") as Button).pressed.emit()
	await _frames(2)
	var menu_values: Array = _snapshot(_menu_screen)
	_menu_screen.close()
	_menu.close()
	await _frames(2)
	return [title_values, menu_values]


func _check_hidden(screen: SettingsScreen) -> bool:
	var hidden: bool = true
	for path: String in ["Content/DisplayRow", "%BackButton", "Content/HintLabel", "Content/Keys",
			"Content/ResetKeysButton"]:
		hidden = hidden and not (screen.get_node(path) as CanvasItem).visible
	var back: bool = (screen.get_node("TouchBackButton") as CanvasItem).visible
	var aim: bool = _touch_of(screen).aim().block.is_visible_in_tree()
	if not (screen.visible and hidden and back and aim):
		print("  画面の行: 開いている %s・隠す %s・左上のもどる %s・エイム線のボタン %s" % [screen.visible, hidden, back, aim])
	return screen.visible and hidden and back and aim


func _check_size() -> bool:
	var touch: SettingsTouch = _touch_of(_screen)
	var big: bool = touch.volumes().size() == 2
	for button: Button in _step_buttons(touch):
		big = big and button.size.x >= MIN_TAP_SIZE and button.size.y >= MIN_TAP_SIZE \
				and button.get_theme_font_size(&"font_size") >= MIN_BUTTON_TEXT_SIZE
	for button: Button in [touch.aim().on_button, touch.aim().off_button, touch.ally().on_button,
			touch.ally().off_button, touch.header().shadow_button, touch.header().light_button] as Array[Button]:
		big = big and button.size.y >= MIN_TAP_SIZE and button.get_theme_font_size(&"font_size") >= MIN_BUTTON_TEXT_SIZE \
				and (button.name.ends_with("Button") and button.get_parent().name == &"TouchHeaderRow" or _mark_clear(button))
	for volume: SettingsTouchVolume in touch.volumes():
		big = big and volume.value_label.visible \
				and volume.value_label.get_theme_font_size(&"font_size") >= MIN_TEXT_SIZE
	big = big and SettingsTouchSlider.NOTE_FONT_SIZE >= MIN_TEXT_SIZE and SettingsTouchAim.NOTE_FONT_SIZE >= MIN_TEXT_SIZE
	var track: StyleBoxFlat = (_screen.get_node("%BgmSlider") as HSlider).get_theme_stylebox(&"slider") as StyleBoxFlat
	var contrast: float = _contrast(track.bg_color, (_screen.get_node("Dimmer") as ColorRect).color)
	var placed: bool = true
	for window: Vector2i in [WIDE_WINDOW, NARROW_WINDOW]:
		get_window().size = window
		await _frames(4)
		placed = placed and _placed(_screen)
	get_window().size = WIDE_WINDOW
	await _frames(3)
	if not (big and contrast >= MIN_CONTRAST and placed):
		print("  大きさ: 部品 %s・みぞの明るさの差 %.1f・置き場所 %s" % [big, contrast, placed])
	return big and contrast >= MIN_CONTRAST and placed


## 選んでいる印（左の ✓ と右の「いま」。TouchMenuLook が描く）を付けても、ボタンの字に重ならないか。
func _mark_clear(button: Button) -> bool:
	var font: Font = button.get_theme_font(&"font")
	var text_width: float = font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			button.get_theme_font_size(&"font_size")).x
	var note_width: float = font.get_string_size(SettingsTouchAim.CURRENT_NOTE, HORIZONTAL_ALIGNMENT_LEFT, -1,
			TouchMenuLook.MARK_NOTE_FONT_SIZE).x
	var check_end: float = TouchMenuLook.MARK_INSET + button.size.y * 0.38
	var note_start: float = button.size.x - TouchMenuLook.MARK_INSET - note_width
	var text_start: float = (button.size.x - text_width) * 0.5
	var clear: bool = check_end + MARK_GAP <= text_start and text_start + text_width + MARK_GAP <= note_start
	if not clear:
		print("    %s: ✓ のはし %.0f・字 %.0f〜%.0f・「いま」 %.0f" % [button.name, check_end, text_start,
				text_start + text_width, note_start])
	return clear


## 左上の「もどる」（と下の字）に、指で使う部品が重ならず、部品がゲームの画面の箱に収まるか。
func _placed(screen: SettingsScreen) -> bool:
	var touch: SettingsTouch = _touch_of(screen)
	var game: Rect2 = WideFrame.game_rect(get_viewport()).grow(0.5)
	var back: Rect2 = (screen.get_node("TouchBackButton") as Control).get_global_rect()
	# 下の「もどる」の字は、ボタンが左の帯に入るときだけ出る（ゲームの画面の中に入る 16:9 では、BGM の名前に重なるため）。
	var caption: Control = screen.get_node("TouchBackCaption") as Control
	var in_band: bool = back.end.x <= game.position.x
	var ok: bool = caption.visible == in_band
	if not ok:
		print("    「もどる」の字 %s（帯の中 %s）" % [caption.visible, in_band])
	if caption.visible:
		back = back.merge(caption.get_global_rect())
	var parts: Array[Control] = [touch.aim().on_button, touch.aim().off_button, touch.ally().on_button,
			touch.ally().off_button, touch.ally().block, touch.header().shadow_button, touch.header().light_button,
			screen.get_node("Content/Volumes/TouchBgmName") as Control,
			screen.get_node("Content/Volumes/TouchSfxName") as Control]
	for volume: SettingsTouchVolume in touch.volumes():
		parts.append_array([volume.slider, volume.minus, volume.plus, volume.value_label] as Array[Control])
	for part: Control in parts:
		var rect: Rect2 = part.get_global_rect()
		if not game.encloses(rect) or rect.intersects(back):
			print("    %s %s（箱 %s・もどる %s）" % [part.name, rect, game, back])
			ok = false
	return ok


func _check_step() -> bool:
	var bgm: SettingsTouchVolume = _touch_of(_screen).volumes()[0]
	var settings: GameSettings = _screen.get_settings()
	var start: int = settings.bgm_volume
	await _tap(bgm.plus)
	var up: bool = settings.bgm_volume == start + GameSettings.VOLUME_STEP \
			and bgm.value_label.text == SettingsScreen.PERCENT_FORMAT % settings.bgm_volume \
			and _read_saved().bgm_volume == settings.bgm_volume
	for i: int in PRESS_TO_END:
		bgm.plus.pressed.emit()
	await _tap(bgm.plus)
	var top: bool = settings.bgm_volume == GameSettings.MAX_VOLUME and bgm.plus.disabled and not bgm.minus.disabled
	for i: int in PRESS_TO_END:
		bgm.minus.pressed.emit()
	var bottom: bool = settings.bgm_volume == 0 and bgm.minus.disabled and not bgm.plus.disabled \
			and bgm.value_label.text == SettingsScreen.PERCENT_FORMAT % 0 and _read_saved().bgm_volume == 0
	var sfx_start: int = settings.sfx_volume
	await _tap(_touch_of(_screen).volumes()[1].minus)
	var sfx: bool = settings.sfx_volume == sfx_start - GameSettings.VOLUME_STEP
	(_screen.get_node("%BgmSlider") as HSlider).value = float(start)
	if not (up and top and bottom and sfx):
		print("  −＋: ＋で上がる %s・100 で止まる %s・0 で止まる %s・効果音 %s" % [up, top, bottom, sfx])
	return up and top and bottom and sfx


func _check_recommended() -> bool:
	var touch: SettingsTouch = _touch_of(_screen)
	var look: SettingsTouchSlider = touch.volumes()[0].look
	var slider: HSlider = _screen.get_node("%BgmSlider") as HSlider
	var settings: GameSettings = _screen.get_settings()
	slider.value = float(GameSettings.DEFAULT_BGM_VOLUME)
	var ratio: float = float(GameSettings.DEFAULT_BGM_VOLUME) / float(GameSettings.MAX_VOLUME)
	var expected: float = SettingsTouchSlider.KNOB_RADIUS + ratio * (slider.size.x - SettingsTouchSlider.KNOB_RADIUS * 2.0)
	var placed: bool = is_equal_approx(look.recommended_x(), expected) \
			and is_equal_approx(look.knob_center().x, expected) and touch.volumes()[1].look.recommended_x() < 0.0
	var low: float = float(GameSettings.VOLUME_STEP * 3)
	slider.value = low
	await _tap_at(slider, Vector2(look.recommended_x(), slider.size.y * 0.5))
	# みぞを押して指を離したら、その場でファイルにも入る（つまみを離したときの保存の道を確かめる）。
	var jumped: bool = settings.bgm_volume == GameSettings.DEFAULT_BGM_VOLUME \
			and _read_saved().bgm_volume == GameSettings.DEFAULT_BGM_VOLUME
	slider.value = low
	var note_y: float = look.track_bottom() + SettingsTouchSlider.TICK_LENGTH + SettingsTouchSlider.NOTE_FONT_SIZE * 0.5
	await _tap_at(slider, Vector2(look.recommended_x(), note_y))
	var stayed: bool = settings.bgm_volume == int(low) and note_y > slider.size.y
	slider.value = float(GameSettings.DEFAULT_BGM_VOLUME)
	if not (placed and jumped and stayed):
		print("  おすすめ: 印の場所 %s（%.1f・%.1f）・みぞを押すと 70%% で保存 %s・字を押しても変わらない %s" % [placed,
				look.recommended_x(), expected, jumped, stayed])
	return placed and jumped and stayed


func _check_aim() -> bool:
	var aim: SettingsTouchAim = _touch_of(_screen).aim()
	var marks: Dictionary[Button, String] = _kit_of(_screen).look._marks
	var settings: GameSettings = _screen.get_settings()
	var first: bool = settings.aim_guide and marks.size() == 2 \
			and marks.get(aim.on_button, "") == SettingsTouchAim.CURRENT_NOTE
	await _tap(aim.off_button)
	var switched: bool = not settings.aim_guide and not RideAimLine.guide_enabled and marks.size() == 2 \
			and marks.get(aim.off_button, "") == SettingsTouchAim.CURRENT_NOTE and not _read_saved().aim_guide
	await _tap(aim.off_button)
	var same: bool = not settings.aim_guide
	var ally: bool = await _check_ally(settings, marks)
	await _tap(_screen.get_node("TouchBackButton") as Control)
	var closed: bool = not _screen.visible
	if not (first and switched and same and ally and closed):
		print("  エイム線: はじめの印 %s・入れかわる %s・いまの方は変わらない %s・味方の弾 %s・もどる %s" % [
				first, switched, same, ally, closed])
	return first and switched and same and ally and closed


func _check_ally(settings: GameSettings, marks: Dictionary[Button, String]) -> bool:
	var row: SettingsTouchAim = _touch_of(_screen).ally()
	var ok: bool = settings.ally_bullets_hit and marks.has(row.on_button) and not marks.has(row.off_button)
	await _tap(row.off_button)
	ok = ok and not settings.ally_bullets_hit and not Bullet.hits_allies and not _read_saved().ally_bullets_hit \
			and marks.has(row.off_button) and not marks.has(row.on_button) \
			and marks.has(_touch_of(_screen).aim().off_button)
	await _tap(row.on_button)
	return ok and settings.ally_bullets_hit and Bullet.hits_allies and _read_saved().ally_bullets_hit


func _check_pause() -> bool:
	_menu_toggles.clear()
	get_tree().paused = true
	_menu.open()
	(_menu.get_node("%SettingsButton") as Button).pressed.emit()
	await _wait(AFTER_LOCK_SECONDS)
	var touch: SettingsTouch = _touch_of(_menu_screen)
	var shown: bool = _check_hidden(_menu_screen) and _placed(_menu_screen)
	var settings: GameSettings = _menu_screen.get_settings()
	var saved_sfx: int = settings.sfx_volume
	var marks: Dictionary[Button, String] = _kit_of(_menu_screen).look._marks
	var loaded: bool = not settings.aim_guide and marks.get(touch.aim().off_button, "") == SettingsTouchAim.CURRENT_NOTE
	await _tap(touch.volumes()[1].plus)
	var stepped: bool = settings.sfx_volume == saved_sfx + GameSettings.VOLUME_STEP \
			and _read_saved().sfx_volume == settings.sfx_volume
	await _tap(_menu_screen.get_node("TouchBackButton") as Control)
	var expected_toggles: Array[bool] = [true, false]
	var back: bool = not _menu_screen.visible and _menu.visible and _menu_toggles == expected_toggles
	_menu.close()
	get_tree().paused = false
	if not (shown and loaded and stepped and back):
		print("  一時停止: 出し方 %s・保存した値と印 %s・＋ %s・もどる %s（%s）" % [shown, loaded, stepped, back, _menu_toggles])
	return shown and loaded and stepped and back


func _check_pc(before: Array, lazy: bool) -> bool:
	TouchControls.active = false
	await _frames(3)
	var after: Array = await _pc_snapshots()
	var same: bool = after == before
	for screen: SettingsScreen in [_screen, _menu_screen] as Array[SettingsScreen]:
		for part: CanvasItem in _touch_parts(screen):
			same = same and not part.is_visible_in_tree()
	(_title.get_node("%SettingsButton") as Button).pressed.emit()
	await _frames(2)
	var texts: bool = (_screen.get_node("Content/DisplayRow") as CanvasItem).visible \
			and (_screen.get_node("%AimGuideButton") as Button).text == SettingsScreen.AIM_GUIDE_OFF_TEXT \
			and (_screen.get_node("%BgmValue") as Label).text \
					== SettingsScreen.RECOMMENDED_FORMAT % GameSettings.DEFAULT_BGM_VOLUME
	_screen.close()
	if not (lazy and same and texts):
		print("  PC にもどす: タッチまで部品を作らない %s・元と同じ %s・PC の文 %s" % [lazy, same, texts])
		if after != before:
			print("    前: %s\n    後: %s" % [before, after])
	return lazy and same and texts


## 設定画面の PC の並べ方・見た目を、あとでくらべられる形で書き出す（タッチ用に足した部品は除く）。
func _snapshot(screen: SettingsScreen) -> Array:
	var dimmer: ColorRect = screen.get_node("Dimmer") as ColorRect
	var values: Array = [[screen.theme, dimmer.color, dimmer.offset_left, dimmer.offset_top, dimmer.offset_right,
			dimmer.offset_bottom, (screen.get_node("Content") as CanvasItem).modulate]]
	for node: Node in screen.find_children("*", "Control", true, false):
		var control: Control = node as Control
		if String(control.name).begins_with(TOUCH_PREFIX):
			continue
		var entry: Array = [control.name, control.visible, control.custom_minimum_size, control.modulate,
				control.has_theme_font_size_override(&"font_size"), control.get_theme_font_size(&"font_size")]
		for constant: StringName in [&"separation", &"h_separation", &"v_separation"]:
			entry.append(control.get_theme_constant(constant))
		if control is GridContainer:
			entry.append((control as GridContainer).columns)
		if control is HSlider:
			for item: StringName in SLIDER_ITEMS:
				entry.append_array([control.has_theme_stylebox_override(item), control.has_theme_icon_override(item)])
		if control is Button:
			entry.append_array([(control as Button).disabled, control.focus_mode])
		values.append(entry)
	return values


func _touch_parts(screen: SettingsScreen) -> Array[CanvasItem]:
	var parts: Array[CanvasItem] = []
	for node: Node in screen.find_children(TOUCH_PREFIX + "*", "Control", true, false):
		parts.append(node as CanvasItem)
	return parts


## 「−」と「＋」（BGM・効果音）。
func _step_buttons(touch: SettingsTouch) -> Array[Button]:
	var buttons: Array[Button] = []
	for volume: SettingsTouchVolume in touch.volumes():
		buttons.append_array([volume.minus, volume.plus] as Array[Button])
	return buttons


func _touch_of(screen: SettingsScreen) -> SettingsTouch:
	return screen.get_node("SettingsTouch") as SettingsTouch


func _kit_of(screen: SettingsScreen) -> TouchMenuKit:
	return screen.get_node("TouchMenuKit") as TouchMenuKit


func _read_saved() -> GameSettings:
	var settings: GameSettings = GameSettings.new(SETTINGS_PATH)
	settings.read()
	return settings


func _remove_files() -> void:
	for path: String in [SETTINGS_PATH, SAVE_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


## 明るさの差（WCAG のコントラスト比。1〜21）。
static func _contrast(a: Color, b: Color) -> float:
	var la: float = _luminance(a)
	var lb: float = _luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


static func _luminance(color: Color) -> float:
	var linear: Color = color.srgb_to_linear()
	return 0.2126 * linear.r + 0.7152 * linear.g + 0.0722 * linear.b


func _tap(control: Control) -> void:
	await _tap_at(control, control.size * 0.5)


## control の中の local の所を、指で押して離す（窓の位置で知らせる。Godot がマウスのふりの知らせも作る）。
func _tap_at(control: Control, local: Vector2) -> void:
	var point: Vector2 = control.get_global_transform_with_canvas() * local
	for pressed: bool in [true, false]:
		var touch: InputEventScreenTouch = InputEventScreenTouch.new()
		touch.position = get_tree().root.get_final_transform() * point
		touch.pressed = pressed
		Input.parse_input_event(touch)
		await _frames(2)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _result(ok: bool, label: String) -> Check:
	if not ok:
		print("  %s: NG" % label)
	return Check.OK if ok else Check.NG
