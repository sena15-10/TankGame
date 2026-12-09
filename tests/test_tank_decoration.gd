extends Node2D
## 戦車の影と縁取りの確認用（仕様書 11-4）。本物の面を読み込み、自機と敵をそのまま動かす。
## 見るところ:
## - どの戦車にも、右下に少しずれた影がある（車体と砲台の両方。向きを変えても影は右下のまま）
## - 車体と砲台のまわりに明るい縁があり、木の壁のそばでも戦車だと分かる
## - 白の敵が消えている間は、影と縁取りも消えている（どこにいるか影でばれない）
## [N] 次の面  [B] 前の面  [D] 影と縁取りを出す/消す（くらべる用）  [R] やり直し

var _world: World = null
var _stage_number: int = 1
var _show_decoration: bool = true
var _label: Label = null


func _ready() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	add_child(hud)
	_label = Label.new()
	_label.position = Vector2(8.0, 4.0)
	hud.add_child(_label)
	_start_stage(1)


func _process(_delta: float) -> void:
	# 新しく出てきた戦車にも、今の表示/非表示を当てはめる。
	for tank: Node in get_tree().get_nodes_in_group(Tank.GROUP):
		var decoration: Node2D = tank.get_node_or_null(TankDecoration.NODE_NAME) as Node2D
		if decoration != null:
			decoration.visible = _show_decoration
	_label.text = "戦車の影と縁取り STAGE %d  影と縁取り %s   [N]/[B] 面  [D] 切りかえ  [R] やり直し" % [
			_stage_number, "あり" if _show_decoration else "なし"]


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
		KEY_D:
			_show_decoration = not _show_decoration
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
