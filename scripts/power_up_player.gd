class_name PowerUpPlayer
extends Player
## 「強化あり」の自機（仕様書 4-8）。持っているパーツ（PowerUps）の効き目を、自機に付ける。
## ・性能の数（弾の速さ・地雷の数など）は、PowerUps.make_stats が作る
## ・数だけでは表せない効き目（跳ね返りの先まで見える線・広い爆風など）は、ここで付ける
## シーン（scenes/power_up_player.tscn）は player.tscn と同じで、エイム線だけ、跳ね返りの先まで見せられる RideAimLine にする。

## 持っているパーツ。ツリーに入れる前に入れる。
var power_ups: PowerUps = PowerUps.new()
var _barrier: BarrierRing = null


func _ready() -> void:
	stats = power_ups.make_stats(stats)
	super()
	var guide: RideAimLine = _aim_line as RideAimLine
	if guide != null:
		guide.tank = self
		guide.smart = power_ups.has(PowerUps.TRACE_SIGHT)
		guide.max_bounces = stats.max_bounces
		guide.bullet_radius = _bullet_radius()
	if power_ups.has_extra(PowerUps.SLIM_BODY):
		_shrink_body()
	if power_ups.barrier_left > 0:
		_barrier = BarrierRing.new()
		add_child(_barrier)


## スリムボディの分だけ、当たり判定を小さくする。形はほかの戦車と共通のものなので、写しを変える。
func _shrink_body() -> void:
	var shape_node: CollisionShape2D = $CollisionShape2D as CollisionShape2D
	var circle: CircleShape2D = shape_node.shape.duplicate() as CircleShape2D
	circle.radius *= PowerUps.SLIM_BODY_RATE
	shape_node.shape = circle


func _bullet_radius() -> float:
	return PowerUps.HEAVY_BULLET_RADIUS if power_ups.has(PowerUps.HEAVY_BULLET) else super()


func mark_own_bullet(bullet: Bullet) -> void:
	super(bullet)
	bullet.radius = _bullet_radius()
	bullet.passes_shooter = power_ups.has(PowerUps.RETURN_GUARD)
	bullet.pierces = power_ups.has(PowerUps.PIERCE_CANNON)
	bullet.bullet_passes = PowerUps.IRON_PASSES if power_ups.has(PowerUps.IRON_BULLET) else 0


## 弾に当たったとき。イージスバリアが残っていれば、1回だけ防ぐ。
func take_hit() -> void:
	if power_ups.barrier_left <= 0:
		super()
		return
	power_ups.barrier_left -= 1
	Sfx.play(self, Sfx.BULLET_HIT, 2.0, 0.06)
	if _barrier != null:
		_barrier.break_away()
		_barrier = null


## ブラストアーマーがあれば自分の地雷の、マインジャマーがあれば敵の地雷の爆風ではやられない
## （ほかの地雷につられて爆発したときも）。バリアは弾だけを防ぐので、ここでは使わない。
func take_blast(mine: Mine) -> void:
	if mine.placer_id == get_instance_id() and power_ups.has(PowerUps.BLAST_ARMOR):
		return
	if mine.placed_by_enemy and power_ups.has(PowerUps.MINE_JAMMER):
		return
	super.take_hit()


func triggers_mine(mine: Mine) -> bool:
	return not (mine.placed_by_enemy and power_ups.has(PowerUps.MINE_JAMMER))


func _prepare_mine(mine: Mine) -> void:
	mine.blast_radius *= PowerUps.BLAST_RATES[power_ups.level_of(PowerUps.BIG_BLAST)]
	if power_ups.has_extra(PowerUps.QUICK_MINE):
		mine.arm_seconds = PowerUps.QUICK_MINE_ARM_SECONDS
	if power_ups.has_extra(PowerUps.LONG_MINE):
		mine.fuse_seconds = PowerUps.LONG_MINE_FUSE_SECONDS
