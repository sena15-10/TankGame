extends Node2D
## 「色の戦車に乗る土台」の確認用（スペシャルモード。scripts/ride_tank.gd・scripts/ride_player.gd）。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・性能: 15色とも、速さ・弾の数・弾の速さ・跳ね返り・撃つ間隔・色が、その色の敵のデータと同じ。
##   動かない色（灰・黄緑・水色）は 1.5 マス/秒、地雷 0 個の色は自機と同じ数。AI だけの数値は自機のまま
## ・見た目: 面に置くと、1P がその色の戦車になり、頭上に「1P」が出て、砲口の位置が敵と同じ。
##   青の砲身・黄の地雷箱・灰＋茶の後ろ半分・ダークレッドのオーラが付く
## ・橙: 1回撃つと 3 発出て、もう1回で 6 発。7 発目は出ない
## ・黄: 地雷を 4 個置けて、5 個目は置けない
## ・ふつう: 乗る色を入れなければ、今までどおりの自機（RidePlayer ではない）
## ・命中率: ねらい撃ち率 80% 以上の 6 色（黒・白・灰＋茶・ピンク・金・ダークレッド）だけが「命中率の高い色」
## 調べ終わると、敵のいない面で、色の戦車を動かして確かめられる。
## [←][→] 乗る色を変える（WASD で動く・左クリックで撃つ・右クリックで地雷）

enum Check { WAITING, OK, NG }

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
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
## 動かない色・命中率の高い色（確かめる答え）。
const STILL_TYPES: Array[String] = ["gray", "lime", "cyan"]
const SMART_TYPES: Array[String] = ["black", "white", "graybrown", "pink", "gold", "darkred"]
const MIN_SPEED: float = 48.0
## 橙の弾が開くのを待つフレーム数。
const SPREAD_FRAMES: int = 10
const CHECK_NAMES: Array[String] = ["性能", "見た目", "橙", "黄", "ふつう", "命中率"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]
const FONT_SIZE: int = 14
const TEXT_POSITION: Vector2 = Vector2(8.0, 4.0)
const HELP_TEXT: String = "[←][→] 乗る色を変える   いま: %s"

var _world: World = null
var _label: Label = null
var _result_text: String = ""
var _type_index: int = 0
var _auto_done: bool = false
var _notes: Array[String] = []


func _ready() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = TEXT_POSITION
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	layer.add_child(_label)
	var checks: Array[Check] = [_check_stats(), await _check_look(), await _check_orange(),
			await _check_yellow(), await _check_plain(), _check_smart()]
	var parts: PackedStringArray = PackedStringArray()
	for index: int in checks.size():
		parts.append("%s %s" % [CHECK_NAMES[index], CHECK_TEXT[checks[index]]])
	_result_text = "色の戦車に乗る土台の確認: " + "   ".join(parts)
	print(_result_text)
	if not _notes.is_empty():
		print("  NG の内容: " + " / ".join(_notes))
	_auto_done = true
	await _build(Constants.ENEMY_ORDER[_type_index], true)


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if not _auto_done or key_event == null or not key_event.pressed or key_event.echo:
		return
	var step: int = 0
	if key_event.physical_keycode == KEY_RIGHT:
		step = 1
	elif key_event.physical_keycode == KEY_LEFT:
		step = -1
	if step == 0:
		return
	_type_index = wrapi(_type_index + step, 0, Constants.ENEMY_ORDER.size())
	_build(Constants.ENEMY_ORDER[_type_index], true)


## 敵のいない面を作り、1P を type の色の戦車にする。playable が false なら、自機を止めておく（調べている間）。
func _build(type: String, playable: bool) -> void:
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	var data: StageData = StageLoader.parse("\n".join(STAGE_LINES), "test_ride_tank")
	_world = World.new()
	_world.ride_type = type
	add_child(_world)
	_world.build(data)
	_world.player.set_physics_process(playable)
	if playable:
		_label.text = _result_text + "\n" + HELP_TEXT % Constants.ENEMY_LABELS.get(type, "自機")
	await get_tree().physics_frame


func _note(text: String) -> Check:
	_notes.append(text)
	return Check.NG


func _check_stats() -> Check:
	for type: String in Constants.ENEMY_ORDER:
		var source: TankStats = RideTank.enemy_stats(type)
		var stats: TankStats = RideTank.make_stats(type)
		if source == null or stats == PLAYER_STATS:
			return _note("%s のデータが読めない" % type)
		var speed: float = MIN_SPEED if STILL_TYPES.has(type) else source.move_speed
		var mines: int = source.max_mines if source.max_mines > 0 else PLAYER_STATS.max_mines
		if (not is_equal_approx(stats.move_speed, speed) or stats.max_mines != mines
				or stats.max_bullets != source.max_bullets or stats.max_bounces != source.max_bounces
				or not is_equal_approx(stats.bullet_speed, source.bullet_speed)
				or not is_equal_approx(stats.fire_interval, source.fire_interval)
				or stats.body_color != source.body_color or stats.fan_shots != source.fan_shots):
			return _note("%s の性能が敵とちがう" % type)
		if (not is_equal_approx(stats.aim_fire_rate, PLAYER_STATS.aim_fire_rate)
				or not is_equal_approx(stats.move_sound_volume_db, PLAYER_STATS.move_sound_volume_db)):
			return _note("%s に AI の数値が写っている" % type)
	# 元のデータを書きかえていないこと。
	if not is_equal_approx(PLAYER_STATS.move_speed, 96.0) or PLAYER_STATS.max_mines != 2:
		return _note("自機のデータが変わった")
	return Check.OK


func _check_look() -> Check:
	for type: String in Constants.ENEMY_ORDER:
		await _build(type, false)
		var player: RidePlayer = _world.player as RidePlayer
		if player == null or player.ride_type != type:
			return _note("%s: RidePlayer でない" % type)
		var enemy: Tank = RideTank.make_enemy(type)
		var muzzle: Vector2 = (enemy.get_node(^"Turret/Muzzle") as Node2D).position
		var body_extra: int = enemy.get_node(^"Body").get_child_count()
		var turret_extra: int = enemy.get_node(^"Turret/TurretSprite").get_child_count()
		enemy.free()
		if (player.get_node(^"Turret/Muzzle") as Node2D).position != muzzle:
			return _note("%s: 砲口の位置" % type)
		if (player.get_node(^"Body").get_child_count() != body_extra
				or player.get_node(^"Turret/TurretSprite").get_child_count() != turret_extra):
			return _note("%s: 飾りの数" % type)
		if player.get_node_or_null(^"NumberLabel") == null:
			return _note("%s: 1P の表示がない" % type)
		# 金は、色を掛けずにシェーダーでぬる（GoldShine）ので、色は比べない。
		if type != "gold" and (player.get_node(^"Body/BodySprite") as Sprite2D).modulate != player.stats.body_color:
			return _note("%s: 車体の色" % type)
		if type == "darkred" and player.get_node_or_null(NodePath(DarkredAura.NODE_NAME)) == null:
			return _note("ダークレッドのオーラがない")
		if type == "gold" and (player.get_node(^"Body/BodySprite") as Sprite2D).material == null:
			return _note("金の光沢がない")
		if type == "graybrown":
			var rear: Sprite2D = player.get_node_or_null(^"Body/RearSprite") as Sprite2D
			if rear == null or rear.modulate == Color.WHITE:
				return _note("灰＋茶の後ろ半分")
	return Check.OK


func _bullet_count() -> int:
	var count: int = 0
	for node: Node in get_tree().get_nodes_in_group(Bullet.GROUP):
		if not node.is_queued_for_deletion():
			count += 1
	return count


func _check_orange() -> Check:
	await _build("orange", false)
	var player: Player = _world.player
	player.aim_turret_at(player.global_position + Vector2(100.0, 0.0))
	if not player.try_fire() or _bullet_count() != 3:
		return _note("橙の1回目が 3 発でない（%d 発）" % _bullet_count())
	# 3 発がたがいに当たって消えず、開いて飛ぶこと（2回目は、1回目の弾が砲口から離れてから撃つ）。
	for frame: int in SPREAD_FRAMES:
		await get_tree().physics_frame
	if _bullet_count() != 3:
		return _note("橙の弾が、撃ったあとに消えた（%d 発）" % _bullet_count())
	player.update_fire_cooldown(player.stats.fire_interval)
	if not player.try_fire() or _bullet_count() != 6:
		return _note("橙の2回目で 6 発にならない（%d 発）" % _bullet_count())
	player.update_fire_cooldown(player.stats.fire_interval)
	if player.try_fire() or _bullet_count() != 6:
		return _note("橙が 7 発目を撃てた")
	return Check.OK


func _check_yellow() -> Check:
	await _build("yellow", false)
	var player: Player = _world.player
	for number: int in 4:
		if not player.try_place_mine():
			return _note("黄が地雷を %d 個目で置けない" % (number + 1))
	return Check.OK if not player.try_place_mine() else _note("黄が地雷を 5 個置けた")


func _check_plain() -> Check:
	await _build("", false)
	var player: Player = _world.player
	if player is RidePlayer or player.stats != PLAYER_STATS:
		return _note("乗る色が空なのに、ふつうの自機でない")
	return Check.OK if player.get_node_or_null(^"NumberLabel") == null else _note("1人なのに 1P が出た")


func _check_smart() -> Check:
	for type: String in Constants.ENEMY_ORDER:
		if RideTank.has_smart_aim(type) != SMART_TYPES.has(type):
			return _note("%s の命中率の判定" % type)
	return Check.OK
