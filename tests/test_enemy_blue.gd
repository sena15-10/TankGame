extends Node2D
## 青の敵の確認用: 5面（青3台）で撃ち合える。R キーでやり直す。
## 始まってすぐ、画面の外に置いた青の戦車で、次のことを自動で調べて OK / NG を出す。
## ・1発撃たせて、弾の速さ（11.0 マス/秒）と、壁で反射せずに消えること（反射0回）
## ・壁の向こうにいる相手のほうへ、砲台を向けること

enum Check { WAITING, OK, NG }

const STAGE_NUMBER: int = 5
const BLUE_SCENE: PackedScene = preload("res://scenes/enemy_blue.tscn")
## 仕様書 5-2 の高速弾の速さ（マス/秒）と、6-1 の青の移動の倍率（自機を 1.0 とする）。
const EXPECTED_BULLET_TILES_PER_SEC: float = 11.0
const EXPECTED_MOVE_RATIO: float = 0.8
## 測った値と仕様の差が、この割合以内なら OK にする。
const TOLERANCE_RATIO: float = 0.03
## 測るための場所（画面の外。本編の戦車や弾とぶつからないように離す）。
const PROBE_POSITION: Vector2 = Vector2(100.0, 2000.0)
## 測るための壁までの距離（px）と、壁の大きさ（px）。
const PROBE_WALL_DISTANCE: float = 240.0
const PROBE_WALL_SIZE: Vector2 = Vector2(32.0, 96.0)
## 弾が消えた場所が、壁の手前からこの距離（px）以内なら「壁で消えた」とみなす。
const PROBE_WALL_MARGIN: float = 16.0
const PROBE_TIMEOUT: float = 3.0
## 「壁の向こうの相手へ砲台を向けるか」を調べる場所（画面の外）。左から、相手・壁・青の順に並べる。
const TRACK_POSITION: Vector2 = Vector2(800.0, 3200.0)
const TRACK_TARGET_OFFSET: Vector2 = Vector2(-400.0, 0.0)
const TRACK_WALL_OFFSET: Vector2 = Vector2(-200.0, 0.0)
## 青が巡回で動いても相手が見えないままになるように、壁は縦に長くする（px）。
const TRACK_WALL_SIZE: Vector2 = Vector2(32.0, 1000.0)
## 砲台が回り切るのを待つ時間（秒）。最初は真後ろを向いているが、180度 ÷ 120度/秒 = 1.5秒で回り切る。
const TRACK_WAIT: float = 2.5
## 砲台の向きと、相手のいる方向の差が、この角度（度）以内なら OK にする。
const TRACK_TOLERANCE_DEG: float = 5.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
## Check の順番（確認中・OK・NG）に合わせた、画面用と「出力」用の文字。
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _world: World = null
var _label: RichTextLabel = null
var _speed_check: Check = Check.WAITING
var _bounce_check: Check = Check.WAITING
var _move_check: Check = Check.WAITING
var _track_check: Check = Check.WAITING
var _measured_tiles_per_sec: float = 0.0
var _probe_root: Node2D = null
var _probe_bullet: Bullet = null
## 青が弾を撃ったか。弾が消えたあとの _probe_bullet は null と同じに見えるので、別に覚えておく。
var _probe_fired: bool = false
var _probe_last_position: Vector2 = Vector2.ZERO
var _probe_travel: float = 0.0
var _probe_time: float = 0.0
var _probe_time_left: float = 0.0
var _probe_bounced: bool = false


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
	_start_probe()
	_start_track_check()


func _process(_delta: float) -> void:
	if _world == null:
		return
	var player_text: String = "生存" if is_instance_valid(_world.player) else "撃破"
	_label.text = ("青の確認（STAGE %d）   自機 %s   敵 %d   WASD 移動 ・ 左クリック 発射 ・ [R] やり直し\n"
			+ "弾の速さ %.1f マス/秒 %s（測った値 %.1f）  反射せずに消える %s  移動は自機の %.1f 倍 %s"
			+ "  砲台は壁ごしでも自機を向く %s") % [
			STAGE_NUMBER, player_text, _world.enemies_left,
			EXPECTED_BULLET_TILES_PER_SEC, CHECK_BBCODE[_speed_check], _measured_tiles_per_sec,
			CHECK_BBCODE[_bounce_check], EXPECTED_MOVE_RATIO, CHECK_BBCODE[_move_check],
			CHECK_BBCODE[_track_check]]


func _physics_process(delta: float) -> void:
	if _probe_time_left <= 0.0:
		return
	_probe_time_left -= delta
	if not _probe_fired:
		# まだ撃っていない。時間切れなら、撃てなかったことになる。
		if _probe_time_left <= 0.0:
			_finish_probe()
		return
	if is_instance_valid(_probe_bullet) and not _probe_bullet.is_queued_for_deletion():
		# 弾が飛んでいる間、1フレームごとに進んだ長さと時間を足していく
		# （撃った直後の、まだ進んでいないフレームは時間に数えない）。
		var step: float = _probe_bullet.position.distance_to(_probe_last_position)
		if step > 0.0:
			_probe_travel += step
			_probe_time += delta
		_probe_last_position = _probe_bullet.position
		if _probe_bullet.direction.x < 0.0:
			_probe_bounced = true
		if _probe_time_left > 0.0:
			return
	_finish_probe()


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_R:
		_start_stage()


## 5面を読み込んで並べ直す。移動の速さは、並べた青と自機のデータを比べて確かめる。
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

	_move_check = Check.NG
	for enemy: Enemy in _world.get_enemies():
		if enemy.scene_file_path != BLUE_SCENE.resource_path:
			continue
		var ratio: float = enemy.stats.move_speed / _world.player.stats.move_speed
		if absf(ratio - EXPECTED_MOVE_RATIO) <= EXPECTED_MOVE_RATIO * TOLERANCE_RATIO:
			_move_check = Check.OK
		break


## 画面の外に、青の戦車と壁を1つずつ置き、壁へ向けて1発撃たせる。
func _start_probe() -> void:
	_probe_root = Node2D.new()
	add_child(_probe_root)
	_probe_root.child_entered_tree.connect(_on_probe_child_entered)

	_probe_root.add_child(_make_wall(
			PROBE_POSITION + Vector2(PROBE_WALL_DISTANCE, 0.0), PROBE_WALL_SIZE))

	var blue: Enemy = BLUE_SCENE.instantiate() as Enemy
	blue.position = PROBE_POSITION
	_probe_root.add_child(blue)
	# 自分では動かず撃たないように、敵の考える処理だけを止める（当たり判定は残す）。
	blue.set_physics_process(false)
	blue.aim_turret_at(blue.global_position + Vector2.RIGHT)

	_probe_time_left = PROBE_TIMEOUT
	# 置いたばかりの当たり判定が物理に反映されるまで待ってから撃つ。
	await get_tree().physics_frame
	await get_tree().physics_frame
	blue.try_fire()


## 画面の外に、相手・壁・青を並べる。青から相手は壁で見えない（当たる線がない）。
## しばらく待ってから、青の砲台が相手のいる方向を向いているかを調べる。
func _start_track_check() -> void:
	var track_root: Node2D = Node2D.new()
	add_child(track_root)
	track_root.add_child(_make_wall(TRACK_POSITION + TRACK_WALL_OFFSET, TRACK_WALL_SIZE))

	# 相手の役は、動かず撃たない青にする（考える処理だけを止める）。
	var opponent: Enemy = BLUE_SCENE.instantiate() as Enemy
	opponent.position = TRACK_POSITION + TRACK_TARGET_OFFSET
	track_root.add_child(opponent)
	opponent.set_physics_process(false)

	# 調べる青は、ふつうに考えて動く。砲台は最初、相手と反対（右）を向いている。
	var blue: Enemy = BLUE_SCENE.instantiate() as Enemy
	blue.position = TRACK_POSITION
	blue.target = opponent
	track_root.add_child(blue)

	await get_tree().create_timer(TRACK_WAIT, true, true).timeout
	_track_check = Check.NG
	if is_instance_valid(blue) and is_instance_valid(opponent):
		var turret: Node2D = blue.get_node("Turret") as Node2D
		var wanted_angle: float = (opponent.global_position - blue.global_position).angle()
		var error_deg: float = rad_to_deg(absf(angle_difference(turret.global_rotation, wanted_angle)))
		# PATROL のまま（＝当たる線がないまま）向いていることを確かめる。
		if blue.get_state_name() == "PATROL" and error_deg <= TRACK_TOLERANCE_DEG:
			_track_check = Check.OK
	# 調べ終わった青が、画面の外で走り続けて音を出さないように片づける。
	track_root.queue_free()
	_print_result_if_done()


## 当たり判定だけの壁（見えない場所に置くので、絵は付けない）を作る。
func _make_wall(wall_position: Vector2, wall_size: Vector2) -> StaticBody2D:
	var wall: StaticBody2D = StaticBody2D.new()
	wall.collision_layer = Constants.LAYER_WALL
	wall.collision_mask = 0
	wall.position = wall_position
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = wall_size
	var collision: CollisionShape2D = CollisionShape2D.new()
	collision.shape = shape
	wall.add_child(collision)
	return wall


## 青が撃った弾を覚えておく（弾は、撃った戦車の親＝_probe_root に足される）。
func _on_probe_child_entered(node: Node) -> void:
	var bullet: Bullet = node as Bullet
	if bullet != null and not _probe_fired:
		_probe_fired = true
		_probe_bullet = bullet
		_probe_last_position = bullet.position


func _finish_probe() -> void:
	_probe_time_left = 0.0
	if _probe_time > 0.0:
		_measured_tiles_per_sec = _probe_travel / _probe_time / float(Constants.TILE_SIZE)
	var speed_error: float = absf(_measured_tiles_per_sec - EXPECTED_BULLET_TILES_PER_SEC)
	_speed_check = (Check.OK if speed_error <= EXPECTED_BULLET_TILES_PER_SEC * TOLERANCE_RATIO
			else Check.NG)

	# 弾が最後に見えた場所が壁の手前で、途中で向きが変わっていなければ「反射せずに消えた」。
	var wall_face_x: float = PROBE_POSITION.x + PROBE_WALL_DISTANCE - PROBE_WALL_SIZE.x * 0.5
	var vanished: bool = not is_instance_valid(_probe_bullet) or _probe_bullet.is_queued_for_deletion()
	var at_wall: bool = absf(wall_face_x - Bullet.RADIUS - _probe_last_position.x) <= PROBE_WALL_MARGIN
	_bounce_check = Check.OK if (vanished and at_wall and not _probe_bounced) else Check.NG
	_print_result_if_done()


## 自動の確認がすべて終わったら、結果を「出力」に1行で出す。
func _print_result_if_done() -> void:
	if _speed_check == Check.WAITING or _track_check == Check.WAITING:
		return
	print(("青の確認: 弾の速さ %s（%.2f マス/秒） / 反射せずに消える %s / 移動は自機の %.1f 倍 %s"
			+ " / 砲台は壁ごしでも自機を向く %s") % [
			CHECK_PLAIN[_speed_check], _measured_tiles_per_sec, CHECK_PLAIN[_bounce_check],
			EXPECTED_MOVE_RATIO, CHECK_PLAIN[_move_check], CHECK_PLAIN[_track_check]])
