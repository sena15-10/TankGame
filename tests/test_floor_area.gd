extends Node2D
## 10面ごとに変わる床（仕様書 11-4）の確認用。次のことを自動で調べて OK / NG を出す:
## ・面と床: 1〜10面は木の板、11〜20面は畳、21〜30面はテーブルクロス、31〜40面は濃い木の机、
##   41〜50面はこげ跡のあるコンクリート。番号のない面（ステージメイクの面）は木の板、51面より先はコンクリート
##   （ステージメイクだけの床＝人工芝・砂場・ダンボール・街は、本編の面には出てこない）
## ・画像: どの床も 512×512 で、マス（32px）の倍数になっている（ずらしてもマスの区切りがそろうように）
## ・見分け: どの床でも、敵の15色・自機・木の壁・赤い壁・外周の枠・穴が、床とはっきり違う色になっている
##   （床の中でいちばん近い1割の所との色の差 ΔE が MIN_DELTA_E 以上。今までの木の床でいちばん近い灰が約25）
## ・エクストラ: EX の面は、こわれた道路の床・バリケードの赤い壁・黒い壁になる（ExtraRoadStyle）。
##   本編の面はレンガのまま。道路の床でも、敵の色・自機・バリケード・黒い壁・外周の枠・穴・白い弾が見分けられる
## 調べ終わったら本物の面を出す。自分で見比べられる。
## 41〜50面のステージファイルはまだないので、その面は最後の面（40面）の地形と敵を借りて、床だけ41面として出す。
## [1]〜[5] その床の最初の面  [6] EX-5（エクストラの床と赤い壁）  [N] 次の面  [B] 前の面  [I] 画像/図形

const AREA_NAMES: Array[String] = ["木の板", "畳", "テーブルクロス", "濃い木の机", "コンクリート",
		"人工芝", "砂場", "ダンボール", "街"]
## 面と、その面の床の番号（FloorPainter.FLOOR_TEXTURES の番号）。
const STAGE_AREAS: Dictionary[int, int] = {
	0: 0, 1: 0, 10: 0, 11: 1, 20: 1, 21: 2, 30: 2, 31: 3, 40: 3, 41: 4, 50: 4, 51: 4,
}
## [N]/[B] で回る面の数。41〜50面のステージファイルがまだなくても、コンクリートの床まで見られるようにする。
const LAST_PREVIEW_STAGE: int = 50
const TEXTURE_SIZE: int = 512
## 床と見分けたいものとの色の差の下限。床の模様の暗い所・明るい所も入れて数えるので、少し低めにする。
const MIN_DELTA_E: float = 20.0
## 床の中の「いちばん近い1割」を数えるときの割合と、間引いて調べる間隔（px）。
const NEAREST_RATIO: float = 0.1
const SAMPLE_STEP: int = 7
## エクストラの床を見るのに使う面（赤い壁・黒い壁・穴がそろっている EX-5）。
const EXTRA_PREVIEW_STAGE: int = 5
const BULLET_COLOR: Color = Color.WHITE

var _world: World = null
var _stage_number: int = 1
var _label: Label = null
var _result: String = ""
## いま出しているのが、エクストラの面か。
var _showing_extra: bool = false


func _ready() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = 2
	add_child(hud)
	_label = Label.new()
	_label.position = Vector2(8.0, 4.0)
	hud.add_child(_label)
	var areas_ok: bool = _check_areas()
	var images_ok: bool = _check_images()
	var closest: Array = _closest_contrast()
	var contrast_ok: bool = float(closest[0]) >= MIN_DELTA_E
	var extra_ok: bool = _check_extra_look()
	var road: Array = _closest_on(ExtraRoadStyle.FLOOR_TEXTURE, _road_target_colors())
	var road_ok: bool = float(road[0]) >= MIN_DELTA_E
	_result = "面と床 %s   画像 %s   見分け %s（いちばん近いのは %s の床の %s で ΔE %.0f）" % [
			_ok(areas_ok), _ok(images_ok), _ok(contrast_ok), closest[1], closest[2], closest[0]]
	_result += "\nエクストラの床と壁 %s   見分け %s（いちばん近いのは %s で ΔE %.0f）" % [
			_ok(extra_ok), _ok(road_ok), road[1], road[0]]
	print("10面ごとの床の確認: " + _result)
	_start_stage(1)


func _process(_delta: float) -> void:
	var floor_name: String = "こわれた道路" if _showing_extra else AREA_NAMES[FloorPainter.area_of(_stage_number)]
	var course: RunRecord.Course = RunRecord.Course.EXTRA if _showing_extra else RunRecord.Course.MAIN
	_label.text = "床の確認 %s（%s・%s）  [1]〜[5] 床  [6] エクストラ  [N]/[B] 面  [I] 画像/図形\n%s" % [
			CourseStages.label(course, _stage_number), floor_name,
			"画像" if VisualStyle.use_images else "図形", _result]


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	var stage_count: int = maxi(StageLoader.count_stages(), LAST_PREVIEW_STAGE)
	match key_event.physical_keycode:
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			var area: int = key_event.physical_keycode - KEY_1
			_start_stage(mini(area * FloorPainter.STAGES_PER_AREA + GameStart.FIRST_STAGE, stage_count))
		KEY_6:
			_start_extra()
		KEY_N:
			_start_stage(_stage_number % stage_count + 1)
		KEY_B:
			_start_stage((_stage_number + stage_count - 2) % stage_count + 1)
		KEY_I:
			VisualStyle.use_images = not VisualStyle.use_images
			if _showing_extra:
				_start_extra()
			else:
				_start_stage(_stage_number)


func _check_areas() -> bool:
	for stage: int in STAGE_AREAS:
		if FloorPainter.area_of(stage) != STAGE_AREAS[stage]:
			return false
		# 面を作ったときに、その床の画像が選ばれているか。
		if FloorPainter.new(stage)._texture != FloorPainter.FLOOR_TEXTURES[STAGE_AREAS[stage]]:
			return false
	return FloorPainter.FLOOR_TEXTURES.size() == AREA_NAMES.size()


func _check_images() -> bool:
	var textures: Array[Texture2D] = FloorPainter.FLOOR_TEXTURES.duplicate()
	textures.append(ExtraRoadStyle.FLOOR_TEXTURE)
	for texture: Texture2D in textures:
		if texture == null or texture.get_width() != TEXTURE_SIZE or texture.get_height() != TEXTURE_SIZE:
			return false
		if TEXTURE_SIZE % Constants.TILE_SIZE != 0:
			return false
	return true


## EX の面だけが、エクストラの床と赤い壁になるか。本編と、ステージメイクの床の一覧には出てこないか。
func _check_extra_look() -> bool:
	if FloorPainter.FLOOR_TEXTURES.has(ExtraRoadStyle.FLOOR_TEXTURE):
		return false
	var extra: World = _make_world(_load_extra())
	var extra_stage: Node = extra.find_child("Stage", true, false)
	var extra_floor: FloorPainter = extra_stage.get("_floor")
	var ok: bool = (extra_floor._texture == ExtraRoadStyle.FLOOR_TEXTURE and extra_stage.get("_dark_walls")
			and extra_stage.get("_breakable_style") == WallPainter.Style.BARRICADE)
	_remove_world(extra)
	var main: World = _make_world(StageLoader.load_stage(StageLoader.stage_path(LAST_PREVIEW_STAGE)))
	var main_stage: Node = main.find_child("Stage", true, false)
	ok = ok and main_stage.get("_breakable_style") == WallPainter.Style.BRICK
	_remove_world(main)
	return ok


## [いちばん小さい色の差, 床の名前, 見分けたいものの名前] を返す。
func _closest_contrast() -> Array:
	var targets: Dictionary[String, Color] = _target_colors()
	var worst: Array = [INF, "", ""]
	for area: int in FloorPainter.FLOOR_TEXTURES.size():
		var closest: Array = _closest_on(FloorPainter.FLOOR_TEXTURES[area], targets)
		if float(closest[0]) < float(worst[0]):
			worst = [closest[0], AREA_NAMES[area], closest[1]]
	return worst


## texture の床の上で、targets のうちいちばん床に近いもの。[色の差, 見分けたいものの名前] を返す。
func _closest_on(texture: Texture2D, targets: Dictionary[String, Color]) -> Array:
	var floor_labs: Array[Vector3] = _sample_labs(texture.get_image())
	var worst: Array = [INF, ""]
	for target_name: String in targets:
		var delta: float = _nearest_delta(floor_labs, _to_lab(targets[target_name]))
		if delta < float(worst[0]):
			worst = [delta, target_name]
	return worst


## エクストラの床の上で見分けたいもの。木の壁はいつも黒い壁、赤い壁はバリケードなので、本編の壁の色と入れかえる。
func _road_target_colors() -> Dictionary[String, Color]:
	var colors: Dictionary[String, Color] = _target_colors()
	colors["木の壁"] = WallDarkStyle.TOP_COLOR
	colors["外周の枠"] = WallDarkStyle.FRAME_TOP_COLOR
	colors["赤い壁"] = ExtraRoadStyle.BARRICADE_TOP_COLOR
	colors["白い弾"] = BULLET_COLOR
	return colors


func _target_colors() -> Dictionary[String, Color]:
	var colors: Dictionary[String, Color] = {
		"自機": (load("res://data/player_stats.tres") as Resource).get("body_color"),
		"木の壁": WallPainter.WOOD_TOP_COLOR,
		"赤い壁": WallPainter.BRICK_TOP_COLOR,
		"外周の枠": WallPainter.FRAME_TOP_COLOR,
		"穴": Stage.HOLE_COLOR,
	}
	for type: String in Constants.ENEMY_LABELS:
		var stats: Resource = load("res://data/enemy_%s_stats.tres" % type) as Resource
		if stats != null:
			colors[Constants.ENEMY_LABELS[type]] = stats.get("body_color")
	return colors


func _sample_labs(image: Image) -> Array[Vector3]:
	if image.is_compressed():
		image.decompress()
	var labs: Array[Vector3] = []
	for y: int in range(0, image.get_height(), SAMPLE_STEP):
		for x: int in range(0, image.get_width(), SAMPLE_STEP):
			labs.append(_to_lab(image.get_pixel(x, y)))
	return labs


## 床の点のうち、target にいちばん近い1割の所での色の差（ΔE）。
func _nearest_delta(floor_labs: Array[Vector3], target: Vector3) -> float:
	var deltas: PackedFloat32Array = PackedFloat32Array()
	for lab: Vector3 in floor_labs:
		deltas.append(lab.distance_to(target))
	deltas.sort()
	return deltas[int(float(deltas.size()) * NEAREST_RATIO)]


## sRGB の色を CIE L*a*b* にする（人の目に近い色の差を測るため）。
func _to_lab(color: Color) -> Vector3:
	var linear: Color = color.srgb_to_linear()
	var x: float = (linear.r * 0.4124 + linear.g * 0.3576 + linear.b * 0.1805) / 0.95047
	var y: float = linear.r * 0.2126 + linear.g * 0.7152 + linear.b * 0.0722
	var z: float = (linear.r * 0.0193 + linear.g * 0.1192 + linear.b * 0.9505) / 1.08883
	var fx: float = _lab_f(x)
	var fy: float = _lab_f(y)
	var fz: float = _lab_f(z)
	return Vector3(116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))


func _lab_f(value: float) -> float:
	return pow(value, 1.0 / 3.0) if value > 0.008856 else 7.787 * value + 16.0 / 116.0


func _ok(ok: bool) -> String:
	return "OK" if ok else "NG"


func _start_stage(stage_number: int) -> void:
	var path: String = StageLoader.stage_path(stage_number)
	if not FileAccess.file_exists(path):
		# まだステージファイルがない面は、いちばん後ろの面を借り、番号だけ変えて床を選ばせる。
		path = StageLoader.stage_path(StageLoader.count_stages())
	var data: StageData = StageLoader.load_stage(path)
	if data == null:
		return
	data.stage_number = stage_number
	_show(data, stage_number, false)


func _start_extra() -> void:
	_show(_load_extra(), EXTRA_PREVIEW_STAGE, true)


func _load_extra() -> StageData:
	var course: RunRecord.Course = RunRecord.Course.EXTRA
	var data: StageData = StageLoader.load_stage(CourseStages.stage_path(course, EXTRA_PREVIEW_STAGE))
	CourseStages.apply_look(course, data)
	return data


func _show(data: StageData, stage_number: int, is_extra: bool) -> void:
	if _world != null:
		_remove_world(_world)
	_stage_number = stage_number
	_showing_extra = is_extra
	_world = _make_world(data)


func _make_world(data: StageData) -> World:
	var world: World = World.new()
	add_child(world)
	world.build(data)
	return world


func _remove_world(world: World) -> void:
	remove_child(world)
	world.queue_free()
