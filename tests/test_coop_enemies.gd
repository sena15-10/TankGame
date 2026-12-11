extends Node2D
## 「協力プレイで、人数に合わせて敵を足す」の確認用（仕様書 8-0・8-1）。始まるとすぐ、次のことを調べて OK / NG を出す:
## ・台数の決まり: 人数−1台、6台以上の面は +1台まで、全部で12台まで、灰＋茶だけの面は +1台、1人なら足さない
## ・いちばん弱い色: 初登場の順で、いちばん前の色を足す
## ・全部の面: 30面すべてを 2〜4人で読み、足した台数・色・置き場所（床の上で、敵や自機の開始位置と重ならない）を調べる
## ・本編で足される: 6面（茶2・青2）を 2人で始めると「敵 5」、1人なら「敵 4」
## ・足した敵もやり直しで戻らない: 1面を 2人で始め、足した灰を倒してから全員撃破されると、やり直しは灰1台
## 面ごとの結果（例: "6面 4台 → 2人 5台 / 3人 5台 / 4人 5台（茶）"）は「出力」に1行ずつ出す。
## 調べ終わると、6面を 2人で遊べる。

enum Check { WAITING, OK, NG }

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const COOP_PLAYERS: int = 2
## 本編で確かめる面（茶2・青2）と、足した敵のやり直しを確かめる面（灰1）。
const MAIN_STAGE: int = 6
const RETRY_STAGE: int = 1
const MISS_TEXT: String = "MISS"
## 画面上部の表示（例: "STAGE 6    残機 3    敵 5    地雷 2"）から敵の数を読むときの見出し。
const STATUS_ENEMIES_KEY: String = "敵"
const AUTO_TIME_SCALE: float = 4.0
const WAIT_TIMEOUT: float = 6.0
const CHECK_NAMES: Array[String] = [
	"台数の決まり", "いちばん弱い色", "全部の面", "本編で足される", "足した敵もやり直しで戻らない",
]
const PANEL_LAYER: int = 2
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const TEXT_MARGIN: float = 8.0
const PANEL_LINES: int = 6
const PANEL_LINE_HEIGHT: float = 18.0
const PANEL_HEIGHT: float = PANEL_LINE_HEIGHT * PANEL_LINES + TEXT_MARGIN
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _main: Node2D = null
var _label: RichTextLabel = null
var _stage_before: int = GameStart.FIRST_STAGE
var _player_count_before: int = GameStart.MIN_PLAYERS
var _checks: Array[Check] = []
var _notes: Array[String] = []


func _ready() -> void:
	_stage_before = GameStart.stage_number
	_player_count_before = GameStart.player_count
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_make_panel()
	_set_check(0, _check_count_rules())
	_set_check(1, _check_weakest())
	_set_check(2, _check_all_stages())
	_run_main_checks()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	GameStart.stage_number = _stage_before
	GameStart.player_count = _player_count_before


func _process(_delta: float) -> void:
	var lines: PackedStringArray = PackedStringArray(["協力プレイで足す敵の確認"])
	for index: int in CHECK_NAMES.size():
		lines.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_BBCODE[_checks[index]], _notes[index]])
	_label.text = "\n".join(lines)


## 1. 台数の決まり（本編を使わない）。[種類, 人数, 答え] を並べて、count_extra と比べる。
func _check_count_rules() -> bool:
	var three: Array[String] = ["gray", "brown", "brown"]
	var six: Array[String] = ["brown", "brown", "blue", "blue", "yellow", "yellow"]
	var eleven: Array[String] = []
	var twelve: Array[String] = []
	for index: int in 11:
		eleven.append("gray")
	twelve.assign(eleven + ["gray"])
	var graybrown: Array[String] = ["graybrown", "graybrown", "graybrown"]
	var none: Array[String] = []
	var cases: Array = [
		[three, 1, 0], [three, 2, 1], [three, 3, 2], [three, 4, 3], [six, 2, 1], [six, 4, 1],
		[eleven, 4, 1], [twelve, 2, 0], [graybrown, 2, 1], [graybrown, 4, 1], [none, 4, 0],
	]
	var wrong: PackedStringArray = PackedStringArray()
	for case: Array in cases:
		var types: Array[String] = case[0]
		var got: int = CoopEnemies.count_extra(types, case[1] as int)
		if got != (case[2] as int):
			wrong.append("%d台・%d人 → %d（答え %d）" % [types.size(), case[1], got, case[2]])
	_notes[0] = "%d 通り中 %d 通り合う%s" % [cases.size(), cases.size() - wrong.size(),
			"" if wrong.is_empty() else "：" + "、".join(wrong)]
	return wrong.is_empty()


## 2. いちばん弱い色。
func _check_weakest() -> bool:
	var tenth: Array[String] = ["blue", "blue", "yellow", "lime", "lime"]
	var ninth: Array[String] = ["lime", "gray", "gray", "gray"]
	var late: Array[String] = ["cyan", "orange", "white"]
	var got: PackedStringArray = PackedStringArray([CoopEnemies.weakest_type(tenth),
			CoopEnemies.weakest_type(ninth), CoopEnemies.weakest_type(late)])
	_notes[1] = "青2黄1黄緑2 → %s、黄緑1灰3 → %s、水色・橙・白 → %s" % [
			_label_of(got[0]), _label_of(got[1]), _label_of(got[2])]
	return got == PackedStringArray(["blue", "gray", "white"])


## 3. 全部の面を 2〜4人で読み、足した敵を調べる。
func _check_all_stages() -> bool:
	var stage_count: int = StageLoader.count_stages()
	var ng_stages: PackedStringArray = PackedStringArray()
	for stage: int in range(1, stage_count + 1):
		var parts: PackedStringArray = PackedStringArray()
		var stage_ok: bool = true
		var base_count: int = 0
		var weakest: String = ""
		for players: int in range(COOP_PLAYERS, GameStart.MAX_PLAYERS + 1):
			var data: StageData = StageLoader.load_stage(StageLoader.stage_path(stage))
			if data == null:
				stage_ok = false
				break
			base_count = data.enemy_types.size()
			weakest = CoopEnemies.weakest_type(data.enemy_types)
			var expected: int = CoopEnemies.count_extra(data.enemy_types,
					mini(players, data.player_starts.size()))
			var added: int = CoopEnemies.add(data, players)
			stage_ok = stage_ok and added == expected and _added_ok(data, base_count, weakest)
			parts.append("%d人 %d台" % [players, data.enemy_types.size()])
		print("%d面 %d台 → %s（%s）%s" % [stage, base_count, " / ".join(parts), _label_of(weakest),
				"" if stage_ok else "  NG"])
		if not stage_ok:
			ng_stages.append(str(stage))
	_notes[2] = "%d 面すべて OK" % stage_count if ng_stages.is_empty() else "NG の面: " + "・".join(ng_stages)
	return ng_stages.is_empty()


## 足した敵（base_count 番目から後ろ）が、いちばん弱い色で、床の上の、重ならないマスにいるか。
func _added_ok(data: StageData, base_count: int, weakest: String) -> bool:
	for index: int in range(base_count, data.enemy_types.size()):
		var cell: Vector2i = data.enemy_cells[index]
		if (data.enemy_types[index] != weakest or not data.is_floor(cell) or data.enemy_cells.count(cell) != 1
				or data.player_starts.has(cell) or cell == data.player_cell):
			return false
	return data.enemy_types.size() <= CoopEnemies.MAX_ENEMIES


## 本編を動かして 4 と 5 を確かめ、最後に 6面を 2人で遊べるようにする。
func _run_main_checks() -> void:
	Engine.time_scale = AUTO_TIME_SCALE
	_set_check(3, await _check_main())
	_set_check(4, await _check_retry())
	var results: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		results.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_PLAIN[_checks[index]], _notes[index]])
	print("協力プレイで足す敵の確認: " + " / ".join(results))
	Engine.time_scale = 1.0
	_start_main(MAIN_STAGE, COOP_PLAYERS)


## 4. 本編で足される: 6面を 2人なら 5台、1人なら 4台。
func _check_main() -> bool:
	_start_main(MAIN_STAGE, COOP_PLAYERS)
	var two_ok: bool = await _wait_for(_is_playing)
	var two: int = _status_number(STATUS_ENEMIES_KEY)
	var two_world: int = _get_world().get_enemies().size()
	_start_main(MAIN_STAGE, GameStart.MIN_PLAYERS)
	var one_ok: bool = await _wait_for(_is_playing)
	var one: int = _status_number(STATUS_ENEMIES_KEY)
	_notes[3] = "6面 2人「敵 %d」（置いた敵 %d 台）、1人「敵 %d」" % [two, two_world, one]
	return two_ok and one_ok and two == 5 and two_world == 5 and one == 4


## 5. 足した敵もやり直しで戻らない: 1面を 2人で始め（灰1 + 足した灰1）、足した灰を倒して全員撃破される。
func _check_retry() -> bool:
	_start_main(RETRY_STAGE, COOP_PLAYERS)
	if not await _wait_for(_is_playing):
		_notes[4] = "始まらない"
		return false
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(RETRY_STAGE))
	var before: int = _get_world().get_enemies().size()
	for enemy: Enemy in _get_world().get_enemies():
		if not data.enemy_cells.has(_cell_of(enemy)):
			enemy.take_hit()
	for player: Player in _get_world().players.duplicate():
		player.take_hit()
	var missed: bool = await _wait_for(_is_message.bind(MISS_TEXT))
	var replayed: bool = await _wait_for(_is_playing)
	var after: int = _get_world().get_enemies().size()
	_notes[4] = "はじめ %d台 → 足した灰を倒してミス → やり直し %d台" % [before, after]
	return missed and replayed and before == 2 and after == 1


func _set_check(index: int, ok: bool) -> void:
	_checks[index] = Check.OK if ok else Check.NG


func _label_of(type: String) -> String:
	return Constants.ENEMY_LABELS.get(type, type)


func _make_panel() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = PANEL_LAYER
	add_child(hud)
	var screen: Vector2 = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE),
			float(Constants.STAGE_ROWS * Constants.TILE_SIZE))
	# 本編の「敵 N」の表示が画面の上にあるので、確認の結果は下に出す。
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.position = Vector2(0.0, screen.y - PANEL_HEIGHT)
	panel.size = Vector2(screen.x, PANEL_HEIGHT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.position = panel.position + Vector2(TEXT_MARGIN, 2.0)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, 2.0)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)


## 本編を、stage の面から players 人で、最初から作り直す。
func _start_main(stage: int, players: int) -> void:
	GameStart.stage_number = stage
	GameStart.player_count = players
	if _main != null:
		remove_child(_main)
		_main.queue_free()
	_main = MAIN_SCENE.instantiate() as Node2D
	add_child(_main)


func _cell_of(node: Node2D) -> Vector2i:
	return Vector2i((node.position / float(Constants.TILE_SIZE)).floor())


func _get_world() -> World:
	return _main.get_node_or_null("World") as World


## 開始表示が終わって、戦車が動ける間だけ true。
func _is_playing() -> bool:
	var world: World = _get_world()
	return (world != null and world.process_mode != Node.PROCESS_MODE_DISABLED
			and _message().is_empty() and is_instance_valid(world.player))


func _is_message(text: String) -> bool:
	return _message() == text


func _message() -> String:
	return (_main.get_node("Hud/MessageLabel") as Label).text


## 画面上部の表示から、key の次に書いてある数字を読む。
func _status_number(key: String) -> int:
	var text: String = (_main.get_node("Hud/StatusLabel") as Label).text
	return text.get_slice(key, 1).strip_edges().get_slice(" ", 0).to_int()


## condition が true になるまで待つ。WAIT_TIMEOUT（ゲームの中の秒）たっても変わらなければ false。
func _wait_for(condition: Callable) -> bool:
	var waited: float = 0.0
	while not (condition.call() as bool):
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
		if waited > WAIT_TIMEOUT:
			return false
	return true
