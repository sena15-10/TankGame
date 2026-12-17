class_name BgmMuffle
extends Node
## 一時停止の間だけ、BGM をこもらせて少し小さくする（となりの部屋で鳴っているように）。BgmLayers の子として置く。
## 効果（AudioEffect）は、この画面にいる間ずっと BGM バスに置いておき、強さだけを動かす。鳴っている途中で足したり
## 外したりすると、その瞬間にプチッと鳴るため。バスは画面が変わっても残るので、画面を出るときに必ず外す。

## こもりきったときに残す高さの上限（Hz）と、音量の変化（dB）。
const MUFFLED_HZ: float = 700.0
const MUFFLED_DB: float = -6.0
## 上限より高い音の、けずり方の強さ（2段。1オクターブごとに 24dB）。この BGM は低い音が多いので、1段だと、
## こもったと分かりにくい。
const SLOPE: AudioEffectFilter.FilterDB = AudioEffectFilter.FILTER_12DB
## こもっていないときの高さの上限（音を作る細かさ＝サンプリング周波数の何倍か）。44.1kHz なら約 20500Hz で、人の耳の
## 上の端なので、置いてあるだけでは音が変わらない。0.5 倍を超えると計算がこわれて大きな雑音になるので、割合で決める。
const CLEAR_RATIO: float = 0.465
## こもるまで・もとにもどるまでの時間（秒）。上限の高さは、音のまとまりごと（約 0.012 秒おき）にしか変えられず、
## 1回に大きく動かすと、その段差が「ジリッ」という雑音になる。もどるほうが目立つので、少しゆっくりにする。
const MUFFLE_SECONDS: float = 0.3
const CLEAR_SECONDS: float = 0.45

var _low_pass: AudioEffectLowPassFilter = AudioEffectLowPassFilter.new()
var _volume: AudioEffectAmplify = AudioEffectAmplify.new()
## こもり具合（0 = そのまま、1 = こもりきった）。
var _amount: float = 0.0
var _tween: Tween = null


func _init() -> void:
	name = "BgmMuffle"
	_low_pass.db = SLOPE
	_set_amount(0.0)


func _enter_tree() -> void:
	var bus: int = AudioServer.get_bus_index(GameSettings.BUS_BGM)
	AudioServer.add_bus_effect(bus, _low_pass)
	AudioServer.add_bus_effect(bus, _volume)


func _exit_tree() -> void:
	var bus: int = AudioServer.get_bus_index(GameSettings.BUS_BGM)
	for i: int in range(AudioServer.get_bus_effect_count(bus) - 1, -1, -1):
		# ほかの人が足した効果を外さないよう、番号ではなく、自分の効果かどうかで選ぶ。
		if AudioServer.get_bus_effect(bus, i) in [_low_pass, _volume]:
			AudioServer.remove_bus_effect(bus, i)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED:
		set_muffled(true)
	elif what == NOTIFICATION_UNPAUSED:
		set_muffled(false)


## こもっていないときの、高さの上限（Hz）。
static func clear_hz() -> float:
	return AudioServer.get_mix_rate() * CLEAR_RATIO


## こもらせる（false なら、もとにもどす）。
func set_muffled(on: bool) -> void:
	_slide_to(1.0 if on else 0.0, MUFFLE_SECONDS if on else CLEAR_SECONDS)


func _slide_to(amount: float, seconds: float) -> void:
	if _tween != null:
		_tween.kill()
	# ふつうの Tween は、一時停止といっしょに止まってしまう。
	_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	# 始めと終わりをゆるやかにする（0.2 秒でまっすぐもどすより、段差の雑音が、いちばん目立つ所で約 16dB 小さい）。
	_tween.tween_method(_set_amount, _amount, amount, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _set_amount(amount: float) -> void:
	_amount = amount
	# 高さは倍々で動かす（同じ幅ずつ下げると、終わりの一瞬だけで急にこもって聞こえる）。
	_low_pass.cutoff_hz = clear_hz() * pow(MUFFLED_HZ / clear_hz(), amount)
	_volume.volume_db = MUFFLED_DB * amount
