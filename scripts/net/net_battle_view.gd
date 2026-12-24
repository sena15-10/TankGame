class_name NetBattleView
extends RefCounted
## 参加する側の面に、ホストから届いた出来事（NetBattle.Event）を見せる。
## ここで出す弾と地雷（NetBullet・NetMine）は見せるだけで、何も壊さない。壊れる・消えるは、すべて届いた知らせで行う。
## 知らない番号の知らせは無視する（面のクリアで弾と地雷を先に消したあとに、「消えた」が届くことがあるため）。

const BULLET_SCENE: PackedScene = preload("res://scenes/net_bullet.tscn")
const MINE_SCENE: PackedScene = preload("res://scenes/net_mine.tscn")
## 弾の速さ（px/秒）と跳ね返る回数の上限。こわれた値で、おかしな弾が出ないように。
const MAX_SPEED: float = 2000.0
const MAX_BOUNCES: int = 16

var _world: World = null
var _tanks: Dictionary[int, Tank] = {}
var _walls: Array[BreakableWall] = []
## 番号 → 見せている弾・地雷。
var _shown: Dictionary[int, Node2D] = {}
## ホストの面が動いているか。
var _running: bool = true


func _init(world: World, tanks: Dictionary[int, Tank]) -> void:
	_world = world
	# NetPlay が次の面で中身を入れかえても、この面の戦車のままにする。
	_tanks = tanks.duplicate()
	_walls = NetBattleHost.list_walls(world)


## 出来事を1つ見せる。values は NetBattle.is_valid で確かめたもの。late は、何秒前の出来事か。
func apply(event: NetBattle.Event, values: PackedFloat32Array, late: float = 0.0) -> void:
	if not is_instance_valid(_world) or not _world.is_inside_tree():
		return
	var id: int = int(values[0])
	match event:
		NetBattle.Event.BULLET:
			_add_bullet(id, values, late)
		NetBattle.Event.BOUNCE:
			var bullet: NetBullet = _find(id) as NetBullet
			var new_direction: Vector2 = Vector2(values[4], values[5])
			if bullet != null and not new_direction.is_zero_approx():
				bullet.take_bounce(maxi(int(values[1]), 0), Vector2(values[2], values[3]), new_direction.normalized())
		NetBattle.Event.MINE:
			_add_mine(id, values, late)
		NetBattle.Event.GONE:
			var gone: Node2D = _find(id)
			_shown.erase(id)
			if gone != null:
				gone.queue_free()
		NetBattle.Event.EXPLODE:
			_explode(id)
		NetBattle.Event.WALL:
			if id >= 0 and id < _walls.size() and is_instance_valid(_walls[id]):
				_walls[id].destroy(Vector2(values[1], values[2]))
		NetBattle.Event.EFFECT:
			_show_effect(id, Vector2(values[1], values[2]), Vector2(values[3], values[4]))
		NetBattle.Event.RUN:
			_running = id != 0
			for shown_id: int in _shown:
				if _find(shown_id) != null:
					_shown[shown_id].set_physics_process(_running)


## 見せている弾か地雷。もう消えていれば null。
func _find(id: int) -> Node2D:
	var node: Variant = _shown.get(id)
	if not is_instance_valid(node) or (node as Node2D).is_queued_for_deletion():
		return null
	return node as Node2D


func _add_bullet(id: int, values: PackedFloat32Array, late: float) -> void:
	var direction: Vector2 = Vector2(values[3], values[4])
	if _shown.has(id) or direction.is_zero_approx() or values[5] <= 0.0:
		return
	var bullet: NetBullet = BULLET_SCENE.instantiate() as NetBullet
	bullet.setup(Vector2(values[1], values[2]), direction, clampi(int(values[6]), 0, MAX_BOUNCES),
			minf(values[5], MAX_SPEED))
	bullet.start_late(late)
	_show(id, bullet)


func _add_mine(id: int, values: PackedFloat32Array, late: float) -> void:
	if _shown.has(id):
		return
	var mine: NetMine = MINE_SCENE.instantiate() as NetMine
	mine.position = Vector2(values[2], values[3])
	mine.start_late(late)
	var placer: Variant = _tanks.get(int(values[1]))
	if is_instance_valid(placer):
		mine.setup(placer as Tank)
		(placer as Tank).count_mine(mine)
	_show(id, mine)
	Sfx.play(mine, Sfx.MINE_PLACE)


func _show(id: int, node: Node2D) -> void:
	_shown[id] = node
	_world.add_child(node)
	node.set_physics_process(_running)


func _explode(id: int) -> void:
	var mine: NetMine = _find(id) as NetMine
	_shown.erase(id)
	if mine == null:
		return
	mine.explode()
	# ミスが決まって面が止まったあとに届いても、爆発の絵は最後まで見せる（World.freeze と同じ決まり）。
	if _world.process_mode == Node.PROCESS_MODE_DISABLED:
		_world.freeze()


func _show_effect(effect: int, at: Vector2, direction: Vector2) -> void:
	match effect:
		NetBattle.Effect.MUZZLE:
			Vfx.spawn_muzzle_puff(_world, at, direction)
		NetBattle.Effect.FIRE_SOUND:
			Sfx.play(_world, Sfx.FIRE)
		NetBattle.Effect.FIRE_FAST_SOUND:
			Sfx.play(_world, Sfx.FIRE_FAST)
		NetBattle.Effect.BURST:
			var burst: BulletExplosion = Bullet.BULLET_EXPLOSION_SCENE.instantiate() as BulletExplosion
			burst.setup(at, direction)
			_world.add_child(burst)
		NetBattle.Effect.CANCEL:
			Vfx.spawn_bullet_cancel(_world, at)
			Sfx.play(_world, Sfx.BULLET_HIT, 2.0, 0.06)
