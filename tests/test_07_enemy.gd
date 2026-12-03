extends Node2D
## 段階7の確認用: 面を選んで、自機と敵を置く（クリアやミスの処理はまだ無い）。
## 1 / 2 / 3 / 4 キーで面を選び、R キーで同じ面をやり直す。

var _world: World = null
var _stage_number: int = 1
var _label: Label = null


func _ready() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	add_child(hud)
	_label = Label.new()
	_label.position = Vector2(8.0, 4.0)
	hud.add_child(_label)
	_start_stage(1)


func _process(_delta: float) -> void:
	if _world == null:
		return
	var states: PackedStringArray = PackedStringArray()
	for enemy: Enemy in _world.get_enemies():
		states.append(enemy.get_state_name())
	var player_text: String = "生存" if is_instance_valid(_world.player) else "撃破"
	_label.text = "段階7 STAGE %d  自機 %s  敵 %d [%s]   [1][2][3][4] 面  [R] やり直し" % [
			_stage_number, player_text, _world.enemies_left, ", ".join(states)]


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	match key_event.physical_keycode:
		KEY_1:
			_start_stage(1)
		KEY_2:
			_start_stage(2)
		KEY_3:
			_start_stage(3)
		KEY_4:
			_start_stage(4)
		KEY_R:
			_start_stage(_stage_number)


func _start_stage(stage_number: int) -> void:
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(stage_number))
	if data == null:
		return
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_stage_number = stage_number
	_world = World.new()
	add_child(_world)
	_world.build(data)
