class_name WallPainter
extends RefCounted
## 壁（木の壁・赤い壁）を「上の面」「手前の横の面」「床に落ちる影」に分けて描く。
## 2D の見下ろしでも、積み木を少しななめ上から見たように高さが見えるようにする（仕様書 11-4）。
## 描くだけの道具で、当たり判定には関わらない。壁の当たり判定は今までどおり1マスの四角のまま。
## VisualStyle.use_images が true なら、上の面と横の面に表面の画像（tools/make_wall_textures.py で作る）を貼る。
## 形・高さ・影・ふちは画像のときも図形で描くので、画像を外しても見た目の作りは変わらない。

enum Style { WOOD, BRICK }

## 上の面の表面の画像（256×256、つなぎ目なし）。マスの位置で切り出すので、つながった壁は模様もつながる。
const WOOD_TEXTURE: Texture2D = preload("res://assets/textures/wall_wood.png")
const BRICK_TEXTURE: Texture2D = preload("res://assets/textures/wall_brick.png")
## 横の面は、上の面と同じ画像を暗くして貼る（光が当たらない面に見せる）。
const SIDE_TEXTURE_SHADE: Color = Color(0.62, 0.62, 0.66)

## 手前の横の面の高さ（px）。マス（32px）の下側をこの高さだけ暗く塗る。
## 当たり判定（1マス）からはみ出さないよう、マスの中に収める。
const SIDE_HEIGHT: float = 7.0
## 影をどれだけ右下にずらすか（px）。光が左上から当たっている見え方にする。
const SHADOW_OFFSET: Vector2 = Vector2(5.0, 5.0)
const SHADOW_COLOR: Color = Color(0.0, 0.0, 0.0, 0.22)
## 外側のふちの太さ（px）と、上の面の上ふちに入れる明るい線の太さ（px）。
const EDGE_WIDTH: float = 2.0
const HIGHLIGHT_WIDTH: float = 2.0
## となりの壁マスとの継ぎ目の線（積み木を並べたように見せる）。
const SEAM_WIDTH: float = 1.0

## 木の壁（地形の記号 #）。今までの青みがかった灰色を土台に、上の面を明るく、横の面を暗くする。
const WOOD_TOP_COLOR: Color = Color(0.36, 0.43, 0.52)
const WOOD_SIDE_COLOR: Color = Color(0.22, 0.26, 0.33)
const WOOD_EDGE_COLOR: Color = Color(0.15, 0.18, 0.23)
const WOOD_HIGHLIGHT_COLOR: Color = Color(0.52, 0.59, 0.68)
const WOOD_SEAM_COLOR: Color = Color(0.27, 0.32, 0.40)

## 赤い壁（地形の記号 ~）。今までの赤とレンガ模様のまま、上の面と横の面を塗り分ける。
const BRICK_TOP_COLOR: Color = Color(0.78, 0.25, 0.20)
const BRICK_SIDE_COLOR: Color = Color(0.52, 0.14, 0.12)
const BRICK_EDGE_COLOR: Color = Color(0.42, 0.10, 0.09)
const BRICK_HIGHLIGHT_COLOR: Color = Color(0.92, 0.45, 0.38)
const BRICK_LINE_WIDTH: float = 1.0


## cells の影を床に描く。壁より先に呼ぶ（壁が影の上に重なるように）。
## どのマスも同じだけずらすので、となり合う影どうしは重ならず、濃さがむらにならない。
static func draw_shadows(canvas: CanvasItem, cells: Array[Vector2i]) -> void:
	for cell: Vector2i in cells:
		var rect: Rect2 = _cell_rect(cell)
		canvas.draw_rect(Rect2(rect.position + SHADOW_OFFSET, rect.size), SHADOW_COLOR)


## 1マスぶんの壁を描く。solid は「壁があるマス」の集まり（木の壁・赤い壁の両方）。
## となりも壁なら、そちらとつながって見えるよう、その向きのふちと横の面を描かない。
static func draw_block(canvas: CanvasItem, cell: Vector2i, solid: Dictionary[Vector2i, bool],
		style: Style) -> void:
	var rect: Rect2 = _cell_rect(cell)
	var open_up: bool = not solid.has(cell + Vector2i.UP)
	var open_down: bool = not solid.has(cell + Vector2i.DOWN)
	var open_left: bool = not solid.has(cell + Vector2i.LEFT)
	var open_right: bool = not solid.has(cell + Vector2i.RIGHT)
	var is_wood: bool = style == Style.WOOD
	var top_color: Color = WOOD_TOP_COLOR if is_wood else BRICK_TOP_COLOR
	var side_color: Color = WOOD_SIDE_COLOR if is_wood else BRICK_SIDE_COLOR
	var edge_color: Color = WOOD_EDGE_COLOR if is_wood else BRICK_EDGE_COLOR
	var highlight_color: Color = WOOD_HIGHLIGHT_COLOR if is_wood else BRICK_HIGHLIGHT_COLOR
	var texture: Texture2D = null
	if VisualStyle.use_images:
		texture = WOOD_TEXTURE if is_wood else BRICK_TEXTURE

	# 下が床のときだけ、マスの下側を「手前の横の面」にする。下も壁なら上の面が続いて見える。
	var top_rect: Rect2 = rect
	if open_down:
		top_rect.size.y -= SIDE_HEIGHT
		var side_rect: Rect2 = Rect2(rect.position.x, top_rect.end.y, rect.size.x, SIDE_HEIGHT)
		canvas.draw_rect(side_rect, side_color)
		if texture != null:
			_draw_surface(canvas, texture, side_rect, SIDE_TEXTURE_SHADE)
		# 上の面と横の面の境目（角）を暗い線で強調する。
		canvas.draw_line(Vector2(rect.position.x, top_rect.end.y), Vector2(rect.end.x, top_rect.end.y),
				edge_color, SEAM_WIDTH)
	canvas.draw_rect(top_rect, top_color)
	if texture != null:
		_draw_surface(canvas, texture, top_rect, Color.WHITE)
	if is_wood:
		_draw_seams(canvas, rect, top_rect, open_up, open_left)
	elif texture == null:
		# 画像のレンガには模様が入っているので、図形のレンガ模様は図形のときだけ描く。
		_draw_bricks(canvas, top_rect)

	# 上が床なら、上の面の上ふちに明るい線を入れて「光が当たっている角」に見せる。
	if open_up:
		canvas.draw_rect(Rect2(top_rect.position, Vector2(top_rect.size.x, HIGHLIGHT_WIDTH)),
				highlight_color)
	# 外に出ている辺だけ暗いふちを描き、つながった壁は1つのかたまりに見せる。
	if open_up:
		canvas.draw_rect(Rect2(rect.position, Vector2(rect.size.x, EDGE_WIDTH * 0.5)), edge_color)
	if open_down:
		canvas.draw_rect(Rect2(rect.position.x, rect.end.y - EDGE_WIDTH, rect.size.x, EDGE_WIDTH),
				edge_color)
	if open_left:
		canvas.draw_rect(Rect2(rect.position, Vector2(EDGE_WIDTH, rect.size.y)), edge_color)
	if open_right:
		canvas.draw_rect(Rect2(rect.end.x - EDGE_WIDTH, rect.position.y, EDGE_WIDTH, rect.size.y),
				edge_color)


## area に texture を、その場所（ステージ上の位置）に当たる部分だけ切り出して貼る。
## 画像の大きさは 32 の倍数なので、1マスぶんが画像のはしをまたぐことはない。
static func _draw_surface(canvas: CanvasItem, texture: Texture2D, area: Rect2, shade: Color) -> void:
	var texture_size: Vector2 = texture.get_size()
	var source: Rect2 = Rect2(Vector2(fposmod(area.position.x, texture_size.x),
			fposmod(area.position.y, texture_size.y)), area.size)
	canvas.draw_texture_rect_region(texture, area, source, shade)


## 木の壁どうしの継ぎ目（上と左の辺）を細い線で描く。積み木を並べたように見せるため。
static func _draw_seams(canvas: CanvasItem, rect: Rect2, top_rect: Rect2, open_up: bool,
		open_left: bool) -> void:
	if not open_up:
		canvas.draw_line(rect.position, Vector2(rect.end.x, rect.position.y), WOOD_SEAM_COLOR,
				SEAM_WIDTH)
	if not open_left:
		canvas.draw_line(rect.position, Vector2(rect.position.x, top_rect.end.y), WOOD_SEAM_COLOR,
				SEAM_WIDTH)


## 赤い壁の上の面にレンガの模様を描く（木の壁と見分けやすくするため、今までと同じ模様）。
static func _draw_bricks(canvas: CanvasItem, top_rect: Rect2) -> void:
	var left: float = top_rect.position.x
	var right: float = top_rect.end.x
	var top: float = top_rect.position.y
	var bottom: float = top_rect.end.y
	var middle_y: float = (top + bottom) * 0.5
	var center_x: float = (left + right) * 0.5
	var quarter: float = (right - left) * 0.25
	canvas.draw_line(Vector2(left, middle_y), Vector2(right, middle_y), BRICK_EDGE_COLOR,
			BRICK_LINE_WIDTH)
	canvas.draw_line(Vector2(center_x, top), Vector2(center_x, middle_y), BRICK_EDGE_COLOR,
			BRICK_LINE_WIDTH)
	canvas.draw_line(Vector2(center_x - quarter, middle_y), Vector2(center_x - quarter, bottom),
			BRICK_EDGE_COLOR, BRICK_LINE_WIDTH)
	canvas.draw_line(Vector2(center_x + quarter, middle_y), Vector2(center_x + quarter, bottom),
			BRICK_EDGE_COLOR, BRICK_LINE_WIDTH)


static func _cell_rect(cell: Vector2i) -> Rect2:
	var tile: float = float(Constants.TILE_SIZE)
	return Rect2(Vector2(cell) * tile, Vector2(tile, tile))
