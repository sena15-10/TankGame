extends Node2D
## BGM の確認用。本編（scenes/main.tscn）をそのまま動かし、上に BGM の様子を出す。
## PageDown / PageUp で面を切り替えて、聞いて確かめられる（エディタから実行したときだけ）。
## 層の決め方そのもの（残りの台数と色で、どの層がどの大きさか）は tests/test_bgm_layers で調べる。
## 始まってすぐ、次のことを自動で調べて OK / NG を出す:
## ・色の層の選び方: どの面でも、はじめはその面でいちばん新しい色の層。灰・茶・青だけの面は色の層なし
## ・本編の1面で、開始表示の間は鳴らず、プレイが始まると層が鳴る。層の大きさは残っている敵どおりで、
##   どの層も、最初から最後までをすき間なくくり返す設定になっている

enum Check { WAITING, OK, NG }

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
## 開始表示（2秒）の途中と、終わったあとに、鳴っているかを見る時間（秒）。
const INTRO_CHECK_SECONDS: float = 1.0
const PLAY_CHECK_SECONDS: float = 2.5
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const PANEL_TOP: float = 24.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _main: Node = null
var _label: RichTextLabel = null
var _pick_check: Check = Check.WAITING
var _play_check: Check = Check.WAITING
## はじめから色の層が鳴る面の番号。
var _color_stages: PackedStringArray = PackedStringArray()


func _ready() -> void:
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = 10
	add_child(hud)
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.position = Vector2(0.0, PANEL_TOP)
	panel.size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), PANEL_HEIGHT)
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.position = Vector2(TEXT_MARGIN, PANEL_TOP + 2.0)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, 2.0)
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)
	_check_pick()
	_check_play()


func _process(_delta: float) -> void:
	var bgm: BgmLayers = _main.get("_bgm") as BgmLayers
	_label.text = ("BGM の確認  鳴っている層 %s ・ %s   [PageDown][PageUp] 面を切り替え\n"
			+ "色の層の選び方 %s（色の層の面: %s）   本編で鳴る %s") % [
			_audible_layers(bgm), "再生中" if bgm != null and bgm.is_playing() else "止まっている",
			CHECK_BBCODE[_pick_check], _color_stages_text(), CHECK_BBCODE[_play_check]]


## いま聞こえる大きさで鳴っている層の名前。
func _audible_layers(bgm: BgmLayers) -> String:
	if bgm == null:
		return "なし"
	var names: PackedStringArray = PackedStringArray()
	var all_names: Array[String] = BgmLayers.BASE_NAMES.duplicate()
	all_names.append_array(BgmLayers.COLOR_STREAMS.keys())
	all_names.append(BgmLayers.LAST_ONE_NAME)
	for layer_name: String in all_names:
		if bgm.current_volume(layer_name) > BgmLayers.SILENT_DB + 1.0:
			names.append(layer_name)
	return "・".join(names)


## すべての面について、BgmLayers.newest_layer_color の結果が「いちばん新しい色。その色に層がなければ ""」かを見る。
## 別の書き方（色の順に見て、最後に見つかった色）で正解を出して、くらべる。
func _check_pick() -> void:
	var all_ok: bool = true
	for stage_number: int in range(1, StageLoader.count_stages() + 1):
		var data: StageData = StageLoader.load_stage(StageLoader.stage_path(stage_number))
		if data == null:
			all_ok = false
			continue
		var newest: String = ""
		for type: String in BgmLayers.TYPE_ORDER:
			if data.enemy_types.has(type):
				newest = type
		var expected: String = newest if BgmLayers.COLOR_STREAMS.has(newest) else ""
		# ステージファイルの面には必ず知っている色の敵がいるので、newest が空なのは誤り。
		if newest.is_empty() or BgmLayers.newest_layer_color(data.enemy_types) != expected:
			all_ok = false
		if not expected.is_empty():
			_color_stages.append(str(stage_number))
	_pick_check = Check.OK if all_ok else Check.NG


func _color_stages_text() -> String:
	return "なし" if _color_stages.is_empty() else "・".join(_color_stages)


## 本編の1面で、開始表示の間は鳴らず、プレイが始まると層が、残っている敵どおりの大きさで、
## すき間なくくり返す設定で鳴るかを見る。
func _check_play() -> void:
	var bgm: BgmLayers = _main.get("_bgm") as BgmLayers
	await get_tree().create_timer(INTRO_CHECK_SECONDS, true, true).timeout
	var silent_in_intro: bool = bgm != null and not bgm.is_playing()
	await get_tree().create_timer(PLAY_CHECK_SECONDS - INTRO_CHECK_SECONDS, true, true).timeout
	var playing: bool = bgm != null and bgm.is_playing() and _volumes_match(bgm) and _all_loop(bgm)
	_play_check = Check.OK if silent_in_intro and playing else Check.NG
	print("BGM の確認: 色の層の選び方 %s（色の層の面: %s） / 本編で鳴る %s（%s）" % [
			CHECK_PLAIN[_pick_check], _color_stages_text(), CHECK_PLAIN[_play_check], _audible_layers(bgm)])


## 層の大きさが、本編の面の残っている敵から決めた大きさと同じか。
func _volumes_match(bgm: BgmLayers) -> bool:
	var types: Array[String] = _main.call("_remaining_enemy_types")
	var targets: Dictionary[String, float] = BgmLayers.target_volumes(types, int(_main.get("_stage_enemy_count")))
	for layer_name: String in targets:
		if not is_equal_approx(bgm.current_volume(layer_name), targets[layer_name]):
			return false
	return true


func _all_loop(bgm: BgmLayers) -> bool:
	var sync: AudioStreamSynchronized = bgm.get_sync_stream()
	for i: int in sync.stream_count:
		if not _loops_whole(sync.get_sync_stream(i)):
			return false
	return sync.stream_count > 0


## 曲が、最初から最後までをすき間なくくり返す設定か（つなぎ目で途切れないように）。
## くり返しの終わりは最後のサンプルの位置（サンプル数−1）。わけは Sfx.make_looping に書いてある。
## 長さ（サンプル数）の数え方 Sfx.frame_count が正しいことは、tests/test_sfx_loop で
## WAV ファイルの見出しとくらべて確かめてある。
func _loops_whole(stream: AudioStream) -> bool:
	var wav: AudioStreamWAV = stream as AudioStreamWAV
	return (wav != null and wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_begin == 0
			and wav.loop_end == Sfx.frame_count(wav) - 1)
