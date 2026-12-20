class_name RideSelectTouch
extends Node
## スペシャルの「乗る戦車をえらぶ」画面（RideSelect）の、タッチのときの動き（仕様書 4-1）。PC の並べ方はシーンの
## まま。タッチのときだけ、シーンの中身（Content）を隠し、指で選びやすい並び（RideTouchView）を上に出す:
## ・色の段: 1回目のタップは選ぶだけ（性能が出る）。決めるのは、欄の黄色い「これにする」か、同じマスをもう一度タップ。
## 　ただし 1回目から 0.4 秒より早い2回目は数えない（すばやい2回タップで、性能を見る前に決まらないように）。
## 　5 秒たつと「もう一度タップで決まる」待ちをやめる（しばらく見たあとの1回のタップで、思わず決まらないように）。
## 　まだ乗れない色も選べる（乗れるようになる面が出る）が、決められない
## ・相手の段: カードのタップで、すぐ決まる
## ・左上の「もどる」・幕・開いてすぐ押せない時間は TouchMenuKit にまかせる。段が変わったときも、同じ時間だけ
## 　押せなくする（「これにする」や「もどる」をすばやく2回押して、次の段まで決まらないように）
## 並びは、はじめてタッチになったときに作る（PC で遊ぶ間は、画面に部品を足さないように）。
## 何を選んだかの正は RideSelect が持つ。ここは、決まったら RideSelect からもらった処理を呼ぶだけ。

## 1回目から、この秒数より早い2回目のタップは数えない。
const SECOND_TAP_MIN_SECONDS: float = 0.4
## 1回目から、この秒数たったら、もう一度タップで決まる待ちをやめる。
const ARM_SECONDS: float = 5.0

var _host: Control = null
var _content: CanvasItem = null
var _decide_color: Callable
var _decide_opponent: Callable
var _back: Callable
var _kit: TouchMenuKit = null
## タッチのときだけ出す並び（はじめてタッチになったときに作る）。
var _view: RideTouchView = null
## RideSelect から知らされた、いまの段・決まっている色・前に乗った色・乗れる色。
var _is_color: bool = true
var _type: String = ""
var _previous: String = ""
var _unlocks: StageMakerUnlocks = null
## 色の段で、いま選んでいる色と、もう一度タップで決まる待ちか（と、その始まり）。
var _selected: String = ""
var _armed: bool = false
var _armed_at: float = 0.0
var _clock: float = 0.0
## 段が変わってから、押せない残りの時間（秒）。
var _step_lock_left: float = 0.0


## host は RideSelect。decide_color(色)・decide_opponent(ランダムか)・back() は、RideSelect の決める処理ともどる処理。
func _init(host: Control, decide_color: Callable, decide_opponent: Callable, back: Callable) -> void:
	name = "RideSelectTouch"
	_host = host
	_content = host.get_node(^"Content") as CanvasItem
	_decide_color = decide_color
	_decide_opponent = decide_opponent
	_back = back


func _ready() -> void:
	_kit = TouchMenuKit.new(_host, _on_back, _content)
	# PC の中身は、まとめて隠す（色のボタン・相手のボタン・説明・「もどる」・キーの説明）。
	_kit.look.hide_in_touch([_content] as Array[CanvasItem])
	_kit.touch_changed.connect(_on_touch_changed)
	add_child(_kit)


func _process(delta: float) -> void:
	_clock += delta
	if _armed and _clock - _armed_at >= ARM_SECONDS:
		_armed = false
	_step_lock_left = maxf(_step_lock_left - delta, 0.0)
	if _view != null and _view.visible:
		_update_fade()


## RideSelect が段を出すたびに呼ぶ（PC のときも、あとでタッチになったときのために覚えておく）。
func show_step(is_color: bool, type: String, previous: String, unlocks: StageMakerUnlocks) -> void:
	_is_color = is_color
	_type = type
	_previous = previous
	_unlocks = unlocks
	_selected = type
	_armed = false
	_step_lock_left = TouchMenuKit.LOCK_SECONDS
	if _view != null and _view.visible:
		_refresh()
		_update_fade()


## タッチのときの並び（確認用シーンで、マスやカードを調べるため）。まだタッチになっていなければ null。
func view() -> RideTouchView:
	return _view


func _on_touch_changed(touch: bool) -> void:
	if not touch:
		if _view != null:
			_view.hide()
		_refocus_pc()
		return
	if _view == null:
		var titles: Array[String] = [(_host.get_node(^"%StagesButton") as Button).text,
				(_host.get_node(^"%RandomButton") as Button).text]
		_view = RideTouchView.new(titles)
		_view.cell_pressed.connect(_on_cell_pressed)
		_view.decide_pressed.connect(_on_decide_pressed)
		_view.card_pressed.connect(_on_card_pressed)
		_host.add_child(_view)
		# 幕のすぐ上に置く（キットの「もどる」と、押せない間に指を止める板は、これより手前のままにする）。
		var dimmer: Node = _host.get_node_or_null(^"Dimmer")
		_host.move_child(_view, dimmer.get_index() + 1 if dimmer != null else 0)
	_view.show()
	_refresh()


## タッチの間は PC の中身を隠すので、Godot がキーの選択（フォーカス）を外してしまう。画面を出したまま
## キーやマウスにもどったとき、何も選ばれていないと矢印キーと Enter が効かないので、PC のボタンを選び直す。
## 色の段は、タッチで選んでいた色のボタン（選ばれると、PC の説明もその色に変わる）。相手の段は「50面にいどむ」。
func _refocus_pc() -> void:
	if not _host.is_visible_in_tree():
		return
	var button: Button = null
	if _is_color:
		button = _host.get_node_or_null(NodePath("%%ColorGrid/%s" % (RideSelect.COLOR_BUTTON_NAME % _selected))) as Button
	else:
		button = _host.get_node(^"%StagesButton") as Button
	if button != null:
		button.grab_focus()


func _refresh() -> void:
	if _is_color:
		var locked: Dictionary[String, int] = {}
		if _unlocks != null:
			locked = _unlocks.locked_colors()
		_view.show_colors(locked, _previous)
		_view.select(_selected)
	else:
		_view.show_opponents(_type)


## 開いてすぐ（TouchMenuKit が中身をうすくする）と、段が変わってすぐは、うすく出してから濃くする。
func _update_fade() -> void:
	var step_alpha: float = lerpf(1.0, TouchMenuKit.LOCKED_ALPHA, _step_lock_left / TouchMenuKit.LOCK_SECONDS)
	_view.modulate.a = minf(_content.modulate.a, step_alpha)


func _on_cell_pressed(type: String) -> void:
	if _step_lock_left > 0.0:
		return
	if type == _selected and _armed:
		if _clock - _armed_at >= SECOND_TAP_MIN_SECONDS:
			_decide()
		return
	_selected = type
	_armed = true
	_armed_at = _clock
	_view.select(type)


func _on_decide_pressed() -> void:
	if _step_lock_left <= 0.0:
		_decide()


## まだ乗れない色は決められない（選んで、乗れるようになる面を見るだけ）。
func _decide() -> void:
	if _unlocks != null and _unlocks.is_unlocked(_selected):
		_decide_color.call(_selected)


func _on_card_pressed(random_enemies: bool) -> void:
	if _step_lock_left <= 0.0:
		_decide_opponent.call(random_enemies)


func _on_back() -> void:
	if _step_lock_left <= 0.0:
		_back.call()
