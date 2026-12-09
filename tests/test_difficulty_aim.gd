extends Node2D
## 難易度（仕様書 4-5）の確認用のうち、ねらい撃ち率の倍率。始まると、次のことを自動で調べて OK / NG を出す:
## ・率: 敵のいまのねらい撃ち率が、性能データの率（ふつうの値）に難易度の倍率を掛けた値で、100% を超えた
##   分は 100%（灰 30% → やさしい 15%・むずかしい 45%。灰＋茶 100% → むずかしいでも 100%）。倍率が
##   まちがって負でも、0% より下にはならない
## ・面に置く: World が、面に置く敵すべてに倍率を渡す（倍率を言わなければ 1.0）
## ・撃つ回数（約 20 秒）: 画面の外で、目の前に的を置いた動かない灰が、倍率を掛けた率で撃つ
##   （率 100% の灰とくらべる）。倍率 0 の灰と赤は 1 発も撃たず、率が 100% になる倍率の赤は撃つ

enum Check { WAITING, OK, NG }

const DIFFICULTY_DATA: Difficulty = preload("res://data/difficulty.tres")
const GRAY_STATS: TankStats = preload("res://data/enemy_gray_stats.tres")
const RED_STATS: TankStats = preload("res://data/enemy_red_stats.tres")
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const ENEMY_SCRIPT: Script = preload("res://scripts/enemy.gd")
## 仕様書 4-5 の表（灰・茶）と、赤（7章 50%）・灰＋茶（7章 100%。100% で止まる）の、難易度ごとのねらい撃ち率
## （やさしい・ふつう・むずかしいの順）。
const EXPECTED_RATES: Dictionary[String, Array] = {
	"gray": [0.15, 0.30, 0.45],
	"brown": [0.20, 0.40, 0.60],
	"red": [0.25, 0.50, 0.75],
	"graybrown": [0.50, 1.00, 1.00],
}
## まちがって負になった倍率（data/difficulty.tres を手で書きかえたときなど）。率は 0% で止まるはず。
const NEGATIVE_SCALE: float = -1.0
## 面に置く確かめで、World に渡す倍率（むずかしい）。
const WORLD_SCALE: float = 1.5
## 撃つ回数: 調べる時間（秒）と、1組に並べる敵の数。くじだけで撃つ数が決まるよう、間隔を短くして
## 弾をいくつでも出せるようにする（100% の灰は、0.25 秒ごとのくじのたびに撃つ）。20 秒 × 8 台なら
## 1組で約 600 回くじを引くので、率のばらつきは 2 ポイントくらいになり、たまたま RATE_TOLERANCE
## （10 ポイント）を超えて NG になるのは、100 万回に 1 回ほどですむ。
const MEASURE_SECONDS: float = 20.0
const PROBES_PER_GROUP: int = 8
const PROBE_FIRE_INTERVAL: float = 0.1
const PROBE_MAX_BULLETS: int = 99
## 測った率が、期待の率からこの幅（0.1 = 10 ポイント）以内なら OK。
const RATE_TOLERANCE: float = 0.1
## 敵を置く場所。マスの中心（32 の倍数 + 16）に置く（赤は巡回の向きを選ぶとき、マスの中心へ寄るため）。
const PROBE_ORIGIN: Vector2 = Vector2(400.0, 2000.0)
const PROBE_SPACING: float = 160.0
const TARGET_OFFSET: Vector2 = Vector2(128.0, 0.0)
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 64.0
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


var _label: RichTextLabel = null
var _rate_check: Check = Check.WAITING
var _world_check: Check = Check.WAITING
var _shot_check: Check = Check.WAITING
var _shot_text: String = ""
var _time: float = 0.0
## 組の名前 → 撃った弾の数。
var _shots: Dictionary[String, int] = {}
## 撃つ回数を測るために並べた敵の数（次の敵を置く場所を決める）。
var _probe_count: int = 0


func _ready() -> void:
	_make_hud()
	_rate_check = _check_rates()
	_world_check = _check_world()
	# 撃つ回数: 灰はやさしい・ふつう・むずかしいの倍率と、率 100%（くらべる元）・倍率 0・100% で止まる倍率。
	# 赤は 1 周を始めるかのくじで、倍率 0 と、率が 100% になる倍率。
	var always: TankStats = _probe_stats(GRAY_STATS)
	always.aim_fire_rate = 1.0
	for level: Difficulty.Level in Difficulty.LABELS:
		_add_group(Difficulty.LABELS[level], _probe_stats(GRAY_STATS), null,
				DIFFICULTY_DATA.get_aim_fire_rate_scale(level))
	_add_group("100%", always, null, 1.0)
	_add_group("倍率0", _probe_stats(GRAY_STATS), null, 0.0)
	_add_group("100%で止まる", always, null, WORLD_SCALE)
	var red_stats: TankStats = _probe_stats(RED_STATS)
	red_stats.move_speed = 0.0
	var red_scene: PackedScene = World.ENEMY_SCENES["red"]
	_add_group("赤 倍率0", red_stats, red_scene, 0.0)
	_add_group("赤 100%", red_stats, red_scene, 1.0 / RED_STATS.aim_fire_rate)


func _physics_process(delta: float) -> void:
	if _shot_check != Check.WAITING:
		return
	_time += delta
	if _time >= MEASURE_SECONDS:
		_finish_shots()


func _process(_delta: float) -> void:
	_label.text = "難易度（ねらい撃ち率の倍率）の確認\n率 %s   面に置く %s   撃つ回数 %s（%.0f 秒）\n%s" % [
			CHECK_BBCODE[_rate_check], CHECK_BBCODE[_world_check], CHECK_BBCODE[_shot_check],
			minf(_time, MEASURE_SECONDS), _shot_text]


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


func _check_rates() -> Check:
	var ok: bool = true
	for type: String in EXPECTED_RATES:
		var enemy: Enemy = World.ENEMY_SCENES[type].instantiate() as Enemy
		for level: Difficulty.Level in Difficulty.LABELS:
			enemy.aim_fire_rate_scale = DIFFICULTY_DATA.get_aim_fire_rate_scale(level)
			var expected: float = EXPECTED_RATES[type][level]
			if not is_equal_approx(enemy.get_aim_fire_rate(), expected):
				push_error("%s の %s のねらい撃ち率が %.2f（%.2f のはず）" % [
						type, Difficulty.LABELS[level], enemy.get_aim_fire_rate(), expected])
				ok = false
		enemy.aim_fire_rate_scale = NEGATIVE_SCALE
		if not is_zero_approx(enemy.get_aim_fire_rate()):
			push_error("%s の倍率 %.1f のねらい撃ち率が %.2f（0 のはず）" % [
					type, NEGATIVE_SCALE, enemy.get_aim_fire_rate()])
			ok = false
		enemy.free()
	return Check.OK if ok else Check.NG


## 何もない面（外周の壁だけ）に、率を調べた4種類の敵を置き、倍率が敵に渡るかを調べる。
func _check_world() -> Check:
	var data: StageData = StageData.new()
	for row: int in Constants.STAGE_ROWS:
		for col: int in Constants.STAGE_COLS:
			if row == 0 or col == 0 or row == Constants.STAGE_ROWS - 1 or col == Constants.STAGE_COLS - 1:
				data.wall_cells.append(Vector2i(col, row))
	data.player_cell = Vector2i(2, 8)
	for type: String in EXPECTED_RATES:
		data.enemy_types.append(type)
		data.enemy_cells.append(Vector2i(20, 3 + data.enemy_cells.size() * 3))
	var hard_world: World = _add_stopped_world()
	hard_world.build(data, WORLD_SCALE)
	var default_world: World = _add_stopped_world()
	default_world.build(data)
	var ok: bool = (_take_enemy_scales(hard_world, data) == [WORLD_SCALE]
			and _take_enemy_scales(default_world, data) == [1.0])
	return Check.OK if ok else Check.NG


## 調べるだけの面の入れ物。敵が動いたり撃ったりしないように止めておく。
func _add_stopped_world() -> World:
	var world: World = World.new()
	world.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(world)
	return world


## world に置かれた敵の倍率を（同じ値はまとめて）返し、world を消す。data の敵が全部置かれていなければ空。
func _take_enemy_scales(world: World, data: StageData) -> Array[float]:
	var scales: Array[float] = []
	for enemy: Enemy in world.get_enemies():
		if not scales.has(enemy.aim_fire_rate_scale):
			scales.append(enemy.aim_fire_rate_scale)
	var placed_all: bool = world.get_enemies().size() == data.enemy_types.size()
	remove_child(world)
	world.free()
	return scales if placed_all else []


## 撃つ回数を測る敵を、1組 PROBES_PER_GROUP 台並べる。scene が null なら、灰と同じ作り（Enemy）にする。
func _add_group(group: String, stats: TankStats, scene: PackedScene, rate_scale: float) -> void:
	_shots[group] = 0
	for i: int in PROBES_PER_GROUP:
		# 撃った弾を組ごとに数えられるように、1台ごとに入れ物を分ける（弾は敵の親に入る）。
		var holder: Node2D = Node2D.new()
		holder.position = PROBE_ORIGIN + Vector2(0.0, PROBE_SPACING * float(_probe_count))
		_probe_count += 1
		add_child(holder)
		var dummy: DummyTarget = _make_dummy()
		dummy.position = TARGET_OFFSET
		holder.add_child(dummy)
		var enemy: Enemy = null
		if scene == null:
			var node: Node = TANK_SCENE.instantiate()
			node.set_script(ENEMY_SCRIPT)
			enemy = node as Enemy
		else:
			enemy = scene.instantiate() as Enemy
		enemy.stats = stats
		enemy.target = dummy
		enemy.aim_fire_rate_scale = rate_scale
		holder.child_entered_tree.connect(_on_probe_child_entered.bind(group))
		holder.add_child(enemy)


func _on_probe_child_entered(node: Node, group: String) -> void:
	if node is Bullet and _shot_check == Check.WAITING:
		_shots[group] += 1


func _finish_shots() -> void:
	var base: float = float(_shots["100%"])
	var ok: bool = base > 0.0 and _shots["倍率0"] == 0 and _shots["赤 倍率0"] == 0 and _shots["赤 100%"] > 0
	# 率が 100% で止まる灰は、率 100% の灰と同じだけ撃つ（くじに毎回当たる）。ただ、最初のくじの時刻は
	# 敵ごとにでたらめにずらしてある（Enemy._ready）ので、20 秒の間に引く回数は 1 台ごとに 1 回ちがう
	# ことがある。そのため、1 台 1 発ぶん（組で PROBES_PER_GROUP 発）までのちがいは同じとみなす。
	ok = ok and absi(_shots["100%で止まる"] - _shots["100%"]) <= PROBES_PER_GROUP
	var parts: PackedStringArray = PackedStringArray()
	for level: Difficulty.Level in Difficulty.LABELS:
		var group: String = Difficulty.LABELS[level]
		var measured: float = float(_shots[group]) / maxf(base, 1.0)
		var expected: float = EXPECTED_RATES["gray"][level]
		ok = ok and absf(measured - expected) <= RATE_TOLERANCE
		parts.append("%s %.0f%%（%.0f%% のはず）" % [group, measured * 100.0, expected * 100.0])
	_shot_text = "灰: %s・100%% %d 発・倍率0 %d 発・100%%で止まる %d 発   赤: 倍率0 %d 発・100%% %d 発" % [
			"、".join(parts), _shots["100%"], _shots["倍率0"], _shots["100%で止まる"],
			_shots["赤 倍率0"], _shots["赤 100%"]]
	_shot_check = Check.OK if ok else Check.NG
	print("難易度（ねらい撃ち率の倍率）の確認: 率 %s / 面に置く %s / 撃つ回数 %s（%s）" % [
			CHECK_PLAIN[_rate_check], CHECK_PLAIN[_world_check], CHECK_PLAIN[_shot_check], _shot_text])


## 撃つ回数を測る敵の性能。くじだけで撃つ数が決まるよう、間隔を短く・弾を多く・狙いのずれを 0 にし、
## 砲台を見張りで回さない（最初から的を向いたまま）。
func _probe_stats(source: TankStats) -> TankStats:
	var stats: TankStats = source.duplicate() as TankStats
	stats.fire_interval = PROBE_FIRE_INTERVAL
	stats.max_bullets = PROBE_MAX_BULLETS
	stats.aim_error_deg = 0.0
	stats.watch_turn_speed_deg = 0.0
	return stats


func _make_dummy() -> DummyTarget:
	# 戦車の見た目と当たり判定はそのまま使い、スクリプトだけ「壊れない的」に差しかえる。
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(DummyTarget)
	var dummy: DummyTarget = node as DummyTarget
	dummy.stats = PLAYER_STATS
	return dummy
