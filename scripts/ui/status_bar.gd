class_name StatusBar
extends Control
## 戦闘中の上の列（仕様書 4-3）。面の番号・残機・地雷・敵を、字ではなく絵で見せる。
## 敵は1台ずつ並べ、倒したら、その場所に × を付ける（あと何台か、どの色が残っているかが、ひと目で分かるように）。
## もとの字（StatusLabel）の子にして、字だけを見えなくする。出す・隠すは字といっしょに変わり、
## 字はタッチの一時停止の列（TouchHud）が、そのまま使う。

const HEIGHT: float = 32.0
const PLATE_TOP: float = 1.0
const PLATE_HEIGHT: float = 30.0
const SLANT: float = 12.0
const GAP: float = 18.0
const ICON_SIDE: float = 23.0
const ICON_STEP: float = 27.0
const PLATE_PADDING: float = 16.0
## 面の番号の板の幅と、作ったステージの名前に使ってよい幅（px）。
const NUMBER_WIDTH: float = 130.0
const NAME_MAX_WIDTH: float = 250.0
const NAME_FONT_SIZE: int = 17
## これより多い残機・地雷は、絵1つと「×9」の形にする（板が長くなりすぎないように）。
const MAX_LIFE_ICONS: int = 5
const MAX_MINE_ICONS: int = 3
const PLATE_COLOR: Color = Color(HudArt.INK, 0.9)
const LIVES_EDGE: Color = Color(0.35, 0.6, 1.0)
const MINE_EDGE: Color = Color(1.0, 0.75, 0.2)
const ENEMY_EDGE: Color = Color(1.0, 0.35, 0.28)
const ENEMY_TEXT_COLOR: Color = Color(1.0, 0.6, 0.55)
const ENEMY_CAPTION: String = "ENEMY"
const ENEMY_CAPTION_WIDTH: float = 62.0
const DESTROYED_COLOR: Color = Color(0.25, 0.26, 0.3)
const CROSS_SIZE: float = 8.0
const MINE_RADIUS: float = 9.0
const PLAYER_STATS: TankStats = preload("res://data/player_stats.tres")

var _label: String = ""
## 残機。-1 なら、残機のない遊び方なので出さない。
var _lives: int = -1
var _mines: int = 0
var _max_mines: int = 0
var _note: String = ""
var _types: Array[String] = []
var _alive: Array[bool] = []
## 敵の種類 → [色, 後ろ半分の色]。色を調べるには敵を作ってみる必要があるので、1回調べたら覚えておく。
var _colors: Dictionary[String, Array] = {}


func _init(status_label: Label) -> void:
	name = "StatusBar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 字の左上からのずれを打ち消して、画面の上のはしにぴったり合わせる。
	position = -status_label.position
	size = Vector2(WideFrame.GAME_SIZE.x, HEIGHT)
	status_label.self_modulate.a = 0.0
	status_label.add_child(self)


## いまの数を受けとる。毎フレーム呼ばれるので、変わったときだけ描き直す。
func show_status(label: String, lives: int, mines: int, max_mines: int, note: String) -> void:
	if label == _label and lives == _lives and mines == _mines and max_mines == _max_mines and note == _note:
		return
	_label = label
	_lives = lives
	_mines = mines
	_max_mines = max_mines
	_note = note
	queue_redraw()


## 面の敵の色と、まだ残っているか（同じ並び）を受けとる。
func show_enemies(types: Array[String], alive: Array[bool]) -> void:
	if types == _types and alive == _alive:
		return
	_types = types.duplicate()
	_alive = alive.duplicate()
	for type: String in _types:
		if not _colors.has(type):
			_colors[type] = [World.get_enemy_color(type), World.get_enemy_rear_color(type)]
	queue_redraw()


func _draw() -> void:
	var right: float = _draw_stage()
	if _lives >= 0:
		right = _draw_lives(right + GAP)
	right = _draw_mines(right + GAP)
	if not _note.is_empty():
		HudArt.draw_text(self, _note, Vector2(right + GAP, 21.0), 12, HudArt.GOLD, 0.0, 0.0, 4)
		right += GAP + HudArt.text_width(_note, 12)
	_draw_enemies(right + GAP)


## 板を描いて、右はしを返す。
func _plate(left: float, width: float, edge: Color) -> float:
	HudArt.draw_plate(self, Rect2(left, PLATE_TOP, width, PLATE_HEIGHT), SLANT, PLATE_COLOR, edge)
	return left + width


func _draw_stage() -> float:
	var parts: PackedStringArray = HudArt.split_label(_label)
	var font_size: int = HudArt.fit_size(_label, NAME_FONT_SIZE, NAME_MAX_WIDTH)
	var width: float = NUMBER_WIDTH if not parts.is_empty() else HudArt.text_width(_label, font_size) + 44.0
	var right: float = _plate(-SLANT, width + SLANT, HudArt.GOLD)
	HudArt.draw_plate(self, Rect2(-SLANT, PLATE_TOP, SLANT + 8.0, PLATE_HEIGHT), SLANT, HudArt.GOLD, HudArt.GOLD)
	if parts.is_empty():
		HudArt.draw_text(self, _label, Vector2(28.0, 22.0), font_size, Color.WHITE)
		return right
	HudArt.draw_text(self, parts[0], Vector2(26.0, 22.0), 12, HudArt.SOFT_TEXT)
	HudArt.draw_text(self, parts[1], Vector2(78.0, 26.0), 24, Color.WHITE, 0.0, 0.18)
	return right


func _draw_lives(left: float) -> float:
	var color: Color = PLAYER_STATS.body_color
	var grouped: bool = _lives > MAX_LIFE_ICONS
	var icons: int = 1 if grouped else maxi(_lives, 0)
	var right: float = _plate(left, _icons_width(icons, grouped), LIVES_EDGE)
	for i: int in icons:
		HudArt.draw_tank(self, _icon_center(left, i), ICON_SIDE, color, color)
	if grouped:
		_draw_count(left, _lives)
	return right


func _draw_mines(left: float) -> float:
	var grouped: bool = _max_mines > MAX_MINE_ICONS
	var icons: int = 1 if grouped else _max_mines
	if icons <= 0:
		return left - GAP
	var right: float = _plate(left, _icons_width(icons, grouped), MINE_EDGE)
	for i: int in icons:
		# 置いてある分は暗くして、いま置ける数だけを光らせる。
		var can_place: bool = i < _mines
		var center: Vector2 = _icon_center(left, i)
		draw_circle(center, MINE_RADIUS, Color(0.1, 0.08, 0.03), true, -1.0, true)
		draw_circle(center, MINE_RADIUS - 1.5, Mine.BODY_COLOR if can_place else DESTROYED_COLOR, true, -1.0, true)
		draw_circle(center, 3.0, Mine.LAMP_ON_COLOR if can_place else HudArt.INK, true, -1.0, true)
	if grouped:
		_draw_count(left, _mines)
	return right


## 敵は右はしにそろえる。台数が多いときは、free_left より左へはみ出さないよう、間をつめる。
func _draw_enemies(free_left: float) -> void:
	var count: int = _types.size()
	if count == 0:
		return
	var room: float = size.x - free_left - ENEMY_CAPTION_WIDTH - PLATE_PADDING * 2.0
	var step: float = minf(ICON_STEP, room / count)
	var left: float = size.x - step * count - ENEMY_CAPTION_WIDTH - PLATE_PADDING
	_plate(left, size.x - left + SLANT, ENEMY_EDGE)
	HudArt.draw_text(self, ENEMY_CAPTION, Vector2(left + PLATE_PADDING, 21.0), 12, ENEMY_TEXT_COLOR)
	for i: int in count:
		var center: Vector2 = Vector2(left + PLATE_PADDING + ENEMY_CAPTION_WIDTH - 8.0 + step * (i + 0.5), HEIGHT * 0.5)
		if _alive[i]:
			var colors: Array = _colors[_types[i]]
			HudArt.draw_tank(self, center, ICON_SIDE, colors[0], colors[1], PI)
			continue
		HudArt.draw_tank(self, center, ICON_SIDE, DESTROYED_COLOR, DESTROYED_COLOR, PI)
		for corner: Vector2 in [Vector2(1.0, 1.0), Vector2(1.0, -1.0)] as Array[Vector2]:
			draw_line(center - corner * CROSS_SIZE, center + corner * CROSS_SIZE, ENEMY_EDGE, 2.5, true)


func _icons_width(icons: int, grouped: bool) -> float:
	return PLATE_PADDING * 1.5 + ICON_STEP * (icons + (1 if grouped else 0))


func _icon_center(left: float, index: int) -> Vector2:
	return Vector2(left + PLATE_PADDING + ICON_STEP * (index + 0.5), HEIGHT * 0.5)


func _draw_count(left: float, count: int) -> void:
	HudArt.draw_text(self, "×%d" % count, Vector2(left + PLATE_PADDING + ICON_STEP + 2.0, 22.0), 17, Color.WHITE)
