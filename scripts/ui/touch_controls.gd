class_name TouchControls
extends CanvasLayer
## スマホなどのタッチ画面で 1P を動かす部品（仕様書 4-1）。
## 左がわのスティックで動く。それ以外の所をさわると、自機からさわった所への向きに砲台を向け、指を離したときに
## 撃つ（指を置いている間は、ねらいの線が指までのびるので、跳ね返りをねらうときは指をずらして角度を合わせる）。
## 右がわの「地雷」ボタン（地雷の絵と、置ける数）で地雷を置き、左上の「II」ボタンは Esc と同じ（本編は一時停止）。
## 画面がタッチされたら出し、マウスやキーが使われたら隠す（タッチ画面つきの PC でも困らないように）。
## 指の中身は static の変数に入れておき、PlayerInput が 1P の操作として読む（自機はこれまでどおり PlayerInput だけを見る）。
## 使い方: タイトル画面の _ready で install を1回呼ぶ。

## 部品を描く層。ゲームの絵や文字より上にする。
const LAYER_INDEX: int = 50
## スティックをこれより小さく倒したときは、倒していないことにする（指の小さなぶれで動かないように）。
const STICK_DEADZONE: float = 0.15
## 指を離してから、この時間（秒）の間は撃つのを待つ（間隔や弾の数で今は撃てなくても、すぐあとに撃てれば撃つ。
## 自機の撃つ間隔 0.22 秒より少し長くして、すばやく続けてさわっても、1回さわれば1発出るようにする）。
const FIRE_BUFFER_SECONDS: float = 0.25
## 一時停止ボタンが出す Esc の、機器の番号。自分で出した Esc で「キーが使われた」と思って隠さないための目印。
const PAUSE_KEY_DEVICE: int = -100
## Esc で動く、Godot がはじめから持っている操作（前の画面へもどる・窓を閉じる）。
const ESCAPE_ACTIONS: Array[StringName] = [&"ui_cancel", &"ui_close_dialog"]
const NO_FINGER: int = -1
## 1P の操作がこの時間（ミリ秒）より前から読まれていなければ、遊んでいる自機はいないとみなす（メニューの画面など）。
const PLAYER_SEEN_MSEC: int = 200

## いまタッチで遊んでいるか（最後にさわった・使ったのがタッチか）。
static var active: bool = false
## スティックで進む向き（長さ1以下）。
static var move: Vector2 = Vector2.ZERO
## 撃つための指を置いているか（置いている間は、ねらいの線を指まで出す）。
static var aiming: bool = false
## 撃つための指の場所（画面の座標）。指を離したあとも、撃ち終わるまで残す。
static var aim_screen: Vector2 = Vector2.ZERO
## 1P がいま置ける地雷の数（地雷ボタンに出す）。まだ分からなければ -1。PlayerInput が毎フレーム入れる。
static var mines_left: int = -1
static var _fire_until_msec: int = -1
static var _mine_pending: bool = false
static var _current: TouchControls = null
## PlayerInput が最後に 1P の操作を読んだ時刻（ミリ秒）。まだなら -1。
static var _player_read_msec: int = -1
## 自機がいなくても「II」だけを出す場面だと、最後に知らされた時刻（ミリ秒）。まだなら -1。
static var _watch_msec: int = -1
## 部品の上に出ている画面（一時停止・リザルト）の番号。出ている間は部品を隠し、さわっても動かさない（ボタンと重ならない
## ように）。画面のクラスを見ないのは、参照を輪にしないため。
static var _covers: Dictionary[int, bool] = {}

var _stick_finger: int = NO_FINGER
var _stick_center: Vector2 = Vector2.ZERO
var _aim_finger: int = NO_FINGER
var _view: TouchControlsView = null


static func install(tree: SceneTree) -> void:
	if is_instance_valid(_current):
		return
	_current = TouchControls.new()
	_current.name = "TouchControls"
	tree.root.add_child.call_deferred(_current)


## screen が部品の上に出た（true）・消えた（false）。止めている間は _process が呼ばれないので、隠すのはその場で行う
## （出しなおすのは、動き出してからの _process）。
static func set_covered(screen: Object, covered: bool) -> void:
	_covers.erase(screen.get_instance_id())
	if not covered:
		return
	_covers[screen.get_instance_id()] = true
	if is_instance_valid(_current) and _current._view != null:
		_current._view.hide()
		_current._release_all()


## 1P の操作を読んだことを知らせる。PlayerInput が毎フレーム呼ぶ（自機がいる間だけ部品を出すため）。
static func note_player_read() -> void:
	_player_read_msec = Time.get_ticks_msec()


## 自機はもういないが、戦いは続いていることを知らせる。続いている間、毎フレーム呼ぶ（Wi-Fi の2人で、自分だけが撃破された
## とき。スマホには Esc がないので、「II」だけを残して、止めたりやめたりできるようにする）。
static func note_watching() -> void:
	_watch_msec = Time.get_ticks_msec()


## 撃つための指の場所（世界の座標）。カメラで動いた分も直す。
static func aim_world(viewport: Viewport) -> Vector2:
	return viewport.get_canvas_transform().affine_inverse() * aim_screen


## 砲台を指へ向けるか（指を置いている間と、離してから撃ち終わるまで）。
static func has_aim() -> bool:
	return aiming or _fire_until_msec >= 0


## 撃つか。指を離したあと、撃てるようになった最初のフレームで1回だけ true（1回さわって1発）。
static func take_fire(can_fire_now: bool) -> bool:
	if _fire_until_msec < 0:
		return false
	if Time.get_ticks_msec() > _fire_until_msec:
		_fire_until_msec = -1
		return false
	if not can_fire_now:
		return false
	_fire_until_msec = -1
	return true


## 地雷のボタンが押されたか（押されたあと、最初に読んだ1回だけ true）。
static func take_mine() -> bool:
	var pressed: bool = _mine_pending
	_mine_pending = false
	return pressed


func _ready() -> void:
	layer = LAYER_INDEX
	# 一時停止の間は止める（メニューのボタンは、ふつうのタップで押せる）。
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_add_escape_to_actions()
	_view = TouchControlsView.new()
	_view.name = "View"
	add_child(_view)
	_view.hide()


func _process(_delta: float) -> void:
	var playing: bool = _has_player()
	_view.visible = active and (playing or _is_watching()) and _covers.is_empty()
	if _view.visible:
		_view.pause_only = not playing
		_view.stick_held = _stick_finger != NO_FINGER
		_view.stick_center = _stick_center
		_view.queue_redraw()


func _notification(what: int) -> void:
	# 止めている間に離した指は知らせが来ないので、止める前と後で指を忘れる（動きっぱなしにならないように）。
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_UNPAUSED:
		_release_all()
	# Android の「戻る」は Esc と同じにする（戦っている間は一時停止、重ねた画面では1つ前へ）。タイトルでは何も起きない。
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_send_escape()


func _input(event: InputEvent) -> void:
	var touch: InputEventScreenTouch = event as InputEventScreenTouch
	if touch != null:
		active = true
		if touch.pressed:
			_on_finger_down(touch.index, touch.position)
		else:
			_on_finger_up(touch.index, touch.position)
		return
	var drag: InputEventScreenDrag = event as InputEventScreenDrag
	if drag != null:
		_on_finger_moved(drag.index, drag.position)
		return
	if active and _is_other_device(event):
		active = false
		_release_all()


func _on_finger_down(finger: int, at: Vector2) -> void:
	var playing: bool = _has_player()
	if not (playing or _is_watching()) or not _covers.is_empty():
		return
	if at.distance_to(_view.pause_center()) <= TouchControlsView.PAUSE_BUTTON_RADIUS + TouchControlsView.BUTTON_MARGIN:
		_send_escape()
	elif not playing:
		return
	elif at.distance_to(_view.mine_center()) <= TouchControlsView.MINE_BUTTON_RADIUS:
		_mine_pending = true
	elif _view.stick_area().has_point(at):
		_stick_finger = finger
		_stick_center = at
		move = Vector2.ZERO
	else:
		_aim_finger = finger
		aiming = true
		aim_screen = at


func _on_finger_moved(finger: int, at: Vector2) -> void:
	if finger == _stick_finger:
		var tilt: Vector2 = ((at - _stick_center) / TouchControlsView.STICK_RADIUS).limit_length(1.0)
		move = tilt if tilt.length() >= STICK_DEADZONE else Vector2.ZERO
	elif finger == _aim_finger:
		aim_screen = at


func _on_finger_up(finger: int, at: Vector2) -> void:
	if finger == _stick_finger:
		_stick_finger = NO_FINGER
		move = Vector2.ZERO
	elif finger == _aim_finger:
		_aim_finger = NO_FINGER
		aiming = false
		aim_screen = at
		_fire_until_msec = Time.get_ticks_msec() + int(FIRE_BUFFER_SECONDS * 1000.0)


func _release_all() -> void:
	_stick_finger = NO_FINGER
	_aim_finger = NO_FINGER
	move = Vector2.ZERO
	aiming = false
	_fire_until_msec = -1
	_mine_pending = false


## マウス（タッチから作られたものではない）やキー、パッドが使われたか。
func _is_other_device(event: InputEvent) -> bool:
	if event.device == InputEvent.DEVICE_ID_EMULATION or event.device == PAUSE_KEY_DEVICE:
		return false
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		return not motion.relative.is_zero_approx()
	return (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) \
			and event.is_pressed()


## Esc を押して離したことにする（「II」と Android の「戻る」。本編は一時停止、あそびかたとテストプレイは終わる。キーの Esc と同じ）。
func _send_escape() -> void:
	for pressed: bool in [true, false]:
		Input.parse_input_event(_make_escape(pressed))


static func _make_escape(pressed: bool) -> InputEventKey:
	var key: InputEventKey = InputEventKey.new()
	key.keycode = KEY_ESCAPE
	key.physical_keycode = KEY_ESCAPE
	key.pressed = pressed
	key.device = PAUSE_KEY_DEVICE
	return key


## 自分で出した Esc でも、ESCAPE_ACTIONS の操作が動くようにする。Godot の操作は、本物のキーボードの番号の Esc にしか
## 合わないので、足しておかないと、操作の名前で調べる画面（≡ メニュー・Wi-Fi の部屋）と Godot の窓（ステージメイクの
## 保存の窓など）が、Android の「戻る」で閉じない。
static func _add_escape_to_actions() -> void:
	var escape: InputEventKey = _make_escape(false)
	for action: StringName in ESCAPE_ACTIONS:
		if not InputMap.event_is_action(escape, action, true):
			InputMap.action_add_event(action, escape)


## 1P がいま遊んでいるか（PlayerInput が少し前に 1P の操作を読んだか）。
## Player や Tank を直接さがさないのは、Player → PlayerInput → ここ → Player とスクリプトの参照が輪になり、
## 読みこむ順番によって Tank のクラスが見つからなくなるため。
func _has_player() -> bool:
	return _player_read_msec >= 0 and Time.get_ticks_msec() - _player_read_msec <= PLAYER_SEEN_MSEC


func _is_watching() -> bool:
	return _watch_msec >= 0 and Time.get_ticks_msec() - _watch_msec <= PLAYER_SEEN_MSEC
