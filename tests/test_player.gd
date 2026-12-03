extends Node2D
## 段階3・4・5の確認用: 1面の壁の中に自機だけを置く。

const STAGE_SCENE: PackedScene = preload("res://scenes/stage.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")

## 画面上部に出す操作説明。
@export var instructions: String = ""
## true にすると、画面にある弾の数を説明の後ろに出す。
@export var show_bullet_count: bool = false

var _label: Label = null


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

	_label = Label.new()
	_label.position = Vector2(8.0, 4.0)
	_label.text = instructions
	add_child(_label)


func _process(_delta: float) -> void:
	if show_bullet_count and _label != null:
		var count: int = get_tree().get_nodes_in_group(Bullet.GROUP).size()
		_label.text = "%s   弾 %d" % [instructions, count]
