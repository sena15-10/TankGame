extends Node
## 音量の設定の確認用（仕様書 F-17）のうち、設定画面とつなぎ。データと音の通り道は test_settings で調べる。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・設定画面: 開くと保存した値が出て、BGM が選ばれている。スライダーを動かすとすぐ音量が変わり
##   （保存はまだ）、「もどる」で保存して閉じる。Esc でも閉じる
## ・つなぎ: タイトルと一時停止の「設定」で設定画面が出る。一時停止の上では、Esc で設定画面だけが閉じる
## 本物の設定ファイルは書きかえない。終わったら、バスの音量を本物の設定に戻す。

enum Check { WAITING, OK, NG }

const SETTINGS_SCREEN_SCENE: PackedScene = preload("res://scenes/ui/settings_screen.tscn")
const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const PAUSE_MENU_SCENE: PackedScene = preload("res://scenes/ui/pause_menu.tscn")
const TEST_PATH: String = "user://test_settings_screen.cfg"
const SAVED_BGM: int = 30
const SAVED_SFX: int = 70
const HALF_VOLUME: int = 50
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _label: RichTextLabel = null
var _screen_check: Check = Check.WAITING
var _link_check: Check = Check.WAITING


func _ready() -> void:
	_make_hud()
	_screen_check = await _check_screen()
	_link_check = _check_links()
	_remove_test_file()
	var real_settings: GameSettings = GameSettings.new()
	real_settings.read()
	real_settings.apply()
	print("音量の設定（画面）の確認: 設定画面 %s / つなぎ %s" % [
			CHECK_PLAIN[_screen_check], CHECK_PLAIN[_link_check]])


func _process(_delta: float) -> void:
	_label.text = "音量の設定（画面）の確認\n設定画面 %s   つなぎ %s" % [
			CHECK_BBCODE[_screen_check], CHECK_BBCODE[_link_check]]


func _make_hud() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	add_child(hud)
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), PANEL_HEIGHT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, 2.0)
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)


func _check_screen() -> Check:
	_remove_test_file()
	var settings: GameSettings = GameSettings.new(TEST_PATH)
	settings.bgm_volume = SAVED_BGM
	settings.sfx_volume = SAVED_SFX
	var screen: SettingsScreen = SETTINGS_SCREEN_SCENE.instantiate() as SettingsScreen
	add_child(screen)
	var counts: Dictionary[String, int] = {"closed": 0}
	screen.closed.connect(func() -> void: counts["closed"] += 1)
	screen.open(settings)
	# grab_focus() が効くのを待ってから、選ばれているものを調べる。
	await get_tree().process_frame
	var bgm_slider: HSlider = screen.get_node("%BgmSlider") as HSlider
	var ok: bool = (is_equal_approx(bgm_slider.value, float(SAVED_BGM)) and bgm_slider.has_focus()
			and is_equal_approx((screen.get_node("%SfxSlider") as HSlider).value, float(SAVED_SFX))
			and (screen.get_node("%BgmValue") as Label).text == "%d%%" % SAVED_BGM)
	# 動かすとすぐにバスの音量が変わる。保存は、まだしない。
	bgm_slider.value = float(HALF_VOLUME)
	var bgm_index: int = AudioServer.get_bus_index(GameSettings.BUS_BGM)
	ok = (ok and settings.bgm_volume == HALF_VOLUME and not FileAccess.file_exists(TEST_PATH)
			and is_equal_approx(AudioServer.get_bus_volume_db(bgm_index),
					GameSettings.bgm_volume_to_db(HALF_VOLUME)))
	(screen.get_node("%FullscreenButton") as Button).pressed.emit()
	ok = (ok and settings.fullscreen
			and (screen.get_node("%FullscreenButton") as Button).text == SettingsScreen.FULLSCREEN_ON_TEXT)
	# 「自分と味方の弾」は、押すとすぐゲームに当たる。
	var ally_button: Button = screen.get_node("%AllyBulletsButton") as Button
	ok = ok and ally_button.text == SettingsScreen.ALLY_BULLETS_ON_TEXT
	ally_button.pressed.emit()
	ok = (ok and not settings.ally_bullets_hit and not Bullet.hits_allies
			and ally_button.text == SettingsScreen.ALLY_BULLETS_OFF_TEXT)
	# 行が増えても、画面の上下からはみ出さない。
	var content: Control = screen.get_node("Content") as Control
	ok = ok and content.get_combined_minimum_size().y <= float(Constants.STAGE_ROWS * Constants.TILE_SIZE)
	(screen.get_node("%BackButton") as Button).pressed.emit()
	var reloaded: GameSettings = _read_test_settings()
	ok = (ok and not screen.visible and counts["closed"] == 1
			and reloaded.bgm_volume == HALF_VOLUME and reloaded.sfx_volume == SAVED_SFX
			and reloaded.fullscreen and not reloaded.ally_bullets_hit)
	screen.open(settings)
	_push_escape()
	ok = ok and not screen.visible and counts["closed"] == 2
	remove_child(screen)
	screen.queue_free()
	return Check.OK if ok else Check.NG


func _check_links() -> Check:
	var title: Title = TITLE_SCENE.instantiate() as Title
	title.game_scene_path = ""
	title.settings_path = TEST_PATH
	add_child(title)
	(title.get_node("%SettingsButton") as Button).pressed.emit()
	var title_ok: bool = (title.get_node("SettingsScreen") as Control).visible
	remove_child(title)
	title.queue_free()
	# 一時停止の上の設定画面は、Esc で設定画面だけが閉じ、一時停止の画面は残る（ゲームは動かさない）。
	var menu: PauseMenu = PAUSE_MENU_SCENE.instantiate() as PauseMenu
	menu.settings_path = TEST_PATH
	add_child(menu)
	var counts: Dictionary[String, int] = {"resume": 0}
	menu.resume_selected.connect(func() -> void: counts["resume"] += 1)
	menu.open()
	(menu.get_node("%SettingsButton") as Button).pressed.emit()
	var menu_screen: Control = menu.get_node("SettingsScreen") as Control
	var opened: bool = menu_screen.visible
	_push_escape()
	var pause_ok: bool = opened and not menu_screen.visible and menu.visible and counts["resume"] == 0
	remove_child(menu)
	menu.queue_free()
	return Check.OK if title_ok and pause_ok else Check.NG


func _read_test_settings() -> GameSettings:
	var settings: GameSettings = GameSettings.new(TEST_PATH)
	settings.read()
	return settings


func _remove_test_file() -> void:
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)


## Esc を1回押したことにする（キーボードから入ったときと同じ道をたどらせる）。
func _push_escape() -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	get_viewport().push_input(event)
