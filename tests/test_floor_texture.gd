extends Node2D
## 床の画像の確認用。本物の面を読み込み、自機と敵をそのまま動かす。
## 見るところ:
## - 床に木の板の画像が貼られ、つなぎ目（画像のはし）がどこにも見えない
## - 板の継ぎ目がマスの区切りに重なっている。面を変えると板の並びが変わる
## - [I] で画像の床と図形の床を切りかえて、見比べられる
## [N] 次の面  [B] 前の面  [I] 画像/図形  [R] やり直し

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
	_label.text = "床の画像の確認 STAGE %d  床: %s   [N]/[B] 面  [I] 画像/図形  [R] やり直し" % [
			_stage_number, "画像" if VisualStyle.use_images else "図形"]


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
		KEY_I:
			VisualStyle.use_images = not VisualStyle.use_images
			_redraw_stage()
		KEY_R:
			_start_stage(_stage_number)


func _redraw_stage() -> void:
	if _world == null:
		return
	for child: Node in _world.get_children():
		if child is Stage:
			(child as Stage).queue_redraw()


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
