extends Node
## スマホなどのタッチ操作（TouchControls）の確認用。始まるとすぐ、指の動きをまねして、次のことを自動で調べて OK / NG を出す:
## ・出す: さわる前は部品を出さず、さわったら出す
## ・撃つ: ステージをさわっている間は、砲台が指を向き、ねらいの線が出る。指を離したら1発だけ撃つ。すばやく2回さわれば2発
## ・一瞬: さわってすぐ離して、1コマの中で終わっても、前の向きでなく、さわった所へ1発撃つ
## ・動く: 左がわのスティックを右へ倒すと右へ進み、離すと止まる。スティックを倒したまま、別の指で撃てる
## ・地雷: 地雷ボタンで地雷を1つ置く
## ・止める: 一時停止ボタンで Esc が届く（本編は一時停止）。その Esc では部品を隠さない
## ・マウスにもどる: タッチから作られたマウスの動きでは隠さず、本物のマウスを動かしたら隠す
## ・横長: 左右の帯が広い窓では、スティックは左の帯、地雷ボタンは右の帯に出る
## 調べ終わったら、マウスでドラッグすると指のかわりになる（Godot の設定で、マウスからタッチを作れるときだけ）。

enum Check { WAITING, OK, NG }

const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const PLAYER_START: Vector2 = Vector2(300.0, 288.0)
## ステージの右上（撃つ指を置く所）。スティックの場所（画面の左 3 割）より右。
const AIM_POINT: Vector2 = Vector2(600.0, 150.0)
## 左の端のスティックの場所の中（画面の左 3 割の中）と、そこから右へずらす量（px）。
const STICK_POINT: Vector2 = Vector2(100.0, 400.0)
const STICK_DRAG: Vector2 = Vector2(50.0, 0.0)
const NORMAL_WINDOW: Vector2i = Vector2i(1248, 864)
const WIDE_WINDOW: Vector2i = Vector2i(1920, 1080)
## 1920×1080 での左の帯の真ん中（帯は横 96）。
const WIDE_STICK_POINT: Vector2 = Vector2(48.0, 400.0)
const MOVE_SECONDS: float = 0.3
## 撃ったあと、弾が出たかを数えるまで待つ時間（秒）。指を離してから撃つのを待つ時間より長くする。
const SHOT_WAIT_SECONDS: float = 0.35
const QUICK_TAP_GAP_SECONDS: float = 0.05
const ANGLE_EPSILON: float = 0.02
const ESCAPE_DEVICE: int = TouchControls.PAUSE_KEY_DEVICE
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)

var _label: Label = null
var _arena: Node2D = null
var _player: Player = null
var _escape_seen: bool = false


func _ready() -> void:
	_label = Label.new()
	_label.position = LABEL_POSITION
	_arena = Node2D.new()
	add_child(_arena)
	var camera: Camera2D = Camera2D.new()
	camera.position = Vector2(416.0, 288.0)
	_arena.add_child(camera)
	_player = PLAYER_SCENE.instantiate() as Player
	_player.position = PLAYER_START
	_arena.add_child(_player)
	add_child(_label)
	TouchControls.install(get_tree())
	# 画面なしで動かすと窓が小さくなるので、ふつうの窓の大きさにそろえる。
	get_window().size = NORMAL_WINDOW
	await _frames(3)
	var shown: Check = _result(await _check_shown(), "出す")
	var fire: Check = _result(await _check_fire(), "撃つ")
	var instant: Check = _result(await _check_instant(), "一瞬")
	var move: Check = _result(await _check_move(), "動く")
	var mine: Check = _result(await _check_mine(_view().mine_center()), "地雷")
	var pause: Check = _result(await _check_pause(), "止める")
	var mouse: Check = _result(await _check_mouse(), "マウスにもどる")
	var wide: Check = _result(await _check_wide(), "横長")
	_label.text = ("タッチ操作の確認: 出す %s / 撃つ %s / 一瞬 %s / 動く %s / 地雷 %s / 止める %s / マウスにもどる %s"
			+ " / 横長 %s") % [CHECK_PLAIN[shown], CHECK_PLAIN[fire], CHECK_PLAIN[instant], CHECK_PLAIN[move],
			CHECK_PLAIN[mine], CHECK_PLAIN[pause], CHECK_PLAIN[mouse], CHECK_PLAIN[wide]]
	print(_label.text)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and key.physical_keycode == KEY_ESCAPE and key.device == ESCAPE_DEVICE:
		_escape_seen = true


func _check_shown() -> bool:
	var hidden_before: bool = not TouchControls.active and not _view().visible
	await _tap(0, Vector2(700.0, 500.0))
	await _wait(SHOT_WAIT_SECONDS)
	return hidden_before and TouchControls.active and _view().visible


func _check_fire() -> bool:
	var before: int = _bullet_count()
	_touch(0, AIM_POINT, true)
	await _frames(3)
	var expected_angle: float = (AIM_POINT - _player.global_position).angle()
	var turret: Node2D = _player.get_node("Turret") as Node2D
	var aimed: bool = absf(angle_difference(turret.global_rotation, expected_angle)) < ANGLE_EPSILON
	var line_shown: bool = (_player.get_node("AimLine") as Node2D).visible
	var held_no_shot: bool = _bullet_count() == before
	_touch(0, AIM_POINT, false)
	await _wait(SHOT_WAIT_SECONDS)
	var one_shot: bool = _bullet_count() == before + 1
	var line_hidden: bool = not (_player.get_node("AimLine") as Node2D).visible
	_clear_bullets()
	await _frames(2)
	await _tap(0, AIM_POINT)
	await _wait(QUICK_TAP_GAP_SECONDS)
	await _tap(0, AIM_POINT)
	await _wait(SHOT_WAIT_SECONDS)
	var two_shots: bool = _bullet_count() == 2
	_clear_bullets()
	if not (aimed and line_shown and held_no_shot and one_shot and line_hidden and two_shots):
		print("  撃つ: 向き %s・線 %s・押している間は撃たない %s・1発 %s・離したら線が消える %s・2回で2発 %s" % [
				aimed, line_shown, held_no_shot, one_shot, line_hidden, two_shots])
	return aimed and line_shown and held_no_shot and one_shot and line_hidden and two_shots


## 画面がカクついたときなどは、さわった知らせと離した知らせが、同じフレームにまとめて届く。
func _check_instant() -> bool:
	# 撃つ間隔を待っているうちは、その間に砲台が向きを変えるので、すぐに撃てるときで試す。
	await _wait(_player.stats.fire_interval)
	_player.aim_turret_at(_player.global_position + Vector2.DOWN)
	_touch(0, AIM_POINT, true)
	_touch(0, AIM_POINT, false)
	await _wait(SHOT_WAIT_SECONDS)
	var expected_angle: float = (AIM_POINT - _player.global_position).angle()
	var ok: bool = _bullet_count() == 1
	for node: Node in get_tree().get_nodes_in_group(Bullet.GROUP):
		var angle: float = (node as Bullet).direction.angle()
		if absf(angle_difference(angle, expected_angle)) >= ANGLE_EPSILON:
			print("  一瞬: %.0f 度へ撃った（さわった所は %.0f 度）" % [rad_to_deg(angle), rad_to_deg(expected_angle)])
			ok = false
	_clear_bullets()
	await _frames(2)
	return ok


func _check_move() -> bool:
	var start: Vector2 = _player.global_position
	_touch(0, STICK_POINT, true)
	_drag(0, STICK_POINT + STICK_DRAG)
	await _wait(MOVE_SECONDS)
	var moved_right: bool = _player.global_position.x > start.x + 1.0 and TouchControls.move.x > 0.5
	# スティックを倒したまま、2本目の指で撃つ。
	await _tap(1, AIM_POINT)
	await _wait(SHOT_WAIT_SECONDS)
	var shot_while_moving: bool = _bullet_count() == 1 and TouchControls.move.x > 0.5
	_touch(0, STICK_POINT + STICK_DRAG, false)
	await _frames(2)
	var stopped_at: Vector2 = _player.global_position
	await _wait(MOVE_SECONDS)
	var stopped: bool = TouchControls.move.is_zero_approx() and _player.global_position.distance_to(stopped_at) < 0.5
	_clear_bullets()
	_player.global_position = PLAYER_START
	if not (moved_right and shot_while_moving and stopped):
		print("  動く: 右へ %s・倒したまま撃つ %s・離すと止まる %s" % [moved_right, shot_while_moving, stopped])
	return moved_right and shot_while_moving and stopped


func _check_mine(at: Vector2) -> bool:
	var before: int = get_tree().get_nodes_in_group(Mine.GROUP).size()
	await _tap(0, at)
	await _frames(3)
	var placed: bool = get_tree().get_nodes_in_group(Mine.GROUP).size() == before + 1
	for mine: Node in get_tree().get_nodes_in_group(Mine.GROUP):
		mine.queue_free()
	await _frames(2)
	return placed and _bullet_count() == 0


func _check_pause() -> bool:
	_escape_seen = false
	await _tap(0, _view().pause_center())
	await _frames(3)
	return _escape_seen and TouchControls.active


func _check_mouse() -> bool:
	var emulated: InputEventMouseMotion = InputEventMouseMotion.new()
	emulated.device = InputEvent.DEVICE_ID_EMULATION
	emulated.relative = Vector2(5.0, 0.0)
	Input.parse_input_event(emulated)
	await _frames(2)
	var kept: bool = TouchControls.active
	var real: InputEventMouseMotion = InputEventMouseMotion.new()
	real.relative = Vector2(5.0, 0.0)
	Input.parse_input_event(real)
	await _frames(2)
	return kept and not TouchControls.active and not _view().visible


func _check_wide() -> bool:
	get_window().size = WIDE_WINDOW
	await _frames(3)
	var view: TouchControlsView = _view()
	var bands: bool = view.has_wide_bands() and view.stick_area().size.x <= 96.5 \
			and view.mine_center().x > WideFrame.game_rect(get_viewport()).end.x
	var start: Vector2 = _player.global_position
	_touch(0, WIDE_STICK_POINT, true)
	_drag(0, WIDE_STICK_POINT + STICK_DRAG)
	await _wait(MOVE_SECONDS)
	var moved: bool = _player.global_position.x > start.x + 1.0
	_touch(0, WIDE_STICK_POINT + STICK_DRAG, false)
	await _frames(2)
	var mine: bool = await _check_mine(view.mine_center())
	get_window().size = NORMAL_WINDOW
	await _frames(3)
	if not (bands and moved and mine):
		print("  横長: 帯に置く %s・帯のスティックで動く %s・帯の地雷ボタン %s" % [bands, moved, mine])
	return bands and moved and mine


func _view() -> TouchControlsView:
	return get_tree().root.get_node("TouchControls/View") as TouchControlsView


func _touch(index: int, at: Vector2, pressed: bool) -> void:
	var touch: InputEventScreenTouch = InputEventScreenTouch.new()
	touch.index = index
	touch.position = _to_window(at)
	touch.pressed = pressed
	Input.parse_input_event(touch)


func _drag(index: int, at: Vector2) -> void:
	var drag: InputEventScreenDrag = InputEventScreenDrag.new()
	drag.index = index
	drag.position = _to_window(at)
	Input.parse_input_event(drag)


## 画面（ゲームの座標）の位置を、窓の位置に直す。指の知らせは窓の位置で届き、Godot が画面の位置に直すため。
func _to_window(at: Vector2) -> Vector2:
	return get_tree().root.get_final_transform() * at


func _tap(index: int, at: Vector2) -> void:
	_touch(index, at, true)
	await _frames(2)
	_touch(index, at, false)
	await _frames(1)


func _bullet_count() -> int:
	return get_tree().get_nodes_in_group(Bullet.GROUP).size()


func _clear_bullets() -> void:
	for bullet: Node in get_tree().get_nodes_in_group(Bullet.GROUP):
		bullet.queue_free()


## 指の知らせは、次のふつうのフレームでまとめて届くので、ふつうのフレームと物理のフレームの両方を待つ。
func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame
		await get_tree().physics_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _result(ok: bool, label: String) -> Check:
	if not ok:
		print("  %s: NG" % label)
	return Check.OK if ok else Check.NG
