extends Node2D
## 紫（ハンター）の確認用。[1] 11面 ・ [2] 12面 ・ [3] 13面、R キーで同じ面をやり直す。
## 始まると、まず 20 秒かけて、専用の地形で自動で調べる（自機の位置には当たっても壊れない的を置き、
## 画面の紫は撃たない）:
## ・速さ: 自機の 1.3 倍で動く
## ・追跡: 2台とも、壁を回りこんで的の近くまで来る（4マスまで。体当たりはしない）
## ・挟み撃ち: 同じ側から出発した2台が、壁の上と下に分かれて回りこむ
## ・まわりを回る: 的の近くに着いたあとは、離れて追いかけ直したり止まったりせず、的のまわりを回り続ける
## ・回避率: 画面の外で、まっすぐ飛んでくる弾を、データの率（50%）でよける
## 調べ終わったら、11面を本物の自機で遊べるようにする。

enum Check { WAITING, OK, NG }

## まん中に大きな壁がある地形。的（P）は左、紫2台は右上から出発する。上を回るほうが近い。
const STAGE_LINES: PackedStringArray = [
	"##########################",
	"#........................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"#.......##########.......#",
	"#.......##########.......#",
	"#.P.....##########.......#",
	"#.......##########.......#",
	"#.......##########.......#",
	"#.......##########.......#",
	"#........................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"##########################",
]
const PURPLE_SCENE: PackedScene = preload("res://scenes/enemy_purple.tscn")
const PURPLE_STATS: TankStats = preload("res://data/enemy_purple_stats.tres")
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
const HUNTER_SCRIPT: Script = preload("res://scripts/enemy_hunter.gd")
const PURPLE_CELLS: Array[Vector2i] = [Vector2i(22, 3), Vector2i(23, 4)]
## まん中の壁のまん中（px）。ここを横切るときに、壁の上を通ったか下を通ったかを見る。
const WALL_MIDDLE: Vector2 = Vector2(13.0 * 32.0, 9.0 * 32.0)
const PLAY_STAGES: Dictionary[Key, int] = {KEY_1: 11, KEY_2: 12, KEY_3: 13}
const CHECK_SECONDS: float = 20.0
## 仕様書の値: 紫は自機の 1.3 倍の速さ。測った倍率がこの幅以内なら OK。
const EXPECTED_SPEED_RATIO: float = 1.3
const SPEED_TOLERANCE: float = 0.02
## 「近くまで来た」とみなす距離（マス。approach_distance_tiles に余裕を足す）と、
## 「体当たりしない」とみなす、いちばん近づいたときの距離（マス）。
const NEAR_TILES: float = 5.5
const TOO_CLOSE_TILES: float = 2.0
## まわりを回る: 近くに着いたあと、的からこのマス数より離れなければ「離れていない」とみなす
## （approach_distance_tiles の 4 マスに、追いかけ直す 2 マスを足した距離）。
const ORBIT_MAX_TILES: float = 6.0
## 1フレームに動いた距離がこれ（px）より小さければ「止まっている」と数える。
const ORBIT_STILL_DISTANCE: float = 0.5
## 近くに着いたあと、止まっていたフレームの割合がこれ以下なら OK（折り返すときの一瞬は止まる）。
const ORBIT_MAX_STILL_RATIO: float = 0.15
## 近くに着いたあと、このフレーム数より長く見ていなければ、調べられなかったとして NG にする。
const ORBIT_MIN_FRAMES: int = 180
## 回避率: 1回に並べる紫の数、くり返す回数、1回の長さ（秒）、合格の範囲（データの率 50% のまわり）。
const DODGE_PROBES: int = 20
const DODGE_ROUNDS: int = 3
const DODGE_ROUND_SECONDS: float = 2.6
const DODGE_MIN_RATIO: float = 0.25
const DODGE_MAX_RATIO: float = 0.75
const DODGE_ORIGIN: Vector2 = Vector2(600.0, 5000.0)
const DODGE_SPACING: float = 90.0
const DODGE_BULLET_OFFSET: Vector2 = Vector2(-260.0, 0.0)
const DODGE_BULLET_SPREAD: float = 10.0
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


## 巡回で動かない紫（回避率を測るため、弾をよけるときだけ動く）。
class StillHunter:
	extends EnemyHunter

	func _patrol_step(_delta: float) -> void:
		pass


var _world: World = null
var _label: RichTextLabel = null
var _stage_number: int = 11
var _checking: bool = false
var _time: float = 0.0
var _dummy: DummyTarget = null
var _purples: Array[Enemy] = []
var _max_speed: float = 0.0
var _min_tiles: Array[float] = [INF, INF]
## 紫ごとの、壁を回りこんだ側（"上" か "下"。まだ横切っていなければ ""）。
var _sides: Array[String] = ["", ""]
## 紫ごとの、的の近くに着いたあとの記録: 見たフレーム数、止まっていたフレーム数、いちばん離れた距離（マス）。
var _orbit_frames: Array[int] = [0, 0]
var _orbit_still: Array[int] = [0, 0]
var _orbit_max_tiles: Array[float] = [0.0, 0.0]
var _last_positions: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]
var _probe_root: Node2D = null
var _dodge_round: int = 0
var _dodge_time: float = 0.0
var _dodge_probes: Array[Enemy] = []
var _dodge_survived: int = 0
var _speed_check: Check = Check.WAITING
var _chase_check: Check = Check.WAITING
var _pincer_check: Check = Check.WAITING
var _dodge_check: Check = Check.WAITING
var _orbit_check: Check = Check.WAITING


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
	_start_dodge_round()
	_start_check()


func _process(_delta: float) -> void:
	if _world == null:
		return
	var head: String = "自動確認中 %.0f / %.0f 秒（自機の位置は壊れない的。画面の紫は撃たない）" % [
			_time, CHECK_SECONDS]
	if not _checking:
		head = "STAGE %d  自機 %s  残りの敵 %d" % [_stage_number,
				"生存" if is_instance_valid(_world.player) else "撃破", _world.enemies_left]
	_label.text = ("%s ・ [1] 11面 ・ [2] 12面 ・ [3] 13面 ・ [R] やり直し\n"
			+ "速さ %s（%s） 追跡 %s（%s） 挟み撃ち %s（%s） 回る %s（%s） 回避率 %s（%s）") % [
			head, CHECK_BBCODE[_speed_check], _speed_text(), CHECK_BBCODE[_chase_check], _chase_text(),
			CHECK_BBCODE[_pincer_check], _pincer_text(), CHECK_BBCODE[_orbit_check], _orbit_text(),
			CHECK_BBCODE[_dodge_check], _dodge_text()]


func _physics_process(delta: float) -> void:
	if _dodge_check == Check.WAITING:
		_dodge_time += delta
		if _dodge_time >= DODGE_ROUND_SECONDS:
			_finish_dodge_round()
	if not _checking:
		return
	_time += delta
	for index: int in _purples.size():
		var purple: Enemy = _purples[index]
		if not is_instance_valid(purple) or purple.is_queued_for_deletion():
			continue
		_max_speed = maxf(_max_speed, purple.velocity.length())
		var tiles: float = purple.global_position.distance_to(_dummy.global_position) 				/ float(Constants.TILE_SIZE)
		_min_tiles[index] = minf(_min_tiles[index], tiles)
		# 的の近く（approach_distance_tiles マス）に1回着いたあとは、ずっと記録する。
		if _orbit_frames[index] > 0 or tiles <= PURPLE_STATS.approach_distance_tiles:
			_orbit_frames[index] += 1
			_orbit_max_tiles[index] = maxf(_orbit_max_tiles[index], tiles)
			if purple.global_position.distance_to(_last_positions[index]) < ORBIT_STILL_DISTANCE:
				_orbit_still[index] += 1
		_last_positions[index] = purple.global_position
		if _sides[index].is_empty() and purple.global_position.x < WALL_MIDDLE.x:
			_sides[index] = "上" if purple.global_position.y < WALL_MIDDLE.y else "下"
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


## 専用の地形で、的と紫2台を置いて自動確認を始める。
func _start_check() -> void:
	_build_world(StageLoader.parse("\n".join(STAGE_LINES), "test_enemy_purple"))
	_checking = true
	# 戦車の見た目と当たり判定はそのまま使い、スクリプトだけ「壊れない的」に差しかえる。
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(DummyTarget)
	_dummy = node as DummyTarget
	_dummy.stats = PLAYER_STATS
	_dummy.position = _world.player.position
	_world.player.queue_free()
	_world.add_child(_dummy)
	_purples.clear()
	for cell: Vector2i in PURPLE_CELLS:
		var purple: Enemy = PURPLE_SCENE.instantiate() as Enemy
		purple.position = StageData.cell_to_position(cell)
		purple.target = _dummy
		purple.nav = _world.nav
		_world.add_child(purple)
		# 撃ち合いで紫がやられると調べられないので、調べている間は撃たせない。
		purple.hold_fire(CHECK_SECONDS + 1.0)
		_purples.append(purple)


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


## 回避率を測る1回ぶん。動かない紫を並べ、1台に1発ずつ、まっすぐ当たる弾を撃ちこむ。
func _start_dodge_round() -> void:
	_dodge_time = 0.0
	_dodge_probes.clear()
	for i: int in DODGE_PROBES:
		var node: Node = TANK_SCENE.instantiate()
		node.set_script(StillHunter)
		var enemy: Enemy = node as Enemy
		enemy.stats = PURPLE_STATS
		enemy.position = DODGE_ORIGIN + Vector2(0.0, DODGE_SPACING * float(i))
		_probe_root.add_child(enemy)
		_dodge_probes.append(enemy)
		var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
		bullet.setup(enemy.position + DODGE_BULLET_OFFSET
				+ Vector2(0.0, randf_range(-DODGE_BULLET_SPREAD, DODGE_BULLET_SPREAD)), Vector2.RIGHT)
		_probe_root.add_child(bullet)


func _finish_dodge_round() -> void:
	for enemy: Enemy in _dodge_probes:
		if is_instance_valid(enemy) and not enemy.is_queued_for_deletion():
			_dodge_survived += 1
	for child: Node in _probe_root.get_children():
		child.queue_free()
	_dodge_round += 1
	if _dodge_round < DODGE_ROUNDS:
		_start_dodge_round()
		return
	var ratio: float = float(_dodge_survived) / float(DODGE_PROBES * DODGE_ROUNDS)
	_dodge_check = Check.OK if ratio >= DODGE_MIN_RATIO and ratio <= DODGE_MAX_RATIO else Check.NG


func _speed_text() -> String:
	return "自機の %.2f 倍" % (_max_speed / PLAYER_STATS.move_speed)


func _chase_text() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for tiles: float in _min_tiles:
		parts.append("%.1f" % tiles if tiles < INF else "-")
	return "最短 %s マス" % "・".join(parts)


func _pincer_text() -> String:
	return "・".join(PackedStringArray([
			_sides[0] if not _sides[0].is_empty() else "-", _sides[1] if not _sides[1].is_empty() else "-"]))


func _orbit_text() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for index: int in _orbit_frames.size():
		parts.append("最大 %.1f マス・止まり %.0f%%" % [_orbit_max_tiles[index],
				float(_orbit_still[index]) * 100.0 / float(maxi(_orbit_frames[index], 1))])
	return " / ".join(parts)


func _dodge_text() -> String:
	var total: int = DODGE_PROBES * maxi(_dodge_round, 1)
	return "%d/%d = %.0f%%・データ %.0f%%" % [_dodge_survived, total,
			float(_dodge_survived) * 100.0 / float(total), PURPLE_STATS.dodge_rate * 100.0]


func _finish_checks() -> void:
	_speed_check = Check.OK if absf(_max_speed / PLAYER_STATS.move_speed
			- EXPECTED_SPEED_RATIO) <= SPEED_TOLERANCE else Check.NG
	var chase_ok: bool = true
	for tiles: float in _min_tiles:
		if tiles > NEAR_TILES or tiles < TOO_CLOSE_TILES:
			chase_ok = false
	_chase_check = Check.OK if chase_ok else Check.NG
	_pincer_check = Check.OK if (not _sides[0].is_empty() and not _sides[1].is_empty()
			and _sides[0] != _sides[1]) else Check.NG
	var orbit_ok: bool = true
	for index: int in _orbit_frames.size():
		if _orbit_frames[index] < ORBIT_MIN_FRAMES or _orbit_max_tiles[index] > ORBIT_MAX_TILES 				or float(_orbit_still[index]) > float(_orbit_frames[index]) * ORBIT_MAX_STILL_RATIO:
			orbit_ok = false
	_orbit_check = Check.OK if orbit_ok else Check.NG
	print("紫の確認: 速さ %s（%s） / 追跡 %s（%s） / 挟み撃ち %s（%s） / まわりを回る %s（%s） / 回避率 %s（%s）" % [
			CHECK_PLAIN[_speed_check], _speed_text(), CHECK_PLAIN[_chase_check], _chase_text(),
			CHECK_PLAIN[_pincer_check], _pincer_text(), CHECK_PLAIN[_orbit_check], _orbit_text(),
			CHECK_PLAIN[_dodge_check], _dodge_text()])
	_start_play(11)
