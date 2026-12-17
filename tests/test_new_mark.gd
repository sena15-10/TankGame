extends Node2D
## 開始表示の「NEW!」の確認用（仕様書 4-3）。本編（scenes/main.tscn）を、そのまま中で動かす。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・表: どの難易度でも、色ごとに 1 回だけ、初めて出てくる面で付く（1 面は付けない）。エクストラは、本編に出ない色だけ
## ・位置: 新しい敵の絵だけに付き、「STAGE n」の文字・画面の端・となりの敵の列と重ならない
## ・動き: ジングルの大きな音（0.75 秒）で貼りつき、敵の絵もつぶれて元に戻る。2 種類なら左から順に貼る
## ・やり直し: ミスのあとは動かずに、はじめから付いている。新しい敵を倒してからミスしたら、付かない
## ・止める: 一時停止の間は、動きも止まる。開始表示の長さ（2 秒）は変わらない
## 調べ終わると、[←] [→] で「NEW!」の付く面を順に見られる。

enum Check { WAITING, OK, NG }

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
## 動きを確かめる面。ピンクが初めて出る面（黄もいる）と、白と黒がいっしょに初めて出る面。
const ONE_NEW_STAGE: int = 45
const TWO_NEW_STAGE: int = 20
const STAGE_TEXT: String = "STAGE %d"
const INTRO_SECONDS: float = 2.0
## 時刻のずれを、ここまで許す（秒。60 コマ/秒で 3 コマ分）。
const TIME_TOLERANCE: float = 0.05
const WAIT_TIMEOUT: float = 6.0
const CHECK_NAMES: Array[String] = ["表", "位置", "動き", "やり直し", "止める"]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const PANEL_LAYER: int = 2
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 62.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13

var _main: Node2D = null
var _label: RichTextLabel = null
var _auto_done: bool = false
var _checks: Array[Check] = []
var _notes: Array[String] = []
## 手で見るときの、「NEW!」の付く面（ふつう）と、いま見ている番号。
var _marked_stages: Array[int] = []
var _shown_index: int = -1
## このシーンが動き始めてからの時間（秒）。
var _elapsed: float = 0.0


func _ready() -> void:
	# 一時停止の間も確かめられるよう、このノードは止めない（本編は、その下で止まるようにする）。
	process_mode = Node.PROCESS_MODE_ALWAYS
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_make_panel()
	_set_check(0, _check_table())
	await _check_one_new()
	await _check_two_new()
	await _check_retry()
	await _check_pause()
	var parts: PackedStringArray = []
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_PLAIN[_checks[index]], _notes[index]])
	print("NEW! の確認: " + " / ".join(parts))
	_auto_done = true


func _exit_tree() -> void:
	get_tree().paused = false


func _process(delta: float) -> void:
	_elapsed += delta
	var parts: PackedStringArray = []
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_BBCODE[_checks[index]], _notes[index]])
	_label.text = "NEW! の確認  %s\n%s" % [
			"[←] [→] で、付く面を順に見る" if _auto_done else "自動で確認中", "  ".join(parts)]


func _unhandled_key_input(event: InputEvent) -> void:
	if not _auto_done or not event.is_pressed() or event.is_echo() or _marked_stages.is_empty():
		return
	if event.is_action_pressed(&"ui_right"):
		_shown_index += 1
	elif event.is_action_pressed(&"ui_left"):
		_shown_index -= 1
	else:
		return
	_shown_index = wrapi(_shown_index, 0, _marked_stages.size())
	_start_main(_marked_stages[_shown_index])


## 付く面を、ここで 1 面から順に数えた答えとくらべる。
func _check_table() -> bool:
	var ok: bool = true
	var extra_parts: PackedStringArray = []
	for level: Difficulty.Level in Difficulty.LABELS:
		# 本編に出た色は、エクストラでは知っている敵とみなすので、続けて数える。
		var seen: Dictionary[String, bool] = {}
		for course: RunRecord.Course in [RunRecord.Course.MAIN, RunRecord.Course.EXTRA]:
			var is_main: bool = course == RunRecord.Course.MAIN
			for stage: int in range(GameStart.FIRST_STAGE, CourseStages.count_stages(course) + 1):
				var data: StageData = StageLoader.load_stage(CourseStages.stage_path(course, stage), level)
				var expected: Array[String] = []
				for type: String in data.enemy_types:
					if not seen.has(type):
						seen[type] = true
						expected.append(type)
				if is_main and stage == GameStart.FIRST_STAGE:
					expected.clear()
				ok = ok and NewEnemies.find(course, stage, level, data) == expected
				if level != Difficulty.Level.NORMAL or expected.is_empty():
					continue
				if is_main:
					_marked_stages.append(stage)
				else:
					extra_parts.append("%s %s" % [CourseStages.label(course, stage), Constants.ENEMY_LABELS[expected[0]]])
	var stage_texts: PackedStringArray = []
	for stage: int in _marked_stages:
		stage_texts.append(str(stage))
	_notes[0] = "ふつう %s 面・%s" % [",".join(stage_texts), "・".join(extra_parts)]
	return ok


## 新しい敵が 1 種類の面: 位置と、貼りつく時刻と、敵の絵のつぶれ。
func _check_one_new() -> void:
	_start_main(ONE_NEW_STAGE)
	var start: float = _elapsed
	var marks: Array[NewMark] = _marks()
	var landed_at: float = -1.0
	var most_squash: float = 0.0
	while _message() == STAGE_TEXT % ONE_NEW_STAGE:
		await get_tree().process_frame
		if marks.size() == 1 and is_instance_valid(marks[0]):
			var squash: float = marks[0]._icon.scale.x - 1.0
			if landed_at < 0.0 and squash > 0.0:
				landed_at = _elapsed - start
				_check_place(marks[0])
			most_squash = maxf(most_squash, squash)
	var intro: float = _elapsed - start
	var back: bool = marks.size() == 1 and marks[0]._icon.scale.is_equal_approx(Vector2.ONE)
	var timing_ok: bool = absf(landed_at - NewMark.LAND_TIMES[-1]) <= TIME_TOLERANCE
	_notes[2] = "1種類 %.2f秒・絵は %.2f倍" % [landed_at, 1.0 + most_squash]
	_checks[2] = Check.OK if timing_ok and back and most_squash > 0.1 else Check.NG
	_notes[4] = "開始表示 %.2f秒" % intro
	_checks[4] = Check.OK if absf(intro - INTRO_SECONDS) <= TIME_TOLERANCE else Check.NG


## 新しい敵が 2 種類の面: 左の敵から順に貼り、最後が大きな音に合う。
func _check_two_new() -> void:
	_start_main(TWO_NEW_STAGE)
	var marks: Array[NewMark] = _marks()
	await _wait_frames(2)
	var ok: bool = marks.size() == 2
	if ok:
		var left_first: bool = marks[0]._icon.global_position.x < marks[1]._icon.global_position.x
		ok = left_first and marks[0]._land_time == NewMark.LAND_TIMES[-2] and marks[1]._land_time == NewMark.LAND_TIMES[-1]
		_notes[2] += "・2種類 左 %.2f秒→右 %.2f秒" % [marks[0]._land_time, marks[1]._land_time]
	if not ok:
		_checks[2] = Check.NG


## ミスのやり直し: 新しい敵が残っていれば、動かずに付いている。倒してあれば付かない。
func _check_retry() -> void:
	_start_main(ONE_NEW_STAGE)
	await _wait_for(_is_playing)
	_world().player.take_hit()
	var restarted: bool = await _wait_for(func() -> bool: return _message() == STAGE_TEXT % ONE_NEW_STAGE)
	var marks: Array[NewMark] = _marks()
	var still: bool = restarted and marks.size() == 1 and not marks[0].is_processing() and not is_finite(marks[0]._time)
	await _wait_for(_is_playing)
	for enemy: Enemy in _world().get_enemies():
		if enemy.scene_file_path.contains("pink"):
			enemy.take_hit()
	_world().player.take_hit()
	var again: bool = await _wait_for(func() -> bool: return _message() == STAGE_TEXT % ONE_NEW_STAGE)
	var none: bool = again and _marks().is_empty()
	_notes[3] = "残っていれば%s・倒してあれば%s" % ["止まって付く" if still else "ちがう", "付かない" if none else "付く"]
	_checks[3] = Check.OK if still and none else Check.NG


## 一時停止の間は、動きが進まない。
func _check_pause() -> void:
	_start_main(ONE_NEW_STAGE)
	await _wait_frames(20)
	var mark: NewMark = _marks()[0]
	get_tree().paused = true
	await _wait_frames(1)
	var before: float = mark._time
	await _wait_frames(30)
	var stopped: bool = is_equal_approx(mark._time, before)
	get_tree().paused = false
	await _wait_frames(5)
	var moves: bool = mark._time > before
	_notes[4] += "・一時停止の間は%s" % ("止まる" if stopped and moves else "止まらない")
	if not (stopped and moves):
		_checks[4] = Check.NG


## 付いた印が、ほかの物と重ならないか。
func _check_place(mark: NewMark) -> void:
	var center: Vector2 = mark._icon.get_global_rect().get_center() + NewMark.OFFSET
	var seal: Rect2 = Rect2(center - NewMark.RADIUS, NewMark.RADIUS * 2.0)
	var message: Label = _main.get_node("Hud/MessageLabel") as Label
	var font: Font = message.get_theme_font(&"font")
	var font_size: int = message.get_theme_font_size(&"font_size")
	# 数字と大文字だけなので、文字の下のはしは、ベースラインと同じ。
	var text_bottom: float = (message.get_global_rect().get_center().y
			+ (font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5)
	var row: HBoxContainer = mark._icon.get_parent().get_parent() as HBoxContainer
	var hits_other: bool = false
	for item: Node in row.get_children():
		if item != mark._icon.get_parent() and seal.intersects((item as Control).get_global_rect()):
			hits_other = true
	var gap: float = seal.position.y - text_bottom
	var inside: bool = get_viewport_rect().encloses(seal)
	_notes[1] = "「STAGE」の文字の %.1f px 下・となりと%s" % [gap, "重なる" if hits_other else "重ならない"]
	_checks[1] = Check.OK if gap >= 0.0 and inside and not hits_other else Check.NG


func _start_main(stage: int) -> void:
	if _main != null:
		remove_child(_main)
		_main.queue_free()
	GameStart.mode = GameStart.Mode.STAGE_SELECT
	GameStart.course = RunRecord.Course.MAIN
	GameStart.difficulty = Difficulty.Level.NORMAL
	GameStart.stage_number = stage
	_main = MAIN_SCENE.instantiate() as Node2D
	_main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_main)


func _marks() -> Array[NewMark]:
	var marks: Array[NewMark] = []
	for node: Node in _main.get_node("Hud/StageIntro").find_children("*", "Control", true, false):
		if node is NewMark:
			marks.append(node as NewMark)
	return marks


func _world() -> World:
	return _main.get_node("World") as World


func _message() -> String:
	return (_main.get_node("Hud/MessageLabel") as Label).text


func _is_playing() -> bool:
	return _message().is_empty() and is_instance_valid(_world().player)


func _wait_frames(count: int) -> void:
	for frame: int in count:
		await get_tree().process_frame


func _wait_for(condition: Callable) -> bool:
	var waited: float = 0.0
	while not (condition.call() as bool):
		await get_tree().process_frame
		waited += get_process_delta_time()
		if waited > WAIT_TIMEOUT:
			return false
	return true


func _set_check(index: int, ok: bool) -> void:
	_checks[index] = Check.OK if ok else Check.NG


func _make_panel() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = PANEL_LAYER
	add_child(hud)
	var screen: Vector2 = get_viewport_rect().size
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.position = Vector2(0.0, screen.y - PANEL_HEIGHT)
	panel.size = Vector2(screen.x, PANEL_HEIGHT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.position = panel.position + Vector2(TEXT_MARGIN, 2.0)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, 2.0)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)
