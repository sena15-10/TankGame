extends Node2D
## 赤（バーサーカー）の確認用。[1] 15面 ・ [2] 16面 ・ [3] 18面、R キーで同じ面をやり直す。
## 始まると、まず 20 秒かけて自動で調べる（自機の位置には当たっても壊れない的を置く）:
## ・性能: 自機の 1.1 倍で動く・同時に4発まで・的に体当たりしない（4マスまで）
## ・リズム: 画面の外で、動かない赤が 0.3 秒ごとに4発撃ち、1拍休んで、1.5 秒で1周する（くじ 100% のとき）。
##   的が遠くて弾が4発残っている間は、次の1周を始めない（同時に4発まで）
## ・くじ: データの率（50%）だと、外れたぶんだけ1周が長くなる（平均 1.8 秒）
## ・動き: 画面の赤（撃たない）が、近づく・止まる・下がるをくじで決める（近づくが半分。止まる間は動かない）
## 調べ終わったら、15面を本物の自機で遊べるようにする。

enum Check { WAITING, OK, NG }

## 柱がいくつかある広い地形。的（P）は左、赤3台は右から出発する。
const STAGE_LINES: PackedStringArray = [
	"##########################",
	"#........................#",
	"#........................#",
	"#........................#",
	"#.........##.............#",
	"#.........##.............#",
	"#........................#",
	"#........................#",
	"#.P......................#",
	"#........................#",
	"#........................#",
	"#.........##.............#",
	"#.........##.............#",
	"#........................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"##########################",
]
const RED_SCENE: PackedScene = preload("res://scenes/enemy_red.tscn")
const RED_STATS: TankStats = preload("res://data/enemy_red_stats.tres")
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const RED_CELLS: Array[Vector2i] = [Vector2i(15, 3), Vector2i(15, 8), Vector2i(15, 14)]
const PLAY_STAGES: Dictionary[Key, int] = {KEY_1: 15, KEY_2: 16, KEY_3: 18}
const CHECK_SECONDS: float = 20.0
## 仕様書の値: 赤は自機の 1.1 倍の速さ、同時に4発、1拍 0.3 秒で4発撃って1拍休む（1周 1.5 秒）。
const EXPECTED_SPEED_RATIO: float = 1.1
const SPEED_TOLERANCE: float = 0.02
const EXPECTED_MAX_BULLETS: int = 4
const EXPECTED_SHOTS: int = 4
const EXPECTED_BEAT: float = 0.3
const EXPECTED_CYCLE: float = 1.5
## 測った拍と1周の長さが、この幅（秒）以内なら合っているとみなす（1〜2フレームぶんのずれ）。
const BEAT_TOLERANCE: float = 0.04
const CYCLE_TOLERANCE: float = 0.08
## くじ 50% のときの1周の平均は、1.5 秒に「外れた回数の平均（1回）× 1拍」を足した 1.8 秒。
## 測った平均がこの幅（秒）以内なら OK。
const LOTTERY_CYCLE_TOLERANCE: float = 0.15
## 弾と弾の間がこの秒数より長ければ、そこで1周が終わった（休みが入った）とみなす。
const BURST_GAP: float = 0.45
## 「近くまで来た」とみなす距離（マス）と、「体当たりしない」とみなす、いちばん近づいたときの距離（マス）。
const NEAR_TILES: float = 5.5
const TOO_CLOSE_TILES: float = 3.5
## 動きのくじ: 「近づく」の割合がこの範囲なら OK（データは 50%）。
const ADVANCE_MIN_RATIO: float = 0.25
const ADVANCE_MAX_RATIO: float = 0.75
## 「止まる」の間に、1フレームでこれ（px）より動いたら「止まっていない」と数える。
const STAY_MOVE_LIMIT: float = 0.5
## リズムを測る赤を置く場所（画面の外）と、的までの向き・距離、並べる間隔。
const PROBE_ORIGIN: Vector2 = Vector2(400.0, 3000.0)
## 的は近くに置く（弾がすぐ的に当たって消えるので、同時弾数で待たされずにリズムだけを測れる）。
const PROBE_TARGET_OFFSET: Vector2 = Vector2(80.0, 0.0)
const PROBE_SPACING: float = 200.0
## 同時弾数を測る赤だけは、的を遠くに置く（弾が長く残るので、4発でいっぱいになる）。
const FAR_TARGET_OFFSET: Vector2 = Vector2(900.0, 0.0)
## くじ 100% で測る赤の数と、データの率で測る赤の数。そのあとに、同時弾数を測る赤を1台置く。
const RHYTHM_PROBES: int = 1
const LOTTERY_PROBES: int = 6
const FAR_PROBES: int = 1
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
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


## 巡回で動かない赤（リズムだけを測るため）。
class StillRed:
	extends EnemyBerserker

	func _patrol_step(_delta: float) -> void:
		pass


var _world: World = null
var _label: RichTextLabel = null
var _stage_number: int = 15
var _checking: bool = false
var _time: float = 0.0
var _dummy: DummyTarget = null
var _reds: Array[EnemyBerserker] = []
var _max_speed: float = 0.0
var _min_tiles: Array[float] = []
var _last_positions: Array[Vector2] = []
var _last_move_left: Array[float] = []
## 動きのくじの結果の数（動きの名前 → 回数）。
var _move_counts: Dictionary[String, int] = {"ADVANCE": 0, "STAY": 0, "BACK": 0}
var _stay_frames: int = 0
var _stay_moved_frames: int = 0
var _probe_root: Node2D = null
var _probes: Array[EnemyBerserker] = []
## リズムを測る赤ごとの、弾を撃った時刻（秒）。
var _shot_times: Array[PackedFloat32Array] = []
var _max_live_bullets: int = 0
var _spec_check: Check = Check.WAITING
var _rhythm_check: Check = Check.WAITING
var _lottery_check: Check = Check.WAITING
var _move_check: Check = Check.WAITING
var _rhythm_text: String = "-"
var _lottery_text: String = "-"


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
	_start_probes()
	_start_check()


func _process(_delta: float) -> void:
	if _world == null:
		return
	var head: String = "自動確認中 %.0f / %.0f 秒（自機の位置は壊れない的。画面の赤は撃たない）" % [
			_time, CHECK_SECONDS]
	if not _checking:
		head = "STAGE %d  自機 %s  残りの敵 %d" % [_stage_number,
				"生存" if is_instance_valid(_world.player) else "撃破", _world.enemies_left]
	_label.text = ("%s ・ [1] 15面 ・ [2] 16面 ・ [3] 18面 ・ [R] やり直し\n"
			+ "性能 %s（%s） リズム %s（%s） くじ %s（%s） 動き %s（%s）") % [
			head, CHECK_BBCODE[_spec_check], _spec_text(), CHECK_BBCODE[_rhythm_check], _rhythm_text,
			CHECK_BBCODE[_lottery_check], _lottery_text, CHECK_BBCODE[_move_check], _move_text()]


func _physics_process(delta: float) -> void:
	if not _checking:
		return
	_time += delta
	for probe: EnemyBerserker in _probes:
		if is_instance_valid(probe):
			_max_live_bullets = maxi(_max_live_bullets, probe.get("_live_bullets") as int)
	for index: int in _reds.size():
		var red: EnemyBerserker = _reds[index]
		if not is_instance_valid(red) or red.is_queued_for_deletion():
			continue
		_max_speed = maxf(_max_speed, red.velocity.length())
		_min_tiles[index] = minf(_min_tiles[index],
				red.global_position.distance_to(_dummy.global_position) / float(Constants.TILE_SIZE))
		# 動きのくじを引くと、次のくじまでの残り時間が増える。それを見て、くじの結果を数える。
		var move_left: float = red.get("_move_left") as float
		if move_left > _last_move_left[index]:
			_move_counts[red.get_move_name()] += 1
		elif red.get_move_name() == "STAY":
			_stay_frames += 1
			if red.global_position.distance_to(_last_positions[index]) > STAY_MOVE_LIMIT:
				_stay_moved_frames += 1
		_last_move_left[index] = move_left
		_last_positions[index] = red.global_position
	if _time >= CHECK_SECONDS:
		_finish_checks()


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo or _checking:
		return
	if PLAY_STAGES.has(key_event.physical_keycode):
		_start_play(PLAY_STAGES[key_event.physical_keycode])
	elif key_event.physical_keycode == KEY_R:
		_start_play(_stage_number)


## 専用の地形で、的と赤3台を置いて、動きの自動確認を始める。
func _start_check() -> void:
	_build_world(StageLoader.parse("\n".join(STAGE_LINES), "test_enemy_red"))
	_checking = true
	_dummy = _make_dummy()
	_dummy.position = _world.player.position
	_world.player.queue_free()
	_world.add_child(_dummy)
	for cell: Vector2i in RED_CELLS:
		var red: EnemyBerserker = RED_SCENE.instantiate() as EnemyBerserker
		red.position = StageData.cell_to_position(cell)
		red.target = _dummy
		red.nav = _world.nav
		_world.add_child(red)
		# 撃ち合いで赤がやられると調べられないので、調べている間は撃たせない。
		red.hold_fire(CHECK_SECONDS + 1.0)
		_reds.append(red)
		_min_tiles.append(INF)
		_last_positions.append(red.position)
		_last_move_left.append(INF)


## 画面の外に、動かない赤と的の組を並べて、撃った時刻を記録する。
## 先頭の RHYTHM_PROBES 台は くじ 100%（リズムそのものを測る）、次の LOTTERY_PROBES 台はデータの率
## （くじを測る）、最後の FAR_PROBES 台は くじ 100% で的が遠い（同時弾数を測る）。
func _start_probes() -> void:
	for index: int in RHYTHM_PROBES + LOTTERY_PROBES + FAR_PROBES:
		var holder: Node2D = Node2D.new()
		_probe_root.add_child(holder)
		var origin: Vector2 = PROBE_ORIGIN + Vector2(0.0, PROBE_SPACING * float(index))
		var dummy: DummyTarget = _make_dummy()
		var is_far: bool = index >= RHYTHM_PROBES + LOTTERY_PROBES
		dummy.position = origin + (FAR_TARGET_OFFSET if is_far else PROBE_TARGET_OFFSET)
		holder.add_child(dummy)
		var node: Node = TANK_SCENE.instantiate()
		node.set_script(StillRed)
		var probe: EnemyBerserker = node as EnemyBerserker
		var stats: TankStats = RED_STATS.duplicate() as TankStats
		# 見張りで砲台が的から離れると、最初の1発が遅れて測りにくいので、見張らせない。
		stats.watch_turn_speed_deg = 0.0
		if index < RHYTHM_PROBES or is_far:
			stats.aim_fire_rate = 1.0
		probe.stats = stats
		probe.position = origin
		probe.target = dummy
		_shot_times.append(PackedFloat32Array())
		holder.child_entered_tree.connect(_on_probe_child_entered.bind(index))
		holder.add_child(probe)
		_probes.append(probe)


## 戦車の見た目と当たり判定はそのまま使い、スクリプトだけ「壊れない的」に差しかえる。
func _make_dummy() -> DummyTarget:
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(DummyTarget)
	var dummy: DummyTarget = node as DummyTarget
	dummy.stats = PLAYER_STATS
	return dummy


func _on_probe_child_entered(node: Node, index: int) -> void:
	if node is Bullet and _checking:
		_shot_times[index].append(_time)


func _start_play(stage_number: int) -> void:
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(stage_number))
	if data == null:
		return
	_stage_number = stage_number
	_checking = false
	_build_world(data)


func _build_world(data: StageData) -> void:
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_world = World.new()
	add_child(_world)
	_world.build(data)


func _spec_text() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for tiles: float in _min_tiles:
		parts.append("%.1f" % tiles if tiles < INF else "-")
	return "自機の %.2f 倍・同時 %d 発・最短 %s マス" % [
			_max_speed / PLAYER_STATS.move_speed, _max_live_bullets, "・".join(parts)]


func _move_text() -> String:
	return "近づく %d・止まる %d・下がる %d、止まる間に動いた %d/%d" % [_move_counts["ADVANCE"],
			_move_counts["STAY"], _move_counts["BACK"], _stay_moved_frames, _stay_frames]


## 撃った時刻の列を、1周ごと（休みで区切る）に分けて、[1周ごとの弾の数, 拍の長さ, 1周の長さ] の
## 列にして返す。拍の長さは同じ1周の中の弾の間隔、1周の長さは「1発目から次の1発目まで」。
func _measure(times: PackedFloat32Array) -> Array[PackedFloat32Array]:
	var counts: PackedFloat32Array = PackedFloat32Array()
	var beats: PackedFloat32Array = PackedFloat32Array()
	var cycles: PackedFloat32Array = PackedFloat32Array()
	var count: int = 0
	var cycle_start: float = 0.0
	for i: int in times.size():
		if i > 0 and times[i] - times[i - 1] <= BURST_GAP:
			beats.append(times[i] - times[i - 1])
			count += 1
			continue
		if i > 0:
			counts.append(float(count))
			cycles.append(times[i] - cycle_start)
		count = 1
		cycle_start = times[i]
	return [counts, beats, cycles]


func _average(values: PackedFloat32Array) -> float:
	var total: float = 0.0
	for value: float in values:
		total += value
	return total / float(maxi(values.size(), 1))


func _finish_checks() -> void:
	var spec_ok: bool = (absf(_max_speed / PLAYER_STATS.move_speed - EXPECTED_SPEED_RATIO)
			<= SPEED_TOLERANCE and _max_live_bullets == EXPECTED_MAX_BULLETS
			and RED_STATS.max_bullets == EXPECTED_MAX_BULLETS)
	for tiles: float in _min_tiles:
		if tiles > NEAR_TILES or tiles < TOO_CLOSE_TILES:
			spec_ok = false
	_spec_check = Check.OK if spec_ok else Check.NG
	# リズム: くじ 100% の赤。どの1周も4発で、拍は 0.3 秒、1周は 1.5 秒。
	var rhythm_ok: bool = true
	for index: int in RHYTHM_PROBES:
		var measured: Array[PackedFloat32Array] = _measure(_shot_times[index])
		var worst_beat: float = 0.0
		for beat: float in measured[1]:
			worst_beat = maxf(worst_beat, absf(beat - EXPECTED_BEAT))
		var worst_cycle: float = 0.0
		for cycle: float in measured[2]:
			worst_cycle = maxf(worst_cycle, absf(cycle - EXPECTED_CYCLE))
		var shots_ok: bool = not measured[0].is_empty()
		for count: float in measured[0]:
			if int(count) != EXPECTED_SHOTS:
				shots_ok = false
		if not shots_ok or worst_beat > BEAT_TOLERANCE or worst_cycle > CYCLE_TOLERANCE:
			rhythm_ok = false
		_rhythm_text = "%d 周・1周 %s 発・拍 %.2f 秒・1周 %.2f 秒" % [measured[0].size(),
				"4" if shots_ok else "4以外あり", _average(measured[1]), _average(measured[2])]
	_rhythm_check = Check.OK if rhythm_ok else Check.NG
	# くじ: データの率の赤。外れたら次の拍で引き直すので、1周の平均が長くなる。
	var cycles: PackedFloat32Array = PackedFloat32Array()
	for index: int in range(RHYTHM_PROBES, RHYTHM_PROBES + LOTTERY_PROBES):
		cycles.append_array(_measure(_shot_times[index])[2])
	var misses: float = (1.0 - RED_STATS.aim_fire_rate) / maxf(RED_STATS.aim_fire_rate, 0.01)
	var expected: float = EXPECTED_CYCLE + misses * EXPECTED_BEAT
	_lottery_text = "%d 周の平均 %.2f 秒・見込み %.2f 秒" % [cycles.size(), _average(cycles), expected]
	_lottery_check = Check.OK if (not cycles.is_empty()
			and absf(_average(cycles) - expected) <= LOTTERY_CYCLE_TOLERANCE) else Check.NG
	var total: int = _move_counts["ADVANCE"] + _move_counts["STAY"] + _move_counts["BACK"]
	var advance_ratio: float = float(_move_counts["ADVANCE"]) / float(maxi(total, 1))
	_move_check = Check.OK if (advance_ratio >= ADVANCE_MIN_RATIO and advance_ratio <= ADVANCE_MAX_RATIO
			and _move_counts["STAY"] > 0 and _move_counts["BACK"] > 0
			and _stay_frames > 0 and _stay_moved_frames == 0) else Check.NG
	print("赤の確認: 性能 %s（%s） / リズム %s（%s） / くじ %s（%s） / 動き %s（%s）" % [
			CHECK_PLAIN[_spec_check], _spec_text(), CHECK_PLAIN[_rhythm_check], _rhythm_text,
			CHECK_PLAIN[_lottery_check], _lottery_text, CHECK_PLAIN[_move_check], _move_text()])
	for child: Node in _probe_root.get_children():
		child.queue_free()
	_probes.clear()
	_start_play(15)
