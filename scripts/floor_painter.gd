class_name FloorPainter
extends RefCounted
## 床を、横長の木の板を並べた「フローリング」に描く（仕様書 11-4「手作りのおもちゃ」の雰囲気）。
## 板ごとに色を少し変え、木目の細い線・ときどき節・大きな色むらを入れて、1色の平らな床に見えないようにする。
## 板の高さは1マス、板の長さはマスの整数倍にして、板の継ぎ目がマスの区切りに重なるようにする
## （マスの目安が分かりにくくならないように）。
## 模様は面の番号を種にして作り、Stage が描き直しても（赤い壁が壊れたときなど）同じ模様のままにする。
## VisualStyle.use_images が true なら、tools/make_floor_texture.py で作った床の画像を並べて貼る。
## 画像は上下左右につなぎ目なしで並べられるので、面ごとにずらす位置を変えて、面ごとに違う床に見せる。
## 床の素材は10面ごとに変える（仕様書 11-4。同じ床が40面続くと単調で、先へ進んだことも分かりにくいため）。
## 41〜50面は、強い敵と戦う場所に見せるため、こげ跡のあるコンクリートにする。
## エクストラステージの床（こわれた道路）は、この一覧には入れず、ExtraRoadStyle に置く。
## 一覧の後ろの4つ（人工芝・砂場・ダンボール・街）は、ステージメイクで選んだときだけ使う床で、本編の面には出てこない。

## 床の画像（どれも 512×512、つなぎ目なし）。作り方は tools/make_floor_texture.py。
## 並びは 1〜10面・11〜20面・21〜30面・31〜40面・41〜50面の順（木の板・畳・テーブルクロス・濃い木の机・コンクリート）。
## そのあとに、ステージメイクだけの床を並べる（作り方は tools/make_maker_floor_textures.py）。
## 自作ステージや通信では床を番号で覚えるので、順番を入れかえず、増やすときは後ろに足す。
const FLOOR_TEXTURES: Array[Texture2D] = [
	preload("res://assets/textures/floor_wood.png"),
	preload("res://assets/textures/floor_tatami.png"),
	preload("res://assets/textures/floor_cloth.png"),
	preload("res://assets/textures/floor_desk.png"),
	preload("res://assets/textures/floor_concrete.png"),
	preload("res://assets/textures/floor_turf.png"),
	preload("res://assets/textures/floor_sand.png"),
	preload("res://assets/textures/floor_cardboard.png"),
	preload("res://assets/textures/floor_town.png"),
]
## 本編の面で使う床の数（FLOOR_TEXTURES の前から数える）。これより後ろは、ステージメイクだけの床。
const MAIN_FLOOR_COUNT: int = 5
## 「街」の床の番号。この床のときだけ、穴の見た目が変わる（CrackedHole）。
const TOWN_AREA: int = 8
## 床の名前と、どの面で使うか（ステージメイクの「床」の一覧に出す。本編で使わない床は空）。FLOOR_TEXTURES と同じ順番。
const FLOOR_NAMES: Array[String] = ["木の板", "畳", "テーブルクロス", "濃い木の机", "コンクリート",
		"人工芝", "砂場", "ダンボール", "街"]
const FLOOR_STAGES: Array[String] = ["1〜10面", "11〜20面", "21〜30面", "31〜40面", "41〜50面", "", "", "", ""]
## 自作ステージのファイルに書く、床の名前（英語の小文字。ファイルは記号と英語で書くため）。FLOOR_TEXTURES と同じ順番。
const FLOOR_KEYS: Array[String] = ["wood", "tatami", "cloth", "desk", "concrete", "turf", "sand", "cardboard", "town"]
## 図形で描くとき（画像を使わないとき）の、床ごとの地の色。画像の床の色に合わせる。
const AREA_COLORS: PackedColorArray = [
	Color(0.80, 0.72, 0.56), Color(0.74, 0.72, 0.50), Color(0.86, 0.62, 0.68), Color(0.44, 0.26, 0.24),
	Color(0.52, 0.45, 0.35),
	Color(0.22, 0.42, 0.27), Color(0.86, 0.76, 0.57), Color(0.76, 0.60, 0.42), Color(0.43, 0.37, 0.33),
]
## 何面ごとに床を変えるか。
const STAGES_PER_AREA: int = 10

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

## この面の床の画像と、図形で描くときの地の色。
var _texture: Texture2D = FLOOR_TEXTURES[0]
var _base_color: Color = BASE_COLOR
## 作った模様（描くたびに作り直さないよう、ここに覚えておく）。
var _plank_rects: Array[Rect2] = []
var _plank_colors: PackedColorArray = PackedColorArray()
var _grain_lines: Array[PackedVector2Array] = []
var _knots: PackedVector2Array = PackedVector2Array()
var _stain_centers: PackedVector2Array = PackedVector2Array()
var _stain_radii: PackedFloat32Array = PackedFloat32Array()
## 床の画像をどれだけずらして貼るか（px、マスの倍数）。面ごとに変える。
var _texture_offset: Vector2 = Vector2.ZERO


## stage_number が同じなら、いつも同じ模様になる。床の素材も stage_number で決める。
## chosen_area が 0 以上なら、その床にする（ステージメイクで床を選んだときと、エクストラステージ）。
func _init(stage_number: int = 0, chosen_area: int = StageData.NO_FLOOR) -> void:
	var area: int = clampi(chosen_area, 0, FLOOR_TEXTURES.size() - 1) if chosen_area >= 0 else area_of(stage_number)
	_texture = FLOOR_TEXTURES[area]
	_base_color = AREA_COLORS[area]
	if chosen_area == ExtraRoadStyle.FLOOR_AREA:
		_texture = ExtraRoadStyle.FLOOR_TEXTURE
		_base_color = ExtraRoadStyle.FLOOR_COLOR
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	var seed_value: int = stage_number
	rng.seed = hash(seed_value)
	_make_planks(rng)
	_make_stains(rng)
	# マスの倍数だけずらすので、画像の板の継ぎ目もマスの区切りに重なったままになる。
	# 割り切れないときは、はみ出す分を切り捨てる（float で割ってから floori にするのは、整数の割り算の警告を出さないため）。
	var tiles_in_texture: int = floori(float(_texture.get_width()) / Constants.TILE_SIZE)
	_texture_offset = Vector2(rng.randi_range(0, tiles_in_texture - 1),
			rng.randi_range(0, tiles_in_texture - 1)) * float(Constants.TILE_SIZE)


## 面の番号から、何番目の床（FLOOR_TEXTURES の番号）かを決める。
## 0 以下（ステージメイクで作った面など、本編の番号がない面）は最初の床、51面より先は本編の最後の床にする。
static func area_of(stage_number: int) -> int:
	if stage_number < GameStart.FIRST_STAGE:
		return 0
	return mini(floori(float(stage_number - GameStart.FIRST_STAGE) / STAGES_PER_AREA), MAIN_FLOOR_COUNT - 1)


## 床全体を描く。Stage の _draw() のいちばん最初に呼ぶ。
func draw(canvas: CanvasItem) -> void:
	if VisualStyle.use_images and _texture != null:
		_draw_texture(canvas)
		return
	var stage_size: Vector2 = _stage_size()
	canvas.draw_rect(Rect2(Vector2.ZERO, stage_size), _base_color)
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
## 面の外にはみ出す分は描かない（ステージメイクでは面を縮めて置くので、はみ出した床が面の外に見えてしまうため）。
func _draw_texture(canvas: CanvasItem) -> void:
	for region: Array[Rect2] in texture_regions(_texture.get_size(), _texture_offset):
		canvas.draw_texture_rect_region(_texture, region[0], region[1])


## 画像（大きさ texture_size）を、ずらし offset から面全体に並べたときの、[描く場所, 画像の中の範囲] の並び。
## どの「描く場所」も面（0,0 から面の大きさまで）の中に収まる。
static func texture_regions(texture_size: Vector2, offset: Vector2) -> Array[Array]:
	var stage_rect: Rect2 = Rect2(Vector2.ZERO, _stage_size())
	var regions: Array[Array] = []
	var y: float = -offset.y
	while y < stage_rect.size.y:
		var x: float = -offset.x
		while x < stage_rect.size.x:
			var whole: Rect2 = Rect2(Vector2(x, y), texture_size)
			var inside: Rect2 = whole.intersection(stage_rect)
			if inside.has_area():
				var source: Rect2 = Rect2(inside.position - whole.position, inside.size)
				var region: Array[Rect2] = [inside, source]
				regions.append(region)
			x += texture_size.x
		y += texture_size.y
	return regions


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
			_plank_colors.append(_base_color.lightened(shift) if shift > 0.0
					else _base_color.darkened(-shift))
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
