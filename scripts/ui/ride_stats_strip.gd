class_name RideStatsStrip
extends Control
## スペシャルの「戦車の性能をえらぶ」画面（PC）の、えらんでいる色の性能（8つを、4列×2段の短い棒で）。
## 次の画面（RideTuneScreen）と同じ絵・同じ段なので、「この棒を、次の画面で変えられる」ことが分かる。

const STRIP_SIZE: Vector2 = Vector2(800.0, 116.0)
const COLUMNS: int = 4
const PILL_GAP: float = 2.0
const TITLE_FONT_SIZE: int = 15
const VALUE_FONT_SIZE: int = 18

var _levels: Array[int] = []


func _init() -> void:
	name = "StatsStrip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = STRIP_SIZE


## type が空なら、棒を空にする（まだ乗れない色）。
func show_type(type: String) -> void:
	_levels = RideTuning.base_levels(type) if not type.is_empty() else ([] as Array[int])
	queue_redraw()


func _draw() -> void:
	var cell: Vector2 = Vector2((size.x + 8.0) / float(COLUMNS), size.y * 0.5)
	for stat: RideTuning.Stat in RideTuning.VALUES:
		var at: Vector2 = Vector2(float(stat % COLUMNS) * cell.x, floorf(float(stat) / float(COLUMNS)) * cell.y)
		draw_rect(Rect2(at, cell - Vector2(8.0, 6.0)), TuneRow.PLATE_COLOR)
		TuneGlyph.draw(self, TuneGlyph.RIDE_KINDS[stat], at + Vector2(18.0, 19.0), HudArt.SOFT_TEXT)
		HudArt.draw_text(self, RideTuning.LABELS[stat], at + Vector2(33.0, 25.0), TITLE_FONT_SIZE, TuneRow.TEXT_COLOR)
		var level: int = _levels[stat] if not _levels.is_empty() else -1
		var value: String = RideTuning.value_text(stat, level) if level >= 0 else "？"
		HudArt.draw_text(self, value, at + Vector2(cell.x - 18.0, 26.0), HudArt.fit_size(value, VALUE_FONT_SIZE, 84.0),
				Color.WHITE, 1.0)
		var count: int = RideTuning.VALUES[stat].size()
		var step: float = (cell.x - 28.0 + PILL_GAP) / float(count)
		for index: int in count:
			draw_rect(Rect2(at + Vector2(10.0 + step * float(index), 36.0), Vector2(step - PILL_GAP, 8.0)),
					TuneRow.ON_COLOR if index <= level else TuneRow.OFF_COLOR)
