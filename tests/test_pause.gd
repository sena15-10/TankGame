extends Node
## 一時停止の確認用（仕様書 4-1）。始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・一時停止の画面だけで: 出していないときの Esc は無視する。出すと「つづける」が選ばれている。
##   出しているときの Esc と「つづける」で resume_selected、「タイトルへ」で title_selected が出る
## ・本編（scenes/main.tscn）の中で: プレイ中に Esc を押すと全体が止まり、一時停止の画面が出る
## ・止めている間は、面が動かず、記録の時間（プレイ時間・合計時間）も進まない
## ・もう一度 Esc を押すと、画面が消えてつづきから動く。「つづける」ボタンでも同じで、時間がまた進む
## 調べ終わると、そのまま遊べる（Esc で自分でも試せる。「タイトルへ」を押すとタイトル画面に移る）。

enum Check { WAITING, OK, NG }

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const PAUSE_MENU_SCENE: PackedScene = preload("res://scenes/ui/pause_menu.tscn")
## 止めている間に、時間が進まないことを見る長さ（秒）。
const FREEZE_CHECK_SECONDS: float = 0.5
## つづけたあとに、時間がまた進むことを見る長さ（秒）。
const RESUME_CHECK_SECONDS: float = 0.3
## 開始表示が終わるのを待つ上限（秒）。開始表示は 2 秒。
const WAIT_TIMEOUT: float = 6.0
## 本編の表示（CanvasLayer の 1 番）より手前に、確認の結果を出す。
const PANEL_LAYER: int = 2
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _main: Node2D = null
var _label: RichTextLabel = null
var _menu_check: Check = Check.WAITING
var _pause_check: Check = Check.WAITING
var _freeze_check: Check = Check.WAITING
var _escape_resume_check: Check = Check.WAITING
var _button_resume_check: Check = Check.WAITING
var _note: String = "-"


func _ready() -> void:
	# 本編を止めている間も確認を続けて結果を出せるよう、このノードだけは止めない。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_make_hud()
	_menu_check = await _check_menu_alone()
	_start_main()
	await _check_pause_in_game()
	print("一時停止の確認: 画面だけ %s / Esc で止まる %s / 止めている間 %s / Esc でつづける %s"
			% [CHECK_PLAIN[_menu_check], CHECK_PLAIN[_pause_check], CHECK_PLAIN[_freeze_check],
			CHECK_PLAIN[_escape_resume_check]]
			+ " / ボタンでつづける %s（%s）" % [CHECK_PLAIN[_button_resume_check], _note])


func _exit_tree() -> void:
	# 止めたまま閉じても、次に動かすシーンが止まったままにならないようにする。
	get_tree().paused = false


func _process(_delta: float) -> void:
	_label.text = ("一時停止の確認  Esc で止める・つづける（自分でも試せる）\n"
			+ "画面だけ %s   Esc で止まる %s   止めている間 %s   Esc でつづける %s   ボタンでつづける %s（%s）") % [
			CHECK_BBCODE[_menu_check], CHECK_BBCODE[_pause_check], CHECK_BBCODE[_freeze_check],
			CHECK_BBCODE[_escape_resume_check], CHECK_BBCODE[_button_resume_check], _note]


func _make_hud() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = PANEL_LAYER
	add_child(hud)
	var screen: Vector2 = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE),
			float(Constants.STAGE_ROWS * Constants.TILE_SIZE))
	# 本編の「残機」の表示が画面の上にあるので、確認の結果は下に出す。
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


## 一時停止の画面だけを出して、Esc とボタンで正しいシグナルが出るかを見る。
## 本編を作る前に調べるので、ここで押す Esc が本編に届くことはない。
func _check_menu_alone() -> Check:
	var menu: PauseMenu = PAUSE_MENU_SCENE.instantiate() as PauseMenu
	add_child(menu)
	var counts: Dictionary[String, int] = {"resume": 0, "title": 0}
	menu.resume_selected.connect(func() -> void: counts["resume"] += 1)
	menu.title_selected.connect(func() -> void: counts["title"] += 1)
	_push_escape()
	var ignored_when_hidden: bool = counts["resume"] == 0
	menu.open()
	# grab_focus() が効くのを待ってから、選ばれているボタンを調べる。
	await get_tree().process_frame
	var resume_button: Button = menu.get_node("%ResumeButton") as Button
	var focused: bool = resume_button.has_focus()
	_push_escape()
	var escape_ok: bool = counts["resume"] == 1
	resume_button.pressed.emit()
	(menu.get_node("%TitleButton") as Button).pressed.emit()
	var buttons_ok: bool = counts["resume"] == 2 and counts["title"] == 1
	remove_child(menu)
	menu.queue_free()
	if not ignored_when_hidden:
		push_error("一時停止の画面を出していないのに、Esc で resume_selected が出た")
	if not focused:
		push_error("一時停止の画面を出したときに、「つづける」が選ばれていない")
	if not escape_ok or not buttons_ok:
		push_error("一時停止の画面のシグナルの数がちがう（つづける %d 回・タイトルへ %d 回）" % [
				counts["resume"], counts["title"]])
	return Check.OK if ignored_when_hidden and focused and escape_ok and buttons_ok else Check.NG


func _check_pause_in_game() -> void:
	if not await _wait_for(_is_playing):
		_note = "面が始まらない"
		_pause_check = Check.NG
		return
	var stats: GameStats = _main.get("_stats") as GameStats
	var menu: PauseMenu = _main.get_node("Hud/PauseMenu") as PauseMenu
	_push_escape()
	_pause_check = Check.OK if _is_paused(menu) else Check.NG
	# 止めている間は、記録の時間が進まない（本編の _process が止まっているため）。
	var play_before: float = stats.play_seconds
	var total_before: float = stats.total_seconds
	await get_tree().create_timer(FREEZE_CHECK_SECONDS).timeout
	var total_after_freeze: float = stats.total_seconds
	var frozen: bool = (_is_paused(menu) and is_equal_approx(stats.play_seconds, play_before)
			and is_equal_approx(total_after_freeze, total_before))
	_freeze_check = Check.OK if frozen else Check.NG
	_push_escape()
	_escape_resume_check = Check.OK if _is_running(menu) else Check.NG
	# 「つづける」ボタンでも戻り、記録の時間がまた進むこと。
	# 合計時間で見るのは、万一この間に自機がやられても（MISS の間）進むため。
	_push_escape()
	var paused_again: bool = _is_paused(menu)
	(menu.get_node("%ResumeButton") as Button).pressed.emit()
	var resumed: bool = _is_running(menu)
	var total_after_resume: float = stats.total_seconds
	await get_tree().create_timer(RESUME_CHECK_SECONDS).timeout
	var counting: bool = stats.total_seconds > total_after_resume
	_button_resume_check = Check.OK if paused_again and resumed and counting else Check.NG
	_note = "合計時間: 止めている間 %.2f → %.2f 秒、つづけたあと %.2f → %.2f 秒" % [
			total_before, total_after_freeze, total_after_resume, stats.total_seconds]


## Esc を1回押したことにする（キーボードから入ったときと同じ道をたどらせる）。
func _push_escape() -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	get_viewport().push_input(event)


## 本編を作り直す。
func _start_main() -> void:
	_main = MAIN_SCENE.instantiate() as Node2D
	# このノードは「いつも動く」なので、そのままだと本編も止まらなくなる。本編は止まるようにしておく。
	_main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_main)


func _get_world() -> World:
	return _main.get_node_or_null("World") as World


## 開始表示が終わって、戦車が動ける間だけ true。
func _is_playing() -> bool:
	var world: World = _get_world()
	return (world != null and world.process_mode != Node.PROCESS_MODE_DISABLED
			and (_main.get_node("Hud/MessageLabel") as Label).text.is_empty()
			and is_instance_valid(world.player))


## 全体が止まり、一時停止の画面が出ていて、面も止まっているか。
func _is_paused(menu: PauseMenu) -> bool:
	return get_tree().paused and menu.visible and not _get_world().can_process()


## 全体が動き、一時停止の画面が消えていて、面も動いているか。
func _is_running(menu: PauseMenu) -> bool:
	return not get_tree().paused and not menu.visible and _get_world().can_process()


## condition が true になるまで待つ。WAIT_TIMEOUT 秒たっても変わらなければ false。
func _wait_for(condition: Callable) -> bool:
	var waited: float = 0.0
	while not (condition.call() as bool):
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
		if waited > WAIT_TIMEOUT:
			return false
	return true
