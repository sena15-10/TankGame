class_name BgmLayers
extends Node
## 敵の数と種類で変わる BGM（仕様書 11-1）。BGM を「層」に分けて同時に流し、残っている敵に合わせて、
## 層の音量を1秒かけて上げ下げする。プレイヤーが画面を見なくても「強い敵が残っている」「あと少し」と分かるように。
## ・土台（ベース曲のドラムと残り）は常に鳴る。ベース（低い音）は敵が3台以上残っているときだけ鳴る
## ・色の層は、残っている敵のうち、いちばん新しく登場する色の層を1つだけ鳴らす。鳴っている間は、
##   土台とベースをその色の COLOR_GAIN_DB だけ下げる（「ベース曲×下げた量＋色の層」が、元の色の曲と同じ音になる）
## ・敵が減って残り1台になったら、ほかの層を LAST_ONE_DUCK_DB 下げて「残り1台」の層を入れる
## ・専用の曲がある色（ダークレッド）が残っている間は、上の層を全部止めて、その曲だけを鳴らす。倒すと元の層に戻る
## 層の音は assets/bgm/layers/ にある（どれも同じ長さ・同じテンポ。依頼 B-11 で作ったもの）。
## assets/bgm/stage_bgm.wav（ベース曲）はゲームでは鳴らさないが、層を作り足すときの元の曲として残してある。

## 鳴らさない層の音量（dB）。0 にはできないので、聞こえない大きさにする。
const SILENT_DB: float = -80.0
## 層の音量を変えるのにかける時間（秒）。急に切り替わらないように。
const FADE_SECONDS: float = 1.0
## 画面を出るときに、BGM をここまで小さくする（dB。ほとんど聞こえない大きさ）。
const FADE_OUT_DB: float = -40.0
## ベース（低い音）の層を鳴らす、残りの敵の数の下限。
const BASS_MIN_ENEMIES: int = 3
## 「残り1台」の層を入れたときに、ほかの層を下げる量（dB）。依頼 B-11 の提案どおり。
const LAST_ONE_DUCK_DB: float = -4.5
## 敵の色を、仕様書 6-1 の初登場の順に並べたもの。後ろほど新しい。
const TYPE_ORDER: Array[String] = Constants.ENEMY_ORDER
## ベース曲の3つの層。3つを足すと、ベース曲（stage_bgm.wav）と同じ音になる。
const DRUMS: AudioStream = preload("res://assets/bgm/layers/bgm_layer_base_drums.wav")
const BASS: AudioStream = preload("res://assets/bgm/layers/bgm_layer_base_bass.wav")
const REST: AudioStream = preload("res://assets/bgm/layers/bgm_layer_base_rest.wav")
const LAST_ONE: AudioStream = preload("res://assets/bgm/layers/bgm_layer_last_one_01.wav")
## 色ごとの層。灰・茶・青には色の層がない（ベース曲だけ。人が決めたこと）。
## 黄・橙・残り1台は、3つの候補から人が選んだもの（どれも 01）。
## ピンク（重低音の暗い和音）と金（弦楽四重奏）は、人が聴いて決めたもの（依頼 B-11 のあとに作った）。
const COLOR_STREAMS: Dictionary[String, AudioStream] = {
	"yellow": preload("res://assets/bgm/layers/bgm_layer_yellow_01.wav"),
	"lime": preload("res://assets/bgm/layers/bgm_layer_lime.wav"),
	"purple": preload("res://assets/bgm/layers/bgm_layer_purple.wav"),
	"red": preload("res://assets/bgm/layers/bgm_layer_red.wav"),
	"black": preload("res://assets/bgm/layers/bgm_layer_black.wav"),
	"white": preload("res://assets/bgm/layers/bgm_layer_white.wav"),
	"orange": preload("res://assets/bgm/layers/bgm_layer_orange_01.wav"),
	"cyan": preload("res://assets/bgm/layers/bgm_layer_cyan.wav"),
	"graybrown": preload("res://assets/bgm/layers/bgm_layer_graybrown.wav"),
	"pink": preload("res://assets/bgm/layers/bgm_layer_pink.wav"),
	"gold": preload("res://assets/bgm/layers/bgm_layer_gold.wav"),
}
## 色の層が鳴っている間に、ベース曲の層を下げる量（dB）。元の色の曲が、ベース曲をこれだけ下げて作られているため。
const COLOR_GAIN_DB: Dictionary[String, float] = {
	"yellow": -1.9, "lime": -0.501, "purple": -2.8, "red": -1.306, "black": -1.307,
	"white": -0.3, "orange": -1.8, "cyan": -3.481, "graybrown": -5.0, "pink": -4.5, "gold": -5.0,
}
## 専用の曲（それだけで1曲になっているもの）。ベース曲とは調も和音もちがい、重ねると音がにごるので、
## 層のように足さず、ほかの層を全部止めて鳴らす。長さはほかの層と同じ。
const SOLO_STREAMS: Dictionary[String, AudioStream] = {
	"darkred": preload("res://assets/bgm/bgm_redblack.wav"),
}
## 専用の曲を鳴らす大きさ（dB）。曲がベース曲より約 2.2dB 大きく作られている（−17.4 と −19.6 LUFS）ので、そろえる。
const SOLO_GAIN_DB: Dictionary[String, float] = {"darkred": -2.2}
## 層の名前。AudioStreamSynchronized の中の並び順でもある。
const BASE_NAMES: Array[String] = ["drums", "bass", "rest"]
const LAST_ONE_NAME: String = "last_one"

var _player: AudioStreamPlayer = null
var _muffle: BgmMuffle = null
var _sync: AudioStreamSynchronized = null
## 層の名前と、AudioStreamSynchronized の中の番号。
var _index: Dictionary[String, int] = {}
var _tween: Tween = null
## その面のはじめの敵の数。はじめから1台の面で「残り1台」の層を入れないために使う。
var _stage_enemy_count: int = 0


func _ready() -> void:
	_sync = AudioStreamSynchronized.new()
	var streams: Array[AudioStream] = [DRUMS, BASS, REST]
	streams.append_array(COLOR_STREAMS.values())
	streams.append_array(SOLO_STREAMS.values())
	streams.append(LAST_ONE)
	var names: Array[String] = BASE_NAMES.duplicate()
	names.append_array(COLOR_STREAMS.keys())
	names.append_array(SOLO_STREAMS.keys())
	names.append(LAST_ONE_NAME)
	_sync.stream_count = streams.size()
	for i: int in streams.size():
		# どの層も同じ長さなので、それぞれをすき間なくくり返せば、ずっとそろったまま鳴る。
		_sync.set_sync_stream(i, Sfx.make_looping(streams[i]))
		_sync.set_sync_stream_volume(i, SILENT_DB)
		_index[names[i]] = i
	_player = AudioStreamPlayer.new()
	_player.stream = _sync
	# 設定画面の「BGM」の音量が効くよう、BGM の通り道（BGM バス）に流す。
	_player.bus = GameSettings.BUS_BGM
	# 一時停止の間も鳴らし続ける（無音にせず、こもらせて流す。仕様書 11-1）。止めるのは stop() だけ。
	_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_player)
	_muffle = BgmMuffle.new()
	add_child(_muffle)


## 層を頭から流す。音量は、残っている敵 remaining_types からすぐに決める（フェードしない）。
## stage_enemy_count は、その面のはじめの敵の数（ミスのやり直しで減っていても、はじめの数を渡す）。
func play(remaining_types: Array[String], stage_enemy_count: int) -> void:
	_stage_enemy_count = stage_enemy_count
	_kill_tween()
	var targets: Dictionary[String, float] = target_volumes(remaining_types, _stage_enemy_count)
	for layer_name: String in _index:
		_sync.set_sync_stream_volume(_index[layer_name], targets[layer_name])
	_player.play()


## 敵が倒れたときに呼ぶ。層の音量を、FADE_SECONDS かけて新しい大きさへ変える。
## 敵が0台になったとき（クリア）は変えない（このあとすぐ止めるため）。
func update(remaining_types: Array[String]) -> void:
	if remaining_types.is_empty() or not _player.playing:
		return
	var targets: Dictionary[String, float] = target_volumes(remaining_types, _stage_enemy_count)
	var from: Dictionary[String, float] = {}
	for layer_name: String in _index:
		from[layer_name] = _sync.get_sync_stream_volume(_index[layer_name])
	_kill_tween()
	_tween = create_tween()
	_tween.tween_method(_blend.bind(from, targets), 0.0, 1.0, FADE_SECONDS)


func stop() -> void:
	_kill_tween()
	_player.stop()


## 画面を出るときに、seconds 秒で BGM を消えるまで小さくする（ぶつっと切れて聞こえないように）。
## 一時停止から「タイトルへ」を選んだときも使うので、止まっている間も進める。
func fade_out(seconds: float) -> void:
	_kill_tween()
	_tween = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_tween.tween_property(_player, ^"volume_db", FADE_OUT_DB, seconds)


## 外されるときは、層の音を手放す（再生中の音を、ゲームを閉じるまで持ったままにしないため）。
func _exit_tree() -> void:
	stop()
	_player.stream = null


## 一時停止の間でも、こもらせるのをやめる（false）・またこもらせる（true）。
func set_muffled(on: bool) -> void:
	_muffle.set_muffled(on)


func is_playing() -> bool:
	return _player.playing


## BGM を流している通り道（バス）の名前。
func get_bus() -> StringName:
	return _player.bus


## いま流している AudioStreamSynchronized（確認用シーンで調べる）。
func get_sync_stream() -> AudioStreamSynchronized:
	return _sync


## 層の名前ごとの、いまの音量（dB）。
func current_volume(layer_name: String) -> float:
	return _sync.get_sync_stream_volume(_index[layer_name])


## 残っている敵の色から、層の名前ごとの音量（dB）を決める。stage_enemy_count は、その面のはじめの敵の数。
static func target_volumes(remaining_types: Array[String], stage_enemy_count: int) -> Dictionary[String, float]:
	var count: int = remaining_types.size()
	var color: String = newest_layer_color(remaining_types)
	var last_one: bool = count == 1 and stage_enemy_count > 1
	var duck_db: float = LAST_ONE_DUCK_DB if last_one else 0.0
	var base_db: float = (COLOR_GAIN_DB[color] if COLOR_GAIN_DB.has(color) else 0.0) + duck_db
	var volumes: Dictionary[String, float] = {
		"drums": base_db, "rest": base_db,
		"bass": base_db if count >= BASS_MIN_ENEMIES else SILENT_DB,
		LAST_ONE_NAME: 0.0 if last_one else SILENT_DB,
	}
	for layer_color: String in COLOR_STREAMS:
		volumes[layer_color] = duck_db if layer_color == color else SILENT_DB
	for solo: String in SOLO_STREAMS:
		volumes[solo] = SILENT_DB
	var solo_color: String = playing_solo_color(remaining_types)
	if not solo_color.is_empty():
		for layer_name: String in volumes:
			volumes[layer_name] = SOLO_GAIN_DB[solo_color] if layer_name == solo_color else SILENT_DB
	return volumes


## 残っている敵のうち、専用の曲がある色。いなければ ""。
static func playing_solo_color(remaining_types: Array[String]) -> String:
	for solo: String in SOLO_STREAMS:
		if remaining_types.has(solo):
			return solo
	return ""


## 残っている敵のうち、色の層があって、いちばん新しく登場する色。層のある色がいなければ ""（ベース曲だけ）。
## 層のない色（灰・茶・青と、専用の曲を鳴らすダークレッド）は数えない。
static func newest_layer_color(remaining_types: Array[String]) -> String:
	var newest: int = -1
	for type: String in remaining_types:
		if COLOR_STREAMS.has(type):
			newest = maxi(newest, TYPE_ORDER.find(type))
	return TYPE_ORDER[newest] if newest >= 0 else ""


## 音量を、dB ではなく音の大きさ（倍率）でまぜる。dB のまま −80 から 0 へ動かすと、
## 終わりの近くで急に大きくなって聞こえるため。
func _blend(weight: float, from: Dictionary[String, float], to: Dictionary[String, float]) -> void:
	for layer_name: String in _index:
		var linear: float = lerpf(db_to_linear(from[layer_name]), db_to_linear(to[layer_name]), weight)
		_sync.set_sync_stream_volume(_index[layer_name], maxf(linear_to_db(linear), SILENT_DB))


func _kill_tween() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = null
