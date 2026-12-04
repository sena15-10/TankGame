extends Node2D
## 灰と茶の確認用（1〜3面の配置）。[1][2][3] で面を選び、R キーで同じ面をやり直す。
## 始まると、まず 40 秒かけて自動で調べる（その間、自機の位置には当たっても壊れない的を置き、
## 画面の敵は撃たない）:
## ・ねらい撃ち率: 画面の外で、目の前に的を置いた敵が、データの率（灰30%・茶40%）で撃つ
## ・回避率: 画面の外で、まっすぐ飛んでくる弾を、茶がデータの率（20%）でよける
## ・茶の後退: 3面の茶が、ときどき自機から離れるほうへ下がる
## ・斜めに進む: 3面の茶が、斜めに進んで近づく
## 調べ終わったら、本物の自機で遊べるようにやり直す。

enum Check { WAITING, OK, NG }

const GRAY_STATS: TankStats = preload("res://data/enemy_gray_stats.tres")
const BROWN_STATS: TankStats = preload("res://data/enemy_brown_stats.tres")
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
const ENEMY_SCRIPT: Script = preload("res://scripts/enemy.gd")
## 自動で調べるときに使う面と、調べる時間（秒）。
const CHECK_STAGE: int = 3
const CHECK_SECONDS: float = 40.0

## ねらい撃ち率: 率ごとに並べる敵の数と、調べる時間（秒）。100% の敵が撃った数とくらべて率を出す。
const AIM_PROBES_PER_RATE: int = 3
const AIM_SECONDS: float = 20.0
## 測った率がデータの率からこの幅（0.15 = 15ポイント）以内なら OK。
const AIM_TOLERANCE: float = 0.15
## ねらい撃ち率を測る敵の、撃つ間隔（秒）と同時弾数。くじだけで撃つ数が決まるように、間隔を短くする。
const AIM_FIRE_INTERVAL: float = 0.1
const AIM_MAX_BULLETS: int = 99
const AIM_ORIGIN: Vector2 = Vector2(400.0, 2000.0)
const AIM_TARGET_OFFSET: Vector2 = Vector2(120.0, 0.0)
const AIM_SPACING: float = 150.0

## 回避率: 1回に並べる茶の数（データの率・100%）と、くり返す回数、1回の長さ（秒）。
const DODGE_PROBES: int = 20
const DODGE_SURE_PROBES: int = 4
const DODGE_ROUNDS: int = 3
const DODGE_ROUND_SECONDS: float = 2.6
## よけた割合が、この範囲（データの率 20% のまわり）なら OK。
const DODGE_MIN_RATIO: float = 0.05
const DODGE_MAX_RATIO: float = 0.4
const DODGE_ORIGIN: Vector2 = Vector2(600.0, 5000.0)
const DODGE_SPACING: float = 90.0
const DODGE_BULLET_OFFSET: Vector2 = Vector2(-260.0, 0.0)
## 弾を、戦車の中心からこの幅（px）の中で、上下にずらして撃つ。
const DODGE_BULLET_SPREAD: float = 10.0

## 茶が「下がった」とみなす、後退を始めてから自機との距離が増えたマス数。
const RETREAT_MIN_GAIN_TILES: float = 1.0
## 「斜めに進んでいる」とみなす、縦と横の速さ（px/秒）と、合格に必要な時間（秒）。
const DIAGONAL_MIN_SPEED: float = 5.0
const DIAGONAL_MIN_SECONDS: float = 0.5

const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 62.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]


## 弾が当たっても壊れない的。
class DummyTarget:
	extends Tank

	func _ready() -> void:
		super()
		collision_layer = Constants.LAYER_PLAYER
		collision_mask = 0

	func take_hit() -> void:
		pass


## 巡回で動かない茶（回避率を測るため、弾をよけるときだけ動く）。
class StillEnemy:
	extends Enemy

	func _patrol_step(_delta: float) -> void:
		pass


var _world: World = null
var _label: RichTextLabel = null
var _stage_number: int = CHECK_STAGE
var _checking: bool = false
var _time: float = 0.0
var _dummy: DummyTarget = null
var _probe_root: Node2D = null

var _aim_check: Check = Check.WAITING
var _aim_shots: Dictionary[String, int] = {"灰": 0, "茶": 0, "100%": 0}
var _aim_rates: Dictionary[String, float] = {"灰": GRAY_STATS.aim_fire_rate, "茶": BROWN_STATS.aim_fire_rate}
var _aim_text: String = "-"

var _dodge_check: Check = Check.WAITING
var _dodge_round: int = 0
var _dodge_time: float = 0.0
var _dodge_probes: Array[Enemy] = []
var _dodge_sure_probes: Array[Enemy] = []
var _dodge_survived: int = 0
var _dodge_sure_survived: int = 0
var _dodge_text: String = "-"

var _retreat_check: Check = Check.WAITING
var _diagonal_check: Check = Check.WAITING
var _browns: Array[Enemy] = []
var _retreat_start_distance: Dictionary[int, float] = {}
var _retreat_frames: int = 0
var _brown_frames: int = 0
var _retreat_max_gain: float = 0.0
var _diagonal_frames: int = 0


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
	_start_aim_probes()
	_start_dodge_round()
	_start(CHECK_STAGE, true)


func _process(_delta: float) -> void:
	if _world == null:
		return
	var head: String = "自動確認中 %.0f / %.0f 秒（自機の位置は壊れない的。画面の敵は撃たない）" % [
			_time, CHECK_SECONDS]
	if not _checking:
		head = "STAGE %d  自機 %s  %s" % [_stage_number,
				"生存" if is_instance_valid(_world.player) else "撃破", _brown_states_text()]
	_label.text = ("%s ・ [1][2][3] 面 ・ [R] やり直し\n"
			+ "ねらい撃ち率 %s（%s）   回避率 %s（%s）\n"
			+ "茶の後退 %s（後退の時間 %.0f%%・下がった距離 %.1f マス）   斜めに進む %s（のべ %.1f 秒）") % [
			head, CHECK_BBCODE[_aim_check], _aim_text, CHECK_BBCODE[_dodge_check], _dodge_text,
			CHECK_BBCODE[_retreat_check], _retreat_ratio() * 100.0, _retreat_max_gain,
			CHECK_BBCODE[_diagonal_check], _diagonal_seconds()]


func _physics_process(delta: float) -> void:
	if _dodge_check == Check.WAITING:
		_dodge_time += delta
		if _dodge_time >= DODGE_ROUND_SECONDS:
			_finish_dodge_round()
	if not _checking:
		return
	_time += delta
	if _aim_check == Check.WAITING and _time >= AIM_SECONDS:
		_finish_aim_probes()
	_watch_browns()
	if _time >= CHECK_SECONDS:
		_finish_checks()


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo or _checking:
		return
	match key_event.physical_keycode:
		KEY_1:
			_start(1, false)
		KEY_2:
			_start(2, false)
		KEY_3:
			_start(3, false)
		KEY_R:
			_start(_stage_number, false)


## 面を作り直す。checking が true なら、自機の代わりに的を置き、画面の敵には撃たせない。
func _start(stage_number: int, checking: bool) -> void:
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(stage_number))
	if data == null:
		return
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_stage_number = stage_number
	_world = World.new()
	add_child(_world)
	_world.build(data)
	_checking = checking
	_browns.clear()
	for enemy: Enemy in _world.get_enemies():
		if enemy.stats.move_speed > 0.0:
			_browns.append(enemy)
	if not checking:
		return
	_dummy = _make_dummy()
	_dummy.position = _world.player.position
	_world.player.queue_free()
	_world.add_child(_dummy)
	for enemy: Enemy in _world.get_enemies():
		enemy.target = _dummy
		# 味方の弾で茶がやられると調べられないので、調べている間は撃たせない。
		enemy.hold_fire(CHECK_SECONDS + 1.0)


func _make_dummy() -> DummyTarget:
	# 戦車の見た目と当たり判定はそのまま使い、スクリプトだけ「壊れない的」に差しかえる。
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(DummyTarget)
	var dummy: DummyTarget = node as DummyTarget
	dummy.stats = PLAYER_STATS
	return dummy


## ねらい撃ち率を測る敵を、画面の外に並べる。どれも動かず、砲台は最初から的を向いている。
## 率だけがちがう3種類（灰の率・茶の率・100%）を置き、撃った数をくらべる。
func _start_aim_probes() -> void:
	var rates: Dictionary[String, float] = {
		"灰": GRAY_STATS.aim_fire_rate, "茶": BROWN_STATS.aim_fire_rate, "100%": 1.0,
	}
	var index: int = 0
	for key: String in rates:
		var stats: TankStats = GRAY_STATS.duplicate() as TankStats
		stats.aim_fire_rate = rates[key]
		stats.fire_interval = AIM_FIRE_INTERVAL
		stats.max_bullets = AIM_MAX_BULLETS
		stats.watch_turn_speed_deg = 0.0
		for i: int in AIM_PROBES_PER_RATE:
			# 撃った弾を数えられるように、1台ごとに入れ物を分ける（弾は敵の親に入る）。
			var holder: Node2D = Node2D.new()
			holder.position = AIM_ORIGIN + Vector2(0.0, AIM_SPACING * float(index))
			_probe_root.add_child(holder)
			var dummy: DummyTarget = _make_dummy()
			dummy.position = AIM_TARGET_OFFSET
			holder.add_child(dummy)
			var node: Node = TANK_SCENE.instantiate()
			node.set_script(ENEMY_SCRIPT)
			var enemy: Enemy = node as Enemy
			enemy.stats = stats
			enemy.target = dummy
			holder.child_entered_tree.connect(_on_aim_child_entered.bind(key))
			holder.add_child(enemy)
			index += 1


func _on_aim_child_entered(node: Node, key: String) -> void:
	if node is Bullet and _aim_check == Check.WAITING:
		_aim_shots[key] += 1


func _finish_aim_probes() -> void:
	var base: float = maxf(float(_aim_shots["100%"]), 1.0)
	var all_ok: bool = _aim_shots["100%"] > 0
	var parts: PackedStringArray = PackedStringArray()
	for key: String in _aim_rates:
		var measured: float = float(_aim_shots[key]) / base
		parts.append("%s %.0f%%・データ %.0f%%" % [key, measured * 100.0, _aim_rates[key] * 100.0])
		if absf(measured - _aim_rates[key]) > AIM_TOLERANCE:
			all_ok = false
	_aim_text = "、".join(parts)
	_aim_check = Check.OK if all_ok else Check.NG
	for child: Node in _probe_root.get_children():
		if child.position.y < DODGE_ORIGIN.y - AIM_SPACING:
			child.queue_free()


## 回避率を測る1回ぶん。動かない茶を並べ、1台に1発ずつ、まっすぐ当たる弾を撃ちこむ。
func _start_dodge_round() -> void:
	_dodge_time = 0.0
	_dodge_probes.clear()
	_dodge_sure_probes.clear()
	var sure_stats: TankStats = BROWN_STATS.duplicate() as TankStats
	sure_stats.dodge_rate = 1.0
	for i: int in DODGE_PROBES + DODGE_SURE_PROBES:
		var is_sure: bool = i >= DODGE_PROBES
		var node: Node = TANK_SCENE.instantiate()
		node.set_script(StillEnemy)
		var enemy: Enemy = node as Enemy
		enemy.stats = sure_stats if is_sure else BROWN_STATS
		enemy.position = DODGE_ORIGIN + Vector2(0.0, DODGE_SPACING * float(i))
		_probe_root.add_child(enemy)
		if is_sure:
			_dodge_sure_probes.append(enemy)
		else:
			_dodge_probes.append(enemy)
		var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
		bullet.setup(enemy.position + DODGE_BULLET_OFFSET
				+ Vector2(0.0, randf_range(-DODGE_BULLET_SPREAD, DODGE_BULLET_SPREAD)), Vector2.RIGHT)
		_probe_root.add_child(bullet)


func _finish_dodge_round() -> void:
	_dodge_survived += _count_and_free(_dodge_probes)
	_dodge_sure_survived += _count_and_free(_dodge_sure_probes)
	for child: Node in _probe_root.get_children():
		if child is Bullet and child.position.y >= DODGE_ORIGIN.y - DODGE_SPACING:
			child.queue_free()
	_dodge_round += 1
	var total: int = DODGE_PROBES * _dodge_round
	var sure_total: int = DODGE_SURE_PROBES * _dodge_round
	var ratio: float = float(_dodge_survived) / float(total)
	_dodge_text = "茶 %d/%d = %.0f%%・データ %.0f%%、100%%なら %d/%d" % [_dodge_survived, total,
			ratio * 100.0, BROWN_STATS.dodge_rate * 100.0, _dodge_sure_survived, sure_total]
	if _dodge_round < DODGE_ROUNDS:
		_start_dodge_round()
		return
	_dodge_check = Check.OK if (ratio >= DODGE_MIN_RATIO and ratio <= DODGE_MAX_RATIO
			and _dodge_sure_survived == sure_total) else Check.NG


## 生き残った（弾をよけた）数を返し、並べた茶を片づける。
func _count_and_free(probes: Array[Enemy]) -> int:
	var survived: int = 0
	for enemy: Enemy in probes:
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			survived += 1
			enemy.queue_free()
	return survived


## 画面の茶を見て、後退と、斜めに進んだ時間を記録する。
func _watch_browns() -> void:
	for brown: Enemy in _browns:
		if not is_instance_valid(brown) or brown.is_queued_for_deletion():
			continue
		var id: int = brown.get_instance_id()
		var distance: float = brown.global_position.distance_to(_dummy.global_position) \
				/ float(Constants.TILE_SIZE)
		_brown_frames += 1
		if brown.is_retreating():
			_retreat_frames += 1
			if not _retreat_start_distance.has(id):
				_retreat_start_distance[id] = distance
			_retreat_max_gain = maxf(_retreat_max_gain, distance - _retreat_start_distance[id])
		else:
			_retreat_start_distance.erase(id)
		if absf(brown.velocity.x) > DIAGONAL_MIN_SPEED and absf(brown.velocity.y) > DIAGONAL_MIN_SPEED:
			_diagonal_frames += 1


func _retreat_ratio() -> float:
	return float(_retreat_frames) / maxf(float(_brown_frames), 1.0)


func _diagonal_seconds() -> float:
	return float(_diagonal_frames) / float(Engine.physics_ticks_per_second)


func _brown_states_text() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for brown: Enemy in _browns:
		if is_instance_valid(brown) and not brown.is_queued_for_deletion():
			parts.append("茶 %s・%s" % ["後退" if brown.is_retreating() else "前進", brown.get_state_name()])
	return "  ".join(parts)


func _finish_checks() -> void:
	_retreat_check = Check.OK if _retreat_max_gain >= RETREAT_MIN_GAIN_TILES else Check.NG
	_diagonal_check = Check.OK if _diagonal_seconds() >= DIAGONAL_MIN_SECONDS else Check.NG
	print(("灰と茶の確認: ねらい撃ち率 %s（%s） / 回避率 %s（%s） / "
			+ "茶の後退 %s（後退の時間 %.0f%%・下がった距離 %.1f マス） / 斜めに進む %s（のべ %.1f 秒）") % [
			CHECK_PLAIN[_aim_check], _aim_text, CHECK_PLAIN[_dodge_check], _dodge_text,
			CHECK_PLAIN[_retreat_check], _retreat_ratio() * 100.0, _retreat_max_gain,
			CHECK_PLAIN[_diagonal_check], _diagonal_seconds()])
	_start(CHECK_STAGE, false)
