class_name StageMakerTouch
extends Node
## タッチ（スマホなど）でステージメイクを使うための操作（仕様書 4-1）。StageMaker が _ready で子に足す。
## 指でマスを直接さわって置くと、指でマスが隠れてしまうので、「わく」を動かしてから置く作りにする:
## ・ステージをさわる（なぞる）と、わくがそのマスへ動くだけ（置かない・消さない）。十字キーは1マスずつ、押したままで続けて動く
## ・「置く」「消す」は、わくのマスに置く（消す）。押したままわくを動かすと通ったマスにも続けて置き、離すまでが1回分
## 　（「戻す」1回で、まとめて元にもどる）。置けないわけ・音・戻す記録は、マウスと同じ StageMakerMouse を通す
## ・「置くもの」のボタンで、部品・敵の色・床・壁をえらぶ一覧（StageMakerTouchChooser）が開く
## 部品は、はじめてタッチになったときに作る。PC の間は何も足さず、マウスやキーを使ったら、すべて元にもどす。
## 「置く」を押したまま別の指で十字キーを押せるよう、指は番号ごとに _input で受け取る。
## 上の段と「置くもの」のボタンは、ふつうの Button のまま（Godot 4.7 の Button は、2本目の指でも1回だけ動く）。
## ただし、押したら、続けて置くのはそこで終わり（そこまでが1回分）にする（「戻す」で、いま置いた分がちょうどもどり、
## そのあとに、記録のないまま置き続けてしまわないように）。

## 下の段に出す、タッチのときの操作の説明。
const GUIDE_TEXT: String = "タップ: わくを動かす ・ 十字キー: 1マスずつ ・ 置く／消す: 押したまま動かすと続けて"
## 十字キーを押したままにして、続けて動き始めるまでの時間と、そのあと1マス動く間隔（秒）。
const REPEAT_DELAY: float = 0.35
const REPEAT_INTERVAL: float = 0.08
const NO_FINGER: int = -1

var _maker: StageMaker = null
var _mouse: StageMakerMouse = null
var _view: Node2D = null
var _overlay: StageMakerOverlay = null
var _hint: StageMakerHint = null
var _layout: StageMakerTouchLayout = null
var _touch: bool = false
## タッチ用に足す部品（_make_parts で作る）。
var _layer: Control = null
var _pad: StageMakerTouchPad = null
var _tool_button: StageMakerTouchTool = null
var _chooser: StageMakerTouchChooser = null
var _cursor: StageMakerTouchCursor = null
var _menu_guard: StageMakerTouchMenuGuard = null
## PC のときに下の段へ出す説明（PC にもどすときに出し直す）。
var _pc_guide: String = ""
## ボタンを押している指（指の番号 → ボタン）と、「置く」「消す」を押している指・十字キーを押している指・ステージをなぞっている指。
var _keys: Dictionary[int, StageMakerTouchPad.PadKey] = {}
var _hold_finger: int = NO_FINGER
var _repeat_finger: int = NO_FINGER
var _repeat_left: float = 0.0
var _stage_finger: int = NO_FINGER
## 上の段か「置くもの」のボタンを押している指。
var _button_fingers: Array[int] = []
## 前のフレームに、一覧・メニュー・窓のどれかが出ていたか。
var _was_covered: bool = false
## 部品を置いたときの窓の形（変わったら置き直す）。
var _placed_for: Array[Rect2] = []


func _init(maker: StageMaker, mouse: StageMakerMouse) -> void:
	name = "Touch"
	_maker = maker
	_mouse = mouse


func _ready() -> void:
	_view = _maker.get_node(^"View") as Node2D
	_overlay = _maker.get_node(^"View/Overlay") as StageMakerOverlay
	_hint = _maker.get_node(^"%HintLabel") as StageMakerHint
	_layout = StageMakerTouchLayout.new(_maker)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _layout != null:
		_layout.free_parts()


## 下の段に出す説明。タッチの間はタッチの言葉、PC の間は pc_text をそのまま返す。
func guide(pc_text: String) -> String:
	_pc_guide = pc_text
	return GUIDE_TEXT if _touch else pc_text


## event が、タッチから作られたマウスの操作か（そのままだと、さわっただけで置かれてしまうので、編集画面は使わない）。
func swallows_mouse(event: InputEvent) -> bool:
	return event is InputEventMouse and (TouchTexts.prefers_touch() or event.device == InputEvent.DEVICE_ID_EMULATION)


## 編集画面が受け取った操作のうち、指のものをここで使う（使ったら true）。ステージをさわる・なぞると、わくが動く。
func on_stage_event(event: InputEvent) -> bool:
	if _chooser != null and _chooser.visible:
		# 一覧を開いている間の Esc（Android の「戻る」も）は、一覧を閉じるだけにする。
		var key: InputEventKey = event as InputEventKey
		if key != null and key.pressed and key.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_chooser.hide()
		return true
	if swallows_mouse(event):
		return true
	var touch: InputEventScreenTouch = event as InputEventScreenTouch
	var drag: InputEventScreenDrag = event as InputEventScreenDrag
	if touch == null and drag == null:
		return false
	# 一覧やメニューを閉じるためにさわった指では、わくを動かさない。
	if _was_covered:
		return true
	var at: Vector2 = Vector2.ZERO
	if touch != null:
		# ボタン（十字キー・置く・消す）を押した指と、離した指は、わくを動かさない。
		if not touch.pressed or _keys.has(touch.index):
			return true
		_stage_finger = touch.index
		at = touch.position
	elif drag.index == _stage_finger:
		at = drag.position
	else:
		return true
	var cell: Vector2i = Vector2i((_view.to_local(at) / float(Constants.TILE_SIZE)).floor())
	if StageEdit.is_inside(cell) and _clamped(cell) != _overlay.hover_cell:
		# さわった所へ飛んだときは、前のマスとの間をつながない（なぞったときだけ、間のマスにも置く）。
		_mouse.touch_move(_clamped(cell), touch != null)
	return true


func _process(delta: float) -> void:
	var touch: bool = TouchTexts.prefers_touch()
	if touch != _touch:
		_touch = touch
		if touch:
			_apply()
		else:
			_restore()
	if _menu_guard != null:
		_menu_guard.update()
	if not _touch:
		return
	# テストプレイの間は、編集用の部品を隠す（ゲームのスティックと「地雷」ボタンが出るため）。
	_layer.visible = not _maker.is_test_playing()
	var covered: bool = _maker.is_palette_open() or _chooser.visible or (_maker.get_node(^"Help") as Control).visible
	_pad.visible = not covered
	_tool_button.visible = not covered
	_was_covered = covered or _layout.is_window_open()
	if not _pad.is_visible_in_tree() or _was_covered:
		_release_all()
	var shape: Array[Rect2] = [get_viewport().get_visible_rect(), WideFrame.safe_rect(get_viewport())]
	if shape != _placed_for:
		_placed_for = shape
		_layout.place(get_viewport(), _pad, _tool_button)
	_tool_button.show_tool(_maker.selected_part, _maker.selected_enemy)
	if _repeat_finger != NO_FINGER:
		_repeat_left -= delta
		while _repeat_left <= 0.0:
			_repeat_left += REPEAT_INTERVAL
			_step(StageMakerTouchPad.DIRECTIONS[_keys[_repeat_finger]])


func _input(event: InputEvent) -> void:
	var touch: InputEventScreenTouch = event as InputEventScreenTouch
	if touch == null:
		return
	var began_on_button: bool = _button_fingers.has(touch.index)
	_button_fingers.erase(touch.index)
	if not touch.pressed:
		_release(touch.index)
		# ボタンの仕事は指を離したときなので、先にボタンを押し、離す前に「置く」を押したときも、ここで終わりにする
		# （「戻す」のあとに、記録のないまま置き続けないように）。この _input は、ボタンが動くより先に来る。
		if began_on_button and not touch.canceled and _is_on_button(touch.position):
			_release_keys()
		return
	if not _touch or not _pad.is_visible_in_tree() or _layout.is_window_open():
		return
	# 続けて置くのは、ボタンを押したここで終わりにする。ステージをなぞっている指は、そのまま使える。
	if _is_on_button(touch.position):
		_button_fingers.append(touch.index)
		_release_keys()
		return
	var at: Vector2 = _pad.get_global_transform_with_canvas().affine_inverse() * touch.position
	var key: StageMakerTouchPad.PadKey = _pad.key_at(at)
	if key == StageMakerTouchPad.PadKey.NONE:
		return
	_keys[touch.index] = key
	_pad.set_pressed(key, true)
	if StageMakerTouchPad.DIRECTIONS.has(key):
		_repeat_finger = touch.index
		_repeat_left = REPEAT_DELAY
		_step(StageMakerTouchPad.DIRECTIONS[key])
		return
	# 「置く」と「消す」を同時にはしない。あとから押したほうだけにする（マウスの左右のボタンと同じ）。
	if _hold_finger != NO_FINGER:
		_release(_hold_finger)
	_hold_finger = touch.index
	_mouse.touch_hold(true, key == StageMakerTouchPad.PadKey.ERASE)


## at（画面の座標）に、上の段か「置くもの」の、押せるボタンがあるか。
func _is_on_button(at: Vector2) -> bool:
	for node: Node in _maker.get_node(^"%TopRow").get_children() + [_tool_button]:
		var button: Button = node as Button
		if button != null and button.is_visible_in_tree() and not button.disabled and Rect2(Vector2.ZERO, button.size) \
				.has_point(button.get_global_transform_with_canvas().affine_inverse() * at):
			return true
	return false


func _release(finger: int) -> void:
	if finger == _stage_finger:
		_stage_finger = NO_FINGER
	if not _keys.has(finger):
		return
	_pad.set_pressed(_keys[finger], false)
	_keys.erase(finger)
	if finger == _repeat_finger:
		_repeat_finger = NO_FINGER
	if finger == _hold_finger:
		_hold_finger = NO_FINGER
		_mouse.touch_hold(false, false)


## 十字キー・「置く」「消す」を押している指だけを、離したことにする。
func _release_keys() -> void:
	for finger: int in _keys.keys():
		_release(finger)


func _release_all() -> void:
	_release_keys()
	_stage_finger = NO_FINGER


## わくを direction へ1マス動かす（まわりの壁の内側から出ない）。
func _step(direction: Vector2i) -> void:
	_mouse.touch_move(_clamped(_overlay.hover_cell + direction), false)


## cell を、置いたり消したりできる範囲（まわりの壁の内側）に収める。
static func _clamped(cell: Vector2i) -> Vector2i:
	return cell.clamp(Vector2i.ONE, Vector2i(Constants.STAGE_COLS - 2, Constants.STAGE_ROWS - 2))


func _apply() -> void:
	_make_parts()
	_layout.apply()
	_placed_for.clear()
	_layer.show()
	_cursor.show()
	# タッチでは「消す」ボタンで消すので、「消す」の道具は外す（「置く」で置けるように）。
	if _maker.eraser_selected:
		_maker.select_part(_maker.selected_part)
	if _overlay.hover_cell == StageEdit.NO_CELL:
		# はじめは、ステージのまん中に置く（どこにあるか、すぐ見つかるように）。
		_mouse.touch_move(_clamped(Vector2i(Vector2(Constants.STAGE_COLS, Constants.STAGE_ROWS) * 0.5)), true)
	_hint.set_guide(GUIDE_TEXT)


func _restore() -> void:
	_release_all()
	_layout.restore()
	_layer.hide()
	_cursor.hide()
	_chooser.hide()
	# わくは、マウスが乗るまで消しておく（PC では、マウスの乗っているマスに出るものなので）。
	_overlay.hover_cell = StageEdit.NO_CELL
	_mouse.update_blocked()
	_hint.set_guide(_pc_guide)


func _make_parts() -> void:
	if _layer != null:
		return
	_layer = Control.new()
	_layer.name = "TouchLayer"
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_maker.add_child(_layer)
	_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pad = StageMakerTouchPad.new()
	_layer.add_child(_pad)
	_pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tool_button = StageMakerTouchTool.new()
	_tool_button.pressed.connect(func() -> void:
		_release_all()
		_chooser.open(_maker))
	_layer.add_child(_tool_button)
	_menu_guard = StageMakerTouchMenuGuard.new(_maker.get_node(^"%FileMenu") as MenuButton)
	_chooser = StageMakerTouchChooser.new()
	_layer.add_child(_chooser)
	_chooser.part_chosen.connect(_maker.select_part)
	_chooser.enemy_chosen.connect(_maker.open_palette)
	_chooser.floor_chosen.connect(_maker.select_floor)
	_chooser.wall_chosen.connect(_maker.select_wall)
	_chooser.clear_chosen.connect(_maker.ask_clear_all)
	_cursor = StageMakerTouchCursor.new(_overlay)
	_view.add_child(_cursor)
