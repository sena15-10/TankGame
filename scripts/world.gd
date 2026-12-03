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
const ENEMY_GRAY_SCENE: PackedScene = preload("res://scenes/enemy_gray.tscn")
const ENEMY_BROWN_SCENE: PackedScene = preload("res://scenes/enemy_brown.tscn")
const BREAKABLE_WALL_SCENE: PackedScene = preload("res://scenes/breakable_wall.tscn")

var player: Player = null
var enemies_left: int = 0


## シーンツリーに入れた後で呼ぶ。
func build(data: StageData) -> void:
	var stage: Stage = STAGE_SCENE.instantiate() as Stage
	add_child(stage)
	stage.build(data)
	FloorDecals.get_or_create(self)

	for cell: Vector2i in data.breakable_cells:
		var breakable_wall: BreakableWall = BREAKABLE_WALL_SCENE.instantiate() as BreakableWall
		breakable_wall.position = StageData.cell_to_position(cell)
		add_child(breakable_wall)

	player = PLAYER_SCENE.instantiate() as Player
	player.position = StageData.cell_to_position(data.player_cell)
	player.destroyed.connect(_on_player_destroyed)
	add_child(player)

	for cell: Vector2i in data.gray_cells:
		_spawn_enemy(ENEMY_GRAY_SCENE, cell)
	for cell: Vector2i in data.brown_cells:
		_spawn_enemy(ENEMY_BROWN_SCENE, cell)


func get_enemies() -> Array[Enemy]:
	var enemies: Array[Enemy] = []
	for child: Node in get_children():
		var enemy: Enemy = child as Enemy
		if enemy != null and not enemy.is_queued_for_deletion():
			enemies.append(enemy)
	return enemies


## 画面にある弾と地雷をすべて消す（地雷は爆発させずに消す）。
func remove_bullets_and_mines() -> void:
	for child: Node in get_children():
		if child is Bullet or child is Mine:
			child.queue_free()


func _spawn_enemy(scene: PackedScene, cell: Vector2i) -> void:
	var enemy: Enemy = scene.instantiate() as Enemy
	enemy.position = StageData.cell_to_position(cell)
	enemy.target = player
	enemy.destroyed.connect(_on_enemy_destroyed)
	add_child(enemy)
	enemies_left += 1


func _on_player_destroyed(_tank: Tank) -> void:
	player_destroyed.emit()


func _on_enemy_destroyed(_tank: Tank) -> void:
	enemies_left -= 1
	enemy_destroyed.emit(enemies_left)
