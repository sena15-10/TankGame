extends Node2D
## 黄緑（スナイパー）の確認用。[1] 9面 ・ [2] 10面 ・ [3] 17面、R キーで同じ面をやり直す。
## 始まると、まず 25 秒かけて、専用の地形で自動で調べる（自機の位置には当たっても壊れない的を置く）:
## ・性能: 動かない・同時に3発まで・弾は 5.0 マス/秒で、壁で2回跳ね返り、3回目の壁で消える
## ・壁の向こうの的に、2回跳ね返る弾を当てる（1回の跳ね返りでは届かない配置）
## 調べ終わったら、9面を本物の自機で遊べるようにする。

enum Check { WAITING, OK, NG }

## 的（P）を壁の左の部屋に置いた地形。右の黄緑からは、上の壁と下の壁で2回跳ね返したときだけ、
## 壁の下のすき間を通って的に届く。いちばん下の細い通路は、弾の速さと跳ね返りを測る場所。
const STAGE_LINES: PackedStringArray = [
	"##########################",
	"#.....#..................#",
	"#.....#..................#",
	"#.P...#..................#",
	"#.....#..................#",
	"#.....#..................#",
	"#.....#..................#",
	"#.....#..................#",
	"#.....#..................#",
	"#.....#..................#",
	"#.....#..................#",
	"#.....#..................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"##########################",
	"#........................#",
	"##########################",
]
const LIME_SCENE: PackedScene = preload("res://scenes/enemy_lime.tscn")
const LIME_STATS: TankStats = preload("res://data/enemy_lime_stats.tres")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const LIME_CELL: Vector2i = Vector2i(16, 10)
## 弾を測る通路の、弾を出すマス。ここから右へ撃つ。
const BULLET_TEST_CELL: Vector2i = Vector2i(2, 16)
const PLAY_STAGES: Dictionary[Key, int] = {KEY_1: 9, KEY_2: 10, KEY_3: 17}
const CHECK_SECONDS: float = 25.0
## 仕様書の値: 反射弾は 5.0 マス/秒、跳ね返り2回、同時に3発。
const EXPECTED_SPEED_TILES: float = 5.0
const EXPECTED_BOUNCES: int = 2
const EXPECTED_MAX_BULLETS: int = 3
## 測った速さが、この幅（マス/秒）以内なら合っているとみなす。
const SPEED_TOLERANCE_TILES: float = 0.05
## 弾が消えた場所が、的からこの距離（px）以内なら「的に当たった」とみなす。
const HIT_DISTANCE: float = 26.0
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


var _world: World = null
var _label: RichTextLabel = null
var _stage_number: int = 9
var _checking: bool = false
var _time: float = 0.0
var _dummy: DummyTarget = null
var _lime: Enemy = null
var _lime_start: Vector2 = Vector2.ZERO
var _lime_moved: bool = false
var _max_live_bullets: int = 0
## 黄緑が撃った弾ごとの、いままでに跳ね返った回数（弾のインスタンスID → 回数）。
var _bounces_used: Dictionary[int, int] = {}
## 的に当たった弾の数（跳ね返った回数 → 当たった数）。
var _hits_by_bounces: Dictionary[int, int] = {0: 0, 1: 0, 2: 0}
var _test_bullet: Bullet = null
var _test_bullet_last: Vector2 = Vector2.ZERO
var _test_bullet_direction: Vector2 = Vector2.RIGHT
var _test_bullet_bounces: int = 0
var _test_bullet_speed_tiles: float = 0.0
var _test_bullet_gone: bool = false
var _spec_check: Check = Check.WAITING
var _hit_check: Check = Check.WAITING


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
	_start_check()


func _process(_delta: float) -> void:
	if _world == null:
		return
	var head: String = "自動確認中 %.0f / %.0f 秒（自機の位置は壊れない的）" % [_time, CHECK_SECONDS]
	if not _checking:
		head = "STAGE %d  自機 %s  残りの敵 %d" % [_stage_number,
				"生存" if is_instance_valid(_world.player) else "撃破", _world.enemies_left]
	_label.text = ("%s ・ [1] 9面 ・ [2] 10面 ・ [3] 17面 ・ [R] やり直し\n"
			+ "性能 %s（%s）   2回跳ね返して当てる %s（%s）") % [
			head, CHECK_BBCODE[_spec_check], _spec_text(), CHECK_BBCODE[_hit_check], _hit_text()]


func _physics_process(delta: float) -> void:
	if not _checking:
		return
	_time += delta
	_watch_test_bullet(delta)
	if is_instance_valid(_lime):
		if _lime.global_position.distance_to(_lime_start) > 0.01:
			_lime_moved = true
		_max_live_bullets = maxi(_max_live_bullets, _lime.get("_live_bullets") as int)
	for child: Node in _world.get_children():
		var bullet: Bullet = child as Bullet
		if bullet != null and bullet != _test_bullet and _bounces_used.has(bullet.get_instance_id()):
			_bounces_used[bullet.get_instance_id()] = \
					LIME_STATS.max_bounces - (bullet.get("_bounces_left") as int)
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


## 専用の地形で、的と黄緑1台を置いて自動確認を始める。
func _start_check() -> void:
	_build_world(StageLoader.parse("\n".join(STAGE_LINES), "test_enemy_lime"))
	_checking = true
	# 戦車の見た目と当たり判定はそのまま使い、スクリプトだけ「壊れない的」に差しかえる。
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(DummyTarget)
	_dummy = node as DummyTarget
	_dummy.stats = PLAYER_STATS
	_dummy.position = _world.player.position
	_world.player.queue_free()
	_world.add_child(_dummy)
	_lime = LIME_SCENE.instantiate() as Enemy
	_lime.position = StageData.cell_to_position(LIME_CELL)
	_lime.target = _dummy
	_lime_start = _lime.position
	_world.child_entered_tree.connect(_on_world_child_entered)
	_world.add_child(_lime)
	# 弾の速さと跳ね返りを測る弾。黄緑と同じ速さ・跳ね返り回数で、下の通路を右へ撃つ。
	_test_bullet = BULLET_SCENE.instantiate() as Bullet
	_test_bullet.setup(StageData.cell_to_position(BULLET_TEST_CELL), Vector2.RIGHT,
			LIME_STATS.max_bounces, LIME_STATS.bullet_speed)
	_test_bullet_last = _test_bullet.position
	_world.add_child(_test_bullet)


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


## 黄緑が撃った弾を覚え、消えたときに、的のそばで消えたか（当たったか）を見る。
func _on_world_child_entered(node: Node) -> void:
	var bullet: Bullet = node as Bullet
	if bullet == null or bullet == _test_bullet or not _checking or _test_bullet == null:
		return
	_bounces_used[bullet.get_instance_id()] = 0
	bullet.tree_exiting.connect(_on_lime_bullet_exiting.bind(bullet))


func _on_lime_bullet_exiting(bullet: Bullet) -> void:
	if not _checking or not is_instance_valid(_dummy):
		return
	if bullet.global_position.distance_to(_dummy.global_position) <= HIT_DISTANCE:
		_hits_by_bounces[_bounces_used.get(bullet.get_instance_id(), 0)] += 1


## 測る弾の、速さと、向きが変わった（跳ね返った）回数を記録する。
func _watch_test_bullet(delta: float) -> void:
	if _test_bullet_gone:
		return
	if not is_instance_valid(_test_bullet) or _test_bullet.is_queued_for_deletion():
		_test_bullet_gone = true
		return
	if _test_bullet.direction.dot(_test_bullet_direction) < 0.0:
		_test_bullet_bounces += 1
		_test_bullet_direction = _test_bullet.direction
	elif _test_bullet_bounces == 0:
		# 跳ね返るフレームは進む距離が半端になるので、最初のまっすぐ飛んでいる間だけ測る。
		var moved: float = _test_bullet.position.distance_to(_test_bullet_last)
		if moved > 0.0:
			_test_bullet_speed_tiles = moved / delta / float(Constants.TILE_SIZE)
	_test_bullet_last = _test_bullet.position


func _spec_text() -> String:
	return "動かない %s・同時 %d 発・弾 %.2f マス/秒・跳ね返り %d 回で%s" % [
			"×" if _lime_moved else "○", _max_live_bullets, _test_bullet_speed_tiles,
			_test_bullet_bounces, "消えた" if _test_bullet_gone else "まだ飛んでいる"]


func _hit_text() -> String:
	return "当たった数 0回 %d・1回 %d・2回 %d" % [
			_hits_by_bounces[0], _hits_by_bounces[1], _hits_by_bounces[2]]


func _finish_checks() -> void:
	var spec_ok: bool = (not _lime_moved and LIME_STATS.move_speed <= 0.0
			and _max_live_bullets == EXPECTED_MAX_BULLETS
			and LIME_STATS.max_bullets == EXPECTED_MAX_BULLETS
			and absf(_test_bullet_speed_tiles - EXPECTED_SPEED_TILES) <= SPEED_TOLERANCE_TILES
			and _test_bullet_bounces == EXPECTED_BOUNCES and _test_bullet_gone)
	_spec_check = Check.OK if spec_ok else Check.NG
	_hit_check = Check.OK if _hits_by_bounces[2] >= 1 else Check.NG
	print("黄緑の確認: 性能 %s（%s） / 2回跳ね返して当てる %s（%s）" % [
			CHECK_PLAIN[_spec_check], _spec_text(), CHECK_PLAIN[_hit_check], _hit_text()])
	_start_play(9)
