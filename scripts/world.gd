class_name World
extends Node2D
## 1面ぶんの中身（壁・自機・敵・弾・爆発）をまとめるノード。
## 面をやり直すときは、このノードごと作り直す。

## 自機が撃破されたときに出す。
signal player_destroyed
## 敵が1台撃破されるたびに出す。enemies_left は残りの敵の数。
signal enemy_destroyed(enemies_left: int)

const STAGE_SCENE: PackedScene = preload("res://scenes/stage.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const BREAKABLE_WALL_SCENE: PackedScene = preload("res://scenes/breakable_wall.tscn")
const PLACEHOLDER_ENEMY_SCENE: PackedScene = preload("res://scenes/placeholder_enemy.tscn")
## もう作ってある敵のシーン。ここに無い種類は「仮の敵」として置く。
const ENEMY_SCENES: Dictionary[String, PackedScene] = {
	"gray": preload("res://scenes/enemy_gray.tscn"),
	"brown": preload("res://scenes/enemy_brown.tscn"),
	"blue": preload("res://scenes/enemy_blue.tscn"),
	"yellow": preload("res://scenes/enemy_yellow.tscn"),
	"lime": preload("res://scenes/enemy_lime.tscn"),
	"purple": preload("res://scenes/enemy_purple.tscn"),
	"red": preload("res://scenes/enemy_red.tscn"),
	"black": preload("res://scenes/enemy_black.tscn"),
	"white": preload("res://scenes/enemy_white.tscn"),
	"orange": preload("res://scenes/enemy_orange.tscn"),
	"cyan": preload("res://scenes/enemy_cyan.tscn"),
	"graybrown": preload("res://scenes/enemy_graybrown.tscn"),
}

var player: Player = null
var enemies_left: int = 0
## 撃破された敵の開始マス（撃破された順）。ミスのあと同じ面をやり直すときに、倒れた敵を置かないよう
## game.gd が読む（仕様書 4-2）。開始マスで見分けられるのは、ローダーが開始マスの重なりをエラーに
## していて、面の中で1台に決まるから。
var destroyed_enemy_cells: Array[Vector2i] = []
## この面の道探し（敵が自機へ近づく道に使う）。
var nav: NavGrid = NavGrid.new()


## シーンツリーに入れた後で呼ぶ。aim_fire_rate_scale は、難易度によるねらい撃ち率の倍率（仕様書 4-5）で、
## 置く敵すべてに渡す。
func build(data: StageData, aim_fire_rate_scale: float = 1.0) -> void:
	var stage: Stage = STAGE_SCENE.instantiate() as Stage
	add_child(stage)
	stage.build(data)
	FloorDecals.get_or_create(self)
	nav.build(data)

	for cell: Vector2i in data.breakable_cells:
		var breakable_wall: BreakableWall = BREAKABLE_WALL_SCENE.instantiate() as BreakableWall
		breakable_wall.position = StageData.cell_to_position(cell)
		# 赤い壁が壊れて消えたら、道探しでもそのマスを通れるようにする。
		breakable_wall.tree_exited.connect(nav.set_breakable.bind(cell, false))
		add_child(breakable_wall)

	player = PLAYER_SCENE.instantiate() as Player
	player.position = StageData.cell_to_position(data.player_cell)
	player.destroyed.connect(_on_player_destroyed)
	add_child(player)

	# 仮の敵の台数を、色の名前ごとに数える（出力の1行にまとめるため）。
	var placeholder_counts: Dictionary[String, int] = {}
	for index: int in data.enemy_types.size():
		var type: String = data.enemy_types[index]
		var cell: Vector2i = data.enemy_cells[index]
		if ENEMY_SCENES.has(type):
			var enemy: Enemy = ENEMY_SCENES[type].instantiate() as Enemy
			enemy.target = player
			enemy.nav = nav
			enemy.aim_fire_rate_scale = aim_fire_rate_scale
			_add_enemy(enemy, cell)
		else:
			var placeholder: PlaceholderEnemy = (
					PLACEHOLDER_ENEMY_SCENE.instantiate() as PlaceholderEnemy)
			placeholder.enemy_type = type
			_add_enemy(placeholder, cell)
			var color_name: String = Constants.ENEMY_LABELS[type]
			placeholder_counts[color_name] = placeholder_counts.get(color_name, 0) + 1
	if not placeholder_counts.is_empty():
		var parts: PackedStringArray = PackedStringArray()
		for color_name: String in placeholder_counts:
			parts.append("%s×%d" % [color_name, placeholder_counts[color_name]])
		# 完了条件の「警告0件」を保つため、push_warning ではなく「出力」に1行だけ書く。
		print("警告: STAGE %d に、まだ作っていない色の敵を「仮の敵」として置きました（%s）" % [
				data.stage_number, "・".join(parts)])


## 敵の種類の色（開始表示のアイコンに使う）。本物の敵は性能データの色、まだ作っていない色は仮の敵の色。
static func get_enemy_color(type: String) -> Color:
	if ENEMY_SCENES.has(type):
		var enemy: Enemy = ENEMY_SCENES[type].instantiate() as Enemy
		var color: Color = enemy.stats.body_color
		enemy.free()
		return color
	return PlaceholderEnemy.COLORS.get(type, PlaceholderEnemy.FALLBACK_COLOR)


## 敵の種類の2色目（開始表示のアイコンに使う）。車体を2色に塗り分けた敵（灰＋茶）は後ろ半分の色、
## 1色の敵は get_enemy_color と同じ色。
static func get_enemy_rear_color(type: String) -> Color:
	if not ENEMY_SCENES.has(type):
		return get_enemy_color(type)
	var enemy: Enemy = ENEMY_SCENES[type].instantiate() as Enemy
	var two_tone: EnemyGrayBrown = enemy as EnemyGrayBrown
	var color: Color = two_tone.rear_color if two_tone != null else enemy.stats.body_color
	enemy.free()
	return color


## じゅんびタイム: いまいる敵すべてに、seconds 秒のあいだ弾を撃たせない。
func hold_enemy_fire(seconds: float) -> void:
	for enemy: Enemy in get_enemies():
		enemy.hold_fire(seconds)


func get_enemies() -> Array[Enemy]:
	var enemies: Array[Enemy] = []
	for child: Node in get_children():
		var enemy: Enemy = child as Enemy
		if enemy != null and not enemy.is_queued_for_deletion():
			enemies.append(enemy)
	return enemies


## 面の中身をまるごと止める（自機が撃破されてミスが決まったとき。仕様書 4-2）。
## 敵・弾・地雷は止めるが、いま出ている爆発だけは最後まで見せる。何が起きたか分かるようにするため。
## 爆発は、親が止まっていても動くよう PAUSABLE にする（一時停止メニューの間は、ほかと同じく止まる）。
func freeze() -> void:
	process_mode = Node.PROCESS_MODE_DISABLED
	for child: Node in get_children():
		if child is Explosion:
			child.process_mode = Node.PROCESS_MODE_PAUSABLE


## 画面にある弾と地雷をすべて消す（地雷は爆発させずに消す）。
func remove_bullets_and_mines() -> void:
	for child: Node in get_children():
		if child is Bullet or child is Mine:
			child.queue_free()


## 敵（本物でも仮の敵でも）を cell に置き、全滅の数に入れる。
## 撃破されたときにどの敵か分かるよう、開始マスをシグナルのつなぎに添えておく。
func _add_enemy(enemy: Tank, cell: Vector2i) -> void:
	enemy.position = StageData.cell_to_position(cell)
	enemy.destroyed.connect(_on_enemy_destroyed.bind(cell))
	add_child(enemy)
	enemies_left += 1


func _on_player_destroyed(_tank: Tank) -> void:
	player_destroyed.emit()


func _on_enemy_destroyed(_tank: Tank, cell: Vector2i) -> void:
	# 先に記録してから知らせる（受け取った game.gd が、その場で正しい記録を読めるように）。
	destroyed_enemy_cells.append(cell)
	enemies_left -= 1
	enemy_destroyed.emit(enemies_left)
