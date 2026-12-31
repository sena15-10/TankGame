class_name PowerUpPlayer
extends Player
## 「強化あり」の自機（仕様書 4-8）。持っているパーツ（PowerUps）の効き目を、自機に付ける。
## ・性能の数（弾の速さ・地雷の数など）は、PowerUps.make_stats が作る
## ・数だけでは表せない効き目（跳ね返りの先まで見える線・広い爆風など）は、ここで付ける
## シーン（scenes/power_up_player.tscn）は player.tscn と同じで、エイム線だけ、跳ね返りの先まで見せられる RideAimLine にする。

## 持っているパーツ。ツリーに入れる前に入れる。
var power_ups: PowerUps = PowerUps.new()


func _ready() -> void:
	stats = power_ups.make_stats(stats)
	super()
	var guide: RideAimLine = _aim_line as RideAimLine
	if guide != null:
		guide.tank = self
		guide.smart = power_ups.has(PowerUps.TRACE_SIGHT)
		guide.max_bounces = stats.max_bounces
		guide.bullet_radius = _bullet_radius()


func _bullet_radius() -> float:
	return PowerUps.HEAVY_BULLET_RADIUS if power_ups.has(PowerUps.HEAVY_BULLET) else super()


func mark_own_bullet(bullet: Bullet) -> void:
	super(bullet)
	bullet.radius = _bullet_radius()
	bullet.passes_shooter = power_ups.has(PowerUps.RETURN_GUARD)
	bullet.bullet_passes = PowerUps.IRON_PASSES if power_ups.has(PowerUps.IRON_BULLET) else 0


## ブラストアーマーがあれば、自分の地雷の爆風ではやられない（ほかの地雷につられて爆発したときも）。
func take_blast(mine: Mine) -> void:
	if mine.placer_id == get_instance_id() and power_ups.has(PowerUps.BLAST_ARMOR):
		return
	super(mine)


func _prepare_mine(mine: Mine) -> void:
	mine.blast_radius *= PowerUps.BLAST_RATES[power_ups.level_of(PowerUps.BIG_BLAST)]
