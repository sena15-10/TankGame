extends Node2D
## 敵の動きの確認用。始まると、弾が当たっても壊れない「的」を自機の位置に置いて、自動で調べる:
## ・茶と青は止まらずに動き続け、動きながら撃つ
## ・茶は自機へ近づく（4マスまで。体当たりはしない）
## ・赤い壁の部屋に閉じこめた黄は、壁の手前に地雷を置いて下がり、撃って壊して出てくる
## 調べ終わったら（または R キーで）、本物の自機で遊べるようにやり直す。

enum Check { WAITING, OK, NG }

## 右の部屋（木の壁で囲み、入口だけ赤い壁）に黄を閉じこめる地形。
const STAGE_LINES: PackedStringArray = [
	"##########################",
	"#........................#",
	"#........................#",
	"#................#########",
	"#................#.......#",
	"#................#.......#",
	"#................#.......#",
	"#................~.......#",
	"#.P..............~.......#",
	"#................~.......#",
	"#................#.......#",
	"#................#.......#",
	"#................#.......#",
	"#................#########",
	"#........................#",
	"#........................#",
	"#........................#",
	"##########################",
]
const YELLOW_SCENE: PackedScene = preload("res://scenes/enemy_yellow.tscn")
const BROWN_SCENE: PackedScene = preload("res://scenes/enemy_brown.tscn")
const BLUE_SCENE: PackedScene = preload("res://scenes/enemy_blue.tscn")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const YELLOW_CELL: Vector2i = Vector2i(21, 8)
const BROWN_CELL: Vector2i = Vector2i(14, 15)
const BLUE_CELL: Vector2i = Vector2i(14, 2)
## 黄の部屋の左の壁の列（ここより左に出たら「部屋から出た」）。
const ROOM_WALL_COLUMN: int = 17
## 自動で調べる時間（秒）。黄が壁を壊して出てくるまでに、余裕をもってこれだけ待つ。
const CHECK_SECONDS: float = 25.0
## 「動き続けている」とみなす、動いていた時間の割合。
const MOVING_RATIO_MIN: float = 0.9
## 茶が近づいたとみなす距離（マス）。approach_distance_tiles に余裕を足したもの。
const BROWN_NEAR_TILES: float = 5.5
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]


## 弾が当たっても壊れない的。当たった回数だけ数える。
class DummyTarget:
	extends Tank

	var hit_count: int = 0

	func _ready() -> void:
		super()
		collision_layer = Constants.LAYER_PLAYER
		collision_mask = 0

	func take_hit() -> void:
		hit_count += 1


var _world: World = null
var _label: RichTextLabel = null
var _checking: bool = false
var _time: float = 0.0
var _dummy: DummyTarget = null
var _enemies: Dictionary[String, Enemy] = {}
var _moving_frames: Dictionary[String, int] = {}
var _alive_frames: Dictionary[String, int] = {}
var _moving_shots: Dictionary[String, int] = {}
var _last_bullets: Dictionary[String, int] = {}
var _walls_at_start: int = 0
var _brown_min_tiles: float = INF
var _wall_broken: bool = false
var _yellow_out: bool = false
var _move_check: Check = Check.WAITING
var _approach_check: Check = Check.WAITING
var _breach_check: Check = Check.WAITING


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
	_start(true)


func _process(_delta: float) -> void:
	if _world == null:
		return
	var head: String = ("自動確認中 %.0f / %.0f 秒（自機の位置は当たっても壊れない的。当たった回数 %d）" % [
			_time, CHECK_SECONDS, _dummy.hit_count]) if _checking else (
			"遊べます  自機 %s   WASD 移動 ・ 左クリック 発射 ・ 右クリック 地雷" % [
			"生存" if is_instance_valid(_world.player) else "撃破"])
	_label.text = "%s ・ [R] やり直し\n動きながら撃つ %s   茶が近づく %s（最短 %s マス）   黄が赤い壁を壊して出る %s" % [
			head, CHECK_BBCODE[_move_check], CHECK_BBCODE[_approach_check],
			"%.1f" % _brown_min_tiles if _brown_min_tiles < INF else "-", CHECK_BBCODE[_breach_check]]


func _physics_process(delta: float) -> void:
	if not _checking:
		return
	_time += delta
	for key: String in _enemies:
		var enemy: Enemy = _enemies[key]
		if not is_instance_valid(enemy):
			continue
		_alive_frames[key] += 1
		var moving: bool = enemy.velocity.length() > 1.0
		if moving:
			_moving_frames[key] += 1
		var bullets: int = enemy.get("_live_bullets") as int
		if bullets > _last_bullets[key] and moving:
			_moving_shots[key] += 1
		_last_bullets[key] = bullets
	var brown: Enemy = _enemies["茶"]
	if is_instance_valid(brown):
		_brown_min_tiles = minf(_brown_min_tiles,
				brown.global_position.distance_to(_dummy.global_position) / float(Constants.TILE_SIZE))
	var yellow: Enemy = _enemies["黄"]
	if _count_breakable_walls() < _walls_at_start:
		_wall_broken = true
	if is_instance_valid(yellow) and _wall_broken \
			and yellow.global_position.x < ROOM_WALL_COLUMN * Constants.TILE_SIZE:
		_yellow_out = true
	if _time >= CHECK_SECONDS:
		_finish_checks()


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo \
			and key_event.physical_keycode == KEY_R:
		_start(false)


## 面を作り直す。checking が true なら、自機の代わりに的を置いて自動で調べる。
func _start(checking: bool) -> void:
	var data: StageData = StageLoader.parse("\n".join(STAGE_LINES), "test_enemy_behavior")
	if data == null:
		return
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_world = World.new()
	add_child(_world)
	_world.build(data)
	_checking = checking
	var target: Tank = _world.player
	if checking:
		# 戦車の見た目と当たり判定はそのまま使い、スクリプトだけ「壊れない的」に差しかえる。
		var node: Node = TANK_SCENE.instantiate()
		node.set_script(DummyTarget)
		_dummy = node as DummyTarget
		_dummy.stats = PLAYER_STATS
		_dummy.position = _world.player.position
		_world.player.queue_free()
		_world.add_child(_dummy)
		target = _dummy
	_enemies = {
		"黄": _add_enemy(YELLOW_SCENE, YELLOW_CELL, target),
		"茶": _add_enemy(BROWN_SCENE, BROWN_CELL, target),
		"青": _add_enemy(BLUE_SCENE, BLUE_CELL, target),
	}
	for key: String in _enemies:
		_moving_frames[key] = 0
		_alive_frames[key] = 0
		_moving_shots[key] = 0
		_last_bullets[key] = 0
	_walls_at_start = _count_breakable_walls()


func _add_enemy(scene: PackedScene, cell: Vector2i, target: Tank) -> Enemy:
	var enemy: Enemy = scene.instantiate() as Enemy
	enemy.position = StageData.cell_to_position(cell)
	enemy.target = target
	enemy.nav = _world.nav
	_world.add_child(enemy)
	return enemy


func _count_breakable_walls() -> int:
	var count: int = 0
	for child: Node in _world.get_children():
		if child is BreakableWall and not child.is_queued_for_deletion():
			count += 1
	return count


func _finish_checks() -> void:
	var moving_ok: bool = true
	var details: PackedStringArray = PackedStringArray()
	for key: String in ["茶", "青"]:
		var ratio: float = float(_moving_frames[key]) / maxf(float(_alive_frames[key]), 1.0)
		details.append("%s 動いた割合 %.0f%%・動きながら撃った %d 発" % [key, ratio * 100.0, _moving_shots[key]])
		if ratio < MOVING_RATIO_MIN or _moving_shots[key] < 1:
			moving_ok = false
	_move_check = Check.OK if moving_ok else Check.NG
	_approach_check = Check.OK if _brown_min_tiles <= BROWN_NEAR_TILES else Check.NG
	_breach_check = Check.OK if _yellow_out else Check.NG
	print("敵の動きの確認: 動きながら撃つ %s（%s） / 茶が近づく %s（最短 %.1f マス） / 黄が赤い壁を壊して出る %s" % [
			CHECK_PLAIN[_move_check], "、".join(details), CHECK_PLAIN[_approach_check],
			_brown_min_tiles, CHECK_PLAIN[_breach_check]])
	_start(false)
