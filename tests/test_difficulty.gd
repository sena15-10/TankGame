extends Node
## 難易度（仕様書 4-5・F-12）の確認用のうち、難易度のデータと、難易度ごとの敵の配置。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・名前: 3つの難易度に、ファイルに書く名前（easy など）と画面に出す名前がある。名前から難易度へ戻せて、
##   知らない名前は「ふつう」になる
## ・倍率: data/difficulty.tres のねらい撃ち率の倍率が、仕様書 4-5 の表（×0.5・×1.0・×1.5）のとおり
## ・敵の配置: 3つの配置を書いたステージファイルでは、難易度ごとの配置を読む（知らない難易度の値は、ふつう）。
##   ふつうしか書いていないステージファイルでは、どの難易度でも、ふつうの配置を読む（仕様書 8章「ない難易度は
##   normal を使う」）
## [E] キーで、敵の配置がこわれたステージファイルを読ませる。読み込まなければ OK
## （わざとこわしたデータなので、「出力」と「デバッガー」にエラーが 2 件出る）。
## 確認用のステージファイルは user:// に作り、終わったら消す。

enum Check { WAITING, OK, NG }

const DIFFICULTY_DATA: Difficulty = preload("res://data/difficulty.tres")
## 仕様書 4-5・8章のとおりの、画面に出す名前・ファイルに書く名前・ねらい撃ち率の倍率。
const EXPECTED_LABELS: Dictionary[Difficulty.Level, String] = {
	Difficulty.Level.EASY: "やさしい", Difficulty.Level.NORMAL: "ふつう", Difficulty.Level.HARD: "むずかしい",
}
const EXPECTED_KEYS: Dictionary[Difficulty.Level, String] = {
	Difficulty.Level.EASY: "easy", Difficulty.Level.NORMAL: "normal", Difficulty.Level.HARD: "hard",
}
const EXPECTED_SCALES: Dictionary[Difficulty.Level, float] = {
	Difficulty.Level.EASY: 0.5, Difficulty.Level.NORMAL: 1.0, Difficulty.Level.HARD: 1.5,
}
## ふつうの配置の名前（ステージファイルの enemies の "normal"）。
const NORMAL_SET: String = "normal"
## どの難易度の名前でもない名前（大文字・空・ほかの言葉）。
const UNKNOWN_KEYS: Array[String] = ["HARD", "", "expert"]
const TEST_STAGE_PATH: String = "user://test_difficulty_stage.json"
## 確認用のステージファイルの地形と自機の位置（1面と同じ）と、難易度ごとの敵（どれも T1 の床のマス）。
const TEST_TERRAIN: String = "T1"
const TEST_PLAYER_START: Array[int] = [2, 8]
const TEST_ENEMY_SETS: Dictionary[String, Array] = {
	"easy": [{"type": "gray", "x": 22, "y": 9}],
	"normal": [{"type": "gray", "x": 22, "y": 9}, {"type": "brown", "x": 19, "y": 3}],
	"hard": [{"type": "gray", "x": 22, "y": 9}, {"type": "brown", "x": 19, "y": 3},
			{"type": "blue", "x": 15, "y": 1}],
}
## [E] キーで読ませる、こわれた配置（hard が並びではない・ふつうが無い）。
const BROKEN_ENEMY_SETS: Array[Dictionary] = [
	{"normal": [{"type": "gray", "x": 22, "y": 9}], "hard": "gray"},
	{"easy": [{"type": "gray", "x": 22, "y": 9}]},
]
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 64.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _label: RichTextLabel = null
var _name_check: Check = Check.WAITING
var _scale_check: Check = Check.WAITING
var _enemy_check: Check = Check.WAITING
## E キーのこわれた配置の確認。押すまでは「確認中」にせず（自動の確認の終わりを待たせないため）、
## 押したあとに結果を出す。
var _broken_text: String = "E キーで確かめる"
## 本物のステージファイルのうち、やさしい・むずかしいの配置を書いてある面の数（知らせるだけ）。
var _real_stage_text: String = ""


func _ready() -> void:
	_make_hud()
	_name_check = _check_names()
	_scale_check = _check_scales()
	_enemy_check = _check_enemy_sets()
	_real_stage_text = _count_real_enemy_sets()
	_remove_test_file()
	print("難易度（データと敵の配置）の確認: 名前 %s / 倍率 %s / 敵の配置 %s（%s）" % [
			CHECK_PLAIN[_name_check], CHECK_PLAIN[_scale_check], CHECK_PLAIN[_enemy_check],
			_real_stage_text])


func _process(_delta: float) -> void:
	_label.text = ("難易度（データと敵の配置）の確認\n名前 %s   倍率 %s   敵の配置 %s\n"
			+ "本物の面: %s   こわれた配置: %s") % [
			CHECK_BBCODE[_name_check], CHECK_BBCODE[_scale_check], CHECK_BBCODE[_enemy_check],
			_real_stage_text, _broken_text]


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo \
			and key_event.physical_keycode == KEY_E:
		_check_broken_sets()


func _make_hud() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	add_child(hud)
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), PANEL_HEIGHT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, 2.0)
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)


func _check_names() -> Check:
	var ok: bool = (Difficulty.DEFAULT_LEVEL == Difficulty.Level.NORMAL
			and Difficulty.KEYS == EXPECTED_KEYS and Difficulty.LABELS == EXPECTED_LABELS
			and Difficulty.LABELS.keys() == Difficulty.Level.values())
	for level: Difficulty.Level in EXPECTED_KEYS:
		ok = ok and Difficulty.from_key(EXPECTED_KEYS[level]) == level
	for key: String in UNKNOWN_KEYS:
		ok = ok and Difficulty.from_key(key) == Difficulty.DEFAULT_LEVEL
	return Check.OK if ok else Check.NG


func _check_scales() -> Check:
	var ok: bool = true
	for level: Difficulty.Level in EXPECTED_SCALES:
		ok = ok and is_equal_approx(DIFFICULTY_DATA.get_aim_fire_rate_scale(level), EXPECTED_SCALES[level])
	# 難易度の数より先の値は、コードのまちがいでしか入らないが、入っても「ふつう」の倍率にする。
	var level_count: int = Difficulty.Level.size()
	var unknown: Difficulty.Level = level_count as Difficulty.Level
	ok = ok and is_equal_approx(DIFFICULTY_DATA.get_aim_fire_rate_scale(unknown),
			EXPECTED_SCALES[Difficulty.Level.NORMAL])
	return Check.OK if ok else Check.NG


func _check_enemy_sets() -> Check:
	# 3つの配置を書いた面: 難易度ごとの配置を読む。難易度を言わなければ、ふつうの配置を読む。
	_write_test_stage(TEST_ENEMY_SETS)
	var ok: bool = _loads_set(StageLoader.load_stage(TEST_STAGE_PATH), NORMAL_SET)
	for level: Difficulty.Level in EXPECTED_KEYS:
		ok = _loads_set(StageLoader.load_stage(TEST_STAGE_PATH, level), EXPECTED_KEYS[level]) and ok
	# 難易度の数より先の値（コードのまちがいでしか入らない）でも、ふつうの配置を読む。
	var level_count: int = Difficulty.Level.size()
	ok = _loads_set(StageLoader.load_stage(TEST_STAGE_PATH, level_count as Difficulty.Level), NORMAL_SET) and ok
	# ふつうしか書いていない面（今の 1〜30 面と同じ形）: どの難易度でも、ふつうの配置を読む。
	_write_test_stage({NORMAL_SET: TEST_ENEMY_SETS[NORMAL_SET]})
	for level: Difficulty.Level in EXPECTED_KEYS:
		ok = _loads_set(StageLoader.load_stage(TEST_STAGE_PATH, level), NORMAL_SET) and ok
	return Check.OK if ok else Check.NG


## [E] キー: こわれた配置を、むずかしいで読ませる。どれも読み込まなければ OK。
func _check_broken_sets() -> void:
	var ok: bool = true
	for enemy_sets: Dictionary in BROKEN_ENEMY_SETS:
		_write_test_stage(enemy_sets)
		ok = StageLoader.load_stage(TEST_STAGE_PATH, Difficulty.Level.HARD) == null and ok
	_remove_test_file()
	var result: Check = Check.OK if ok else Check.NG
	_broken_text = "%s %s" % ["読み込まなかった" if ok else "読み込んでしまった", CHECK_BBCODE[result]]
	print("難易度（こわれた配置）の確認: %s" % CHECK_PLAIN[result])


## data が、確認用のステージファイルの set_key の配置（種類と位置）どおりに読めているか。
func _loads_set(data: StageData, set_key: String) -> bool:
	if data == null:
		return false
	var expected: Array = TEST_ENEMY_SETS[set_key]
	if data.enemy_types.size() != expected.size():
		return false
	for index: int in expected.size():
		var enemy: Dictionary = expected[index]
		var cell: Vector2i = Vector2i(int(enemy["x"]), int(enemy["y"]))
		if data.enemy_types[index] != enemy["type"] or data.enemy_cells[index] != cell:
			return false
	return true


## 本物のステージファイルで、やさしい・むずかしいの配置を書いてある面を数えて、文にする。
func _count_real_enemy_sets() -> String:
	var stage_count: int = StageLoader.count_stages()
	var written: Dictionary[String, int] = {"easy": 0, "hard": 0}
	for stage_number: int in range(1, stage_count + 1):
		var parsed: Variant = JSON.parse_string(
				FileAccess.get_file_as_string(StageLoader.stage_path(stage_number)))
		var stage_json: Dictionary = parsed if parsed is Dictionary else {}
		var enemy_sets: Variant = stage_json.get("enemies")
		for key: String in written:
			if enemy_sets is Dictionary and (enemy_sets as Dictionary).has(key):
				written[key] += 1
	return "やさしいの配置 %d/%d 面・むずかしいの配置 %d/%d 面（ない面はふつうの配置）" % [
			written["easy"], stage_count, written["hard"], stage_count]


func _write_test_stage(enemy_sets: Dictionary) -> void:
	var stage_json: Dictionary = {
		"stage": 1, "terrain": TEST_TERRAIN, "player_starts": [TEST_PLAYER_START], "enemies": enemy_sets,
	}
	var file: FileAccess = FileAccess.open(TEST_STAGE_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify(stage_json))
	file.close()


func _remove_test_file() -> void:
	if FileAccess.file_exists(TEST_STAGE_PATH):
		DirAccess.remove_absolute(TEST_STAGE_PATH)
