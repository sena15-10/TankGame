extends Node
## 「強化なし」「強化あり」をえらぶ画面の確認用（仕様書 4-3 の 1・4-8）。次のことを自動で調べて OK / NG を出したあと、
## 選ぶ画面を出したままにする:
## ・はじめから: 1人で難易度を選ぶと、この画面が出る（まだ始まらない）
## ・なし／あり: 選んだほうの始め方が GameStart に入る
## ・もどる: 難易度の画面へもどり、いま選んだ難易度が選ばれている
## ・出ない: 2人・エクストラ・面えらび・スペシャルでは、この画面は出ない

const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const SETTINGS_PATH: String = "user://test_power_mode_select_settings.cfg"
const SAVE_PATH: String = "user://test_power_mode_select_save.cfg"

var _title: Title = null
var _select: PowerModeSelect = null
var _starts: int = 0
var _results: PackedStringArray = PackedStringArray()
var _failed: bool = false


func _ready() -> void:
	_title = TITLE_SCENE.instantiate() as Title
	# 選んでもゲームへ移らず、合図だけを出すようにする。
	_title.game_scene_path = ""
	_title.settings_path = SETTINGS_PATH
	_title.save_path = SAVE_PATH
	_title.start_selected.connect(func() -> void: _starts += 1)
	add_child(_title)
	_select = _title.get_node("PowerModeSelect") as PowerModeSelect
	_pick(GameStart.Mode.NEW_GAME, 1)
	_check("はじめから", _select.visible and _starts == 0)
	_button("PlainButton").pressed.emit()
	var plain: bool = _starts == 1 and GameStart.mode == GameStart.Mode.NEW_GAME and not _select.visible
	_pick(GameStart.Mode.NEW_GAME, 1)
	_button("PowerButton").pressed.emit()
	_check("なし／あり", plain and _starts == 2 and GameStart.mode == GameStart.Mode.POWER_UP
			and GameStart.difficulty == Difficulty.Level.HARD and not GameStart.saves_progress())
	_pick(GameStart.Mode.NEW_GAME, 1)
	_button("BackButton").pressed.emit()
	var difficulty: Control = _title.get_node("DifficultySelect") as Control
	var focused: Button = get_viewport().gui_get_focus_owner() as Button
	_check("もどる", difficulty.visible and not _select.visible and focused != null
			and focused.text == Difficulty.LABELS[Difficulty.Level.HARD])
	var hidden: bool = true
	_pick(GameStart.Mode.NEW_GAME, 2)
	hidden = hidden and not _select.visible
	_pick(GameStart.Mode.NEW_GAME, 1, RunRecord.Course.EXTRA)
	hidden = hidden and not _select.visible
	_pick(GameStart.Mode.STAGE_SELECT, 1)
	hidden = hidden and not _select.visible
	_pick(GameStart.Mode.SPECIAL, 1)
	_check("出ない", hidden and not _select.visible)
	print("強化をえらぶ画面の確認: " + " / ".join(_results))
	print("結果: " + ("NG" if _failed else "全部 OK"))
	_pick(GameStart.Mode.NEW_GAME, 1)


func _exit_tree() -> void:
	GameStart.mode = GameStart.Mode.TRIAL
	GameStart.course = RunRecord.Course.MAIN
	GameStart.player_count = GameStart.MIN_PLAYERS
	GameStart.difficulty = Difficulty.DEFAULT_LEVEL
	for path: String in [SETTINGS_PATH, SAVE_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


## mode・count 人・「むずかしい」まで選び終わったところにする。
func _pick(mode: GameStart.Mode, count: int, course: RunRecord.Course = RunRecord.Course.MAIN) -> void:
	_title._pending_mode = mode
	_title._pending_course = course
	_title._pending_players = count
	_title._difficulty_select.open(Difficulty.Level.HARD)
	_title._difficulty_select._on_level_button_pressed(Difficulty.Level.HARD)


func _button(button_name: String) -> Button:
	return _select.get_node("Content/" + button_name) as Button


func _check(check_name: String, ok: bool) -> void:
	_results.append("%s %s" % [check_name, "OK" if ok else "NG"])
	_failed = _failed or not ok
