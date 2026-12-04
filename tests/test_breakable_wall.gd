extends Node2D
## 壊れる壁の確認用: レンガ模様の赤い壁（地形の記号 ~）に囲まれた場所に自機を置く。敵はいない。
## 右クリックかスペースで地雷を置き、爆風で壁が壊れることを確かめる。R キーでやり直す。

const STAGE_LINES: PackedStringArray = [
	"##########################",
	"#........................#",
	"#........................#",
	"#......~~~~~~~...........#",
	"#......~.....~...........#",
	"#......~.....~....~~.....#",
	"#......~..P..~....~~.....#",
	"#......~.....~...........#",
	"#......~.....~...........#",
	"#......~~~#~~~...........#",
	"#........................#",
	"#.............~#~#~......#",
	"#........................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"##########################",
]

var _world: World = null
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
	var walls_left: int = 0
	for child: Node in _world.get_children():
		if child is BreakableWall and not child.is_queued_for_deletion():
			walls_left += 1
	var player_text: String = "生存" if is_instance_valid(_world.player) else "撃破"
	_label.text = "壊れる壁の確認  自機 %s  壊れる壁 %d   [右クリック/スペース] 地雷  [R] やり直し" % [
			player_text, walls_left]


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo \
			and key_event.physical_keycode == KEY_R:
		_start()


func _start() -> void:
	var data: StageData = StageLoader.parse("\n".join(STAGE_LINES), "test_breakable_wall")
	if data == null:
		return
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_world = World.new()
	add_child(_world)
	_world.build(data)
