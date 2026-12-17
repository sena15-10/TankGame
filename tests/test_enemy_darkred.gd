extends Node2D
## ダークレッドの確認用。R キーでやり直す。
## 始まると、まず 16 秒かけて自動で調べる（自機の位置には、当たっても壊れない的を置く。画面のダークレッドも壊れない）:
## ・性能: データが「敵を作る」ページの値（移動 1.5 倍・7 マスまで近づく・弾 11 マス/秒で 2 回跳ね返る・撃つ間隔 0.4 秒・
##   砲台 170 度/秒・地雷 2 個を 4 秒ごと・同時 3 発・ねらいのずれ 0 度・先読み 3 割・ねらい撃ち率 80%・回避率 70%・
##   味方と自分の弾をよける率 25%）。体の色が #570202 で、黒・赤の敵と色がちがい、砲台に明るい赤のふちがある
## ・オーラ: いちばん下に黒いオーラがあり、円がふくらんだり縮んだりして、煙の粒が出ている
## ・射線: 的の砲台をダークレッドへ向けるたびに、ダークレッドが 1 秒以内にその線の上から外れる。
##   向けたあと 1 秒たってからの、線の上にいた時間が短い
## ・弾よけの予測: 自機の弾が飛んでいる線の上のマスを、行き先に選ばない（画面の外の弾で調べる）
## ・回りこみ: 自機の弾の通り道の向こうへ行かせようとしても、通り道へ入らず、止まらずに別の向きへ動く
##   （画面の外で、調べる間だけダークレッドと弾を置く）
## ・撃ち返し: ダークレッドの撃った弾が的に当たる。弾は 11 マス/秒で、2 回跳ね返る
## ・地雷: 歩きながら地雷を置く
## 上の帯には OK・NG だけを出す。くわしい数字は、調べ終わったときに「出力」に1行で出す。
## 調べ終わったら、同じ地形で、ダークレッド1台と本物の自機で遊べるようにする。

enum Check { WAITING, OK, NG }

## 柱がいくつかある広い地形。的（P）はまん中、ダークレッドは的の右（的の砲台の線の上）から出発する。
const STAGE_LINES: PackedStringArray = [
	"##########################",
	"#........................#",
	"#........................#",
	"#........................#",
	"#......##................#",
	"#......##................#",
	"#........................#",
	"#........................#",
	"#...........P............#",
	"#........................#",
	"#........................#",
	"#................##......#",
	"#................##......#",
	"#........................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"##########################",
]
const ENEMY_TYPE: String = "darkred"
const ENEMY_SCENE: PackedScene = preload("res://scenes/enemy_darkred.tscn")
const ENEMY_STATS: TankStats = preload("res://data/enemy_darkred_stats.tres")
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
const BLACK_STATS: TankStats = preload("res://data/enemy_black_stats.tres")
const RED_STATS: TankStats = preload("res://data/enemy_red_stats.tres")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const START_CELL: Vector2i = Vector2i(20, 8)
const PLAY_CELL: Vector2i = Vector2i(22, 3)
const CHECK_SECONDS: float = 16.0
## 「敵を作る」ページの値。
const EXPECTED_SPEED_RATIO: float = 1.5
const EXPECTED_KEEP_TILES: float = 7.0
const EXPECTED_BULLET_TILES: float = 11.0
const EXPECTED_BOUNCES: int = 2
const EXPECTED_FIRE_INTERVAL: float = 0.4
const EXPECTED_TURRET_DEG: float = 170.0
const EXPECTED_MINES: int = 2
const EXPECTED_MINE_INTERVAL: float = 4.0
const EXPECTED_MAX_BULLETS: int = 3
const EXPECTED_LEAD_RATIO: float = 0.3
const EXPECTED_AIM_FIRE_RATE: float = 0.8
const EXPECTED_DODGE_RATE: float = 0.7
const EXPECTED_ENEMY_DODGE_RATE: float = 0.25
const EXPECTED_COLOR: Color = Color(0.341, 0.008, 0.008, 1.0)
## 射線: 的の砲台をダークレッドへ向け直す間隔（秒）と、向けてから「外れた」と見るまでの時間（秒）。
## 1 マス動くのに約 0.22 秒かかり、行き先は 0.25 秒ごとに選び直すので、1 秒あれば外れられる。
const RETARGET_START_SECONDS: float = 1.0
const RETARGET_INTERVAL: float = 2.0
const ESCAPE_SECONDS: float = 1.0
## 線の上とみなす距離（px）。戦車の半径と弾の半径を足した長さ。
const ON_LINE_DISTANCE: float = 20.0
## 射線: 外れられた回数の割合と、向けて 1 秒たってから線の上にいた時間の割合の基準。
const ESCAPE_MIN_RATIO: float = 0.75
const ON_LINE_MAX_RATIO: float = 0.1
## 弾よけの予測を調べる時刻（秒。物理の世界に壁が入ってから調べる）。
const DODGE_CHECK_SECONDS: float = 0.5
## 回りこみ: ダークレッドを置く場所（画面の外の、壁もほかの戦車もない所）、弾を置く場所（左下。上へ飛ぶ）、
## 左へ行かせるフレーム数、動いたとみなす長さ（px）。
const DETOUR_ORIGIN: Vector2 = Vector2(3000.0, 3000.0)
const DETOUR_BULLET_OFFSET: Vector2 = Vector2(-64.0, 96.0)
const DETOUR_FRAMES: int = 40
const DETOUR_MIN_MOVE: float = 32.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_NAMES: Array[String] = ["性能", "オーラ", "射線", "弾よけの予測", "撃ち返し", "地雷", "回りこみ"]
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]


## 弾が当たっても壊れない戦車。当たった回数を数える。砲台は、テストが向けた向きのまま動かない。
class Dummy:
	extends Tank

	var hits: int = 0

	func _ready() -> void:
		super()
		collision_layer = Constants.LAYER_PLAYER
		collision_mask = 0

	func _physics_process(_delta: float) -> void:
		pass

	func take_hit() -> void:
		hits += 1


## 弾が当たっても壊れないダークレッド（最後まで調べられるように）。当たった回数は数える。
class SafeDarkred:
	extends EnemyDarkred

	var hits: int = 0

	func take_hit() -> void:
		hits += 1


var _world: World = null
var _label: RichTextLabel = null
var _checking: bool = false
var _time: float = 0.0
var _checks: Array[Check] = []
var _notes: Array[String] = []
var _dummy: Dummy = null
var _mover: SafeDarkred = null
var _max_speed: float = 0.0
## オーラ: いちばん外の円の半径の最小・最大と、煙の粒の数の最大。
var _aura_min: float = INF
var _aura_max: float = 0.0
var _smoke_max: int = 0
## 射線: 次に向け直す時刻、最後に向け直した時刻、向け直した回数、1 秒以内に外れた回数、
## いまの向け直しで外れたか、向けて 1 秒たってから数えた時間と、そのうち線の上にいた時間。
var _next_retarget: float = RETARGET_START_SECONDS
var _last_retarget: float = -INF
var _retargets: int = 0
var _escapes: int = 0
var _escaped_now: bool = true
var _settled_time: float = 0.0
var _on_line_time: float = 0.0
## 撃ち返し: 撃った弾の数・速さ（マス/秒）・跳ね返る回数。
var _shots: int = 0
var _bullet_tiles: float = 0.0
var _bullet_bounces: int = -1
var _mines_placed: int = 0
var _dodge_note: String = "-"
var _dodge_ok: bool = false
var _dodge_checked: bool = false
var _detour_note: String = "-"
var _detour_ok: bool = false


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
	_start_check()


func _process(_delta: float) -> void:
	if _world == null:
		return
	var head: String = "自動確認中 %.0f / %.0f 秒（自機の位置は壊れない的。画面のダークレッドも壊れない）" % [
			_time, CHECK_SECONDS]
	if not _checking:
		head = "ダークレッドと対戦  自機 %s  残りの敵 %d" % [
				"生存" if is_instance_valid(_world.player) else "撃破", _world.enemies_left]
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s" % [CHECK_NAMES[index], CHECK_BBCODE[_checks[index]]])
	_label.text = "%s ・ [R] やり直し\n%s" % [head, " ・ ".join(parts)]


func _physics_process(delta: float) -> void:
	if not _checking:
		return
	_time += delta
	_max_speed = maxf(_max_speed, _mover.velocity.length())
	var aura: DarkredAura = _mover.get_node_or_null(DarkredAura.NODE_NAME) as DarkredAura
	if aura != null:
		_aura_min = minf(_aura_min, aura.get_outer_radius())
		_aura_max = maxf(_aura_max, aura.get_outer_radius())
		_smoke_max = maxi(_smoke_max, aura.get_smoke_count())
	_update_aim_line_check(delta)
	if not _dodge_checked and _time >= DODGE_CHECK_SECONDS:
		_dodge_checked = true
		_check_bullet_prediction()
		_check_detour(delta)
	if _time >= CHECK_SECONDS:
		_finish_checks()


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo or _checking:
		return
	if key_event.physical_keycode == KEY_R:
		_start_play()


## 専用の地形で、的と、壊れないダークレッドを1台置いて、動きの自動確認を始める。
## 的の砲台は右（ダークレッドのいるほう）へ向けておく。
func _start_check() -> void:
	_build_world(StageLoader.parse("\n".join(STAGE_LINES), "test_enemy_darkred"))
	_checking = true
	_dummy = _make_dummy()
	_dummy.position = _world.player.position
	_world.player.queue_free()
	_world.add_child(_dummy)
	_mover = _make_darkred()
	_mover.position = StageData.cell_to_position(START_CELL)
	_mover.target = _dummy
	_mover.nav = _world.nav
	_world.child_entered_tree.connect(_on_world_child_entered)
	_world.add_child(_mover)


## 的の砲台を、ときどきダークレッドへ向け直し、そのあと線から外れるかを見る。
func _update_aim_line_check(delta: float) -> void:
	var turret: Node2D = _dummy.get_node("Turret") as Node2D
	if _time >= _next_retarget:
		turret.global_rotation = (_mover.global_position - _dummy.global_position).angle()
		_next_retarget += RETARGET_INTERVAL
		_last_retarget = _time
		_retargets += 1
		_escaped_now = false
	var since: float = _time - _last_retarget
	var on_line: bool = _is_on_aim_line()
	if not _escaped_now and not on_line and since <= ESCAPE_SECONDS:
		_escaped_now = true
		_escapes += 1
	if _time >= RETARGET_START_SECONDS and since > ESCAPE_SECONDS:
		_settled_time += delta
		if on_line:
			_on_line_time += delta


## ダークレッドが、的の砲台の線（跳ね返りもふくむ）の上にいるか。
func _is_on_aim_line() -> bool:
	var line: PackedVector2Array = SafeSpot.get_aim_line(_dummy, RicochetTracer.new(),
			get_world_2d().direct_space_state)
	return FireLineGuard.distance_to_path(_mover.global_position, line) < ON_LINE_DISTANCE


## 弾よけの予測: 的の右 5 マスに、調べるためのダークレッドをもう1台置き、その手前（的の右 4 マス）の列を
## 下から上へ飛ぶ自機の弾を置いて、安全な場所を選ばせる。弾の線の上（ON_LINE_DISTANCE 以内）のマスを
## 選ばなければ OK（道探しの地図があるのは画面の地形だけなので、画面の地形の上で調べる）。
func _check_bullet_prediction() -> void:
	var probe: SafeDarkred = _make_darkred()
	probe.position = StageData.cell_to_position(Vector2i(17, 8))
	probe.target = _dummy
	probe.nav = _world.nav
	var holder: Node2D = Node2D.new()
	add_child(holder)
	holder.add_child(probe)
	var bullet: Bullet = Tank.BULLET_SCENE.instantiate() as Bullet
	var lane_x: float = StageData.cell_to_position(Vector2i(16, 8)).x
	bullet.setup(Vector2(lane_x, StageData.cell_to_position(Vector2i(16, 15)).y), Vector2.UP)
	bullet.from_enemy = false
	# 弾は動かさない（調べる間だけ置く）。
	bullet.process_mode = Node.PROCESS_MODE_DISABLED
	holder.add_child(bullet)
	var spot: SafeSpot = SafeSpot.new()
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var lines: Array[PackedVector2Array] = SafeSpot.get_player_bullet_lines(RicochetTracer.new(), space)
	var goal: Vector2i = spot.update(probe, _dummy, _world.nav, RicochetTracer.new(), [], [],
			ENEMY_STATS.approach_distance_tiles, ENEMY_STATS.max_bounces)
	var goal_distance: float = INF
	if goal != SafeSpot.NO_CELL:
		for line: PackedVector2Array in lines:
			goal_distance = minf(goal_distance,
					FireLineGuard.distance_to_path(StageData.cell_to_position(goal), line))
	_dodge_ok = lines.size() == 1 and goal != SafeSpot.NO_CELL and goal_distance >= ON_LINE_DISTANCE
	_dodge_note = "弾の線 %d 本・選んだマス %s・弾の線まで %.0f px" % [lines.size(), str(goal), goal_distance]
	holder.queue_free()


## 回りこみ: 上へ飛ぶ自機の弾の右に、調べるためのダークレッドを置き、左（弾の通り道の向こう）へ行かせ続ける。
## 弾に当たる近さ（ON_LINE_DISTANCE）まで通り道へ寄らず、止まったままでもなければ OK。
func _check_detour(delta: float) -> void:
	var holder: Node2D = Node2D.new()
	add_child(holder)
	var probe: SafeDarkred = _make_darkred()
	probe.position = DETOUR_ORIGIN
	probe.target = _dummy
	probe.nav = _world.nav
	holder.add_child(probe)
	probe.set_physics_process(false)
	var bullet: Bullet = Tank.BULLET_SCENE.instantiate() as Bullet
	bullet.setup(DETOUR_ORIGIN + DETOUR_BULLET_OFFSET, Vector2.UP)
	bullet.from_enemy = false
	bullet.process_mode = Node.PROCESS_MODE_DISABLED
	holder.add_child(bullet)
	var start: Vector2 = probe.global_position
	var nearest: float = INF
	for frame: int in DETOUR_FRAMES:
		probe.move_tank(Vector2.LEFT, delta)
		nearest = minf(nearest, absf(probe.global_position.x - bullet.global_position.x))
	var moved: float = probe.global_position.distance_to(start)
	_detour_ok = nearest >= ON_LINE_DISTANCE and moved >= DETOUR_MIN_MOVE
	_detour_note = "弾の線まで最小 %.0f px・動いた長さ %.0f px" % [nearest, moved]
	holder.queue_free()


## 画面のダークレッドが撃った弾と置いた地雷を数える（弾も地雷も、撃った戦車の親＝World に足される）。
func _on_world_child_entered(node: Node) -> void:
	if not _checking:
		return
	var bullet: Bullet = node as Bullet
	if bullet != null and bullet.from_enemy:
		_shots += 1
		_bullet_tiles = bullet.get_speed() / float(Constants.TILE_SIZE)
		_bullet_bounces = bullet.get("_bounces_left") as int
	var mine: Mine = node as Mine
	if mine != null and mine.placer_id == _mover.get_instance_id():
		_mines_placed += 1


func _finish_checks() -> void:
	_checking = false
	var s: TankStats = ENEMY_STATS
	var aura: Node = _mover.get_node_or_null(DarkredAura.NODE_NAME)
	var aura_ok: bool = aura != null and aura.get_index() == 0
	var rim: Sprite2D = _mover.get_node_or_null("Turret/" + EnemyDarkred.RIM_NODE_NAME) as Sprite2D
	var rim_ok: bool = rim != null and rim.get_index() == 0 and rim.modulate.is_equal_approx(EnemyDarkred.RIM_COLOR)
	var color_ok: bool = (s.body_color.is_equal_approx(EXPECTED_COLOR)
			and not s.body_color.is_equal_approx(BLACK_STATS.body_color)
			and not s.body_color.is_equal_approx(RED_STATS.body_color))
	var speed_ratio: float = s.move_speed / PLAYER_STATS.move_speed
	_set_check(0, is_equal_approx(speed_ratio, EXPECTED_SPEED_RATIO)
			and is_equal_approx(s.approach_distance_tiles, EXPECTED_KEEP_TILES)
			and is_equal_approx(s.bullet_speed / float(Constants.TILE_SIZE), EXPECTED_BULLET_TILES)
			and s.max_bounces == EXPECTED_BOUNCES and is_equal_approx(s.fire_interval, EXPECTED_FIRE_INTERVAL)
			and is_equal_approx(s.turret_turn_speed_deg, EXPECTED_TURRET_DEG)
			and s.max_mines == EXPECTED_MINES and is_equal_approx(s.mine_interval, EXPECTED_MINE_INTERVAL)
			and s.max_bullets == EXPECTED_MAX_BULLETS and is_zero_approx(s.aim_error_deg)
			and is_equal_approx(s.aim_lead_ratio, EXPECTED_LEAD_RATIO)
			and is_equal_approx(s.aim_fire_rate, EXPECTED_AIM_FIRE_RATE)
			and is_equal_approx(s.dodge_rate, EXPECTED_DODGE_RATE)
			and is_equal_approx(s.enemy_bullet_dodge_rate, EXPECTED_ENEMY_DODGE_RATE)
			and s.avoid_ally_fire and s.avoid_mines and s.track_target_while_patrol
			and color_ok and rim_ok and _max_speed <= s.move_speed + 0.5,
			"自機の %.2f 倍・%.0f マス・弾 %.1f マス/秒 %d 回跳ね返り・間隔 %.1f 秒・砲台 %.0f 度/秒・地雷 %d 個 %.0f 秒ごと・同時 %d 発・先読み %.0f%%・ねらい %.0f%%・回避 %.0f%%（味方と自分の弾 %.0f%%）・色 %s・赤いふち %s" % [
			speed_ratio, s.approach_distance_tiles, s.bullet_speed / float(Constants.TILE_SIZE), s.max_bounces,
			s.fire_interval, s.turret_turn_speed_deg, s.max_mines, s.mine_interval, s.max_bullets,
			s.aim_lead_ratio * 100.0, s.aim_fire_rate * 100.0, s.dodge_rate * 100.0,
			s.enemy_bullet_dodge_rate * 100.0, "○" if color_ok else "×", "○" if rim_ok else "×"])
	_set_check(1, aura_ok and _aura_max - _aura_min > 1.0 and _smoke_max > 0,
			"いちばん下に%s・外の円 %.1f〜%.1f px・煙の粒 最大 %d 個" % [
			"ある" if aura_ok else "ない", _aura_min, _aura_max, _smoke_max])
	var escape_ratio: float = float(_escapes) / maxf(float(_retargets), 1.0)
	var on_line_ratio: float = _on_line_time / maxf(_settled_time, 0.001)
	_set_check(2, _retargets > 0 and escape_ratio >= ESCAPE_MIN_RATIO and on_line_ratio <= ON_LINE_MAX_RATIO,
			"向け直し %d 回・1 秒以内に外れた %d 回・落ち着いてから線の上にいた時間 %.1f%%" % [
			_retargets, _escapes, on_line_ratio * 100.0])
	_set_check(3, _dodge_ok, _dodge_note)
	_set_check(4, _shots > 0 and _dummy.hits > 0
			and is_equal_approx(_bullet_tiles, EXPECTED_BULLET_TILES) and _bullet_bounces == EXPECTED_BOUNCES,
			"撃った %d 発・的に当たった %d 回・弾 %.1f マス/秒・跳ね返り %d 回・ダークレッドが自分の弾に当たった %d 回" % [
			_shots, _dummy.hits, _bullet_tiles, _bullet_bounces, _mover.hits])
	_set_check(5, _mines_placed > 0, "置いた地雷 %d 個" % _mines_placed)
	_set_check(6, _detour_ok, _detour_note)
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_PLAIN[_checks[index]], _notes[index]])
	print("ダークレッドの確認: " + " / ".join(parts))
	_start_play()


func _set_check(index: int, ok: bool, note: String) -> void:
	_checks[index] = Check.OK if ok else Check.NG
	_notes[index] = note


func _make_darkred() -> SafeDarkred:
	var node: Node = ENEMY_SCENE.instantiate()
	node.set_script(SafeDarkred)
	var enemy: SafeDarkred = node as SafeDarkred
	enemy.stats = ENEMY_STATS
	return enemy


func _make_dummy() -> Dummy:
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(Dummy)
	var dummy: Dummy = node as Dummy
	dummy.stats = PLAYER_STATS
	return dummy


func _start_play() -> void:
	var data: StageData = StageLoader.parse("\n".join(STAGE_LINES), "test_enemy_darkred")
	data.enemy_types.append(ENEMY_TYPE)
	data.enemy_cells.append(PLAY_CELL)
	_checking = false
	_build_world(data)


func _build_world(data: StageData) -> void:
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_world = World.new()
	add_child(_world)
	_world.build(data)
