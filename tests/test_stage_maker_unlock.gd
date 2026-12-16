extends Control
## ステージメイクで、使える敵の色と台数の上限が、本編の進み具合で増えることの確認用（手順 5）。
## 次のことを自動で調べて OK / NG を出す:
## ・初登場: 色ごとの初めて出てくる面を、ステージファイルの「ふつう」の配置から数えると、下の FIRST_STAGES と同じ
## ・進み具合: 記録なしなら灰・茶だけ。6 面まで着いたら灰・茶・青。51 面まで着いたら 14 色ぜんぶ
## ・上限: 最後の面をクリアしていなければ 8 台、クリアしていれば 12 台（色も全部）
## ・セーブ: 「最後の面をクリアした」印を書いて読み直せる。印のない古いセーブ・true でない値は、クリアしていない
## ・見た目: 使えない色のボタンには鍵の印が出て、絵は白黒になる。使える色には鍵が出ない
## ・押せない: 使えない色を押しても選ばれず、「黄は、7 面をクリアすると使えます」と出る。一覧は開いたまま
## ・もらったステージ: 使えない色が入ったファイルも開けて、テストプレイを始められる。その敵は消せる
## ・切りかえ: 開発用の切りかえで全部使える（12 台）になり、もう一度で元にもどる
## ・最後の面: 「はじめから」で最後の面をクリアすると、セーブに印がつく。「面をえらぶ」ではつかない
## 本物のセーブと保存場所はよごさないよう、確認用のファイルとフォルダを使い、終わったら消す。
## 調べ終わると、6 面まで着いたことにした編集画面を手でさわれる（F9 での切りかえは、エディタから動かしたときだけ）。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const TEST_SAVE_PATH: String = "user://test_stage_maker_unlock.cfg"
const TEST_FOLDER: String = "user://test_stage_maker_unlock"
## 「ふつう」の配置で、色が初めて出てくる面（ステージファイルを数えた結果。面の敵を入れかえたら、ここも直す）。
const FIRST_STAGES: Dictionary[String, int] = {
	"gray": 1, "brown": 2, "blue": 5, "yellow": 7, "lime": 9, "purple": 11,
	"red": 15, "black": 20, "white": 20, "orange": 24, "cyan": 27, "graybrown": 30,
	"pink": 45, "gold": 50,
}
## 6 面まで着いた（1〜5 面をクリアした）ことにする記録と、そのとき使える色。
const REACHED_STAGE: int = 6
const REACHED_COLORS: Array[String] = ["gray", "brown", "blue"]
const START_COLORS: Array[String] = ["gray", "brown"]
## 全部の色が使える、着いた面（いちばん遅い初登場の 50 面をクリアした）。
const ALL_COLORS_STAGE: int = 51
const LOCKED_TYPE: String = "yellow"
const LOCKED_CELL: Vector2i = Vector2i(20, 8)
const OTHER_LOCKED_TYPE: String = "black"
const OTHER_LOCKED_CELL: Vector2i = Vector2i(20, 12)
const EXTRA_CELL: Vector2i = Vector2i(10, 4)
## 本編を動かす間だけ、時間を早送りする倍率と、表示が切りかわるのを待つ上限（ゲームの中の秒）。
const AUTO_TIME_SCALE: float = 4.0
const WAIT_TIMEOUT: float = 6.0
const INPUT_FRAMES: int = 2
const PANEL_LAYER: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = [
	"初登場", "進み具合", "上限", "セーブ", "見た目", "押せない", "もらったステージ", "切りかえ", "最後の面",
]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _maker: StageMaker = null
var _menu: StageMakerEnemyMenu = null
var _hint: StageMakerHint = null
var _main: Node2D = null
var _panel: ColorRect = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	_clean_up()
	_set_check(0, _check_first_stages())
	_set_check(1, _check_progress())
	_set_check(2, _check_limit())
	_set_check(3, _check_save())
	_set_check(4, await _check_look())
	_set_check(5, await _check_locked_press())
	_set_check(6, await _check_received())
	_set_check(7, await _check_toggle())
	_set_check(8, await _check_last_stage())
	_clean_up()
	var parts: PackedStringArray = PackedStringArray()
	var failed: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
		if _checks[index] != Check.OK:
			failed.append(CHECK_NAMES[index])
	print("色と上限の解放の確認: " + " / ".join(parts))
	# 調べ終わったら、6 面まで着いたことにした編集画面を手でさわれるようにする。
	await _new_maker(StageMakerUnlocks.new(REACHED_STAGE, false))
	_label.text = ("色と上限の解放の確認: %d 項目すべて OK" % CHECK_NAMES.size() if failed.is_empty()
			else "色と上限の解放の確認: NG（%s）" % "・".join(failed))
	_fit_panel()


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _check_first_stages() -> bool:
	var counted: Dictionary[String, int] = StageMakerUnlocks.first_stages()
	var different: PackedStringArray = PackedStringArray()
	for type: String in FIRST_STAGES:
		if counted.get(type, 0) != FIRST_STAGES[type]:
			different.append("%s %d 面（%d 面のはず）" % [type, counted.get(type, 0), FIRST_STAGES[type]])
	_notes[0] = "%d 色を数えた%s" % [counted.size(), "" if different.is_empty() else "。ちがう: " + "、".join(different)]
	return different.is_empty() and counted.size() == FIRST_STAGES.size()


func _check_progress() -> bool:
	var none: Array[String] = _unlocked_colors(StageMakerUnlocks.new())
	var reached: Array[String] = _unlocked_colors(StageMakerUnlocks.new(REACHED_STAGE, false))
	var all_colors: Array[String] = _unlocked_colors(StageMakerUnlocks.new(ALL_COLORS_STAGE, false))
	# 初登場の面に着いただけ（まだクリアしていない）では使えない。
	var just_reached: bool = not StageMakerUnlocks.new(FIRST_STAGES["blue"], false).is_unlocked("blue")
	var locked: Dictionary[String, int] = StageMakerUnlocks.new(REACHED_STAGE, false).locked_colors()
	_notes[1] = "記録なし %s、6 面まで %s、51 面まで %d 色、5 面に着いただけで青 %s、6 面までのとき黄は %d 面で解放" % [
			",".join(none), ",".join(reached), all_colors.size(), "使えない" if just_reached else "使える",
			locked.get(LOCKED_TYPE, 0)]
	return (none == START_COLORS and reached == REACHED_COLORS and all_colors.size() == FIRST_STAGES.size()
			and just_reached and locked.get(LOCKED_TYPE, 0) == FIRST_STAGES[LOCKED_TYPE])


func _check_limit() -> bool:
	var not_cleared: int = StageMakerUnlocks.new(StageMakerUnlocks.EVERY_STAGE, false).max_enemies()
	var cleared: StageMakerUnlocks = StageMakerUnlocks.new(GameStart.FIRST_STAGE, true)
	_notes[2] = "最後の面をクリアしていない %d 台、クリアした %d 台（色 %d 色）" % [
			not_cleared, cleared.max_enemies(), _unlocked_colors(cleared).size()]
	return (not_cleared == StageEdit.MAX_ENEMIES and cleared.max_enemies() == StageEdit.MAX_ENEMIES_FULL
			and _unlocked_colors(cleared).size() == FIRST_STAGES.size())


func _check_save() -> bool:
	var save: SaveData = SaveData.new(TEST_SAVE_PATH)
	save.read()
	save.record_reached(REACHED_STAGE, Difficulty.Level.NORMAL)
	var before: bool = StageMakerUnlocks.from_save(TEST_SAVE_PATH).cleared_all
	save.record_all_clear()
	var reread: StageMakerUnlocks = StageMakerUnlocks.from_save(TEST_SAVE_PATH)
	var after: bool = reread.cleared_all and reread.reached_stage == REACHED_STAGE
	var old_save: bool = _cleared_in("[progress]\nreached_stage=5\n")
	var wrong_value: bool = _cleared_in("[progress]\nreached_stage=5\ncleared_all=\"yes\"\n")
	_notes[3] = "印を書く前 %s、書いたあと %s（着いた面 %d）、印のない古いセーブ %s、true でない値 %s" % [
			_yes(before), _yes(after), reread.reached_stage, _yes(old_save), _yes(wrong_value)]
	DirAccess.remove_absolute(TEST_SAVE_PATH)
	return not before and after and not old_save and not wrong_value


func _check_look() -> bool:
	await _new_maker(StageMakerUnlocks.new(REACHED_STAGE, false))
	var yellow_locked: bool = _lock_visible(LOCKED_TYPE) and _icon_is_gray(LOCKED_TYPE)
	var blue_open: bool = not _lock_visible("blue") and not _icon_is_gray("blue")
	var count: int = 0
	for type: String in FIRST_STAGES:
		count += 1 if _lock_visible(type) else 0
	_notes[4] = "黄: 鍵 %s・白黒 %s、青: 鍵 %s・白黒 %s、鍵のある色 %d 色、上限 %d 台" % [
			_yes(_lock_visible(LOCKED_TYPE)), _yes(_icon_is_gray(LOCKED_TYPE)), _yes(_lock_visible("blue")),
			_yes(_icon_is_gray("blue")), count, _maker.max_enemies]
	return (yellow_locked and blue_open and count == FIRST_STAGES.size() - REACHED_COLORS.size()
			and _maker.max_enemies == StageEdit.MAX_ENEMIES)


func _check_locked_press() -> bool:
	await _new_maker(StageMakerUnlocks.new(REACHED_STAGE, false))
	_menu.pressed.emit()
	await _wait()
	(_maker.find_child("EnemyButton_%s" % LOCKED_TYPE, true, false) as Button).pressed.emit()
	await _wait()
	var from_list: bool = _maker.selected_enemy != LOCKED_TYPE and _menu.is_open()
	var message: String = _hint.problem
	_menu.close()
	# 一覧を通さずに選ぼうとしても（確認用シーンなど）、選ばれない。
	_maker.select_enemy(OTHER_LOCKED_TYPE)
	var direct: bool = _maker.selected_enemy != OTHER_LOCKED_TYPE
	var expected: String = StageEditProblem.LOCKED_COLOR % [
			Constants.ENEMY_LABELS[LOCKED_TYPE], StageMakerUnlocks.unlock_text(FIRST_STAGES[LOCKED_TYPE])]
	_notes[5] = "黄を押す → 選ばれ%s・一覧は%s・「%s」、直接 黒を選ぶ → 選ばれ%s" % [
			"ない" if _maker.selected_enemy != LOCKED_TYPE else "た", "開いたまま" if from_list else "閉じた",
			message, "ない" if direct else "た"]
	return from_list and message == expected and direct


func _check_received() -> bool:
	var data: StageData = StageEdit.make_new()
	StageEdit.place_enemy(data, LOCKED_TYPE, LOCKED_CELL, StageEdit.MAX_ENEMIES_FULL)
	StageEdit.place_enemy(data, OTHER_LOCKED_TYPE, OTHER_LOCKED_CELL, StageEdit.MAX_ENEMIES_FULL)
	CustomStageStore.new(TEST_FOLDER).write(TEST_FOLDER.path_join("my_stage_01.txt"), data, "もらった面")
	await _new_maker(StageMakerUnlocks.new(REACHED_STAGE, false))
	var file_menu: StageMakerFileMenu = _maker.find_child("FileMenu", true, false) as StageMakerFileMenu
	file_menu.open_load_list()
	await _wait()
	file_menu.load_selected()
	await _wait()
	var opened: bool = _maker.data.enemy_types.has(LOCKED_TYPE) and _maker.data.enemy_types.has(OTHER_LOCKED_TYPE)
	var played: bool = _maker.start_test_play()
	await _wait()
	_maker.get_node("TestPlay").finished.emit(StageTestPlay.Result.QUIT)
	await _wait()
	await _click(LOCKED_CELL, MOUSE_BUTTON_RIGHT)
	var erased: bool = not _maker.data.enemy_cells.has(LOCKED_CELL)
	_notes[6] = "黄と黒の入ったファイル → 開け%s、テストプレイ %s、黄を消す → %s" % [
			"た" if opened else "ない", "始まった" if played else "始まらない", "消えた" if erased else "消えない"]
	return opened and played and erased


func _check_toggle() -> bool:
	await _new_maker(StageMakerUnlocks.new(REACHED_STAGE, false))
	_maker.save_path = TEST_SAVE_PATH
	_maker.toggle_unlock_all()
	var all_open: bool = not _menu.is_locked(LOCKED_TYPE) and _maker.max_enemies == StageEdit.MAX_ENEMIES_FULL
	_maker.select_enemy(LOCKED_TYPE)
	var picked: bool = _maker.selected_enemy == LOCKED_TYPE
	var note: String = _hint.note
	# もどすと、セーブ（記録なし）どおりになる。選んでいた使えない色は、木の壁にもどる。
	_maker.toggle_unlock_all()
	var back: bool = (_menu.is_locked(LOCKED_TYPE) and _maker.max_enemies == StageEdit.MAX_ENEMIES
			and _maker.selected_enemy == StageEdit.NO_ENEMY and _maker.selected_part == StageEdit.Part.WALL)
	_notes[7] = "切りかえ → 黄 %s・%d 台（「%s」）、黄を選ぶ %s、もどす → 黄 %s・選んでいた黄は%s" % [
			"使える" if all_open else "使えない", StageEdit.MAX_ENEMIES_FULL if all_open else _maker.max_enemies, note,
			"できた" if picked else "できない", "使えない" if _menu.is_locked(LOCKED_TYPE) else "使える",
			"木の壁にもどった" if back else "そのまま"]
	return all_open and picked and back


func _check_last_stage() -> bool:
	# いまの編集画面は、本編のじゃまにならないよう片づける。
	remove_child(_maker)
	_maker.queue_free()
	_maker = null
	Engine.time_scale = AUTO_TIME_SCALE
	var results: Array[bool] = []
	for mode: GameStart.Mode in [GameStart.Mode.NEW_GAME, GameStart.Mode.STAGE_SELECT]:
		DirAccess.remove_absolute(TEST_SAVE_PATH)
		GameStart.mode = mode
		GameStart.stage_number = StageLoader.count_stages()
		GameStart.difficulty = Difficulty.Level.NORMAL
		_main = MAIN_SCENE.instantiate() as Node2D
		_main.set("save_path", TEST_SAVE_PATH)
		add_child(_main)
		move_child(_main, 0)
		var started: bool = await _wait_for(_is_playing)
		for enemy: Enemy in (_main.get_node("World") as World).get_enemies():
			enemy.take_hit()
		var finished: bool = await _wait_for(_has_message)
		var save: SaveData = SaveData.new(TEST_SAVE_PATH)
		save.read()
		results.append(started and finished and save.cleared_all)
		remove_child(_main)
		_main.queue_free()
		_main = null
	Engine.time_scale = 1.0
	DirAccess.remove_absolute(TEST_SAVE_PATH)
	_notes[8] = "最後の面（%d 面）をクリア: はじめから → 印 %s、面をえらぶ → 印 %s" % [
			StageLoader.count_stages(), "ついた" if results[0] else "つかない", "ついた" if results[1] else "つかない"]
	return results[0] and not results[1]


## 編集画面を作り直して、unlocks の進み具合にする（保存は確認用のフォルダへ。タイトルへは移らない）。
func _new_maker(unlocks: StageMakerUnlocks) -> void:
	if _maker != null:
		remove_child(_maker)
		_maker.queue_free()
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.save_path = TEST_SAVE_PATH
	(_maker.find_child("FileMenu", true, false) as StageMakerFileMenu).folder = TEST_FOLDER
	add_child(_maker)
	move_child(_maker, 0)
	_maker.apply_unlocks(unlocks)
	_menu = _maker.find_child("EnemyMenu", true, false) as StageMakerEnemyMenu
	_hint = _maker.find_child("HintLabel", true, false) as StageMakerHint
	await _wait()


func _unlocked_colors(unlocks: StageMakerUnlocks) -> Array[String]:
	var colors: Array[String] = []
	for type: String in FIRST_STAGES:
		if unlocks.is_unlocked(type):
			colors.append(type)
	return colors


func _cleared_in(text: String) -> bool:
	var file: FileAccess = FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	file.store_string(text)
	file.close()
	return StageMakerUnlocks.from_save(TEST_SAVE_PATH).cleared_all


func _lock_visible(type: String) -> bool:
	var item: Node = _maker.find_child("EnemyButton_%s" % type, true, false)
	return (item.get_node("Lock") as Control).visible


## 一覧のボタンの戦車の絵が、白黒で描かれているか（色の赤・緑・青が同じなら白黒）。
func _icon_is_gray(type: String) -> bool:
	var item: Node = _maker.find_child("EnemyButton_%s" % type, true, false)
	var icon: StageIntro.TankIcon = item.get_node("Icon") as StageIntro.TankIcon
	return is_equal_approx(icon.color.r, icon.color.g) and is_equal_approx(icon.color.g, icon.color.b)


func _is_playing() -> bool:
	var world: World = _main.get_node_or_null("World") as World
	return (world != null and world.process_mode != Node.PROCESS_MODE_DISABLED
			and (_main.get_node("Hud/MessageLabel") as Label).text.is_empty())


func _has_message() -> bool:
	return not (_main.get_node("Hud/MessageLabel") as Label).text.is_empty()


func _wait_for(condition: Callable) -> bool:
	var waited: float = 0.0
	while not (condition.call() as bool):
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
		if waited > WAIT_TIMEOUT:
			return false
	return true


func _clean_up() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(TEST_SAVE_PATH)
	if DirAccess.dir_exists_absolute(TEST_FOLDER):
		for file_name: String in DirAccess.get_files_at(TEST_FOLDER):
			DirAccess.remove_absolute(TEST_FOLDER.path_join(file_name))
		DirAccess.remove_absolute(TEST_FOLDER)


static func _yes(value: bool) -> String:
	return "はい" if value else "いいえ"


func _click(cell: Vector2i, button: MouseButton) -> void:
	var point: Vector2 = get_viewport().get_final_transform() * _maker.cell_to_screen(cell)
	for pressed: bool in [true, false]:
		var event: InputEventMouseButton = InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = button
		event.pressed = pressed
		Input.parse_input_event(event)
		await _wait()


func _wait() -> void:
	for frame: int in INPUT_FRAMES:
		await get_tree().process_frame


func _set_check(index: int, ok: bool) -> void:
	_checks[index] = Check.OK if ok else Check.NG
	_update_label()


func _make_panel() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	# 本編を動かしている間も、結果が本編の表示（CanvasLayer の 1 番）の上に見えるように。
	layer.layer = PANEL_LAYER
	add_child(layer)
	_panel = ColorRect.new()
	_panel.color = PANEL_COLOR
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_panel)
	_label = Label.new()
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_panel.add_child(_label)


func _update_label() -> void:
	var lines: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		lines.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	_label.text = "\n".join(lines)
	_fit_panel()


func _fit_panel() -> void:
	_label.reset_size()
	_panel.size = _label.get_combined_minimum_size() + Vector2(TEXT_MARGIN * 2.0, 4.0)
