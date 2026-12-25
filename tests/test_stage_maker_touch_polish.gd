extends Node
## タッチのステージメイクの仕上げ（仕様書 4-1）の確認用。指の操作をプログラムから送って、自動で調べて OK / NG を出す:
## ・2本目の指: 「置く」を押したまま、別の指で「戻す」を押すと、いま続けて置いた分だけが、1回でまとめてもどる
## ・先にボタン: 「戻す」を押し、離す前に「置く」を押しても、「戻す」が動いたら続けて置くのは終わる（記録なしで置かない）
## ・なぞる: ステージをなぞっている間に、別の指で「戻す」を押しても、わくは指についてくる
## ・どのボタンも: 「置く」「消す」・十字キーを押したまま、上の段の6つと「置くもの」が、別の指で1回だけ動く
## ・1本目の指: ボタンがマウスとして受け取る指でも、1回だけ動く（2回動かない）。続けて置くのも終わる
## ・やめる: ボタンの外で離す・取り消された指・押せないボタンでは、何も起きない
## ・メニュー: 別の指でメニューを開いたあと、「置く」の指を離しても、その下の項目が選ばれない。次のタップでは選べる
## ・言葉: タッチで出る文に、キーやマウスの言葉がない。PC の文は変わらない
## ・名前: どの画面の形でも、20文字までの名前が最後まで読めて、となりのボタンに重ならない
## ・PC にもどす: 名前の出し方・ボタンの説明・確かめの窓の文が、元にもどる

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
const SAVE_PATH: String = "user://test_stage_maker_touch_polish_save.cfg"
const FOLDER: String = "user://test_stage_maker_touch_polish"
const WIDE_WINDOW: Vector2i = Vector2i(2400, 1080)
const HD_WINDOW: Vector2i = Vector2i(1920, 1080)
## 帯のない画面（ゲームの形と同じ）。「置く」「消す」も左に並び、メニューの下に「置く」が来る。
const PLAIN_WINDOW: Vector2i = Vector2i(832, 576)
## まねをするカメラの穴の幅（窓の px）。
const HOLE_WIDTH: float = 130.0
const MENU_WAIT_MSEC: int = 600
const FIRST_CELL: Vector2i = Vector2i(8, 12)
const RUN_CELL: Vector2i = Vector2i(8, 14)
const RUN_STEPS: int = 3
const TOP_BUTTONS: Array[String] = ["%TopRow/TouchBackButton", "%FileMenu", "%SaveButton", "%UndoButton", "%RedoButton",
		"%TestPlayButton", "TouchLayer/ToolButton"]
## タッチで出る文にあってはいけない言葉（「十字キー」は画面のボタンの名前なので、調べる前に外す）。
const PC_WORDS: Array[String] = ["Ctrl", "Shift", "Esc", "Enter", "Tab", "クリック", "マウス", "キー", "ドラッグ", "F1", "F9"]
const PAD_WORD: String = "十字キー"
## 編集画面の下の段や窓に出る文を、定数で持っているスクリプト。
const MESSAGE_SCRIPTS: Array[String] = ["res://scripts/stage_edit_problem.gd", "res://scripts/ui/stage_maker_files.gd",
		"res://scripts/ui/stage_borrow_dialog.gd", "res://scripts/ui/stage_file_dialog.gd",
		"res://scripts/ui/stage_maker_touch_chooser.gd", "res://scripts/ui/stage_maker_touch_tool.gd",
		"res://scripts/ui/stage_maker_touch.gd", "res://scripts/ui/stage_maker_title.gd",
		"res://scripts/custom_stage_store.gd", "res://scripts/custom_stage_file.gd"]
## 変えてはいけない、PC の文。
const PC_TEXTS: Array[String] = ["全部消しました（Ctrl+Z で戻せます）", "%d×%d マスの中を消しました（Ctrl+Z で戻せます）",
		"スタート位置の上には置けません（先に右クリックで消してください）", "敵の上には置けません（先に右クリックで消してください）",
		"書き出すには、先に保存してください（Ctrl+S）",
		"置いた壁・赤い壁・穴・敵・2P〜4P のスタート位置を\n全部消しますか？（Ctrl+Z で戻せます）"]
const LONG_NAME: String = "とても長い名前の自作ステージ第十二番改訂"
const NAMES: Array[String] = ["", "23面のアレンジ", "わたしのとっておきのステージ", LONG_NAME, "WWWWWWWWWWWWWWWWWWWW"]

var _maker: StageMaker = null
var _overlay: StageMakerOverlay = null
var _hint: StageMakerHint = null
## ボタンが動いた回数。
var _fired: int = 0


func _ready() -> void:
	TouchControls.active = false
	get_window().size = WIDE_WINDOW
	WideFrame.install(get_tree())
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.save_path = SAVE_PATH
	(_maker.get_node("%FileMenu") as StageMakerFileMenu).folder = FOLDER
	get_tree().root.add_child.call_deferred(_maker)
	await _frames(6)
	_overlay = _maker.get_node("View/Overlay") as StageMakerOverlay
	_hint = _maker.get_node("%HintLabel") as StageMakerHint
	var before: Array = _pc_state()
	var pc_words: bool = _check_pc_texts()
	TouchControls.active = true
	await _frames(3)
	var parts: PackedStringArray = PackedStringArray()
	parts.append(_word("2本目の指", await _check_undo()))
	parts.append(_word("先にボタン", await _check_button_first()))
	parts.append(_word("なぞる", await _check_trace()))
	parts.append(_word("どのボタンも", await _check_all_buttons(WIDE_WINDOW) and await _check_all_buttons(PLAIN_WINDOW)))
	parts.append(_word("1本目の指", await _check_first_finger()))
	parts.append(_word("やめる", await _check_cancel()))
	parts.append(_word("メニュー", await _check_menu()))
	parts.append(_word("言葉", await _check_words() and pc_words))
	parts.append(_word("名前", await _check_names()))
	parts.append(_word("PC にもどす", await _check_back(before)))
	print("ステージメイク（タッチの仕上げ）の確認: " + " / ".join(parts))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


func _check_undo() -> bool:
	_maker.select_part(StageEdit.Part.WALL)
	# 先に1つ置いておく（「戻す」が2回動いたら、これも消える）。
	await _move_to(FIRST_CELL)
	await _tap(0, _key(StageMakerTouchPad.PadKey.PLACE))
	await _move_to(RUN_CELL)
	await _finger(0, _key(StageMakerTouchPad.PadKey.PLACE), true)
	for step: int in RUN_STEPS:
		await _tap(1, _key(StageMakerTouchPad.PadKey.RIGHT))
	var placed: bool = _count_run() == RUN_STEPS + 1
	await _finger(1, _center("%UndoButton"), true)
	var waits: bool = _count_run() == RUN_STEPS + 1
	await _finger(1, _center("%UndoButton"), false)
	var undone: bool = _count_run() == 0
	var kept: bool = _is_wall(FIRST_CELL)
	# 「置く」の指はまだ画面にあるが、もう置かない。
	await _tap(1, _key(StageMakerTouchPad.PadKey.LEFT))
	var ended: bool = _count_run() == 0
	await _tap(1, _center("%RedoButton"))
	var redone: bool = _count_run() == RUN_STEPS + 1
	await _finger(0, _key(StageMakerTouchPad.PadKey.PLACE), false)
	return _report("2本目の指", [placed, waits, undone, kept, ended, redone],
			"続けて置く %s・離すまで動かない %s・まとめてもどる %s・その前の分は残る %s・もう置かない %s・やり直す %s")


func _check_button_first() -> bool:
	_maker.select_part(StageEdit.Part.WALL)
	var ok: bool = true
	for path: String in ["%UndoButton", "%RedoButton"]:
		_maker.clear_all()
		await _move_to(FIRST_CELL)
		await _tap(0, _key(StageMakerTouchPad.PadKey.PLACE))
		await _move_to(RUN_CELL)
		await _finger(1, _center(path), true)
		await _finger(0, _key(StageMakerTouchPad.PadKey.PLACE), true)
		var held: bool = _count_run() == 1
		var fired: int = await _count_fired(path, _finger.bind(1, _center(path), false))
		# 「戻す」なら、いま置いた1つがもどる。どちらも、このあと動かしても、もう置かない。
		var left: int = 0 if path == "%UndoButton" else 1
		for step: int in RUN_STEPS:
			await _tap(1, _key(StageMakerTouchPad.PadKey.RIGHT))
		var ended: bool = _count_run() == left
		await _finger(0, _key(StageMakerTouchPad.PadKey.PLACE), false)
		ok = _report("先にボタン " + path, [held, fired == 1, ended, _is_wall(FIRST_CELL)],
				"押している間は置ける %s・1回だけ %s・もう置かない %s・その前の分は残る %s") and ok
	# ボタンの外で離して、やめたときは、続けて置ける。
	await _move_to(RUN_CELL + Vector2i.DOWN)
	await _finger(1, _center("%UndoButton"), true)
	await _finger(0, _key(StageMakerTouchPad.PadKey.PLACE), true)
	await _drag(1, _maker.cell_to_screen(FIRST_CELL))
	await _finger(1, _maker.cell_to_screen(FIRST_CELL), false)
	await _tap(1, _key(StageMakerTouchPad.PadKey.RIGHT))
	await _finger(0, _key(StageMakerTouchPad.PadKey.PLACE), false)
	return _report("先にボタン（やめる）", [_is_wall(RUN_CELL + Vector2i.ONE)], "続けて置ける %s") and ok


func _check_trace() -> bool:
	await _finger(0, _maker.cell_to_screen(FIRST_CELL), true)
	await _drag(0, _maker.cell_to_screen(FIRST_CELL + Vector2i.RIGHT))
	var before: bool = _overlay.hover_cell == FIRST_CELL + Vector2i.RIGHT
	await _tap(1, _center("%UndoButton"))
	await _drag(0, _maker.cell_to_screen(RUN_CELL))
	var after: bool = _overlay.hover_cell == RUN_CELL
	await _finger(0, _maker.cell_to_screen(RUN_CELL), false)
	return _report("なぞる", [before, after], "ボタンの前 %s・ボタンのあと %s")


func _check_all_buttons(window: Vector2i) -> bool:
	get_window().size = window
	await _frames(4)
	var ok: bool = true
	for held: StageMakerTouchPad.PadKey in [StageMakerTouchPad.PadKey.PLACE, StageMakerTouchPad.PadKey.ERASE,
			StageMakerTouchPad.PadKey.LEFT]:
		# 「消す」と十字キーでは、代表の「戻す」だけを調べる（全部だと時間がかかるため）。
		var paths: Array[String] = ["%UndoButton"]
		if held == StageMakerTouchPad.PadKey.PLACE:
			paths = TOP_BUTTONS
		for path: String in paths:
			await _finger(0, _key(held), true)
			var count: int = await _count_fired(path, _tap.bind(1, _center(path)))
			await _finger(0, _key(held), false)
			await _close_all()
			if count != 1:
				print("  どのボタンも: %s を押したまま %s が %d 回（%s）" % [held, path, count, window])
				ok = false
	return ok


func _check_first_finger() -> bool:
	get_window().size = WIDE_WINDOW
	await _frames(4)
	var ok: bool = true
	for path: String in TOP_BUTTONS:
		var alone: int = await _count_fired(path, _tap.bind(0, _center(path)))
		await _close_all()
		# 0番の指がステージ、1番が「置く」。0番を離したあとの2番の指は、マウスになる。
		await _finger(0, _maker.cell_to_screen(FIRST_CELL), true)
		await _finger(1, _key(StageMakerTouchPad.PadKey.PLACE), true)
		await _finger(0, _maker.cell_to_screen(FIRST_CELL), false)
		var with_hold: int = await _count_fired(path, _tap.bind(2, _center(path)))
		await _finger(1, _key(StageMakerTouchPad.PadKey.PLACE), false)
		await _close_all()
		if alone != 1 or with_hold != 1:
			print("  1本目の指: %s 1本だけ %d 回・置くのあと %d 回" % [path, alone, with_hold])
			ok = false
	# 1本目の指が「戻す」を押したままでも、ほかの指の「やり直す」は1回だけ動く。
	await _finger(0, _center("%UndoButton"), true)
	var other: int = await _count_fired("%RedoButton", _tap.bind(1, _center("%RedoButton")))
	await _finger(0, _center("%UndoButton"), false)
	return _report("1本目の指", [ok, other == 1], "1回だけ %s・ほかの指も1回だけ %s")


func _check_cancel() -> bool:
	var button: Button = _maker.get_node("%UndoButton") as Button
	await _finger(0, _key(StageMakerTouchPad.PadKey.PLACE), true)
	var outside: int = await _count_fired("%UndoButton", func() -> void:
		await _finger(1, _center("%UndoButton"), true)
		await _drag(1, _maker.cell_to_screen(FIRST_CELL))
		await _finger(1, _maker.cell_to_screen(FIRST_CELL), false))
	var light: bool = not button.is_pressed()
	var canceled: int = await _count_fired("%UndoButton", func() -> void:
		await _finger(1, _center("%UndoButton"), true)
		await _finger(1, _center("%UndoButton"), false, true))
	await _finger(0, _key(StageMakerTouchPad.PadKey.PLACE), false)
	button.disabled = true
	await _move_to(RUN_CELL + Vector2i.DOWN)
	await _finger(0, _key(StageMakerTouchPad.PadKey.PLACE), true)
	var disabled: int = await _count_fired("%UndoButton", _tap.bind(1, _center("%UndoButton")))
	# 押せないボタンでは、続けて置くのも終わらない。
	await _tap(1, _key(StageMakerTouchPad.PadKey.RIGHT))
	var goes_on: bool = _is_wall(RUN_CELL + Vector2i(1, 1))
	await _finger(0, _key(StageMakerTouchPad.PadKey.PLACE), false)
	button.disabled = false
	return _report("やめる", [outside == 0, light, canceled == 0, disabled == 0, goes_on],
			"外で離す %s・押した形がもどる %s・取り消し %s・押せないボタン %s・続けて置ける %s")


func _check_menu() -> bool:
	get_window().size = PLAIN_WINDOW
	await _frames(4)
	var menu: StageMakerFileMenu = _maker.get_node("%FileMenu") as StageMakerFileMenu
	var popup: PopupMenu = menu.get_popup()
	# 配列に入れるのは、無名の関数の中から数を変えられるように。
	var chosen: Array[int] = []
	var record: Callable = func(id: int) -> void: chosen.append(id)
	popup.id_pressed.connect(record)
	await _finger(0, _key(StageMakerTouchPad.PadKey.PLACE), true)
	await _tap(1, _center("%FileMenu"))
	var opened: bool = popup.visible
	var item_at: Vector2 = Vector2(popup.position) + Vector2(24.0, popup.size.y * 0.32)
	var under: bool = Rect2(Vector2(popup.position), Vector2(popup.size)).has_point(_key(StageMakerTouchPad.PadKey.PLACE))
	# Godot のメニューは、開いてすぐ（本物の時計で 0.4 秒）に離したときは選ばないので、それより長く待つ。
	OS.delay_msec(MENU_WAIT_MSEC)
	await _finger(0, _key(StageMakerTouchPad.PadKey.PLACE) if under else item_at, false)
	var ignored: bool = chosen.is_empty() and popup.visible
	await _tap(0, item_at)
	var usable: bool = chosen.size() == 1 and not popup.visible and not menu.is_pressed()
	popup.id_pressed.disconnect(record)
	await _close_all()
	return _report("メニュー", [opened, ignored, usable], "開く %s・離しても選ばれない %s・次のタップで選べる %s")


func _check_pc_texts() -> bool:
	var consts: Array[String] = [StageMaker.CLEARED_ALL, StageMakerMouse.AREA_ERASED, StageEditProblem.ON_START,
			StageEditProblem.ON_ENEMY, StageEditProblem.EXPORT_NOT_SAVED, StageMakerParts.CLEAR_DIALOG_TEXT]
	var same: bool = consts == PC_TEXTS
	for pc_text: String in PC_TEXTS:
		same = same and TouchTexts.text(pc_text) == pc_text
	_hint.show_problem(StageEditProblem.ON_START)
	var shown: bool = _hint.text == StageEditProblem.ON_START
	_hint.clear_problem()
	return _report("言葉（PC）", [same, shown], "文が変わらない %s・出る文も PC のまま %s")


func _check_words() -> bool:
	var ok: bool = true
	# 指で起こせる、それぞれの知らせ。
	await _move_to(Vector2i(2, 8))
	_maker.data.player_starts[0] = _overlay.hover_cell
	_maker.select_part(StageEdit.Part.WALL)
	await _tap(0, _key(StageMakerTouchPad.PadKey.PLACE))
	ok = _clean("スタート位置", _hint.text) and _hint.text.contains("「消す」") and ok
	StageEdit.place_enemy(_maker.data, "gray", FIRST_CELL + Vector2i.UP, StageEdit.MAX_ENEMIES)
	await _move_to(FIRST_CELL + Vector2i.UP)
	await _tap(0, _key(StageMakerTouchPad.PadKey.PLACE))
	ok = _clean("敵", _hint.text) and _hint.text.contains("「消す」") and ok
	_maker.clear_all()
	ok = _clean("全部消した", _hint.text) and _hint.text.contains("「戻す」") and ok
	(_maker.get_node("%FileMenu") as StageMakerFileMenu).item_chosen.emit(StageMakerFileMenu.Item.EXPORT)
	ok = _clean("書き出し", _hint.text) and _hint.text.contains("「保存」") and ok
	# 出している間に PC にもどったら、PC の文になる。
	TouchControls.active = false
	await _frames(2)
	ok = _hint.text == StageEditProblem.EXPORT_NOT_SAVED and ok
	TouchControls.active = true
	await _frames(3)
	# 画面にいま出ている（出せる）部品の文と説明を、窓の中もふくめて全部調べる。
	_hint.clear_problem()
	ok = _clean_tree(_maker) and ok
	# 知らせや窓の文の定数を、全部調べる（あとから足した文が、もれないように）。
	for path: String in MESSAGE_SCRIPTS:
		var constants: Dictionary = (load(path) as GDScript).get_script_constant_map()
		for constant_name: String in constants:
			if constants[constant_name] is String:
				ok = _clean("%s の %s" % [path.get_file(), constant_name], TouchTexts.text(constants[constant_name])) and ok
	return ok


## node の下の、見せる部品の文と、さわったままで出る説明を調べる（タッチで隠している部品の中は見ない）。
func _clean_tree(node: Node) -> bool:
	var ok: bool = true
	if node == _maker.get_node("Help") or node == _maker.get_node("%Side") or node == _maker.get_node("%HelpButton"):
		return true
	var place: String = String(node.name)
	if node is Control:
		ok = _clean(place + " の説明", (node as Control).tooltip_text) and ok
	if node is Label:
		ok = _clean(place, (node as Label).text) and ok
	elif node is Button:
		ok = _clean(place, (node as Button).text) and ok
	elif node is AcceptDialog:
		ok = _clean(place, (node as AcceptDialog).dialog_text) and ok
	elif node is PopupMenu:
		for index: int in (node as PopupMenu).item_count:
			ok = _clean(place, (node as PopupMenu).get_item_text(index)) and ok
	# Godot が作るファイルの窓の中は、ゲームの文ではないので見ない。
	if node is FileDialog:
		return ok
	for child: Node in node.get_children():
		ok = _clean_tree(child) and ok
	var menu: MenuButton = node as MenuButton
	return (_clean_tree(menu.get_popup()) and ok) if menu != null else ok


func _clean(place: String, message: String) -> bool:
	for word: String in PC_WORDS:
		if message.replace(PAD_WORD, "").contains(word):
			print("  言葉: %s に「%s」がある: %s" % [place, word, message])
			return false
	return true


func _check_names() -> bool:
	var ok: bool = true
	var hole_left: Rect2 = Rect2(HOLE_WIDTH, 0.0, WIDE_WINDOW.x - HOLE_WIDTH, WIDE_WINDOW.y)
	var hole_right: Rect2 = Rect2(0.0, 0.0, WIDE_WINDOW.x - HOLE_WIDTH, WIDE_WINDOW.y)
	ok = await _check_names_in(PLAIN_WINDOW, Rect2()) and ok
	ok = await _check_names_in(HD_WINDOW, Rect2()) and ok
	ok = await _check_names_in(WIDE_WINDOW, Rect2()) and ok
	ok = await _check_names_in(WIDE_WINDOW, hole_left) and ok
	ok = await _check_names_in(WIDE_WINDOW, hole_right) and ok
	WideFrame.test_safe_area = Rect2()
	return ok


func _check_names_in(window: Vector2i, safe: Rect2) -> bool:
	get_window().size = window
	WideFrame.test_safe_area = safe
	await _frames(4)
	var title: StageMakerTitle = _maker.get_node("%TopRow/Title") as StageMakerTitle
	var ok: bool = true
	for stage_name: String in NAMES:
		for unsaved: bool in [false, true]:
			title.show_state(stage_name, unsaved)
			await _frames(2)
			var rect: Rect2 = title.get_global_rect()
			var shown_name: String = StageMakerTitle.NEW_NAME if stage_name.is_empty() else stage_name
			var whole: bool = title.text.begins_with(shown_name) \
					and title.text.ends_with(StageMakerTitle.TOUCH_UNSAVED_TEXT) == unsaved
			var height: float = 0.0
			for line: int in title.get_line_count():
				height += title.get_line_height(line)
			var visible_all: bool = title.get_visible_line_count() == title.get_line_count() and height <= rect.size.y \
					and title.get_theme_font_size("font_size") >= StageMakerTitle.TOUCH_FONT_MIN
			var apart: bool = get_viewport().get_visible_rect().encloses(rect)
			if safe.has_area():
				apart = apart and WideFrame.safe_rect(get_viewport()).encloses(rect)
			for path: String in TOP_BUTTONS:
				apart = apart and not (_maker.get_node(path) as Control).get_global_rect().intersects(rect)
			if not (whole and visible_all and apart):
				print("  名前: %s「%s」%s 全部の字 %s・見える %s（%d 行・高さ %.0f / %.0f・字 %d）・重ならない %s" % [window,
						stage_name, unsaved, whole, visible_all, title.get_line_count(), height, rect.size.y,
						title.get_theme_font_size("font_size"), apart])
				ok = false
	return ok


func _check_back(before: Array) -> bool:
	get_window().size = WIDE_WINDOW
	TouchControls.active = false
	(_maker.get_node("%TopRow/Title") as StageMakerTitle).show_state("", false)
	_hint.clear_problem()
	await _frames(4)
	var after: Array = _pc_state()
	for index: int in before.size():
		if before[index] != after[index]:
			print("  PC にもどす: ちがう所 %s → %s" % [before[index], after[index]])
	return after == before


func _pc_state() -> Array:
	var title: StageMakerTitle = _maker.get_node("%TopRow/Title") as StageMakerTitle
	var values: Array = [title.text, title.get_theme_font_size("font_size"), title.autowrap_mode, title.size_flags_vertical,
			title.get_theme_constant("line_spacing"), title.has_theme_constant_override("line_spacing"),
			title.get_global_rect(), (_maker.get_node("ClearDialog") as AcceptDialog).dialog_text]
	for path: String in TOP_BUTTONS:
		var button: Button = _maker.get_node_or_null(path) as Button
		if button != null and path.begins_with("%") and not path.contains("/"):
			values.append([path, button.tooltip_text])
	return values


## action の間に、path のボタンが動いた回数（メニューは、開いた回数）。
func _count_fired(path: String, action: Callable) -> int:
	var button: Button = _maker.get_node(path) as Button
	var fired: Signal = (button as MenuButton).about_to_popup if button is MenuButton else button.pressed
	_fired = 0
	fired.connect(_on_fired)
	await action.call()
	await _frames(2)
	fired.disconnect(_on_fired)
	return _fired


func _on_fired() -> void:
	_fired += 1


## 開いた窓・メニュー・一覧・テストプレイを、次のために閉じる。
func _close_all() -> void:
	if _maker.is_test_playing():
		(_maker.get_node("TestPlay") as StageTestPlay).finished.emit(StageTestPlay.Result.QUIT)
	for node: Node in _maker.find_children("*", "Window", true, false):
		(node as Window).hide()
	(_maker.get_node("%FileMenu") as MenuButton).get_popup().hide()
	(_maker.get_node("TouchLayer/TouchChooser") as Control).hide()
	await _frames(3)


func _is_wall(cell: Vector2i) -> bool:
	return StageEdit.part_at(_maker.data, cell) == StageEdit.Part.WALL


## RUN_CELL から右へ並んだ、木の壁の数。
func _count_run() -> int:
	var total: int = 0
	for step: int in RUN_STEPS + 2:
		total += 1 if _is_wall(RUN_CELL + Vector2i(step, 0)) else 0
	return total


func _move_to(cell: Vector2i) -> void:
	await _tap(0, _maker.cell_to_screen(cell))


func _center(path: String) -> Vector2:
	var control: Control = _maker.get_node(path) as Control
	return control.get_global_transform_with_canvas() * (control.size * 0.5)


func _key(key: StageMakerTouchPad.PadKey) -> Vector2:
	var pad: StageMakerTouchPad = _maker.get_node("TouchLayer/TouchPad") as StageMakerTouchPad
	return pad.get_global_transform_with_canvas() * pad.key_rect(key).get_center()


func _tap(index: int, at: Vector2) -> void:
	await _finger(index, at, true)
	await _finger(index, at, false)


## 指 index を、画面の at に置く・離す（1本目の指は、Godot がマウスのふりの知らせも作る）。
func _finger(index: int, at: Vector2, pressed: bool, canceled: bool = false) -> void:
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.index = index
	touch.position = get_tree().root.get_final_transform() * at
	touch.pressed = pressed
	touch.canceled = canceled
	Input.parse_input_event(touch)
	await _frames(2)


func _drag(index: int, at: Vector2) -> void:
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.index = index
	drag.position = get_tree().root.get_final_transform() * at
	drag.relative = Vector2.ONE
	Input.parse_input_event(drag)
	await _frames(2)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _word(label: String, ok: bool) -> String:
	return "%s %s" % [label, "OK" if ok else "NG"]


## 項目が全部 true なら true。ちがえば、どれがだめかを format の文で出す。
func _report(label: String, items: Array[bool], format: String) -> bool:
	if not items.has(false):
		return true
	print("  %s: %s" % [label, format % items])
	return false
