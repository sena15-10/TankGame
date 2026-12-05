class_name FloorDecals
extends Node2D
## 床に残る痕跡（キャタピラの軌跡・撃破後の「×」マーク）をまとめて描くノード。
## ミッション終了（World の破棄）まで消えずに盤面へ残り続ける。

const NODE_NAME: String = "FloorDecals"
## 半透明の茶色（#8F6A43）。
const TRACK_COLOR: Color = Color(0.561, 0.416, 0.263, 0.50)
## 濃い跡の色（白の敵。姿が見えない間も、通った所がはっきり分かるように）。
const DARK_TRACK_COLOR: Color = Color(0.22, 0.15, 0.09, 0.85)
## 左右のキャタピラ列の中心までの距離（px）。
const TRACK_HALF_SEPARATION: float = 11.5
## 1コマぶんの横幅（px）と進行方向の厚み（px）。
const TRACK_DASH_WIDTH: float = 4.6
const TRACK_DASH_THICKNESS: float = 2.6
## 何 px 進むごとに1コマぶんの跡を残すか。
const TRACK_STEP_DISTANCE: float = 5.6
## 極端に長いプレイでもメモリが増えすぎないための上限（線分の頂点数、4頂点＝左右1対）。
const MAX_TRACK_VERTICES: int = 40000

## 撃破地点の「×」マーク（#F0F4FA）。
const KILL_MARK_COLOR: Color = Color(0.941, 0.957, 0.980, 0.92)
const KILL_MARK_SHADOW_COLOR: Color = Color(0.25, 0.20, 0.15, 0.28)
const KILL_MARK_RADIUS: float = 9.5
const KILL_MARK_WIDTH: float = 2.4

var _track_points: PackedVector2Array = PackedVector2Array()
var _dark_track_points: PackedVector2Array = PackedVector2Array()
var _kill_points: PackedVector2Array = PackedVector2Array()
var _kill_shadow_points: PackedVector2Array = PackedVector2Array()


## parent の直下（Stage のすぐ後ろ）に FloorDecals を用意して返す。
static func get_or_create(parent: Node) -> FloorDecals:
	if parent == null:
		return null
	var existing: FloorDecals = parent.get_node_or_null(NODE_NAME) as FloorDecals
	if existing != null:
		return existing
	var decals: FloorDecals = FloorDecals.new()
	decals.name = NODE_NAME
	decals.z_index = 0
	parent.add_child(decals)
	# 床（Stage）のすぐ上、壁・地雷・戦車より下に描かれるよう並び順をそろえる。
	var insert_index: int = 0
	for i: int in parent.get_child_count():
		if parent.get_child(i) is Stage:
			insert_index = i + 1
			break
	parent.move_child(decals, insert_index)
	return decals


## 左右2列のキャタピラ跡を1ステップ分追加する。dark が true なら、濃い色の跡にする。
func add_track_step(center: Vector2, body_angle: float, dark: bool = false) -> void:
	var points: PackedVector2Array = _dark_track_points if dark else _track_points
	if points.size() >= MAX_TRACK_VERTICES:
		# 上限に達したら古い跡から少しずつ押し出す。
		points = points.slice(400)
	var forward: Vector2 = Vector2.from_angle(body_angle)
	var side: Vector2 = Vector2(-forward.y, forward.x)
	var half_w: Vector2 = side * (TRACK_DASH_WIDTH * 0.5)

	var left_center: Vector2 = center - side * TRACK_HALF_SEPARATION
	points.append(left_center - half_w)
	points.append(left_center + half_w)

	var right_center: Vector2 = center + side * TRACK_HALF_SEPARATION
	points.append(right_center - half_w)
	points.append(right_center + half_w)
	# PackedVector2Array は代入でコピーされるので、足したあとの配列を戻す。
	if dark:
		_dark_track_points = points
	else:
		_track_points = points
	queue_redraw()


## 撃破地点に永続する細い「×」マークを追加する。
func add_kill_mark(center: Vector2) -> void:
	var r: float = KILL_MARK_RADIUS
	var shadow_offset: Vector2 = Vector2(1.0, 1.0)
	var a1: Vector2 = center + Vector2(-r, -r)
	var b1: Vector2 = center + Vector2(r, r)
	var a2: Vector2 = center + Vector2(-r, r)
	var b2: Vector2 = center + Vector2(r, -r)

	_kill_shadow_points.append(a1 + shadow_offset)
	_kill_shadow_points.append(b1 + shadow_offset)
	_kill_shadow_points.append(a2 + shadow_offset)
	_kill_shadow_points.append(b2 + shadow_offset)

	_kill_points.append(a1)
	_kill_points.append(b1)
	_kill_points.append(a2)
	_kill_points.append(b2)
	queue_redraw()


func _draw() -> void:
	if _track_points.size() >= 2:
		draw_multiline(_track_points, TRACK_COLOR, TRACK_DASH_THICKNESS)
	if _dark_track_points.size() >= 2:
		draw_multiline(_dark_track_points, DARK_TRACK_COLOR, TRACK_DASH_THICKNESS)
	if _kill_shadow_points.size() >= 2:
		draw_multiline(_kill_shadow_points, KILL_MARK_SHADOW_COLOR, KILL_MARK_WIDTH + 1.0)
	if _kill_points.size() >= 2:
		draw_multiline(_kill_points, KILL_MARK_COLOR, KILL_MARK_WIDTH)
