extends Node2D
## 敵が敵の弾をよけるかの確認用。[1] 4面 ・ [2] 15面 ・ [3] 20面、R キーで同じ面をやり直す。
## 始まると、画面の外で自動で調べる（調べ終わると、4面を本物の自機で遊べるようにする）:
## ・敵の弾: 動ける色に1台1発ずつ、3〜7マス先から敵の弾（速さは、敵の弾の速さからでたらめに選ぶ）を
##   撃ちこむ。よけきれる弾（Enemy.can_dodge_bullet_line。よけきれない弾は、撃つ側が撃たずに待つ）を
##   90% 以上よければ OK（撃ちこんだ弾ぜんぶのうち、よけた割合と、撃つ側が待つ割合も、参考に出す）
## ・自機の弾: 自機の弾をよけない赤（回避率 0%）は、自機の弾ではよけない（いままでどおり）

enum Check { WAITING, OK, NG }

## 敵の色（data/enemy_色_stats.tres）。よける力は、このうち動ける色で調べる。弾の速さもここから集める。
const COLORS: Array[String] = [
	"gray", "brown", "blue", "yellow", "lime", "purple", "red", "black", "white", "orange", "cyan",
	"graybrown",
]
const STATS_PATH: String = "res://data/enemy_%s_stats.tres"
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
## 遊べる面（キー → 面の番号）。4面は同士討ちのヒントが出る面、15面と20面は敵が多い面。
const PLAY_STAGES: Dictionary[int, int] = {KEY_1: 4, KEY_2: 15, KEY_3: 20}
## 色ごとに並べる台数、弾を撃ちこむ距離（マス）、弾の横のずれ（px）、弾を撃ちこんでから数えるまで（秒）。
const PROBES_PER_COLOR: int = 16
const MIN_TILES: float = 3.0
const MAX_TILES: float = 7.0
const SPREAD: float = 12.0
const WAIT_SECONDS: float = 2.5
## よけきれる弾のうち、よけた割合がこれ以上なら OK。
const MIN_RATIO: float = 0.9
## 画面の外の、いちばん上の台の場所と、台の間隔（px）。台は縦1列に並べる（横に並べると、よけられて
## 外れた弾が、右どなりの台まで飛んでいってしまうため）。間隔は、よけても、となりの台にぶつからない広さ。
const PROBE_ORIGIN: Vector2 = Vector2(600.0, 5000.0)
const PROBE_SPACING: float = 90.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]


## 巡回で動かない敵（よける力を測るため、弾をよけるときだけ動く）。
class StillEnemy:
	extends Enemy

	func _patrol_step(_delta: float) -> void:
		pass


var _world: World = null
var _label: RichTextLabel = null
var _probe_root: Node2D = null
var _stage_number: int = 4
var _checking: bool = true
var _enemy_check: Check = Check.WAITING
var _player_check: Check = Check.WAITING
var _enemy_text: String = ""
var _player_text: String = ""


func _ready() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	add_child(hud)
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), PANEL_HEIGHT)
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, 2.0)
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)
	_probe_root = Node2D.new()
	add_child(_probe_root)
	_run_checks()


func _process(_delta: float) -> void:
	var head: String = "自動確認中（画面の外で、敵に弾を撃ちこんでいる）"
	if not _checking and _world != null:
		head = "STAGE %d  自機 %s  残りの敵 %d ・ [1] 4面 ・ [2] 15面 ・ [3] 20面 ・ [R] やり直し" % [
				_stage_number, "生存" if is_instance_valid(_world.player) else "撃破", _world.enemies_left]
	_label.text = "%s\n敵の弾 %s（%s） 自機の弾 %s（%s）" % [head,
			CHECK_BBCODE[_enemy_check], _enemy_text, CHECK_BBCODE[_player_check], _player_text]


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo or _checking:
		return
	if PLAY_STAGES.has(key_event.physical_keycode):
		_start_play(PLAY_STAGES[key_event.physical_keycode])
	elif key_event.physical_keycode == KEY_R:
		_start_play(_stage_number)


## 台を縦に並べ、1台に1発ずつ、まっすぐ当たる弾を左から撃ちこんで、よけきった台を数える。
## 動ける色の台には敵の弾を、赤の台には自機の弾を撃ちこむ。
func _run_checks() -> void:
	var speeds: Array[float] = []
	var probes: Array[Enemy] = []
	for color: String in COLORS:
		var stats: TankStats = load(STATS_PATH % color) as TankStats
		speeds.append(stats.bullet_speed)
		if stats.move_speed <= 0.0:
			continue
		for i: int in PROBES_PER_COLOR:
			probes.append(_spawn_still(stats, _probe_cell(probes.size())))
	var red: TankStats = load(STATS_PATH % "red") as TankStats
	var red_probes: Array[Enemy] = []
	for i: int in PROBES_PER_COLOR:
		red_probes.append(_spawn_still(red, _probe_cell(probes.size() + i)))
	# 体が物理の世界に入ってから、よける先のすき間を調べる。
	await get_tree().physics_frame
	var fair: Array[bool] = []
	for probe: Enemy in probes:
		var speed: float = speeds.pick_random()
		var start: Vector2 = _shot_start(probe)
		fair.append(probe.can_dodge_bullet_line(start, Vector2.RIGHT, RicochetTracer.CAST_LENGTH, speed))
		_shoot(start, speed, true)
	for probe: Enemy in red_probes:
		_shoot(_shot_start(probe), red.bullet_speed, false)
	await get_tree().create_timer(WAIT_SECONDS).timeout
	var fair_count: int = fair.count(true)
	var fair_alive: int = 0
	var alive: int = 0
	var index: int = 0
	for probe: Enemy in probes:
		if is_instance_valid(probe) and not probe.is_queued_for_deletion():
			alive += 1
			fair_alive += 1 if fair[index] else 0
		index += 1
	var red_alive: int = 0
	for probe: Enemy in red_probes:
		red_alive += 1 if is_instance_valid(probe) and not probe.is_queued_for_deletion() else 0
	var ratio: float = float(fair_alive) / float(maxi(fair_count, 1))
	_enemy_check = Check.OK if fair_count > 0 and ratio >= MIN_RATIO else Check.NG
	_enemy_text = "よけきれる弾 %d/%d = %.0f%%・撃ちこんだ弾ぜんぶ %d/%d・撃つ側が待つ %.0f%%" % [
			fair_alive, fair_count, ratio * 100.0, alive, probes.size(),
			float(probes.size() - fair_count) * 100.0 / float(maxi(probes.size(), 1))]
	_player_check = Check.OK if red_alive == 0 else Check.NG
	_player_text = "赤がよけた %d/%d 台" % [red_alive, red_probes.size()]
	print("敵の弾をよけるかの確認: 敵の弾 %s（%s） / 自機の弾 %s（%s）" % [
			CHECK_PLAIN[_enemy_check], _enemy_text, CHECK_PLAIN[_player_check], _player_text])
	for child: Node in _probe_root.get_children():
		child.queue_free()
	_checking = false
	_start_play(_stage_number)


func _spawn_still(stats: TankStats, at: Vector2) -> Enemy:
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(StillEnemy)
	var enemy: Enemy = node as Enemy
	enemy.stats = stats
	enemy.position = at
	_probe_root.add_child(enemy)
	return enemy


## index 台目の台を置く場所。
func _probe_cell(index: int) -> Vector2:
	return PROBE_ORIGIN + Vector2(0.0, PROBE_SPACING * float(index))


## probe の左 MIN_TILES〜MAX_TILES マスの、弾を撃ちこみ始める場所（上下に少しずらす）。
func _shot_start(probe: Enemy) -> Vector2:
	var distance: float = randf_range(MIN_TILES, MAX_TILES) * float(Constants.TILE_SIZE)
	return probe.position + Vector2(-distance, randf_range(-SPREAD, SPREAD))


func _shoot(start: Vector2, speed: float, from_enemy: bool) -> void:
	var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
	bullet.setup(start, Vector2.RIGHT, 0, speed)
	bullet.from_enemy = from_enemy
	_probe_root.add_child(bullet)


func _start_play(stage_number: int) -> void:
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(stage_number))
	if data == null:
		return
	_stage_number = stage_number
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_world = World.new()
	add_child(_world)
	_world.build(data)
