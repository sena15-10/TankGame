extends "res://tests/test_my_stages.gd"
## 作ったステージの一覧（MyStages。仕様書 8-2）の、タッチで遊ぶときの確認用。PC の確認（test_my_stages.gd）と同じ
## ステージを使い、スマホの形の窓で、次のことを自動で調べて OK / NG を出す:
## ・並び: ≡ の「ステージメイク」で開く。ボタンが大きく、「遊ぶ」は黄色。「<」と ≡ が中身に重ならない（帯の広い窓と狭い窓）
## ・タップ: 開いてすぐは押せない。そのあとは、「遊ぶ」「編集」「＋ 新しく作る」が指で押せる
## ・なぞる: ボタン・絵・行の間のどこからなぞっても一覧が動き、ボタンは押されない。小さくずれただけなら押したことになる
## ・止める: 指ではじいて流れている一覧を、ボタンの上で止めても、ボタンは押したことにならない。止まってからなら押せる
## ・1人: パッドがなければ、2人まで遊べるステージも、人数をえらばずに1人で始まる
## ・もどる: 「<」でも Android の「戻る」でも閉じて、≡ が出る。遊んだあとは、下のほうのステージでも、見える所に出して
## 　選んでおく
## ・PC にもどす: キーやマウスを使うと、大きさと見た目が、タッチにする前とまったく同じにもどる。なぞって見ていた所からは
## 　動かない。PC からタッチにかわると行が高くなるが、選んでいる行は見えたまま

## 横長のスマホ（帯が広い）と、16:9 のスマホ（帯が狭い）。
const WIDE_WINDOW: Vector2i = Vector2i(2340, 1080)
const NARROW_WINDOW: Vector2i = Vector2i(1920, 1080)
## 指で押すボタンの高さの下限（ゲームの画面の px）。スマホで 7 mm くらいになる大きさ。
const MIN_TOUCH_HEIGHT: float = 70.0
const TOUCH_PARTS: Array[String] = ["TouchBackButton", "TouchBackCaption", "TouchLockBlocker"]
## 押せない時間（TouchMenuKit.LOCK_SECONDS）が終わるまで待つ時間（秒）。
const AFTER_LOCK_SECONDS: float = TouchMenuKit.LOCK_SECONDS + 0.2
const DRAG_STEPS: int = 10
const DRAG_DISTANCE: float = 160.0
## 指ではじくときに動かす長さ（px）。離したあと、一覧の下のはしに着く前に、しばらく流れる速さになる。
const FLICK_DISTANCE: float = 80.0
## 指で押すときの、小さなずれ（px）。
const SLIP_DISTANCE: float = 6.0
const NOTHING: String = "（まだ）"

var _pc_look: Array = []


func _checks() -> Array[Array]:
	return [["並び", _check_layout], ["タップ", _check_taps], ["なぞる", _check_drags],
			["止める", _check_stop_flick], ["1人", _check_solo],
			["もどる", _check_back], ["PC にもどす", _check_pc_look]]


func _heading() -> String:
	return "作ったステージの一覧（タッチ）"


func _window_size() -> Vector2i:
	return WIDE_WINDOW


func _exit_tree() -> void:
	TouchControls.active = false
	Input.emulate_touch_from_mouse = false
	super()


func _check_layout() -> bool:
	await _new_title()
	_stages().open("")
	await _frames(3)
	_pc_look = _look()
	_stages()._back()
	await _set_touch(true)
	(_title.get_node("TouchMenuButton") as Button).pressed.emit()
	await _frames(2)
	(_title.get_node("TitleTouchMenu").find_child("StageMakeButtonRow", true, false) as Button).pressed.emit()
	await _frames(4)
	var opened: bool = _stages().visible and not (_title.get_node("TitleTouchMenu") as CanvasItem).visible \
			and not (_title.get_node("TouchMenuButton") as CanvasItem).visible
	var wide: String = _layout_problem()
	get_window().size = NARROW_WINDOW
	await _frames(4)
	var narrow: String = _layout_problem()
	get_window().size = WIDE_WINDOW
	await _frames(4)
	var ok: bool = opened and wide.is_empty() and narrow.is_empty()
	if not ok:
		print("  並び: ≡ から開く %s・広い帯「%s」・狭い帯「%s」" % [opened, wide, narrow])
	return ok


## 並べ方のおかしい所（なければ空）。
func _layout_problem() -> String:
	var problems: PackedStringArray = PackedStringArray()
	var view: Rect2 = get_viewport().get_visible_rect()
	var list_rect: Rect2 = _screen_rect(_list())
	var new_button: Button = _stages().get_node("Content/ToolRow/NewButton") as Button
	for path: String in ["TouchBackButton", "TouchBackCaption"]:
		var part: Control = _stages().get_node(path) as Control
		var rect: Rect2 = _screen_rect(part)
		if not part.visible or not view.encloses(rect):
			problems.append("%s が見えない" % path)
		if rect.intersects(list_rect) or rect.intersects(_screen_rect(new_button)):
			problems.append("%s が中身に重なる" % path)
	if (_stages().get_node("Content/BackButton") as Control).visible:
		problems.append("PC の「もどる」が残る")
	if new_button.size.y < MIN_TOUCH_HEIGHT or not view.encloses(_screen_rect(new_button)):
		problems.append("新しく作る %s" % new_button.size)
	if not view.encloses(list_rect):
		problems.append("一覧が窓からはみ出す %s" % list_rect)
	var whole_rows: int = 0
	for row: MyStageRow in _all_rows():
		if list_rect.encloses(_screen_rect(row)):
			whole_rows += 1
		if row.size.x > _list().size.x:
			problems.append("%s の幅 %s" % [row.entry.file_name, row.size.x])
		for label: Node in row.find_children("*", "Label", true, false):
			if (label as Label).get_line_count() != 1:
				problems.append("%s の字が2行" % row.entry.file_name)
		for button: Button in row.buttons():
			if button.has_theme_stylebox_override(&"normal") != (button == row.play_button):
				problems.append("%s の %s が PC の見た目のまま" % [row.entry.file_name, button.text])
			if button.size.y < MIN_TOUCH_HEIGHT:
				problems.append("%s の %s が小さい %s" % [row.entry.file_name, button.text, button.size])
		if row.play_button != null and _is_yellow(row.play_button) != not row.play_button.disabled:
			problems.append("%s の「遊ぶ」の色" % row.entry.file_name)
	if whole_rows < 3:
		problems.append("見える行が %d" % whole_rows)
	return "、".join(problems)


func _check_taps() -> bool:
	_clear_choice()
	_stages()._back()
	await _wait(AFTER_LOCK_SECONDS)
	_stages().open("")
	await _frames(2)
	var play_button: Button = _row("my_stage_07.txt").play_button
	await _tap(play_button)
	var locked: bool = GameStart.my_stage_path == NOTHING
	await _wait(AFTER_LOCK_SECONDS)
	await _tap(play_button)
	var played: bool = GameStart.my_stage_path == _path("my_stage_07.txt") and GameStart.player_count == 1
	_clear_choice()
	await _tap(_row("my_stage_06.txt").edit_button)
	var edited: bool = GameStart.edit_stage_path == _path("my_stage_06.txt") and GameStart.my_stage_path == NOTHING
	_clear_choice()
	await _tap(_stages().get_node("Content/ToolRow/NewButton") as Button)
	var made: bool = GameStart.edit_stage_path.is_empty() and GameStart.my_stage_path == NOTHING
	var ok: bool = locked and played and edited and made
	if not ok:
		print("  タップ: 開いてすぐは押せない %s・遊ぶ %s・編集 %s・新しく作る %s" % [locked, played, edited, made])
	return ok


func _check_drags() -> bool:
	# ふつうの PC では、指で動かす機能が止まっているので、タッチの画面がある機械のふりをする。
	Input.emulate_touch_from_mouse = true
	_clear_choice()
	var row: MyStageRow = _row("my_stage_06.txt")
	var starts: Dictionary[String, Callable] = {
		"遊ぶ": func() -> Vector2: return _screen_rect(row.play_button).get_center(),
		"編集": func() -> Vector2: return _screen_rect(row.edit_button).get_center(),
		"絵": func() -> Vector2: return _screen_rect(row._thumb).get_center(),
		"名前": func() -> Vector2: return _screen_rect(row._name_label).get_center(),
		"行の間": func() -> Vector2: return _screen_rect(row).position + Vector2(200.0, -MyStageList.ROW_SEPARATION * 0.5),
	}
	var moved: PackedStringArray = PackedStringArray()
	for from: String in starts:
		_list().scroll_vertical = 0
		await _frames(2)
		await _drag(starts[from].call() as Vector2, DRAG_DISTANCE)
		if _list().scroll_vertical < DRAG_DISTANCE * 0.5:
			moved.append("%s %d" % [from, _list().scroll_vertical])
		await _wait(0.5)
	var nothing_pressed: bool = GameStart.my_stage_path == NOTHING and GameStart.edit_stage_path == NOTHING
	_list().scroll_vertical = 0
	await _frames(2)
	await _drag(_screen_rect(row.play_button).get_center(), SLIP_DISTANCE)
	var slip: bool = GameStart.my_stage_path == _path("my_stage_06.txt") and _list().scroll_vertical == 0
	Input.emulate_touch_from_mouse = false
	var ok: bool = moved.is_empty() and nothing_pressed and slip
	if not ok:
		print("  なぞる: 動かない所 %s・押したことにならない %s・小さなずれは押したこと %s" % [moved, nothing_pressed, slip])
	return ok


func _check_stop_flick() -> bool:
	Input.emulate_touch_from_mouse = true
	_clear_choice()
	_list().scroll_vertical = 0
	await _frames(2)
	await _drag(_screen_rect(_row("my_stage_06.txt").play_button).get_center(), FLICK_DISTANCE)
	var released: int = _list().scroll_vertical
	await _frames(2)
	var flowing: bool = _list().scroll_vertical > released
	var target: Button = null
	for row: MyStageRow in _list().rows_with_buttons():
		if target == null and _screen_rect(_list()).encloses(_screen_rect(row)):
			target = row.edit_button
	await _tap(target)
	var stopped_at: int = _list().scroll_vertical
	await _frames(10)
	var stopped: bool = _list().scroll_vertical == stopped_at
	var nothing: bool = GameStart.edit_stage_path == NOTHING and GameStart.my_stage_path == NOTHING
	await _tap(target)
	var pressed: bool = GameStart.edit_stage_path != NOTHING
	Input.emulate_touch_from_mouse = false
	var ok: bool = flowing and stopped and nothing and pressed
	if not ok:
		print("  止める: 流れている %s・止まる %s・押したことにならない %s・止まってからは押せる %s" % [
				flowing, stopped, nothing, pressed])
	return ok


func _check_solo() -> bool:
	_clear_choice()
	_list().ensure_control_visible(_row(TWO_PLAYER_FILE))
	await _frames(2)
	await _tap(_row(TWO_PLAYER_FILE).play_button)
	await _frames(2)
	if not Input.get_connected_joypads().is_empty():
		# パッドがつながっている PC では、人数の画面が出るのが正しい。
		var asked: bool = _stages()._is_choosing_players() and GameStart.my_stage_path == NOTHING
		_stages()._player_select.hide()
		_stages()._close_player_select()
		await _wait(AFTER_LOCK_SECONDS)
		return asked
	var ok: bool = GameStart.my_stage_path == _path(TWO_PLAYER_FILE) and GameStart.player_count == 1 \
			and not _stages()._is_choosing_players() and (_stages().get_node("TouchBackButton") as Control).visible
	if not ok:
		print("  1人: ファイル %s・人数 %d・人数の画面 %s" % [GameStart.my_stage_path, GameStart.player_count,
				_stages()._is_choosing_players()])
	await _wait(AFTER_LOCK_SECONDS)
	return ok


func _check_back() -> bool:
	await _tap(_stages().get_node("TouchBackButton") as Button)
	var closed: bool = not _stages().visible
	await _wait(TitleTouchLayout.MENU_BUTTON_DELAY + 0.15)
	var menu_back: bool = (_title.get_node("TouchMenuButton") as CanvasItem).visible
	_stages().open("")
	await _wait(AFTER_LOCK_SECONDS)
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(3)
	var closed_by_android: bool = not _stages().visible and TouchTexts.prefers_touch()
	# 遊び終わったあとのタイトル。はじめからタッチのときは、行の高さが、一覧を開いたあとで変わる。
	GameStart.opens_my_stages = true
	GameStart.my_stage_path = _path("my_stage_01.txt")
	await _new_title()
	await _frames(6)
	var row: MyStageRow = _row("my_stage_01.txt")
	var shown: bool = _stages().visible and _focused() == row.play_button \
			and _screen_rect(_list()).grow(1.0).encloses(_screen_rect(row))
	var ok: bool = closed and menu_back and closed_by_android and shown
	if not ok:
		print("  もどる: 「<」で閉じる %s・≡ が出る %s・Android の「戻る」 %s・遊んだステージが見える %s（一覧 %s・行 %s）" % [
				closed, menu_back, closed_by_android, shown, _screen_rect(_list()), _screen_rect(row)])
	return ok


func _check_pc_look() -> bool:
	await _wait(AFTER_LOCK_SECONDS)
	# いちばん上の行を選んだまま、指で下のほうを見ていたところで、マウスを動かしたとき。
	_list().select(_path("my_stage_07.txt"))
	await _frames(3)
	_list().scroll_vertical = roundi(DRAG_DISTANCE)
	await _frames(2)
	await _set_touch(false)
	var stayed: bool = _list().scroll_vertical > 0
	var parts_hidden: bool = true
	for path: String in TOUCH_PARTS:
		var part: CanvasItem = _stages().get_node_or_null(path) as CanvasItem
		parts_hidden = parts_hidden and (part == null or not part.visible)
	var after: Array = _look()
	var lowest: MyStageRow = _row("my_stage_01.txt")
	_list().select(lowest.entry.path)
	await _frames(3)
	await _set_touch(true)
	var kept: bool = _is_shown(lowest)
	await _set_touch(false)
	var ok: bool = parts_hidden and after == _pc_look and stayed and kept
	if not ok:
		print("  PC にもどす: タッチの部品が消える %s・元と同じ %s・見ていた所のまま %s・選んでいる行が見えたまま %s" % [
				parts_hidden, after == _pc_look, stayed, kept])
		for i: int in mini(after.size(), _pc_look.size()):
			if after[i] != _pc_look[i]:
				print("    前 %s\n    後 %s" % [_pc_look[i], after[i]])
	return ok


## PC のときの見た目を、あとでくらべられる形で書き出す（スクロールと選んでいる行は、くらべない）。
func _look() -> Array:
	var stages: MyStages = _stages()
	var dimmer: ColorRect = stages.get_node("Dimmer") as ColorRect
	var values: Array = [[stages.theme, dimmer.color, _screen_rect(dimmer)]]
	for node: Node in stages.get_node("Content").find_children("*", "Control", true, false):
		var control: Control = node as Control
		var style: StyleBoxFlat = control.get_theme_stylebox(&"normal") as StyleBoxFlat if control is Button else null
		values.append([control.get_class(), control.visible, control.size, control.custom_minimum_size,
				control.get_theme_font_size(&"font_size"), control.get_theme_color(&"font_color"),
				Color.BLACK if style == null else style.bg_color])
	return values


func _is_yellow(button: Button) -> bool:
	var state: StringName = &"disabled" if button.disabled else &"normal"
	var style: StyleBoxFlat = button.get_theme_stylebox(state) as StyleBoxFlat
	return style != null and style.bg_color.is_equal_approx(TouchMenuLook.PRIMARY_COLOR)


func _clear_choice() -> void:
	GameStart.my_stage_path = NOTHING
	GameStart.edit_stage_path = NOTHING
	GameStart.player_count = 1


func _screen_rect(control: Control) -> Rect2:
	return Rect2(control.get_global_transform_with_canvas().origin, control.size)


func _set_touch(touch: bool) -> void:
	TouchControls.active = touch
	await _frames(4)


func _tap(control: Control) -> void:
	var center: Vector2 = _screen_rect(control).get_center()
	await _touch(center, true)
	await _touch(center, false)


## start に指を置き、上へ distance だけなぞって離す。
func _drag(start: Vector2, distance: float) -> void:
	var to_window: Transform2D = get_tree().root.get_final_transform()
	var step: Vector2 = Vector2.UP * distance / DRAG_STEPS
	await _touch(start, true)
	for i: int in DRAG_STEPS:
		var event: InputEventScreenDrag = InputEventScreenDrag.new()
		event.position = to_window * (start + step * float(i + 1))
		event.relative = to_window.basis_xform(step)
		Input.parse_input_event(event)
		await _frames(1)
	await _touch(start + step * DRAG_STEPS, false)


## 指を置く・離す（窓の位置で知らせる。Godot がマウスのふりの知らせも作る）。
func _touch(point: Vector2, pressed: bool) -> void:
	var event: InputEventScreenTouch = InputEventScreenTouch.new()
	event.position = get_tree().root.get_final_transform() * point
	event.pressed = pressed
	Input.parse_input_event(event)
	await _frames(2)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
