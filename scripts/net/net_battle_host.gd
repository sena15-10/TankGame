class_name NetBattleHost
extends RefCounted
## ホストの面を見はって、弾・地雷・壁などの出来事を NetBattle に送らせる（Wi-Fi のホストだけが使う）。
## 弾や地雷は、面（World）に子が足されたことで見つける。撃ち方は色ごとにちがう（橙は3発など）が、
## どれも最後は面に弾を足すので、1か所で全部を見つけられるため。

## 一度に場所を送る弾の数の上限。1回の通信が大きくなりすぎないように（あふれた弾は、跳ね返るたびに直るだけになる）。
const MAX_SYNC_BULLETS: int = 60

var _world: World = null
## 送る関数（NetBattle.send）。
var _send: Callable
## 戦車の instance id → 戦車の番号。
var _tank_ids: Dictionary[int, int] = {}
## 弾・地雷の instance id → 送るときの番号。もう消えたと知らせたものは外す。
var _ids: Dictionary[int, int] = {}
var _next_id: int = 1
var _running: bool = true


func _init(world: World, tanks: Dictionary[int, Tank], send: Callable) -> void:
	_world = world
	_send = send
	for id: int in tanks:
		_tank_ids[tanks[id].get_instance_id()] = id
		_listen(tanks[id].muzzle_puffed, _on_effect.bind(NetBattle.Effect.MUZZLE))
		_listen(tanks[id].fire_sounded, _on_fire_sounded.bind(tanks[id]))
	var walls: Array[BreakableWall] = list_walls(world)
	for index: int in walls.size():
		_listen(walls[index].broken, _on_wall_broken.bind(index, walls[index].position))
	_listen(world.child_entered_tree, _on_child_entered)


## 見はるのをやめる。知らせの行き先（send）をなくすだけで、つないだ合図は面が消えるときに一緒に消える。
func stop() -> void:
	_send = Callable()


## 壊れる壁を、面に置いた順に並べる。どちらの機械でも同じ順なので、並びの番号で「どの壁か」を伝えられる。
static func list_walls(world: World) -> Array[BreakableWall]:
	var walls: Array[BreakableWall] = []
	for child: Node in world.get_children():
		if child is BreakableWall:
			walls.append(child as BreakableWall)
	return walls


## 面が止まった・動き出したことを知らせる。知らせないと、ホストで止まっている弾が、相手の画面だけで飛び続けるため。
func check_running() -> void:
	if not is_instance_valid(_world) or not _world.is_inside_tree() or _world.can_process() == _running:
		return
	_running = not _running
	_emit(NetBattle.Event.RUN, [1.0 if _running else 0.0])


## 飛んでいる弾の場所。並びは NetBattle.SYNC_VALUES。面が止まっている間は、ずれないので送らない。
func pack_bullets() -> PackedFloat32Array:
	var values: PackedFloat32Array = PackedFloat32Array()
	if not _running or not is_instance_valid(_world):
		return values
	for key: int in _ids:
		var bullet: Bullet = instance_from_id(key) as Bullet
		if bullet == null or bullet.is_queued_for_deletion():
			continue
		values.append_array(PackedFloat32Array([_ids[key], bullet.get_bounces_left(),
				bullet.position.x, bullet.position.y]))
		if values.size() >= MAX_SYNC_BULLETS * NetBattle.SYNC_VALUES:
			break
	return values


func _emit(event: NetBattle.Event, values: Array[float]) -> void:
	if _send.is_valid():
		_send.call(event, PackedFloat32Array(values))


## 合図につなぐ。この物（RefCounted）がなくなると、つなぎも自動で切れる。
func _listen(source: Signal, callable: Callable) -> void:
	source.connect(callable)


func _on_child_entered(child: Node) -> void:
	if child is NetBullet or child is NetMine:
		return
	var bullet: Bullet = child as Bullet
	if bullet != null:
		_emit(NetBattle.Event.BULLET, [_register(bullet), bullet.position.x, bullet.position.y,
				bullet.direction.x, bullet.direction.y, bullet.get_speed(), bullet.get_bounces_left(),
				# 撃った戦車の番号は、相手の画面でも、自機の弾に同じ色の目印を付けるのに使う。
				_tank_ids.get(bullet.shooter_id, -1)])
		_listen(bullet.bounced, _on_bounced.bind(bullet))
		_listen(bullet.burst, _on_effect.bind(NetBattle.Effect.BURST))
		_listen(bullet.cancelled, _on_cancelled)
	var mine: Mine = child as Mine
	if mine != null:
		# 置いた戦車の番号は、相手の画面の「地雷の残り」を合わせるのに使う。
		_emit(NetBattle.Event.MINE, [_register(mine), _tank_ids.get(mine.placer_id, -1),
				mine.position.x, mine.position.y])
		_listen(mine.exploded, _on_removed.bind(mine.get_instance_id(), NetBattle.Event.EXPLODE))


func _register(node: Node) -> int:
	var key: int = node.get_instance_id()
	_ids[key] = _next_id
	_next_id += 1
	# 何に当たって消えたかによらず、消えたら必ず知らせる（知らせもれで、相手の画面に弾が残らないように）。
	_listen(node.tree_exiting, _on_removed.bind(key, NetBattle.Event.GONE))
	return _ids[key]


func _on_removed(key: int, event: NetBattle.Event) -> void:
	if _ids.has(key):
		_emit(event, [_ids[key]])
		# 爆発した地雷は、このあと木からも外れる。同じ番号を2回知らせないように外す。
		_ids.erase(key)


func _on_bounced(bullet: Bullet) -> void:
	var key: int = bullet.get_instance_id()
	if _ids.has(key):
		_emit(NetBattle.Event.BOUNCE, [_ids[key], bullet.get_bounces_left(),
				bullet.position.x, bullet.position.y, bullet.direction.x, bullet.direction.y])


func _on_cancelled(at: Vector2) -> void:
	_on_effect(at, Vector2.ZERO, NetBattle.Effect.CANCEL)


func _on_fire_sounded(tank: Tank) -> void:
	var is_fast: bool = tank.stats.bullet_speed > Bullet.FAST_MIN_SPEED
	_on_effect(Vector2.ZERO, Vector2.ZERO,
			NetBattle.Effect.FIRE_FAST_SOUND if is_fast else NetBattle.Effect.FIRE_SOUND)


func _on_effect(at: Vector2, direction: Vector2, effect: NetBattle.Effect) -> void:
	_emit(NetBattle.Event.EFFECT, [effect, at.x, at.y, direction.x, direction.y])


func _on_wall_broken(blast_origin: Vector2, index: int, wall_position: Vector2) -> void:
	# 爆風の中心が分からないとき（INF）は送れないので、壁そのものの場所にする（破片は、どちらも四方へ飛ぶ）。
	var origin: Vector2 = blast_origin if blast_origin.is_finite() else wall_position
	_emit(NetBattle.Event.WALL, [index, origin.x, origin.y])
