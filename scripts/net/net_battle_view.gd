class_name NetBattleView
extends RefCounted
## 参加する側の面に、ホストから届いた出来事（NetBattle.Event）を見せる。
## ここで出す弾と地雷（NetBullet・NetMine）は見せるだけで、何も壊さない。壊れる・消えるは、すべて届いた知らせで行う。
## 知らない番号の知らせは無視する（面のクリアで弾と地雷を先に消したあとに、「消えた」が届くことがあるため）。

const BULLET_SCENE: PackedScene = preload("res://scenes/net_bullet.tscn")
const MINE_SCENE: PackedScene = preload("res://scenes/net_mine.tscn")
## 弾の速さ（px/秒）の下限と上限、跳ね返る回数の上限。こわれた値で、おかしな弾が出ないように。
const MIN_SPEED: float = 1.0
const MAX_SPEED: float = 2000.0
const MAX_BOUNCES: int = 16

var _world: World = null
var _tanks: Dictionary[int, Tank] = {}
var _walls: Array[BreakableWall] = []
## 番号 → その戦車の弾に付ける目印の色（敵は透明）。面の始めに覚えておく。通信がとぎれている間に撃った人が撃破されて、
## この画面にその戦車がもういなくても、あとから届いた弾に同じ色の目印を付けられるように。
var _aura_colors: Dictionary[int, Color] = {}
## 番号 → 見せている弾・地雷。
var _shown: Dictionary[int, Node2D] = {}
## ホストの面が動いているか。
var _running: bool = true


func _init(world: World, tanks: Dictionary[int, Tank]) -> void:
	_world = world
	# NetPlay が次の面で中身を入れかえても、この面の戦車のままにする。
	_tanks = tanks.duplicate()
	for id: int in _tanks:
		if is_instance_valid(_tanks[id]):
			_aura_colors[id] = _tanks[id].get_bullet_aura_color()
	_walls = NetBattleHost.list_walls(world)


## 出来事を1つ見せる。values は NetBattle.is_valid で確かめたもの。
func apply(event: NetBattle.Event, values: PackedFloat32Array) -> void:
	if not is_instance_valid(_world) or not _world.is_inside_tree():
		return
	var id: int = int(values[0])
	match event:
		NetBattle.Event.BULLET:
			_add_bullet(id, values)
		NetBattle.Event.BOUNCE:
			var bullet: NetBullet = _find(id) as NetBullet
			var new_direction: Vector2 = Vector2(values[4], values[5])
			if bullet != null and not new_direction.is_zero_approx():
				bullet.take_bounce(maxi(int(values[1]), 0), Vector2(values[2], values[3]), new_direction.normalized())
		NetBattle.Event.MINE:
			_add_mine(id, values)
		NetBattle.Event.GONE:
			var gone: Node2D = _find(id)
			_shown.erase(id)
			if gone != null:
				gone.queue_free()
		NetBattle.Event.EXPLODE:
			_explode(id)
		NetBattle.Event.WALL:
			if id >= 0 and id < _walls.size() and is_instance_valid(_walls[id]):
				_break_wall(_walls[id], Vector2(values[1], values[2]))
		NetBattle.Event.EFFECT:
			_show_effect(id, Vector2(values[1], values[2]), Vector2(values[3], values[4]))
		NetBattle.Event.RUN:
			_running = id != 0
			for shown_id: int in _shown:
				if _find(shown_id) != null:
					_shown[shown_id].set_physics_process(_running)


## 見せている弾と地雷を、seconds 秒ぶん一度に進ませる（面の用意がおくれて、待たせた出来事をあとから見せるとき）。
func advance(seconds: float) -> void:
	if not _running:
		return
	for id: int in _shown:
		var node: Node2D = _find(id)
		if node is NetBullet:
			(node as NetBullet).advance(seconds)
		elif node is NetMine:
			(node as NetMine).advance(seconds)


## こちらの面だけが止まっている間（毎フレーム呼ぶ）も、ホストの弾と地雷は進むので、その時間を数えておく。
## 数えないと、動き出したあと、止まっていた分だけホストよりおくれたままになるため。
func keep_up(delta: float) -> void:
	if is_instance_valid(_world) and _world.is_inside_tree() and not _world.can_process():
		advance(delta)


## ホストの弾の場所（並びは NetBattle.SYNC_VALUES）に合わせる。知らせがまだ届いていない弾は飛ばす。
func follow(values: PackedFloat32Array) -> void:
	if not _running or not is_instance_valid(_world) or not _world.can_process():
		return
	for start_at: int in range(0, values.size(), NetBattle.SYNC_VALUES):
		var bullet: NetBullet = _find(int(values[start_at])) as NetBullet
		if bullet != null:
			bullet.follow(int(values[start_at + 1]), Vector2(values[start_at + 2], values[start_at + 3]))


## 見せている弾と地雷を、だまって全部消す。
func clear() -> void:
	for id: int in _shown:
		var node: Node2D = _find(id)
		if node != null:
			node.queue_free()
	_shown.clear()


## 壁を壊す。知らせがおくれて、もうこの壁で跳ね返ってしまった弾は、跳ね返る前にもどす。
func _break_wall(wall: BreakableWall, blast_origin: Vector2) -> void:
	wall.destroy(blast_origin)
	# 消えるのはフレームの終わりなので、待たせた出来事を同じフレームで続けて見せるときも、もう当たらないようにする。
	wall.collision_layer = 0
	for id: int in _shown:
		var bullet: NetBullet = _find(id) as NetBullet
		if bullet != null:
			bullet.undo_bounce(wall)


## 見せている弾か地雷。もう消えていれば null。
func _find(id: int) -> Node2D:
	var node: Variant = _shown.get(id)
	if not is_instance_valid(node) or (node as Node2D).is_queued_for_deletion():
		return null
	return node as Node2D


func _add_bullet(id: int, values: PackedFloat32Array) -> void:
	var direction: Vector2 = Vector2(values[3], values[4])
	if _shown.has(id) or direction.is_zero_approx() or values[5] < MIN_SPEED:
		return
	var bullet: NetBullet = BULLET_SCENE.instantiate() as NetBullet
	bullet.setup(Vector2(values[1], values[2]), direction, clampi(int(values[6]), 0, MAX_BOUNCES),
			minf(values[5], MAX_SPEED))
	# 撃ったのが自機なら、ホストの画面と同じ色の目印が付く（知らない番号と敵の番号では、付かない）。
	bullet.aura_color = _aura_colors.get(int(values[7]), Color.TRANSPARENT)
	_show(id, bullet)


func _add_mine(id: int, values: PackedFloat32Array) -> void:
	if _shown.has(id):
		return
	var mine: NetMine = MINE_SCENE.instantiate() as NetMine
	mine.position = Vector2(values[2], values[3])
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
