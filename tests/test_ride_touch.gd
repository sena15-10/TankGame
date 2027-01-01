extends Node
## タッチで遊ぶときの、スペシャルの「乗る戦車をえらぶ」画面（RideSelectTouch・RideTouchView）の確認用。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す（12面に着いたセーブで、まだ乗れない色もある状態）:
## ・並び: 色のマスが 5列×3段で、148×76 以上・すきま 20〜24・ゲームの画面の中。名前がマスに入る。見出しがタッチの言葉
## ・1回目: 別の色を1回タップすると、選ばれて性能が出るが、決まらない（選ぶ前は「前回」の札がない）
## ・すぐの2回目: 0.4 秒たたずに同じマスをもう一度タップしても、決まらない
## ・ゆっくり2回目: 0.4 秒すぎてからもう一度タップすると決まり、性能を決める段になって、「つぎへ」「決定」で相手の段になる
## ・もどる: 相手の段の左上の「もどる」で敵の強さ、さらに押すと色の段にもどる。すばやく2回押しても、2段はもどらない
## ・これにする: マスを選んで「これにする」を押すと決まる
## ・乗れない色: 灰色のマスで、乗れるようになる面が出る。選ぶと欄に条件が出て、ボタンは「まだ乗れない」で押せない。
## 　もう一度タップしても決まらない
## ・カード: 相手のカードの説明が、PC の説明と同じ文で、文の切れ目で改行してカードの中に収まる（それ以上は
## 　折り返さない）。どちらも黄色ではない。タップで決まる
## ・前回: 前に乗った色が、開いたときに選ばれていて「前回」の札が付く。1回タップしても決まらない
## ・前回のまま: 別の色を決めて、難易度の画面から「もどる」で相手の段→色の段へもどっても、「前回」の札は前に
## 　決めた色のまま（いま決めたばかりの色に付けかえない）
## ・16:9: 帯が狭い窓でも、マス・欄・カード・見出しがゲームの画面に入り、左上の「もどる」に重ならない
## ・キーにもどす: 画面を出したまま、タッチからキーにもどすと、タッチで選んでいた色の PC のボタンが選ばれている
## ・PC にもどす: マウスを使ったことにすると、PC の並べ方がタッチにする前とまったく同じにもどる
## タッチかどうかは、画面をさわったときと同じく TouchControls.active で切りかえる。

enum Check { WAITING, OK, NG }

const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const CHECK_NAMES: Array[String] = ["並び", "1回目", "すぐの2回目", "ゆっくり2回目", "もどる", "これにする", "乗れない色",
		"カード", "前回", "前回のまま", "16:9", "キーにもどす", "PC にもどす"]
const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const WIDE_WINDOW: Vector2i = Vector2i(2340, 1080)
const NARROW_WINDOW: Vector2i = Vector2i(1920, 1080)
## 本物の設定・セーブ・記録を書きかえないよう、確かめる間だけ使うファイル。
const SETTINGS_PATH: String = "user://test_ride_touch_settings.cfg"
const SAVE_PATH: String = "user://test_ride_touch_save.cfg"
const RECORD_PATH: String = "user://test_ride_touch_records.cfg"
const TUNING_PATH: String = "user://test_ride_touch_special.cfg"
const REACHED_STAGE: int = 12
const PICK_TYPE: String = "brown"
const LOCKED_TYPE: String = "darkred"
## 「前回のまま」と「キーにもどす」で選ぶ、乗れる色（PICK_TYPE とは別の色）。
const OTHER_TYPE: String = "blue"
const FOCUS_TYPE: String = "yellow"
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)
const AFTER_LOCK_SECONDS: float = TouchMenuKit.LOCK_SECONDS + 0.15
const SLOW_SECOND_TAP: float = RideSelectTouch.SECOND_TAP_MIN_SECONDS + 0.05
const MIN_CELL_SIZE: Vector2 = Vector2(148.0, 76.0)
const MIN_GAP: float = 20.0
const MAX_GAP: float = 24.0
const MIN_TOUCH_HEIGHT: float = 76.0
const GAME_RECT: Rect2 = Rect2(Vector2.ZERO, WideFrame.GAME_SIZE)

var _label: Label = null
var _title: Title = null
var _ride: RideSelect = null
## 決まった [色, ランダムか]（決まった順）。
var _decided: Array[Array] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	TouchControls.active = false
	GameStart.ride_type = ""
	get_window().size = WIDE_WINDOW
	_clean_up()
	var save: SaveData = SaveData.new(SAVE_PATH)
	save.reached_stage = REACHED_STAGE
	save.write()
	_title = TITLE_SCENE.instantiate() as Title
	_title.game_scene_path = ""
	_title.stage_maker_scene_path = ""
	_title.tutorial_scene_path = ""
	_title.settings_path = SETTINGS_PATH
	_title.save_path = SAVE_PATH
	_title.record_path = RECORD_PATH
	# 本物と同じく窓のいちばん上に置く（WideFrame がゲームの画面の箱に合わせるため）。
	get_tree().root.add_child.call_deferred(_title)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_label = Label.new()
	_label.position = LABEL_POSITION
	layer.add_child(_label)
	await _frames(6)
	_ride = _title.get_node("RideSelect") as RideSelect
	_ride.tune_screen().tuning_path = TUNING_PATH
	_ride.ride_selected.connect(func(type: String, random: bool) -> void: _decided.append([type, random]))
	var before: Array = await _pc_snapshot()
	TouchControls.active = true
	await _frames(3)
	var checks: Array[Check] = []
	checks.append(_result(await _check_grid(), 0))
	checks.append(_result(await _check_first_tap(), 1))
	checks.append(_result(await _check_quick_tap(), 2))
	checks.append(_result(await _check_slow_tap(), 3))
	checks.append(_result(await _check_back(), 4))
	checks.append(_result(await _check_decide_button(), 5))
	checks.append(_result(await _check_locked(), 6))
	checks.append(_result(await _check_cards(), 7))
	checks.append(_result(await _check_previous(), 8))
	checks.append(_result(await _check_previous_kept(), 9))
	checks.append(_result(await _check_narrow(), 10))
	checks.append(_result(await _check_key_focus(), 11))
	checks.append(_result(await _check_pc(before), 12))
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s" % [CHECK_NAMES[index], CHECK_PLAIN[checks[index]]])
	_label.text = "タッチの乗る戦車をえらぶ画面の確認: " + " / ".join(parts)
	print(_label.text)
	_clean_up()
	GameStart.ride_type = ""
	GameStart.random_enemies = false
	GameStart.mode = GameStart.Mode.TRIAL


func _check_grid() -> bool:
	_title._on_special_button_pressed()
	await _wait(AFTER_LOCK_SECONDS)
	var cells: Array[RideColorCell] = []
	cells.assign(_view().cells.values())
	var xs: Dictionary[float, bool] = {}
	var ys: Dictionary[float, bool] = {}
	var ok: bool = cells.size() == 15
	for cell: RideColorCell in cells:
		xs[cell.position.x] = true
		ys[cell.position.y] = true
		var label: String = Constants.ENEMY_LABELS[cell.tank_type]
		ok = ok and cell.size.x >= MIN_CELL_SIZE.x and cell.size.y >= MIN_CELL_SIZE.y and cell.visible \
				and GAME_RECT.encloses(Rect2(cell.position, cell.size)) and RideColorCell.TEXT_FONT_SIZE >= 22 \
				and cell.text_width(label) <= cell.size.x - TouchMenuLook.MARK_BORDER_WIDTH * 2.0
	var gaps: bool = _gaps_ok(xs.keys(), MIN_CELL_SIZE.x) and _gaps_ok(ys.keys(), MIN_CELL_SIZE.y)
	var panel: Rect2 = Rect2(_view().panel.position, _view().panel.size)
	var decide: Button = _view().panel.decide_button()
	var texts: bool = _view().heading.text == RideTouchView.COLOR_HEADING \
			and not (_ride.get_node("Content") as CanvasItem).is_visible_in_tree()
	var fits: bool = GAME_RECT.encloses(panel) and decide.size.y >= MIN_TOUCH_HEIGHT
	if not (ok and xs.size() == 5 and ys.size() == 3 and gaps and texts and fits):
		print("  並び: マス %s・5列 %d・3段 %d・すきま %s・見出し %s・欄 %s" % [ok, xs.size(), ys.size(), gaps, texts, fits])
	return ok and xs.size() == 5 and ys.size() == 3 and gaps and texts and fits


func _check_first_tap() -> bool:
	var no_note: bool = _notes().is_empty()
	var first_selected: bool = _cell(Constants.ENEMY_ORDER[0]).selected
	await _tap(_cell(PICK_TYPE))
	var shown: String = _view().panel.shown_text()
	var selected: bool = _cell(PICK_TYPE).selected and not _cell(Constants.ENEMY_ORDER[0]).selected
	var stays: bool = _at_colors() and _decided.is_empty()
	var detail: bool = shown.contains("茶") and shown.contains("速さ 1.5 マス/秒") and shown.contains("弾の速さ 4.8 マス/秒")
	if not (no_note and first_selected and selected and stays and detail):
		print("  1回目: 札なし %s・はじめは灰 %s・選ぶ %s・決まらない %s・性能 %s（%s）" % [no_note, first_selected, selected,
				stays, detail, shown])
	return no_note and first_selected and selected and stays and detail


func _check_quick_tap() -> bool:
	await _tap(_cell(PICK_TYPE))
	return _at_colors() and _decided.is_empty()


func _check_slow_tap() -> bool:
	await _wait(SLOW_SECOND_TAP)
	await _tap(_cell(PICK_TYPE))
	var tuning: bool = _ride.tune_screen().visible
	await _pass_tune()
	var ok: bool = tuning and not _at_colors() and _ride._type == PICK_TYPE and _view().cards[0].visible \
			and _view().sub_label.text == RideTouchView.RIDE_FORMAT % Constants.ENEMY_LABELS[PICK_TYPE]
	if not ok:
		print("  ゆっくり2回目: 段 %s・色 %s・乗る戦車「%s」" % [_ride._step, _ride._type, _view().sub_label.text])
	return ok


func _check_back() -> bool:
	await _wait(AFTER_LOCK_SECONDS)
	# 「もどる」をすばやく2回押す。2回目は、段が変わってすぐの押せない時間なので、画面は閉じない。
	await _tap(_back_button())
	await _tap(_back_button())
	var at_foes: bool = _ride.tune_screen().visible and _ride.tune_screen().page == RideTuneScreen.Page.FOES
	await _back_from_tune()
	var ok: bool = at_foes and _ride.visible and _at_colors() and _cell(PICK_TYPE).selected
	await _wait(AFTER_LOCK_SECONDS)
	return ok


func _check_decide_button() -> bool:
	var unlocks: StageMakerUnlocks = StageMakerUnlocks.from_save(SAVE_PATH, RECORD_PATH)
	var pick: String = RideTank.ridable_types(unlocks).back()
	await _tap(_cell(pick))
	await _tap(_view().panel.decide_button())
	await _pass_tune()
	var ok: bool = not _at_colors() and _ride._type == pick and _decided.is_empty()
	await _tap(_back_button())
	await _back_from_tune()
	await _wait(AFTER_LOCK_SECONDS)
	if not ok:
		print("  これにする: %s を選んで押したあと 段 %s・色 %s" % [pick, _ride._step, _ride._type])
	return ok and _at_colors()


func _check_locked() -> bool:
	var cell: RideColorCell = _cell(LOCKED_TYPE)
	var grey: bool = cell.locked and cell.unlock_text == StageMakerUnlocks.EXTRA_CLEAR_TEXT \
			and (cell.get_theme_stylebox(&"normal") as StyleBoxFlat).bg_color == RideColorCell.LOCKED_COLOR
	await _tap(cell)
	var decide: Button = _view().panel.decide_button()
	var shown: String = _view().panel.shown_text()
	var panel: bool = cell.selected and cell.locked and decide.disabled \
			and decide.text == RideDetailPanel.LOCKED_BUTTON_TEXT and shown.contains("EX-10をクリアすると選べます")
	await _wait(SLOW_SECOND_TAP)
	await _tap(cell)
	await _tap(decide)
	var stays: bool = _at_colors() and _ride._type != LOCKED_TYPE and _decided.is_empty()
	if not (grey and panel and stays):
		print("  乗れない色: 灰色と条件 %s・欄 %s（%s）・決まらない %s" % [grey, panel, shown, stays])
	return grey and panel and stays


func _check_cards() -> bool:
	await _tap(_cell(PICK_TYPE))
	await _tap(_view().panel.decide_button())
	await _pass_tune()
	var ok: bool = _view().cards.size() == 2 \
			and RideTouchView.CARD_DETAILS[0].replace("\n", "") == RideSelect.STAGES_DETAIL \
			and RideTouchView.CARD_DETAILS[1].replace("\n", "") == RideSelect.RANDOM_DETAIL
	for card_index: int in _view().cards.size():
		var card: Button = _view().cards[card_index]
		var card_rect: Rect2 = card.get_global_rect().grow(0.5)
		for part: String in ["Texts/Title", "Texts/Detail"]:
			var label: Label = card.get_node(part) as Label
			ok = ok and card_rect.encloses(label.get_global_rect()) \
					and label.get_visible_line_count() == label.get_line_count()
		var lines: int = (card.get_node("Texts/Detail") as Label).get_line_count()
		ok = ok and lines == RideTouchView.CARD_DETAILS[card_index].count("\n") + 1 \
				and (card.get_theme_stylebox(&"normal") as StyleBoxFlat).bg_color == HudButton.CARD_COLOR
		if not ok:
			print("  カード: %s の説明 %d 行・枠 %s" % [card.name, lines, card_rect])
	await _tap(_view().cards[1])
	var decided: bool = _decided.size() == 1 and _decided[0] == [PICK_TYPE, true] and not _ride.visible
	if not decided:
		print("  カード: 決まった %s" % [_decided])
	return ok and decided


func _check_previous() -> bool:
	(_title.get_node("DifficultySelect") as Control).hide()
	_title._on_special_button_pressed()
	await _wait(AFTER_LOCK_SECONDS)
	var notes: Dictionary[String, String] = _notes()
	var marked: bool = _cell(PICK_TYPE).selected and notes.size() == 1 and notes.get(PICK_TYPE, "") == "前回"
	await _tap(_cell(PICK_TYPE))
	var stays: bool = _at_colors() and _decided.size() == 1
	if not (marked and stays):
		print("  前回: 印 %s（%s）・1回では決まらない %s" % [marked, notes, stays])
	return marked and stays


## いまは色の段（前回 = PICK_TYPE）。別の色を決めて相手も決め、難易度の画面の「もどる」で相手の段から開き直し、
## 色の段へもどる。終わったら色の段を出したままにする（次の確認がそこから始まるため）。
func _check_previous_kept() -> bool:
	await _tap(_cell(OTHER_TYPE))
	await _tap(_view().panel.decide_button())
	await _pass_tune()
	await _tap(_view().cards[0])
	await _frames(2)
	var difficulty: Control = _title.get_node("DifficultySelect") as Control
	var went_on: bool = difficulty.visible and GameStart.ride_type == OTHER_TYPE
	difficulty.hide()
	_title._on_difficulty_select_cancelled()
	await _wait(AFTER_LOCK_SECONDS)
	await _tap(_back_button())
	await _back_from_tune()
	await _wait(AFTER_LOCK_SECONDS)
	var notes: Dictionary[String, String] = _notes()
	var kept: bool = _at_colors() and notes.size() == 1 and notes.get(PICK_TYPE, "") == "前回" \
			and _cell(OTHER_TYPE).selected
	if not (went_on and kept):
		print("  前回のまま: 難易度の画面へ進む %s・札 %s・%s を選んだまま %s" % [went_on, notes, OTHER_TYPE,
				_cell(OTHER_TYPE).selected])
	return went_on and kept


## タッチで画面を出して色を選び、出したままキーにもどす。その色の PC のボタンが、見えていて選ばれていること。
func _check_key_focus() -> bool:
	_title._on_special_button_pressed()
	await _wait(AFTER_LOCK_SECONDS)
	await _tap(_cell(FOCUS_TYPE))
	TouchControls.active = false
	await _frames(3)
	var focused: Control = get_viewport().gui_get_focus_owner()
	var expected: Node = _ride.get_node("%ColorGrid/" + RideSelect.COLOR_BUTTON_NAME % FOCUS_TYPE)
	var ok: bool = focused == expected and focused.is_visible_in_tree()
	if not ok:
		print("  キーにもどす: 選ばれているのは %s（%s のはず）" % [focused, expected])
	_ride._go_back()
	TouchControls.active = true
	await _frames(3)
	return ok and not _ride.visible


func _check_narrow() -> bool:
	get_window().size = NARROW_WINDOW
	await _frames(4)
	var back: Rect2 = _back_rect()
	var inside: bool = back.end.x > 0.0
	var rects: Array[Rect2] = [_text_rect(_view().heading), _text_rect(_view().sub_label),
			Rect2(_view().panel.position, _view().panel.size)]
	for cell: RideColorCell in _view().cells.values():
		rects.append(Rect2(cell.position, cell.size))
	await _tap(_view().panel.decide_button())
	await _pass_tune()
	rects.append_array([_text_rect(_view().heading), _text_rect(_view().sub_label)] as Array[Rect2])
	for card: Button in _view().cards:
		rects.append(Rect2(card.position, card.size))
	var ok: bool = inside
	for rect: Rect2 in rects:
		ok = ok and GAME_RECT.encloses(rect) and not rect.intersects(back)
		if not (GAME_RECT.encloses(rect) and not rect.intersects(back)):
			print("  16:9: %s が、はみ出すか「もどる」（%s）に重なる" % [rect, back])
	await _tap(_back_button())
	await _back_from_tune()
	await _wait(AFTER_LOCK_SECONDS)
	await _tap(_back_button())
	await _frames(2)
	get_window().size = WIDE_WINDOW
	await _frames(4)
	return ok and not _ride.visible


func _check_pc(before: Array) -> bool:
	TouchControls.active = false
	await _frames(3)
	var hidden: bool = not _view().visible
	for part: String in ["TouchBackButton", "TouchBackCaption", "TouchLockBlocker"]:
		hidden = hidden and not (_ride.get_node(part) as CanvasItem).visible
	var after: Array = await _pc_snapshot()
	if not (hidden and after == before):
		print("  PC にもどす: タッチの部品を隠す %s・元と同じ %s\n    前: %s\n    後: %s" % [hidden, after == before,
				before, after])
	return hidden and after == before


## PC で画面を開いて、並べ方をくらべられる形で書き出し、閉じる（タッチで足した部品は数えない）。
func _pc_snapshot() -> Array:
	_title._on_special_button_pressed()
	await _frames(3)
	var dimmer: ColorRect = _ride.get_node("Dimmer") as ColorRect
	var values: Array = [_ride.theme, dimmer.color, dimmer.offset_left, dimmer.offset_top, dimmer.offset_right,
			dimmer.offset_bottom, (_ride.get_node("Content") as CanvasItem).modulate]
	for node: Node in _ride.find_children("*", "Control", true, false):
		var control: Control = node as Control
		var path: String = String(_ride.get_path_to(control))
		# 性能を決める画面は、開くたびに自分で並べ直すので、数えない（隠れたまま）。
		if path.begins_with("Touch") or path.begins_with("RideTuneScreen") or control.name == &"DetailLabel":
			continue
		values.append([path, control.visible, control.size, control.custom_minimum_size, control.modulate,
				control.get_theme_font_size("font_size"), control.get_theme_constant("separation"),
				control.get("text")])
	_ride._go_back()
	await _frames(2)
	return values


## 性能と敵の強さを、変えずに「つぎへ」「決定」で通りすぎる。
func _pass_tune() -> void:
	for step: int in 2:
		await _wait(AFTER_LOCK_SECONDS)
		await _tap(_ride.tune_screen().get_node("Content/GoButton") as Control)
	await _wait(AFTER_LOCK_SECONDS)


## 敵の強さから、性能・色の段へ、左上の「もどる」でもどる。
func _back_from_tune() -> void:
	for step: int in 2:
		await _wait(AFTER_LOCK_SECONDS)
		await _tap(_ride.tune_screen().get_node("TouchBackButton") as Control)


func _gaps_ok(starts: Array, cell_length: float) -> bool:
	starts.sort()
	for index: int in range(1, starts.size()):
		var gap: float = float(starts[index]) - float(starts[index - 1]) - cell_length
		if gap < MIN_GAP or gap > MAX_GAP:
			return false
	return true


func _view() -> RideTouchView:
	return (_ride.get_node("RideSelectTouch") as RideSelectTouch).view()


func _cell(type: String) -> RideColorCell:
	return _view().cells[type]


func _notes() -> Dictionary[String, String]:
	var notes: Dictionary[String, String] = {}
	for type: String in _view().cells:
		if not _cell(type).note.is_empty():
			notes[type] = _cell(type).note
	return notes


func _at_colors() -> bool:
	return _ride.visible and _ride._step == RideSelect.Step.COLOR


func _back_button() -> Button:
	return _ride.get_node("TouchBackButton") as Button


## 左上の「もどる」と、その下の字幕を合わせた場所（ゲームの画面の座標）。
func _back_rect() -> Rect2:
	var caption: Control = _ride.get_node("TouchBackCaption") as Control
	return Rect2(_back_button().position, _back_button().size).merge(Rect2(caption.position, caption.size))


## ラベルの字が実際に出ている所（まん中にそろえた字の幅だけ）。
func _text_rect(label: Label) -> Rect2:
	var font_size: int = label.get_theme_font_size("font_size")
	var width: float = label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	return Rect2(label.position + Vector2((label.size.x - width) * 0.5, 0.0), Vector2(width, label.size.y))


## control のまん中を、指で押して離す（窓の位置で知らせる。Godot がマウスのふりの知らせも作る）。
func _tap(control: Control) -> void:
	var center: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	for pressed: bool in [true, false]:
		var touch: InputEventScreenTouch = InputEventScreenTouch.new()
		touch.position = get_tree().root.get_final_transform() * center
		touch.pressed = pressed
		Input.parse_input_event(touch)
		await _frames(2)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _result(ok: bool, index: int) -> Check:
	if not ok:
		print("  %s: NG" % CHECK_NAMES[index])
	return Check.OK if ok else Check.NG


func _clean_up() -> void:
	for path: String in [SETTINGS_PATH, SAVE_PATH, RECORD_PATH, TUNING_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
