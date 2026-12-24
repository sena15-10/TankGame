class_name WideFrame
extends CanvasLayer
## ウィンドウや全画面が、ゲームの形（横832×縦576）より横長（または縦長）のとき、ゲームの絵を
## 真ん中に置き、あまった左右（または上下）に飾りの枠を描く（黒い帯のままだと、さみしく見えるため）。
## project.godot の拡大のしかたを expand にして、あまった所にも描けるようにしてある。
## 世界（Node2D）は、どの画面もカメラが真ん中を映すので、そのまま真ん中に出る。画面の部品（Control）は
## 画面いっぱいに合わせる作りなので、そのままだと横に広がってしまう。そこで、画面の一番上の部品と、
## CanvasLayer のすぐ下の部品を、真ん中の 832×576 の箱に合わせ直す（_fit）。
## ゲームの形と同じ窓（はじめの大きさや、確認用シーン）では、何も変わらない。
## 使い方: はじめに開くタイトル画面の _ready で install を1回呼ぶ。

## ゲームの画面の大きさ（px）。ステージの大きさと同じ。
const GAME_SIZE: Vector2 = Vector2(Constants.STAGE_COLS * Constants.TILE_SIZE,
		Constants.STAGE_ROWS * Constants.TILE_SIZE)
## 枠を描く層。どの画面よりも後ろにする（ゲームの絵や部品の上には描かない）。
const LAYER_INDEX: int = -100
## あまった所に敷く絵（暗い壁の模様）。画像を使わないときは BAND_COLOR でぬる。
const BAND_TEXTURE: Texture2D = preload("res://assets/textures/wall_dark.png")
const BAND_COLOR: Color = Color(0.11, 0.12, 0.17)
## 図形で描くときの、飾りの鋲（びょう）の色・間隔・半径（px）。
const RIVET_COLOR: Color = Color(0.18, 0.20, 0.27)
const RIVET_SPACING: float = 32.0
const RIVET_RADIUS: float = 2.0
## ゲームの画面のまわりのふち（px と色）。外がわは明るく、内がわは暗くして、少し浮き上がって見せる。
const BORDER_WIDTH: float = 6.0
const BORDER_COLOR: Color = Color(0.36, 0.43, 0.52)
const BORDER_LIGHT_COLOR: Color = Color(0.55, 0.62, 0.72)
const BORDER_SHADOW_COLOR: Color = Color(0.06, 0.07, 0.10)
const BORDER_LINE_WIDTH: float = 1.0

## スマホの、カメラの穴などをよけた範囲を調べ直す間（ミリ秒）。毎フレーム機械にたずねないように、少しの間は覚えておく
## （スマホを逆の横向きにすると、窓の大きさは同じまま、穴のある側だけが変わるので、ときどき調べ直す）。
const SAFE_AREA_REFRESH_MSEC: int = 500

## 確認用: 入れておくと、機械にたずねるかわりに、この範囲（窓の座標）を使う。
static var test_safe_area: Rect2 = Rect2()
static var _current: WideFrame = null
static var _safe_area: Rect2 = Rect2()
static var _safe_area_msec: int = -SAFE_AREA_REFRESH_MSEC

var _painter: Control = null


## 枠を出し始める（もういれば何もしない）。
static func install(tree: SceneTree) -> void:
	if is_instance_valid(_current):
		return
	_current = WideFrame.new()
	_current.name = "WideFrame"
	# 画面の _ready の間は root に子を足せないので、同じフレームの少しあとに足す。
	tree.root.add_child.call_deferred(_current)


## viewport の中で、ゲームの画面（832×576）が出ている所。あまりがなければ (0, 0, 832, 576)。
## 画面の端に合わせて部品を置くとき（はみ出さないようにするなど）に使う。
static func game_rect(viewport: Viewport) -> Rect2:
	var view_size: Vector2 = viewport.get_visible_rect().size
	return Rect2((view_size - GAME_SIZE) * 0.5, GAME_SIZE)


## カメラの穴などをよけた範囲（画面の座標）。スマホのアプリでだけ調べ、PC やブラウザでは画面ぜんぶ。
static func safe_rect(viewport: Viewport) -> Rect2:
	var view: Vector2 = viewport.get_visible_rect().size
	var whole: Rect2 = Rect2(Vector2.ZERO, view)
	var safe: Rect2 = test_safe_area
	if not safe.has_area():
		if not OS.has_feature("mobile"):
			return whole
		var now: int = Time.get_ticks_msec()
		if now - _safe_area_msec >= SAFE_AREA_REFRESH_MSEC:
			_safe_area_msec = now
			_safe_area = Rect2(DisplayServer.get_display_safe_area())
		safe = _safe_area
	var window: Vector2 = Vector2(viewport.get_window().size)
	if window.x <= 0.0 or window.y <= 0.0 or not safe.has_area():
		return whole
	var ratio: Vector2 = view / window
	return Rect2(safe.position * ratio, safe.size * ratio).intersection(whole)


## control を、画面いっぱいではなく、真ん中の 832×576 の箱に合わせて置く。もとの置き方（アンカー a と
## ずらし o）で決まる位置 a×832+o を、箱の中で同じにする。アンカーを真ん中（0.5）にしておくと、
## 窓の大きさが変わっても、合わせ直さずに箱の中の同じ所に出る。何度呼んでも同じ結果になる。
static func fit(control: Control) -> void:
	var half: Vector2 = GAME_SIZE * 0.5
	var lefts: Vector2 = Vector2(control.anchor_left, control.anchor_top) * GAME_SIZE - half
	var rights: Vector2 = Vector2(control.anchor_right, control.anchor_bottom) * GAME_SIZE - half
	var offset_left: float = control.offset_left + lefts.x
	var offset_top: float = control.offset_top + lefts.y
	var offset_right: float = control.offset_right + rights.x
	var offset_bottom: float = control.offset_bottom + rights.y
	# 反対がわのアンカーを押して動かす（押さないと、左を右より大きくできず、左が右の値にもどされるため）。
	for side: Side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		control.set_anchor(side, 0.5, false, true)
	control.offset_left = offset_left
	control.offset_top = offset_top
	control.offset_right = offset_right
	control.offset_bottom = offset_bottom


## あまった所（左・右・上・下の帯）。あまりのない向きの帯は入らない。
func band_rects() -> Array[Rect2]:
	var view_size: Vector2 = get_viewport().get_visible_rect().size
	var game: Rect2 = game_rect(get_viewport())
	var bands: Array[Rect2] = []
	if game.position.x > 0.0:
		bands.append(Rect2(0.0, 0.0, game.position.x, view_size.y))
		bands.append(Rect2(game.end.x, 0.0, view_size.x - game.end.x, view_size.y))
	if game.position.y > 0.0:
		bands.append(Rect2(game.position.x, 0.0, game.size.x, game.position.y))
		bands.append(Rect2(game.position.x, game.end.y, game.size.x, view_size.y - game.end.y))
	return bands


func _ready() -> void:
	layer = LAYER_INDEX
	_painter = Control.new()
	_painter.name = "Painter"
	_painter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_painter.set_anchors_preset(Control.PRESET_FULL_RECT)
	# 帯の絵をくり返して敷くため。
	_painter.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_painter.draw.connect(_draw_frame)
	add_child(_painter)
	get_viewport().size_changed.connect(_painter.queue_redraw)
	get_tree().node_added.connect(_on_node_added)
	# 入れる前から出ている画面（タイトルなど）も合わせる。
	_fit_children(get_tree().root)


func _on_node_added(node: Node) -> void:
	var control: Control = node as Control
	if control == null or not _is_top(control):
		return
	fit(control)
	# 部品が自分の _ready でアンカーを置き直すことがあるので、そのあとにもう一度合わせる。
	_fit_later.call_deferred(control)


func _fit_later(control: Control) -> void:
	if is_instance_valid(control) and control.is_inside_tree() and _is_top(control):
		fit(control)


## node の下の、画面の一番上の部品と CanvasLayer のすぐ下の部品を、すべて合わせる。
func _fit_children(node: Node) -> void:
	for child: Node in node.get_children():
		if child == self:
			continue
		var control: Control = child as Control
		if control != null and _is_top(control):
			fit(control)
		_fit_children(child)


## control が、画面いっぱいを基準に置かれる部品か（親が窓そのもの、または CanvasLayer）。
## この枠自身の部品と、ポップアップなど別の窓の中の部品は、合わせない。
func _is_top(control: Control) -> bool:
	if control == _painter or control.get_viewport() != get_tree().root:
		return false
	var parent: Node = control.get_parent()
	return parent == get_tree().root or (parent is CanvasLayer and parent != self)


func _draw_frame() -> void:
	var game: Rect2 = game_rect(get_viewport())
	if game.position.x <= 0.0 and game.position.y <= 0.0:
		return
	for band: Rect2 in band_rects():
		if VisualStyle.use_images:
			_painter.draw_texture_rect(BAND_TEXTURE, band, true)
		else:
			_painter.draw_rect(band, BAND_COLOR)
			_draw_rivets(band)
	_draw_border(game)


## 図形で描くときの飾り。帯の中に、鋲を等しい間隔で並べる。
func _draw_rivets(band: Rect2) -> void:
	var y: float = band.position.y + RIVET_SPACING * 0.5
	while y < band.end.y:
		var x: float = band.position.x + RIVET_SPACING * 0.5
		while x < band.end.x:
			_painter.draw_circle(Vector2(x, y), RIVET_RADIUS, RIVET_COLOR)
			x += RIVET_SPACING
		y += RIVET_SPACING


## ゲームの画面のまわりのふち。ゲームの絵にかからないよう、画面の外がわにだけ描く。
func _draw_border(game: Rect2) -> void:
	var outer: Rect2 = game.grow(BORDER_WIDTH)
	var strips: Array[Rect2] = [
		Rect2(outer.position.x, outer.position.y, outer.size.x, BORDER_WIDTH),
		Rect2(outer.position.x, game.end.y, outer.size.x, BORDER_WIDTH),
		Rect2(outer.position.x, game.position.y, BORDER_WIDTH, game.size.y),
		Rect2(game.end.x, game.position.y, BORDER_WIDTH, game.size.y),
	]
	for strip: Rect2 in strips:
		_painter.draw_rect(strip, BORDER_COLOR)
	_painter.draw_rect(outer, BORDER_LIGHT_COLOR, false, BORDER_LINE_WIDTH)
	_painter.draw_rect(game.grow(BORDER_LINE_WIDTH * 0.5), BORDER_SHADOW_COLOR, false, BORDER_LINE_WIDTH)
