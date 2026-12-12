extends Node2D
## 難易度ごとの敵の配置（仕様書 4-5・8章）の確認用。本物のステージファイル（stages/stage_XX.json）を使う。
## 始まるとすぐ、全部の面を 3 つの難易度で読み、次のことを自動で調べて OK / NG を出す:
## ・やさしい（easy）とむずかしい（hard）は、2つそろえて書くか、2つとも書かない（片方だけは書き忘れとみなす）。
##   2つとも書いていない面は、わざと「どの難易度でもふつうの配置」にした面として NG にしない（12-12 に決めた）
## ・3 つの難易度とも、エラーなく読み込める（敵が床の上にいて、ほかの戦車と重ならない）
## ・台数が「やさしい ≦ ふつう ≦ むずかしい」になっている（仕様書 4-5「やさしいは減らす、むずかしいは増やすか
##   強い色に入れ替える」の逆になっていないか）
## 画面には、選んだ面・難易度の地形と敵を、色つきの四角で描く。
## [←][→] で面を変え、[1][2][3] で やさしい・ふつう・むずかしい を切りかえる。

enum Check { WAITING, OK, NG }

const ENEMY_SET_KEYS: Array[String] = ["easy", "hard"]
## 画面とログに出す NG の面の数の上限。全部の面が NG だと、文が長すぎて読めないため。
const MAX_PROBLEMS_SHOWN: int = 4
const WALL_COLOR: Color = Color(0.45, 0.32, 0.2)
const BREAKABLE_COLOR: Color = Color(0.75, 0.25, 0.2)
const HOLE_COLOR: Color = Color(0.06, 0.06, 0.06)
const FLOOR_COLOR: Color = Color(0.82, 0.76, 0.62)
const PLAYER_COLOR: Color = Color(0.0, 0.67, 0.59)
## 敵の四角の大きさ（マスに対する割合）。戦車は約0.8マスなので、それに合わせる。
const ENEMY_SIZE_RATIO: float = 0.6
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 64.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _label: RichTextLabel = null
var _written_check: Check = Check.WAITING
var _load_check: Check = Check.WAITING
var _count_check: Check = Check.WAITING
## NG だった面（知らせるだけ）。
var _problem_text: String = ""
var _stage_count: int = 0
var _stage_number: int = 1
var _level: Difficulty.Level = Difficulty.Level.NORMAL
var _data: StageData = null
## 敵の種類ごとの色（data/enemy_色_stats.tres の body_color）。描くたびに読まないよう、はじめに集める。
var _enemy_colors: Dictionary[String, Color] = {}


func _ready() -> void:
	_make_hud()
	_load_enemy_colors()
	_stage_count = StageLoader.count_stages()
	_check_all_stages()
	print("難易度ごとの敵の配置の確認: 書いてある %s / 読み込み %s / 台数の順 %s %s" % [
			CHECK_PLAIN[_written_check], CHECK_PLAIN[_load_check], CHECK_PLAIN[_count_check],
			_problem_text])
	_show_stage()


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	match key_event.physical_keycode:
		KEY_LEFT:
			_stage_number = wrapi(_stage_number - 1, 1, _stage_count + 1)
		KEY_RIGHT:
			_stage_number = wrapi(_stage_number + 1, 1, _stage_count + 1)
		KEY_1:
			_level = Difficulty.Level.EASY
		KEY_2:
			_level = Difficulty.Level.NORMAL
		KEY_3:
			_level = Difficulty.Level.HARD
		_:
			return
	_show_stage()


func _check_all_stages() -> void:
	var problems: Array[String] = []
	var written_ok: bool = true
	var load_ok: bool = true
	var count_ok: bool = true
	for stage_number: int in range(1, _stage_count + 1):
		var parsed: Variant = JSON.parse_string(
				FileAccess.get_file_as_string(StageLoader.stage_path(stage_number)))
		var stage_json: Dictionary = parsed if parsed is Dictionary else {}
		var enemy_sets: Dictionary = stage_json.get("enemies") if stage_json.get("enemies") is Dictionary else {}
		var written_count: int = 0
		for key: String in ENEMY_SET_KEYS:
			if enemy_sets.has(key):
				written_count += 1
		if written_count == 1:
			written_ok = false
			problems.append("%d面にやさしい・むずかしいの片方しかない" % stage_number)
		var counts: Array[int] = []
		for level: Difficulty.Level in [Difficulty.Level.EASY, Difficulty.Level.NORMAL, Difficulty.Level.HARD]:
			var data: StageData = StageLoader.load_stage(StageLoader.stage_path(stage_number), level)
			if data == null:
				load_ok = false
				problems.append("%d面の%sが読めない" % [stage_number, Difficulty.LABELS[level]])
				counts.append(-1)
			else:
				counts.append(data.enemy_types.size())
		if counts.has(-1):
			continue
		if not (counts[0] <= counts[1] and counts[1] <= counts[2]):
			count_ok = false
			problems.append("%d面の台数 %d・%d・%d" % [stage_number, counts[0], counts[1], counts[2]])
	_written_check = Check.OK if written_ok else Check.NG
	_load_check = Check.OK if load_ok else Check.NG
	_count_check = Check.OK if count_ok else Check.NG
	if problems.size() > MAX_PROBLEMS_SHOWN:
		var shown: Array[String] = problems.slice(0, MAX_PROBLEMS_SHOWN)
		shown.append("ほか%d件" % (problems.size() - MAX_PROBLEMS_SHOWN))
		problems = shown
	_problem_text = "" if problems.is_empty() else "（%s）" % "、".join(problems)


func _show_stage() -> void:
	_data = StageLoader.load_stage(StageLoader.stage_path(_stage_number), _level)
	var summary: String = "読み込めない"
	if _data != null:
		summary = "%d台（%s）" % [_data.enemy_types.size(), _summarize(_data.enemy_types)]
	_label.text = ("難易度ごとの敵の配置   書いてある %s   読み込み %s   台数の順 %s %s\n"
			+ "%d面 %s: %s\n[←][→] 面を変える   [1][2][3] やさしい・ふつう・むずかしい") % [
			CHECK_BBCODE[_written_check], CHECK_BBCODE[_load_check], CHECK_BBCODE[_count_check],
			_problem_text, _stage_number, Difficulty.LABELS[_level], summary]
	queue_redraw()


func _draw() -> void:
	var tile: float = float(Constants.TILE_SIZE)
	draw_rect(Rect2(Vector2.ZERO, Vector2(Constants.STAGE_COLS, Constants.STAGE_ROWS) * tile), FLOOR_COLOR)
	if _data == null:
		return
	for cell: Vector2i in _data.wall_cells:
		draw_rect(Rect2(Vector2(cell) * tile, Vector2.ONE * tile), WALL_COLOR)
	for cell: Vector2i in _data.breakable_cells:
		draw_rect(Rect2(Vector2(cell) * tile, Vector2.ONE * tile), BREAKABLE_COLOR)
	for cell: Vector2i in _data.hole_cells:
		draw_rect(Rect2(Vector2(cell) * tile, Vector2.ONE * tile), HOLE_COLOR)
	draw_rect(Rect2(Vector2(_data.player_cell) * tile, Vector2.ONE * tile), PLAYER_COLOR)
	var size: Vector2 = Vector2.ONE * tile * ENEMY_SIZE_RATIO
	for index: int in _data.enemy_types.size():
		var center: Vector2 = (Vector2(_data.enemy_cells[index]) + Vector2.ONE * 0.5) * tile
		var rect: Rect2 = Rect2(center - size * 0.5, size)
		draw_rect(rect, _enemy_colors.get(_data.enemy_types[index], Color.MAGENTA))
		draw_rect(rect, Color.BLACK, false, 2.0)


## 「青2・灰3」のように、色ごとの台数を文にする。
func _summarize(types: Array[String]) -> String:
	var counts: Dictionary[String, int] = {}
	for type: String in types:
		counts[type] = counts.get(type, 0) + 1
	var parts: Array[String] = []
	for type: String in counts:
		parts.append("%s%d" % [Constants.ENEMY_LABELS[type], counts[type]])
	return "・".join(parts)


func _load_enemy_colors() -> void:
	for type: String in Constants.ENEMY_LABELS:
		var path: String = "res://data/enemy_%s_stats.tres" % type
		if ResourceLoader.exists(path):
			var stats: TankStats = load(path) as TankStats
			if stats != null:
				_enemy_colors[type] = stats.body_color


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
