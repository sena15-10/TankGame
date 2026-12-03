extends Node2D
## 地雷の確認用: 2面に自機と敵を置く。敵は撃ってこない（茶の敵は往復だけする）。
## 右クリックかスペースで地雷を置く。R キーでやり直す。

const STAGE_NUMBER: int = 2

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
	var player_text: String = "撃破"
	var mines_text: String = "-"
	if is_instance_valid(_world.player):
		player_text = "生存"
		mines_text = str(_world.player.get_mines_available())
	_label.text = "地雷の確認  自機 %s  敵 %d  置ける地雷 %s   [右クリック/スペース] 置く  [R] やり直し" % [
			player_text, _world.enemies_left, mines_text]


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo \
			and key_event.physical_keycode == KEY_R:
		_start()


func _start() -> void:
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(STAGE_NUMBER))
	if data == null:
		return
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_world = World.new()
	add_child(_world)
	_world.build(data)
	# 落ち着いて試せるよう、敵が自機をねらわないようにする。
	for enemy: Enemy in _world.get_enemies():
		enemy.target = null
