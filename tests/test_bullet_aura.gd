extends Node2D
## 弾の目印（BulletAura。仕様書 5-2）の確認用。始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・色: 1P〜4P が撃った弾に、画面の戦車と同じ色の目印が付く。乗っている戦車（散弾）の弾も、全部に自機の色の目印が付く
## ・敵の弾: 敵（灰と、散弾の橙）の弾と、だれが撃ったか分からない弾には、目印が付かない
## ・形: 目印は弾の絵より下に描かれ、当たり判定を変えず、決めた大きさをこえない。外側の線は、紺だけクリーム色
## ・向き: 壁で跳ね返ると、目印も弾と同じ向きになる。高速弾の目印は、長い絵に合わせて長い

enum Check { WAITING, OK, NG }

const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const RIDE_PLAYER_SCENE: PackedScene = preload("res://scenes/ride_player.tscn")
const GRAY_SCENE: PackedScene = preload("res://scenes/enemy_gray.tscn")
const ORANGE_SCENE: PackedScene = preload("res://scenes/enemy_orange.tscn")
const BULLET_SCENE: PackedScene = preload("res://scenes/bullet.tscn")
const FAN_TYPE: String = "orange"
const PLAYER_NUMBERS: Array[int] = [1, 2, 3, 4]
const SHOOTER_POSITION: Vector2 = Vector2(200.0, 288.0)
const BULLET_POSITION: Vector2 = Vector2(300.0, 288.0)
## 跳ね返りを見る壁の場所と大きさ（px）と、壁へ向かう弾の向き。
const WALL_POSITION: Vector2 = Vector2(500.0, 288.0)
const WALL_SIZE: Vector2 = Vector2(32.0, 320.0)
const SLANT: Vector2 = Vector2(1.0, 0.4)
## 目印の大きさの上限（px。x が進む向き、y が横）。これより大きいと、当たり判定（半径 5px）より大きく見えすぎる。
const MAX_OUTLINE_SIZE: Vector2 = Vector2(24.0, 16.0)
## 高速弾の速さ（px/秒）と、ふつうの弾より長いとみなす倍率。
const FAST_SPEED: float = 352.0
const LONGER_RATE: float = 1.2
## 向きが同じとみなす差（ラジアン）と、跳ね返りを待つ長さ（秒）。
const ANGLE_MARGIN: float = 0.001
const BOUNCE_WAIT_SECONDS: float = 3.0
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)

var _label: Label = null


func _ready() -> void:
	_label = Label.new()
	_label.position = LABEL_POSITION
	add_child(_label)
	var colors: Check = _result(await _check_colors(), "色")
	var enemies: Check = _result(await _check_enemies(), "敵の弾")
	var shape: Check = _result(await _check_shape(), "形")
	var turn: Check = _result(await _check_turn(), "向き")
	_label.text = "弾の目印の確認: 色 %s / 敵の弾 %s / 形 %s / 向き %s" % [
			CHECK_PLAIN[colors], CHECK_PLAIN[enemies], CHECK_PLAIN[shape], CHECK_PLAIN[turn]]
	print(_label.text)


func _check_colors() -> bool:
	var ok: bool = true
	var seen: Array[Color] = []
	for number: int in PLAYER_NUMBERS:
		var player: Player = PLAYER_SCENE.instantiate() as Player
		player.player_number = number
		var bullets: Array[Bullet] = await _fire(player)
		var color: Color = _tank_color(player)
		ok = _expect(bullets.size() == 1 and _has_mark(bullets[0], color)
				and bullets[0].shooter_id == player.get_instance_id(), "%dP の弾の目印" % number) and ok
		ok = _expect(not seen.has(color), "%dP の色がほかの人とちがう" % number) and ok
		seen.append(color)
		await _clear()
	var fan: RidePlayer = RIDE_PLAYER_SCENE.instantiate() as RidePlayer
	fan.ride_type = FAN_TYPE
	var fan_bullets: Array[Bullet] = await _fire(fan)
	var marked: int = fan_bullets.filter(func(bullet: Bullet) -> bool:
		return _has_mark(bullet, _tank_color(fan))).size()
	ok = _expect(fan_bullets.size() > 1 and marked == fan_bullets.size(),
			"散弾の戦車の弾 %d 発のうち目印 %d" % [fan_bullets.size(), marked]) and ok
	await _clear()
	return ok


func _check_enemies() -> bool:
	var ok: bool = true
	for scene: PackedScene in [GRAY_SCENE, ORANGE_SCENE]:
		var enemy: Tank = scene.instantiate() as Tank
		var bullets: Array[Bullet] = await _fire(enemy)
		var plain: int = bullets.filter(func(bullet: Bullet) -> bool: return _mark(bullet) == null).size()
		ok = _expect(not bullets.is_empty() and plain == bullets.size(),
				"敵の弾 %d 発のうち目印なし %d" % [bullets.size(), plain]) and ok
		await _clear()
	var unknown: Bullet = _add_bullet(Vector2.RIGHT, Color.TRANSPARENT)
	ok = _expect(_mark(unknown) == null and unknown.shooter_id == 0, "だれの弾か分からない弾") and ok
	await _clear()
	return ok


func _check_shape() -> bool:
	var marked: Bullet = _add_bullet(Vector2.RIGHT, Player.PLAYER_COLORS[2])
	var plain: Bullet = _add_bullet(Vector2.LEFT, Color.TRANSPARENT)
	var aura: BulletAura = _mark(marked)
	if not _expect(aura != null, "目印がある"):
		return false
	var ok: bool = _expect(aura.get_index() == 0 and aura.z_as_relative and aura.z_index < 0, "弾の絵より下に描く")
	var shape: CircleShape2D = (marked.get_node("CollisionShape2D") as CollisionShape2D).shape as CircleShape2D
	ok = _expect(is_equal_approx(shape.radius, Bullet.RADIUS) and marked.collision_layer == plain.collision_layer
			and marked.collision_mask == plain.collision_mask and aura.get_child_count() == 0,
			"当たり判定は変わらない") and ok
	var size: Vector2 = aura.get_outline_size()
	ok = _expect(size.x <= MAX_OUTLINE_SIZE.x and size.y <= MAX_OUTLINE_SIZE.y and size.y > Bullet.RADIUS * 2.0,
			"大きさ %s" % size) and ok
	var lines: Array[Color] = []
	for number: int in [2, 3, 4]:
		lines.append(BulletAura.edge_color(Player.PLAYER_COLORS[number]))
	ok = _expect(lines == [BulletAura.EDGE_DARK, BulletAura.EDGE_DARK, BulletAura.EDGE_LIGHT],
			"外側の線は紺だけクリーム色") and ok
	await _clear()
	return ok


func _check_turn() -> bool:
	var wall: StaticBody2D = StaticBody2D.new()
	wall.collision_layer = Constants.LAYER_WALL
	wall.collision_mask = 0
	wall.position = WALL_POSITION
	var box: RectangleShape2D = RectangleShape2D.new()
	box.size = WALL_SIZE
	var wall_shape: CollisionShape2D = CollisionShape2D.new()
	wall_shape.shape = box
	wall.add_child(wall_shape)
	add_child(wall)
	var bullet: Bullet = _add_bullet(SLANT, Player.PLAYER_COLORS[3])
	var aura: BulletAura = _mark(bullet)
	await _frames(2)
	var ok: bool = _expect(aura != null and _same_angle(aura.rotation, SLANT.angle()), "撃ったときの向き")
	var bounced: Array[bool] = [false]
	bullet.bounced.connect(func() -> void: bounced[0] = true)
	var waited: float = 0.0
	while is_instance_valid(bullet) and not bounced[0] and waited < BOUNCE_WAIT_SECONDS:
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
	# 目印は、絵を描くコマ（_process）で向きを合わせるので、少し待ってから見る。
	await _frames(2)
	ok = _expect(bounced[0] and is_instance_valid(bullet) and bullet.direction.x < 0.0
			and _same_angle(aura.rotation, bullet.direction.angle()), "跳ね返ったあとの向き") and ok
	wall.queue_free()
	await _clear()
	var normal: BulletAura = _mark(_add_bullet(Vector2.RIGHT, Player.PLAYER_COLORS[2]))
	var fast_bullet: Bullet = _add_bullet(Vector2.LEFT, Player.PLAYER_COLORS[2], FAST_SPEED)
	var fast: BulletAura = _mark(fast_bullet)
	ok = _expect(fast_bullet.is_fast() and fast != null and normal != null
			and fast.get_outline_size().x > normal.get_outline_size().x * LONGER_RATE
			and is_equal_approx(fast.get_outline_size().y, normal.get_outline_size().y), "高速弾の目印は長い") and ok
	await _clear()
	return ok


## tank を置いて、右へ1回撃たせる。出た弾を返す。
func _fire(tank: Tank) -> Array[Bullet]:
	tank.position = SHOOTER_POSITION
	add_child(tank)
	# 操作や AI で動かないように止めてから、右へ向けて撃つ。
	tank.set_physics_process(false)
	await _frames(2)
	tank.aim_turret_at(tank.global_position + Vector2.RIGHT)
	tank.try_fire()
	var bullets: Array[Bullet] = []
	for node: Node in get_tree().get_nodes_in_group(Bullet.GROUP):
		bullets.append(node as Bullet)
	return bullets


## 画面に出ている戦車の色（車体の絵に掛けている色）。
func _tank_color(tank: Tank) -> Color:
	return (tank.get(&"_body_sprite") as Sprite2D).modulate


func _add_bullet(direction: Vector2, color: Color, speed: float = Bullet.SPEED) -> Bullet:
	var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
	bullet.setup(BULLET_POSITION, direction, Bullet.MAX_BOUNCES, speed)
	bullet.aura_color = color
	add_child(bullet)
	# 置いただけの弾どうしがぶつからないよう、跳ね返りを見るとき以外は止めておく。
	bullet.set_physics_process(direction == SLANT)
	return bullet


func _mark(bullet: Bullet) -> BulletAura:
	return bullet.get_node_or_null(BulletAura.NODE_NAME) as BulletAura


func _has_mark(bullet: Bullet, color: Color) -> bool:
	var aura: BulletAura = _mark(bullet)
	return aura != null and aura.get_color().is_equal_approx(color) and not bullet.from_enemy


func _same_angle(one: float, other: float) -> bool:
	return absf(angle_difference(one, other)) < ANGLE_MARGIN


func _clear() -> void:
	for child: Node in get_children():
		if child is Tank or child is Bullet:
			child.queue_free()
	await _frames(2)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame
		await get_tree().process_frame


func _expect(ok: bool, what: String) -> bool:
	if not ok:
		print("    だめ: %s" % what)
	return ok


func _result(ok: bool, label: String) -> Check:
	if not ok:
		print("  %s: NG" % label)
	return Check.OK if ok else Check.NG
