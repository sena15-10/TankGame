class_name RideTank
extends RefCounted
## スペシャルモードで、自分が乗る「色の戦車」の決まりをまとめる。
## 性能は、その色の敵のデータ（data/enemy_色_stats.tres）をそのまま使う。ただし敵のデータは AI が動かす前提なので、
## 人が動かせるように、次の所だけ変える:
## ・動かない色（灰・黄緑・水色）は、MIN_MOVE_TILES マス/秒（茶と同じ）で動ける。動けないと、壁の向こうの敵を倒せないため
## ・地雷が 0 個の色は、自機と同じ数を持つ。自機のまわりが赤い壁で閉じている面（23・39面など）で、出られなくなるため
## ・敵の AI だけが使う数値（ねらい撃ち率・回避率など）は写さない（自機のデータの値のまま）
## ・見た目（車体の色と絵）も写さない。自機は青いままで、性能だけが変わる（同じ色の敵と見分けられるように）
## 例: 黄に乗ると、速さ 3.0 マス/秒・弾 1 発・地雷 4 個。水色に乗ると、1.5 マス/秒で、2 回跳ね返る高速弾を 2 発。
## 敵のシーンは World を通さずに名前から読む（World → RidePlayer → RideTank → World と読み込みが輪にならないように）。

## 自機の性能（乗る戦車の土台にする。敵のデータから写さない数値は、ここの値のまま）。
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")
## 敵のシーンの場所。%s に敵の種類の名前（"gray" など）が入る。
const ENEMY_SCENE_FORMAT: String = "res://scenes/enemy_%s.tscn"
## 動かない色に乗ったときの速さ（マス/秒）。いちばん遅い、茶と同じ。
const MIN_MOVE_TILES: float = 1.5
## ねらい撃ち率がこの値以上の色は「命中率の高い色」。乗ると、跳ね返りの先まで見えるエイム線が出る。
const SMART_AIM_MIN_RATE: float = 0.8
## 敵のデータから、乗る戦車へそのまま写す数値の名前。
const COPIED_PROPERTIES: Array[StringName] = [
	&"move_speed", &"max_bullets", &"max_mines", &"fire_interval", &"bullet_speed", &"max_bounces",
	&"fan_shots", &"fan_angle_deg",
]


## type の色に乗れるか（その色の敵のシーンがあるか）。乗れる・乗れないの進み具合は見ない（ridable_types）。
static func can_ride(type: String) -> bool:
	return Constants.ENEMY_LABELS.has(type) and ResourceLoader.exists(ENEMY_SCENE_FORMAT % type)


## type の色の敵を1台作る（ツリーには入れない。使い終わったら free する）。作れなければ null。
static func make_enemy(type: String) -> Tank:
	if not can_ride(type):
		return null
	var scene: PackedScene = load(ENEMY_SCENE_FORMAT % type) as PackedScene
	return scene.instantiate() as Tank if scene != null else null


## type の色の敵の性能データ。無ければ null。
static func enemy_stats(type: String) -> TankStats:
	var enemy: Tank = make_enemy(type)
	if enemy == null:
		return null
	var stats: TankStats = enemy.stats
	enemy.free()
	return stats


## type の色に乗るときの性能。乗れない色なら、自機の性能をそのまま返す。
static func make_stats(type: String) -> TankStats:
	var source: TankStats = enemy_stats(type)
	if source == null:
		return PLAYER_STATS
	var stats: TankStats = PLAYER_STATS.duplicate() as TankStats
	for property: StringName in COPIED_PROPERTIES:
		stats.set(property, source.get(property))
	if stats.move_speed <= 0.0:
		stats.move_speed = MIN_MOVE_TILES * float(Constants.TILE_SIZE)
	if stats.max_mines <= 0:
		stats.max_mines = PLAYER_STATS.max_mines
	return stats


## type が「命中率の高い色」か（敵のデータのねらい撃ち率で決める）。
static func has_smart_aim(type: String) -> bool:
	var source: TankStats = enemy_stats(type)
	return source != null and source.aim_fire_rate >= SMART_AIM_MIN_RATE


## いま乗れる色（初登場の順）。ステージメイクで置ける色と同じ決まり（StageMakerUnlocks）。
## 例: 何もクリアしていなければ 灰・茶。5面をクリアすると、5面で初めて出てくる色が足される。
static func ridable_types(unlocks: StageMakerUnlocks) -> Array[String]:
	var types: Array[String] = []
	for type: String in Constants.ENEMY_ORDER:
		if can_ride(type) and unlocks.is_unlocked(type):
			types.append(type)
	return types


## type の色の戦車の [前の色, 後ろの色]（灰＋茶だけ2色。World.get_enemy_rear_color と同じ決め方）。
## World を通さないのは、タイトル画面を開くときに、全部の敵のシーンまで読みこまないようにするため。
static func body_colors(type: String) -> Array[Color]:
	var enemy: Tank = RideTank.make_enemy(type)
	var front: Color = enemy.stats.body_color
	var two_tone: EnemyGrayBrown = enemy as EnemyGrayBrown
	var rear: Color = two_tone.rear_color if two_tone != null else front
	enemy.free()
	return [front, rear]
