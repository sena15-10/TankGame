extends Control
## エクストラステージ（EX-1〜EX-10）と、ステージメイクでのダークレッドの解放の確認用。
## 次のことを自動で調べて OK / NG を出す:
## ・読みこみ: EX-1〜EX-10 の 10 面が、3 つの難易度とも読める。敵は 10 台まで。EX-10 にダークレッドがいる
## ・呼び方: 面は「EX-3」、記録は「EX-7まで」「全面クリア」と出る。床はこわれた道路で、壁は黒い壁
## ・タイトル: 本編の最後の面をクリアするまで「エクストラ」ボタンは出ない。クリアすると出る
## ・セーブしない: エクストラで遊んでも、本編の「つづきから」のセーブは変わらない
## ・通しの記録: エクストラを EX-1 から EX-10 までクリアすると、記録のエクストラの欄に「全面クリア」が入る。本編の欄は変わらない
## ・残機: エクストラは 5 から始まり、EX-5 をクリアすると「残機 +3」が出て 8 になる。最大は 9。本編は 3 から +1 のまま
## ・解放: ダークレッドは、本編を全部クリアしても置けず、エクストラをクリアすると置ける。鍵の文字は「EX-10クリア」。
## 　クリアの印は、通しの記録とは別にセーブにも残る（設定の「自分と味方の弾」が「当たらない」で記録に入らない回でも
## 　置けるように）。面を飛ばした回（確認用のキー）では残らない
## 本物のセーブと記録はよごさないよう、確認用のファイルを使い、終わったら消す。

enum Check { WAITING, OK, NG }

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
const TEST_SAVE_PATH: String = "user://test_extra_stages_save.cfg"
const TEST_RECORD_PATH: String = "user://test_extra_stages_records.cfg"
## 作らないファイル（通しの記録がないときを確かめる）。
const NO_RECORD_PATH: String = "user://test_extra_stages_no_records.cfg"
## クリアの印が残るはずの順（記録に入る回・面を飛ばした回・「当たらない」で記録に入らない回）。
const CLEAR_FLAGS: Array[bool] = [true, false, true]
const EXTRA: RunRecord.Course = RunRecord.Course.EXTRA
const EXTRA_STAGES: int = 10
const MAX_EXTRA_ENEMIES: int = 10
const BOSS_TYPE: String = "darkred"
## 本編のセーブに書いておく、着いた面（エクストラで遊んでも、この値のままかを見る）。
const MAIN_REACHED_STAGE: int = 23
## 本編を動かす間だけ、時間を早送りする倍率と、表示が切りかわるのを待つ上限（ゲームの中の秒）。
const AUTO_TIME_SCALE: float = 4.0
const WAIT_TIMEOUT: float = 12.0
const PANEL_LAYER: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = ["読みこみ", "呼び方", "タイトル", "セーブしない", "通しの記録", "解放", "残機"]
## 残機が増える面と、遊んでいる間に見えるはずの残機（増える前と後）・増えたときの文字。
const BONUS_STAGE: int = 5
const LIVES_BEFORE: int = 5
const LIVES_AFTER: int = 8
const BONUS_TEXT: String = "残機 +3"
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _main: Node2D = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []
## 通しで遊んだときに、開始表示に出た面の呼び方（EX-1〜EX-10 の順に出たかを見る）。
var _seen_labels: PackedStringArray = PackedStringArray()
## セーブにクリアの印が残ったか（CLEAR_FLAGS の順）。
var _clear_flags: Array[bool] = []
## 通しで遊んだときの、各面の残機と、クリアしたときに「CLEAR」の下に出た文字。
var _seen_lives: PackedInt32Array = PackedInt32Array()
var _seen_hints: PackedStringArray = PackedStringArray()


func _ready() -> void:
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_clean_up()
	_set_check(0, _check_load())
	_set_check(1, _check_labels())
	_set_check(2, await _check_title())
	var played: bool = await _play_through()
	_set_check(3, played and _check_save_kept())
	_set_check(4, played and _check_record())
	_set_check(5, await _check_unlock())
	_set_check(6, played and _check_lives())
	_clean_up()
	GameStart.course = RunRecord.Course.MAIN
	var parts: PackedStringArray = PackedStringArray()
	var failed: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
		if _checks[index] != Check.OK:
			failed.append(CHECK_NAMES[index])
	print("エクストラステージの確認: " + " / ".join(parts))
	_label.text = ("エクストラステージの確認: %d 項目すべて OK" % CHECK_NAMES.size() if failed.is_empty()
			else "エクストラステージの確認: NG（%s）" % "・".join(failed))


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	GameStart.course = RunRecord.Course.MAIN


func _check_load() -> bool:
	var count: int = CourseStages.count_stages(EXTRA)
	var bad: PackedStringArray = PackedStringArray()
	var most: int = 0
	for stage: int in range(1, count + 1):
		for level: Difficulty.Level in Difficulty.KEYS:
			var data: StageData = StageLoader.load_stage(CourseStages.stage_path(EXTRA, stage), level)
			if data == null or data.enemy_types.size() > MAX_EXTRA_ENEMIES:
				bad.append("EX-%d" % stage)
				continue
			most = maxi(most, data.enemy_types.size())
	var last: StageData = StageLoader.load_stage(CourseStages.stage_path(EXTRA, count))
	var has_boss: bool = last != null and last.enemy_types.has(BOSS_TYPE)
	_notes[0] = "%d 面、敵は最大 %d 台、EX-%d にダークレッド %s%s" % [count, most, count, _yes(has_boss),
			"" if bad.is_empty() else "、読めない面 " + ",".join(bad)]
	return count == EXTRA_STAGES and bad.is_empty() and has_boss


func _check_labels() -> bool:
	var data: StageData = StageLoader.load_stage(CourseStages.stage_path(EXTRA, 3))
	CourseStages.apply_look(EXTRA, data)
	var road: bool = ExtraRoadStyle.applies_to(data) and WallDarkStyle.uses_dark(data)
	var label: String = CourseStages.label(EXTRA, 3)
	var reach: String = CourseStages.reach_text(EXTRA, 7, false)
	var all_clear: String = CourseStages.reach_text(EXTRA, EXTRA_STAGES, true)
	var main_label: String = CourseStages.label(RunRecord.Course.MAIN, 23)
	_notes[1] = "%s・%s・%s・本編 %s・道路の床と黒い壁 %s" % [label, reach, all_clear, main_label, _yes(road)]
	return (label == "EX-3" and reach == "EX-7まで" and all_clear == "全面クリア"
			and main_label == "STAGE 23" and road)


## 本編をクリアしていないセーブと、クリアしたセーブで、タイトルを開いてボタンを見る。
func _check_title() -> bool:
	var shown: Array[bool] = []
	for cleared: bool in [false, true]:
		_write_save(MAIN_REACHED_STAGE, cleared)
		var title: Control = TITLE_SCENE.instantiate() as Control
		title.set("save_path", TEST_SAVE_PATH)
		title.set("record_path", TEST_RECORD_PATH)
		add_child(title)
		move_child(title, 0)
		await get_tree().process_frame
		shown.append((title.find_child("ExtraButton", true, false) as Button).visible)
		remove_child(title)
		title.queue_free()
	_notes[2] = "クリア前 %s・クリア後 %s" % ["出る" if shown[0] else "出ない", "出る" if shown[1] else "出ない"]
	return not shown[0] and shown[1]


## エクストラを「はじめから」で EX-1 から遊び、各面の敵を倒して EX-10 までクリアする。
func _play_through() -> bool:
	_write_save(MAIN_REACHED_STAGE, true)
	Engine.time_scale = AUTO_TIME_SCALE
	GameStart.course = EXTRA
	GameStart.mode = GameStart.Mode.NEW_GAME
	GameStart.player_count = GameStart.MIN_PLAYERS
	GameStart.difficulty = Difficulty.Level.NORMAL
	# タイトル画面を通ると、本物の設定が Bullet.hits_allies に入る。本物の設定が「当たらない」でも、記録に入る回にする。
	Bullet.hits_allies = true
	_main = MAIN_SCENE.instantiate() as Node2D
	_main.set("save_path", TEST_SAVE_PATH)
	_main.set("record_path", TEST_RECORD_PATH)
	add_child(_main)
	move_child(_main, 0)
	var ok: bool = true
	for stage: int in range(1, EXTRA_STAGES + 1):
		if not await _wait_for(_shows_stage_name):
			ok = false
			break
		_seen_labels.append((_main.get_node("Hud/MessageLabel") as Label).text)
		if not await _wait_for(_is_playing):
			ok = false
			break
		_seen_lives.append((_main.get("_lives") as Lives).count)
		for enemy: Enemy in (_main.get_node("World") as World).get_enemies():
			enemy.take_hit()
		if stage < EXTRA_STAGES:
			# 最後の面はすぐリザルトへ進むので、「CLEAR」の下の文字は見ない。
			if not await _wait_for(_shows_clear):
				ok = false
				break
			_seen_hints.append((_main.get_node("Hud/HintLabel") as Label).text)
	ok = ok and await _wait_for(_extra_recorded)
	# クリアの印（ダークレッドの解放）がセーブに残ったかを見る。続けて、面を飛ばした回と、「当たらない」で記録に
	# 入らない回のクリアを、ゲームの中の印を入れかえて起こす（もう一度 10 面を遊ぶ代わり）。
	_clear_flags = [_has_clear_flag()]
	for passed_allies: bool in [false, true]:
		_set_clear_flag(false)
		_main.set("_counts_as_run", false)
		_main.set("_passed_allies", passed_allies)
		_main.call("_save_all_clear")
		_clear_flags.append(_has_clear_flag())
	Engine.time_scale = 1.0
	remove_child(_main)
	_main.queue_free()
	_main = null
	GameStart.course = RunRecord.Course.MAIN
	return ok


func _check_save_kept() -> bool:
	var save: SaveData = SaveData.new(TEST_SAVE_PATH)
	save.read()
	_notes[3] = "遊んだあとの本編のセーブ %d 面（はじめ %d 面）" % [save.reached_stage, MAIN_REACHED_STAGE]
	return save.reached_stage == MAIN_REACHED_STAGE


func _check_record() -> bool:
	var extra: RunRecord = RunRecord.new(EXTRA, TEST_RECORD_PATH)
	extra.read()
	var main: RunRecord = RunRecord.new(RunRecord.Course.MAIN, TEST_RECORD_PATH)
	main.read()
	var level: Difficulty.Level = Difficulty.Level.NORMAL
	var in_order: bool = _seen_labels.size() == EXTRA_STAGES
	for index: int in _seen_labels.size():
		in_order = in_order and _seen_labels[index].begins_with(CourseStages.label(EXTRA, index + 1))
	_notes[4] = "出た面 %s・エクストラ %s・本編の記録 %s" % [",".join(_seen_labels),
			CourseStages.reach_text(EXTRA, extra.reached_stages[level], extra.all_clears[level]),
			"あり" if main.has_any_record() else "なし"]
	return in_order and extra.all_clears[level] and not main.has_any_record()


## ダークレッドが、本編を全部クリアしただけでは置けず、エクストラをクリアすると置けること。
func _check_unlock() -> bool:
	var before: StageMakerUnlocks = StageMakerUnlocks.new(StageMakerUnlocks.EVERY_STAGE, true, false)
	var locked: Dictionary[String, int] = before.locked_colors()
	var others_open: bool = before.is_unlocked("black") and before.is_unlocked("gold")
	var lock_text: String = StageMakerUnlocks.unlock_text(locked.get(BOSS_TYPE, 0))
	# セーブの印だけ（通しの記録がない。「当たらない」でクリアした回）でも置ける。
	var by_flag: bool = StageMakerUnlocks.from_save(TEST_SAVE_PATH, NO_RECORD_PATH).is_unlocked(BOSS_TYPE)
	_set_clear_flag(false)
	var by_nothing: bool = StageMakerUnlocks.from_save(TEST_SAVE_PATH, NO_RECORD_PATH).is_unlocked(BOSS_TYPE)
	# 通しで EX-10 までクリアした記録（_play_through で書いたもの）だけでも置ける（印を書く前の版でクリアした人）。
	var after: StageMakerUnlocks = StageMakerUnlocks.from_save(TEST_SAVE_PATH, TEST_RECORD_PATH)
	var opened: bool = after.is_unlocked(BOSS_TYPE) and by_flag and not by_nothing and _clear_flags == CLEAR_FLAGS
	# 編集画面の一覧の文字も見る。
	var maker: StageMaker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	maker.title_scene_path = ""
	maker.save_path = TEST_SAVE_PATH
	add_child(maker)
	maker.apply_unlocks(before)
	await get_tree().process_frame
	var palette_text: String = ""
	var item: Node = maker.find_child("PaletteButton_%s" % BOSS_TYPE, true, false)
	if item != null:
		for child: Node in item.find_children("*", "Label", true, false):
			palette_text += (child as Label).text
	remove_child(maker)
	maker.queue_free()
	_notes[5] = "全クリア後 %s（%s）・黒と金 %s・エクストラクリア後 %s（印 %s・印だけ %s・何もなし %s）・一覧「%s」" % [
			"置けない" if not before.is_unlocked(BOSS_TYPE) else "置ける", lock_text,
			"置ける" if others_open else "置けない", "置ける" if opened else "置けない", _clear_flags,
			"置ける" if by_flag else "置けない", "置ける" if by_nothing else "置けない", palette_text]
	return (not before.is_unlocked(BOSS_TYPE) and lock_text == "EX-10" and others_open and opened
			and palette_text.contains("EX-10クリア"))


## 通しで見た残機と、最大で止まること、本編の数え方が変わっていないことを確かめる。
func _check_lives() -> bool:
	var ok: bool = _seen_lives.size() == EXTRA_STAGES and _seen_hints.size() == EXTRA_STAGES - 1
	for index: int in _seen_lives.size():
		ok = ok and _seen_lives[index] == (LIVES_BEFORE if index < BONUS_STAGE else LIVES_AFTER)
	for index: int in _seen_hints.size():
		ok = ok and _seen_hints[index] == (BONUS_TEXT if index == BONUS_STAGE - 1 else "")
	# 残機が多いときは、最大の 9 で止まり、増えた分だけを返す。
	var lives: Lives = Lives.new()
	lives.reset(EXTRA)
	lives.count = Lives.MAX_COUNT - 1
	var gained: int = _clear_until_bonus(lives)
	ok = ok and gained == 1 and lives.count == Lives.MAX_COUNT
	# エクストラのあとに本編を始めると、3 から +1 に戻る。
	lives.reset(RunRecord.Course.MAIN)
	ok = ok and lives.count == Lives.START_COUNT and _clear_until_bonus(lives) == Lives.BONUS_COUNT
	_notes[6] = "各面 %s・EX-%d のクリア「%s」・残機 8 からは +%d・本編は %d から" % [
			",".join(Array(_seen_lives).map(str)), BONUS_STAGE,
			_seen_hints[BONUS_STAGE - 1] if _seen_hints.size() >= BONUS_STAGE else "", gained, Lives.START_COUNT]
	return ok


## 残機が増える面までクリアして、増えた数の合計を返す。
func _clear_until_bonus(lives: Lives) -> int:
	var gained: int = 0
	for index: int in Lives.CLEARS_PER_BONUS:
		gained += lives.add_clear()
	return gained


## セーブに、エクストラをクリアした印があるか。
func _has_clear_flag() -> bool:
	var save: SaveData = SaveData.new(TEST_SAVE_PATH)
	save.read()
	return save.extra_cleared


func _set_clear_flag(cleared: bool) -> void:
	var save: SaveData = SaveData.new(TEST_SAVE_PATH)
	save.read()
	save.extra_cleared = cleared
	save.write()


func _write_save(stage: int, cleared: bool) -> void:
	var save: SaveData = SaveData.new(TEST_SAVE_PATH)
	save.read()
	save.reached_stage = stage
	save.cleared_all = cleared
	save.write()


func _is_playing() -> bool:
	var world: World = _main.get_node_or_null("World") as World
	return (world != null and world.process_mode != Node.PROCESS_MODE_DISABLED
			and (_main.get_node("Hud/MessageLabel") as Label).text.is_empty())


## 開始表示に、面の呼び方（EX-）が出ているか（クリアの「CLEAR」と見分けるため）。
func _shows_stage_name() -> bool:
	return (_main.get_node("Hud/MessageLabel") as Label).text.begins_with("EX-")


func _shows_clear() -> bool:
	return (_main.get_node("Hud/MessageLabel") as Label).text == "CLEAR"


func _extra_recorded() -> bool:
	var record: RunRecord = RunRecord.new(EXTRA, TEST_RECORD_PATH)
	record.read()
	return record.all_clears[Difficulty.Level.NORMAL]


func _wait_for(condition: Callable) -> bool:
	var waited: float = 0.0
	while not (condition.call() as bool):
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
		if waited > WAIT_TIMEOUT:
			return false
	return true


func _set_check(index: int, ok: bool) -> void:
	_checks[index] = Check.OK if ok else Check.NG
	_label.text = "\n".join(PackedStringArray(CHECK_NAMES.map(func(check_name: String) -> String:
		var at: int = CHECK_NAMES.find(check_name)
		return "%s: %s（%s）" % [check_name, CHECK_TEXT[_checks[at]], _notes[at]])))


func _make_panel() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = PANEL_LAYER
	add_child(layer)
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	panel.custom_minimum_size.y = 160.0
	layer.add_child(panel)
	_label = Label.new()
	_label.position = Vector2(TEXT_MARGIN, TEXT_MARGIN)
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size.x = 832.0 - TEXT_MARGIN * 2.0
	panel.add_child(_label)


func _clean_up() -> void:
	for path: String in [TEST_SAVE_PATH, TEST_RECORD_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


static func _yes(value: bool) -> String:
	return "はい" if value else "いいえ"
