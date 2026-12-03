extends Node2D
## 段階3・4の確認用: 1面の壁の中に自機だけを置く。

const STAGE_SCENE: PackedScene = preload("res://scenes/stage.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")

## 画面上部に出す操作説明。
@export var instructions: String = ""


func _ready() -> void:
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(1))
	if data == null:
		return
	var stage: Stage = STAGE_SCENE.instantiate() as Stage
	add_child(stage)
	stage.build(data)

	var player: Player = PLAYER_SCENE.instantiate() as Player
	player.position = StageData.cell_to_position(data.player_cell)
	add_child(player)

	var label: Label = Label.new()
	label.position = Vector2(8.0, 4.0)
	label.text = instructions
	add_child(label)
