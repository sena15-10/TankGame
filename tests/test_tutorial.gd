extends Node2D
## 遊び方の練習（scenes/ui/tutorial.tscn）の確認用。練習の画面を中で動かし、次のことを自動で調べて OK / NG を出す:
## ・面の形: どの段の面も 26×18 マスで、まわりが壁。自機が1台、灰の数は段ごとに決めたとおり
## ・跳ね返り: 「跳ね返り」と「地雷」の段は、自機が行けるどのマスからも、灰がまっすぐには見えない
##   （跳ね返り・地雷を使わないとたおせない）。「跳ね返り」の段は、箱のそばから1回の跳ね返りで灰に届く向きがある
## ・地雷で開く: 「地雷」の段で、赤い壁のそばに置いた地雷が爆発すると、赤い壁がこわれて灰が見えるようになる
## ・目印: 「うごく」の段は、目印へ 1 → 2 → 3 の順に行くと次の段へ進む。順番をとばしても進まない
## ・撃ってこない: 「ねらって撃つ」の段の灰は、目の前にいても撃ってこない
## ・たおす: 灰を全部たおすと、次の段へ進む
## ・やり直し: やられると「やられた…」と出て、同じ段の最初からやり直す
## ・実戦: 最後の段の灰は撃ってくる
## ・おわり: 最後の段のあと「れんしゅう完了！」と出て、Enter でやめる。Esc はいつでもやめられる
## 調べ終わると、練習を最初からふつうの速さで遊べる（Esc でやめても、タイトルへは移らずにもう一度始まる）。

enum Check { WAITING, OK, NG }

const TUTORIAL_SCENE: PackedScene = preload("res://scenes/ui/tutorial.tscn")
const CHECK_NAMES: Array[String] = [
	"面の形", "跳ね返り", "地雷で開く", "目印", "撃ってこない", "たおす", "やり直し", "実戦", "おわり",
]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]
## 段ごとの灰の数（scripts/tutorial_steps.gd の MAPS と同じ）。
const EXPECTED_GRAYS: Array[int] = [0, 2, 1, 1, 1]
## 確認を早く終えるための、短くした待ち時間（秒）。
const SHORT_SECONDS: float = 0.2
## 灰が撃ってこないかを見る時間（秒）。灰は、当たる線があれば 0.25 秒ごとにくじを引くので、十分に長くする。
const NO_FIRE_WATCH_SECONDS: float = 6.0
## 実戦の灰が撃ってくるのを待つ、いちばん長い時間（秒）。
const FIRE_WAIT_SECONDS: float = 10.0
## 跳ね返りで灰に届く向きを探すときの、向きの数（1周を何本に分けるか）と、自機の中心から砲口までの距離（px）。
const AIM_ANGLE_COUNT: int = 720
const MUZZLE_DISTANCE: float = 20.0
const MINE_SCENE: PackedScene = preload("res://scenes/mine.tscn")
## 「地雷で開く」で地雷を置く場所（赤い壁のすぐ左）と、そのあと灰が見えるかを調べる場所。
const MINE_CELL: Vector2i = Vector2i(18, 8)
const MINE_VIEW_CELL: Vector2i = Vector2i(12, 8)
## 自機の弾が跳ね返る回数（仕様書 5-1）。
const PLAYER_BOUNCES: int = 1
## 「跳ね返り」の段で、跳ね返りで届くかを調べる場所（箱のそば。説明の「箱のそばまで行って」の場所）。
const RICOCHET_AIM_CELL: Vector2i = Vector2i(13, 5)
## 実戦で、灰からまっすぐ見える場所（自機を動かす先）。
const BATTLE_OPEN_CELL: Vector2i = Vector2i(21, 3)
## 「撃ってこない」で、灰からまっすぐ見える場所。
const SHOOT_OPEN_CELL: Vector2i = Vector2i(14, 4)
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)

var _tutorial: Tutorial = null
var _panel: ColorRect = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []
var _finished_results: Array[bool] = []


func _ready() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_panel = ColorRect.new()
	_panel.color = PANEL_COLOR
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.position = Vector2(0.0, 32.0)
	layer.add_child(_panel)
	_label = Label.new()
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_panel.add_child(_label)
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()

	_set_check(0, _check_maps())
	_new_tutorial(true)
	await _wait_playing()
	_set_check(1, await _check_hidden_grays())
	_set_check(2, await _check_mine_opens())
	_set_check(3, await _check_markers())
	_set_check(4, await _check_no_fire())
	_set_check(5, await _check_defeat())
	_set_check(6, await _check_miss())
	_set_check(7, await _check_battle_fires())
	_set_check(8, await _check_done())

	var parts: PackedStringArray = PackedStringArray()
	var failed: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
		if _checks[index] != Check.OK:
			failed.append(CHECK_NAMES[index])
	print("練習の確認: " + " / ".join(parts))
	_label.text = ("練習の確認: %d 項目すべて OK" % CHECK_NAMES.size() if failed.is_empty()
			else "練習の確認: NG（%s）" % "・".join(failed))
	_fit_panel()
	# 調べ終わったら、ふつうの速さの練習を手で遊べるようにする。
	_new_tutorial(false)


func _new_tutorial(short: bool) -> void:
	if _tutorial != null:
		remove_child(_tutorial)
		_tutorial.queue_free()
	_tutorial = TUTORIAL_SCENE.instantiate() as Tutorial
	# タイトルへは移らず、やめたら最初から始め直す（確認用シーンに残るため）。
	_tutorial.title_scene_path = ""
	if short:
		_tutorial.intro_seconds = SHORT_SECONDS
		_tutorial.clear_seconds = SHORT_SECONDS
		_tutorial.miss_seconds = SHORT_SECONDS
	_tutorial.finished.connect(_on_finished)
	add_child(_tutorial)
	move_child(_tutorial, 0)


func _on_finished(completed: bool) -> void:
	_finished_results.append(completed)
	if _checks.has(Check.WAITING):
		return
	_new_tutorial.call_deferred(false)


func _check_maps() -> bool:
	for step: int in TutorialSteps.STEP_COUNT:
		var rows: Array = TutorialSteps.MAPS[step]
		if rows.size() != Constants.STAGE_ROWS:
			_notes[0] = "%d 段目の行数 %d" % [step + 1, rows.size()]
			return false
		for y: int in rows.size():
			var row: String = rows[y]
			if row.length() != Constants.STAGE_COLS:
				_notes[0] = "%d 段目 %d 行目の長さ %d" % [step + 1, y + 1, row.length()]
				return false
			for x: int in row.length():
				var edge: bool = (x == 0 or y == 0 or x == Constants.STAGE_COLS - 1
						or y == Constants.STAGE_ROWS - 1)
				if edge and row[x] != TutorialSteps.WALL_CHAR:
					_notes[0] = "%d 段目 (%d,%d) が外周の壁でない" % [step + 1, x, y]
					return false
		var data: StageData = TutorialSteps.make_data(step)
		if "\n".join(PackedStringArray(rows)).count(TutorialSteps.PLAYER_CHAR) != 1:
			_notes[0] = "%d 段目の自機の数" % [step + 1]
			return false
		if data.enemy_cells.size() != EXPECTED_GRAYS[step]:
			_notes[0] = "%d 段目の灰 %d 台" % [step + 1, data.enemy_cells.size()]
			return false
	_notes[0] = "%d 段" % TutorialSteps.STEP_COUNT
	return true


## 跳ね返りと地雷の段で、自機が行けるマス（床をたどって行けるマス）のどこからも、灰まで壁にさえぎられずに
## まっすぐ線を引けないことを、物理の光線で調べる。
func _check_hidden_grays() -> bool:
	var checked: int = 0
	for step: int in [TutorialSteps.Step.RICOCHET, TutorialSteps.Step.MINE]:
		_tutorial.start_step(step)
		await _wait_playing()
		await get_tree().physics_frame
		var data: StageData = TutorialSteps.make_data(step)
		var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
		var target: Vector2 = StageData.cell_to_position(data.enemy_cells[0])
		for cell: Vector2i in _reachable_cells(data):
			var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
					StageData.cell_to_position(cell), target, Constants.LAYER_WALL)
			checked += 1
			if not space.intersect_ray(query).is_empty():
				continue
			_notes[1] = "%d 段目の (%d,%d) から見える" % [step + 1, cell.x, cell.y]
			_tutorial.start_step(0)
			await _wait_playing()
			return false
		if step == TutorialSteps.Step.RICOCHET:
			_move_player_to(RICOCHET_AIM_CELL)
			await get_tree().physics_frame
			var hit_angles: int = _count_ricochet_angles(space)
			if hit_angles == 0:
				_notes[1] = "跳ね返りで届く向きがない"
				_tutorial.start_step(0)
				await _wait_playing()
				return false
			_notes[1] = "跳ね返りで届く向き %d 本・" % hit_angles
	_notes[1] += "%d マスから見えない" % checked
	_tutorial.start_step(0)
	await _wait_playing()
	return true


func _check_mine_opens() -> bool:
	_tutorial.start_step(TutorialSteps.Step.MINE)
	await _wait_playing()
	var data: StageData = TutorialSteps.make_data(TutorialSteps.Step.MINE)
	var walls_before: int = _count_breakable_walls()
	_move_player_to(MINE_VIEW_CELL)
	var mine: Mine = MINE_SCENE.instantiate() as Mine
	mine.setup(_tutorial.world.player)
	mine.position = StageData.cell_to_position(MINE_CELL)
	_tutorial.world.add_child(mine)
	mine.explode()
	await _frames(3)
	var walls_after: int = _count_breakable_walls()
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	var query: PhysicsRayQueryParameters2D = PhysicsRayQueryParameters2D.create(
			StageData.cell_to_position(MINE_VIEW_CELL), StageData.cell_to_position(data.enemy_cells[0]),
			Constants.LAYER_WALL)
	var opened: bool = space.intersect_ray(query).is_empty()
	_notes[2] = "赤い壁 %d → %d" % [walls_before, walls_after]
	_tutorial.start_step(0)
	await _wait_playing()
	return walls_after < walls_before and opened


func _count_breakable_walls() -> int:
	var count: int = 0
	for child: Node in _tutorial.world.get_children():
		if child is BreakableWall and not child.is_queued_for_deletion():
			count += 1
	return count


func _check_markers() -> bool:
	var markers: Array[Vector2i] = TutorialSteps.markers(TutorialSteps.Step.MOVE)
	if markers.size() != TutorialSteps.MARKER_CHARS.size():
		_notes[3] = "目印 %d 個" % markers.size()
		return false
	# 順番をとばして 2 番目へ行っても、進まない。
	_move_player_to(markers[1])
	await _frames(3)
	if _tutorial.marker_index != 0:
		_notes[3] = "とばして進んだ"
		return false
	for cell: Vector2i in markers:
		_move_player_to(cell)
		await _frames(3)
	if _tutorial.phase != Tutorial.Phase.CLEARED:
		_notes[3] = "3つ目のあと「できた！」にならない"
		return false
	await _wait_playing()
	if _tutorial.step != TutorialSteps.Step.SHOOT:
		_notes[3] = "次の段へ進まない"
		return false
	_notes[3] = "1→2→3 で次へ"
	return true


func _check_no_fire() -> bool:
	_move_player_to(SHOOT_OPEN_CELL)
	var elapsed: float = 0.0
	while elapsed < NO_FIRE_WATCH_SECONDS:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
		if _count_bullets() > 0:
			_notes[4] = "%.1f 秒で撃った" % elapsed
			return false
	_notes[4] = "%.0f 秒撃たない" % NO_FIRE_WATCH_SECONDS
	return true


func _check_defeat() -> bool:
	for enemy: Enemy in _tutorial.world.get_enemies():
		enemy.take_hit()
	await _frames(2)
	if _tutorial.phase != Tutorial.Phase.CLEARED:
		_notes[5] = "全部たおしても進まない"
		return false
	await _wait_playing()
	if _tutorial.step != TutorialSteps.Step.RICOCHET:
		_notes[5] = "段 %d" % [_tutorial.step + 1]
		return false
	_notes[5] = "次の段へ"
	return true


func _check_miss() -> bool:
	_tutorial.world.player.take_hit()
	await _frames(2)
	var message: Label = _tutorial.get_node("Hud/MessageLabel") as Label
	if _tutorial.phase != Tutorial.Phase.MISSED or message.text != Tutorial.MISS_TEXT:
		_notes[6] = "「やられた…」が出ない"
		return false
	await _wait_playing()
	if _tutorial.step != TutorialSteps.Step.RICOCHET or not is_instance_valid(_tutorial.world.player):
		_notes[6] = "同じ段に戻らない"
		return false
	_notes[6] = "同じ段から"
	return true


func _check_battle_fires() -> bool:
	_tutorial.start_step(TutorialSteps.Step.BATTLE)
	await _wait_playing()
	_tutorial.world.player.invincible = true
	_move_player_to(BATTLE_OPEN_CELL)
	var elapsed: float = 0.0
	while elapsed < FIRE_WAIT_SECONDS:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
		if _count_bullets() > 0:
			_notes[7] = "%.1f 秒で撃った" % elapsed
			return true
	_notes[7] = "撃ってこない"
	return false


func _check_done() -> bool:
	for enemy: Enemy in _tutorial.world.get_enemies():
		enemy.take_hit()
	while _tutorial.phase != Tutorial.Phase.DONE:
		await get_tree().process_frame
	var message: Label = _tutorial.get_node("Hud/MessageLabel") as Label
	if message.text != Tutorial.DONE_TEXT:
		_notes[8] = "「れんしゅう完了！」が出ない"
		return false
	_finished_results.clear()
	_press_key(KEY_ENTER)
	await _frames(2)
	if _finished_results != [true]:
		_notes[8] = "Enter でやめられない"
		return false
	# Esc は、遊んでいる途中でもやめられる。
	_new_tutorial(true)
	await _wait_playing()
	_finished_results.clear()
	_press_key(KEY_ESCAPE)
	await _frames(2)
	if _finished_results != [false]:
		_notes[8] = "Esc でやめられない"
		return false
	_notes[8] = "Enter・Esc"
	return true


## 自機のいる場所から、1回の跳ね返りで灰に届く向きの数（弾と同じ太さでなぞる）。
## RicochetTracer.trace は敵のためのもので、跳ね返った弾が撃った戦車のそばを通る向きを広めに外すので、
## ここでは弾の道のりだけを cast_bullet でなぞる。
func _count_ricochet_angles(space: PhysicsDirectSpaceState2D) -> int:
	var tracer: RicochetTracer = RicochetTracer.new()
	var player: Player = _tutorial.world.player
	var gray: Enemy = _tutorial.world.get_enemies()[0]
	var mask: int = Constants.LAYER_WALL | Constants.LAYER_ENEMY
	var count: int = 0
	for index: int in AIM_ANGLE_COUNT:
		var dir: Vector2 = Vector2.from_angle(TAU * float(index) / float(AIM_ANGLE_COUNT))
		var origin: Vector2 = player.global_position + dir * MUZZLE_DISTANCE
		for bounce: int in PLAYER_BOUNCES + 1:
			var hit: Dictionary = tracer.cast_bullet(space, origin, dir, mask, [])
			if hit.is_empty():
				break
			if (hit["collider"] as Object) == gray:
				# 跳ね返らずに届く向きは数えない（まっすぐ見えないことは、上で調べてある）。
				if bounce > 0:
					count += 1
				break
			var normal: Vector2 = hit["normal"] as Vector2
			dir = dir.bounce(normal).normalized()
			origin = (hit["center"] as Vector2) + normal * RicochetTracer.BOUNCE_OFFSET
	return count


func _reachable_cells(data: StageData) -> Array[Vector2i]:
	var seen: Dictionary[Vector2i, bool] = {data.player_cell: true}
	var queue: Array[Vector2i] = [data.player_cell]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_back()
		for offset: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + offset
			if seen.has(next) or not data.is_floor(next) or data.enemy_cells.has(next):
				continue
			seen[next] = true
			queue.append(next)
	return seen.keys()


func _move_player_to(cell: Vector2i) -> void:
	_tutorial.world.player.global_position = StageData.cell_to_position(cell)


func _count_bullets() -> int:
	var count: int = 0
	for child: Node in _tutorial.world.get_children():
		if child is Bullet:
			count += 1
	return count


func _wait_playing() -> void:
	while _tutorial.phase != Tutorial.Phase.PLAYING:
		await get_tree().process_frame


func _frames(count: int) -> void:
	for index: int in count:
		await get_tree().physics_frame


func _press_key(key: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	Input.parse_input_event(event)


func _set_check(index: int, ok: bool) -> void:
	_checks[index] = Check.OK if ok else Check.NG
	_update_label()


func _update_label() -> void:
	var lines: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		lines.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	_label.text = "\n".join(lines)
	_fit_panel()


func _fit_panel() -> void:
	_label.reset_size()
	_panel.size = _label.get_minimum_size() + Vector2(TEXT_MARGIN * 2.0, 4.0)
