class_name GameSettings
extends RefCounted
## 音量の設定（仕様書 F-17）とキー配置。BGM と効果音の音量を、0〜100%（10% きざみ）で持つ。
## キー配置（どの操作をどのキーで行うか）の中身は scripts/key_bindings.gd にまとめてある。
## ゲームを閉じても残るよう、user://settings.cfg に保存する（Windows なら %APPDATA%/Godot/app_userdata/Tank/）。
## 音量は、default_bus_layout.tres の「BGM」「SFX」バス（音の通り道）の大きさとして反映する。
## BGM は game.gd、効果音は sfx.gd が、それぞれのバスに流している。

## BGM の通り道（バス）の名前。
const BUS_BGM: StringName = &"BGM"
## 効果音の通り道（バス）の名前。
const BUS_SFX: StringName = &"SFX"
const DEFAULT_PATH: String = "user://settings.cfg"
const SECTION: String = "audio"
const KEY_BGM: String = "bgm_volume"
const KEY_SFX: String = "sfx_volume"
## いちばん大きい音量（%）。このときバスの大きさは 0 dB（元の音のまま）。
const MAX_VOLUME: int = 100
## 音量のきざみ（%）。設定画面のスライダーも、この幅で動く。
const VOLUME_STEP: int = 10

var bgm_volume: int = MAX_VOLUME
var sfx_volume: int = MAX_VOLUME
var keys: KeyBindings = KeyBindings.new()
var _path: String = DEFAULT_PATH


## path は保存するファイル。確認用シーンでは、本物の設定を書きかえないよう別のファイルを使う。
func _init(path: String = DEFAULT_PATH) -> void:
	_path = path


## 保存した設定を読む。ファイルが無い・読めないときは、最初の値（100%）のまま。
func read() -> void:
	var file: ConfigFile = ConfigFile.new()
	if file.load(_path) != OK:
		return
	bgm_volume = _read_volume(file, KEY_BGM)
	sfx_volume = _read_volume(file, KEY_SFX)
	keys.read(file)


## いまの設定を保存する。
func write() -> Error:
	var file: ConfigFile = ConfigFile.new()
	file.set_value(SECTION, KEY_BGM, bgm_volume)
	file.set_value(SECTION, KEY_SFX, sfx_volume)
	keys.write(file)
	return file.save(_path)


## いまの音量を BGM と SFX のバスに、キー配置をゲームの操作に反映する。
func apply() -> void:
	_apply_to_bus(BUS_BGM, bgm_volume)
	_apply_to_bus(BUS_SFX, sfx_volume)
	keys.apply()


## 音量（0〜100%）を、バスの大きさ（dB）に直す。例: 100% → 0 dB、50% → 約 -6 dB。
static func volume_to_db(volume: int) -> float:
	return linear_to_db(float(volume) / float(MAX_VOLUME))


## 読んだ値を、0〜100 の VOLUME_STEP きざみに直す。手で書きかえられて、数でない・はみ出した値でも動くように。
static func _read_volume(file: ConfigFile, key: String) -> int:
	var value: Variant = file.get_value(SECTION, key, MAX_VOLUME)
	if typeof(value) != TYPE_INT and typeof(value) != TYPE_FLOAT:
		return MAX_VOLUME
	return clampi(snappedi(float(value), VOLUME_STEP), 0, MAX_VOLUME)


static func _apply_to_bus(bus_name: StringName, volume: int) -> void:
	var index: int = AudioServer.get_bus_index(bus_name)
	if index < 0:
		push_warning("音のバス「%s」がない（default_bus_layout.tres を確かめる）" % bus_name)
		return
	# 0% は dB をどこまで下げても少し聞こえることがあるので、バスごと消音にする。
	AudioServer.set_bus_mute(index, volume <= 0)
	if volume > 0:
		AudioServer.set_bus_volume_db(index, volume_to_db(volume))
