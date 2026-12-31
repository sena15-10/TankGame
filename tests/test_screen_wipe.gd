extends Node2D
## 画面の切りかえ（積み木の壁でふさいで開く。仕様書 4-3）の確認用。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す（20 秒ほど）:
## ・長さ: ふさぐ 0.24 秒・開く 0.30 秒。入れかえは、全部ふさがったときに 1 回だけ
## ・連打: ふさいでいる間にもう一度呼んでも、入れかえは 1 回。キーは、ふさいでいる間は届かず、半分開いたら届く
## ・待ち時間: CLEAR から次の面まで 2.0 秒、MISS からやり直しまで 1.5 秒のまま（今までと同じ）
## ・タイトルへ: 一時停止から「タイトルへ」を押すと、ふさがるまで止まったままで、そのあとタイトル画面が動いている
## ・横長: 左右に帯のある窓（スマホ・PC の全画面）でも、縦長の窓でも、壁のまん中が画面のまん中に来て、帯もぜんぶふさぐ。
## 　外がわから中へ順に大きくなり、「CLEAR」の所が最後。帯のない窓では、前と同じ 26×18 マスのまま
## ・途中で消える: ふさいでいる間に、呼んだ画面が消えても、止まらずに開く
## ・選んだ画面: 難易度を選んでゲームへ移るとき、ふさがるまで、最後に選んだ画面（強化なし・あり）が出たまま（後ろのタイトルの並びが見えない）
## 調べ終わると、1 面から遊べる。[K] 敵を全部倒す ・ [M] 自機を撃破する ・ Esc →「タイトルへ」

enum Check { WAITING, OK, NG }

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const TITLE_PATH: String = "res://scenes/ui/title.tscn"
const STAGE_TEXT: String = "STAGE %d"
## 仕様書 4-3 の、ふさぐ時間と開く時間（秒）。本体の定数ではなく仕様書の値とくらべる（本体をまちがえて変えたら NG にするため）。
const SPEC_CLOSE_SECONDS: float = 0.24
const SPEC_OPEN_SECONDS: float = 0.30
const CLEAR_SECONDS: float = 2.0
const MISS_SECONDS: float = 1.5
## 時間のずれを、ここまで許す（秒。60 コマ/秒で 4 コマ分）。
const TIME_TOLERANCE: float = 0.07
const WAIT_TIMEOUT: float = 6.0
const CHECK_NAMES: Array[String] = ["長さ", "連打", "待ち時間", "タイトルへ", "途中で消える", "選んだ画面", "横長"]
## 確かめる窓の大きさと、そのときに左右・上下へ足す列と行の数（正しい値）。はじめの大きさの窓・横長のスマホ・
## PC の全画面（16:9）・縦長の窓。
const WINDOWS: Dictionary[Vector2i, Vector2i] = {
	Vector2i(1248, 864): Vector2i(0, 0),
	Vector2i(2340, 1080): Vector2i(7, 0),
	Vector2i(1920, 1080): Vector2i(3, 0),
	Vector2i(1080, 1920): Vector2i(0, 15),
}
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
## 壁を見る行（18 マスの、まん中の2行のうちの上）。
const MIDDLE_ROW: int = 8
const PANEL_LAYER: int = 2
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 80.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13

var _main: Node2D = null
var _label: RichTextLabel = null
var _auto_done: bool = false
var _checks: Array[Check] = []
var _notes: Array[String] = []
## このシーンが動き始めてからの時間（秒）と、届いた Enter の数。
var _elapsed: float = 0.0
var _enter_count: int = 0


func _ready() -> void:
	# 一時停止の間も確かめられるよう、このノードは止めない（本編は、その下で止まるようにする）。
	process_mode = Node.PROCESS_MODE_ALWAYS
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_make_panel()
	await _wait_frames(2)
	await _check_length()
	await _check_repeat()
	await _check_host_gone()
	await _check_wide()
	await _check_game_flow()
	await _check_to_title()
	var parts: PackedStringArray = []
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_PLAIN[_checks[index]], _notes[index]])
	print("画面の切りかえの確認: " + " / ".join(parts))
	_start_main()
	_auto_done = true


func _exit_tree() -> void:
	get_tree().paused = false


func _process(delta: float) -> void:
	_elapsed += delta
	var parts: PackedStringArray = []
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_BBCODE[_checks[index]], _notes[index]])
	_label.text = "切りかえの確認  %s\n%s" % [
			"[K] 敵を全部倒す ・ [M] 自機を撃破" if _auto_done else "自動で確認中", "  ".join(parts)]


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_ENTER:
		_enter_count += 1
	if not _auto_done or not _is_playing():
		return
	match key_event.physical_keycode:
		KEY_K:
			_destroy_enemies()
		KEY_M:
			_world().player.take_hit()


func _check_length() -> void:
	var swaps: Array[float] = []
	var start: float = _elapsed
	ScreenWipe.run(self, func() -> void: swaps.append(_elapsed - start))
	await _wait_for(func() -> bool: return ScreenWipe._current == null)
	var total: float = _elapsed - start
	var expected: float = SPEC_CLOSE_SECONDS + SPEC_OPEN_SECONDS
	_notes[0] = "ふさがる %.2f秒・開き終わる %.2f秒・入れかえ %d回" % [
			swaps[0] if not swaps.is_empty() else -1.0, total, swaps.size()]
	_set_check(0, swaps.size() == 1 and absf(swaps[0] - SPEC_CLOSE_SECONDS) <= TIME_TOLERANCE
			and total >= expected and total <= expected + TIME_TOLERANCE * 2.0)


func _check_repeat() -> void:
	var swaps: Array[int] = []
	var swap: Callable = func() -> void: swaps.append(_enter_count)
	_enter_count = 0
	ScreenWipe.run(self, swap)
	await _wait_frames(4)
	ScreenWipe.run(self, swap)
	_press_enter()
	await _wait_for(func() -> bool: return not swaps.is_empty())
	_press_enter()
	await _wait_frames(4)
	_press_enter()
	await _wait_frames(1)
	var while_closed: int = _enter_count
	await _wait_for(func() -> bool:
		return ScreenWipe._current == null or ScreenWipe._current._cover < ScreenWipe.INPUT_COVER)
	_press_enter()
	await _wait_frames(2)
	var after_open: int = _enter_count
	await _wait_for(func() -> bool: return ScreenWipe._current == null)
	_notes[1] = "入れかえ %d回・届いた Enter ふさいでいる間 %d / 3、半分開いてから %d / 1" % [
			swaps.size(), while_closed, after_open - while_closed]
	_set_check(1, swaps.size() == 1 and while_closed == 0 and after_open == 1)


func _check_host_gone() -> void:
	var host: Node = Node.new()
	add_child(host)
	var swaps: Array[int] = []
	ScreenWipe.run(host, func() -> void: swaps.append(1))
	await _wait_frames(3)
	host.free()
	var gone: bool = await _wait_for(func() -> bool: return ScreenWipe._current == null)
	_notes[4] = "入れかえ %d回・%s" % [swaps.size(), "開いて消えた" if gone else "ふさがったまま"]
	_set_check(4, gone and swaps.is_empty())


## 窓の形ごとに、ふさがったときに窓のすみまで壁があり、まん中が合っているか。途中は、外がわの列ほど先に大きくなるか。
func _check_wide() -> void:
	var first_size: Vector2i = get_window().size
	var problems: PackedStringArray = PackedStringArray()
	for window: Vector2i in WINDOWS:
		get_window().size = window
		await _wait_frames(2)
		ScreenWipe.run(self, func() -> void: pass)
		var wipe: ScreenWipe = ScreenWipe._current
		await _wait_for(func() -> bool: return wipe._cover >= 0.5)
		var half: Array[float] = _middle_row_scales(wipe)
		await _wait_for(func() -> bool: return wipe._state == ScreenWipe.State.COVERED)
		var full: Array[float] = _middle_row_scales(wipe)
		var extra: Vector2i = wipe._extra
		var tile: float = float(Constants.TILE_SIZE)
		var wall: Rect2 = Rect2(wipe._board.position - Vector2(extra) * tile,
				Vector2(Constants.STAGE_COLS + extra.x * 2, Constants.STAGE_ROWS + extra.y * 2) * tile)
		var view: Rect2 = get_viewport_rect()
		var covered: bool = wall.grow(0.5).encloses(view) and full.min() >= 1.0
		var centered: bool = wall.get_center().distance_to(view.get_center()) <= 0.5
		# まん中の行の左半分は、右（中）へ行くほど小さい。となりどうしのずれ（STAGGER）の分は、1つおきに見て外す。
		var middle: int = floori(half.size() * 0.5)
		var inward: bool = half[0] > half[middle - 1]
		for i: int in middle - 2:
			inward = inward and half[i] >= half[i + 2]
		if not (extra == WINDOWS[window] and covered and centered and inward):
			problems.append("%s: 足した数 %s・ふさがる %s・まん中 %s・外から中へ %s" % [window, extra, covered, centered, inward])
		await _wait_for(func() -> bool: return ScreenWipe._current == null)
	get_window().size = first_size
	await _wait_frames(2)
	_notes[6] = "、".join(problems) if not problems.is_empty() else "%d つの窓の形" % WINDOWS.size()
	_set_check(6, problems.is_empty())


## まん中の行の積み木の大きさを、左はしから順に並べたもの。
func _middle_row_scales(wipe: ScreenWipe) -> Array[float]:
	var scales: Array[float] = []
	for x: int in range(-wipe._extra.x, Constants.STAGE_COLS + wipe._extra.x):
		scales.append(wipe._block_scale(Vector2i(x, MIDDLE_ROW)))
	return scales


## 1 面をクリアして 2 面へ進み、2 面でミスしてやり直す。今までと同じ時間で進むこと。
func _check_game_flow() -> void:
	_start_main()
	await _wait_for(_is_playing)
	_destroy_enemies()
	var start: float = _elapsed
	await _wait_for(_is_message.bind(STAGE_TEXT % 2))
	var clear: float = _elapsed - start
	start = _elapsed
	await _wait_for(_is_playing)
	var intro: float = _elapsed - start
	_world().player.take_hit()
	start = _elapsed
	await _wait_for(_is_message.bind(STAGE_TEXT % 2))
	var miss: float = _elapsed - start
	_notes[2] = "CLEAR %.2f秒・開始表示 %.2f秒・MISS %.2f秒" % [clear, intro, miss]
	_set_check(2, absf(clear - CLEAR_SECONDS) <= TIME_TOLERANCE and absf(miss - MISS_SECONDS) <= TIME_TOLERANCE)


## 一時停止から「タイトルへ」。この確認用シーンまで消されないよう、切りかえる間だけ「いまのシーン」から外しておく。
func _check_to_title() -> void:
	var tree: SceneTree = get_tree()
	await _wait_for(_is_playing)
	_main.call("_pause")
	tree.current_scene = null
	(_main.get_node("Hud/PauseMenu/%TitleButton") as Button).pressed.emit()
	var kept_paused: bool = true
	while ScreenWipe._current != null and ScreenWipe._current._state == ScreenWipe.State.CLOSING:
		kept_paused = kept_paused and tree.paused
		await tree.process_frame
	var opened: bool = await _wait_for(func() -> bool: return tree.current_scene != null)
	var running: bool = not tree.paused
	_notes[3] = "ふさがるまで%s・そのあと%s" % ["止まったまま" if kept_paused else "動いた",
			"動いているタイトル画面" if opened and running else "動かない"]
	_set_check(3, kept_paused and opened and running)
	if tree.current_scene is Title:
		await _check_picker(tree.current_scene as Title)
	if tree.current_scene != null:
		tree.current_scene.queue_free()
	tree.current_scene = self


## タイトル画面で難易度と「強化なし」を選び、ふさがるまで、最後に選んだ画面が出たままかを見る。
func _check_picker(title: Title) -> void:
	await _wait_for(func() -> bool: return ScreenWipe._current == null)
	# ゲームのかわりに、もう一度タイトル画面へ移る（この確認のあと、本物の記録が動くゲームを残さないため）。
	title.game_scene_path = TITLE_PATH
	title.call("_on_players_selected", GameStart.MIN_PLAYERS)
	var button: Button = title.get_node("DifficultySelect").find_child("NormalButton", true, false) as Button
	button.pressed.emit()
	# 1人の「はじめから」では、最後に「強化なし」「強化あり」を選ぶ（仕様書 4-8）。この画面が、選び終わった画面になる。
	var picker: Control = title.get_node("PowerModeSelect") as Control
	(picker.get_node("Content/PlainButton") as Button).pressed.emit()
	var old_id: int = title.get_instance_id()
	var kept: bool = ScreenWipe._current != null
	while ScreenWipe._current != null and ScreenWipe._current._state == ScreenWipe.State.CLOSING:
		kept = kept and picker.is_visible_in_tree()
		await get_tree().process_frame
	var moved: bool = await _wait_for(func() -> bool:
		return get_tree().current_scene is Title and get_tree().current_scene.get_instance_id() != old_id)
	_notes[5] = "ふさがるまで%s・そのあと%s" % ["出たまま" if kept else "消えた",
			"切りかわった" if moved else "切りかわらない"]
	_set_check(5, kept and moved)


func _start_main() -> void:
	if _main != null:
		remove_child(_main)
		_main.queue_free()
	GameStart.mode = GameStart.Mode.STAGE_SELECT
	GameStart.course = RunRecord.Course.MAIN
	GameStart.difficulty = Difficulty.Level.NORMAL
	GameStart.stage_number = GameStart.FIRST_STAGE
	_main = MAIN_SCENE.instantiate() as Node2D
	_main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_main)


func _press_enter() -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = KEY_ENTER
		event.pressed = pressed
		Input.parse_input_event(event)
	Input.flush_buffered_events()


func _world() -> World:
	return _main.get_node("World") as World


func _destroy_enemies() -> void:
	for enemy: Enemy in _world().get_enemies():
		enemy.take_hit()


func _is_message(text: String) -> bool:
	return (_main.get_node("Hud/MessageLabel") as Label).text == text


func _is_playing() -> bool:
	return _is_message("") and is_instance_valid(_world().player)


func _wait_frames(count: int) -> void:
	for frame: int in count:
		await get_tree().process_frame


func _wait_for(condition: Callable) -> bool:
	var start: float = _elapsed
	while not (condition.call() as bool):
		await get_tree().process_frame
		if _elapsed - start > WAIT_TIMEOUT:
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
