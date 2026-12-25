class_name TouchMenuKit
extends Node
## タッチで遊ぶとき（スマホなど）に、重ねる画面（人数・難易度・一時停止など）を指で使いやすくする共通の部品（4-1）。
## 画面の _ready で子に足す。タッチのときだけ、左上に大きな「もどる」を出し、幕を左右の帯まで広げて濃くし（後ろのボタンが
## 選べるものに見えないように）、開いてから少し押せなくする（すばやい2回押しで、次の画面まで決まらないように）。
## ボタンの見た目は look（TouchMenuLook）にまかせる。PC の並べ方はシーンのまま。マウスやキーを使ったら元の値にもどす。

## タッチかどうかが変わった（画面ごとの並べかえは、これを受けてする）。
signal touch_changed(touch: bool)

## 「もどる」の大きさ・場所は、タイトルの ≡（TitleTouchLayout）と同じにする。
const BACK_SIZE: Vector2 = TitleTouchLayout.MENU_BUTTON_SIZE
const EDGE_MARGIN: float = TitleTouchLayout.EDGE_MARGIN
const BACK_TEXT: String = "<"
const BACK_FONT_SIZE: int = 44
const BACK_CAPTION: String = "もどる"
const CAPTION_FONT_SIZE: int = 22
const CAPTION_HEIGHT: float = 30.0
## スマホの画面の角やカメラの穴から、「もどる」を離すすきま（px）。
const SAFE_MARGIN: float = 4.0
## 幕の濃さ（後ろの字が読めなくなる濃さ。0.95 では「スペシャル」などがまだ読め、選べるものに見えたため）。
const DIM_ALPHA: float = 0.985
## 開いてから押せない時間（秒）。Android が2回タップとみなす間（約 0.3 秒）より少し長くする。
const LOCK_SECONDS: float = 0.32
## 押せない間のうすさ（だんだん濃くして、押せるようになったことを見せる）。
const LOCKED_ALPHA: float = 0.5

## ボタンの見た目・大きさ・選んでいる印。画面は look.enlarge などで、タッチのときの大きさを渡す。
var look: TouchMenuLook = TouchMenuLook.new()
## 画面ごとに変えてよい値: 押せない時間（リザルトは長め）と幕の濃さ（一時停止はうすめ）は画面の _ready で入れる。
## 「もどる」の字と下の説明と、出すか（もどる先のない画面や、別の画面を重ねている間は false）は、いつ変えてもよい。
var lock_seconds: float = LOCK_SECONDS
var dim_alpha: float = DIM_ALPHA
var back_text: String = BACK_TEXT
var back_caption: String = BACK_CAPTION
var back_shown: bool = true
## true なら、「もどる」の下の説明を、ボタンが左の帯に入るときだけ出す。ボタンがゲームの画面の中に入る画面（16:9 など）
## で、説明が中身に重なる画面（設定）が入れる。
var caption_in_band_only: bool = false
var _host: Control = null
var _back: Callable
var _fade_target: CanvasItem = null
var _touch: bool = false
## 部品を置いたときの、カメラの穴などをよけた範囲（変わったら置き直す）。
var _placed_safe: Rect2 = Rect2()
## 「もどる」を、左の帯の中に置いたか（置いたときに決まる）。
var _back_in_band: bool = false
var _host_was_visible: bool = false
var _lock_left: float = 0.0
var _back_button: Button = null
var _back_caption: Label = null
var _blocker: Control = null
var _dimmer: ColorRect = null
var _saved_dim_color: Color = Color.BLACK
var _saved_theme: Theme = null


## host は重ねる画面、back は「もどる」で呼ぶもの、fade_target は押せない間にうすくするもの。
func _init(host: Control, back: Callable, fade_target: CanvasItem) -> void:
	name = "TouchMenuKit"
	_host = host
	_back = back
	_fade_target = fade_target


func _ready() -> void:
	_dimmer = _host.get_node_or_null(^"Dimmer") as ColorRect
	get_viewport().size_changed.connect(_place)


## 「もどる」などの部品は、はじめてタッチになったときに作る（PC で遊ぶ間は、画面の中身を何も足さないように）。
func _make_controls() -> void:
	if _back_button != null:
		return
	_back_button = Button.new()
	_back_button.name = "TouchBackButton"
	_back_button.theme = TouchMenuLook.get_theme()
	_back_button.add_theme_font_size_override("font_size", BACK_FONT_SIZE)
	_back_button.size = BACK_SIZE
	_back_button.focus_mode = Control.FOCUS_NONE
	_back_button.pressed.connect(func() -> void: _back.call())
	_back_caption = Label.new()
	_back_caption.name = "TouchBackCaption"
	_back_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_back_caption.add_theme_font_size_override("font_size", CAPTION_FONT_SIZE)
	_back_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 押せない間、ほかのものより手前で指を受け止める（見えない板）。
	_blocker = Control.new()
	_blocker.name = "TouchLockBlocker"
	_blocker.mouse_filter = Control.MOUSE_FILTER_STOP
	for node: Control in [_back_button, _back_caption, _blocker] as Array[Control]:
		node.hide()
		_host.add_child(node)


func _process(delta: float) -> void:
	var touch: bool = TouchTexts.prefers_touch()
	if touch != _touch:
		_touch = touch
		if touch:
			_apply()
		else:
			_restore()
		touch_changed.emit(touch)
	if _touch and _host.visible and WideFrame.safe_rect(get_viewport()) != _placed_safe:
		_place()
	if _back_button != null:
		_back_button.visible = _touch and back_shown
		_back_caption.visible = _back_button.visible and (_back_in_band or not caption_in_band_only)
		_back_button.text = back_text
		_back_caption.text = back_caption
	if _touch and _host.visible and not _host_was_visible:
		lock()
	_host_was_visible = _host.visible
	if _lock_left > 0.0:
		_lock_left -= delta
		if _lock_left <= 0.0:
			_unlock()
		else:
			_set_fade(lerpf(1.0, LOCKED_ALPHA, _lock_left / lock_seconds))


## タッチかどうか（画面が、タッチのときだけの並べ方にするのに使う）。
func is_touch() -> bool:
	return _touch


## 押せない時間のさいちゅうか。
func is_locked() -> bool:
	return _lock_left > 0.0


func _apply() -> void:
	_make_controls()
	_saved_theme = _host.theme
	_host.theme = TouchMenuLook.get_theme()
	if _dimmer != null:
		_saved_dim_color = _dimmer.color
		_dimmer.color.a = maxf(_dimmer.color.a, dim_alpha)
	look.apply()
	_place()


func _restore() -> void:
	_unlock()
	_host.theme = _saved_theme
	if _dimmer != null:
		_dimmer.color = _saved_dim_color
		_set_cover(_dimmer, Vector2.ZERO)
	look.restore()
	if _back_button != null:
		_back_button.hide()
		_back_caption.hide()


## 押せない時間を始める（出したままの画面でも、上に重ねた画面を閉じたときなどに呼ぶ）。タッチでないときは何もしない。
func lock() -> void:
	if not _touch:
		return
	_lock_left = lock_seconds
	_set_fade(LOCKED_ALPHA)
	_blocker.show()
	_host.move_child(_blocker, -1)


func _unlock() -> void:
	_lock_left = 0.0
	_set_fade(1.0)
	if _blocker != null:
		_blocker.hide()


## 押せない間のうすさ。中身と「もどる」を同じにする（どちらも押せないことが見て分かるように）。
func _set_fade(alpha: float) -> void:
	_fade_target.modulate.a = alpha
	if _back_button != null:
		_back_button.modulate.a = alpha
		_back_caption.modulate.a = alpha


## 幕・見えない板を窓いっぱいに広げ、「もどる」を左上に置く。左の帯が広ければ帯のまん中、狭ければゲームの画面の
## 左上（タイトルの ≡ と同じ決め方）。スマホでは、画面の角やカメラの穴をよけた範囲の内側に入れる。
func _place() -> void:
	if not _touch or not is_inside_tree():
		return
	var game: Rect2 = WideFrame.game_rect(get_viewport())
	if _dimmer != null:
		_set_cover(_dimmer, game.position)
	_blocker.position = -game.position
	_blocker.size = get_viewport().get_visible_rect().size
	var band: float = game.position.x
	var x: float = EDGE_MARGIN
	_back_in_band = band >= BACK_SIZE.x + EDGE_MARGIN * 2.0
	if _back_in_band:
		x = -band + (band - BACK_SIZE.x) * 0.5
	_placed_safe = WideFrame.safe_rect(get_viewport())
	var safe_corner: Vector2 = _placed_safe.position - game.position + Vector2.ONE * SAFE_MARGIN
	_back_button.position = Vector2(maxf(x, safe_corner.x), maxf(EDGE_MARGIN, safe_corner.y))
	_back_caption.position = _back_button.position + Vector2(-EDGE_MARGIN, BACK_SIZE.y)
	_back_caption.size = Vector2(BACK_SIZE.x + EDGE_MARGIN * 2.0, CAPTION_HEIGHT)


## control を、ゲームの画面の箱から margin だけはみ出させる（0 なら箱ぴったり）。
static func _set_cover(control: Control, margin: Vector2) -> void:
	control.offset_left = -margin.x
	control.offset_top = -margin.y
	control.offset_right = margin.x
	control.offset_bottom = margin.y
