class_name DarkredAura
extends Node2D
## ダークレッドのまわりの黒いオーラ（見た目だけ。当たり判定やルールには関わらない）。
## 「敵を作る」ページの見た目の案のとおり、黒い半透明の円を3枚重ねて描き、PULSE_SECONDS 秒ごとに
## ふくらんだり縮んだりさせる。黒い煙の粒が上へ流れて消える。図形（_draw）だけで描くので、画像は使わない。
## 例: 戦車の半径は約15px。いちばん外の円は約34px まで広がり、そこから 1.6 秒かけて縮んで、またふくらむ。

const NODE_NAME: String = "DarkredAura"
## ふくらんで縮むまでの時間（秒）と、ふくらむ割合（0.1 なら 1.1 倍まで）。
const PULSE_SECONDS: float = 1.6
const PULSE_SCALE: float = 0.1
## 重ねる円の半径（px）と、濃さ。外ほど大きく、うすい。
const RING_RADII: Array[float] = [20.0, 26.0, 31.0]
const RING_ALPHAS: Array[float] = [0.42, 0.24, 0.12]
const RING_COLOR: Color = Color(0.0, 0.0, 0.0)
## 煙の粒: 出す間隔（秒）、生きている時間（秒）、上へ流れる速さ（px/秒）、大きさ（px）、出す所の広さ（px）。
const SMOKE_INTERVAL: float = 0.2
const SMOKE_LIFETIME: float = 1.2
const SMOKE_RISE_SPEED: float = 22.0
const SMOKE_RADIUS: float = 3.5
const SMOKE_SPREAD: float = 14.0
const SMOKE_ALPHA: float = 0.7
## 煙の粒の数の上限（間隔と生きている時間から決まる数より少し多め）。
const SMOKE_MAX: int = 8

var _time: float = 0.0
var _smoke_timer: float = 0.0
## 煙の粒。x, y は戦車の中心からの位置、z は生まれてからの時間（秒）。
var _smoke: Array[Vector3] = []


## tank のいちばん下（最初の子）にオーラを置く。影や縁取り、車体より先に描かれる。
static func attach(tank: Node2D) -> DarkredAura:
	var aura: DarkredAura = DarkredAura.new()
	aura.name = NODE_NAME
	tank.add_child(aura)
	tank.move_child(aura, 0)
	return aura


## いまの、いちばん外の円の半径（確認用。ふくらみ・縮みを見る）。
func get_outer_radius() -> float:
	return RING_RADII[RING_RADII.size() - 1] * _pulse()


func get_smoke_count() -> int:
	return _smoke.size()


func _process(delta: float) -> void:
	_time += delta
	_smoke_timer -= delta
	if _smoke_timer <= 0.0 and _smoke.size() < SMOKE_MAX:
		_smoke_timer = SMOKE_INTERVAL
		_smoke.append(Vector3(randf_range(-SMOKE_SPREAD, SMOKE_SPREAD),
				randf_range(-SMOKE_SPREAD, SMOKE_SPREAD) * 0.5, 0.0))
	var alive: Array[Vector3] = []
	for puff: Vector3 in _smoke:
		var age: float = puff.z + delta
		if age < SMOKE_LIFETIME:
			alive.append(Vector3(puff.x, puff.y - SMOKE_RISE_SPEED * delta, age))
	_smoke = alive
	queue_redraw()


func _draw() -> void:
	var pulse: float = _pulse()
	for index: int in RING_RADII.size():
		var color: Color = RING_COLOR
		color.a = RING_ALPHAS[index]
		draw_circle(Vector2.ZERO, RING_RADII[index] * pulse, color)
	for puff: Vector3 in _smoke:
		var life: float = 1.0 - puff.z / SMOKE_LIFETIME
		var color: Color = RING_COLOR
		color.a = SMOKE_ALPHA * life
		draw_circle(Vector2(puff.x, puff.y), SMOKE_RADIUS * (0.6 + 0.4 * life), color)


## ふくらみの倍率（1.0〜1+PULSE_SCALE）。sin の波で、なめらかに行き来させる。
func _pulse() -> float:
	return 1.0 + PULSE_SCALE * (0.5 + 0.5 * sin(TAU * _time / PULSE_SECONDS))
