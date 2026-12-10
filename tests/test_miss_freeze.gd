extends Node2D
## 「ミスしたら、敵・弾・地雷がその場で止まる」の確認用（仕様書 4-2）。本編（scenes/main.tscn）を、そのまま中で動かす。
## 始まるとすぐ、4面で次のことを自動で調べて OK / NG を出す（4 倍の早送りで 15 秒ほど）:
## ・止まる: ミスのあと「MISS」の間ずっと、敵・弾の位置と地雷の時間が変わらない
## ・爆発: 止まっている間も、自機の爆発は最後まで進んで消える
## ・一時停止: ミスの間に一時停止すると、爆発も止まる（一時停止をやめると、また進む）
## ・やり直し: 開始表示のあと、面が動き出し、敵がまた動く（止まったままにならない）
## 調べ終わると、4面からふつうの速さで遊べる。[M] 自機を撃破する

enum Check { WAITING, OK, NG }

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
## 動く茶と、動かない灰がいる面。
const STAGE: int = 4
const STAGE_TEXT: String = "STAGE %d"
const MISS_TEXT: String = "MISS"
## 自動の確認の間だけ、時間を早送りする倍率（開始表示やミス表示を待つ時間を短くするため）。
const AUTO_TIME_SCALE: float = 4.0
## 表示が切りかわるのを待つ上限（ゲームの中の秒）。いちばん長い待ちは、ミス表示 1.5 秒＋開始表示 2 秒。
const WAIT_TIMEOUT: float = 6.0
## 面が始まってから、自機がやられるまでに待つ時間（秒）。敵が動き出してから止まるのを確かめるため。
const RUN_BEFORE_MISS: float = 1.0
## 撃ってから、自機がやられるまでに待つフレーム数（弾が画面に出るのを待つ）。
const FIRE_FRAMES: int = 3
## 撃破してから、止まったかを見始めるまでに待つフレーム数。
const SETTLE_FRAMES: int = 2
## 一時停止の間に待つフレーム数。この間、爆発が進まないことを確かめる。
const PAUSE_FRAMES: int = 20
## やり直しのあと、敵が動いたかを見るまでに待つ時間（秒）と、動いたとみなす距離（px）。
const RUN_AFTER_RESTART: float = 2.0
const MOVED_DISTANCE: float = 1.0
## 止まっているとみなす、位置と時間のずれの上限。
const EPSILON: float = 0.001
const CHECK_NAMES: Array[String] = ["止まる", "爆発", "一時停止", "やり直し"]
## 本編の表示（CanvasLayer の 1 番）より手前に、確認の結果を出す。
const PANEL_LAYER: int = 2
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const TEXT_MARGIN: float = 8.0
## 結果の欄の行数（見出し1行と、確認4項目を1行ずつ）と、1行の高さ（px。ほかの確認用シーンと同じ）。
const PANEL_LINES: int = 5
const PANEL_LINE_HEIGHT: float = 18.0
const PANEL_HEIGHT: float = PANEL_LINE_HEIGHT * PANEL_LINES + TEXT_MARGIN
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _main: Node2D = null
var _label: RichTextLabel = null
var _auto_done: bool = false
## 確認のために書きかえる前の「何面から始めるか」。閉じるときに元へ戻す。
var _start_stage_before: int = GameStart.FIRST_STAGE
var _checks: Array[Check] = []
var _notes: Array[String] = []


func _ready() -> void:
	# 一時停止の確認の間も、この確認は動き続ける必要がある。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_start_stage_before = GameStart.stage_number
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_make_panel()
	_run_auto_check()


func _exit_tree() -> void:
	# 早送りや一時停止の途中で閉じても、元に戻しておく。
	Engine.time_scale = 1.0
	get_tree().paused = false
	GameStart.stage_number = _start_stage_before


func _process(_delta: float) -> void:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("ミスで止まるかの確認  " + ("[M] 自機を撃破" if _auto_done
			else "自動で確認中（%d 倍の早送り）" % int(AUTO_TIME_SCALE)))
	for index: int in CHECK_NAMES.size():
		lines.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_BBCODE[_checks[index]], _notes[index]])
	_label.text = "\n".join(lines)


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo or not _auto_done or not _is_playing():
		return
	if key_event.physical_keycode == KEY_M:
		_get_world().player.take_hit()


func _run_auto_check() -> void:
	Engine.time_scale = AUTO_TIME_SCALE
	GameStart.stage_number = STAGE
	_main = MAIN_SCENE.instantiate() as Node2D
	# この確認だけは一時停止の間も動くが、本編はふつうの遊びと同じく一時停止で止まるようにする。
	_main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_main)
	await _check_freeze()
	_set_check(3, await _check_restart())
	Engine.time_scale = 1.0
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_PLAIN[_checks[index]], _notes[index]])
	print("ミスで止まるかの確認: " + " / ".join(parts))
	_auto_done = true


## 1〜3. 自機が地雷を置いて弾を撃ったあとにやられると、敵・弾・地雷は止まり、爆発だけが進むこと。
## 爆発の途中で一時停止すると、爆発も止まること。
func _check_freeze() -> void:
	if not await _wait_for(_is_playing):
		for index: int in 3:
			_notes[index] = "面が始まらない"
			_set_check(index, false)
		return
	await _wait_seconds(RUN_BEFORE_MISS)
	var player: Player = _get_world().player
	player.aim_turret_at(player.global_position + Vector2.RIGHT)
	player.try_place_mine()
	player.try_fire()
	for frame: int in FIRE_FRAMES:
		await get_tree().physics_frame
	player.take_hit()
	for frame: int in SETTLE_FRAMES:
		await get_tree().physics_frame
	var before: Dictionary[Node, float] = _snapshot()
	var explosion: Explosion = _find_explosion()
	# 爆発が消えたあとは explosion が null と比べられなくなるので、見つかったかを先に覚えておく。
	var found: bool = explosion != null
	var bullets: int = _count(Bullet)
	var mines: int = _count(Mine)
	# 爆発の途中で一時停止する（MISS は 1.5 秒、爆発は 0.8 秒なので、まだ爆発は残っている）。
	var paused_ok: bool = await _check_pause(explosion)
	var still: bool = true
	var exploded: bool = false
	while _is_message(MISS_TEXT):
		still = still and _is_same(before, _snapshot())
		exploded = exploded or not is_instance_valid(explosion)
		await get_tree().physics_frame
	_set_check(0, still and bullets > 0 and mines > 0)
	_notes[0] = "敵 %d台・弾 %d発・地雷 %d個が %s" % [
			_get_world().get_enemies().size(), bullets, mines, "止まったまま" if still else "動いた"]
	_set_check(1, found and exploded)
	_notes[1] = ("爆発が見つからない" if not found
			else "MISS の間に最後まで進んで消えた" if exploded else "MISS の間に消えなかった")
	_set_check(2, paused_ok)


## 爆発の途中で一時停止して、爆発の時間が進まないこと、やめるとまた進むことを確かめる。
func _check_pause(explosion: Explosion) -> bool:
	if explosion == null:
		_notes[2] = "爆発が見つからない"
		return false
	var start: float = explosion.get("_elapsed") as float
	await get_tree().physics_frame
	var running: bool = (explosion.get("_elapsed") as float) > start + EPSILON
	_main.call("_pause")
	var paused_at: float = explosion.get("_elapsed") as float
	for frame: int in PAUSE_FRAMES:
		await get_tree().physics_frame
	var stopped: bool = absf((explosion.get("_elapsed") as float) - paused_at) < EPSILON
	_main.call("_resume")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var resumed: bool = (is_instance_valid(explosion)
			and (explosion.get("_elapsed") as float) > paused_at + EPSILON)
	_notes[2] = "止める前 %s・止めている間 %s・やめたあと %s" % [
			"進む" if running else "進まない", "止まる" if stopped else "進んだ", "進む" if resumed else "進まない"]
	return running and stopped and resumed


## 4. ミスのあと開始表示が出て、面が動き出し、敵がまた動くこと。
func _check_restart() -> bool:
	if not await _wait_for(_is_message.bind(STAGE_TEXT % STAGE)) or not await _wait_for(_is_playing):
		_notes[3] = "やり直しの面が始まらない"
		return false
	var before: Dictionary[Node, float] = _snapshot()
	var start: Dictionary[Node, Vector2] = {}
	for enemy: Enemy in _get_world().get_enemies():
		start[enemy] = enemy.global_position
	await _wait_seconds(RUN_AFTER_RESTART)
	var moved: int = 0
	for enemy: Enemy in start:
		if is_instance_valid(enemy) and enemy.global_position.distance_to(start[enemy]) > MOVED_DISTANCE:
			moved += 1
	_notes[3] = "開始表示のあと、敵 %d台のうち %d台が動いた" % [before.size(), moved]
	return moved > 0


## 敵と弾の位置（x と y を足したもの）と、地雷の経過時間を、ノードごとに記録する。
func _snapshot() -> Dictionary[Node, float]:
	var values: Dictionary[Node, float] = {}
	for child: Node in _get_world().get_children():
		if child is Enemy or child is Bullet:
			var pos: Vector2 = (child as Node2D).global_position
			values[child] = pos.x * 10000.0 + pos.y
		elif child is Mine:
			values[child] = child.get("_elapsed") as float
	return values


func _is_same(a: Dictionary[Node, float], b: Dictionary[Node, float]) -> bool:
	if a.size() != b.size():
		return false
	for node: Node in a:
		if not b.has(node) or absf(a[node] - b[node]) > EPSILON:
			return false
	return true


func _find_explosion() -> Explosion:
	for child: Node in _get_world().get_children():
		if child is Explosion:
			return child as Explosion
	return null


func _count(type: Variant) -> int:
	var total: int = 0
	for child: Node in _get_world().get_children():
		if is_instance_of(child, type):
			total += 1
	return total


func _set_check(index: int, ok: bool) -> void:
	_checks[index] = Check.OK if ok else Check.NG


func _make_panel() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = PANEL_LAYER
	add_child(hud)
	var screen: Vector2 = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE),
			float(Constants.STAGE_ROWS * Constants.TILE_SIZE))
	# 本編の「残機」の表示が画面の上にあるので、確認の結果は下に出す。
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


func _wait_seconds(seconds: float) -> void:
	var waited: float = 0.0
	while waited < seconds:
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()


## condition が true になるまで待つ。WAIT_TIMEOUT（ゲームの中の秒）たっても変わらなければ false。
func _wait_for(condition: Callable) -> bool:
	var waited: float = 0.0
	while not (condition.call() as bool):
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
		if waited > WAIT_TIMEOUT:
			return false
	return true
