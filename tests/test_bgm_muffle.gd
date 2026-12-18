extends Node
## 一時停止の間に BGM をこもらせること（BgmMuffle）の確認用。始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・止める前: 効果は素通し（高さの上限 約 20500 Hz・音量 0 dB）で、バスに置いてあるだけ
## ・止めている間: BGM は止まらずに進み、こもって（700 Hz）小さくなる（-6 dB）。つづけると素通しに戻る。
##   こもるのに 0.3 秒、もどるのに 0.45 秒かけて、少しずつ変わる（半分の時間では、まだ途中）
## ・止めたまま画面を外す（「タイトルへ」）: BGM バスに効果が残らない。ほかの人が足した効果は外さない
## ・設定: 本編で止めて「設定」を開くと、音量を耳で決められるよう、こもりが取れる。閉じると、またこもる
## 調べ終わると BGM が流れ、Esc で止める・つづけるを聞きくらべられる。

enum Check { WAITING, OK, NG }

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
## 本物の設定を書きかえないための、別のファイル。
const TEST_SETTINGS_PATH: String = "user://test_bgm_muffle.cfg"
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const ENEMY_TYPES: Array[String] = ["gray", "brown", "lime", "white"]
## 仕様書 4-1・11-1 の値。本体の定数ではなく仕様書の値とくらべる（本体をまちがえて変えたら NG にするため）。
const SPEC_MUFFLED_HZ: float = 700.0
const SPEC_MUFFLED_DB: float = -6.0
const SPEC_MUFFLE_SECONDS: float = 0.3
const SPEC_CLEAR_SECONDS: float = 0.45
## 変わりきったかを見るときに、変化の時間より余分に待つ時間（秒。コマの切れ目のずれの分）。
const SETTLE_MARGIN: float = 0.1
## こもりきる・もどりきるのを待つ時間（秒）。変化にかかる 0.3 秒と 0.45 秒より少し長くする。
const SETTLE_SECONDS: float = 0.6
## 本編の開始表示（2 秒）が終わって、BGM が流れ始めるまで待つ時間（秒）。
const INTRO_WAIT_SECONDS: float = 2.2
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)

var _layers: BgmLayers = null
var _label: Label = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label = Label.new()
	_label.position = LABEL_POSITION
	add_child(_label)
	var bus: int = AudioServer.get_bus_index(GameSettings.BUS_BGM)
	# ほかの人が足した効果のかわり。
	var other: AudioEffect = AudioEffectStereoEnhance.new()
	AudioServer.add_bus_effect(bus, other)
	_start_bgm()
	var before: Check = _result(_is_at(BgmMuffle.clear_hz(), 0.0), "止める前")
	var paused: Check = _result(await _check_pause(), "止めている間")
	get_tree().paused = true
	await _wait(SETTLE_SECONDS)
	remove_child(_layers)
	_layers.queue_free()
	get_tree().paused = false
	var left: Check = _result(AudioServer.get_bus_effect_count(bus) == 1
			and AudioServer.get_bus_effect(bus, 0) == other, "止めたまま外したあと")
	AudioServer.remove_bus_effect(bus, 0)
	var settings: Check = _result(await _check_settings(), "設定を開いている間")
	_start_bgm()
	_label.text = "一時停止の BGM の確認: 止める前 %s / 止めている間 %s / 止めたまま外す %s / 設定 %s" % [
			CHECK_PLAIN[before], CHECK_PLAIN[paused], CHECK_PLAIN[left], CHECK_PLAIN[settings]]
	print(_label.text)


func _exit_tree() -> void:
	get_tree().paused = false


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"ui_cancel"):
		get_tree().paused = not get_tree().paused


func _start_bgm() -> void:
	_layers = BgmLayers.new()
	# このノードは「いつも動く」なので、BGM のほうは、本編と同じように止まるようにしておく。
	_layers.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_layers)
	_layers.play(ENEMY_TYPES, ENEMY_TYPES.size())


func _check_pause() -> bool:
	get_tree().paused = true
	# 半分の時間では、まだ途中（いきなり変わっていない）。決めた時間が過ぎたら、変わりきっている。
	await _wait(SPEC_MUFFLE_SECONDS * 0.5)
	var muffling: bool = _is_between()
	await _wait(SPEC_MUFFLE_SECONDS * 0.5 + SETTLE_MARGIN)
	var ok: bool = muffling and _layers.is_playing() and _is_at(SPEC_MUFFLED_HZ, SPEC_MUFFLED_DB)
	get_tree().paused = false
	await _wait(SPEC_CLEAR_SECONDS * 0.5)
	var clearing: bool = _is_between()
	await _wait(SPEC_CLEAR_SECONDS * 0.5 + SETTLE_MARGIN)
	if not muffling or not clearing:
		push_error("こもる・もどるのが、少しずつ変わっていない（半分の時間で こもる途中 %s・もどる途中 %s）" % [
				muffling, clearing])
	return ok and clearing and _layers.is_playing() and _is_at(BgmMuffle.clear_hz(), 0.0)


## 本編で止めて、「設定」を開いて閉じる。
func _check_settings() -> bool:
	GameStart.mode = GameStart.Mode.STAGE_SELECT
	GameStart.course = RunRecord.Course.MAIN
	GameStart.stage_number = GameStart.FIRST_STAGE
	var main: Node = MAIN_SCENE.instantiate()
	main.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(main)
	await _wait(INTRO_WAIT_SECONDS)
	main.call("_pause")
	await _wait(SETTLE_SECONDS)
	var ok: bool = _is_at(SPEC_MUFFLED_HZ, SPEC_MUFFLED_DB)
	var menu: PauseMenu = main.get_node("Hud/PauseMenu") as PauseMenu
	menu.settings_path = TEST_SETTINGS_PATH
	(menu.get_node("%SettingsButton") as Button).pressed.emit()
	await _wait(SETTLE_SECONDS)
	ok = ok and _is_at(BgmMuffle.clear_hz(), 0.0)
	(menu.get_node("SettingsScreen/%BackButton") as Button).pressed.emit()
	await _wait(SETTLE_SECONDS)
	ok = ok and _is_at(SPEC_MUFFLED_HZ, SPEC_MUFFLED_DB)
	remove_child(main)
	main.queue_free()
	get_tree().paused = false
	DirAccess.remove_absolute(TEST_SETTINGS_PATH)
	return ok


## BGM バスの効果が、この高さの上限と音量になっているか。
func _is_at(cutoff_hz: float, volume_db: float) -> bool:
	var bus: int = AudioServer.get_bus_index(GameSettings.BUS_BGM)
	var found: int = 0
	for i: int in AudioServer.get_bus_effect_count(bus):
		var low_pass: AudioEffectLowPassFilter = AudioServer.get_bus_effect(bus, i) as AudioEffectLowPassFilter
		var volume: AudioEffectAmplify = AudioServer.get_bus_effect(bus, i) as AudioEffectAmplify
		if low_pass != null and is_equal_approx(low_pass.cutoff_hz, cutoff_hz):
			found += 1
		if volume != null and is_equal_approx(volume.volume_db, volume_db):
			found += 1
	return found == 2


## BGM バスの、高さの上限と音量が、素通しとこもりきりの間（変わっている途中）か。
func _is_between() -> bool:
	var bus: int = AudioServer.get_bus_index(GameSettings.BUS_BGM)
	var cutoff_between: bool = false
	var volume_between: bool = false
	for i: int in AudioServer.get_bus_effect_count(bus):
		var low_pass: AudioEffectLowPassFilter = AudioServer.get_bus_effect(bus, i) as AudioEffectLowPassFilter
		var volume: AudioEffectAmplify = AudioServer.get_bus_effect(bus, i) as AudioEffectAmplify
		if low_pass != null:
			cutoff_between = low_pass.cutoff_hz > SPEC_MUFFLED_HZ + 1.0 and low_pass.cutoff_hz < BgmMuffle.clear_hz() - 1.0
		if volume != null:
			volume_between = volume.volume_db < -0.01 and volume.volume_db > SPEC_MUFFLED_DB + 0.01
	return cutoff_between and volume_between


func _result(ok: bool, what: String) -> Check:
	if not ok:
		push_error("%s の BGM の効果がちがう" % what)
	return Check.OK if ok else Check.NG


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
