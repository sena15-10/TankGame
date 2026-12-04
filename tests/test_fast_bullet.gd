extends Node2D
## 高速弾の見た目の確認用: 通常弾と高速弾（青の戦車の弾）を、上下に並べて自動で撃ち続ける。
## 上のほうには、大きくした見本を置く（見本は動かないが、炎はゆらめく）。
## 高速弾は「青白く細長い弾」で、後ろにロケットの炎が付く。通常弾は白いまま。

## 高速弾の速さと反射回数は、青の戦車のデータから取る（本編と同じ弾を見るため）。
const BLUE_STATS: TankStats = preload("res://data/enemy_blue_stats.tres")
const BACKGROUND_COLOR: Color = Stage.FLOOR_COLOR
const TEXT_COLOR: Color = Color(0.16, 0.14, 0.12)
const FONT_SIZE: int = 15
const TEXT_MARGIN: float = 16.0
## 見本を大きくする倍率と、見本を置く場所（px）。
const SAMPLE_SCALE: float = 6.0
const SAMPLE_NORMAL_POSITION: Vector2 = Vector2(230.0, 130.0)
const SAMPLE_FAST_POSITION: Vector2 = Vector2(620.0, 130.0)
const SAMPLE_LABEL_OFFSET: Vector2 = Vector2(-150.0, 50.0)
## 弾を飛ばす2本の道の高さ（px）と、撃ち出す場所の x（px）、撃つ間隔（秒）。
const LANE_NORMAL_Y: float = 330.0
const LANE_FAST_Y: float = 450.0
const LANE_START_X: float = 40.0
const LANE_LABEL_OFFSET_Y: float = -44.0
const FIRE_INTERVAL: float = 2.0
## 画面の右端からこの距離（px）だけ出たら、弾を消す。
const REMOVE_MARGIN: float = 40.0

var _fire_timer: float = 0.0
var _flying: Array[Bullet] = []


func _ready() -> void:
	var stage_size: Vector2 = Vector2(Constants.STAGE_COLS, Constants.STAGE_ROWS) * float(Constants.TILE_SIZE)
	var background: ColorRect = ColorRect.new()
	background.color = BACKGROUND_COLOR
	background.size = stage_size
	background.z_index = -1
	add_child(background)

	var tiles_per_sec_normal: float = Bullet.SPEED / float(Constants.TILE_SIZE)
	var tiles_per_sec_fast: float = BLUE_STATS.bullet_speed / float(Constants.TILE_SIZE)
	_add_label("高速弾の見た目の確認   上：大きくした見本   下：実際の速さで自動で撃ち続けます",
			Vector2(TEXT_MARGIN, TEXT_MARGIN))
	_add_label("通常弾（白）", SAMPLE_NORMAL_POSITION + SAMPLE_LABEL_OFFSET)
	_add_label("高速弾（青白く細長い・後ろに炎）", SAMPLE_FAST_POSITION + SAMPLE_LABEL_OFFSET)
	_add_label("通常弾   %.1f マス/秒" % tiles_per_sec_normal,
			Vector2(TEXT_MARGIN, LANE_NORMAL_Y + LANE_LABEL_OFFSET_Y))
	_add_label("高速弾   %.1f マス/秒" % tiles_per_sec_fast,
			Vector2(TEXT_MARGIN, LANE_FAST_Y + LANE_LABEL_OFFSET_Y))

	var sample_normal: Bullet = _add_sample(SAMPLE_NORMAL_POSITION, Bullet.MAX_BOUNCES, Bullet.SPEED)
	var sample_fast: Bullet = _add_sample(
			SAMPLE_FAST_POSITION, BLUE_STATS.max_bounces, BLUE_STATS.bullet_speed)
	var is_ok: bool = sample_fast.is_fast() and not sample_normal.is_fast()
	print("高速弾の見た目の確認: 高速弾だけ炎が付く %s" % ("OK" if is_ok else "NG"))


func _physics_process(delta: float) -> void:
	_fire_timer -= delta
	if _fire_timer <= 0.0:
		_fire_timer = FIRE_INTERVAL
		_fire(LANE_NORMAL_Y, Bullet.MAX_BOUNCES, Bullet.SPEED)
		_fire(LANE_FAST_Y, BLUE_STATS.max_bounces, BLUE_STATS.bullet_speed)

	# 壁がないので、画面の右へ出た弾はここで消す。
	var right_edge: float = float(Constants.STAGE_COLS * Constants.TILE_SIZE) + REMOVE_MARGIN
	for index: int in range(_flying.size() - 1, -1, -1):
		var bullet: Bullet = _flying[index]
		if bullet.position.x > right_edge:
			bullet.queue_free()
			_flying.remove_at(index)


## 高さ lane_y の道に、右向きの弾を1発撃ち出す。
func _fire(lane_y: float, max_bounces: int, speed: float) -> void:
	var bullet: Bullet = Tank.BULLET_SCENE.instantiate() as Bullet
	bullet.setup(Vector2(LANE_START_X, lane_y), Vector2.RIGHT, max_bounces, speed)
	add_child(bullet)
	_flying.append(bullet)


## 大きくした見本の弾を置く。見本は動かさず、ほかの弾とも当たらないようにする。
func _add_sample(sample_position: Vector2, max_bounces: int, speed: float) -> Bullet:
	var holder: Node2D = Node2D.new()
	holder.position = sample_position
	holder.scale = Vector2(SAMPLE_SCALE, SAMPLE_SCALE)
	add_child(holder)
	var bullet: Bullet = Tank.BULLET_SCENE.instantiate() as Bullet
	bullet.setup(Vector2.ZERO, Vector2.RIGHT, max_bounces, speed)
	holder.add_child(bullet)
	# 飛ぶ処理だけを止める（炎のゆらめきは _process で動くので、そのまま見える）。
	bullet.set_physics_process(false)
	bullet.collision_layer = 0
	bullet.collision_mask = 0
	return bullet


func _add_label(text: String, label_position: Vector2) -> void:
	var label: Label = Label.new()
	label.text = text
	label.position = label_position
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.add_theme_color_override("font_color", TEXT_COLOR)
	add_child(label)
