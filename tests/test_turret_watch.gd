extends Node2D
## 砲台の見張りの確認用: 4面（茶2・灰3）で撃ち合える。R キーでやり直す。
## 始まってすぐ、画面の外に置いた戦車で、次のことを自動で調べて OK / NG を出す:
## ・灰は、当たる線がない間、でたらめな角度へ砲台を回し、着いたら少し止まる
## ・茶は、当たる線がない間、進む向きの左右60度の範囲で砲台を振る
## ・見張りをしていても、壁の向こうの相手を跳ね返りの弾で撃って当てる

enum Check { WAITING, OK, NG }

const STAGE_NUMBER: int = 4
const GRAY_SCENE: PackedScene = preload("res://scenes/enemy_gray.tscn")
const BROWN_SCENE: PackedScene = preload("res://scenes/enemy_brown.tscn")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
## 画面の外の、確認に使う場所（本編の戦車や弾とぶつからないように離す）。
const GRAY_WATCH_POSITION: Vector2 = Vector2(400.0, 2000.0)
const BROWN_WATCH_POSITION: Vector2 = Vector2(400.0, 2400.0)
const RICOCHET_ORIGIN: Vector2 = Vector2(400.0, 3000.0)
## 見張りを見る時間と、跳ね返りで当てるのを待つ時間（秒）。
const WATCH_SECONDS: float = 5.0
const RICOCHET_SECONDS: float = 8.0
## 灰の砲台が、合わせてこの角度（度）以上回り、止まる時間もあれば OK。
const GRAY_TURN_MIN_DEG: float = 120.0
const GRAY_PAUSE_MIN_SECONDS: float = 0.3
## 茶の砲台が、進む向きから左右に振れた幅（度）がこれ以上で、はみ出しがこれ以内なら OK。
const BROWN_SWING_MIN_DEG: float = 90.0
const BROWN_LIMIT_MARGIN_DEG: float = 5.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]


## 弾が当たっても壊れない的。跳ね返った弾が当たった回数を数える。
class DummyTarget:
	extends Tank

	var ricochet_hits: int = 0

	func _ready() -> void:
		super()
		collision_layer = Constants.LAYER_PLAYER
		collision_mask = 0

	func take_hit() -> void:
		pass


var _world: World = null
var _label: RichTextLabel = null
var _gray_check: Check = Check.WAITING
var _brown_check: Check = Check.WAITING
var _ricochet_check: Check = Check.WAITING
var _gray: Enemy = null
var _brown: Enemy = null
var _gray_last_angle: float = 0.0
var _gray_turned_deg: float = 0.0
var _gray_pause_seconds: float = 0.0
var _brown_min_offset_deg: float = INF
var _brown_max_offset_deg: float = -INF
var _dummy: DummyTarget = null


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
	_start_stage()
	_start_watch_checks()
	_start_ricochet_check()


func _process(_delta: float) -> void:
	if _world == null:
		return
	var player_text: String = "生存" if is_instance_valid(_world.player) else "撃破"
	_label.text = ("見張りの確認（STAGE %d）  自機 %s  敵 %d   WASD 移動 ・ 左クリック 発射 ・ [R] やり直し\n"
			+ "灰はでたらめな角度へ回して止まる %s   茶は進む向きの左右60度を振る %s（%s）   跳ね返りで当てる %s") % [
			STAGE_NUMBER, player_text, _world.enemies_left, CHECK_BBCODE[_gray_check],
			CHECK_BBCODE[_brown_check], _brown_range_text(), CHECK_BBCODE[_ricochet_check]]


func _physics_process(delta: float) -> void:
	if _gray_check == Check.WAITING and is_instance_valid(_gray):
		var angle: float = _turret_angle(_gray)
		var step: float = absf(angle_difference(_gray_last_angle, angle))
		_gray_turned_deg += rad_to_deg(step)
		if step < 0.0001:
			_gray_pause_seconds += delta
		_gray_last_angle = angle
	if _brown_check == Check.WAITING and is_instance_valid(_brown) and _brown.velocity.length() > 1.0:
		var offset: float = rad_to_deg(angle_difference(_brown.velocity.angle(), _turret_angle(_brown)))
		_brown_min_offset_deg = minf(_brown_min_offset_deg, offset)
		_brown_max_offset_deg = maxf(_brown_max_offset_deg, offset)


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo \
			and key_event.physical_keycode == KEY_R:
		_start_stage()


func _start_stage() -> void:
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(STAGE_NUMBER))
	if data == null:
		return
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_world = World.new()
	add_child(_world)
	_world.build(data)


## 相手のいない灰と茶を置き、しばらく砲台の動きを記録する。
func _start_watch_checks() -> void:
	var root: Node2D = Node2D.new()
	add_child(root)
	_gray = _make_enemy(root, GRAY_SCENE, GRAY_WATCH_POSITION, null)
	_brown = _make_enemy(root, BROWN_SCENE, BROWN_WATCH_POSITION, null)
	await get_tree().physics_frame
	_gray_last_angle = _turret_angle(_gray)
	await get_tree().create_timer(WATCH_SECONDS, true, true).timeout
	_gray_check = Check.OK if (_gray_turned_deg >= GRAY_TURN_MIN_DEG
			and _gray_pause_seconds >= GRAY_PAUSE_MIN_SECONDS) else Check.NG
	var limit: float = _brown.stats.watch_sweep_deg + BROWN_LIMIT_MARGIN_DEG
	_brown_check = Check.OK if (_brown_max_offset_deg - _brown_min_offset_deg >= BROWN_SWING_MIN_DEG
			and _brown_max_offset_deg <= limit and _brown_min_offset_deg >= -limit) else Check.NG
	_gray = null
	_brown = null
	root.queue_free()
	_print_result_if_done()


## 仕切りの壁をはさんで灰と的を置く。まっすぐの線はなく、上の壁で跳ね返る線だけがある。
func _start_ricochet_check() -> void:
	var root: Node2D = Node2D.new()
	add_child(root)
	var o: Vector2 = RICOCHET_ORIGIN
	var tile: float = float(Constants.TILE_SIZE)
	_make_wall(root, o + Vector2(6.0 * tile, -2.5 * tile), Vector2(14.0 * tile, tile))
	_make_wall(root, o + Vector2(6.0 * tile, 2.5 * tile), Vector2(14.0 * tile, tile))
	_make_wall(root, o + Vector2(-1.5 * tile, 0.0), Vector2(tile, 6.0 * tile))
	_make_wall(root, o + Vector2(13.5 * tile, 0.0), Vector2(tile, 6.0 * tile))
	# 仕切り: 下の壁からつながり、上には弾が通れるすき間を残す。
	_make_wall(root, o + Vector2(6.0 * tile, 0.75 * tile), Vector2(tile, 2.5 * tile))
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(DummyTarget)
	_dummy = node as DummyTarget
	_dummy.stats = PLAYER_STATS
	_dummy.position = o + Vector2(10.5 * tile, tile)
	root.add_child(_dummy)
	# 灰の弾は灰と同じ親（root）に入るので、入ったときから「消えるとき」を見張る。
	root.child_entered_tree.connect(_on_ricochet_child_entered)
	_make_enemy(root, GRAY_SCENE, o + Vector2(1.5 * tile, tile), _dummy)
	var time_left: float = RICOCHET_SECONDS
	while time_left > 0.0 and _dummy.ricochet_hits == 0:
		await get_tree().physics_frame
		time_left -= get_physics_process_delta_time()
	_ricochet_check = Check.OK if _dummy.ricochet_hits > 0 else Check.NG
	root.queue_free()
	_print_result_if_done()


func _on_ricochet_child_entered(node: Node) -> void:
	var bullet: Bullet = node as Bullet
	if bullet != null:
		bullet.tree_exiting.connect(_on_ricochet_bullet_exiting.bind(bullet))


## 跳ね返った（反射の残りが 0 の）弾が、的のそばで消えたら「跳ね返りで当てた」と数える。
func _on_ricochet_bullet_exiting(bullet: Bullet) -> void:
	if is_instance_valid(_dummy) and (bullet.get("_bounces_left") as int) == 0 \
			and bullet.global_position.distance_to(_dummy.global_position) < float(Constants.TILE_SIZE):
		_dummy.ricochet_hits += 1


func _make_enemy(parent: Node, scene: PackedScene, enemy_position: Vector2, target: Tank) -> Enemy:
	var enemy: Enemy = scene.instantiate() as Enemy
	enemy.position = enemy_position
	enemy.target = target
	parent.add_child(enemy)
	return enemy


## 当たり判定だけの壁（見えない場所に置くので、絵は付けない）を作る。
func _make_wall(parent: Node, wall_position: Vector2, wall_size: Vector2) -> void:
	var wall: StaticBody2D = StaticBody2D.new()
	wall.collision_layer = Constants.LAYER_WALL
	wall.collision_mask = 0
	wall.position = wall_position
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = wall_size
	var collision: CollisionShape2D = CollisionShape2D.new()
	collision.shape = shape
	wall.add_child(collision)
	parent.add_child(wall)


func _turret_angle(enemy: Enemy) -> float:
	return (enemy.get_node("Turret") as Node2D).global_rotation


func _brown_range_text() -> String:
	if _brown_min_offset_deg == INF:
		return "-"
	return "%.0f〜%.0f度" % [_brown_min_offset_deg, _brown_max_offset_deg]


func _print_result_if_done() -> void:
	if _gray_check == Check.WAITING or _brown_check == Check.WAITING or _ricochet_check == Check.WAITING:
		return
	print("見張りの確認: 灰 %s（回った角度 %.0f 度・止まった時間 %.1f 秒） / 茶 %s（%s） / 跳ね返りで当てる %s" % [
			CHECK_PLAIN[_gray_check], _gray_turned_deg, _gray_pause_seconds,
			CHECK_PLAIN[_brown_check], _brown_range_text(), CHECK_PLAIN[_ricochet_check]])
