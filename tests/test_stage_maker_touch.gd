extends Node
## タッチ（スマホなど）のステージメイク（仕様書 4-1。scripts/ui/stage_maker_touch.gd）の確認用。
## 編集画面を出し、指の操作をプログラムから送って、次のことを自動で調べて OK / NG を出す:
## ・PC: タッチにする前は、タッチ用の部品が1つもなく、マウスの左クリックで置ける
## ・わく: ステージをさわる・なぞると、わくがそのマスへ動くだけで、何も置かれない
## ・十字キー: 1マスずつ動く。押したままで続けて動く。まわりの壁の内側から出ない
## ・置く／消す: 「置く」でわくのマスに置き、「消す」で消える
## ・つづけて: 「置く」を押したまま、別の指で十字キーを押すと続けて置かれ、「戻す」1回でまとめて元にもどる
## ・えらぶ: 「置くもの」の一覧で部品と敵の色をえらべる。まだ使えない色は、えらばれずに、わけが出る。床もえらべる
## ・並び: 横長（2340×1080）と 16:9 のどちらでも、ボタンが窓の中にあり、ステージに重ならない。上の段のボタンが大きい
## ・テストプレイ: テストプレイの間は編集用の部品が隠れ、終わるともどる
## ・PC にもどす: マウスを使ったことにすると、上の段・左の欄・ステージの場所が、タッチにする前とまったく同じにもどる
## タッチかどうかは、画面をさわったときと同じく TouchControls.active で切りかえる。

enum Check { WAITING, OK, NG }

const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
## 本物のセーブを使わないよう、確認用のファイルを使う（記録がないので、使える色は灰と茶だけ）。
const SAVE_PATH: String = "user://test_stage_maker_touch_save.cfg"
const WIDE_WINDOW: Vector2i = Vector2i(2340, 1080)
const NARROW_WINDOW: Vector2i = Vector2i(1920, 1080)
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)
## 確かめに使うマス（どれも、新しいステージでは床）。
const PC_CELL: Vector2i = Vector2i(20, 3)
const TAP_CELL: Vector2i = Vector2i(6, 5)
const DRAG_STEP: Vector2i = Vector2i(3, 2)
const RUN_CELL: Vector2i = Vector2i(8, 12)
const RUN_STEPS: int = 3
const CORNER_CELL: Vector2i = Vector2i(1, 1)
## 指で押しやすい、上の段のボタンの高さ（px）。
const MIN_TOP_HEIGHT: float = 56.0
const LOCKED_TYPE: String = "red"

var _label: Label = null
var _maker: StageMaker = null
var _overlay: StageMakerOverlay = null
var _hint: StageMakerHint = null


func _ready() -> void:
	TouchControls.active = false
	get_window().size = WIDE_WINDOW
	# 本物と同じく、編集画面をゲームの画面の箱（832×576）に合わせる。
	WideFrame.install(get_tree())
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.save_path = SAVE_PATH
	get_tree().root.add_child.call_deferred(_maker)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_label = Label.new()
	_label.position = LABEL_POSITION
	layer.add_child(_label)
	await _frames(6)
	_overlay = _maker.get_node("View/Overlay") as StageMakerOverlay
	_hint = _maker.get_node("%HintLabel") as StageMakerHint
	var before: Array = _snapshot()
	var names: Array[String] = ["PC", "わく", "十字キー", "置く／消す", "つづけて", "えらぶ", "並び", "テストプレイ", "PC にもどす"]
	var results: Array[bool] = [await _check_pc()]
	TouchControls.active = true
	await _frames(3)
	results.append(await _check_cursor())
	results.append(await _check_dpad())
	results.append(await _check_place_erase())
	results.append(await _check_run())
	results.append(await _check_chooser())
	results.append(await _check_layout())
	results.append(await _check_test_play())
	results.append(await _check_back(before))
	var parts: PackedStringArray = PackedStringArray()
	for index: int in names.size():
		parts.append("%s %s" % [names[index], CHECK_PLAIN[Check.OK if results[index] else Check.NG]])
	_label.text = "ステージメイク（タッチ）の確認: " + " / ".join(parts)
	print(_label.text)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


func _check_pc() -> bool:
	var no_parts: bool = _maker.get_node_or_null("TouchLayer") == null \
			and _maker.get_node_or_null("View/TouchCursor") == null \
			and _maker.find_child("TouchBackButton", true, false) == null
	_maker.select_part(StageEdit.Part.WALL)
	await _click(PC_CELL)
	var placed: bool = StageEdit.part_at(_maker.data, PC_CELL) == StageEdit.Part.WALL
	return _report("PC", [no_parts, placed], "タッチ用の部品がない %s・左クリックで置ける %s")


func _check_cursor() -> bool:
	var walls: int = _maker.data.wall_cells.size()
	var shown: bool = _overlay.hover_cell != StageEdit.NO_CELL and (_maker.get_node("View/TouchCursor") as Node2D).visible
	await _finger(0, _maker.cell_to_screen(TAP_CELL + DRAG_STEP), true)
	var moved: bool = _overlay.hover_cell == TAP_CELL + DRAG_STEP
	# 指を置いたままなぞると、わくが付いてくる。
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.index = 0
	drag.position = get_tree().root.get_final_transform() * _maker.cell_to_screen(TAP_CELL)
	Input.parse_input_event(drag)
	await _frames(2)
	var dragged: bool = _overlay.hover_cell == TAP_CELL
	await _finger(0, _maker.cell_to_screen(TAP_CELL), false)
	var nothing: bool = _maker.data.wall_cells.size() == walls and StageEdit.part_at(_maker.data, TAP_CELL) < 0
	return _report("わく", [shown, moved, dragged, nothing],
			"はじめから出ている %s・さわった所へ動く %s・なぞると付いてくる %s・置かれない %s")


func _check_dpad() -> bool:
	await _press_key(0, StageMakerTouchPad.PadKey.RIGHT)
	await _press_key(0, StageMakerTouchPad.PadKey.DOWN)
	var stepped: bool = _overlay.hover_cell == TAP_CELL + Vector2i(1, 1)
	await _finger(0, _key_center(StageMakerTouchPad.PadKey.RIGHT), true)
	await get_tree().create_timer(StageMakerTouch.REPEAT_DELAY + StageMakerTouch.REPEAT_INTERVAL * 3.5).timeout
	await _finger(0, _key_center(StageMakerTouchPad.PadKey.RIGHT), false)
	var repeated: bool = _overlay.hover_cell.x >= TAP_CELL.x + 4 and _overlay.hover_cell.y == TAP_CELL.y + 1
	var stopped_at: Vector2i = _overlay.hover_cell
	await _frames(20)
	var stops: bool = _overlay.hover_cell == stopped_at
	await _finger(0, _maker.cell_to_screen(CORNER_CELL), true)
	await _finger(0, _maker.cell_to_screen(CORNER_CELL), false)
	await _press_key(0, StageMakerTouchPad.PadKey.LEFT)
	await _press_key(0, StageMakerTouchPad.PadKey.UP)
	var clamped: bool = _overlay.hover_cell == CORNER_CELL
	return _report("十字キー", [stepped, repeated, stops, clamped],
			"1マスずつ %s・押したままで続く %s・離すと止まる %s・壁の内側から出ない %s")


func _check_place_erase() -> bool:
	_maker.select_part(StageEdit.Part.WALL)
	await _press_key(0, StageMakerTouchPad.PadKey.PLACE)
	var placed: bool = StageEdit.part_at(_maker.data, CORNER_CELL) == StageEdit.Part.WALL
	await _press_key(0, StageMakerTouchPad.PadKey.ERASE)
	var erased: bool = StageEdit.part_at(_maker.data, CORNER_CELL) < 0
	return _report("置く／消す", [placed, erased], "置く %s・消す %s")


func _check_run() -> bool:
	await _finger(0, _maker.cell_to_screen(RUN_CELL), true)
	await _finger(0, _maker.cell_to_screen(RUN_CELL), false)
	# 1本目の指で「置く」を押したまま、2本目の指で十字キーを押す。
	await _finger(0, _key_center(StageMakerTouchPad.PadKey.PLACE), true)
	for step: int in RUN_STEPS:
		await _press_key(1, StageMakerTouchPad.PadKey.RIGHT)
	await _finger(0, _key_center(StageMakerTouchPad.PadKey.PLACE), false)
	var placed: int = _count_run()
	# 離したあとは、動かしても置かれない。
	await _press_key(1, StageMakerTouchPad.PadKey.RIGHT)
	var stops: bool = _count_run() == placed
	_maker.undo()
	await _frames(2)
	var undone: bool = _count_run() == 0
	return _report("つづけて", [placed == RUN_STEPS + 1, stops, undone],
			"通ったマスに置く %s・離すと置かない %s・戻す1回で全部もどる %s")


func _check_chooser() -> bool:
	var tool_button: Button = _maker.get_node("TouchLayer/ToolButton") as Button
	var chooser: StageMakerTouchChooser = _maker.get_node("TouchLayer/TouchChooser") as StageMakerTouchChooser
	tool_button.pressed.emit()
	await _frames(2)
	var opened: bool = chooser.visible and not (_maker.get_node("TouchLayer/TouchPad") as Control).visible
	(chooser.find_child("PartChoice%d" % StageEdit.Part.HOLE, true, false) as Button).pressed.emit()
	await _frames(2)
	var part: bool = not chooser.visible and _maker.selected_part == StageEdit.Part.HOLE and tool_button.text == "穴"
	# 一覧を開いている間の Esc（Android の「戻る」）は、一覧を閉じるだけ（「もどる」の確かめは出ない）。
	tool_button.pressed.emit()
	await _frames(2)
	await _press_escape()
	var escape: bool = not chooser.visible and not (_maker.get_node("%BackDialog") as Window).visible
	tool_button.pressed.emit()
	await _frames(2)
	(chooser.find_child("EnemyChoice", true, false) as Button).pressed.emit()
	await _frames(2)
	var palette: Control = _maker.get_node("Palette") as Control
	var palette_open: bool = _maker.is_palette_open() and not chooser.visible
	(palette.find_child("PaletteButton_%s" % LOCKED_TYPE, true, false) as Button).pressed.emit()
	await _frames(2)
	var locked: bool = _maker.is_palette_open() and _maker.selected_enemy == StageEdit.NO_ENEMY \
			and not _hint.problem.is_empty()
	var close: Button = palette.find_child("CloseButton", true, false) as Button
	var big_close: bool = close.size.y >= StageMakerTouchLayout.CLOSE_SIZE.y
	(palette.find_child("PaletteButton_brown", true, false) as Button).pressed.emit()
	await _frames(2)
	var enemy: bool = not _maker.is_palette_open() and _maker.selected_enemy == "brown" and tool_button.text == "茶の敵"
	tool_button.pressed.emit()
	await _frames(2)
	(chooser.find_child("FloorChoice1", true, false) as Button).pressed.emit()
	await _frames(2)
	var floor_ok: bool = _maker.floor_area() == 1
	return _report("えらぶ", [opened, part, escape, palette_open, locked, big_close, enemy, floor_ok],
			"開く %s・部品 %s・Esc で閉じる %s・色の一覧へ %s・使えない色 %s・閉じるが大きい %s・敵の色 %s・床 %s")


func _check_layout() -> bool:
	var wide: bool = _layout_ok()
	var game: Rect2 = WideFrame.game_rect(get_viewport())
	# 横長の画面では、左右の帯にもボタンを出す（ステージの左右に、指を置く場所を広く取るため）。
	var in_bands: bool = _key_rect(StageMakerTouchPad.PadKey.PLACE).end.x > game.end.x \
			and _key_rect(StageMakerTouchPad.PadKey.LEFT).position.x < game.position.x
	get_window().size = NARROW_WINDOW
	await _frames(4)
	var narrow: bool = _layout_ok()
	# 床を変えた知らせが残っていると、操作の説明が出ていないので、先に消す。
	_hint.clear_problem()
	var top: bool = true
	for node_name: String in ["%FileMenu", "%SaveButton", "%UndoButton", "%RedoButton", "%TestPlayButton", "%TopRow/TouchBackButton"]:
		top = top and (_maker.get_node(node_name) as Control).size.y >= MIN_TOP_HEIGHT
	var hidden: bool = not (_maker.get_node("%Side") as Control).visible \
			and not (_maker.get_node("%HelpButton") as Control).visible and _hint.text == StageMakerTouch.GUIDE_TEXT
	get_window().size = WIDE_WINDOW
	await _frames(4)
	return _report("並び", [wide, in_bands, narrow, top, hidden],
			"横長 %s・帯を使う %s・16:9 %s・上の段が大きい %s・欄と操作一覧を隠す %s")


## ボタンが全部、窓の中にあって、ステージにも、たがいにも重ならないか。
func _layout_ok() -> bool:
	var window: Rect2 = get_viewport().get_visible_rect()
	var view: Node2D = _maker.get_node("View") as Node2D
	var stage: Rect2 = Rect2(view.global_position, WideFrame.GAME_SIZE * view.global_scale).grow(-0.5)
	var rects: Array[Rect2] = [(_maker.get_node("TouchLayer/ToolButton") as Control).get_global_rect()]
	for key: int in [StageMakerTouchPad.PadKey.UP, StageMakerTouchPad.PadKey.DOWN, StageMakerTouchPad.PadKey.LEFT, StageMakerTouchPad.PadKey.RIGHT, StageMakerTouchPad.PadKey.PLACE, StageMakerTouchPad.PadKey.ERASE]:
		rects.append(_key_rect(key as StageMakerTouchPad.PadKey))
	var ok: bool = stage.position.y >= StageMakerTouchLayout.TOP_HEIGHT and window.encloses(stage)
	for index: int in rects.size():
		ok = ok and window.encloses(rects[index]) and not rects[index].intersects(stage) and rects[index].has_area()
		for other: int in index:
			ok = ok and not rects[index].intersects(rects[other])
	return ok


func _check_test_play() -> bool:
	var layer: Control = _maker.get_node("TouchLayer") as Control
	# 敵が1台もいないと始められないので、えらんである茶の敵を、わくのマスに置いておく。
	await _press_key(0, StageMakerTouchPad.PadKey.PLACE)
	var started: bool = _maker.data.enemy_types == ["brown"] and _maker.start_test_play()
	await _frames(3)
	var hidden: bool = not layer.visible
	var status: String = (_maker.get_node("TestPlay/Hud/StatusLabel") as Label).text
	await _press_escape()
	var back: bool = not _maker.is_test_playing() and layer.visible and not (_maker.get_node("%Side") as Control).visible
	return _report("テストプレイ", [started, hidden, status.contains(StageTestPlay.TOUCH_BACK_KEY), back],
			"始まる %s・部品を隠す %s・上の表示がタッチの言葉 %s・終わるともどる %s")


func _check_back(before: Array) -> bool:
	_maker.select_part(StageEdit.Part.WALL)
	TouchControls.active = false
	await _frames(4)
	_hint.clear_problem()
	await _frames(2)
	var after: Array = _snapshot()
	var same: bool = after == before
	if not same:
		for index: int in mini(before.size(), after.size()):
			if before[index] != after[index]:
				print("  PC にもどす: ちがう所 %s → %s" % [before[index], after[index]])
	var hidden: bool = not (_maker.get_node("TouchLayer") as Control).visible \
			and not (_maker.get_node("View/TouchCursor") as Node2D).visible
	_maker.select_part(StageEdit.Part.BREAKABLE)
	await _click(TAP_CELL)
	var placed: bool = StageEdit.part_at(_maker.data, TAP_CELL) == StageEdit.Part.BREAKABLE
	return _report("PC にもどす", [same, hidden, placed], "元と同じ %s・タッチの部品を隠す %s・左クリックで置ける %s")


## PC の画面の今のようす（上の段・左の欄・下の段の部品の名前・場所・大きさ・文字の大きさと、ステージの場所など）。
func _snapshot() -> Array:
	var values: Array = [(_maker.get_node("View") as Node2D).transform, _overlay.hover_cell, _hint.text,
			(_maker.get_node("%FileMenu") as MenuButton).get_popup().theme, (_maker.get_node("%BackDialog") as Window).theme]
	_collect(_maker.get_node("Bar"), values)
	return values


func _collect(node: Node, values: Array) -> void:
	# 窓（確かめの窓など）の中は見ない（出していない間は、大きさが決まらないため）。
	if node is Window:
		return
	var control: Control = node as Control
	if control != null:
		# 名前を付けていない部品（作り直すたびに番号が変わる）は、型の名前で比べる。
		var node_name: String = node.get_class() if String(node.name).begins_with("@") else String(node.name)
		values.append([String(_maker.get_path_to(node.get_parent())), node_name, control.is_visible_in_tree(), control.get_global_rect(),
				control.custom_minimum_size, control.get_theme_font_size("font_size")])
	for child: Node in node.get_children():
		_collect(child, values)


## RUN_CELL から右へ並んだ、木の壁の数。
func _count_run() -> int:
	var total: int = 0
	for step: int in RUN_STEPS + 2:
		if StageEdit.part_at(_maker.data, RUN_CELL + Vector2i(step, 0)) == StageEdit.Part.WALL:
			total += 1
	return total


func _key_rect(key: StageMakerTouchPad.PadKey) -> Rect2:
	var pad: StageMakerTouchPad = _maker.get_node("TouchLayer/TouchPad") as StageMakerTouchPad
	return pad.get_global_transform_with_canvas() * pad.key_rect(key)


func _key_center(key: StageMakerTouchPad.PadKey) -> Vector2:
	return _key_rect(key).get_center()


## ボタン key を、指 index で押して離す。
func _press_key(index: int, key: StageMakerTouchPad.PadKey) -> void:
	await _finger(index, _key_center(key), true)
	await _finger(index, _key_center(key), false)


## 指 index を、画面の at に置く・離す（窓の位置で知らせる。1本目の指は、Godot がマウスのふりの知らせも作る）。
func _finger(index: int, at: Vector2, pressed: bool) -> void:
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.index = index
	touch.position = get_tree().root.get_final_transform() * at
	touch.pressed = pressed
	Input.parse_input_event(touch)
	await _frames(2)


## マス cell を、マウスの左ボタンでクリックする。
func _click(cell: Vector2i) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = get_tree().root.get_final_transform() * _maker.cell_to_screen(cell)
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.button_mask = (MOUSE_BUTTON_MASK_LEFT if pressed else 0) as MouseButtonMask
		Input.parse_input_event(event)
		await _frames(2)


## 左上の「II」や Android の「戻る」と同じ Esc を送る（キーボードの Esc ではないので、タッチのままになる）。
func _press_escape() -> void:
	var escape: InputEventKey = InputEventKey.new()
	escape.physical_keycode = KEY_ESCAPE
	escape.pressed = true
	escape.device = TouchControls.PAUSE_KEY_DEVICE
	Input.parse_input_event(escape)
	await _frames(3)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


## 項目が全部 true なら true。ちがえば、どれがだめかを format の文で出す。
func _report(label: String, items: Array[bool], format: String) -> bool:
	if not items.has(false):
		return true
	print("  %s: %s" % [label, format % items])
	return false
