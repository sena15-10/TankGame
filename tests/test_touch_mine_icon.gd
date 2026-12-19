extends Node
## タッチの地雷ボタンの絵（TouchControlsView）の確認用。始まるとすぐ、指の動きをまねして、次のことを自動で調べて OK / NG を出す:
## ・絵: ボタンの地雷の絵が、ステージに置いた地雷（Mine）と同じ色（黄色・黒いふち・赤いランプ）
## ・数: ボタンに出す数が、自機がいま置ける地雷の数と同じ。置くと減り、地雷が消えると元にもどる
## ・灰色: 置ける数が 0 になったら、絵を灰色にする（押しても置けない）

enum Check { WAITING, OK, NG }

const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const PLAYER_START: Vector2 = Vector2(300.0, 288.0)
const NORMAL_WINDOW: Vector2i = Vector2i(1248, 864)
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)

var _label: Label = null
var _player: Player = null


func _ready() -> void:
	_label = Label.new()
	_label.position = LABEL_POSITION
	var arena: Node2D = Node2D.new()
	add_child(arena)
	var camera: Camera2D = Camera2D.new()
	camera.position = Vector2(416.0, 288.0)
	arena.add_child(camera)
	_player = PLAYER_SCENE.instantiate() as Player
	_player.position = PLAYER_START
	arena.add_child(_player)
	add_child(_label)
	TouchControls.install(get_tree())
	get_window().size = NORMAL_WINDOW
	TouchControls.active = true
	await _frames(3)
	var look: Check = _result(_check_look(), "絵")
	var count: Check = _result(await _check_count(), "数")
	var empty: Check = _result(await _check_empty(), "灰色")
	_label.text = "地雷ボタンの絵の確認: 絵 %s / 数 %s / 灰色 %s" % [CHECK_PLAIN[look], CHECK_PLAIN[count], CHECK_PLAIN[empty]]
	print(_label.text)


func _exit_tree() -> void:
	TouchControls.active = false


func _check_look() -> bool:
	var ok: bool = TouchControlsView.MINE_BODY_COLOR == Mine.BODY_COLOR \
			and TouchControlsView.MINE_OUTLINE_COLOR == Mine.OUTLINE_COLOR \
			and TouchControlsView.MINE_LAMP_COLOR == Mine.LAMP_ON_COLOR \
			and TouchControlsView.mine_body_color(_player.get_mines_available()) == Mine.BODY_COLOR
	if not ok:
		print("  絵: ステージの地雷と色がちがう")
	return ok


## 置ける数（はじめ 2）を出し、1つ置くと 1 になり、地雷が消えると 2 にもどる。
func _check_count() -> bool:
	var start: int = TouchControls.mines_left
	var matches: bool = start == _player.get_mines_available() and start > 0
	await _tap(_view().mine_center())
	await _frames(3)
	var after_place: int = TouchControls.mines_left
	_clear_mines()
	await _frames(3)
	var after_clear: int = TouchControls.mines_left
	var ok: bool = matches and after_place == start - 1 and after_clear == start
	if not ok:
		print("  数: はじめ %d（自機 %d）→ 置いた %d → 消えた %d" % [start, _player.get_mines_available(), after_place,
				after_clear])
	return ok


## 置ける数がなくなるまで置くと 0 になり、絵が灰色になる。0 のときに押しても、地雷は増えない。
func _check_empty() -> bool:
	for i: int in _player.get_mines_available():
		await _tap(_view().mine_center())
		await _frames(2)
	var zero: bool = TouchControls.mines_left == 0
	var grey: bool = TouchControlsView.mine_body_color(TouchControls.mines_left) == TouchControlsView.MINE_EMPTY_BODY_COLOR
	var placed: int = get_tree().get_nodes_in_group(Mine.GROUP).size()
	await _tap(_view().mine_center())
	await _frames(2)
	var not_more: bool = get_tree().get_nodes_in_group(Mine.GROUP).size() == placed
	# 置いた地雷が自機の下で爆発しないよう、すぐに片づける。
	_clear_mines()
	await _frames(2)
	if not (zero and grey and not_more):
		print("  灰色: 0 になる %s・灰色 %s・それ以上置かない %s" % [zero, grey, not_more])
	return zero and grey and not_more


func _clear_mines() -> void:
	for mine: Node in get_tree().get_nodes_in_group(Mine.GROUP):
		mine.get_parent().remove_child(mine)
		mine.queue_free()


func _view() -> TouchControlsView:
	return get_tree().root.get_node("TouchControls/View") as TouchControlsView


func _tap(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var touch: InputEventScreenTouch = InputEventScreenTouch.new()
		touch.index = 0
		# 指の知らせは窓の位置で届き、Godot が画面の位置に直すため、窓の位置にして送る。
		touch.position = get_tree().root.get_final_transform() * at
		touch.pressed = pressed
		Input.parse_input_event(touch)
		await _frames(2)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame
		await get_tree().physics_frame


func _result(ok: bool, label: String) -> Check:
	if not ok:
		print("  %s: NG" % label)
	return Check.OK if ok else Check.NG
