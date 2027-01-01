class_name RideOpponentCard
extends HudButton
## スペシャルの「相手をえらぶ」画面（PC）の、大きなカード。上に絵、下に名前と説明。
## タッチのカード（RideTouchView）も、同じ絵を使う（draw_art）。
## ・50面にいどむ: 50 個の面が、青から金・赤へと並ぶ（進むほど手ごわい）
## ・ランダムな敵: いろいろな色の戦車が、「？」といっしょに並ぶ

const CARD_SIZE: Vector2 = Vector2(392.0, 360.0)
const ART_RECT: Rect2 = Rect2(16.0, 16.0, 360.0, 216.0)
const ART_COLOR: Color = Color(0.06, 0.07, 0.13)
const TITLE_FONT_SIZE: int = 30
const DETAIL_FONT_SIZE: int = 17
const STAGE_COLUMNS: int = 10
const STAGE_ROWS: int = 5
const STAGE_COLORS: Array[Color] = [Color(0.30, 0.62, 1.0), Color(0.35, 0.80, 0.65), Color(1.0, 0.82, 0.32),
		Color(1.0, 0.55, 0.20), Color(0.90, 0.25, 0.22)]
## ランダムの絵に出す戦車の色（絵なので、実際のくじの色とは別）。「？」をはさんで並べる。
const TANK_COLORS: Array[Color] = [Color(0.58, 0.36, 0.18), Color(0.62, 0.30, 0.82), Color(0.93, 0.80, 0.17),
		Color(0.86, 0.20, 0.20), Color(0.62, 0.86, 0.25)]

@export var random_enemies: bool = false
@export_multiline var detail: String = ""


func _init() -> void:
	super(Look.CARD)
	custom_minimum_size = CARD_SIZE
	size = CARD_SIZE


func _draw() -> void:
	draw_art(self, ART_RECT, random_enemies)
	HudArt.draw_text(self, text, Vector2(size.x * 0.5, 276.0), TITLE_FONT_SIZE, HudArt.GOLD if has_focus() else Color.WHITE, 0.5, 0.14)
	var y: float = 308.0
	for line: String in detail.split("\n"):
		HudArt.draw_text(self, line, Vector2(size.x * 0.5, y), DETAIL_FONT_SIZE, HudArt.SOFT_TEXT, 0.5)
		y += 24.0


static func draw_art(on: CanvasItem, art: Rect2, random: bool) -> void:
	on.draw_rect(art, ART_COLOR)
	if random:
		_draw_tanks(on, art)
	else:
		_draw_stages(on, art)


static func _draw_stages(on: CanvasItem, art: Rect2) -> void:
	var step: Vector2 = (art.size - Vector2(24.0, 20.0)) / Vector2(STAGE_COLUMNS, STAGE_ROWS)
	for index: int in STAGE_COLUMNS * STAGE_ROWS:
		var stage_row: int = floori(float(index) / float(STAGE_COLUMNS))
		var column: int = index % STAGE_COLUMNS
		var at: Vector2 = art.position + Vector2(10.0, 12.0) + step * Vector2(column, stage_row)
		var along: float = float(column) / float(STAGE_COLUMNS)
		var color: Color = STAGE_COLORS[stage_row].lerp(STAGE_COLORS[mini(stage_row + 1, STAGE_ROWS - 1)], along)
		var tile: Rect2 = Rect2(at, step - Vector2(6.0, 5.0))
		HudArt.draw_plate(on, tile, 4.0, color.darkened(0.25), color.lightened(0.3))
		HudArt.draw_text(on, str(index + 1), tile.get_center() + Vector2(2.0, 5.0), 13, HudArt.INK, 0.5)


static func _draw_tanks(on: CanvasItem, art: Rect2) -> void:
	for index: int in TANK_COLORS.size():
		var at: Vector2 = art.position + art.size * Vector2(0.14 + 0.18 * float(index), 0.3 if index % 2 == 0 else 0.7)
		var color: Color = TANK_COLORS[index]
		on.draw_circle(at, 34.0, Color(color, 0.18), true, -1.0, true)
		HudArt.draw_tank(on, at, 48.0, color, color, PI * 0.5 if index % 2 == 0 else -PI * 0.5)
		HudArt.draw_text(on, "？", Vector2(at.x, art.position.y + art.size.y * (0.7 if index % 2 == 0 else 0.3) + 12.0), 34,
				Color(HudArt.GOLD, 0.9), 0.5)
