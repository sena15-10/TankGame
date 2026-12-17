class_name Sfx
extends RefCounted
## 効果音・ジングルを鳴らすヘルパー。
## ワンショット再生で生成した AudioStreamPlayer は再生終了後に自動で消える。

const FIRE: AudioStream = preload("res://assets/sfx/fire.wav")
const FIRE_FAST: AudioStream = preload("res://assets/sfx/fire_fast.wav")
const RICOCHET: AudioStream = preload("res://assets/sfx/ricochet.wav")
const BULLET_HIT: AudioStream = preload("res://assets/sfx/bullet_hit.wav")
const DESTROY: AudioStream = preload("res://assets/sfx/destroy.wav")
const MINE_PLACE: AudioStream = preload("res://assets/sfx/mine_place.wav")
const MINE_BEEP: AudioStream = preload("res://assets/sfx/mine_beep.wav")
const MINE_EXPLODE: AudioStream = preload("res://assets/sfx/mine_explode.wav")
const WALL_BREAK: AudioStream = preload("res://assets/sfx/wall_break.wav")
const TANK_MOVE: AudioStream = preload("res://assets/sfx/tank_move.wav")
const ENEMY_ALERT: AudioStream = preload("res://assets/sfx/enemy_alert.wav")
const WHITE_ENGINE_HIGH: AudioStream = preload("res://assets/sfx/white_engine_high.wav")
const WHITE_ENGINE_LOW: AudioStream = preload("res://assets/sfx/white_engine_low.wav")
const STAGE_START: AudioStream = preload("res://assets/sfx/stage_start.wav")
const STAGE_CLEAR: AudioStream = preload("res://assets/sfx/stage_clear.wav")
const PLAYER_MISS: AudioStream = preload("res://assets/sfx/player_miss.wav")
## メニューとステージメイクの音（鳴らすのは scripts/ui/ui_sound.gd）。
const UI_MOVE: AudioStream = preload("res://assets/sfx/ui_move.wav")
const UI_DECIDE: AudioStream = preload("res://assets/sfx/ui_decide.wav")
const UI_BACK: AudioStream = preload("res://assets/sfx/ui_back.wav")
const UI_DENY: AudioStream = preload("res://assets/sfx/ui_deny.wav")
const UI_PLACE: AudioStream = preload("res://assets/sfx/ui_place.wav")


## シーンルートに一時的な AudioStreamPlayer を作って1回だけ再生する（発音元が消えても途切れない）。
static func play(host: Node, stream: AudioStream,
		volume_db: float = 2.0, pitch_jitter: float = 0.04) -> void:
	if host == null or stream == null or not host.is_inside_tree():
		return
	var tree: SceneTree = host.get_tree()
	var container: Node = tree.current_scene if tree.current_scene != null else host.get_parent()
	if container == null:
		return
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = volume_db
	# 設定画面の「効果音」の音量が効くよう、効果音の通り道（SFX バス）に流す。
	player.bus = GameSettings.BUS_SFX
	if pitch_jitter > 0.0:
		player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter)
	player.finished.connect(player.queue_free)
	container.add_child(player)
	player.play()


## ループ再生用の AudioStreamPlayer を作って host の子に追加する。
static func create_loop_player(host: Node, stream: AudioStream,
		volume_db: float = -8.0) -> AudioStreamPlayer:
	var player: AudioStreamPlayer = AudioStreamPlayer.new()
	player.stream = make_looping(stream)
	player.volume_db = volume_db
	player.bus = GameSettings.BUS_SFX
	host.add_child(player)
	return player


## 音の最初から最後までを、すき間なくくり返す音を返す（WAV 以外はそのまま返す）。
## 元の音は書きかえず、写しを作る（同じ音を1回だけ鳴らす所もあるため）。
static func make_looping(stream: AudioStream) -> AudioStream:
	var source: AudioStreamWAV = stream as AudioStreamWAV
	if source == null:
		return stream
	var wav: AudioStreamWAV = source.duplicate() as AudioStreamWAV
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	# くり返しの終わりは、最後のサンプルの位置（サンプル数−1）にする。Godot は loop_end の位置の音まで鳴らしてから
	# 頭の次のサンプルへ戻るので、サンプル数にすると、データの外の1サンプルがくり返しのたびにまざり「プツッ」と鳴る。
	# −1 なら、2回目からは頭の1サンプルが飛ぶだけで、とびは聞こえないほど小さい（Godot 4.7.2 で録って確かめた）。
	wav.loop_end = frame_count(wav) - 1
	return wav


## WAV の長さ（サンプル数）。圧縮した音（QOA）はデータの大きさがサンプル数と合わないので、
## data.size() からは数えず、再生時間 × サンプリング周波数で数える。
static func frame_count(wav: AudioStreamWAV) -> int:
	return roundi(wav.get_length() * float(wav.mix_rate))
