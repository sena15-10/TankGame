class_name TuneGlyph
extends RefCounted
## 性能を決める画面の、性能ごとの小さな絵（字を読まなくても、どの性能かが分かるように）。中心 c、20px の中に収まる。
## 形は、一時停止の画面の札（BoostBadge）にそろえる。

enum Kind { MOVE, BULLET_SPEED, RAPID, BULLETS, BOUNCES, MINES, FAN, AIM_LINE, AIM, DODGE }

const RIDE_KINDS: Array[Kind] = [Kind.MOVE, Kind.BULLET_SPEED, Kind.RAPID, Kind.BULLETS, Kind.BOUNCES, Kind.MINES,
		Kind.FAN, Kind.AIM_LINE]
const FOE_KINDS: Array[Kind] = [Kind.AIM, Kind.DODGE, Kind.BULLET_SPEED, Kind.MOVE, Kind.RAPID]
const WIDTH: float = 2.2


static func draw(on: CanvasItem, kind: Kind, c: Vector2, color: Color) -> void:
	match kind:
		Kind.MOVE:
			for x: float in [-6.0, 1.0]:
				on.draw_polyline(PackedVector2Array([c + Vector2(x, -6.0), c + Vector2(x + 6.0, 0.0), c + Vector2(x, 6.0)]),
						color, WIDTH + 0.8, true)
		Kind.BULLET_SPEED:
			_bullet(on, c + Vector2(4.0, 0.0), 0.0, color)
			for y: float in [-4.0, 0.0, 4.0]:
				on.draw_line(c + Vector2(-9.0 if y == 0.0 else -7.0, y), c + Vector2(-2.5, y), color, WIDTH - 0.4, true)
		Kind.RAPID:
			for x: float in [-6.0, 0.0, 6.0]:
				_bullet(on, c + Vector2(x, 0.0), -PI * 0.5, color)
		Kind.BULLETS:
			_bullet(on, c + Vector2(-2.0, -4.5), 0.0, color)
			_bullet(on, c + Vector2(2.0, 4.5), 0.0, color)
		Kind.BOUNCES:
			on.draw_line(c + Vector2(-9.0, 7.5), c + Vector2(9.0, 7.5), color, WIDTH, true)
			on.draw_polyline(PackedVector2Array([c + Vector2(-7.0, -6.0), c + Vector2(-0.5, 5.0), c + Vector2(6.0, -6.0)]),
					color, WIDTH, true)
			on.draw_circle(c + Vector2(6.0, -6.0), 3.0, color, true, -1.0, true)
		Kind.MINES:
			on.draw_circle(c, 6.5, color, false, 3.5, true)
			on.draw_circle(c, 2.2, color, true, -1.0, true)
		Kind.FAN:
			for angle: float in [-0.6, 0.0, 0.6]:
				var direction: Vector2 = Vector2.from_angle(angle)
				on.draw_line(c + Vector2(-8.0, 0.0), c + Vector2(-8.0, 0.0) + direction * 15.0, color, WIDTH, true)
				on.draw_circle(c + Vector2(-8.0, 0.0) + direction * 15.0, 2.4, color, true, -1.0, true)
		Kind.AIM_LINE:
			for at: Vector2 in [Vector2(-9.0, -5.0), Vector2(-5.5, -0.5), Vector2(-2.0, 4.0), Vector2(2.0, 0.5),
					Vector2(5.0, -3.5), Vector2(8.0, -7.5)] as Array[Vector2]:
				on.draw_circle(c + at, 1.7, color, true, -1.0, true)
			on.draw_line(c + Vector2(-9.0, 8.0), c + Vector2(9.0, 8.0), color, WIDTH, true)
		Kind.AIM:
			on.draw_circle(c, 6.0, color, false, WIDTH, true)
			on.draw_circle(c, 1.8, color, true, -1.0, true)
			for direction: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN] as Array[Vector2]:
				on.draw_line(c + direction * 4.0, c + direction * 9.5, color, WIDTH, true)
		Kind.DODGE:
			for side: float in [-1.0, 1.0]:
				on.draw_line(c + Vector2(2.5 * side, 0.0), c + Vector2(8.0 * side, 0.0), color, WIDTH, true)
				on.draw_polyline(PackedVector2Array([c + Vector2(4.5 * side, -5.0), c + Vector2(9.0 * side, 0.0),
						c + Vector2(4.5 * side, 5.0)]), color, WIDTH, true)


static func _bullet(on: CanvasItem, c: Vector2, angle: float, color: Color) -> void:
	var forward: Vector2 = Vector2.from_angle(angle)
	on.draw_line(c - forward * 4.0, c + forward * 2.0, color, 4.4, true)
	on.draw_circle(c + forward * 2.2, 2.2, color, true, -1.0, true)
