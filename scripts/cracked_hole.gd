class_name CrackedHole
extends RefCounted
## 「街」の床のときだけの、穴の見た目。アスファルトがひび割れて、まん中が抜け落ちた所に見せる
## （道路の上に黒い丸があると、道路にあいた穴に見えないため）。ほかの床の穴は、今までどおりの黒い丸（Stage）。
## 見た目だけで、当たり判定には関わらない（穴は1マスの四角のまま。戦車は通れず、弾は通る）。
## マスごとに形を変えるが、マスの位置を種にするので、描き直しても同じ形のままになる。

## 割れたアスファルトの色（街の道路の色を暗くした色）と、かけらごとの明るさの差（±）。
const SLAB_COLOR: Color = Color(0.30, 0.26, 0.24)
const SLAB_TONE_RANGE: float = 0.22
const CRACK_COLOR: Color = Color(0.07, 0.06, 0.06)
const CRACK_WIDTH: float = 1.4
## 抜け落ちた所のふち。光は左上から当たるので、右下のふちを明るくする。
const RIM_COLOR: Color = Color(0.62, 0.54, 0.46)
const RIM_WIDTH: float = 1.4
## ふちのまわりに、割れたかけらをいくつ並べるか。
const PIECE_COUNT: int = 9
## 抜け落ちた所の半径の最小・最大（px）。
const PIT_MIN_RADIUS: float = 7.5
const PIT_MAX_RADIUS: float = 11.0
## かけらを内と外に分けるひびの位置（抜け落ちた所のふちを 0、マスのはしを 1 とする）と、それが入る割合。
const RING_POSITION: float = 0.5
const RING_CHANCE: float = 0.55
## マスのはしを欠けさせる深さ（px）。となりも穴なら欠けさせず、つながった1つのひび割れに見せる。
const CHIP_DEPTH: float = 3.0
## まわりの道路へのびる細いひびの長さ（px）・太さ・色・割合。長いと、通れない所がどこまでか分かりにくくなる。
const HAIR_LENGTH: float = 6.0
const HAIR_WIDTH: float = 1.0
const HAIR_COLOR: Color = Color(0.10, 0.08, 0.08, 0.65)
const HAIR_CHANCE: float = 0.6


static func applies_to(data: StageData) -> bool:
	return data.floor_area == FloorPainter.TOWN_AREA


## cell の穴を描く。holes は面の中の穴のマス全部（となりも穴かを調べるのに使う）。
static func draw(canvas: CanvasItem, cell: Vector2i, holes: Array[Vector2i]) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(cell)
	var center: Vector2 = StageData.cell_to_position(cell)
	var pit: PackedVector2Array = PackedVector2Array()
	var outer: PackedVector2Array = PackedVector2Array()
	var turn: float = rng.randf_range(0.0, TAU)
	for index: int in PIECE_COUNT:
		var angle: float = turn + (float(index) + rng.randf_range(-0.25, 0.25)) * TAU / float(PIECE_COUNT)
		var direction: Vector2 = Vector2.from_angle(angle)
		pit.append(center + direction * rng.randf_range(PIT_MIN_RADIUS, PIT_MAX_RADIUS))
		outer.append(center + _to_edge(direction))
	_draw_ground(canvas, cell, holes, rng)
	for index: int in PIECE_COUNT:
		_draw_piece_cracks(canvas, rng, [pit[index], outer[index], pit[(index + 1) % PIECE_COUNT],
				outer[(index + 1) % PIECE_COUNT]])
		if not holes.has(cell + _side_of(outer[index] - center)) and rng.randf() < HAIR_CHANCE:
			var way: Vector2 = (outer[index] - center).normalized().rotated(rng.randf_range(-0.5, 0.5))
			canvas.draw_line(outer[index], outer[index] + way * HAIR_LENGTH, HAIR_COLOR, HAIR_WIDTH, true)
	canvas.draw_colored_polygon(pit, Stage.HOLE_COLOR)
	_draw_rim(canvas, pit, center)


## 割れて沈んだ地面。穴ではないマスに面した辺だけ、ふちを少し欠けさせる。
static func _draw_ground(canvas: CanvasItem, cell: Vector2i, holes: Array[Vector2i],
		rng: RandomNumberGenerator) -> void:
	var tile: float = float(Constants.TILE_SIZE)
	var origin: Vector2 = Vector2(cell) * tile
	var corners: Array[Vector2] = [Vector2.ZERO, Vector2(tile, 0.0), Vector2(tile, tile), Vector2(0.0, tile)]
	var sides: Array[Vector2i] = [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	var points: PackedVector2Array = PackedVector2Array()
	for index: int in sides.size():
		var before: bool = holes.has(cell + sides[(index + sides.size() - 1) % sides.size()])
		var is_open: bool = not holes.has(cell + sides[index])
		var from: Vector2 = corners[index]
		var to: Vector2 = corners[(index + 1) % corners.size()]
		var inward: Vector2 = -Vector2(sides[index])
		# 角は、両どなりの辺がどちらも道路に面しているときだけ、丸く欠けさせる。
		if not (is_open and not before):
			points.append(origin + from)
		for step: float in [0.15, 0.4, 0.62, 0.85]:
			var chip: float = rng.randf_range(0.0, CHIP_DEPTH) if is_open else 0.0
			points.append(origin + from.lerp(to, step) + inward * chip)
	canvas.draw_colored_polygon(points, SLAB_COLOR)


## となりのかけらとの間のひびと、かけらを内と外に割るひび。corners は [内, 外, 次の内, 次の外]。
static func _draw_piece_cracks(canvas: CanvasItem, rng: RandomNumberGenerator, corners: Array[Vector2]) -> void:
	var middle: Vector2 = corners[0].lerp(corners[1], RING_POSITION)
	var next_middle: Vector2 = corners[2].lerp(corners[3], RING_POSITION)
	var tone: float = rng.randf_range(-SLAB_TONE_RANGE, SLAB_TONE_RANGE)
	var color: Color = SLAB_COLOR.lightened(tone) if tone > 0.0 else SLAB_COLOR.darkened(-tone)
	canvas.draw_colored_polygon(PackedVector2Array([corners[0], middle, next_middle, corners[2]]), color)
	canvas.draw_line(corners[0], corners[1], CRACK_COLOR, CRACK_WIDTH, true)
	if rng.randf() < RING_CHANCE:
		canvas.draw_line(middle, next_middle, CRACK_COLOR, CRACK_WIDTH, true)


static func _draw_rim(canvas: CanvasItem, pit: PackedVector2Array, center: Vector2) -> void:
	for index: int in pit.size():
		var next: Vector2 = pit[(index + 1) % pit.size()]
		var facing: float = ((pit[index] + next) * 0.5 - center).normalized().dot(Vector2(1.0, 1.0).normalized())
		if facing > 0.0:
			canvas.draw_line(pit[index], next, Color(RIM_COLOR, facing), RIM_WIDTH, true)


## マスの中心から direction の向きに進んで、マスのはし（欠けの分だけ内側）に着くまでの長さ。
static func _to_edge(direction: Vector2) -> Vector2:
	var half: float = float(Constants.TILE_SIZE) * 0.5 - CHIP_DEPTH * 0.5
	return direction * half / maxf(absf(direction.x), absf(direction.y))


## offset（マスの中心からのずれ）が、上下左右のどの辺の側か。
static func _side_of(offset: Vector2) -> Vector2i:
	if absf(offset.x) > absf(offset.y):
		return Vector2i(int(signf(offset.x)), 0)
	return Vector2i(0, int(signf(offset.y)))
