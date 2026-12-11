class_name FloorPainter
extends RefCounted
## 床を、横長の木の板を並べた「フローリング」に描く（仕様書 11-4「手作りのおもちゃ」の雰囲気）。
## 板ごとに色を少し変え、木目の細い線・ときどき節・大きな色むらを入れて、1色の平らな床に見えないようにする。
## 板の高さは1マス、板の長さはマスの整数倍にして、板の継ぎ目がマスの区切りに重なるようにする
## （マスの目安が分かりにくくならないように）。
## 模様は面の番号を種にして作り、Stage が描き直しても（赤い壁が壊れたときなど）同じ模様のままにする。
## VisualStyle.use_images が true なら、tools/make_floor_texture.py で作った床の画像を並べて貼る。
## 画像は上下左右につなぎ目なしで並べられるので、面ごとにずらす位置を変えて、面ごとに違う床に見せる。

## 床の画像（512×512、つなぎ目なし）。作り方は tools/make_floor_texture.py。
const FLOOR_TEXTURE: Texture2D = preload("res://assets/textures/floor_wood.png")

## 今までの床の色（ベージュ）。板の色はこの色を中心に少しずつ変える。
const BASE_COLOR: Color = Color(0.80, 0.72, 0.56)
## 板ごとの明るさのばらつき（±）。大きすぎると市松模様のようにうるさくなる。
const PLANK_BRIGHTNESS_RANGE: float = 0.035
## 板の長さ（マス数）の最小・最大。
const PLANK_MIN_TILES: int = 2
const PLANK_MAX_TILES: int = 5
## 板の継ぎ目の線。
const SEAM_COLOR: Color = Color(0.36, 0.26, 0.16, 0.20)
const SEAM_WIDTH: float = 1.0
## 板の上辺の細い明るい線（板の角に光が当たって見える）。
const PLANK_HIGHLIGHT_COLOR: Color = Color(1.0, 0.96, 0.86, 0.16)
## 木目の線。1枚の板に何本入れるか（最小・最大）と、色・太さ・波の大きさ（px）。
const GRAIN_MIN_LINES: int = 1
const GRAIN_MAX_LINES: int = 3
const GRAIN_COLOR: Color = Color(0.45, 0.33, 0.20, 0.12)
const GRAIN_WIDTH: float = 1.0
const GRAIN_WAVE: float = 1.6
## 木目の線を何 px ごとに区切って波打たせるか。
const GRAIN_STEP: float = 8.0
## 節（小さな楕円）が入る板の割合と、色・大きさ（px）。
const KNOT_CHANCE: float = 0.18
const KNOT_COLOR: Color = Color(0.42, 0.30, 0.18, 0.22)
const KNOT_RADIUS: float = 2.6
## 大きな色むら（日焼けや汚れのように見える、ぼんやりした暗い所）の数・半径（px）・濃さ。
const STAIN_COUNT: int = 7
const STAIN_MIN_RADIUS: float = 50.0
const STAIN_MAX_RADIUS: float = 120.0
const STAIN_COLOR: Color = Color(0.30, 0.20, 0.10, 0.008)
## 色むらは同じ中心の円を何枚も重ねて、ふちをぼかす。
const STAIN_LAYERS: int = 10

## 作った模様（描くたびに作り直さないよう、ここに覚えておく）。
var _plank_rects: Array[Rect2] = []
var _plank_colors: PackedColorArray = PackedColorArray()
var _grain_lines: Array[PackedVector2Array] = []
var _knots: PackedVector2Array = PackedVector2Array()
var _stain_centers: PackedVector2Array = PackedVector2Array()
var _stain_radii: PackedFloat32Array = PackedFloat32Array()
## 床の画像をどれだけずらして貼るか（px、マスの倍数）。面ごとに変える。
var _texture_offset: Vector2 = Vector2.ZERO


## seed_value が同じなら、いつも同じ模様になる。
func _init(seed_value: int = 0) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(seed_value)
	_make_planks(rng)
	_make_stains(rng)
	# マスの倍数だけずらすので、画像の板の継ぎ目もマスの区切りに重なったままになる。
	# 割り切れないときは、はみ出す分を切り捨てる（float で割ってから floori にするのは、整数の割り算の警告を出さないため）。
	var tiles_in_texture: int = floori(float(FLOOR_TEXTURE.get_width()) / Constants.TILE_SIZE)
	_texture_offset = Vector2(rng.randi_range(0, tiles_in_texture - 1),
			rng.randi_range(0, tiles_in_texture - 1)) * float(Constants.TILE_SIZE)


## 床全体を描く。Stage の _draw() のいちばん最初に呼ぶ。
func draw(canvas: CanvasItem) -> void:
	if VisualStyle.use_images and FLOOR_TEXTURE != null:
		_draw_texture(canvas)
		return
	var stage_size: Vector2 = _stage_size()
	canvas.draw_rect(Rect2(Vector2.ZERO, stage_size), BASE_COLOR)
	for i: int in _plank_rects.size():
		canvas.draw_rect(_plank_rects[i], _plank_colors[i])
	for line: PackedVector2Array in _grain_lines:
		canvas.draw_polyline(line, GRAIN_COLOR, GRAIN_WIDTH)
	for knot: Vector2 in _knots:
		canvas.draw_circle(knot, KNOT_RADIUS, KNOT_COLOR, true, -1.0, true)
	for i: int in _stain_centers.size():
		for layer: int in STAIN_LAYERS:
			# 外側ほど大きく、重なりの少ないふちほど薄くなる。
			var radius: float = _stain_radii[i] * (1.0 - float(layer) / float(STAIN_LAYERS))
			canvas.draw_circle(_stain_centers[i], radius, STAIN_COLOR, true, -1.0, true)
	for i: int in _plank_rects.size():
		var rect: Rect2 = _plank_rects[i]
		canvas.draw_line(rect.position, Vector2(rect.end.x, rect.position.y), PLANK_HIGHLIGHT_COLOR,
				SEAM_WIDTH)
		canvas.draw_line(Vector2(rect.position.x, rect.end.y), rect.end, SEAM_COLOR, SEAM_WIDTH)
		canvas.draw_line(Vector2(rect.end.x, rect.position.y), rect.end, SEAM_COLOR, SEAM_WIDTH)


## 床の画像を、面全体をおおうまで並べて貼る。画像のはしは反対側とつながっているので、継ぎ目は見えない。
func _draw_texture(canvas: CanvasItem) -> void:
	var stage_size: Vector2 = _stage_size()
	var texture_size: Vector2 = FLOOR_TEXTURE.get_size()
	var y: float = -_texture_offset.y
	while y < stage_size.y:
		var x: float = -_texture_offset.x
		while x < stage_size.x:
			canvas.draw_texture(FLOOR_TEXTURE, Vector2(x, y))
			x += texture_size.x
		y += texture_size.y


## 1マスの高さの板を、行ごとに左から並べる。行ごとに書き出しの位置をずらし、
## 板の継ぎ目が縦一列にそろわない（本物の床のような）並びにする。
func _make_planks(rng: RandomNumberGenerator) -> void:
	var tile: float = float(Constants.TILE_SIZE)
	for row: int in Constants.STAGE_ROWS:
		var col: int = -rng.randi_range(0, PLANK_MAX_TILES - 1)
		while col < Constants.STAGE_COLS:
			var length: int = rng.randi_range(PLANK_MIN_TILES, PLANK_MAX_TILES)
			var start: int = maxi(col, 0)
			var end: int = mini(col + length, Constants.STAGE_COLS)
			col += length
			if end <= start:
				continue
			var rect: Rect2 = Rect2(float(start) * tile, float(row) * tile,
					float(end - start) * tile, tile)
			_plank_rects.append(rect)
			var shift: float = rng.randf_range(-PLANK_BRIGHTNESS_RANGE, PLANK_BRIGHTNESS_RANGE)
			_plank_colors.append(BASE_COLOR.lightened(shift) if shift > 0.0
					else BASE_COLOR.darkened(-shift))
			_make_grain(rng, rect)


## 板の長さに沿って、ゆるく波打つ木目の線と、ときどき節を入れる。
func _make_grain(rng: RandomNumberGenerator, rect: Rect2) -> void:
	var line_count: int = rng.randi_range(GRAIN_MIN_LINES, GRAIN_MAX_LINES)
	for i: int in line_count:
		var base_y: float = rng.randf_range(rect.position.y + 5.0, rect.end.y - 5.0)
		var phase: float = rng.randf_range(0.0, TAU)
		var points: PackedVector2Array = PackedVector2Array()
		var x: float = rect.position.x + 2.0
		while x <= rect.end.x - 2.0:
			points.append(Vector2(x, base_y + sin(phase + x * 0.05) * GRAIN_WAVE))
			x += GRAIN_STEP
		if points.size() >= 2:
			_grain_lines.append(points)
	if rng.randf() < KNOT_CHANCE:
		_knots.append(Vector2(rng.randf_range(rect.position.x + 6.0, rect.end.x - 6.0),
				rng.randf_range(rect.position.y + 8.0, rect.end.y - 8.0)))


func _make_stains(rng: RandomNumberGenerator) -> void:
	var stage_size: Vector2 = _stage_size()
	for i: int in STAIN_COUNT:
		_stain_centers.append(Vector2(rng.randf_range(0.0, stage_size.x),
				rng.randf_range(0.0, stage_size.y)))
		_stain_radii.append(rng.randf_range(STAIN_MIN_RADIUS, STAIN_MAX_RADIUS))


static func _stage_size() -> Vector2:
	return Vector2(Constants.STAGE_COLS, Constants.STAGE_ROWS) * float(Constants.TILE_SIZE)
