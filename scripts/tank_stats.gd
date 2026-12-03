class_name TankStats
extends Resource
## 戦車1種類ぶんの性能。data/ に .tres として置く。

## 移動速度（px/秒）。
@export var move_speed: float = 0.0
## 砲台の回転速度（度/秒）。自機は常にカーソルを向くので使わない。
@export var turret_turn_speed_deg: float = 0.0
## 画面に同時に出せる自分の弾の数。
@export var max_bullets: int = 1
## 同時に置いておける地雷の数。0 なら地雷を使わない。
@export var max_mines: int = 0
## 射撃の間隔（秒）。
@export var fire_interval: float = 1.0
## 車体の色。
@export var body_color: Color = Color.WHITE
