extends Node2D
## 床の板模様と色むらの確認用（仕様書 11-4）。本物の面を読み込み、自機と敵をそのまま動かす。
## 見るところ:
## - 床が横長の板を並べたフローリングになり、板ごとに色が少しちがう。木目の線・節・ぼんやりした色むらがある
## - 板の継ぎ目はマスの区切りに重なり、マスの目安（格子の線）も今までどおり見える
## - 同じ面を開き直しても、同じ模様になる（[R] で確かめる）
## - 床の模様が、地雷・穴・弾・キャタピラの跡と見まちがえない
## [N] 次の面  [B] 前の面  [R] やり直し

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


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	var stage_count: int = StageLoader.count_stages()
	match key_event.physical_keycode:
		KEY_N:
			_start_stage(_stage_number % stage_count + 1)
		KEY_B:
			_start_stage((_stage_number + stage_count - 2) % stage_count + 1)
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
	if _label != null:
		_label.text = "床の板模様の確認 STAGE %d   [N]/[B] 面  [R] やり直し" % _stage_number
