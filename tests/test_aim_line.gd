extends Node2D
## エイム線（自機の砲口からマウスカーソルまでの点線）の確認用。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・つくり: 自機に AimLine があり、砲口につながっている。画面の座標で描き（top_level）、
##   戦車と弾より下に描く。点は不透明
## ・線: いくつかの向きで、最初の点が砲口・最後の点がカーソルの手前の点の間隔以内・点の間隔がそろっていて、
##   すべて砲口とカーソルを結ぶまっすぐな線の上にある
## ・後ろ: カーソルが砲口より後ろ（自機の上）にあるときは点を出さない
## ・通り抜け: 線の上に壁と戦車を置いても、線は途中で止まらない（透明な白の場所がばれないため）
## 調べ終わると、自機を WASD で動かし、マウスを動かして点線がカーソルについてくるかを目で見られる。

enum Check { WAITING, OK, NG }

const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
## 戦車と弾の描く順番（scenes/tank.tscn と scenes/bullet.tscn の z_index）。線はこれより下に描く。
const TANK_Z_INDEX: int = 1
const BULLET_Z_INDEX: int = 2
## 線を調べるカーソルの位置（自機からのずれ, px）。右・左上・下の遠く・ななめの近く。
const AIM_OFFSETS: Array[Vector2] = [
	Vector2(200.0, 0.0), Vector2(-150.0, -120.0), Vector2(0.0, 250.0), Vector2(40.0, 40.0),
]
## 砲口より後ろ（自機の中心と砲口の間）に置くカーソルの、自機からのずれ（px）。
const BEHIND_OFFSET: Vector2 = Vector2(5.0, 0.0)
## 通り抜けを調べる向き（自機からのずれ, px）と、その線の上に置く壁・戦車の場所（線の長さに対する割合）。
const THROUGH_OFFSET: Vector2 = Vector2(300.0, 0.0)
const WALL_AT: float = 0.4
const TANK_AT: float = 0.7
## 壁の大きさ（px）。1 マス。
const WALL_SIZE: float = 32.0
## 位置や間隔のずれを、ここまで許す（px）。
const POSITION_TOLERANCE: float = 0.01
const FONT_SIZE: int = 15
const TEXT_POSITION: Vector2 = Vector2(8.0, 8.0)
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _player: Player = null
var _label: Label = null


func _ready() -> void:
	_label = Label.new()
	_label.position = TEXT_POSITION
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	add_child(_label)
	_player = PLAYER_SCENE.instantiate() as Player
	_player.position = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE),
			float(Constants.STAGE_ROWS * Constants.TILE_SIZE)) / 2.0
	add_child(_player)
	# 調べている間は、自機がマウスのほうへ砲台を向け直さないよう止めておく。
	_player.set_physics_process(false)
	await get_tree().physics_frame
	var aim_line: AimLine = _player.get_node_or_null(^"AimLine") as AimLine
	var build: Check = _check_build(aim_line)
	var line: Check = Check.NG
	var behind: Check = Check.NG
	var through: Check = Check.NG
	if build == Check.OK:
		line = _check_lines(aim_line)
		behind = _check_behind(aim_line)
		through = await _check_through(aim_line)
	var text: String = "エイム線の確認: つくり %s   線 %s   後ろ %s   通り抜け %s" % [
		CHECK_TEXT[build], CHECK_TEXT[line], CHECK_TEXT[behind], CHECK_TEXT[through]]
	print(text)
	_label.text = text + "\nWASD で動いて、マウスを動かすと点線がカーソルについてくる"
	_player.set_physics_process(true)


func _check_build(aim_line: AimLine) -> Check:
	if aim_line == null or aim_line.muzzle == null:
		return Check.NG
	var muzzle_ok: bool = aim_line.muzzle == _player.get_node(^"Turret/Muzzle")
	var below: bool = (not aim_line.z_as_relative and aim_line.z_index < TANK_Z_INDEX
			and aim_line.z_index < BULLET_Z_INDEX)
	var opaque: bool = is_equal_approx(aim_line.dot_color.a, 1.0)
	return Check.OK if (muzzle_ok and aim_line.top_level and below and opaque) else Check.NG


## 自機の砲台をカーソルへ向けてから、そのときの砲口と向きで点を求める。
func _dots_toward(aim_line: AimLine, target: Vector2) -> PackedVector2Array:
	_player.aim_turret_at(target)
	return aim_line.get_dot_positions(
			aim_line.muzzle.global_position, target, aim_line.muzzle.global_transform.x)


func _check_lines(aim_line: AimLine) -> Check:
	for offset: Vector2 in AIM_OFFSETS:
		var target: Vector2 = _player.global_position + offset
		var dots: PackedVector2Array = _dots_toward(aim_line, target)
		if not _is_straight_line(dots, aim_line.muzzle.global_position, target, aim_line.dot_spacing):
			return Check.NG
	return Check.OK


func _is_straight_line(dots: PackedVector2Array, from: Vector2, to: Vector2, spacing: float) -> bool:
	if dots.is_empty() or dots[0].distance_to(from) > POSITION_TOLERANCE:
		return false
	if dots[dots.size() - 1].distance_to(to) > spacing:
		return false
	for i: int in range(1, dots.size()):
		if absf(dots[i].distance_to(dots[i - 1]) - spacing) > POSITION_TOLERANCE:
			return false
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(dots[i], from, to)
		if dots[i].distance_to(closest) > POSITION_TOLERANCE:
			return false
	return true


func _check_behind(aim_line: AimLine) -> Check:
	# 砲台は前の向きのまま（右）で、カーソルだけを自機の中心と砲口の間に置く。
	_player.aim_turret_at(_player.global_position + THROUGH_OFFSET)
	var dots: PackedVector2Array = aim_line.get_dot_positions(aim_line.muzzle.global_position,
			_player.global_position + BEHIND_OFFSET, aim_line.muzzle.global_transform.x)
	return Check.OK if dots.is_empty() else Check.NG


func _check_through(aim_line: AimLine) -> Check:
	var target: Vector2 = _player.global_position + THROUGH_OFFSET
	var before: PackedVector2Array = _dots_toward(aim_line, target)
	var from: Vector2 = aim_line.muzzle.global_position
	var wall: StaticBody2D = StaticBody2D.new()
	wall.collision_layer = Constants.LAYER_WALL
	var shape: CollisionShape2D = CollisionShape2D.new()
	var rect: RectangleShape2D = RectangleShape2D.new()
	rect.size = Vector2(WALL_SIZE, WALL_SIZE)
	shape.shape = rect
	wall.add_child(shape)
	wall.position = from.lerp(target, WALL_AT)
	add_child(wall)
	var tank: Player = PLAYER_SCENE.instantiate() as Player
	tank.position = from.lerp(target, TANK_AT)
	tank.process_mode = Node.PROCESS_MODE_DISABLED
	# 透明な白と同じく、見えなくしておく。
	tank.visible = false
	add_child(tank)
	await get_tree().physics_frame
	var after: PackedVector2Array = _dots_toward(aim_line, target)
	wall.queue_free()
	tank.queue_free()
	return Check.OK if (after == before and _is_straight_line(after, from, target, aim_line.dot_spacing)) \
			else Check.NG
