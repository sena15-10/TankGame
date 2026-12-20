extends Node
## タッチで遊ぶときの、一時停止とリザルト（PauseMenuTouch・ResultScreenTouch）の確認用。本編（scenes/main.tscn）を
## 横長のスマホの窓（2340×1080）で中で動かし、始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・見た目: 「II」で止めると、見出しが「一時停止」。ボタンは高さ 76 以上・文字 30・すきま 22 で、「タイトルへ」の上だけ
## 　48 多くあく。「つづける」だけ黄色。幕は窓ぜんぶをおおい、濃さ 0.8。左の帯に「▶」と「つづける」。開いてすぐは押せない
## ・▶ でつづける: 左上の「▶」を押すと、画面が消えて動き出す
## ・2回押し: 「タイトルへ」の1回目は、オレンジの「もう一度押すとタイトルへ」と、下にやめると何がなくなるかを出すだけ。
## 　0.4 秒より早い2回目は数えず、そのあとの2回目でタイトルへ（title_selected）。セーブする遊び方では面の名前を出す
## ・つづきの面: 本編が渡す面の名前は、まだ1面もクリアしていない（「つづきから」が押せない）ときは空、クリアしたあとは
## 　セーブしてある面
## ・5 秒でもどる: 1回目から 5 秒たつと元にもどる（4.7 秒ではまだ）。ほかのボタン（設定）を押しても、一時停止を閉じても
## 　元にもどる
## ・設定のあと: 設定を開いている間は「▶」を隠し、閉じると少しの間は押せない
## ・部品を隠す: 一時停止とリザルトを出している間は、スティック・地雷・II を隠し、閉じたらまた出す
## ・リザルト: 並びが PC と同じ（やり直すが左）。高さ 76 以上・文字 30・間 40 以上。「やり直す（STAGE 1 から）」で黄色。
## 　「もどる」は出さない。出てから 0.8 秒は押せず、そのあと押すとやり直す
## ・メダル: お知らせの1行ずつに、メダルの絵（種類と形）が付き、字は 22。中身はゲームの画面の箱に収まる
## ・16:9: 帯の狭い窓（1920×1080）でも、▶ が見出しやボタンに重ならず、一時停止とリザルトが箱に収まる
## ・PC: マウスやキーを使ったことにすると、2つの画面の並べ方・見た目・字が、タッチにする前とまったく同じにもどる
## タッチかどうかは、画面をさわったときと同じく TouchControls.active で切りかえる。自機が操作を読んでいることは、
## この確認用シーンが毎フレーム知らせる（部品が隠れるのは、自機がいないからではなく、画面が重なったからだと確かめるため）。

enum Check { WAITING, OK, NG }

const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
## 横長のスマホ（左右の帯が広い）。
const WIDE_WINDOW: Vector2i = Vector2i(2340, 1080)
## 16:9 のスマホ（帯が狭く、▶ はゲームの画面の左上に入る）。
const NARROW_WINDOW: Vector2i = Vector2i(1920, 1080)
## 本物の記録と設定を書きかえないよう、確かめる間だけ使うファイル。
const SAVE_PATH: String = "user://test_touch_pause_result_save.cfg"
const RECORD_PATH: String = "user://test_touch_pause_result_records.cfg"
const SETTINGS_PATH: String = "user://test_touch_pause_result_settings.cfg"
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)
const MIN_BUTTON_HEIGHT: float = 76.0
const MIN_RESULT_GAP: float = 40.0
const MIN_NEWS_FONT_SIZE: int = 22
## 押せない時間が終わったと言える時間（秒）。
const AFTER_PAUSE_LOCK: float = TouchMenuKit.LOCK_SECONDS + 0.13
const AFTER_RESULT_LOCK: float = ResultScreenTouch.LOCK_SECONDS + 0.13
## リザルトが出てから、ほかの重ねる画面（0.32 秒）ならもう押せるが、リザルトではまだ押せない時間（秒）。
const MID_RESULT_LOCK: float = 0.6
## 2回押しの、早すぎる2回目と、ちょうどよい2回目までの時間（秒）。
const QUICK_SECOND_TAP: float = 0.1
const SLOW_SECOND_TAP: float = PauseMenuTouch.CONFIRM_MIN_SECONDS + 0.05
## 1回目が元にもどる前と後（秒）。長く待つので、その間だけ早送りにする。
const BEFORE_REVERT: float = PauseMenuTouch.ARMED_SECONDS - 0.3
const AFTER_REVERT: float = 0.5
const FAST_TIME_SCALE: float = 4.0
const WAIT_TIMEOUT: float = 4.0
## タッチのときにだけ足す部品（PC にもどしたら隠れていること。くらべるときは外す）。
## タッチのときだけ足す部品の、名前の始まり。
const TOUCH_PART_PREFIX: String = "Touch"
const TOUCH_PARTS: Array[String] = ["TouchBackButton", "TouchBackCaption", "TouchLockBlocker", "TouchTitleGap",
		"TouchQuitNote", "TouchMedalNews"]
const SAMPLE_STAGE_LABEL: String = "STAGE 1"
## 1面をクリアしたことにするとき、セーブに書く面。
const SAVED_STAGE: int = 3

var _label: Label = null
var _main: Node2D = null
var _pause: PauseMenu = null
var _result: ResultScreen = null
## 自機が操作を読んでいることにするか。
var _fake_player: bool = false
var _titles: int = 0
var _retries: int = 0


func _ready() -> void:
	# 止めている間も確かめ続ける。
	process_mode = Node.PROCESS_MODE_ALWAYS
	TouchControls.active = false
	get_window().size = WIDE_WINDOW
	WideFrame.install(get_tree())
	TouchControls.install(get_tree())
	TouchTexts.install(get_tree())
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 120
	add_child(layer)
	_label = Label.new()
	_label.position = LABEL_POSITION
	layer.add_child(_label)
	_main = MAIN_SCENE.instantiate() as Node2D
	# このノードは「いつも動く」なので、そのままだと本編も止まらなくなる。本編は止まるようにしておく。
	_main.process_mode = Node.PROCESS_MODE_PAUSABLE
	_main.set("save_path", SAVE_PATH)
	_main.set("record_path", RECORD_PATH)
	add_child(_main)
	await _frames(4)
	_pause = _main.get_node("Hud/PauseMenu") as PauseMenu
	_pause.settings_path = SETTINGS_PATH
	_result = _main.get_node("Hud/ResultScreen") as ResultScreen
	# タイトルへ移ると確かめられなくなるので、本編がタイトルへ移るつなぎを外して、数えるだけにする。
	for connection: Dictionary in _pause.title_selected.get_connections():
		_pause.title_selected.disconnect(connection["callable"])
	_pause.title_selected.connect(func() -> void: _titles += 1)
	_result.retry_selected.connect(func() -> void: _retries += 1)
	# PC で、メダルのお知らせつきのリザルトを一度出しておき、その並べ方を覚える（最後にくらべる）。
	_result.show_result(_sample_stats(), _sample_info())
	_result.hide()
	await _frames(2)
	var before: Array = _snapshot()
	TouchControls.active = true
	_fake_player = true
	await _frames(3)
	var look: Check = _result_of(await _check_pause_look(), "見た目")
	var resume: Check = _result_of(await _check_resume(), "▶ でつづける")
	var confirm: Check = _result_of(await _check_confirm(), "2回押し")
	var label: Check = _result_of(_check_continue_label(), "つづきの面")
	var revert: Check = _result_of(await _check_revert(), "5 秒でもどる")
	var settings: Check = _result_of(await _check_settings(), "設定のあと")
	var result: Check = _result_of(await _check_result(), "リザルト")
	var medals: Check = _result_of(await _check_medals(), "メダル")
	var hidden: Check = _result_of(await _check_controls_back(), "部品を隠す")
	var narrow: Check = _result_of(await _check_narrow(), "16:9")
	var pc: Check = _result_of(await _check_pc(before), "PC")
	_label.text = ("タッチの一時停止とリザルトの確認: 見た目 %s / ▶ でつづける %s / 2回押し %s / つづきの面 %s / "
			+ "5 秒でもどる %s / 設定のあと %s / リザルト %s / メダル %s / 部品を隠す %s / 16:9 %s / PC %s") % [
			CHECK_PLAIN[look], CHECK_PLAIN[resume], CHECK_PLAIN[confirm], CHECK_PLAIN[label], CHECK_PLAIN[revert],
			CHECK_PLAIN[settings], CHECK_PLAIN[result], CHECK_PLAIN[medals], CHECK_PLAIN[hidden], CHECK_PLAIN[narrow],
			CHECK_PLAIN[pc]]
	print(_label.text)
	for path: String in [SAVE_PATH, RECORD_PATH, SETTINGS_PATH]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _process(_delta: float) -> void:
	if _fake_player:
		TouchControls.note_player_read()


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	TouchControls.active = false
	get_tree().paused = false


## 「II」で止めて、一時停止の画面の見た目と、部品が隠れることを見る。
func _check_pause_look() -> bool:
	var shown_before: bool = _view().visible
	await _open_pause()
	var opened: bool = get_tree().paused and _pause.visible
	var locked: bool = _pause_kit().is_locked()
	var heading: bool = (_pause.get_node("Content/HeadingLabel") as Label).text == "一時停止"
	var buttons: Array[Button] = _pause_buttons()
	var big: bool = (_pause.get_node("Content/Buttons") as BoxContainer).get_theme_constant("separation") \
			== PauseMenuTouch.SEPARATION
	for button: Button in buttons:
		big = big and button.size.y >= MIN_BUTTON_HEIGHT \
				and button.get_theme_font_size("font_size") == PauseMenuTouch.FONT_SIZE
	var gap: float = buttons[2].position.y - buttons[1].position.y - buttons[1].size.y
	var spaced: bool = absf(gap - (PauseMenuTouch.SEPARATION + PauseMenuTouch.TITLE_EXTRA_GAP)) < 1.0
	var primary: bool = _bg(buttons[0]) == TouchMenuLook.PRIMARY_COLOR and _bg(buttons[1]) != TouchMenuLook.PRIMARY_COLOR \
			and _bg(buttons[2]) != TouchMenuLook.PRIMARY_COLOR
	var dimmer: ColorRect = _pause.get_node("Dimmer") as ColorRect
	var dim: bool = _covers_window(dimmer) and absf(dimmer.color.a - PauseMenuTouch.DIM_ALPHA) < 0.001
	var back: Button = _pause.get_node("TouchBackButton") as Button
	var caption: Label = _pause.get_node("TouchBackCaption") as Label
	var in_band: bool = back.position.x + back.size.x <= 0.0 and back.position.x >= -_band()
	var back_ok: bool = back.visible and back.text == PauseMenuTouch.RESUME_TEXT and caption.visible \
			and caption.text == PauseMenuTouch.RESUME_CAPTION and in_band
	var hint_hidden: bool = not (_pause.get_node("Content/HintLabel") as CanvasItem).visible
	var covered: bool = shown_before and not _view().visible and not TouchControls._covers.is_empty()
	var ok: bool = opened and locked and heading and big and spaced and primary and dim and back_ok and hint_hidden \
			and covered
	if not ok:
		print("  見た目: 止まる %s・押せない %s・見出し %s・大きさ %s・すきま %s（%.1f）・黄色 %s・幕 %s・▶ %s・説明を隠す %s・部品を隠す %s"
				% [opened, locked, heading, big, spaced, gap, primary, dim, back_ok, hint_hidden, covered])
	return ok


## 開いてすぐの「▶」は効かず、少したってから押すとつづける。つづけると部品がまた出る。
func _check_resume() -> bool:
	await _tap(_pause.get_node("TouchBackButton") as Control)
	var blocked: bool = _pause.visible and get_tree().paused
	await _wait(AFTER_PAUSE_LOCK)
	await _tap(_pause.get_node("TouchBackButton") as Control)
	var resumed: bool = not _pause.visible and not get_tree().paused
	await _frames(3)
	var shown_again: bool = _view().visible and TouchControls._covers.is_empty()
	if not (blocked and resumed and shown_again):
		print("  ▶ でつづける: すぐは効かない %s・つづける %s・部品がまた出る %s" % [blocked, resumed, shown_again])
	return blocked and resumed and shown_again


## 「タイトルへ」の2回押し。セーブしない遊び方（確認用）と、セーブする遊び方の、下のひとことも見る。
func _check_confirm() -> bool:
	await _open_pause()
	await _wait(AFTER_PAUSE_LOCK)
	var title_button: Button = _pause_buttons()[2]
	var note: Label = _pause.get_node("Content/Buttons/TouchQuitNote") as Label
	var place: Vector2 = title_button.global_position
	await _tap(title_button)
	var armed: bool = _titles == 0 and _touch_part().is_armed() and title_button.text == PauseMenuTouch.ARMED_TEXT \
			and _bg(title_button) == PauseMenuTouch.ARMED_COLOR and note.visible \
			and note.text == PauseMenuTouch.NOTE_NO_SAVE and title_button.global_position == place
	await _wait(QUICK_SECOND_TAP)
	await _tap(title_button)
	var quick_ignored: bool = _titles == 0 and _touch_part().is_armed()
	await _wait(SLOW_SECOND_TAP)
	await _tap(title_button)
	var confirmed: bool = _titles == 1 and not _touch_part().is_armed() and title_button.text == "タイトルへ" \
			and note.text.is_empty()
	# セーブする遊び方では、「つづきから」で始まる面を出す。
	_pause.continue_label = SAMPLE_STAGE_LABEL
	await _wait(AFTER_PAUSE_LOCK)
	await _tap(title_button)
	var save_note: bool = note.text == PauseMenuTouch.NOTE_CONTINUE % SAMPLE_STAGE_LABEL
	_touch_part().disarm()
	_pause.continue_label = ""
	if not (armed and quick_ignored and confirmed and save_note):
		print("  2回押し: 1回目は構えるだけ %s・早い2回目は数えない %s・遅い2回目でタイトルへ %s（%d 回）・面の名前 %s（%s）"
				% [armed, quick_ignored, confirmed, _titles, save_note, note.text])
	return armed and quick_ignored and confirmed and save_note


## 本編が「タイトルへ」の下に渡す面の名前。セーブする遊び方でも、まだ1面もクリアしていなければ空（タイトルの
## 「つづきから」は押せないので）。クリアしてあれば、セーブしてある面。
func _check_continue_label() -> bool:
	var saved_mode: GameStart.Mode = GameStart.mode
	var saved_course: RunRecord.Course = GameStart.course
	GameStart.mode = GameStart.Mode.NEW_GAME
	GameStart.course = RunRecord.Course.MAIN
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	var fresh: String = _main.call("_continue_label")
	var save: SaveData = SaveData.new(SAVE_PATH)
	save.reached_stage = SAVED_STAGE
	save.write()
	var cleared: String = _main.call("_continue_label")
	GameStart.mode = saved_mode
	GameStart.course = saved_course
	var expected: String = CourseStages.label(RunRecord.Course.MAIN, SAVED_STAGE)
	var ok: bool = fresh.is_empty() and cleared == expected
	if not ok:
		print("  つづきの面: まだクリアしていない「%s」・クリアしたあと「%s」（「%s」のはず）" % [fresh, cleared, expected])
	return ok


## 1回目から 5 秒で元にもどる（長く待つので早送りにする）。ほかのボタンでも元にもどる。
func _check_revert() -> bool:
	var title_button: Button = _pause_buttons()[2]
	await _wait(SLOW_SECOND_TAP)
	await _tap(title_button)
	Engine.time_scale = FAST_TIME_SCALE
	await _wait(BEFORE_REVERT)
	var still: bool = _touch_part().is_armed()
	await _wait(AFTER_REVERT)
	Engine.time_scale = 1.0
	var reverted: bool = not _touch_part().is_armed() and title_button.text == "タイトルへ" \
			and not title_button.has_theme_stylebox_override("normal")
	await _tap(title_button)
	var armed_again: bool = _touch_part().is_armed()
	await _tap(_pause_buttons()[1])
	var by_other: bool = armed_again and not _touch_part().is_armed() and _titles == 1
	if not (still and reverted and by_other):
		print("  5 秒でもどる: 4.7 秒ではまだ %s・5 秒でもどる %s・ほかのボタンでもどる %s" % [still, reverted, by_other])
	return still and reverted and by_other


## 設定を開いている間は「▶」を隠し、閉じたら少しの間は押せない。構えたまま「▶」で閉じても、次に止めたときは元にもどっている。
func _check_settings() -> bool:
	var settings: SettingsScreen = _pause.get_node("SettingsScreen") as SettingsScreen
	await _frames(2)
	var back: CanvasItem = _pause.get_node("TouchBackButton") as CanvasItem
	var hidden_while_open: bool = settings.visible and not back.visible
	settings.close()
	await _frames(2)
	var locked: bool = _pause_kit().is_locked() and back.visible
	await _wait(AFTER_PAUSE_LOCK)
	await _tap(_pause_buttons()[0])
	var resumed: bool = not _pause.visible and not get_tree().paused
	await _open_pause()
	await _wait(AFTER_PAUSE_LOCK)
	var title_button: Button = _pause_buttons()[2]
	await _tap(title_button)
	var armed: bool = _touch_part().is_armed()
	await _tap(_pause.get_node("TouchBackButton") as Control)
	await _open_pause()
	var disarmed: bool = armed and not _touch_part().is_armed() and title_button.text == "タイトルへ" and _titles == 1
	await _wait(AFTER_PAUSE_LOCK)
	await _tap(_pause_buttons()[0])
	resumed = resumed and not _pause.visible and not get_tree().paused
	if not (hidden_while_open and locked and resumed and disarmed):
		print("  設定のあと: 開いている間は ▶ を隠す %s・閉じたら押せない %s・つづける %s・閉じると構えを外す %s"
				% [hidden_while_open, locked, resumed, disarmed])
	return hidden_while_open and locked and resumed and disarmed


## 本編のリザルト。並び・大きさ・「やり直す」の字と色・もどるなし・押せない時間・部品を隠す。
func _check_result() -> bool:
	await _frames(3)
	var shown_before: bool = _view().visible
	_main.call("_show_result")
	# 出してから MID_RESULT_LOCK 秒たったときを知らせる（そのときも、まだ押せないこと）。
	var mid_lock: SceneTreeTimer = get_tree().create_timer(MID_RESULT_LOCK)
	await _frames(2)
	var covered: bool = shown_before and not _view().visible and not TouchControls._covers.is_empty()
	var locked: bool = _result_kit().is_locked() and (_result.get_node("Content") as CanvasItem).modulate.a < 1.0
	var retry: Button = _result.get_node("%RetryButton") as Button
	var title: Button = _result.get_node("%TitleButton") as Button
	await _tap(retry)
	await mid_lock.timeout
	var still_locked: bool = _result_kit().is_locked()
	await _tap(retry)
	var blocked: bool = _retries == 0 and _result.visible and still_locked
	var order: bool = retry.get_index() < title.get_index() and retry.global_position.x < title.global_position.x
	var big: bool = true
	for button: Button in [retry, title] as Array[Button]:
		big = big and button.size.y >= MIN_BUTTON_HEIGHT \
				and button.get_theme_font_size("font_size") == ResultScreenTouch.FONT_SIZE
	var gap: float = title.position.x - retry.position.x - retry.size.x
	var label: bool = retry.text == "やり直す（%s から）" % SAMPLE_STAGE_LABEL
	var primary: bool = _bg(retry) == TouchMenuLook.PRIMARY_COLOR and _bg(title) != TouchMenuLook.PRIMARY_COLOR
	var no_back: bool = not (_result.get_node("TouchBackButton") as CanvasItem).visible \
			and not (_result.get_node("TouchBackCaption") as CanvasItem).visible
	var dim: bool = _covers_window(_result.get_node("Dimmer") as Control)
	var ok: bool = covered and locked and blocked and order and big and gap >= MIN_RESULT_GAP and label and primary \
			and no_back and dim
	if not ok:
		print("  リザルト: 部品を隠す %s・押せない %s・押しても効かない %s・並び %s・大きさ %s・間 %.1f・字 %s（%s）・黄色 %s・もどるなし %s・幕 %s"
				% [covered, locked, blocked, order, big, gap, label, retry.text, primary, no_back, dim])
	return ok


## メダルのお知らせの行に、メダルの絵が付く。字は 22 以上。中身はゲームの画面の箱に収まる。
func _check_medals() -> bool:
	_result.show_result(_sample_stats(), _sample_info(), "", SAMPLE_STAGE_LABEL)
	await _frames(3)
	var box: Control = _result.get_node("Content/TouchMedalNews") as Control
	var note: Label = _result.get_node("%RunNoteLabel") as Label
	var expected: Array = [[[Medals.Kind.BRONZE, Medals.Kind.SILVER], false], [[Medals.Kind.EXTRA_PLATINUM], true]]
	var rows_ok: bool = box.visible and box.get_child_count() == expected.size()
	for i: int in mini(box.get_child_count(), expected.size()):
		var row: Node = box.get_child(i)
		var icons: ResultScreenTouch.NewsMedals = row.get_child(0) as ResultScreenTouch.NewsMedals
		var text: Label = row.get_child(row.get_child_count() - 1) as Label
		rows_ok = rows_ok and icons != null and icons.kinds == _kinds(expected[i][0]) and icons.show_extra == expected[i][1] \
				and icons.size.x > 0.0 and text != null and text.get_theme_font_size("font_size") >= MIN_NEWS_FONT_SIZE
	var note_ok: bool = note.visible and note.text == ResultScreen.NEW_RECORD_TEXT
	var content: Control = _result.get_node("Content") as Control
	var inside: bool = _inside_box(content)
	if not (rows_ok and note_ok and inside):
		print("  メダル: 絵つきの行 %s・記録更新の行 %s（%s）・箱に収まる %s（%s）" % [rows_ok, note_ok, note.text, inside,
				Rect2(content.position, content.size)])
	return rows_ok and note_ok and inside


## 押せない時間のあとで「やり直す」を押すと、やり直して、部品がまた出る。
func _check_controls_back() -> bool:
	await _wait(AFTER_RESULT_LOCK)
	await _tap(_result.get_node("%RetryButton") as Control)
	var retried: bool = _retries == 1
	var closed: bool = await _wait_for(func() -> bool: return not _result.visible)
	await _frames(3)
	var shown_again: bool = _view().visible and TouchControls._covers.is_empty()
	if not (retried and closed and shown_again):
		print("  部品を隠す: やり直す %s・リザルトが消える %s・部品がまた出る %s" % [retried, closed, shown_again])
	return retried and closed and shown_again


## 16:9 の窓では、▶ と「つづける」が、見出しの字やボタンに重ならず、一時停止とリザルトの中身が箱に収まる。
func _check_narrow() -> bool:
	get_window().size = NARROW_WINDOW
	await _frames(3)
	await _open_pause()
	var back: Control = _pause.get_node("TouchBackButton") as Control
	var caption: Control = _pause.get_node("TouchBackCaption") as Control
	var back_rect: Rect2 = back.get_global_rect().merge(caption.get_global_rect())
	var heading: Label = _pause.get_node("Content/HeadingLabel") as Label
	var text_width: float = heading.get_theme_font("font").get_string_size(heading.text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			heading.get_theme_font_size("font_size")).x
	var heading_rect: Rect2 = Rect2(heading.global_position + Vector2((heading.size.x - text_width) * 0.5, 0.0),
			Vector2(text_width, heading.size.y))
	var clear: bool = back.visible and not back_rect.intersects(heading_rect)
	for button: Button in _pause_buttons():
		clear = clear and not back_rect.intersects(button.get_global_rect())
	var in_box: bool = back_rect.position.x >= 0.0 and _inside_box(_pause.get_node("Content") as Control)
	await _wait(AFTER_PAUSE_LOCK)
	await _tap(back)
	var resumed: bool = not _pause.visible
	_result.show_result(_sample_stats(), _sample_info(), "", SAMPLE_STAGE_LABEL)
	await _frames(3)
	var result_in_box: bool = _inside_box(_result.get_node("Content") as Control)
	_result.hide()
	get_window().size = WIDE_WINDOW
	await _frames(3)
	var ok: bool = clear and in_box and resumed and result_in_box
	if not ok:
		print("  16:9: ▶ が重ならない %s・一時停止が箱に収まる %s・つづける %s・リザルトが箱に収まる %s"
				% [clear, in_box, resumed, result_in_box])
	return ok


## 中身が、ゲームの画面の箱（832×576）に収まっているか。
static func _inside_box(content: Control) -> bool:
	return Rect2(Vector2.ZERO, WideFrame.GAME_SIZE).grow(0.5).encloses(Rect2(content.position, content.size))


## マウスを使ったことにすると、2つの画面が、タッチにする前とまったく同じにもどる。足した部品は隠れる。
func _check_pc(before: Array) -> bool:
	_fake_player = false
	TouchControls.active = false
	await _frames(3)
	var after: Array = _snapshot()
	var same: bool = after == before
	var parts_hidden: bool = true
	for host: Control in [_pause, _result] as Array[Control]:
		for node: Node in host.find_children("*", "Control", true, false):
			if String(node.name) in TOUCH_PARTS:
				parts_hidden = parts_hidden and not (node as CanvasItem).visible
	# PC では「タイトルへ」は1回で決まる。
	(_pause.get_node("%TitleButton") as Button).pressed.emit()
	var one_press: bool = _titles == 2
	if not (same and parts_hidden and one_press):
		print("  PC: 元と同じ %s・足した部品を隠す %s・タイトルへは1回 %s" % [same, parts_hidden, one_press])
		if not same:
			for i: int in mini(before.size(), after.size()):
				if before[i] != after[i]:
					print("    前: %s\n    後: %s" % [before[i], after[i]])
	return same and parts_hidden and one_press


## 2つの画面の並べ方・見た目・字を、あとでくらべられる形で書き出す（タッチのときだけ足す部品は外す）。
## 設定の画面の字は、開くたびに今の音量などを入れなおすので、くらべない。
func _snapshot() -> Array:
	var values: Array = []
	for host: Control in [_pause, _result] as Array[Control]:
		var dimmer: ColorRect = host.get_node("Dimmer") as ColorRect
		values.append([host.name, host.theme, dimmer.color, dimmer.offset_left, dimmer.offset_top, dimmer.offset_right,
				dimmer.offset_bottom, (host.get_node("Content") as CanvasItem).modulate])
		var settings: Node = host.get_node_or_null("SettingsScreen")
		for node: Node in host.find_children("*", "Control", true, false):
			if _is_touch_part(node, host):
				continue
			var control: Control = node as Control
			var row: Array = [host.get_path_to(control), control.visible, control.custom_minimum_size,
					control.has_theme_font_size_override("font_size"), control.get_theme_font_size("font_size"),
					control.get_theme_constant("separation"), control.has_theme_stylebox_override("normal"),
					control.has_theme_stylebox_override("hover")]
			var in_settings: bool = settings != null and (control == settings or settings.is_ancestor_of(control))
			if not in_settings and (control is Label or control is Button):
				row.append(control.get("text"))
			if control is GridContainer:
				row.append((control as GridContainer).columns)
			values.append(row)
	return values


func _is_touch_part(node: Node, host: Node) -> bool:
	var current: Node = node
	while current != null and current != host:
		# 中の設定の画面がタッチのときに足す部品（名前が Touch で始まる）も、くらべる中身から外す。
		if String(current.name) in TOUCH_PARTS or String(current.name).begins_with(TOUCH_PART_PREFIX):
			return true
		current = current.get_parent()
	return false


## 「II」を押して止める（タッチの部品が、キーの Esc と同じ知らせを出す）。
func _open_pause() -> void:
	await _tap_at(_view().pause_center())
	await _frames(2)


func _pause_buttons() -> Array[Button]:
	return [_pause.get_node("%ResumeButton"), _pause.get_node("%SettingsButton"),
			_pause.get_node("%TitleButton")] as Array[Button]


func _touch_part() -> PauseMenuTouch:
	return _pause.get_node("PauseMenuTouch") as PauseMenuTouch


func _pause_kit() -> TouchMenuKit:
	return _touch_part().kit


func _result_kit() -> TouchMenuKit:
	return (_result.get_node("ResultScreenTouch") as ResultScreenTouch).kit


func _view() -> TouchControlsView:
	return get_tree().root.get_node("TouchControls/View") as TouchControlsView


## 左の帯の幅（ゲームの画面の座標で、0 より左が帯）。
func _band() -> float:
	return WideFrame.game_rect(get_viewport()).position.x


## ボタンのふだんの地の色。
static func _bg(button: Button) -> Color:
	var style: StyleBoxFlat = button.get_theme_stylebox("normal") as StyleBoxFlat
	return style.bg_color if style != null else Color.TRANSPARENT


func _covers_window(control: Control) -> bool:
	var rect: Rect2 = Rect2(control.get_global_transform_with_canvas().origin, control.size).grow(0.5)
	return rect.encloses(Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size))


func _sample_stats() -> GameStats:
	var stats: GameStats = GameStats.new()
	stats.reached_stage = 31
	stats.enemies_destroyed = 120
	stats.misses = 4
	stats.play_seconds = 1500.0
	stats.total_seconds = 1700.0
	return stats


## 記録更新と、メダルのお知らせ2行（本編のメダル2つを獲得・エクストラの勲章の昇格）。
func _sample_info() -> ResultScreen.RunInfo:
	var info: ResultScreen.RunInfo = ResultScreen.RunInfo.new()
	info.counted = true
	info.title_name = RunTitles.name_for(30, false)
	info.new_record = true
	info.medal_news = Medals.news_lines(_kinds([Medals.Kind.BRONZE, Medals.Kind.SILVER]), Difficulty.Level.NORMAL, {})
	var upgraded: Dictionary[Medals.Kind, Difficulty.Level] = {Medals.Kind.EXTRA_PLATINUM: Difficulty.Level.EASY}
	info.medal_news.append_array(Medals.news_lines(_kinds([Medals.Kind.EXTRA_PLATINUM]), Difficulty.Level.NORMAL,
			upgraded))
	return info


static func _kinds(values: Array) -> Array[Medals.Kind]:
	var kinds: Array[Medals.Kind] = []
	kinds.assign(values)
	return kinds


## control のまん中を、指で押して離す。
func _tap(control: Control) -> void:
	await _tap_at(control.get_global_transform_with_canvas() * (control.size * 0.5))


## 画面（ゲームの座標）の at を、指で押して離す（窓の位置で知らせる。Godot がマウスのふりの知らせも作る）。
func _tap_at(at: Vector2) -> void:
	for pressed: bool in [true, false]:
		var touch: InputEventScreenTouch = InputEventScreenTouch.new()
		touch.position = get_tree().root.get_final_transform() * at
		touch.pressed = pressed
		Input.parse_input_event(touch)
		await _frames(2)


func _wait_for(condition: Callable) -> bool:
	var waited: float = 0.0
	while not condition.call():
		if waited >= WAIT_TIMEOUT:
			return false
		await get_tree().process_frame
		waited += get_process_delta_time()
	return true


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _result_of(ok: bool, label: String) -> Check:
	if not ok:
		print("  %s: NG" % label)
	return Check.OK if ok else Check.NG
