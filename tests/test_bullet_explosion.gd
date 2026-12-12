extends Node2D
## 弾が反射しなくなって壁に当たったときの小爆発エフェクトの確認用。
## 上の2段では自動で弾を撃ち続け、次の3つをシグナルで確かめて OK / NG を出す:
## ・反射0回の高速弾は、最初の壁で小爆発を出して消える
## ・反射1回の通常弾は、1回目の壁では小爆発を出さずに跳ね返り、2回目の壁で小爆発を出す
## ・出た小爆発エフェクトは、再生時間が終わると自動で消える
## 下の部屋には自機を置いてあり、左クリックで自由に撃って確かめられる（R キーでやり直し）。

enum Check { WAITING, OK, NG }

const BLUE_STATS: TankStats = preload("res://data/enemy_blue_stats.tres")
const STAGE_LINES: PackedStringArray = [
	"##########################",
	"#........................#",
	"#........................#",
	"##########################",
	"#........................#",
	"#........................#",
	"#........................#",
	"##########################",
	"#........................#",
	"#........................#",
	"#..........##....~~......#",
	"#...P......##....~~......#",
	"#........................#",
	"#................##......#",
	"#................##......#",
	"#........................#",
	"#........................#",
	"##########################",
]

const LANE_ZERO_CELL: Vector2i = Vector2i(18, 2)
const LANE_ONE_CELL: Vector2i = Vector2i(17, 5)
const LANE_ONE_DIRECTION: Vector2 = Vector2(1.0, -0.6)
const LANE_SPLIT_Y: float = 112.0
const DEMO_MAX_Y: float = 240.0
const FIRE_INTERVAL: float = 2.4
const CLEANUP_EXTRA_WAIT: float = 0.25

const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.65)
const PANEL_HEIGHT: float = 44.0
const PANEL_PADDING_Y: float = 2.0
const TEXT_MARGIN: float = 8.0
const HUD_LAYER: int = 10
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _world: World = null
var _label: RichTextLabel = null
var _fire_timer: float = 0.0
var _checks_started: bool = false
var _printed_result: bool = false
var _probe_one: Bullet = null
var _probe_one_bounced: bool = false
var _lane_one_explosions: int = 0
var _zero_bounce_check: Check = Check.WAITING
var _one_bounce_check: Check = Check.WAITING
var _cleanup_check: Check = Check.WAITING


func _ready() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = HUD_LAYER
	add_child(hud)
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), PANEL_HEIGHT)
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.position = Vector2(TEXT_MARGIN, PANEL_PADDING_Y)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, PANEL_PADDING_Y * 2.0)
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)
	_start()


func _process(_delta: float) -> void:
	var active_count: int = get_tree().get_nodes_in_group(BulletExplosion.GROUP).size()
	_label.text = ("弾の壁消滅エフェクト確認  表示中の小爆発 %d   [左クリック] 自機で発射  [R] やり直し\n"
			+ "反射0回で壁爆発 %s   1回跳ね返って2回目で壁爆発 %s   自動消滅 %s") % [
			active_count,
			CHECK_BBCODE[_zero_bounce_check],
			CHECK_BBCODE[_one_bounce_check],
			CHECK_BBCODE[_cleanup_check]]


func _physics_process(delta: float) -> void:
	if _world == null:
		return
	if _probe_one != null and is_instance_valid(_probe_one) and not _probe_one_bounced:
		# 上向きに撃った弾が天井で跳ね返って下向きに変わった瞬間、まだ爆発していないことを確かめる。
		if _probe_one.direction.y > 0.0:
			_probe_one_bounced = true
			if _lane_one_explosions > 0:
				_one_bounce_check = Check.NG
				_try_print_result()

	_fire_timer -= delta
	if _fire_timer <= 0.0:
		_fire_timer = FIRE_INTERVAL
		var zero_bullet: Bullet = _spawn_test_bullet(
				StageData.cell_to_position(LANE_ZERO_CELL), Vector2.RIGHT,
				BLUE_STATS.max_bounces, BLUE_STATS.bullet_speed)
		var one_bullet: Bullet = _spawn_test_bullet(
				StageData.cell_to_position(LANE_ONE_CELL), LANE_ONE_DIRECTION,
				Bullet.MAX_BOUNCES, Bullet.SPEED)
		if not _checks_started:
			_checks_started = true
			_probe_one = one_bullet
			zero_bullet.tree_exited.connect(_on_probe_zero_exited)
			one_bullet.tree_exited.connect(_on_probe_one_exited)


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo \
			and key_event.physical_keycode == KEY_R:
		_start()


func _start() -> void:
	var data: StageData = StageLoader.parse("\n".join(STAGE_LINES), "test_bullet_explosion")
	if data == null:
		return
	if _world != null:
		var old_world: World = _world
		_world = null
		remove_child(old_world)
		old_world.queue_free()
	if not _printed_result:
		_checks_started = false
		_probe_one = null
		_probe_one_bounced = false
		_lane_one_explosions = 0
		_zero_bounce_check = Check.WAITING
		_one_bounce_check = Check.WAITING
		_cleanup_check = Check.WAITING
	_world = World.new()
	_world.child_entered_tree.connect(_on_world_child_entered)
	add_child(_world)
	_world.build(data)
	_fire_timer = 0.0


func _spawn_test_bullet(start_pos: Vector2, shoot_dir: Vector2,
		max_bounces: int, bullet_speed: float) -> Bullet:
	var bullet: Bullet = Tank.BULLET_SCENE.instantiate() as Bullet
	bullet.setup(start_pos, shoot_dir, max_bounces, bullet_speed)
	_world.add_child(bullet)
	return bullet


func _on_world_child_entered(node: Node) -> void:
	var effect: BulletExplosion = node as BulletExplosion
	if effect != null and effect.position.y >= LANE_SPLIT_Y and effect.position.y < DEMO_MAX_Y:
		_lane_one_explosions += 1


func _on_probe_zero_exited() -> void:
	if _world == null or not is_inside_tree():
		return
	var effect: BulletExplosion = _find_explosion_in_band(0.0, LANE_SPLIT_Y)
	_zero_bounce_check = Check.OK if effect != null else Check.NG
	if effect == null:
		_cleanup_check = Check.NG
		_try_print_result()
		return
	await get_tree().create_timer(effect.duration + CLEANUP_EXTRA_WAIT, true, true).timeout
	if not is_inside_tree():
		return
	_cleanup_check = Check.OK if not is_instance_valid(effect) else Check.NG
	_try_print_result()


func _on_probe_one_exited() -> void:
	if _world == null or not is_inside_tree() or _one_bounce_check == Check.NG:
		return
	_one_bounce_check = (Check.OK
			if _probe_one_bounced and _lane_one_explosions == 1 else Check.NG)
	_try_print_result()


func _find_explosion_in_band(min_y: float, max_y: float) -> BulletExplosion:
	for node: Node in get_tree().get_nodes_in_group(BulletExplosion.GROUP):
		var effect: BulletExplosion = node as BulletExplosion
		if effect != null and not effect.is_queued_for_deletion() \
				and effect.global_position.y >= min_y and effect.global_position.y < max_y:
			return effect
	return null


func _try_print_result() -> void:
	if _printed_result or _zero_bounce_check == Check.WAITING \
			or _one_bounce_check == Check.WAITING or _cleanup_check == Check.WAITING:
		return
	_printed_result = true
	print("弾の壁消滅エフェクト確認: 反射0回 %s / 反射1回 %s / 自動消滅 %s" % [
			CHECK_PLAIN[_zero_bounce_check],
			CHECK_PLAIN[_one_bounce_check],
			CHECK_PLAIN[_cleanup_check]])
