extends Node
## スマホのアプリならではの動きの確認用。始まるとすぐ、次のことを自動で調べて OK / NG を出す（数秒）:
## ・離れる: 戦っている間にアプリを離れると、一時停止の画面が出て、そこまでの通しの記録も残る。止まっているときに
##   離れても、画面はそのまま。もどって先へ進めば、先の面の記録になり、「記録更新」と、離れたときにもらったメダルも知らせる
## ・戻る: Android の「戻る」で、一時停止 → つづける。一時停止の「設定」では、設定だけを閉じる
## ・穴（広い帯・狭い帯）: カメラの穴が左・右のどちらにあっても、「II」・スティック・地雷ボタンは穴にかからない
## ・戻る（重ねた画面）: タイトルの「≡ メニュー」・Wi-Fi の部屋・人数の画面も、「戻る」で1つずつもどる。タイトルだけに
##   なったら何も起きない
## ・戻る（窓）: ステージメイクの窓（保存・読み込む・全部消すなど）と「メニュー」も、「戻る」で、それだけが閉じる
## ・もどる・≡: 重ねる画面の「もどる」と、タイトルの「≡」も穴にかからず、穴の側が変わったら置き直す
## 本物の記録・セーブ・設定は使わない。確認用のファイルは、終わったら消す。

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
const STAGE_MAKER_WINDOWS: Array[String] = [
	"NameDialog", "LoadDialog", "DiscardDialog", "BorrowDialog", "ClearDialog", "BackDialog",
]
const RECORD_PATH: String = "user://test_phone_app_records.cfg"
const SAVE_PATH: String = "user://test_phone_app_save.cfg"
const SETTINGS_PATH: String = "user://test_phone_app_settings.cfg"
const WIDE_WINDOW: Vector2i = Vector2i(2400, 1080)
const NARROW_WINDOW: Vector2i = Vector2i(1248, 864)
## まねをするカメラの穴の幅（窓の px）。
const HOLE_WIDTH: float = 130.0
const LEVEL: Difficulty.Level = Difficulty.Level.NORMAL
const BRONZE_STAGE: int = 21
const SILVER_STAGE: int = 31
const WAIT_TIMEOUT: float = 8.0
const LABEL_LAYER: int = 120

var _main: Node2D = null
var _pause: PauseMenu = null
var _notes: Array[String] = []


func _ready() -> void:
	# 止めている間も確かめ続ける。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_remove_files()
	get_window().size = WIDE_WINDOW
	WideFrame.install(get_tree())
	TouchControls.install(get_tree())
	TouchTexts.install(get_tree())
	GameStart.mode = GameStart.Mode.NEW_GAME
	GameStart.stage_number = GameStart.FIRST_STAGE
	GameStart.difficulty = LEVEL
	GameStart.course = RunRecord.Course.MAIN
	_main = MAIN_SCENE.instantiate() as Node2D
	_main.process_mode = Node.PROCESS_MODE_PAUSABLE
	_main.set("save_path", SAVE_PATH)
	_main.set("record_path", RECORD_PATH)
	add_child(_main)
	_pause = _main.get_node("Hud/PauseMenu") as PauseMenu
	_pause.settings_path = SETTINGS_PATH
	var results: Array[String] = []
	results.append("離れる " + _word(await _check_leave()))
	results.append("戻る " + _word(await _check_back()))
	results.append("穴（広い帯） " + _word(await _check_holes(WIDE_WINDOW)))
	results.append("穴（狭い帯） " + _word(await _check_holes(NARROW_WINDOW)))
	results.append("もどる・≡ " + _word(await _check_menus()))
	results.append("戻る（重ねた画面） " + _word(await _check_back_on_title()))
	results.append("戻る（窓） " + _word(await _check_back_on_windows()))
	WideFrame.test_safe_area = Rect2()
	TouchControls.active = false
	get_tree().paused = false
	GameStart.mode = GameStart.Mode.TRIAL
	_remove_files()
	var text: String = "スマホのアプリの確認: " + " / ".join(results)
	print(text)
	for note: String in _notes:
		print("  NG: " + note)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = LABEL_LAYER
	var label: Label = Label.new()
	label.text = text
	layer.add_child(label)
	add_child(layer)


func _check_leave() -> bool:
	var ok: bool = _expect(await _wait_for(_is_playing), "面が始まる")
	_leave_app()
	ok = _expect(get_tree().paused and _pause.visible, "離れたら一時停止") and ok
	ok = _expect(_saved_stage() == 1, "離れたら記録が残る") and ok
	# 設定を開いたまま離れても、設定は開いたまま。
	(_pause.get_node("%SettingsButton") as Button).pressed.emit()
	_leave_app()
	ok = _expect((_pause.get_node("SettingsScreen") as Control).visible, "設定が開いたまま") and ok
	(_pause.get_node("SettingsScreen") as Control).hide()
	_pause.resume_selected.emit()
	ok = _expect(not get_tree().paused and not _pause.visible, "つづけられる") and ok
	# 21 面（銅メダル）で離れ、31 面（銀メダル）で終わったことにする。
	var stats: GameStats = _main.get("_stats") as GameStats
	stats.reached_stage = BRONZE_STAGE
	_leave_app()
	ok = _expect(_saved_stage() == BRONZE_STAGE, "先の面で離れたら書きかわる") and ok
	_pause.resume_selected.emit()
	stats.reached_stage = SILVER_STAGE
	_leave_app()
	_pause.resume_selected.emit()
	var info: ResultScreen.RunInfo = _main.call("_record_run") as ResultScreen.RunInfo
	ok = _expect(_saved_stage() == SILVER_STAGE and info.counted, "終わったときの記録") and ok
	ok = _expect(info.new_record and info.medal_news.size() == 2, "お知らせ %s" % [info.medal_news]) and ok
	# 記録し終わったあとに離れても、もう一度記録には入れない。
	_leave_app()
	_pause.resume_selected.emit()
	ok = _expect(not (_main.get("_counts_as_run") as bool), "終わったあとは記録しない") and ok
	return ok


func _check_back() -> bool:
	await _frames(3)
	var settings: Control = _pause.get_node("SettingsScreen") as Control
	await _press_back()
	var ok: bool = _expect(get_tree().paused and _pause.visible, "戻るで一時停止")
	(_pause.get_node("%SettingsButton") as Button).pressed.emit()
	await _press_back()
	ok = _expect(not settings.visible and _pause.visible and get_tree().paused, "戻るで設定だけ閉じる") and ok
	await _press_back()
	return _expect(not get_tree().paused and not _pause.visible, "戻るでつづける") and ok


func _check_holes(window: Vector2i) -> bool:
	get_window().size = window
	TouchControls.active = true
	await _frames(3)
	var view: TouchControlsView = get_tree().root.get_node("TouchControls/View") as TouchControlsView
	var ok: bool = true
	for on_left: bool in [true, false]:
		_set_hole(on_left)
		var safe: Rect2 = WideFrame.safe_rect(get_viewport())
		var side: String = "%s・穴が%s" % [window, "左" if on_left else "右"]
		ok = _expect(_circle_inside(safe, view.pause_center(), TouchControlsView.PAUSE_BUTTON_RADIUS), "II " + side) and ok
		ok = _expect(_circle_inside(safe, view.mine_center(), TouchControlsView.MINE_BUTTON_RADIUS), "地雷 " + side) and ok
		var stick: Vector2 = view.stick_idle_center()
		ok = _expect(_circle_inside(safe, stick, TouchControlsView.STICK_RADIUS), "スティック " + side) and ok
		ok = _expect(view.stick_area().has_point(stick), "スティックの真ん中をさわれる " + side) and ok
	return ok


func _check_menus() -> bool:
	get_window().size = WIDE_WINDOW
	_set_hole(true)
	_main.call("_pause")
	TouchControls.active = true
	await _frames(3)
	var ok: bool = _expect(_inside(_pause.get_node("TouchBackButton") as Control), "一時停止の左上")
	_pause.resume_selected.emit()
	remove_child(_main)
	_main.queue_free()
	var title: Title = TITLE_SCENE.instantiate() as Title
	title.game_scene_path = ""
	title.save_path = SAVE_PATH
	title.record_path = RECORD_PATH
	title.settings_path = SETTINGS_PATH
	add_child(title)
	WideFrame.fit(title)
	# 狭い帯では ≡ はゲームの画面の左上に出る。穴を左右で入れかえて、置き直すかも見る。
	for window: Vector2i in [WIDE_WINDOW, NARROW_WINDOW] as Array[Vector2i]:
		get_window().size = window
		for on_left: bool in [false, true]:
			_set_hole(on_left)
			await _frames(3)
			var menu: Control = title.get_node("TouchMenuButton") as Control
			ok = _expect(_inside(menu), "≡ %s %s %s" % [window, on_left, menu.get_global_rect()]) and ok
	return ok


## _check_menus で出したタイトルのまま、重ねた画面を開いて、「戻る」で1つずつもどる。
func _check_back_on_title() -> bool:
	var title: Title = get_node("Title") as Title
	var drawer: Control = title.get_node("TitleTouchMenu") as Control
	(title.get_node("TouchMenuButton") as Button).pressed.emit()
	await _frames(2)
	var ok: bool = _expect(drawer.visible, "≡ が開く")
	await _press_back()
	ok = _expect(not drawer.visible, "戻るで ≡ を閉じる") and ok
	title._start_button.pressed.emit()
	var select: PlayerSelect = title._player_select
	select._wifi_button.pressed.emit()
	var lobby: WifiLobby = title._wifi.lobby
	lobby._show_page(WifiLobby.Page.SEARCH)
	await _press_back()
	ok = _expect(lobby.visible and lobby.page == WifiLobby.Page.CHOOSE, "戻るで、部屋の画面のはじめのページへ") and ok
	await _press_back()
	ok = _expect(not lobby.visible and select.visible, "戻るで人数の画面へ") and ok
	await _press_back()
	ok = _expect(not select.visible, "戻るでタイトルへ") and ok
	await _press_back()
	ok = _expect(not drawer.visible and not select.visible and not lobby.visible and TouchControls.active,
			"タイトルでは何も起きない") and ok
	remove_child(title)
	title.queue_free()
	return ok


func _check_back_on_windows() -> bool:
	var maker: StageMaker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	maker.title_scene_path = ""
	maker.save_path = SAVE_PATH
	add_child(maker)
	await _frames(3)
	var windows: Array[Window] = [(maker.get_node("%FileMenu") as MenuButton).get_popup()]
	for window_name: String in STAGE_MAKER_WINDOWS:
		windows.append(maker.find_child(window_name, true, false) as Window)
	var ok: bool = true
	for window: Window in windows:
		if window == windows[0]:
			(maker.get_node("%FileMenu") as MenuButton).show_popup()
		else:
			window.popup_centered()
		await _frames(3)
		var opened: bool = window.visible
		await _press_back()
		var left: Array[Window] = windows.filter(func(other: Window) -> bool: return other.visible)
		ok = _expect(opened and left.is_empty(), "%s: 開く %s・戻るのあとに残る窓 %s" % [window.name, opened, left]) and ok
	remove_child(maker)
	maker.queue_free()
	return ok


## 窓の左か右に、縦いっぱいのカメラの穴の帯があることにする。
func _set_hole(on_left: bool) -> void:
	var window: Vector2 = Vector2(get_window().size)
	WideFrame.test_safe_area = Rect2(HOLE_WIDTH if on_left else 0.0, 0.0, window.x - HOLE_WIDTH, window.y)


func _inside(control: Control) -> bool:
	return WideFrame.safe_rect(get_viewport()).encloses(control.get_global_rect())


func _circle_inside(area: Rect2, center: Vector2, radius: float) -> bool:
	return area.encloses(Rect2(center - Vector2.ONE * radius, Vector2.ONE * radius * 2.0))


## Android がアプリを離れたときに送る知らせだけを送る。
func _leave_app() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_APPLICATION_PAUSED)


## Android の「戻る」が押されたときの知らせだけを送る。
func _press_back() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(3)


func _saved_stage() -> int:
	var record: RunRecord = RunRecord.new(RunRecord.Course.MAIN, RECORD_PATH)
	record.read()
	return record.reached_stages[LEVEL]


func _is_playing() -> bool:
	var world: World = _main.get_node_or_null("World") as World
	return world != null and world.process_mode != Node.PROCESS_MODE_DISABLED


func _expect(ok: bool, note: String) -> bool:
	if not ok:
		_notes.append(note)
	return ok


func _word(ok: bool) -> String:
	return "OK" if ok else "NG"


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _wait_for(condition: Callable) -> bool:
	var waited: float = 0.0
	while not (condition.call() as bool):
		await get_tree().process_frame
		waited += get_process_delta_time()
		if waited > WAIT_TIMEOUT:
			return false
	return true


func _remove_files() -> void:
	for path: String in [RECORD_PATH, SAVE_PATH, SETTINGS_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
