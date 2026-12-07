extends Node2D
## 効果音のくり返し（ループ）の確認用。白のエンジン音（高い・低い）と走行音を、ゲームと同じ作り方
## （Sfx.create_loop_player）でくり返し用にする。
## 始まってすぐ、次のことを自動で調べて OK / NG を出す:
## ・くり返しの終わりが、元の WAV ファイルの最後のサンプルの位置（サンプル数−1）。音の最初から最後までをくり返す。
##   サンプル数にすると、データの外の1サンプルがくり返しのたびにまざり「プツッ」と鳴るため
## ・元の音（Sfx の定数）は書きかわっていない（1回だけ鳴らす所でも同じ音を使うため）
## 1・2・3 キーで、それぞれの音を鳴らす／止める。途中で切れずにくり返すかを、耳でも確かめる。

enum Check { WAITING, OK, NG }

## 確かめる音と、画面に出す名前、元の WAV ファイル。
const SOUNDS: Array[AudioStream] = [Sfx.WHITE_ENGINE_HIGH, Sfx.WHITE_ENGINE_LOW, Sfx.TANK_MOVE]
const SOUND_NAMES: Array[String] = ["白のエンジン音（高い）", "白のエンジン音（低い）", "走行音"]
const SOUND_FILES: Array[String] = [
	"res://assets/sfx/white_engine_high.wav",
	"res://assets/sfx/white_engine_low.wav",
	"res://assets/sfx/tank_move.wav",
]
## 鳴らす大きさ（dB）。ゲームの中と同じ（scripts/tank_stats.gd の move_sound_volume_db の最初の値）。
const VOLUME_DB: float = -10.0
## WAV ファイルの決まった形: 先頭の「RIFF・大きさ・WAVE」と、各まとまり（チャンク）の「名前・大きさ」のバイト数。
const RIFF_HEADER_BYTES: int = 12
const CHUNK_HEADER_BYTES: int = 8
const CHUNK_ID_BYTES: int = 4
const BITS_PER_BYTE: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 64.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _label: RichTextLabel = null
var _check: Check = Check.WAITING
var _players: Array[AudioStreamPlayer] = []
## 音ごとの「くり返しの終わり / ファイルの最後のサンプルの位置」。
var _details: PackedStringArray = PackedStringArray()


func _ready() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	add_child(hud)
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), PANEL_HEIGHT)
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, 2.0)
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)
	for stream: AudioStream in SOUNDS:
		_players.append(Sfx.create_loop_player(self, stream, VOLUME_DB))
	_check_loops()
	print("効果音のくり返しの確認: %s（%s）" % [CHECK_PLAIN[_check], "、".join(_details)])


func _process(_delta: float) -> void:
	var states: PackedStringArray = PackedStringArray()
	for i: int in SOUNDS.size():
		states.append("[%d] %s %s" % [i + 1, SOUND_NAMES[i], "鳴っている" if _players[i].playing else "止まっている"])
	_label.text = ("効果音のくり返し %s（くり返しの終わり / 最後のサンプルの位置: %s）\n%s\n"
			+ "1・2・3 キーで鳴らす／止める") % [
			CHECK_BBCODE[_check], "、".join(_details), "   ".join(states)]


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	var index: int = key_event.physical_keycode - KEY_1
	if index < 0 or index >= _players.size():
		return
	if _players[index].playing:
		_players[index].stop()
	else:
		_players[index].play()


func _check_loops() -> void:
	var all_ok: bool = true
	for i: int in SOUNDS.size():
		var original: AudioStreamWAV = SOUNDS[i] as AudioStreamWAV
		var looped: AudioStreamWAV = _players[i].stream as AudioStreamWAV
		var file_frames: int = _wav_file_frames(SOUND_FILES[i])
		var last_frame: int = file_frames - 1
		if original == null or looped == null or looped == original:
			all_ok = false
			_details.append("%s 作れない" % SOUND_NAMES[i])
			continue
		_details.append("%s %d / %d" % [SOUND_NAMES[i], looped.loop_end, last_frame])
		if (file_frames <= 0 or looped.loop_mode != AudioStreamWAV.LOOP_FORWARD
				or looped.loop_begin != 0 or looped.loop_end != last_frame
				or original.loop_mode != AudioStreamWAV.LOOP_DISABLED):
			all_ok = false
	_check = Check.OK if all_ok else Check.NG


## 元の WAV ファイルの見出しから、サンプル数を数える（ゲームの計算とは別の方法で正解を出すため）。
## 読めないときは -1。
func _wav_file_frames(path: String) -> int:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return -1
	file.seek(RIFF_HEADER_BYTES)
	var block_bytes: int = 0
	while file.get_position() + CHUNK_HEADER_BYTES <= file.get_length():
		var chunk_id: String = file.get_buffer(CHUNK_ID_BYTES).get_string_from_ascii()
		var chunk_size: int = file.get_32()
		var next_chunk: int = file.get_position() + chunk_size + chunk_size % 2
		if chunk_id == "fmt ":
			file.get_16()  # 形式
			var channels: int = file.get_16()
			file.get_32()  # サンプリング周波数
			file.get_32()  # 1秒あたりのバイト数
			file.get_16()  # 1サンプルぶん（全チャンネル）のバイト数
			var bits: int = file.get_16()
			# 整数どうしの割り算はエディタの警告になるので、小数で割ってから整数に戻す。
			block_bytes = roundi(float(channels * bits) / BITS_PER_BYTE)
		elif chunk_id == "data" and block_bytes > 0:
			return roundi(float(chunk_size) / float(block_bytes))
		file.seek(next_chunk)
	return -1
