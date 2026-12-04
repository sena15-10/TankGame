extends Node2D
## 段階6の確認用: 1面の壁の中に、自機と動かない的（灰色の戦車）を置く。
## R キーでやり直す。

const STAGE_SCENE: PackedScene = preload("res://scenes/stage.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const TANK_SCENE: PackedScene = preload("res://scenes/tank.tscn")
const TARGET_COLOR: Color = Color(0.55, 0.55, 0.55)
const TARGET_CELLS: Array[Vector2i] = [Vector2i(9, 4), Vector2i(7, 11), Vector2i(17, 7)]

var _label: Label = null
var _player_alive: bool = true
var _targets_left: int = 0


func _ready() -> void:
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(1))
	if data == null:
		return
	var stage: Stage = STAGE_SCENE.instantiate() as Stage
	add_child(stage)
	stage.build(data)

	var player: Player = PLAYER_SCENE.instantiate() as Player
	player.position = StageData.cell_to_position(data.player_cell)
	player.destroyed.connect(_on_player_destroyed)
	add_child(player)

	var target_stats: TankStats = TankStats.new()
	target_stats.body_color = TARGET_COLOR
	for cell: Vector2i in TARGET_CELLS:
		var target: Tank = TANK_SCENE.instantiate() as Tank
		target.stats = target_stats
		target.position = StageData.cell_to_position(cell)
		target.collision_layer = Constants.LAYER_ENEMY
		target.collision_mask = 0
		target.destroyed.connect(_on_target_destroyed)
		add_child(target)
		_targets_left += 1

	_label = Label.new()
	_label.position = Vector2(8.0, 4.0)
	add_child(_label)


func _process(_delta: float) -> void:
	if _label == null:
		return
	var bullet_count: int = get_tree().get_nodes_in_group(Bullet.GROUP).size()
	_label.text = "段階6: 的 %d / 自機 %s / 弾 %d   [R] やり直し" % [
			_targets_left, "生存" if _player_alive else "撃破", bullet_count]


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event != null and key_event.pressed and key_event.physical_keycode == KEY_R:
		get_tree().reload_current_scene()


func _on_player_destroyed(_tank: Tank) -> void:
	_player_alive = false


func _on_target_destroyed(_tank: Tank) -> void:
	_targets_left -= 1
