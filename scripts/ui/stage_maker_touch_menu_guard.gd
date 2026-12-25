class_name StageMakerTouchMenuGuard
extends RefCounted
## タッチのステージメイクで、「置く」などを押したまま別の指で「メニュー」を開いたときの守り（仕様書 4-1）。
## Godot のメニューは、マウスのボタンを離した所の項目を選ぶ。1本目の指はマウスのふりをしているので、そのままだと、
## 「置く」を押していた指を離しただけで、その下に開いたメニューの項目（みんなで遊ぶ など）が選ばれてしまう。
## そこで、その指が離れるまでは、選ばれても何も起きず、メニューも閉じないようにする。

var _menu: MenuButton = null
var _waiting: bool = false


func _init(menu: MenuButton) -> void:
	_menu = menu
	_menu.about_to_popup.connect(_on_about_to_popup)


## 毎フレーム呼ぶ。待っていた指が離れたら、ふつうのメニューにもどす。
func update() -> void:
	if not _waiting or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	_waiting = false
	var popup: PopupMenu = _menu.get_popup()
	popup.set_block_signals(false)
	popup.hide_on_item_selection = true
	# 待っている間に「戻る」で閉じると、閉じた知らせが MenuButton に届いていないので、押した形をもどす。
	if not popup.visible:
		_menu.set_pressed_no_signal(false)


func _on_about_to_popup() -> void:
	# メニューのボタンを押している指そのものなら、ふつうに使える（押したまま項目までずらして離す選び方もできる）。
	var on_menu: bool = Rect2(Vector2.ZERO, _menu.size).has_point(_menu.get_local_mouse_position())
	if not TouchTexts.prefers_touch() or on_menu or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return
	_waiting = true
	_menu.get_popup().hide_on_item_selection = false
	# 開いたことが MenuButton に伝わってから止める（いま止めると、ボタンが押した形にならない）。
	_block.call_deferred()


func _block() -> void:
	if _waiting:
		_menu.get_popup().set_block_signals(true)
