class_name GameSettings
extends RefCounted
## 音量の設定（仕様書 F-17）とキー配置。BGM と効果音の音量を、0〜100%（10% きざみ）で持つ。
## キー配置（どの操作をどのキーで行うか）の中身は scripts/key_bindings.gd にまとめてある。
## ゲームを閉じても残るよう、user://settings.cfg に保存する（Windows なら %APPDATA%/Godot/app_userdata/Tank/）。
## 音量は、default_bus_layout.tres の「BGM」「SFX」バス（音の通り道）の大きさとして反映する。
## BGM は、100% のとき曲の元の大きさの BGM_MAX_GAIN 倍で鳴らす（BGM をよく聞きたい人が上げられるように）。
## 大きくした分で音が割れないよう、Master バスにリミッター（大きすぎる瞬間だけおさえる）を入れてある。
## BGM は game.gd、効果音は sfx.gd が、それぞれのバスに流している。

## BGM の通り道（バス）の名前。
const BUS_BGM: StringName = &"BGM"
## 効果音の通り道（バス）の名前。
const BUS_SFX: StringName = &"SFX"
const DEFAULT_PATH: String = "user://settings.cfg"
const SECTION: String = "audio"
const KEY_BGM: String = "bgm_volume"
const KEY_SFX: String = "sfx_volume"
const SECTION_DISPLAY: String = "display"
const KEY_FULLSCREEN: String = "fullscreen"
## 影を描くか。
const KEY_SHADOWS: String = "shadows"
## 弾・地雷・爆発のまわりの光の強さ（VisualStyle.Light の番号）。
const KEY_LIGHT: String = "light"
## スペシャルモードのエイム線（跳ね返りの先まで見せるか）。
const KEY_AIM_GUIDE: String = "aim_guide"
const SECTION_GAME: String = "game"
## 自分と味方の弾が、自分たちに当たるか。
const KEY_ALLY_BULLETS: String = "ally_bullets_hit"
## いちばん大きい音量（%）。効果音は、このときバスの大きさが 0 dB（元の音のまま）。
const MAX_VOLUME: int = 100
## BGM を 100% にしたときの大きさ（曲の元の大きさの何倍か）。
const BGM_MAX_GAIN: float = 2.0
## BGM のはじめの音量（%）。おすすめの大きさで、曲の元の大きさの 1.4 倍（70% × 2 倍）になる。
## 効果音（ふだん +2dB）が BGM に埋もれず、BGM もはっきり聞こえる大きさとして決めた。
const DEFAULT_BGM_VOLUME: int = 70
## 音量のきざみ（%）。設定画面のスライダーも、この幅で動く。
const VOLUME_STEP: int = 10

var bgm_volume: int = DEFAULT_BGM_VOLUME
var sfx_volume: int = MAX_VOLUME
var fullscreen: bool = false
## 影と明かりを描くか。見た目だけで、ルールは変わらない。
var shadows: bool = true
## 弾・地雷・爆発のまわりの光。見た目だけで、ルールは変わらない。
var light: VisualStyle.Light = VisualStyle.Light.NORMAL
## スペシャルモードで「エイム線つき」の戦車に乗ったとき、弾の通り道を跳ね返りの先まで見せるか。
## false なら、ふつうの自機と同じ、カーソルまでの線になる。
var aim_guide: bool = true
## 自分と味方の弾が、自分たちの戦車に当たるか。false なら通りぬける（その間に遊んだ回は、通しの記録に入れない）。
var ally_bullets_hit: bool = true
var keys: KeyBindings = KeyBindings.new()
var _path: String = DEFAULT_PATH


## path は保存するファイル。確認用シーンでは、本物の設定を書きかえないよう別のファイルを使う。
func _init(path: String = DEFAULT_PATH) -> void:
	_path = path


## 保存した設定を読む。ファイルが無い・読めないときは、最初の値（BGM 70%、効果音 100%）のまま。
func read() -> void:
	var file: ConfigFile = ConfigFile.new()
	if file.load(_path) != OK:
		return
	bgm_volume = _read_volume(file, KEY_BGM, DEFAULT_BGM_VOLUME)
	sfx_volume = _read_volume(file, KEY_SFX, MAX_VOLUME)
	fullscreen = _read_bool(file, SECTION_DISPLAY, KEY_FULLSCREEN, false)
	shadows = _read_bool(file, SECTION_DISPLAY, KEY_SHADOWS, true)
	light = _read_light(file)
	aim_guide = _read_bool(file, SECTION_DISPLAY, KEY_AIM_GUIDE, true)
	ally_bullets_hit = _read_bool(file, SECTION_GAME, KEY_ALLY_BULLETS, true)
	keys.read(file)


## いまの設定を保存する。
func write() -> Error:
	var file: ConfigFile = ConfigFile.new()
	file.set_value(SECTION, KEY_BGM, bgm_volume)
	file.set_value(SECTION, KEY_SFX, sfx_volume)
	file.set_value(SECTION_DISPLAY, KEY_FULLSCREEN, fullscreen)
	file.set_value(SECTION_DISPLAY, KEY_SHADOWS, shadows)
	file.set_value(SECTION_DISPLAY, KEY_LIGHT, int(light))
	file.set_value(SECTION_DISPLAY, KEY_AIM_GUIDE, aim_guide)
	file.set_value(SECTION_GAME, KEY_ALLY_BULLETS, ally_bullets_hit)
	keys.write(file)
	return file.save(_path)


## いまの音量を BGM と SFX のバスに、画面モードとキー配置をゲームに反映する。
func apply() -> void:
	_apply_to_bus(BUS_BGM, bgm_volume, bgm_volume_to_db(bgm_volume))
	_apply_to_bus(BUS_SFX, sfx_volume, volume_to_db(sfx_volume))
	_apply_display_mode(fullscreen)
	VisualStyle.shadows = shadows
	VisualStyle.light = light
	RideAimLine.guide_enabled = aim_guide
	Bullet.hits_allies = ally_bullets_hit
	keys.apply()


## 音量（0〜100%）を、バスの大きさ（dB）に直す。例: 100% → 0 dB、50% → 約 -6 dB。
static func volume_to_db(volume: int) -> float:
	return linear_to_db(float(volume) / float(MAX_VOLUME))


## BGM の音量（0〜100%）を、BGM バスの大きさ（dB）に直す。例: 100% → 約 +6 dB（2 倍）、70% → 約 +2.9 dB、50% → 0 dB。
static func bgm_volume_to_db(volume: int) -> float:
	return linear_to_db(float(volume) / float(MAX_VOLUME) * BGM_MAX_GAIN)


## 読んだ値を、0〜100 の VOLUME_STEP きざみに直す。手で書きかえられて、数でない・はみ出した値でも動くように。
## 無い・数でないときは fallback（はじめの値）にする。
static func _read_volume(file: ConfigFile, key: String, fallback: int) -> int:
	var value: Variant = file.get_value(SECTION, key, fallback)
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return fallback
	return clampi(snappedi(float(value), VOLUME_STEP), 0, MAX_VOLUME)


static func _apply_to_bus(bus_name: StringName, volume: int, volume_db: float) -> void:
	var index: int = AudioServer.get_bus_index(bus_name)
	if index < 0:
		push_warning("音のバス「%s」がない（default_bus_layout.tres を確かめる）" % bus_name)
		return
	# 0% は dB をどこまで下げても少し聞こえることがあるので、バスごと消音にする。
	AudioServer.set_bus_mute(index, volume <= 0)
	if volume > 0:
		AudioServer.set_bus_volume_db(index, volume_db)


## 光の強さを読む。無い・数でない・知らない番号のときは「ふつう」。
static func _read_light(file: ConfigFile) -> VisualStyle.Light:
	var value: Variant = file.get_value(SECTION_DISPLAY, KEY_LIGHT, VisualStyle.Light.NORMAL)
	if typeof(value) != TYPE_INT or not VisualStyle.Light.values().has(value):
		return VisualStyle.Light.NORMAL
	return value as VisualStyle.Light


static func _read_bool(file: ConfigFile, section: String, key: String, fallback: bool) -> bool:
	var value: Variant = file.get_value(section, key, fallback)
	if typeof(value) != TYPE_BOOL:
		return fallback
	return value as bool


## 画面の出し方。スマホのアプリ（on_phone）では、設定にかかわらず、いつも全画面にする（仕様書 4-1）。
## スマホでは「画面」の設定を出していないので、はじめの値（ウィンドウ）のままにすると、時計や「戻る」のバーが出たまま
## になり、その分だけゲームの画面がせまくなるため。
static func display_mode(enabled: bool, on_phone: bool) -> DisplayServer.WindowMode:
	return DisplayServer.WINDOW_MODE_FULLSCREEN if enabled or on_phone else DisplayServer.WINDOW_MODE_WINDOWED


static func _apply_display_mode(enabled: bool) -> void:
	# ヘッドレス実行（自動テストなど）ではウィンドウがないため切り替えない。
	if DisplayServer.get_name() == "headless":
		return
	var target_mode: DisplayServer.WindowMode = display_mode(enabled, OS.has_feature("mobile"))
	if DisplayServer.window_get_mode() != target_mode:
		DisplayServer.window_set_mode(target_mode)
