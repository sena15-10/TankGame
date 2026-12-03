extends Node2D
## 反射照準の確認用: 壁をはさんで緑の敵と自機を置く。
## 緑の敵が壁で跳ね返る弾で自機を狙ってくることを確認する。R キーでやり直す。

const ENEMY_GREEN_SCENE: PackedScene = preload("res://scenes/enemy_green.tscn")
const GREEN_CELL: Vector2i = Vector2i(19, 8)
const STAGE_LINES: PackedStringArray = [
	"##########################",
	"#........................#",
	"#........................#",
	"#........................#",
	"#...........##...........#",
	"#...........##...........#",
	"#...........##...........#",
	"#...........##...........#",
	"#....P......##...........#",
	"#...........##...........#",
	"#...........##...........#",
	"#...........##...........#",
	"#...........##...........#",
	"#...........##...........#",
	"#........................#",
	"#........................#",
	"#........................#",
	"##########################",
]

var _world: World = null
var _enemy: Enemy = null
var _label: Label = null


func _ready() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	add_child(hud)
	_label = Label.new()
	_label.position = Vector2(8.0, 4.0)
	hud.add_child(_label)
	_start()


func _process(_delta: float) -> void:
	if _world == null:
		return
	var player_text: String = "生存" if is_instance_valid(_world.player) else "撃破"
	var enemy_text: String = _enemy.get_state_name() if is_instance_valid(_enemy) else "撃破"
	_label.text = "反射照準の確認  自機 %s  緑の敵 [%s]   [WASD] 移動  [R] やり直し" % [
			player_text, enemy_text]


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo \
			and key_event.physical_keycode == KEY_R:
		_start()


func _start() -> void:
	var data: StageData = StageLoader.parse("\n".join(STAGE_LINES), "test_ricochet_aim")
	if data == null:
		return
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_world = World.new()
	add_child(_world)
	_world.build(data)

	_enemy = ENEMY_GREEN_SCENE.instantiate() as Enemy
	_enemy.position = StageData.cell_to_position(GREEN_CELL)
	_enemy.target = _world.player
	_world.add_child(_enemy)
