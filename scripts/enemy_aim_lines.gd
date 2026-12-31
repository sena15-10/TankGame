class_name EnemyAimLines
extends Node2D
## 「強化あり」のスナイプスキャン（仕様書 4-8）。ときどき、敵が今の砲台の向きに撃ったら弾が通る道を、赤い点線で見せる。
## ・Lv1 は 6秒ごとに 1.5秒、最初の壁まで。Lv2 は 4秒ごとに 2秒、1回跳ね返った先まで（跳ね返らない弾は、最初の壁まで）
## ・姿が消えている白の線は出さない（線で場所が分かると、消える意味がなくなるため）
## 道の調べ方と点の並べ方は、自機のエイム線（RideAimLine）と同じものを使う。

const DOT_COLOR: Color = Color(1.0, 0.25, 0.2, 0.9)
const DOT_SIZE: float = 4.0
## [Lv1, Lv2]。
const INTERVALS: Array[float] = [6.0, 4.0]
const SHOW_SECONDS: Array[float] = [1.5, 2.0]

var _level: int = 1
var _elapsed: float = 0.0
var _dots: PackedVector2Array = PackedVector2Array()
## 道を調べるためだけに置く線（見せない）。
var _guide: RideAimLine = RideAimLine.new()


func _init(level: int = 1) -> void:
	name = "EnemyAimLines"
	_level = clampi(level, 1, INTERVALS.size())


func _ready() -> void:
	_guide.visible = false
	_guide.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(_guide)


func _physics_process(delta: float) -> void:
	var had_dots: bool = not _dots.is_empty()
	_dots.clear()
	if is_showing():
		for enemy: Enemy in (get_parent() as World).get_enemies():
			_dots.append_array(_dots_of(enemy))
	if had_dots or not _dots.is_empty():
		queue_redraw()
	_elapsed = fmod(_elapsed + delta, INTERVALS[_level - 1])


## いま線を見せる時間か（面が始まってすぐと、そのあと決まった間かくごと）。
func is_showing() -> bool:
	return _elapsed < SHOW_SECONDS[_level - 1]


func _draw() -> void:
	var size: Vector2 = Vector2.ONE * DOT_SIZE
	for dot: Vector2 in _dots:
		draw_rect(Rect2(to_local(dot) - size / 2.0, size), DOT_COLOR)


func _dots_of(enemy: Enemy) -> PackedVector2Array:
	# 消えている途中・出ている途中も出さない。
	if enemy.modulate.a < 1.0:
		return PackedVector2Array()
	_guide.tank = enemy
	_guide.muzzle = enemy.get_node("Turret/Muzzle") as Node2D
	_guide.max_bounces = mini(_level - 1, enemy.stats.max_bounces)
	return _guide.get_path_dots(_guide.trace_path())
