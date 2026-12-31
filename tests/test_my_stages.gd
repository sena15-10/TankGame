extends Node
## 作ったステージの一覧（MyStages。仕様書 8-2）の、PC での確認用。確認用のフォルダにステージのファイルを作り、
## タイトル画面から開いて、次のことを自動で調べて OK / NG を出す:
## ・並び: 「ステージメイク」で開く。新しい順で、読めないファイルは最後（ボタンは「消す」だけ）。敵のいないステージは「遊ぶ」が押せない
## ・キー: 矢印キーで行と列（「名前」「編集」「遊ぶ」）を移り、端では「＋ 新しく作る」「もどる」へつながる。選択は後ろのタイトルへ出ない。
## 　画面の外の行を選ぶと、見える所まで動く。「もどる」を選ぶと、いちばん下の、読めないファイルの行まで見える
## ・遊ぶ: Enter で、そのステージを1人で遊ぶ始め方が GameStart に入る
## ・人数: スタート位置が2つのステージは「1人」「2人」だけから選ぶ（Wi-Fi は出ない）。Esc で一覧へもどる
## ・編集: 「編集」のステージが、編集画面で開く。「＋ 新しく作る」は新しいステージ。読めなければ、わけが出る
## ・もどる: Esc で閉じる。遊んだあとの印があるときだけ、タイトルが一覧を開き、そのステージを選んでおく
## ・多い: たくさんあるときは、はじめの分だけをすぐ出し、残りは少しずつ足す。順番と、キーで移れることは同じ。
## 　下のほうのステージも、すぐ選んでおける
## ・空: ステージがなければ、作り方を出して「＋ 新しく作る」を選んでおく
## ・行き来: 本物の画面の切りかえで、一覧 → 遊ぶ → 一覧 → 編集 → 一覧 とまわる
## タッチで遊ぶときの確認（test_my_stages_touch.gd）は、これをもとにして、調べることと窓の大きさだけを変える。

enum Check { WAITING, OK, NG }

const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
const LONG_NAME: String = "とてもとても長い名前のステージその二十番"
const NAMES: Array[String] = ["たろうの面", LONG_NAME, "敵なし", "ふたり用", "五つめ", "六つめ", "七つめ"]
const TWO_PLAYER_FILE: String = "my_stage_04.txt"
const NO_ENEMY_FILE: String = "my_stage_03.txt"
const MANY_COUNT: int = 20
const BROKEN_FILE: String = "my_stage_08.txt"
const WINDOW: Vector2i = Vector2i(1248, 864)
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)
const WAIT_TIMEOUT_FRAMES: int = 300

var _label: Label = null
var _title: Title = null
## 本物のステージ・設定・セーブにさわらないよう、確かめる間だけ使う場所。テストはいくつか同時に動かすので、
## 確認用シーンごとに別の名前にする（_ready で、シーンの名前から決める）。
var _folder: String = ""
var _settings_path: String = ""
var _save_path: String = ""
var _record_path: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_folder = "user://" + String(name).to_snake_case()
	_settings_path = _folder + "_settings.cfg"
	_save_path = _folder + "_save.cfg"
	_record_path = _folder + "_records.cfg"
	TouchControls.active = false
	get_window().size = _window_size()
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 120
	add_child(layer)
	_label = Label.new()
	_label.position = LABEL_POSITION
	layer.add_child(_label)
	_clean()
	_write_stages()
	GameStart.my_stage_path = ""
	GameStart.opens_my_stages = false
	var results: PackedStringArray = PackedStringArray()
	for item: Array in _checks():
		var ok: bool = await (item[1] as Callable).call()
		results.append("%s %s" % [item[0], CHECK_PLAIN[Check.OK if ok else Check.NG]])
	_label.text = "%sの確認: %s" % [_heading(), " / ".join(results)]
	print(_label.text)
	_free_title()
	_clean()
	_reset_statics()


func _exit_tree() -> void:
	_reset_statics()
	get_tree().paused = false


## 調べること。[結果に出す名前, 調べる関数（正しければ true）] の並び。
func _checks() -> Array[Array]:
	return [["並び", _check_rows], ["キー", _check_keys], ["遊ぶ", _check_play], ["人数", _check_players],
			["編集", _check_edit], ["もどる", _check_return], ["多い", _check_many], ["空", _check_empty],
			["行き来", _check_round_trip]]


func _heading() -> String:
	return "作ったステージの一覧"


func _window_size() -> Vector2i:
	return WINDOW


func _check_rows() -> bool:
	await _new_title()
	var pressed: Array[int] = [0]
	_title.stage_make_selected.connect(func() -> void: pressed[0] += 1)
	(_title.get_node("%StageMakeButton") as Button).pressed.emit()
	await _frames(3)
	var opened: bool = _stages().visible and pressed[0] == 1
	var files: Array[String] = []
	for row: MyStageRow in _all_rows():
		files.append(row.entry.file_name)
	# 同じ秒に保存したものは、番号の大きいほど上。読めないファイル（08）だけは最後。
	var order: bool = files == ["my_stage_07.txt", "my_stage_06.txt", "my_stage_05.txt", "my_stage_04.txt",
			"my_stage_03.txt", "my_stage_02.txt", "my_stage_01.txt", BROKEN_FILE]
	var older: CustomStageStore.Entry = CustomStageStore.Entry.new()
	older.file_name = "my_stage_99.txt"
	older.modified = 1
	var newer: CustomStageStore.Entry = CustomStageStore.Entry.new()
	newer.modified = 2
	order = order and MyStageList._comes_first(newer, older) and not MyStageList._comes_first(older, newer)
	var broken: MyStageRow = _row(BROKEN_FILE)
	var no_enemy: MyStageRow = _row(NO_ENEMY_FILE)
	var states: bool = broken.buttons() == ([broken.delete_button] as Array[Button]) and _texts(broken)[0] == BROKEN_FILE \
			and _texts(broken)[1].begins_with("！読めません: ") and no_enemy.play_button.disabled \
			and no_enemy.buttons() == ([no_enemy.delete_button, no_enemy.rename_button, no_enemy.edit_button] as Array[Button]) and _texts(no_enemy)[1] == MyStageRow.NOT_PLAYABLE_TEXT
	var first: Array[String] = _texts(_row("my_stage_01.txt"))
	var details: bool = first[0] == "たろうの面" and first[1].begins_with("敵 1台 ・ 1人用 ・ 20") \
			and _texts(_row(TWO_PLAYER_FILE))[1].begins_with("敵 4台 ・ 2人まで ・ 20")
	# 長い名前も1行で全部見え、ボタンが画面の外へ押し出されない。
	var fits: bool = true
	for row: MyStageRow in _all_rows():
		fits = fits and row.get_global_rect().end.x <= Constants.STAGE_COLS * Constants.TILE_SIZE \
				and row.size.x <= _list().size.x
		for label: Node in row.find_children("*", "Label", true, false):
			fits = fits and (label as Label).get_line_count() == 1
	var focused: bool = _focused() == _row("my_stage_07.txt").play_button
	var ok: bool = opened and order and states and details and fits and focused
	if not ok:
		print("  並び: 開く %s・順番 %s %s・読めない/敵なし %s・中身 %s %s・字が収まる %s・はじめの選択 %s" % [
				opened, order, files, states, details, first, fits, focused])
	return ok


func _check_keys() -> bool:
	var trail: PackedStringArray = PackedStringArray()
	var visible_ok: bool = true
	var inside: bool = true
	# いちばん上の「遊ぶ」から下へ、行の数だけ進むと「もどる」（敵なしの行は「編集」、読めない行は「消す」に止まる）。
	# その次は、見出しの下の切りかえ（「ステージ」）、「＋ 新しく作る」と回る。
	for step: int in NAMES.size() + 4:
		await _press(KEY_DOWN)
		await _frames(2)
		trail.append(_focus_name())
		inside = inside and _focused() != null and _stages().is_ancestor_of(_focused())
		var row: MyStageRow = _focused_row()
		if row != null:
			visible_ok = visible_ok and _is_shown(row)
		elif _focus_name() == "もどる":
			visible_ok = visible_ok and _is_shown(_row(BROKEN_FILE))
	var down: bool = trail == PackedStringArray(["06遊", "05遊", "04遊", "03編", "02遊", "01遊", "08消", "もどる", "切りかえ", "新しく", "07遊"])
	# 左へ「編集」「名前」「消す」（左はしで止まる）。下は同じ列。右へ「名前」「編集」「遊ぶ」（右はしで止まる）。
	var moves: Array[String] = []
	for key: Key in [KEY_LEFT, KEY_LEFT, KEY_LEFT, KEY_LEFT, KEY_DOWN, KEY_RIGHT, KEY_DOWN, KEY_UP, KEY_RIGHT, KEY_RIGHT,
			KEY_RIGHT] as Array[Key]:
		await _press(key)
		moves.append(_focus_name())
	var sides: bool = moves == ["07編", "07名", "07消", "07消", "06消", "06名", "05名", "06名", "06編", "06遊", "06遊"]
	var tabs: PackedStringArray = PackedStringArray()
	# 行のボタンは「消す」「名前」「編集」「遊ぶ」の4つ（敵なしの行は3つ、読めない行は「消す」だけ）。
	# 「＋ 新しく作る」の次に、しぼりこみのえらびと、名前でさがす欄を通る。
	for step: int in (NAMES.size() - 1) * 4 + 9:
		await _press(KEY_TAB)
		tabs.append(_focus_name())
		inside = inside and _focused() != null and _stages().is_ancestor_of(_focused())
	var tab: bool = tabs.has("もどる") and tabs.has("新しく") and tabs[tabs.size() - 1] == "06遊"
	var ok: bool = down and sides and tab and inside and visible_ok
	if not ok:
		print("  キー: 下 %s %s・左右 %s %s・Tab %s %s・外へ出ない %s・見える %s" % [down, trail, sides,
				moves, tab, tabs, inside, visible_ok])
	return ok


func _check_play() -> bool:
	GameStart.mode = GameStart.Mode.NEW_GAME
	GameStart.course = RunRecord.Course.EXTRA
	GameStart.player_count = 3
	_row("my_stage_01.txt").play_button.grab_focus()
	await _press(KEY_ENTER)
	var ok: bool = GameStart.mode == GameStart.Mode.MY_STAGE and GameStart.course == RunRecord.Course.MAIN \
			and GameStart.player_count == 1 and GameStart.my_stage_path == _path("my_stage_01.txt") \
			and not GameStart.saves_progress() and not _stages()._is_choosing_players()
	if not ok:
		print("  遊ぶ: 始め方 %d・人数 %d・ファイル %s" % [GameStart.mode, GameStart.player_count, GameStart.my_stage_path])
	return ok


func _check_players() -> bool:
	var row: MyStageRow = _row(TWO_PLAYER_FILE)
	row.play_button.grab_focus()
	await _press(KEY_ENTER)
	await _frames(2)
	var select: PlayerSelect = _stages()._player_select
	var shown: bool = select != null and select.visible and not (_stages().get_node("Content") as Control).visible
	var choices: PackedStringArray = PackedStringArray()
	for button: Node in (select.get_node("%CountList") as Control).get_children():
		if (button as Button).visible:
			choices.append((button as Button).text)
	var limited: bool = choices == PackedStringArray(["1人", "2人"])
	await _press(KEY_ESCAPE)
	await _frames(2)
	var back: bool = _stages().visible and not select.visible and _focused() == row.play_button
	await _press(KEY_ENTER)
	await _frames(2)
	(select.get_node("%CountList/Players2Button") as Button).pressed.emit()
	await _frames(2)
	(select.get_node("%CoopButton") as Button).pressed.emit()
	await _frames(2)
	var started: bool = GameStart.player_count == 2 and GameStart.my_stage_path == _path(TWO_PLAYER_FILE) \
			and (_stages().get_node("Content") as Control).visible
	# 前に4人で遊んでいても、このステージで選べる人数までにする。
	GameStart.player_count = 4
	row.play_button.pressed.emit()
	await _frames(2)
	var clamped: bool = _focused() != null and _focused().name == "Players2Button"
	await _press(KEY_ESCAPE)
	var ok: bool = shown and limited and back and started and clamped
	if not ok:
		print("  人数: 出る %s・選べるもの %s・Esc でもどる %s・2人で始まる %s・多い人数を直す %s" % [
				shown, choices, back, started, clamped])
	return ok


func _check_edit() -> bool:
	_row("my_stage_02.txt").edit_button.pressed.emit()
	var asked: bool = GameStart.edit_stage_path == _path("my_stage_02.txt")
	var maker: StageMaker = await _open_maker()
	var menu: StageMakerFileMenu = maker.get_node("%FileMenu") as StageMakerFileMenu
	var loaded: bool = menu.current_name == LONG_NAME and menu.current_path == _path("my_stage_02.txt") \
			and maker.data.enemy_cells.size() == 2 and GameStart.edit_stage_path.is_empty()
	# 保存していない変更がなければ、Esc ですぐ一覧へもどる。編集していたステージを選んでおく印が付く。
	maker.title_scene_path = "res://scenes/ui/title.tscn"
	maker.ask_back()
	var marked: bool = GameStart.opens_my_stages and GameStart.my_stage_path == _path("my_stage_02.txt")
	GameStart.opens_my_stages = false
	# 画面の切りかえは、ふさがる前に編集画面を消すと起きない。壁が片づくまでは、キーを受けつけないので待つ。
	_free(maker)
	marked = await _wait_for(func() -> bool: return not is_instance_valid(ScreenWipe._current)) and marked
	(_stages().get_node("Content/ToolRow/NewButton") as Button).pressed.emit()
	maker = await _open_maker()
	menu = maker.get_node("%FileMenu") as StageMakerFileMenu
	var fresh: bool = menu.current_path.is_empty() and maker.data.enemy_cells.is_empty()
	_free(maker)
	# 一覧を出したあとで、ファイルが消された・こわされたとき。
	GameStart.edit_stage_path = _path(BROKEN_FILE)
	maker = await _open_maker()
	menu = maker.get_node("%FileMenu") as StageMakerFileMenu
	var hint: String = (maker.get_node("%HintLabel") as Label).text
	var told: bool = menu.current_path.is_empty() and hint.contains("読めません")
	_free(maker)
	var ok: bool = asked and loaded and marked and fresh and told
	if not ok:
		print("  編集: ファイルを渡す %s・開く %s・もどる印 %s・新しいステージ %s・読めないわけ %s「%s」" % [
				asked, loaded, marked, fresh, told, hint])
	return ok


func _check_return() -> bool:
	(_title.get_node("%StageMakeButton") as Button).pressed.emit()
	await _frames(2)
	await _press(KEY_ESCAPE)
	var closed: bool = not _stages().visible and _focused() == _title.get_node("%StageMakeButton")
	# 遊び終わったあとのタイトル。いちばん下のステージでも、選んで、見える所に出す。
	GameStart.opens_my_stages = true
	GameStart.my_stage_path = _path("my_stage_01.txt")
	await _new_title()
	await _frames(3)
	var row: MyStageRow = _row("my_stage_01.txt")
	var opened: bool = _stages().visible and not GameStart.opens_my_stages and _focused() == row.play_button \
			and _is_shown(row)
	await _new_title()
	var once: bool = not _stages().visible
	var ok: bool = closed and opened and once
	if not ok:
		print("  もどる: Esc で閉じる %s・一覧を開いて選んでおく %s・次からは開かない %s" % [closed, opened, once])
	return ok


func _check_many() -> bool:
	var stages: MyStages = _stages()
	var folder: String = _folder + "_many"
	DirAccess.make_dir_recursive_absolute(folder)
	var expected: Array[String] = []
	for index: int in range(MANY_COUNT, 0, -1):
		var file_name: String = "my_stage_%02d.txt" % index
		DirAccess.copy_absolute(_path("my_stage_01.txt"), folder.path_join(file_name))
		expected.append(file_name)
	stages.folder = folder
	stages.open("")
	var first: int = _all_rows().size()
	await _frames(MANY_COUNT)
	var files: Array[String] = []
	for row: MyStageRow in _all_rows():
		files.append(row.entry.file_name)
	var filled: bool = first == MyStageList.FIRST_ROWS and files == expected and _focus_name() == "20遊"
	for step: int in MANY_COUNT:
		await _press(KEY_DOWN)
	var reached: bool = _focus_name() == "もどる"
	await _press(KEY_UP)
	await _frames(2)
	reached = reached and _focus_name() == "01遊" and _is_shown(_row("my_stage_01.txt"))
	stages.open(folder.path_join("my_stage_02.txt"))
	var at_once: bool = _focus_name() == "02遊"
	await _frames(3)
	at_once = at_once and _is_shown(_row("my_stage_02.txt"))
	for file_name: String in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file_name))
	DirAccess.remove_absolute(folder)
	var ok: bool = filled and reached and at_once
	if not ok:
		print("  多い: はじめに %d 行・そろう %s %s・キーで下まで %s・下のほうを選んでおく %s（いま %s）" % [
				first, filled, files, reached, at_once, _focus_name()])
	return ok


func _check_empty() -> bool:
	var stages: MyStages = _stages()
	stages.folder = _folder + "_empty"
	stages.open("")
	await _frames(3)
	var ok: bool = stages._empty_label.is_visible_in_tree() and not _list().visible \
			and _focused() == stages.get_node("Content/ToolRow/NewButton")
	await _press(KEY_DOWN)
	ok = ok and _focus_name() == "もどる"
	await _press(KEY_DOWN)
	ok = ok and _focus_name() == "切りかえ"
	await _press(KEY_DOWN)
	ok = ok and _focus_name() == "新しく"
	if not ok:
		print("  空: 説明 %s・選択 %s" % [stages._empty_label.is_visible_in_tree(), _focus_name()])
	return ok


## 本物の画面の切りかえで、一覧 → 遊ぶ → 一覧 → 編集 → 一覧 とまわる。この確認用シーンが消されないよう、
## その間だけ「いまのシーン」から外しておく。
func _check_round_trip() -> bool:
	_free_title()
	var tree: SceneTree = get_tree()
	tree.current_scene = null
	var steps: PackedStringArray = PackedStringArray()
	tree.change_scene_to_file("res://scenes/ui/title.tscn")
	var ok: bool = await _wait_for(func() -> bool: return tree.current_scene is Title)
	steps.append("タイトル %s" % ok)
	if ok:
		_current_title()._my_stages.play_selected.emit(_path("my_stage_01.txt"), 1)
		ok = await _wait_for(func() -> bool: return tree.current_scene is MyStageGame) and ok
		await _frames(30)
		steps.append("遊ぶ %s" % ok)
	if ok:
		var game: MyStageGame = tree.current_scene as MyStageGame
		ok = (game.get_node("Hud/StatusLabel") as Label).text.begins_with("たろうの面")
		game._pause()
		(game.get_node("Hud/PauseMenu/%TitleButton") as Button).pressed.emit()
		ok = await _wait_for(func() -> bool: return tree.current_scene is Title) and ok
		await _frames(30)
		ok = ok and _current_title()._my_stages.visible and not tree.paused
		steps.append("一覧へもどる %s" % ok)
	if ok:
		_current_title()._my_stages.edit_selected.emit(_path("my_stage_01.txt"))
		ok = await _wait_for(func() -> bool: return tree.current_scene is StageMaker)
		await _frames(30)
		ok = ok and (tree.current_scene.get_node("%FileMenu") as StageMakerFileMenu).current_name == "たろうの面"
		steps.append("編集 %s" % ok)
	if ok:
		(tree.current_scene as StageMaker).ask_back()
		ok = await _wait_for(func() -> bool: return tree.current_scene is Title)
		await _frames(30)
		ok = ok and _current_title()._my_stages.visible and GameStart.my_stage_path == _path("my_stage_01.txt")
		steps.append("編集からもどる %s" % ok)
	if tree.current_scene != null:
		tree.current_scene.queue_free()
	tree.current_scene = self
	if not ok:
		print("  行き来: ", "・".join(steps))
	return ok


func _current_title() -> Title:
	return get_tree().current_scene as Title


func _new_title() -> void:
	_free_title()
	_title = TITLE_SCENE.instantiate() as Title
	# 確認用シーンに残って結果を見られるよう、ほかの画面へは移らない設定にする。
	_title.game_scene_path = ""
	_title.stage_maker_scene_path = ""
	_title.my_stage_scene_path = ""
	_title.tutorial_scene_path = ""
	_title.settings_path = _settings_path
	_title.save_path = _save_path
	_title.record_path = _record_path
	_title.my_stages_folder = _folder
	get_tree().root.add_child.call_deferred(_title)
	await _frames(4)


func _free_title() -> void:
	if _title != null:
		_free(_title)
		_title = null


func _open_maker() -> StageMaker:
	var maker: StageMaker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	maker.title_scene_path = ""
	maker.save_path = _save_path
	get_tree().root.add_child.call_deferred(maker)
	await _frames(3)
	return maker


func _free(node: Node) -> void:
	node.get_parent().remove_child(node)
	node.queue_free()


## 01〜07 のステージと、読めない 08 を書く。敵の数は番号と同じ（03 だけは0台）。04 だけはスタート位置が2つ。
func _write_stages() -> void:
	var store: CustomStageStore = CustomStageStore.new(_folder)
	for index: int in NAMES.size():
		var data: StageData = StageEdit.make_new()
		var file_name: String = "my_stage_%02d.txt" % (index + 1)
		for enemy: int in 0 if file_name == NO_ENEMY_FILE else index + 1:
			StageEdit.place_enemy(data, "brown", Vector2i(12 + enemy, 5), StageEdit.MAX_ENEMIES)
		if file_name == TWO_PLAYER_FILE:
			StageEdit.place(data, StageEdit.Part.START_2, Vector2i(2, 11))
		var error: String = store.write(_path(file_name), data, NAMES[index])
		if not error.is_empty():
			print("  書けない: ", error)
	var broken: FileAccess = FileAccess.open(_path(BROKEN_FILE), FileAccess.WRITE)
	broken.store_string("name=こわれた\nabc\n")
	broken.close()


func _path(file_name: String) -> String:
	return _folder.path_join(file_name)


func _stages() -> MyStages:
	return _title.get_node("MyStages") as MyStages


func _list() -> MyStageList:
	return _stages().get_node("Content/Scroll") as MyStageList


func _all_rows() -> Array[MyStageRow]:
	var rows: Array[MyStageRow] = []
	rows.assign(_list().get_node("Rows").get_children())
	return rows


func _row(file_name: String) -> MyStageRow:
	for row: MyStageRow in _all_rows():
		if row.entry.file_name == file_name:
			return row
	return null


## 行の全体が、一覧の見える所にあるか。
func _is_shown(row: MyStageRow) -> bool:
	return _list().get_global_rect().grow(1.0).encloses(row.get_global_rect())


func _texts(row: MyStageRow) -> Array[String]:
	return [row._name_label.text, row._detail_label.text]


func _focused() -> Control:
	return get_viewport().gui_get_focus_owner()


func _focused_row() -> MyStageRow:
	for row: MyStageRow in _all_rows():
		if _focused() != null and row.is_ancestor_of(_focused()):
			return row
	return null


## いま選んでいるもの（例: 「06遊」「03編」「もどる」「新しく」）。
func _focus_name() -> String:
	var row: MyStageRow = _focused_row()
	if row != null:
		return row.entry.file_name.trim_prefix("my_stage_").left(2) + ("遊" if _focused() == row.play_button else "名" if _focused() == row.rename_button
				else "消" if _focused() == row.delete_button else "編")
	if _focused() == null:
		return "なし"
	return {"BackButton": "もどる", "NewButton": "新しく", "Tab0": "切りかえ"}.get(String(_focused().name), String(_focused().name)) as String


func _press(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = pressed
		Input.parse_input_event(event)
		await _frames(1)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _wait_for(condition: Callable) -> bool:
	for i: int in WAIT_TIMEOUT_FRAMES:
		if condition.call() as bool:
			return true
		await get_tree().process_frame
	return false


func _reset_statics() -> void:
	GameStart.mode = GameStart.Mode.TRIAL
	GameStart.course = RunRecord.Course.MAIN
	GameStart.player_count = GameStart.MIN_PLAYERS
	GameStart.my_stage_path = ""
	GameStart.edit_stage_path = ""
	GameStart.opens_my_stages = false


func _clean() -> void:
	if DirAccess.dir_exists_absolute(_folder):
		for file_name: String in DirAccess.get_files_at(_folder):
			DirAccess.remove_absolute(_path(file_name))
		DirAccess.remove_absolute(_folder)
	for path: String in [_settings_path, _save_path, _record_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
