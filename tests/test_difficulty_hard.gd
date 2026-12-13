extends Node2D
## むずかしいの強化（仕様書 4-5）の確認用。R キーでやり直す。
## 全部の色を1台ずつ置いた面を「むずかしい」と「ふつう」で作り、次のことを自動で調べる:
## ・強化: むずかしいでは、表にある色の数値が表の値になっている。紫・ピンクのねらい撃ち率は表の値のまま
##   （×1.5 を掛けない）で、ほかの色は ふつうの値×1.5（上限 100%）
## ・表にない色: 黄緑・白・水色・灰＋茶・金は、むずかしいでも性能データのまま（ねらい撃ち率×1.5 だけ）
## ・ふつう: ふつう・やさしいでは何も上書きせず、性能データ（.tres）をそのまま使う
## ・元のデータ: むずかしいの面を作る前とあとで、性能データ（.tres）の値が変わらない
## ・赤の先読み: 画面の外で、上下に動く的を、むずかしいの赤はまっすぐ撃つときに少し先（1割）を狙い、
##   ふつうの赤は的のいまの場所を狙う（LEAD_SECONDS 秒動かして調べる。的が向きを変えた直後の弾と、
##   砲台が向き終わる前に撃った弾は数えない）
## 上の帯には OK・NG だけを出す。くわしい数字は「出力」に1行で出す。
## 調べ終わったら、むずかしいの面をそのまま遊べる（自機1台と全部の色）。

enum Check { WAITING, OK, NG }

const DIFFICULTY_DATA: Difficulty = preload("res://data/difficulty.tres")
## 仕様書 4-5「むずかしいの強化」の表（速さは px/秒。自機 96 px/秒 との比を掛けた値）。
const EXPECTED: Dictionary[String, Dictionary] = {
	"gray": {"turret_turn_speed_deg": 120.0},
	"brown": {"move_speed": 76.8},
	"blue": {"move_speed": 86.4},
	"yellow": {"mine_interval": 2.25, "max_mines": 5},
	"purple": {"dodge_rate": 0.6, "max_bullets": 4, "aim_fire_rate": 0.6, "fire_interval": 0.8},
	"red": {"move_speed": 115.2, "aim_lead_ratio": 0.1},
	"black": {"aim_lead_ratio": 0.7, "dodge_rate": 0.65},
	"orange": {"dodge_rate": 0.5},
	"pink": {"move_speed": 134.4, "aim_fire_rate": 1.0},
}
## 表にねらい撃ち率を書いた色（×1.5 を掛けない）。
const FIXED_AIM_TYPES: Array[String] = ["purple", "pink"]
## 表にない色。
const UNCHANGED_TYPES: Array[String] = ["lime", "white", "cyan", "graybrown", "gold"]
## 表にない色で、性能データと同じかを見る項目。
const COMPARE_KEYS: Array[String] = [
	"move_speed", "turret_turn_speed_deg", "max_bullets", "fire_interval", "dodge_rate",
	"aim_lead_ratio", "mine_interval", "max_mines", "aim_fire_rate",
]
const STAGE_COLS: int = 26
const STAGE_ROWS: int = 18
const PLAYER_CELL: Vector2i = Vector2i(2, 8)
## 敵を置くマス。左上から ENEMY_COLUMNS 台ずつ、ENEMY_STEP マスおきに並べる。
const ENEMY_ORIGIN: Vector2i = Vector2i(8, 3)
const ENEMY_STEP: Vector2i = Vector2i(2, 4)
const ENEMY_COLUMNS: int = 7
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
## 赤の先読み: むずかしいの赤とふつうの赤を画面の外に置き（的は右）、的を上下に往復させる。
const LEAD_HARD_ORIGIN: Vector2 = Vector2(4000.0, 3000.0)
const LEAD_NORMAL_ORIGIN: Vector2 = Vector2(4000.0, 6000.0)
const LEAD_TARGET_OFFSET: Vector2 = Vector2(256.0, 0.0)
const LEAD_TARGET_SPEED: float = 96.0
const LEAD_TARGET_RANGE: float = 300.0
const LEAD_SECONDS: float = 12.0
## 的が向きを変えてからこの秒数の間に撃った弾は数えない（向きを変えた直後は、予測が合わないため。ピンクの確認と同じ）。
const LEAD_SETTLE_SECONDS: float = 1.0
## 遠くへ行った弾を消す距離（px。壁が無いので、消さないと残り続ける）。
const LEAD_BULLET_LIMIT: float = 320.0
## 予測した場所・的のいまの場所のどちらかへの向きと、撃った向きの差がこの角度（度）以内の弾だけを数え、
## 近いほうを狙ったとする。赤は、1周の最初の弾を砲台が回っている途中（撃ってよい幅
## Enemy.FIRE_ANGLE_TOLERANCE_DEG の中）で撃つことがあり、その弾は予測の差（3〜4 度）より大きくずれて、
## どちらに数えるかが運で決まってしまうため。
const LEAD_TOLERANCE_DEG: float = 1.0
## 撃ったフレームで、砲台がこの角度（度）より大きく回っていたら、回っている途中の弾として数えない
## （回る途中で、たまたま的のいまの場所の向きを通ったときの弾を、いまの場所を狙った弾と数えないため）。
const LEAD_TURNING_DEG: float = 1.0
const LEAD_MIN_RATIO: float = 0.8
const RED_STATS: TankStats = preload("res://data/enemy_red_stats.tres")
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const CHECK_NAMES: Array[String] = ["強化", "表にない色", "ふつう", "元のデータ", "赤の先読み"]
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _world: World = null
var _label: RichTextLabel = null
var _checks: Array[Check] = []
var _notes: Array[String] = []
var _time: float = 0.0
var _probe_root: Node2D = null
## 赤の先読み: [むずかしい, ふつう] の赤と的、撃った弾の数、予測した場所を狙った弾の数、いまの場所を狙った弾の数。
var _lead_reds: Array[EnemyBerserker] = []
## 赤の砲台の、ひとつ前の物理フレームの向き（ラジアン）。撃ったフレームで砲台が回っていたかを見る。
var _lead_turret_rotations: Array[float] = []
var _lead_targets: Array[MovingDummy] = []
var _lead_shots: Array[int] = [0, 0]
var _lead_on_lead: Array[int] = [0, 0]
var _lead_on_now: Array[int] = [0, 0]


## 弾が当たっても壊れず、上下に往復する的。
class MovingDummy:
	extends Tank

	var center_y: float = 0.0
	var speed: float = 0.0
	var span: float = 0.0
	## 最後に向きを変えたときの、物理フレームの番号。
	var turned_frame: int = 0

	func _ready() -> void:
		super()
		collision_layer = Constants.LAYER_PLAYER
		collision_mask = 0
		center_y = position.y
		velocity = Vector2(0.0, speed)

	func _physics_process(delta: float) -> void:
		var offset: float = position.y - center_y
		if absf(offset) > span and signf(offset) == signf(velocity.y):
			velocity = -velocity
			turned_frame = Engine.get_physics_frames()
		position += velocity * delta

	func take_hit() -> void:
		pass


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
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_run_checks()


func _process(_delta: float) -> void:
	if _world == null:
		return
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s" % [CHECK_NAMES[index], CHECK_BBCODE[_checks[index]]])
	_label.text = "むずかしいの面  自機 %s  残りの敵 %d ・ [R] やり直し\n%s" % [
			"生存" if is_instance_valid(_world.player) else "撃破", _world.enemies_left, " ・ ".join(parts)]


func _physics_process(delta: float) -> void:
	if _probe_root == null:
		return
	_time += delta
	# 赤より先に呼ばれる（親が先）ので、ここで取った向きは、赤がこのフレームで回る前の向き。
	for index: int in _lead_reds.size():
		_lead_turret_rotations[index] = (_lead_reds[index].get("_turret") as Node2D).global_rotation
	for holder: Node in _probe_root.get_children():
		for child: Node in holder.get_children():
			var bullet: Bullet = child as Bullet
			if bullet != null and bullet.global_position.distance_to(
					(holder.get_child(0) as Node2D).global_position) > LEAD_BULLET_LIMIT:
				bullet.queue_free()
	if _time >= LEAD_SECONDS:
		_finish_lead_check()


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo \
			and key_event.physical_keycode == KEY_R:
		_run_checks()


## ふつうの面を作って調べてから、むずかしいの面を作って調べる（むずかしいの面は、そのまま遊べるように残す）。
func _run_checks() -> void:
	var normal_enemies: Dictionary[String, Enemy] = _build(Difficulty.Level.NORMAL)
	var easy_empty: bool = DIFFICULTY_DATA.get_stat_overrides(Difficulty.Level.EASY).is_empty()
	var normal_empty: bool = DIFFICULTY_DATA.get_stat_overrides(Difficulty.Level.NORMAL).is_empty()
	var shared: int = 0
	for type: String in normal_enemies:
		if normal_enemies[type].stats == _base_stats(type):
			shared += 1
	_set_check(2, easy_empty and normal_empty and shared == normal_enemies.size(),
			"やさしい・ふつうの上書き %s・性能データをそのまま使う色 %d / %d" % [
			"なし" if easy_empty and normal_empty else "あり", shared, normal_enemies.size()])
	var before: Dictionary[String, float] = _snapshot_base_data()
	var hard_enemies: Dictionary[String, Enemy] = _build(Difficulty.Level.HARD)
	_check_buffed(hard_enemies)
	_check_unchanged(hard_enemies)
	_check_base_data(before)
	_start_lead_check()


## 表にある色の数値と、ねらい撃ち率を調べる。
func _check_buffed(enemies: Dictionary[String, Enemy]) -> void:
	var wrong: PackedStringArray = PackedStringArray()
	var hard_scale: float = DIFFICULTY_DATA.get_aim_fire_rate_scale(Difficulty.Level.HARD)
	for type: String in EXPECTED:
		var enemy: Enemy = enemies[type]
		var wanted: Dictionary = EXPECTED[type]
		for key: String in wanted:
			if not is_equal_approx(float(enemy.stats.get(key)), float(wanted[key])):
				wrong.append("%s の %s が %s" % [type, key, str(enemy.stats.get(key))])
		var aim: float = minf(_base_stats(type).aim_fire_rate * hard_scale, 1.0)
		if FIXED_AIM_TYPES.has(type):
			aim = float(wanted["aim_fire_rate"])
		if not is_equal_approx(enemy.get_aim_fire_rate(), aim):
			wrong.append("%s のねらい撃ち率が %.0f%%（%.0f%% のはず）" % [
					type, enemy.get_aim_fire_rate() * 100.0, aim * 100.0])
	_set_check(0, wrong.is_empty(), "%d 色を調べた%s" % [EXPECTED.size(),
			"" if wrong.is_empty() else "・ちがう所: " + "、".join(wrong)])


## 表にない色が、むずかしいでも性能データのまま（ねらい撃ち率×1.5 だけ）かを調べる。
func _check_unchanged(enemies: Dictionary[String, Enemy]) -> void:
	var wrong: PackedStringArray = PackedStringArray()
	var hard_scale: float = DIFFICULTY_DATA.get_aim_fire_rate_scale(Difficulty.Level.HARD)
	for type: String in UNCHANGED_TYPES:
		var enemy: Enemy = enemies[type]
		var base: TankStats = _base_stats(type)
		for key: String in COMPARE_KEYS:
			if not is_equal_approx(float(enemy.stats.get(key)), float(base.get(key))):
				wrong.append("%s の %s" % [type, key])
		if not is_equal_approx(enemy.get_aim_fire_rate(), minf(base.aim_fire_rate * hard_scale, 1.0)):
			wrong.append("%s のねらい撃ち率" % type)
	_set_check(1, wrong.is_empty(), "%d 色を調べた%s" % [UNCHANGED_TYPES.size(),
			"" if wrong.is_empty() else "・ちがう所: " + "、".join(wrong)])


## 画面の外に、むずかしいの赤とふつうの赤を置く。どちらも動かず、必ず撃つ（ねらい撃ち率 100%）。
func _start_lead_check() -> void:
	if _probe_root != null:
		_probe_root.queue_free()
	_probe_root = Node2D.new()
	add_child(_probe_root)
	_time = 0.0
	_lead_reds.clear()
	_lead_turret_rotations.clear()
	_lead_targets.clear()
	_lead_shots = [0, 0]
	_lead_on_lead = [0, 0]
	_lead_on_now = [0, 0]
	var origins: Array[Vector2] = [LEAD_HARD_ORIGIN, LEAD_NORMAL_ORIGIN]
	var levels: Array[Difficulty.Level] = [Difficulty.Level.HARD, Difficulty.Level.NORMAL]
	for index: int in origins.size():
		var holder: Node2D = Node2D.new()
		_probe_root.add_child(holder)
		var dummy: MovingDummy = _make_moving_dummy()
		dummy.position = origins[index] + LEAD_TARGET_OFFSET
		holder.add_child(dummy)
		var red: EnemyBerserker = World.ENEMY_SCENES["red"].instantiate() as EnemyBerserker
		var overrides: Dictionary = DIFFICULTY_DATA.get_stat_overrides(levels[index]).get("red", {})
		var stats: TankStats = Difficulty.make_overridden_stats(red.stats, overrides).duplicate() as TankStats
		stats.move_speed = 0.0
		stats.aim_fire_rate = 1.0
		red.stats = stats
		red.position = origins[index]
		red.target = dummy
		holder.add_child(red)
		holder.child_entered_tree.connect(_on_lead_child_entered.bind(index))
		_lead_reds.append(red)
		_lead_turret_rotations.append(0.0)
		_lead_targets.append(dummy)


func _make_moving_dummy() -> MovingDummy:
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(MovingDummy)
	var dummy: MovingDummy = node as MovingDummy
	dummy.stats = PLAYER_STATS
	dummy.speed = LEAD_TARGET_SPEED
	dummy.span = LEAD_TARGET_RANGE
	return dummy


## 赤が撃った。撃った向きが、予測した場所と、的のいまの場所のどちらに合っているかを数える
## （ふつうの赤は予測しないので、予測した場所はいまの場所と同じになり、いまの場所として数える）。
func _on_lead_child_entered(node: Node, index: int) -> void:
	var bullet: Bullet = node as Bullet
	var settle_frames: float = LEAD_SETTLE_SECONDS * float(Engine.physics_ticks_per_second)
	if bullet == null or float(Engine.get_physics_frames() - _lead_targets[index].turned_frame) < settle_frames:
		return
	var red: EnemyBerserker = _lead_reds[index]
	var turret_rotation: float = (red.get("_turret") as Node2D).global_rotation
	if absf(angle_difference(turret_rotation, _lead_turret_rotations[index])) > deg_to_rad(LEAD_TURNING_DEG):
		return
	var origin: Vector2 = red.global_position
	var lead_point: Vector2 = LeadAim.get_lead_point(red, _lead_targets[index])
	var lead_error: float = absf(angle_difference(bullet.direction.angle(), (lead_point - origin).angle()))
	var now_error: float = absf(angle_difference(bullet.direction.angle(),
			(_lead_targets[index].global_position - origin).angle()))
	if minf(lead_error, now_error) > deg_to_rad(LEAD_TOLERANCE_DEG):
		return
	_lead_shots[index] += 1
	if lead_error < now_error:
		_lead_on_lead[index] += 1
	else:
		_lead_on_now[index] += 1


## むずかしいの赤は、ほとんどの弾で予測した場所を狙い、ふつうの赤は、いまの場所を狙っていれば OK。
func _finish_lead_check() -> void:
	var hard_ok: bool = _lead_shots[0] > 0 and float(_lead_on_lead[0]) >= float(_lead_shots[0]) * LEAD_MIN_RATIO
	var normal_ok: bool = (_lead_shots[1] > 0 and _lead_on_lead[1] == 0
			and float(_lead_on_now[1]) >= float(_lead_shots[1]) * LEAD_MIN_RATIO)
	_set_check(4, hard_ok and normal_ok and is_zero_approx(RED_STATS.aim_lead_ratio),
			"むずかしい: 数えた %d 発・予測した場所 %d 発 / ふつう: 数えた %d 発・いまの場所 %d 発・予測した場所 %d 発" % [
			_lead_shots[0], _lead_on_lead[0], _lead_shots[1], _lead_on_now[1], _lead_on_lead[1]])
	_probe_root.queue_free()
	_probe_root = null
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_PLAIN[_checks[index]], _notes[index]])
	print("むずかしいの強化の確認: " + " / ".join(parts))


## 表にある色の、上書きする項目の性能データの値（「色:項目」ごと）。
func _snapshot_base_data() -> Dictionary[String, float]:
	var values: Dictionary[String, float] = {}
	for type: String in EXPECTED:
		for key: String in EXPECTED[type]:
			values["%s:%s" % [type, key]] = float(_base_stats(type).get(key))
	return values


## むずかしいの面を作ったあとも、性能データが作る前（before）と同じ値かを調べる。
func _check_base_data(before: Dictionary[String, float]) -> void:
	var changed: PackedStringArray = PackedStringArray()
	for name_key: String in before:
		var parts: PackedStringArray = name_key.split(":")
		if not is_equal_approx(float(_base_stats(parts[0]).get(parts[1])), before[name_key]):
			changed.append("%s の %s" % [parts[0], parts[1]])
	_set_check(3, changed.is_empty(), "%d 項目のうち、変わった項目 %s" % [before.size(),
			"なし" if changed.is_empty() else "、".join(changed)])


## 全部の色を1台ずつ置いた面を、level の難易度で作る。返すのは、色の名前ごとの敵。
func _build(level: Difficulty.Level) -> Dictionary[String, Enemy]:
	var data: StageData = StageLoader.parse("\n".join(_stage_lines()), "test_difficulty_hard")
	var index: int = 0
	for type: String in World.ENEMY_SCENES:
		data.enemy_types.append(type)
		data.enemy_cells.append(ENEMY_ORIGIN + Vector2i(
				(index % ENEMY_COLUMNS) * ENEMY_STEP.x, int(float(index) / float(ENEMY_COLUMNS)) * ENEMY_STEP.y))
		index += 1
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_world = World.new()
	add_child(_world)
	_world.build(data, DIFFICULTY_DATA.get_aim_fire_rate_scale(level), 1,
			DIFFICULTY_DATA.get_stat_overrides(level))
	var enemies: Dictionary[String, Enemy] = {}
	for node: Node in _world.get_children():
		var enemy: Enemy = node as Enemy
		if enemy == null:
			continue
		var cell: Vector2i = NavGrid.position_to_cell(enemy.position)
		enemies[data.enemy_types[data.enemy_cells.find(cell)]] = enemy
	return enemies


## 外まわりが壁で、中が床の地形（自機は PLAYER_CELL）。
func _stage_lines() -> PackedStringArray:
	var lines: PackedStringArray = PackedStringArray()
	for y: int in STAGE_ROWS:
		var line: String = ""
		for x: int in STAGE_COLS:
			if x == 0 or y == 0 or x == STAGE_COLS - 1 or y == STAGE_ROWS - 1:
				line += "#"
			elif Vector2i(x, y) == PLAYER_CELL:
				line += "P"
			else:
				line += "."
		lines.append(line)
	return lines


## 色の性能データ（.tres）。
func _base_stats(type: String) -> TankStats:
	var enemy: Enemy = World.ENEMY_SCENES[type].instantiate() as Enemy
	var stats: TankStats = enemy.stats
	enemy.free()
	return stats


func _set_check(index: int, ok: bool, note: String) -> void:
	_checks[index] = Check.OK if ok else Check.NG
	_notes[index] = note
