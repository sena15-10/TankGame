extends Node2D
## 赤（バーサーカー）の確認用。[1] 15面 ・ [2] 16面 ・ [3] 18面、R キーで同じ面をやり直す。
## 始まると、まず 30 秒かけて自動で調べる（自機の位置には当たっても壊れない的を置く）:
## ・性能: 自機の 1.1 倍で動く・同時に4発まで
## ・リズム: 画面の外で、動かない赤が 0.5 秒ごとに4発撃ち、1拍休んで、2.5 秒で1周する（くじ 100% のとき）。
##   的が遠くて弾が4発残っている間は、次の1周を始めない（同時に4発まで）
## ・くじ: データの率（50%）だと、外れたぶんだけ1周が長くなる（平均 3.0 秒）
## ・距離: 画面の赤（弾が当たっても壊れない）が、的に詰め寄らず、6マスくらいの距離を保つ
## ・止まる: ふだんは動きながら撃ち、1周を始めるときのくじ（20%）に当たった1周だけ止まって撃つ
## ・後退: 画面の赤が、ときどき（くじ 25%）的から離れるほうへ下がり、下がる間も撃つ
## ・壁ぎわ: 画面の外で、砲身の先が壁にかかる場所で必ず止まって撃つ赤（動かない）が、撃てない拍を
##   飛ばして1周を終える（止まって撃つ1周が3秒より長く続かない。撃てるまで待つと、ずっと固まる）
## ・回避率: 画面の外で、的のいない赤（撃たない・止まらない）が、まっすぐ飛んでくる弾を、データの率（60%）でよける
## ・止まるとよけない: 画面の外で、必ず止まって撃つ赤（動かない）が、止まって撃っている間に真下から来た弾を
##   よけない（くじも引かないので、全部に当たる）
## ・跳ね返し: 画面の外で、的へまっすぐ当たる線と、上の壁で1回跳ね返って当たる線の両方がある赤（動かない）が、
##   1周ごとのくじ（50%）で、跳ね返る線だけで撃つ1周と、まっすぐ撃つ1周に分かれる（1周の途中で混ざらない）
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
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
const RED_CELLS: Array[Vector2i] = [Vector2i(15, 3), Vector2i(15, 8), Vector2i(15, 14)]
const PLAY_STAGES: Dictionary[Key, int] = {KEY_1: 15, KEY_2: 16, KEY_3: 18}
const CHECK_SECONDS: float = 30.0
## 仕様書の値: 赤は自機の 1.1 倍の速さ、同時に4発、1拍 0.5 秒で4発撃って1拍休む（1周 2.5 秒）。
const EXPECTED_SPEED_RATIO: float = 1.1
const SPEED_TOLERANCE: float = 0.02
const EXPECTED_MAX_BULLETS: int = 4
const EXPECTED_SHOTS: int = 4
const EXPECTED_BEAT: float = 0.5
const EXPECTED_CYCLE: float = 2.5
## 測った拍と1周の長さが、この幅（秒）以内なら合っているとみなす（1〜2フレームぶんのずれ）。
const BEAT_TOLERANCE: float = 0.04
const CYCLE_TOLERANCE: float = 0.08
## くじ 50% のときの1周の平均は、2.5 秒に「外れた回数の平均（1回）× 1拍」を足した 3.0 秒。
## 測った平均がこの幅（秒）以内なら OK。
const LOTTERY_CYCLE_TOLERANCE: float = 0.2
## 弾と弾の間がこの秒数より長ければ、そこで1周が終わった（休みが入った）とみなす。
const BURST_GAP: float = 0.75
## 距離: 的の近く（approach_distance_tiles マス）に着いたあと、的からの距離がこの範囲（マス）に
## 入っているフレームの割合が KEEP_MIN_RATIO 以上なら「距離を保っている」とみなす。
const KEEP_MIN_TILES: float = 3.5
const KEEP_MAX_TILES: float = 8.5
const KEEP_MIN_RATIO: float = 0.9
## 後退: 下がり始めてから、的との距離がこのマス数以上増えたら「下がった」とみなす（茶と同じ）。
const RETREAT_MIN_GAIN_TILES: float = 1.0
## 止まる: 1周を止まって撃った割合がこの範囲なら OK（データは 20%）。
const STOP_MIN_RATIO: float = 0.08
const STOP_MAX_RATIO: float = 0.32
## 1フレームでこれ（px）より動いたら「動いている」と数える。
const MOVE_LIMIT: float = 0.5
## リズムを測る赤を置く場所（画面の外）と、的までの向き・距離、並べる間隔。
const PROBE_ORIGIN: Vector2 = Vector2(400.0, 3000.0)
## 的は近くに置く（弾がすぐ的に当たって消えるので、同時弾数で待たされずにリズムだけを測れる）。
const PROBE_TARGET_OFFSET: Vector2 = Vector2(80.0, 0.0)
const PROBE_SPACING: float = 200.0
## 同時弾数を測る赤だけは、的を遠くに置く（弾が長く残るので、4発でいっぱいになる）。
const FAR_TARGET_OFFSET: Vector2 = Vector2(900.0, 0.0)
## くじ 100% で測る赤の数と、データの率で測る赤の数。そのあとに、同時弾数を測る赤を1台置く。
const RHYTHM_PROBES: int = 1
const LOTTERY_PROBES: int = 12
const FAR_PROBES: int = 1
## 壁ぎわの赤を置く場所（画面の外）と、的・壁の置き方。的は赤の左下（約153度）。壁は赤の左下にあり、
## 上のふちが赤の中心より 14px 下なので、的を向くと砲身の先の円（弾の半径）が壁にかかるが、中心から
## 砲身の先までの線は壁に届かない。当たる線さがしは、はじめから重なっている壁を無視するので
## 「当たる線あり」と読むのに、撃とうとすると砲身の先が壁の中で撃てない（固まる不具合が起きた形）。
const WALL_RED_ORIGIN: Vector2 = Vector2(2400.0, 3000.0)
const WALL_TARGET_OFFSET: Vector2 = Vector2(-320.0, 160.0)
const WALL_CENTER_OFFSET: Vector2 = Vector2(-48.0, 46.0)
const WALL_SIZE: Vector2 = Vector2(64.0, 64.0)
## 壁ぎわ: 止まって撃つ1周がこの秒数より長く続いたら NG（撃てない拍を飛ばせば、4拍ぶんに最初に
## 砲台を回す時間を足しても、3秒にはならない）。止まって撃つ1周を始めた回数がこれより少なくても NG
## （1周目のまま固まっているか、場面がくずれて当たる線が見つからない）。
const WALL_STAND_MAX_SECONDS: float = 3.0
const WALL_MIN_STANDS: int = 2
## 回避率: 画面の外に、的のいない赤（撃たない・止まらない・巡回しない）を縦に並べ、1台に1発ずつ、
## 左からまっすぐ当たる弾を撃ちこむ（黒の確認と同じやり方）。1回に並べる数、くり返す回数、1回の長さ（秒）、
## 合格の範囲（データの率 60% のまわり）、並べる場所と間隔、弾を出す場所とばらつき（px）。
const DODGE_PROBES: int = 20
const DODGE_ROUNDS: int = 3
const DODGE_ROUND_SECONDS: float = 2.6
const DODGE_MIN_RATIO: float = 0.4
const DODGE_MAX_RATIO: float = 0.8
const DODGE_ORIGIN: Vector2 = Vector2(3400.0, 6000.0)
const DODGE_SPACING: float = 90.0
const DODGE_BULLET_OFFSET: Vector2 = Vector2(-260.0, 0.0)
const DODGE_BULLET_SPREAD: float = 10.0
## 止まるとよけない: 画面の外に、必ず止まって撃つ赤（動かない）と、その右の的の組を横に並べ、止まって撃つ
## 1周が始まったら、真下から1発撃ちこむ（赤の弾は右へ飛ぶので、道は交わらない）。並べる数、場所と間隔、
## 弾を出す場所（赤からのずれ。約 0.8 秒で届くので、4発撃ち終わる 1.5 秒より前に当たる）。
const STAND_DODGE_PROBES: int = 10
const STAND_DODGE_ORIGIN: Vector2 = Vector2(4400.0, 3000.0)
const STAND_DODGE_SPACING: float = 300.0
const STAND_DODGE_BULLET_OFFSET: Vector2 = Vector2(0.0, 120.0)
## 跳ね返し: 画面の外に、動かない赤と、その右の的と、赤と的の上にある横長の壁の組を縦に並べる（赤から的へは、
## まっすぐ当たる線も、壁の下の面で1回跳ね返って当たる線もある。跳ね返る線は約 36 度上を向く）。
## 撃った弾の向きが、的へまっすぐの向きから BOUNCE_MIN_ANGLE_DEG 度より離れていたら、跳ね返る線で撃った弾と
## 数える（まっすぐ撃つときの砲台のずれは 5 度まで）。並べる数、場所と間隔、的と壁の置き方、合格に要る周の数、
## 跳ね返る線だけで撃った周の割合の範囲（データの率 50% のまわり）。下の組との間は、跳ね返って的を外れた弾が
## 右下へぬけていく広さにする。
const BOUNCE_PROBES: int = 8
const BOUNCE_ORIGIN: Vector2 = Vector2(400.0, 9000.0)
const BOUNCE_SPACING: float = 400.0
const BOUNCE_TARGET_OFFSET: Vector2 = Vector2(160.0, 0.0)
const BOUNCE_WALL_CENTER_OFFSET: Vector2 = Vector2(80.0, -80.0)
const BOUNCE_WALL_SIZE: Vector2 = Vector2(320.0, 32.0)
const BOUNCE_MIN_ANGLE_DEG: float = 15.0
const BOUNCE_MIN_CYCLES: int = 40
const BOUNCE_MIN_RATIO: float = 0.3
const BOUNCE_MAX_RATIO: float = 0.7
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 62.0
## 確認中の帯の高さ。くわしい数字まで出すと6行近くになるので、そのぶん高くする（終わって面を遊ぶ間は
## OK / NG だけを出し、PANEL_HEIGHT にもどして、面の上のほうを隠さない）。
const CHECK_PANEL_HEIGHT: float = 120.0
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


## 弾が当たっても壊れない赤（画面で撃ち合わせても、やられずに最後まで調べられる）。
class SafeRed:
	extends EnemyBerserker

	func take_hit() -> void:
		pass


var _world: World = null
var _panel: ColorRect = null
var _label: RichTextLabel = null
var _stage_number: int = 15
var _checking: bool = false
var _time: float = 0.0
var _dummy: DummyTarget = null
var _reds: Array[EnemyBerserker] = []
var _max_speed: float = 0.0
var _min_tiles: Array[float] = []
var _last_positions: Array[Vector2] = []
var _last_shots: Array[int] = []
## 的の近くに着いたあとの記録: 見たフレーム数と、距離が範囲に入っていたフレーム数。
var _keep_frames: Array[int] = []
var _keep_ok_frames: Array[int] = []
## 後退の記録: 下がっていたフレーム数、赤を見たフレーム数、下がり始めたときの的との距離（マス）、
## 下がって増えた距離のいちばん大きいもの（マス）、下がっている間に撃った弾の数。
var _retreat_frames: int = 0
var _watch_frames: int = 0
var _retreat_start_tiles: Array[float] = []
var _retreat_max_gain: float = 0.0
var _retreat_shots: int = 0
## 画面の赤が、止まって撃つ1周の間に動いたフレーム数と、その1周のフレーム数。
var _standing_frames: int = 0
var _standing_moved_frames: int = 0
## 画面の赤が、動きながら撃った弾の数と、止まって撃った弾の数。
var _moving_shots: int = 0
var _standing_shots: int = 0
## 画面の外の赤が始めた1周の数と、そのうち止まって撃つことになった数。
var _probe_bursts: int = 0
var _probe_stops: int = 0
var _probe_last_shots: Array[int] = []
var _probe_root: Node2D = null
var _probes: Array[EnemyBerserker] = []
## リズムを測る赤ごとの、弾を撃った時刻（秒）。
var _shot_times: Array[PackedFloat32Array] = []
var _max_live_bullets: int = 0
## 壁ぎわの赤と、止まって撃つ1周がいま続いている時間・いちばん長く続いた時間・始めた回数。
var _wall_red: EnemyBerserker = null
var _wall_stand_time: float = 0.0
var _wall_stand_max: float = 0.0
var _wall_stands: int = 0
## 回避率の記録: いまの回（何回目か）と、その回の経過時間（秒）、並べた赤、よけて残った数。
var _dodge_round: int = 0
var _dodge_time: float = 0.0
var _dodge_probes: Array[EnemyBerserker] = []
var _dodge_survived: int = 0
## 止まるとよけないの記録: 並べた赤、弾を撃ちこんだか、撃ちこんだ数、当たってやられた数。
var _stand_dodge_probes: Array[EnemyBerserker] = []
var _stand_dodge_fired: Array[bool] = []
var _stand_dodge_shots: int = 0
var _stand_dodge_hits: int = 0
## 跳ね返しの記録: 並べた赤と的、赤ごとの最後に撃った時刻と、いまの周で撃った数・そのうち跳ね返る線で
## 撃った数、数え終わった周の数、跳ね返る線だけで撃った周の数、まっすぐと跳ね返りが混ざった周の数。
var _bounce_probes: Array[EnemyBerserker] = []
var _bounce_targets: Array[DummyTarget] = []
var _bounce_last_shot: PackedFloat32Array = []
var _bounce_cycle_shots: PackedInt32Array = []
var _bounce_cycle_bounces: PackedInt32Array = []
var _bounce_cycles: int = 0
var _bounce_only_cycles: int = 0
var _bounce_mixed_cycles: int = 0
var _spec_check: Check = Check.WAITING
var _rhythm_check: Check = Check.WAITING
var _lottery_check: Check = Check.WAITING
var _keep_check: Check = Check.WAITING
var _stop_check: Check = Check.WAITING
var _retreat_check: Check = Check.WAITING
var _wall_check: Check = Check.WAITING
var _dodge_check: Check = Check.WAITING
var _stand_dodge_check: Check = Check.WAITING
var _bounce_check: Check = Check.WAITING
var _rhythm_text: String = "-"
var _lottery_text: String = "-"


func _ready() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	add_child(hud)
	_panel = ColorRect.new()
	_panel.color = PANEL_COLOR
	_panel.size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), PANEL_HEIGHT)
	hud.add_child(_panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.size = _panel.size - Vector2(TEXT_MARGIN * 2.0, 2.0)
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)
	_probe_root = Node2D.new()
	add_child(_probe_root)
	get_tree().node_added.connect(_on_node_added)
	_start_probes()
	_start_wall_probe()
	_start_dodge_round()
	_start_stand_dodge_probes()
	_start_bounce_probes()
	_start_check()


func _process(_delta: float) -> void:
	if _world == null:
		return
	var head: String = "自動確認中 %.0f / %.0f 秒（自機の位置は壊れない的。画面の赤も壊れない）" % [
			_time, CHECK_SECONDS]
	var results: String = _detail_text()
	if not _checking:
		head = "STAGE %d  自機 %s  残りの敵 %d" % [_stage_number,
				"生存" if is_instance_valid(_world.player) else "撃破", _world.enemies_left]
		results = _summary_text()
	# 確認中は、くわしい数字まで出すので帯を高くする。終わって面を遊ぶ間は、OK / NG だけを出して
	# 帯を低くし、面の上のほうを隠さない（くわしい数字は、終わったときに「出力」へ出している）。
	_panel.size.y = CHECK_PANEL_HEIGHT if _checking else PANEL_HEIGHT
	_label.size.y = _panel.size.y - 2.0
	_label.text = "%s ・ [1] 15面 ・ [2] 16面 ・ [3] 18面 ・ [R] やり直し\n%s" % [head, results]


## 確認中に出す、くわしい数字つきの結果。
func _detail_text() -> String:
	return ("性能 %s リズム %s（%s） くじ %s（%s） 距離 %s（%s） 止まる %s（%s） 後退 %s（%s）"
			+ " 壁ぎわ %s（%s） 回避率 %s（%s） 止まるとよけない %s（%s） 跳ね返し %s（%s）") % [
			CHECK_BBCODE[_spec_check], CHECK_BBCODE[_rhythm_check], _rhythm_text,
			CHECK_BBCODE[_lottery_check], _lottery_text, CHECK_BBCODE[_keep_check], _keep_text(),
			CHECK_BBCODE[_stop_check], _stop_text(), CHECK_BBCODE[_retreat_check], _retreat_text(),
			CHECK_BBCODE[_wall_check], _wall_text(), CHECK_BBCODE[_dodge_check], _dodge_text(),
			CHECK_BBCODE[_stand_dodge_check], _stand_dodge_text(), CHECK_BBCODE[_bounce_check], _bounce_text()]


## 確認が終わって面を遊ぶ間に出す、OK / NG だけの結果。
func _summary_text() -> String:
	return ("性能 %s リズム %s くじ %s 距離 %s 止まる %s 後退 %s 壁ぎわ %s 回避率 %s 止まるとよけない %s"
			+ " 跳ね返し %s（くわしい数字は「出力」に出している）") % [
			CHECK_BBCODE[_spec_check], CHECK_BBCODE[_rhythm_check], CHECK_BBCODE[_lottery_check],
			CHECK_BBCODE[_keep_check], CHECK_BBCODE[_stop_check], CHECK_BBCODE[_retreat_check],
			CHECK_BBCODE[_wall_check], CHECK_BBCODE[_dodge_check], CHECK_BBCODE[_stand_dodge_check],
			CHECK_BBCODE[_bounce_check]]


func _physics_process(delta: float) -> void:
	if not _checking:
		return
	_time += delta
	for index: int in _probes.size():
		var probe: EnemyBerserker = _probes[index]
		if not is_instance_valid(probe):
			continue
		_max_live_bullets = maxi(_max_live_bullets, probe.get("_live_bullets") as int)
		# 残りの弾数が増えたら、1周を始めたところ。そのときに、止まって撃つくじの結果を数える。
		var shots: int = probe.get_shots_left()
		if shots > _probe_last_shots[index]:
			_probe_bursts += 1
			if probe.is_standing():
				_probe_stops += 1
		_probe_last_shots[index] = shots
	_watch_wall_red(delta)
	_watch_dodge(delta)
	_watch_stand_dodge()
	for index: int in _reds.size():
		var red: EnemyBerserker = _reds[index]
		var tiles: float = red.global_position.distance_to(_dummy.global_position) \
				/ float(Constants.TILE_SIZE)
		var moved: bool = red.global_position.distance_to(_last_positions[index]) > MOVE_LIMIT
		_max_speed = maxf(_max_speed, red.velocity.length())
		_min_tiles[index] = minf(_min_tiles[index], tiles)
		_watch_retreat(red, index, tiles)
		# 距離を保つのは、的の近くで近づくのをやめている間だけ数える（下がっている間と、下がったあと
		# また近づいてくる間は、離れていてよい）。
		if not red.is_retreating() and red.get("_holding_distance") as bool:
			_keep_frames[index] += 1
			if tiles >= KEEP_MIN_TILES and tiles <= KEEP_MAX_TILES:
				_keep_ok_frames[index] += 1
		if red.is_standing():
			_standing_frames += 1
			if moved:
				_standing_moved_frames += 1
		# 残りの弾数が減ったら、1発撃ったところ。
		var shots: int = red.get_shots_left()
		if shots < _last_shots[index]:
			if red.is_retreating():
				_retreat_shots += 1
			if moved:
				_moving_shots += 1
			else:
				_standing_shots += 1
		_last_shots[index] = shots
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


## 専用の地形で、的と、壊れない赤3台を置いて、動きの自動確認を始める。
func _start_check() -> void:
	_build_world(StageLoader.parse("\n".join(STAGE_LINES), "test_enemy_red"))
	_checking = true
	_dummy = _make_dummy()
	_dummy.position = _world.player.position
	_world.player.queue_free()
	_world.add_child(_dummy)
	for cell: Vector2i in RED_CELLS:
		var node: Node = TANK_SCENE.instantiate()
		node.set_script(SafeRed)
		var red: EnemyBerserker = node as EnemyBerserker
		red.stats = RED_STATS
		red.position = StageData.cell_to_position(cell)
		red.target = _dummy
		red.nav = _world.nav
		_world.add_child(red)
		_reds.append(red)
		_min_tiles.append(INF)
		_last_positions.append(red.position)
		_last_shots.append(0)
		_keep_frames.append(0)
		_keep_ok_frames.append(0)
		_retreat_start_tiles.append(-1.0)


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
		_probe_last_shots.append(0)


## 画面の外に、壁と、的と、壁ぎわの赤（動かない・くじはいつも当たり・いつも止まって撃つ）を置く。
## 画面の外のほかの赤（_probes）とは別に数える（止まる割合やリズムの測定をくずさないため）。
func _start_wall_probe() -> void:
	var holder: Node2D = Node2D.new()
	_probe_root.add_child(holder)
	var wall: StaticBody2D = StaticBody2D.new()
	wall.collision_layer = Constants.LAYER_WALL
	wall.collision_mask = 0
	var shape: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = WALL_SIZE
	shape.shape = rect
	shape.position = WALL_RED_ORIGIN + WALL_CENTER_OFFSET
	wall.add_child(shape)
	holder.add_child(wall)
	var dummy: DummyTarget = _make_dummy()
	dummy.position = WALL_RED_ORIGIN + WALL_TARGET_OFFSET
	holder.add_child(dummy)
	var node: Node = TANK_SCENE.instantiate()
	node.set_script(StillRed)
	_wall_red = node as EnemyBerserker
	var stats: TankStats = RED_STATS.duplicate() as TankStats
	# 見張りで砲台が的から離れると、狙い始めが遅れて測りにくいので、見張らせない。
	stats.watch_turn_speed_deg = 0.0
	stats.aim_fire_rate = 1.0
	stats.rhythm_stop_chance = 1.0
	_wall_red.stats = stats
	_wall_red.position = WALL_RED_ORIGIN
	_wall_red.target = dummy
	holder.add_child(_wall_red)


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


## 画面の外に置く戦車は、戦車のグループ（Tank.GROUP）から外す。画面の赤が後退のくじで
## 下がる先の味方を選ぶとき、道の無い画面の外の戦車を選ばないようにする（本物の面と同じ条件にする）。
## 画面の外の測定は、当たり判定で味方を見つけるので、グループから外しても変わらない。
## グループには Tank._ready で入るので、_ready が終わってから外す。
func _on_node_added(node: Node) -> void:
	if node is Tank and _probe_root.is_ancestor_of(node):
		node.ready.connect(node.remove_from_group.bind(Tank.GROUP), CONNECT_ONE_SHOT)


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
	return "自機の %.2f 倍・同時 %d 発" % [_max_speed / PLAYER_STATS.move_speed, _max_live_bullets]


func _keep_text() -> String:
	var parts: PackedStringArray = PackedStringArray()
	for index: int in _reds.size():
		parts.append("%.1f マス・%.0f%%" % [_min_tiles[index] if _min_tiles[index] < INF else 0.0,
				float(_keep_ok_frames[index]) * 100.0 / float(maxi(_keep_frames[index], 1))])
	return "最短と範囲内 " + " / ".join(parts)


## 画面の赤が下がっているかを見て、下がり始めてから的との距離がどれだけ増えたかを記録する。
func _watch_retreat(red: EnemyBerserker, index: int, tiles: float) -> void:
	_watch_frames += 1
	if not red.is_retreating():
		_retreat_start_tiles[index] = -1.0
		return
	_retreat_frames += 1
	if _retreat_start_tiles[index] < 0.0:
		_retreat_start_tiles[index] = tiles
	_retreat_max_gain = maxf(_retreat_max_gain, tiles - _retreat_start_tiles[index])


## 壁ぎわの赤が、止まって撃つ1周をどれだけ続けているかを数える（始めた回数と、いちばん長い時間）。
func _watch_wall_red(delta: float) -> void:
	if not is_instance_valid(_wall_red):
		return
	if not _wall_red.is_standing():
		_wall_stand_time = 0.0
		return
	if is_zero_approx(_wall_stand_time):
		_wall_stands += 1
	_wall_stand_time += delta
	_wall_stand_max = maxf(_wall_stand_max, _wall_stand_time)


func _wall_text() -> String:
	return "止まる1周 %d 回・最長 %.2f 秒" % [_wall_stands, _wall_stand_max]


## 回避率を測る1回ぶん。的のいない赤を縦に並べ、1台に1発ずつ、左からまっすぐ当たる弾を撃ちこむ。
## 的がいないので、撃たず、止まって撃つ1周にもならない（よけ方だけを測れる）。
func _start_dodge_round() -> void:
	_dodge_time = 0.0
	_dodge_probes.clear()
	for i: int in DODGE_PROBES:
		var node: Node = TANK_SCENE.instantiate()
		node.set_script(StillRed)
		var probe: EnemyBerserker = node as EnemyBerserker
		probe.stats = RED_STATS
		probe.position = DODGE_ORIGIN + Vector2(0.0, DODGE_SPACING * float(i))
		_probe_root.add_child(probe)
		_dodge_probes.append(probe)
		var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
		bullet.setup(probe.position + DODGE_BULLET_OFFSET
				+ Vector2(0.0, randf_range(-DODGE_BULLET_SPREAD, DODGE_BULLET_SPREAD)), Vector2.RIGHT)
		_probe_root.add_child(bullet)


## 回避率の1回の時間がたったら、よけて残った赤を数えて片づけ、次の回を始める。
func _watch_dodge(delta: float) -> void:
	if _dodge_round >= DODGE_ROUNDS:
		return
	_dodge_time += delta
	if _dodge_time < DODGE_ROUND_SECONDS:
		return
	for probe: EnemyBerserker in _dodge_probes:
		if is_instance_valid(probe) and not probe.is_queued_for_deletion():
			_dodge_survived += 1
			probe.queue_free()
	_dodge_round += 1
	if _dodge_round < DODGE_ROUNDS:
		_start_dodge_round()
	else:
		_dodge_probes.clear()


## 画面の外に、必ず止まって撃つ赤（動かない）と、その右の的の組を横に並べる。
func _start_stand_dodge_probes() -> void:
	for i: int in STAND_DODGE_PROBES:
		var holder: Node2D = Node2D.new()
		_probe_root.add_child(holder)
		var origin: Vector2 = STAND_DODGE_ORIGIN + Vector2(STAND_DODGE_SPACING * float(i), 0.0)
		var dummy: DummyTarget = _make_dummy()
		dummy.position = origin + PROBE_TARGET_OFFSET
		holder.add_child(dummy)
		var node: Node = TANK_SCENE.instantiate()
		node.set_script(StillRed)
		var probe: EnemyBerserker = node as EnemyBerserker
		var stats: TankStats = RED_STATS.duplicate() as TankStats
		# 見張りで砲台が的から離れると、止まって撃ち始めるのが遅れるので、見張らせない。
		stats.watch_turn_speed_deg = 0.0
		stats.aim_fire_rate = 1.0
		stats.rhythm_stop_chance = 1.0
		probe.stats = stats
		probe.position = origin
		probe.target = dummy
		holder.add_child(probe)
		_stand_dodge_probes.append(probe)
		_stand_dodge_fired.append(false)


## 止まって撃つ1周を始めた赤に、真下から1発だけ撃ちこむ。撃ちこんだ赤のうち、やられた数も数える
## （回避率 60% でも、止まって撃っている間はくじを引かずによけないので、全部に当たる）。
func _watch_stand_dodge() -> void:
	_stand_dodge_hits = 0
	for index: int in _stand_dodge_probes.size():
		if _stand_dodge_fired[index]:
			# 弾が当たってやられた赤は、もう消えている（消えていく途中）。
			if not is_instance_valid(_stand_dodge_probes[index]) \
					or _stand_dodge_probes[index].is_queued_for_deletion():
				_stand_dodge_hits += 1
			continue
		var probe: EnemyBerserker = _stand_dodge_probes[index]
		# 止まる前にやられた赤には撃ちこめない（撃ちこんだ数が足りず NG になる）。
		if not is_instance_valid(probe) or not probe.is_standing():
			continue
		_stand_dodge_fired[index] = true
		_stand_dodge_shots += 1
		var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
		bullet.setup(probe.position + STAND_DODGE_BULLET_OFFSET, Vector2.UP)
		_probe_root.add_child(bullet)


func _dodge_text() -> String:
	var total: int = DODGE_PROBES * maxi(_dodge_round, 1)
	return "%d/%d = %.0f%%・データ %.0f%%" % [_dodge_survived, total,
			float(_dodge_survived) * 100.0 / float(total), RED_STATS.dodge_rate * 100.0]


## 画面の外に、動かない赤と、その右の的と、赤と的の上にある横長の壁の組を縦に並べる。
func _start_bounce_probes() -> void:
	for index: int in BOUNCE_PROBES:
		var holder: Node2D = Node2D.new()
		_probe_root.add_child(holder)
		var origin: Vector2 = BOUNCE_ORIGIN + Vector2(0.0, BOUNCE_SPACING * float(index))
		holder.add_child(_make_wall(origin + BOUNCE_WALL_CENTER_OFFSET, BOUNCE_WALL_SIZE))
		var dummy: DummyTarget = _make_dummy()
		dummy.position = origin + BOUNCE_TARGET_OFFSET
		holder.add_child(dummy)
		var node: Node = TANK_SCENE.instantiate()
		node.set_script(StillRed)
		var probe: EnemyBerserker = node as EnemyBerserker
		var stats: TankStats = RED_STATS.duplicate() as TankStats
		# 見張りで砲台が的から離れると、撃ち始めが遅れるので、見張らせない。周の数をかせぐため、
		# 1周を始めるくじはいつも当たりにする（跳ね返しのくじは、データの率のまま）。
		stats.watch_turn_speed_deg = 0.0
		stats.aim_fire_rate = 1.0
		probe.stats = stats
		probe.position = origin
		probe.target = dummy
		holder.child_entered_tree.connect(_on_bounce_child_entered.bind(index))
		holder.add_child(probe)
		_bounce_probes.append(probe)
		_bounce_targets.append(dummy)
		_bounce_last_shot.append(-INF)
		_bounce_cycle_shots.append(0)
		_bounce_cycle_bounces.append(0)


## 当たり判定だけの壁（画面の外に置くので、見た目はいらない）。center は壁の中心、size は大きさ（px）。
func _make_wall(center: Vector2, size: Vector2) -> StaticBody2D:
	var wall: StaticBody2D = StaticBody2D.new()
	wall.collision_layer = Constants.LAYER_WALL
	wall.collision_mask = 0
	var shape: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = size
	shape.shape = rect
	shape.position = center
	wall.add_child(shape)
	return wall


## 跳ね返しを測る赤が撃った弾を数える。前の弾から BURST_GAP 秒より空いていたら、新しい周の始まり。
func _on_bounce_child_entered(node: Node, index: int) -> void:
	var bullet: Bullet = node as Bullet
	if bullet == null or not _checking:
		return
	if _time - _bounce_last_shot[index] > BURST_GAP:
		_close_bounce_cycle(index)
	_bounce_last_shot[index] = _time
	_bounce_cycle_shots[index] += 1
	var to_target: Vector2 = _bounce_targets[index].global_position - _bounce_probes[index].global_position
	if absf(angle_difference(to_target.angle(), bullet.direction.angle())) > deg_to_rad(BOUNCE_MIN_ANGLE_DEG):
		_bounce_cycle_bounces[index] += 1


## 赤 index のいまの周を数え終える（跳ね返る線だけで撃った周か、まっすぐだけか、混ざったか）。
func _close_bounce_cycle(index: int) -> void:
	var shots: int = _bounce_cycle_shots[index]
	if shots == 0:
		return
	_bounce_cycles += 1
	if _bounce_cycle_bounces[index] == shots:
		_bounce_only_cycles += 1
	elif _bounce_cycle_bounces[index] > 0:
		_bounce_mixed_cycles += 1
	_bounce_cycle_shots[index] = 0
	_bounce_cycle_bounces[index] = 0


func _bounce_text() -> String:
	return "%d 周のうち跳ね返る線だけ %d 周 = %.0f%%・混ざった %d 周・データ %.0f%%" % [
			_bounce_cycles, _bounce_only_cycles,
			float(_bounce_only_cycles) * 100.0 / float(maxi(_bounce_cycles, 1)),
			_bounce_mixed_cycles, RED_STATS.bounce_first_rate * 100.0]


func _stand_dodge_text() -> String:
	return "撃ちこんだ %d 台・当たった %d 台" % [_stand_dodge_shots, _stand_dodge_hits]


func _retreat_text() -> String:
	return "後退の時間 %.0f%%・下がった距離 %.1f マス・下がる間に %d 発" % [
			float(_retreat_frames) * 100.0 / float(maxi(_watch_frames, 1)), _retreat_max_gain,
			_retreat_shots]


func _stop_text() -> String:
	return "止まる1周 %d/%d = %.0f%%・動きながら %d 発・止まって %d 発・止まる間に動いた %d/%d" % [
			_probe_stops, _probe_bursts, float(_probe_stops) * 100.0 / float(maxi(_probe_bursts, 1)),
			_moving_shots, _standing_shots, _standing_moved_frames, _standing_frames]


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
	_spec_check = Check.OK if spec_ok else Check.NG
	# リズム: くじ 100% の赤。どの1周も4発で、拍は 0.5 秒、1周は 2.5 秒。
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
	# 距離: 3台とも的の近くまで来て、そのあとは詰め寄らず、離れすぎもしない。
	var keep_ok: bool = true
	for index: int in _reds.size():
		if _keep_frames[index] == 0 or _min_tiles[index] < KEEP_MIN_TILES \
				or float(_keep_ok_frames[index]) < float(_keep_frames[index]) * KEEP_MIN_RATIO:
			keep_ok = false
	_keep_check = Check.OK if keep_ok else Check.NG
	# 止まる: くじの割合がデータどおりで、止まる1周の間は動かず、ふだんは動きながら撃っている。
	var stop_ratio: float = float(_probe_stops) / float(maxi(_probe_bursts, 1))
	_stop_check = Check.OK if (stop_ratio >= STOP_MIN_RATIO and stop_ratio <= STOP_MAX_RATIO
			and _standing_moved_frames == 0 and _moving_shots > _standing_shots) else Check.NG
	# 後退: ときどき的から離れるほうへ下がり、下がる間も撃つ。
	_retreat_check = Check.OK if (_retreat_max_gain >= RETREAT_MIN_GAIN_TILES
			and _retreat_shots > 0) else Check.NG
	# 壁ぎわ: 砲身の先が壁にかかって撃てない拍を飛ばして、止まって撃つ1周を終えられる（固まらない）。
	_wall_check = Check.OK if (_wall_stands >= WALL_MIN_STANDS
			and _wall_stand_max <= WALL_STAND_MAX_SECONDS) else Check.NG
	# 回避率: まっすぐ飛んでくる弾を、データの率くらいでよける。
	var dodge_ratio: float = float(_dodge_survived) / float(DODGE_PROBES * DODGE_ROUNDS)
	_dodge_check = Check.OK if (_dodge_round >= DODGE_ROUNDS and dodge_ratio >= DODGE_MIN_RATIO
			and dodge_ratio <= DODGE_MAX_RATIO) else Check.NG
	# 止まるとよけない: どの赤も止まって撃ち始め、そこへ撃ちこんだ弾を1台もよけない。
	_stand_dodge_check = Check.OK if (_stand_dodge_shots == STAND_DODGE_PROBES
			and _stand_dodge_hits == STAND_DODGE_PROBES) else Check.NG
	# 跳ね返し: 1周ごとのくじで、跳ね返る線だけで撃つ周と、まっすぐ撃つ周に分かれる（途中で混ざらない）。
	# 撃っている途中の周も、そこまでの弾で数える。
	for index: int in _bounce_probes.size():
		_close_bounce_cycle(index)
	var bounce_ratio: float = float(_bounce_only_cycles) / float(maxi(_bounce_cycles, 1))
	_bounce_check = Check.OK if (_bounce_cycles >= BOUNCE_MIN_CYCLES and _bounce_mixed_cycles == 0
			and bounce_ratio >= BOUNCE_MIN_RATIO and bounce_ratio <= BOUNCE_MAX_RATIO) else Check.NG
	print(("赤の確認: 性能 %s（%s） / リズム %s（%s） / くじ %s（%s） / 距離 %s（%s） / 止まる %s（%s）"
			+ " / 後退 %s（%s） / 壁ぎわ %s（%s） / 回避率 %s（%s） / 止まるとよけない %s（%s）"
			+ " / 跳ね返し %s（%s）") % [
			CHECK_PLAIN[_spec_check], _spec_text(), CHECK_PLAIN[_rhythm_check], _rhythm_text,
			CHECK_PLAIN[_lottery_check], _lottery_text, CHECK_PLAIN[_keep_check], _keep_text(),
			CHECK_PLAIN[_stop_check], _stop_text(), CHECK_PLAIN[_retreat_check], _retreat_text(),
			CHECK_PLAIN[_wall_check], _wall_text(), CHECK_PLAIN[_dodge_check], _dodge_text(),
			CHECK_PLAIN[_stand_dodge_check], _stand_dodge_text(), CHECK_PLAIN[_bounce_check], _bounce_text()])
	for child: Node in _probe_root.get_children():
		child.queue_free()
	_probes.clear()
	_dodge_probes.clear()
	_stand_dodge_probes.clear()
	_stand_dodge_fired.clear()
	_bounce_probes.clear()
	_bounce_targets.clear()
	_start_play(15)
