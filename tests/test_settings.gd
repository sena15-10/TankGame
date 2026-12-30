extends Node
## 音量の設定の確認用（仕様書 F-17）のうち、設定のデータと音の通り道。画面は test_settings_screen で調べる。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・バス: 「BGM」「SFX」の音の通り道があり、どちらも Master に流れる。Master に、音割れをふせぐリミッターがある
## ・保存と読み込み: 書いた音量を読み直せる。ファイルが無いときは BGM 70%・効果音 100%。数でない・はみ出した値は直す
## ・反映: BGM は 100% で約 +6 dB（2 倍）、70% で約 +2.9 dB（1.4 倍）、50% で 0 dB。効果音は 0% で消音、100% で 0 dB
## ・通り道: 効果音（Sfx）は SFX バス、本編の BGM は BGM バスに流れる
## ・画面: PC では設定のとおり（ウィンドウか全画面）。スマホのアプリでは、設定にかかわらず全画面
## 本物の設定ファイルは書きかえない。終わったら、バスの音量を本物の設定に戻す。

enum Check { WAITING, OK, NG }

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const TEST_PATH: String = "user://test_settings.cfg"
const SAVED_BGM: int = 30
const SAVED_SFX: int = 70
const HALF_VOLUME: int = 50
## 手で書きかえられたような設定ファイルと、読んだあとの [BGM, 効果音] の音量。
const BROKEN_FILES: Dictionary[String, Array] = {
	"[audio]\nbgm_volume=\"abc\"\nsfx_volume=155\n": [70, 100],
	"[audio]\nbgm_volume=44\nsfx_volume=-5\n": [40, 0],
}
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _label: RichTextLabel = null
## 上から順に: バス、保存と読み込み、反映、通り道、画面。
var _checks: Array[Check] = [Check.WAITING, Check.WAITING, Check.WAITING, Check.WAITING, Check.WAITING]


func _ready() -> void:
	_make_hud()
	_checks[0] = _check_buses()
	_checks[1] = _check_save_load()
	_checks[2] = _check_apply() if _checks[0] == Check.OK else Check.NG
	_checks[3] = _check_routes()
	_checks[4] = _check_display_mode()
	_remove_test_file()
	var real_settings: GameSettings = GameSettings.new()
	real_settings.read()
	real_settings.apply()
	print("音量の設定（データ）の確認: " + _summary(CHECK_PLAIN))


func _process(_delta: float) -> void:
	_label.text = "音量の設定（データ）の確認\n" + _summary(CHECK_BBCODE)


func _summary(words: Array[String]) -> String:
	return "バス %s   保存と読み込み %s   反映 %s   通り道 %s   画面 %s" % [
			words[_checks[0]], words[_checks[1]], words[_checks[2]], words[_checks[3]], words[_checks[4]]]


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


func _check_buses() -> Check:
	for bus_name: StringName in [GameSettings.BUS_BGM, GameSettings.BUS_SFX]:
		var index: int = AudioServer.get_bus_index(bus_name)
		if index < 0 or AudioServer.get_bus_send(index) != &"Master":
			push_error("音のバス「%s」が無いか、Master に流れていない" % bus_name)
			return Check.NG
	var master: int = AudioServer.get_bus_index(&"Master")
	var limiter: AudioEffectHardLimiter = (AudioServer.get_bus_effect(master, 0) as AudioEffectHardLimiter
			if AudioServer.get_bus_effect_count(master) > 0 else null)
	if limiter == null or not AudioServer.is_bus_effect_enabled(master, 0) or limiter.ceiling_db > 0.0:
		push_error("Master バスに、音割れをふせぐリミッター（上限 0 dB より下）が無い")
		return Check.NG
	return Check.OK


func _check_save_load() -> Check:
	_remove_test_file()
	var missing: GameSettings = _read_test_settings()
	var ok: bool = (missing.bgm_volume == GameSettings.DEFAULT_BGM_VOLUME
			and missing.sfx_volume == GameSettings.MAX_VOLUME
			and not missing.fullscreen and missing.ally_bullets_hit)
	var saved: GameSettings = GameSettings.new(TEST_PATH)
	saved.bgm_volume = SAVED_BGM
	saved.sfx_volume = SAVED_SFX
	saved.fullscreen = true
	saved.ally_bullets_hit = false
	ok = saved.write() == OK and ok
	var loaded: GameSettings = _read_test_settings()
	ok = ok and loaded.bgm_volume == SAVED_BGM and loaded.sfx_volume == SAVED_SFX and loaded.fullscreen
	ok = ok and not loaded.ally_bullets_hit
	for text: String in BROKEN_FILES:
		var file: FileAccess = FileAccess.open(TEST_PATH, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		var broken: GameSettings = _read_test_settings()
		var expected: Array = BROKEN_FILES[text]
		if broken.bgm_volume != expected[0] or broken.sfx_volume != expected[1]:
			push_error("壊れた設定ファイルを読むと %d%%・%d%% になった" % [broken.bgm_volume, broken.sfx_volume])
			ok = false
	return Check.OK if ok else Check.NG


func _check_apply() -> Check:
	var bgm_index: int = AudioServer.get_bus_index(GameSettings.BUS_BGM)
	var sfx_index: int = AudioServer.get_bus_index(GameSettings.BUS_SFX)
	var settings: GameSettings = GameSettings.new(TEST_PATH)
	settings.bgm_volume = HALF_VOLUME
	settings.sfx_volume = 0
	settings.apply()
	# BGM は 2 倍が最大なので、50% は元の大きさ（0 dB）。
	var ok: bool = (is_zero_approx(AudioServer.get_bus_volume_db(bgm_index))
			and not AudioServer.is_bus_mute(bgm_index) and AudioServer.is_bus_mute(sfx_index))
	settings.bgm_volume = GameSettings.MAX_VOLUME
	settings.apply()
	ok = ok and is_equal_approx(AudioServer.get_bus_volume_db(bgm_index), linear_to_db(2.0))
	settings.bgm_volume = GameSettings.DEFAULT_BGM_VOLUME
	settings.apply()
	ok = ok and is_equal_approx(AudioServer.get_bus_volume_db(bgm_index), linear_to_db(1.4))
	settings.sfx_volume = GameSettings.MAX_VOLUME
	settings.apply()
	ok = (ok and not AudioServer.is_bus_mute(sfx_index)
			and is_zero_approx(AudioServer.get_bus_volume_db(sfx_index)))
	return Check.OK if ok else Check.NG


func _check_routes() -> Check:
	# F6 で動かすと、このノードが今のシーンなので、Sfx.play の音はこのノードの子として鳴る。
	Sfx.play(self, Sfx.FIRE)
	var one_shot: AudioStreamPlayer = null
	for child: Node in get_children():
		var player: AudioStreamPlayer = child as AudioStreamPlayer
		if player != null and player.stream == Sfx.FIRE:
			one_shot = player
	var loop: AudioStreamPlayer = Sfx.create_loop_player(self, Sfx.TANK_MOVE)
	var main: Node = MAIN_SCENE.instantiate()
	add_child(main)
	var bgm: BgmLayers = main.get("_bgm") as BgmLayers
	var ok: bool = (one_shot != null and one_shot.bus == GameSettings.BUS_SFX
			and loop.bus == GameSettings.BUS_SFX
			and bgm != null and bgm.get_bus() == GameSettings.BUS_BGM)
	loop.queue_free()
	remove_child(main)
	main.queue_free()
	return Check.OK if ok else Check.NG


## 画面なしの実行では本当には切りかわらないので、どちらにするかの決まりだけを調べる。
func _check_display_mode() -> Check:
	var windowed: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_WINDOWED
	var full: DisplayServer.WindowMode = DisplayServer.WINDOW_MODE_FULLSCREEN
	var on_pc: bool = (GameSettings.display_mode(false, false) == windowed
			and GameSettings.display_mode(true, false) == full)
	var on_phone: bool = (GameSettings.display_mode(false, true) == full
			and GameSettings.display_mode(true, true) == full)
	return Check.OK if on_pc and on_phone else Check.NG


func _read_test_settings() -> GameSettings:
	var settings: GameSettings = GameSettings.new(TEST_PATH)
	settings.read()
	return settings


func _remove_test_file() -> void:
	if FileAccess.file_exists(TEST_PATH):
		DirAccess.remove_absolute(TEST_PATH)
