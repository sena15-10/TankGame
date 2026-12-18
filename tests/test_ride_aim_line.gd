extends Node2D
## スペシャルモードのエイム線（scripts/ride_aim_line.gd）と、設定のオン・オフの確認用。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・つくり: 命中率の高い色（白など）に乗ると、跳ね返りの先まで見せる線になる。そうでない色（茶）は、ふつうの線のまま
## ・道: 線の角の数が「跳ね返りの回数 + 2」（白は 3、ダークレッドは 4）。実際に撃った弾が、線の角のすぐそばを通る
## ・点: 点は、角をまたいでも同じ間隔で並ぶ
## ・オフ: 設定をオフにすると、ふつうの線（カーソルまで）にもどる。オンにすると、また出る
## ・保存: 設定のファイルに書いて読み直しても、オフのまま。はじめの値はオン
## ・設定画面: 「エイム線」のボタンを押すたびに、文字と設定が入れかわる
## 調べ終わると、敵のいない面で、線を見ながら動かせる。
## [←][→] 乗る色を変える   [G] エイム線のオン・オフ（設定画面のボタンと同じ）

enum Check { WAITING, OK, NG }

const SETTINGS_SCENE: PackedScene = preload("res://scenes/ui/settings_screen.tscn")
const TEST_SETTINGS_PATH: String = "user://test_ride_aim_line_settings.cfg"
const STAGE_LINES: PackedStringArray = [
	"##########################",
	"#........................#",
	"#........................#",
	"#........................#",
	"#......##................#",
	"#......##................#",
	"#........................#",
	"#........................#",
	"#...........P............#",
	"#........................#",
	"#........................#",
	"#................##......#",
	"#................##......#",
	"#........................#",
	"#........................#",
	"#........................#",
	"#........................#",
	"##########################",
]
## 手で試すときに、順に乗る色（エイム線つきの 6 色と、くらべるための茶）。
const TYPES: Array[String] = ["white", "black", "graybrown", "pink", "gold", "darkred", "brown"]
## 道を調べる色（跳ね返り 1 回の白と、2 回のダークレッド）と、撃つ向き（度。右上へななめ）。
const PATH_TYPES: Array[String] = ["white", "darkred"]
const FIRE_ANGLE_DEG: float = -35.0
## 弾が道を飛び終わるまで待つフレーム数の上限と、弾が角からこれより近くを通れば「通った」とする距離（px）。
const FLIGHT_FRAMES: int = 600
const NEAR_CORNER: float = 8.0
## 点の間隔のずれを、これ（px）まで許す。
const SPACING_SLACK: float = 0.01
const CHECK_NAMES: Array[String] = ["つくり", "道", "点", "オフ", "保存", "設定画面"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]
const FONT_SIZE: int = 14
const TEXT_POSITION: Vector2 = Vector2(8.0, 4.0)
const HELP_TEXT: String = "[←][→] 乗る色を変える   [G] エイム線のオン・オフ   いま: %s・エイム線 %s"

var _world: World = null
var _label: Label = null
var _result_text: String = ""
var _type_index: int = 0
var _auto_done: bool = false
var _notes: Array[String] = []


func _ready() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = TEXT_POSITION
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	layer.add_child(_label)
	RideAimLine.guide_enabled = true
	var checks: Array[Check] = [await _check_make(), await _check_path(), await _check_dots(),
			await _check_off(), _check_save(), await _check_screen()]
	var parts: PackedStringArray = PackedStringArray()
	for index: int in checks.size():
		parts.append("%s %s" % [CHECK_NAMES[index], CHECK_TEXT[checks[index]]])
	_result_text = "スペシャルのエイム線の確認: " + "   ".join(parts)
	print(_result_text)
	if not _notes.is_empty():
		print("  NG の内容: " + " / ".join(_notes))
	if FileAccess.file_exists(TEST_SETTINGS_PATH):
		DirAccess.remove_absolute(TEST_SETTINGS_PATH)
	RideAimLine.guide_enabled = true
	_auto_done = true
	_build(TYPES[_type_index], true)


func _exit_tree() -> void:
	RideAimLine.guide_enabled = true


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if not _auto_done or key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_G:
		RideAimLine.guide_enabled = not RideAimLine.guide_enabled
		_show_help()
		return
	var step: int = 0
	if key_event.physical_keycode == KEY_RIGHT:
		step = 1
	elif key_event.physical_keycode == KEY_LEFT:
		step = -1
	if step == 0:
		return
	_type_index = wrapi(_type_index + step, 0, TYPES.size())
	_build(TYPES[_type_index], true)


## 敵のいない面を作り、1P を type の色の戦車にする。playable が false なら、自機を止めておく（調べている間）。
func _build(type: String, playable: bool) -> void:
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	var data: StageData = StageLoader.parse("\n".join(STAGE_LINES), "test_ride_aim_line")
	_world = World.new()
	_world.ride_type = type
	add_child(_world)
	_world.build(data)
	_world.player.set_physics_process(playable)
	if playable:
		_show_help()
	await get_tree().physics_frame


func _show_help() -> void:
	_label.text = _result_text + "\n" + HELP_TEXT % [Constants.ENEMY_LABELS[TYPES[_type_index]],
			"オン" if RideAimLine.guide_enabled else "オフ"]


func _guide() -> RideAimLine:
	return _world.player.get_node("AimLine") as RideAimLine


func _note(text: String) -> Check:
	_notes.append(text)
	return Check.NG


func _check_make() -> Check:
	await _build("white", false)
	if _guide() == null or not _guide().shows_guide():
		return _note("白のエイム線が、跳ね返りの先まで見せる線になっていない")
	if _guide().max_bounces != _world.player.stats.max_bounces:
		return _note("線の跳ね返りの回数が、白の性能とちがう")
	await _build("brown", false)
	if _guide() == null or _guide().shows_guide():
		return _note("茶のエイム線が、ふつうの線でない")
	return Check.OK


## 線の角の数を見てから、同じ向きへ実際に撃ち、弾が角のそばを通るかを見る。
func _check_path() -> Check:
	for type: String in PATH_TYPES:
		await _build(type, false)
		var player: Player = _world.player
		player.aim_turret_at(player.global_position + Vector2.from_angle(deg_to_rad(FIRE_ANGLE_DEG)))
		await get_tree().physics_frame
		var corners: PackedVector2Array = _guide().trace_path()
		if corners.size() != player.stats.max_bounces + 2:
			return _note("%s の線の角が %d 個（%d 個のはず）" % [type, corners.size(), player.stats.max_bounces + 2])
		if not player.try_fire():
			return _note("%s が撃てなかった" % type)
		var bullet: Node2D = get_tree().get_nodes_in_group(Bullet.GROUP)[0] as Node2D
		var nearest: PackedFloat32Array = PackedFloat32Array()
		nearest.resize(corners.size())
		nearest.fill(INF)
		for frame: int in FLIGHT_FRAMES:
			if not is_instance_valid(bullet) or bullet.is_queued_for_deletion():
				break
			for index: int in corners.size():
				nearest[index] = minf(nearest[index], bullet.global_position.distance_to(corners[index]))
			await get_tree().physics_frame
		for index: int in corners.size():
			if nearest[index] > NEAR_CORNER:
				return _note("%s の弾が、線の %d 番目の角から %.1f px 離れて通った" % [type, index, nearest[index]])
	return Check.OK


func _check_dots() -> Check:
	await _build("darkred", false)
	var player: Player = _world.player
	player.aim_turret_at(player.global_position + Vector2.from_angle(deg_to_rad(FIRE_ANGLE_DEG)))
	await get_tree().physics_frame
	var guide: RideAimLine = _guide()
	var corners: PackedVector2Array = guide.trace_path()
	var dots: PackedVector2Array = guide.get_path_dots(corners)
	var length: float = 0.0
	for index: int in corners.size() - 1:
		length += corners[index].distance_to(corners[index + 1])
	var want: int = floori(length / guide.dot_spacing) + 1
	if absi(dots.size() - want) > 1:
		return _note("点が %d 個（道の長さ %.0f px なら %d 個ほど）" % [dots.size(), length, want])
	# 角をまたがない となりどうしは、ちょうど間隔ぶん離れている。またぐ所は、それより近い（折れているため）。
	for index: int in dots.size() - 1:
		if dots[index].distance_to(dots[index + 1]) > guide.dot_spacing + SPACING_SLACK:
			return _note("点 %d と %d の間が、間隔より広い" % [index, index + 1])
	return Check.OK


func _check_off() -> Check:
	await _build("white", false)
	var settings: GameSettings = GameSettings.new(TEST_SETTINGS_PATH)
	settings.aim_guide = false
	settings.apply()
	if _guide().shows_guide():
		return _note("設定をオフにしても、跳ね返りの先まで見せる線のまま")
	settings.aim_guide = true
	settings.apply()
	if not _guide().shows_guide():
		return _note("設定をオンにもどしても、線が出ない")
	return Check.OK


func _check_save() -> Check:
	var settings: GameSettings = GameSettings.new(TEST_SETTINGS_PATH)
	if not settings.aim_guide:
		return _note("エイム線のはじめの値がオンでない")
	settings.aim_guide = false
	settings.write()
	var loaded: GameSettings = GameSettings.new(TEST_SETTINGS_PATH)
	loaded.read()
	if loaded.aim_guide:
		return _note("保存して読み直すと、オンにもどった")
	return Check.OK


func _check_screen() -> Check:
	var screen: SettingsScreen = SETTINGS_SCENE.instantiate() as SettingsScreen
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	layer.add_child(screen)
	var settings: GameSettings = GameSettings.new(TEST_SETTINGS_PATH)
	screen.open(settings)
	await get_tree().process_frame
	var button: Button = screen.find_child("AimGuideButton", true, false) as Button
	var result: Check = Check.OK
	if button == null:
		result = _note("設定画面に「エイム線」のボタンが無い")
	else:
		var first_text: String = button.text
		button.pressed.emit()
		if settings.aim_guide or RideAimLine.guide_enabled or button.text == first_text:
			result = _note("ボタンを押しても、オフにならない（文字「%s」）" % button.text)
		button.pressed.emit()
		if not settings.aim_guide or not RideAimLine.guide_enabled or button.text != first_text:
			result = _note("もう一度押しても、オンにもどらない（文字「%s」）" % button.text)
		# 画面の下にはみ出していないか（行を足したので）。
		var back: Control = screen.find_child("BackButton", true, false) as Control
		if back.get_global_rect().end.y > get_viewport_rect().size.y:
			result = _note("設定画面の「もどる」が画面の下にはみ出した")
	screen.close()
	remove_child(layer)
	layer.queue_free()
	return result
