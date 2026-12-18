class_name RidePlayer
extends Player
## スペシャルモードの自機。敵の色の戦車に、自分が乗って動かす（性能と決まりは RideTank）。
## ・性能: ride_type の色の敵のデータから作る。操作は自機と同じ（砲台はカーソルへすぐ向く）
## ・見た目: その色の敵と同じ（砲身の形、黄の地雷箱、灰＋茶の2色、金の光沢、ダークレッドのオーラ）。
##   同じ色の敵と見分けられるよう、頭上に「1P」を出す
## ・橙に乗ると、敵の橙（EnemyShotgun）と同じく、3方向に同時に撃つ
## 敵の AI の動き（白の透明・赤のリズム撃ち・黒の先読みなど）は付かない。
## ride_type が空か、乗れない色のときは、ふつうの自機と同じになる。

## 敵のシーンの中で、どの戦車にもある絵のノード（これ以外の子が、その色だけの飾り）。
const BASE_BODY_CHILDREN: Array[StringName] = [&"BodySprite"]
## 灰＋茶の、車体の後ろ半分の絵のノード名（EnemyGrayBrown と同じ）。
const REAR_SPRITE_NAME: StringName = &"RearSprite"

## 乗る色（"yellow" など）。ツリーに入れる前に入れる。
@export var ride_type: String = ""


func _ready() -> void:
	var source: Tank = RideTank.make_enemy(ride_type)
	if source != null:
		stats = RideTank.make_stats(ride_type)
		_copy_look(source)
		show_number_label = true
	super()
	if source == null:
		return
	# 命中率の高い色は、弾の通り道を跳ね返りの先まで見せる（設定でオフにできる。RideAimLine）。
	var guide: RideAimLine = _aim_line as RideAimLine
	if guide != null:
		guide.tank = self
		guide.smart = RideTank.has_smart_aim(ride_type)
		guide.max_bounces = stats.max_bounces
	# 金の光沢とダークレッドのオーラは、敵のスクリプトが付けているので、同じ部品をここでも付ける。
	if source is EnemyTrickster:
		GoldShine.apply(_body_sprite, _turret_sprite)
	if source is EnemyDarkred:
		DarkredAura.attach(self)
	source.free()


## 1回ぶん（fan_shots 発）の空きがないと撃てない（橙。半端な扇形にしないため）。
func can_fire() -> bool:
	if not super():
		return false
	return stats.fan_shots <= 1 or _live_bullets + stats.fan_shots <= stats.max_bullets


## 橙に乗っているときは、砲台の向きと、その左右へ fan_angle_deg 度ずつ開いた向きへ同時に撃つ。
## 真ん中の弾を出せなければ（砲身の先が壁の中）、1発も撃たない。左右は、出せるものだけ出す。
func try_fire() -> bool:
	if stats.fan_shots <= 1:
		return super()
	if not can_fire():
		return false
	var center_angle: float = _turret.global_rotation
	var bullets: Array[Bullet] = []
	if not _fire_fan_bullet(bullets):
		return false
	var side_count: int = floori(float(stats.fan_shots - 1) * 0.5)
	for step: int in range(1, side_count + 1):
		for side: float in [1.0, -1.0]:
			# 弾を出す場所（砲身の先）は砲台の向きで決まるので、弾ごとに砲台をその向きへ向けてから出す。
			_turret.global_rotation = center_angle + deg_to_rad(stats.fan_angle_deg) * float(step) * side
			_fire_fan_bullet(bullets)
	_turret.global_rotation = center_angle
	# 同時に撃った弾は、砲身の先で重なっているので、たがいに当たらないようにする（当たると、撃った瞬間に消える）。
	for index: int in bullets.size():
		for other_index: int in range(index + 1, bullets.size()):
			bullets[index].add_collision_exception_with(bullets[other_index])
			bullets[other_index].add_collision_exception_with(bullets[index])
	Sfx.play(self, _get_fire_sound())
	_fire_cooldown = stats.fire_interval
	return true


## いまの砲台の向きへ、弾を1発出す。出せたら（砲身が重なった敵に命中させたときも）true。
func _fire_fan_bullet(bullets: Array[Bullet]) -> bool:
	var shoot_dir: Vector2 = Vector2.from_angle(_turret.global_rotation)
	var obstacle: Object = _find_muzzle_obstacle()
	if obstacle is Tank:
		(obstacle as Tank).take_hit()
		Vfx.spawn_muzzle_puff(get_parent(), _muzzle.global_position, shoot_dir)
		return true
	if obstacle != null:
		return false
	var bullet: Bullet = BULLET_SCENE.instantiate() as Bullet
	bullet.setup(_muzzle.global_position, shoot_dir, stats.max_bounces, stats.bullet_speed)
	bullet.from_enemy = false
	BulletPathAvoid.mark_shot(bullet, stats)
	bullet.tree_exited.connect(_on_bullet_removed)
	get_parent().add_child(bullet)
	Vfx.spawn_muzzle_puff(get_parent(), _muzzle.global_position, shoot_dir)
	_live_bullets += 1
	bullets.append(bullet)
	return true


## source（その色の敵）の飾りと砲口の位置を、自分へ移す。
func _copy_look(source: Tank) -> void:
	_move_children(source.get_node(^"Body"), _body, BASE_BODY_CHILDREN)
	_move_children(source.get_node(^"Turret/TurretSprite"), _turret_sprite, [])
	_muzzle.position = (source.get_node(^"Turret/Muzzle") as Node2D).position
	var two_tone: EnemyGrayBrown = source as EnemyGrayBrown
	var rear: Sprite2D = _body.get_node_or_null(NodePath(REAR_SPRITE_NAME)) as Sprite2D
	if two_tone != null and rear != null:
		rear.modulate = two_tone.rear_color


## from の子のうち、skip に無いものを to へ移す。
static func _move_children(from: Node, to: Node, skip: Array[StringName]) -> void:
	for child: Node in from.get_children():
		if skip.has(child.name):
			continue
		from.remove_child(child)
		child.owner = null
		to.add_child(child)
