class_name FoePreview
extends Control
## 性能を決める画面の「敵の強さ」で、左（CUSTOM）や、まん中（SAME・AUTO）に出す絵。
## ・そのまま: いま使える色の敵を並べるだけ
## ・自動: 6・21・36面で1段ずつ上がる階段（「強化あり」と同じ面。EnemyBoosts.TIER_FIRST_STAGES）
## ・自分で決める: 選んでいる性能が、敵の色ごとにどれだけ変わるか（「ふつう」の数で、前 → あと）

const PLATE_COLOR: Color = Color(0.10, 0.12, 0.19)
const STEP_COLOR: Color = Color(0.20, 0.25, 0.40)
const EXAMPLE_TYPES: Array[String] = ["brown", "red", "black", "purple", "yellow", "blue", "gray"]
const EXAMPLE_COUNT: int = 4
const NO_CHANGE_TEXT: String = "変わりません"
const SAME_TEXT: String = "面と難易度のとおりの強さで出てきます"
const STAIR_LABELS: Array[String] = ["そのまま", "少し強い", "もう少し強い", "さらに強い"]
const TANK_SIDE: float = 40.0
## 棒のいちばん右の値（性能ごと。FoeTuning.Stat の順）。連射は「1秒に撃てる数」に直して、強いほど長くする。
const BAR_MAX: Array[float] = [1.0, 1.0, 12.0, 5.0, 4.0]

var mode: FoeTuning.Mode = FoeTuning.Mode.SAME
var stat: FoeTuning.Stat = FoeTuning.Stat.AIM
var level: int = FoeTuning.SAME_LEVEL
## いま使える色。まだ出会っていない敵は見せない。
var types: Array[String] = []
var _stats: Dictionary[String, TankStats] = {}
## 2色に塗り分けた敵（灰＋茶）の、後ろ半分の色。
var _rears: Dictionary[String, Color] = {}


func _init() -> void:
	name = "FoePreview"
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_types(new_types: Array[String]) -> void:
	types = new_types
	for type: String in types:
		if not _stats.has(type):
			var enemy: Tank = RideTank.make_enemy(type)
			_stats[type] = enemy.stats
			if enemy is EnemyGrayBrown:
				_rears[type] = (enemy as EnemyGrayBrown).rear_color
			enemy.free()
	queue_redraw()


func examples() -> Array[String]:
	var found: Array[String] = EXAMPLE_TYPES.filter(func(type: String) -> bool: return types.has(type))
	return found.slice(0, EXAMPLE_COUNT)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), PLATE_COLOR)
	match mode:
		FoeTuning.Mode.SAME:
			_draw_same()
		FoeTuning.Mode.AUTO:
			_draw_stairs()
		FoeTuning.Mode.CUSTOM:
			_draw_examples()


func _draw_same() -> void:
	HudArt.draw_text(self, SAME_TEXT, Vector2(size.x * 0.5, size.y * 0.5 + 62.0), 20, HudArt.SOFT_TEXT, 0.5)
	var gap: float = minf((size.x - 40.0) / float(types.size()), 96.0)
	var left: float = (size.x - gap * float(types.size() - 1)) * 0.5
	for index: int in types.size():
		_tank(types[index], Vector2(left + gap * float(index), size.y * 0.5 - 20.0), minf(gap * 0.82, 64.0))


func _draw_stairs() -> void:
	var width: float = (size.x - 60.0) / float(STAIR_LABELS.size())
	var bottom: float = size.y - 44.0
	for index: int in STAIR_LABELS.size():
		var height: float = 30.0 + float(index) * (size.y - 190.0) / 3.0
		var rect: Rect2 = Rect2(30.0 + width * float(index), bottom - height, width - 6.0, height)
		draw_rect(rect, STEP_COLOR if index == 0 else HudArt.GOLD.darkened(0.45 - 0.15 * float(index)))
		draw_rect(Rect2(rect.position, Vector2(rect.size.x, 4.0)), HudArt.SOFT_TEXT if index == 0 else HudArt.PALE_GOLD)
		var first: int = 1 if index == 0 else EnemyBoosts.TIER_FIRST_STAGES[index - 1]
		HudArt.draw_text(self, "%d面から" % first, Vector2(rect.get_center().x, size.y - 16.0), 18, Color.WHITE, 0.5)
		HudArt.draw_text(self, STAIR_LABELS[index], Vector2(rect.get_center().x, rect.position.y - 56.0), 16, HudArt.SOFT_TEXT, 0.5)
		# 同じ戦車を並べて、「同じ色の敵が強くなる」ことが分かるようにする。
		_tank(types.back() as String, Vector2(rect.get_center().x, rect.position.y - 26.0), TANK_SIDE)
		for mark: int in index:
			var tip: Vector2 = Vector2(rect.get_center().x + 36.0 + 14.0 * float(mark), rect.position.y - 34.0)
			draw_colored_polygon(PackedVector2Array([tip, tip + Vector2(6.0, 11.0), tip + Vector2(-6.0, 11.0)]), HudArt.GOLD)


func _draw_examples() -> void:
	HudArt.draw_text(self, "例：%s" % FoeTuning.LABELS[stat], Vector2(14.0, 27.0), 18, HudArt.GOLD)
	HudArt.draw_text(self, "難易度ふつう", Vector2(size.x - 12.0, 26.0), 13, HudArt.SOFT_TEXT, 1.0)
	var row_height: float = (size.y - 42.0) / float(EXAMPLE_COUNT)
	var shown: Array[String] = examples()
	for index: int in shown.size():
		var type: String = shown[index]
		var top: float = 38.0 + row_height * float(index)
		_tank(type, Vector2(32.0, top + row_height * 0.5), TANK_SIDE)
		var before: float = float(_stats[type].get(FoeTuning.PROPERTIES[stat]))
		var after: float = FoeTuning.tuned(type, stat, before, level)
		var left: float = 62.0
		var text: String = NO_CHANGE_TEXT
		if not is_equal_approx(before, after):
			text = "%s → %s" % [_number(before), _number(after)]
		elif level == FoeTuning.SAME_LEVEL:
			text = _number(before)
		var changed: bool = not is_equal_approx(before, after)
		var room: float = size.x - left - 12.0
		HudArt.draw_text(self, text, Vector2(left, top + row_height * 0.5 - 1.0), HudArt.fit_size(text, 17, room),
				(HudArt.GOLD if level > FoeTuning.SAME_LEVEL else TuneRow.ON_COLOR.lightened(0.3)) if changed else HudArt.SOFT_TEXT)
		var bar: Rect2 = Rect2(left, top + row_height * 0.5 + 8.0, room, 8.0)
		draw_rect(bar, TuneRow.OFF_COLOR)
		var now: float = _bar(before)
		var next: float = _bar(after)
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * minf(now, next), bar.size.y)), TuneRow.ON_COLOR)
		if next > now:
			draw_rect(Rect2(bar.position + Vector2(bar.size.x * now, 0.0), Vector2(bar.size.x * (next - now), bar.size.y)), HudArt.GOLD)
		elif now > next:
			draw_rect(Rect2(bar.position + Vector2(bar.size.x * next, 0.0), Vector2(bar.size.x * (now - next), bar.size.y)),
					TuneRow.ON_COLOR, false, 1.5)


## 棒の長さ（0〜1）。
func _bar(value: float) -> float:
	var shown: float = value
	if stat == FoeTuning.Stat.MOVE or stat == FoeTuning.Stat.BULLET_SPEED:
		shown = value / float(Constants.TILE_SIZE)
	elif stat == FoeTuning.Stat.RAPID:
		shown = 1.0 / maxf(value, 0.01)
	return clampf(shown / BAR_MAX[stat], 0.0, 1.0)


func _number(value: float) -> String:
	match stat:
		FoeTuning.Stat.AIM, FoeTuning.Stat.DODGE:
			return "%d%%" % roundi(value * 100.0)
		FoeTuning.Stat.RAPID:
			return "%s秒" % String.num(value, 2)
	return "%.1f" % (value / float(Constants.TILE_SIZE))


func _tank(type: String, center: Vector2, side: float) -> void:
	var color: Color = _stats[type].body_color
	var rear: Color = _rears.get(type, color)
	draw_circle(center, side * 0.62, Color(1.0, 1.0, 1.0, 0.07), true, -1.0, true)
	HudArt.draw_tank(self, center, side, color, rear, PI)
