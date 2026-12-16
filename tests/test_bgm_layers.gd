extends Node
## 敵の数と種類で変わる BGM（層の方式。仕様書 11-1）の確認用。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・層の音: 16 の層（ベース曲の3層・色の層11・専用の曲1・残り1台）がそろい、どれも同じ長さで、すき間なくくり返す
## ・決め方: 残りの台数と色から、どの層をどの大きさで鳴らすか（下の CASES の 13 通り）
## ・1秒で変わる: 色の層の敵を倒すと、その層が1秒かけて消える（途中は消えきっていない）
## ・専用の曲: EX-10 の敵で、ダークレッドの曲だけが鳴る。ほかの敵を残して倒すと、1秒で元の BGM に戻る
## 調べ終わると、面の敵をそのまま鳴らして、耳で確かめられる:
## [←][→] 面を変える ・ [E] EX-10（ダークレッドの曲） ・ [Space] いちばん新しい色の敵を1台倒す ・ [R] 面の頭から

enum Check { WAITING, OK, NG }

## [残っている敵の色, はじめの台数, 鳴る層と大きさ（dB）]。ここに無い層は鳴らない（SILENT_DB）。
const CASES: Array[Array] = [
	# 灰1台だけの面: 土台だけ（3台より少ないのでベースなし、はじめから1台なので「残り1台」もなし）。
	[["gray"], 1, {"drums": 0.0, "rest": 0.0}],
	# 灰と茶で4台: 土台とベース。
	[["gray", "gray", "gray", "brown"], 4, {"drums": 0.0, "rest": 0.0, "bass": 0.0}],
	# 紫がいる3台: 紫の層と、紫の下げた量（-2.8dB）だけ下げた土台とベース。
	[["purple", "gray", "gray"], 3, {"drums": -2.8, "rest": -2.8, "bass": -2.8, "purple": 0.0}],
	# 黄緑と紫がいる: 新しいほうの紫だけ。
	[["lime", "purple", "blue"], 3, {"drums": -2.8, "rest": -2.8, "bass": -2.8, "purple": 0.0}],
	# 青と灰の2台: 青には色の層がない。2台なのでベースなし。
	[["blue", "gray"], 2, {"drums": 0.0, "rest": 0.0}],
	# 4台から紫1台に減った: ほかの層を -4.5dB 下げて「残り1台」を入れる。
	[["purple"], 4, {"drums": -7.3, "rest": -7.3, "purple": -4.5, "last_one": 0.0}],
	# 4台から灰1台に減った: 色の層なしで「残り1台」。
	[["gray"], 4, {"drums": -4.5, "rest": -4.5, "last_one": 0.0}],
	# 橙と黄: 新しいほうの橙（下げた量 -1.8dB）。
	[["orange", "yellow", "yellow"], 3, {"drums": -1.8, "rest": -1.8, "bass": -1.8, "orange": 0.0}],
	# ピンクと水色の2台: 新しいほうのピンク（下げた量 -4.5dB）。2台なのでベースなし。
	[["cyan", "pink"], 2, {"drums": -4.5, "rest": -4.5, "pink": 0.0}],
	# 金・ピンク・灰＋茶: いちばん新しい金（下げた量 -5.0dB）。
	[["graybrown", "gold", "pink"], 3, {"drums": -5.0, "rest": -5.0, "bass": -5.0, "gold": 0.0}],
	# ダークレッド1台だけ（EX-10）: 専用の曲だけ（-2.2dB）。土台も鳴らさない。
	[["darkred"], 1, {"darkred": -2.2}],
	# 金・灰とダークレッドの3台: 色の層もベースも止めて、専用の曲だけ。
	[["gold", "darkred", "gray"], 3, {"darkred": -2.2}],
	# 4台からダークレッド1台に減った: 「残り1台」も入れない。
	[["darkred"], 4, {"darkred": -2.2}],
]
## 層の長さ（サンプル数）。依頼 B-11 で、どの層もベース曲と同じ長さにした。
const LAYER_FRAMES: int = 2016000
const HALF_FADE_SECONDS: float = 0.5
## ダークレッドが出る、エクストラの最後の面。
const SOLO_EXTRA_STAGE: int = 10
const SOLO_TYPE: String = "darkred"
const AFTER_FADE_SECONDS: float = 1.2
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 64.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _bgm: BgmLayers = null
var _label: RichTextLabel = null
## 上から順に: 層の音、決め方、1秒で変わる、専用の曲。
var _checks: Array[Check] = [Check.WAITING, Check.WAITING, Check.WAITING, Check.WAITING]
var _notes: PackedStringArray = PackedStringArray(["", "", "", ""])
var _course: RunRecord.Course = RunRecord.Course.MAIN
var _stage: int = 1
var _remaining: Array[String] = []
var _stage_count: int = 0


func _ready() -> void:
	_bgm = BgmLayers.new()
	add_child(_bgm)
	_make_hud()
	_checks[0] = _check_streams()
	_checks[1] = _check_cases()
	_checks[2] = await _check_fade()
	_checks[3] = await _check_solo()
	print("BGM の層の確認: 層の音 %s（%s） / 決め方 %s（%s） / 1秒で変わる %s（%s） / 専用の曲 %s（%s）" % [
			CHECK_PLAIN[_checks[0]], _notes[0], CHECK_PLAIN[_checks[1]], _notes[1],
			CHECK_PLAIN[_checks[2]], _notes[2], CHECK_PLAIN[_checks[3]], _notes[3]])
	_load_stage()


func _process(_delta: float) -> void:
	_label.text = ("BGM の層の確認  層の音 %s ・ 決め方 %s ・ 1秒で変わる %s ・ 専用の曲 %s\n"
			+ "%s  残り %d台（%s）  鳴っている層: %s\n"
			+ "[←][→] 面を変える ・ [E] EX-10 ・ [Space] いちばん新しい色を1台倒す ・ [R] 面の頭から") % [
			CHECK_BBCODE[_checks[0]], CHECK_BBCODE[_checks[1]], CHECK_BBCODE[_checks[2]],
			CHECK_BBCODE[_checks[3]], CourseStages.label(_course, _stage), _remaining.size(), "・".join(_remaining), _audible_layers()]


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or _checks.has(Check.WAITING):
		return
	match key.keycode:
		KEY_RIGHT:
			_leave_extra()
			_stage = _stage % _stage_count + 1
			_load_stage()
		KEY_LEFT:
			_leave_extra()
			_stage = (_stage + _stage_count - 2) % _stage_count + 1
			_load_stage()
		KEY_E:
			_course = RunRecord.Course.EXTRA
			_stage = SOLO_EXTRA_STAGE
			_load_stage()
		KEY_R:
			_load_stage()
		KEY_SPACE:
			_defeat_newest()


func _check_streams() -> Check:
	var sync: AudioStreamSynchronized = _bgm.get_sync_stream()
	var expected: int = BgmLayers.BASE_NAMES.size() + BgmLayers.COLOR_STREAMS.size() + BgmLayers.SOLO_STREAMS.size() + 1
	var ok: bool = sync.stream_count == expected
	for i: int in sync.stream_count:
		var wav: AudioStreamWAV = sync.get_sync_stream(i) as AudioStreamWAV
		ok = (ok and wav != null and Sfx.frame_count(wav) == LAYER_FRAMES
				and wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_begin == 0
				and wav.loop_end == LAYER_FRAMES - 1)
	_notes[0] = "%d 個（決まり %d 個）" % [sync.stream_count, expected]
	return Check.OK if ok else Check.NG


func _check_cases() -> Check:
	var passed: int = 0
	for case: Array in CASES:
		var types: Array[String] = []
		types.assign(case[0])
		var expected: Dictionary = case[2]
		var volumes: Dictionary[String, float] = BgmLayers.target_volumes(types, case[1])
		var ok: bool = true
		for layer_name: String in volumes:
			var want: float = expected.get(layer_name, BgmLayers.SILENT_DB)
			if not is_equal_approx(volumes[layer_name], want):
				ok = false
				push_error("%s（はじめ %d 台）の %s が %.2f dB（決まり %.2f dB）" % [
						types, case[1], layer_name, volumes[layer_name], want])
		passed += 1 if ok else 0
	_notes[1] = "%d 通り中 %d 通り合う" % [CASES.size(), passed]
	return Check.OK if passed == CASES.size() else Check.NG


## 紫がいる3台で鳴らしてから紫を倒し、紫の層が1秒かけて消えるかを見る。
func _check_fade() -> Check:
	_bgm.play(["purple", "gray", "gray"], 3)
	var start: float = _bgm.current_volume("purple")
	_bgm.update(["gray", "gray"])
	await get_tree().create_timer(HALF_FADE_SECONDS).timeout
	var middle: float = _bgm.current_volume("purple")
	await get_tree().create_timer(AFTER_FADE_SECONDS - HALF_FADE_SECONDS).timeout
	var end: float = _bgm.current_volume("purple")
	var drums_end: float = _bgm.current_volume("drums")
	_bgm.stop()
	_notes[2] = "紫の層 %.1f → 0.5秒 %.1f → 1.2秒 %.1f dB・土台 %.1f dB" % [start, middle, end, drums_end]
	var ok: bool = (is_zero_approx(start) and middle < -1.0 and middle > BgmLayers.SILENT_DB + 1.0
			and end <= BgmLayers.SILENT_DB + 0.01 and is_zero_approx(drums_end))
	return Check.OK if ok else Check.NG


## EX-10 の本物の敵で鳴らして、ダークレッドの曲だけが鳴るかを見る。
## 次に、灰2台と一緒にいるダークレッドを倒して、曲が消えて土台が戻るかを見る（ステージメイクで起きる）。
func _check_solo() -> Check:
	var data: StageData = StageLoader.load_stage(
			CourseStages.stage_path(RunRecord.Course.EXTRA, SOLO_EXTRA_STAGE))
	if data == null:
		_notes[3] = "EX-%d を読めない" % SOLO_EXTRA_STAGE
		return Check.NG
	_bgm.play(data.enemy_types, data.enemy_types.size())
	var layers: String = _audible_layers()
	var only_solo: bool = layers == "%s %.1f" % [SOLO_TYPE, BgmLayers.SOLO_GAIN_DB[SOLO_TYPE]]
	_bgm.play([SOLO_TYPE, "gray", "gray"], 3)
	_bgm.update(["gray", "gray"])
	await get_tree().create_timer(AFTER_FADE_SECONDS).timeout
	var solo_end: float = _bgm.current_volume(SOLO_TYPE)
	var drums_end: float = _bgm.current_volume("drums")
	_bgm.stop()
	_notes[3] = "EX-%d で鳴る層 %s、倒すと 曲 %.1f・土台 %.1f dB" % [SOLO_EXTRA_STAGE, layers, solo_end, drums_end]
	var ok: bool = only_solo and solo_end <= BgmLayers.SILENT_DB + 0.01 and is_zero_approx(drums_end)
	return Check.OK if ok else Check.NG


## EX-10 を聞いていたら、本編の1面目から数え直す（面の番号が、本編とエクストラで混ざらないように）。
func _leave_extra() -> void:
	if _course == RunRecord.Course.EXTRA:
		_course = RunRecord.Course.MAIN
		_stage = 1


func _load_stage() -> void:
	_stage_count = StageLoader.count_stages()
	var data: StageData = StageLoader.load_stage(CourseStages.stage_path(_course, _stage))
	_remaining.clear()
	if data != null:
		_remaining.assign(data.enemy_types)
	_bgm.play(_remaining, _remaining.size())


## いちばん新しい色の敵を1台外して、本編で敵が倒れたときと同じように層を変える。
func _defeat_newest() -> void:
	if _remaining.size() <= 1:
		return
	var newest: int = 0
	for i: int in _remaining.size():
		if BgmLayers.TYPE_ORDER.find(_remaining[i]) > BgmLayers.TYPE_ORDER.find(_remaining[newest]):
			newest = i
	_remaining.remove_at(newest)
	_bgm.update(_remaining)


func _audible_layers() -> String:
	var names: PackedStringArray = PackedStringArray()
	var all_names: Array[String] = BgmLayers.BASE_NAMES.duplicate()
	all_names.append_array(BgmLayers.COLOR_STREAMS.keys())
	all_names.append_array(BgmLayers.SOLO_STREAMS.keys())
	all_names.append(BgmLayers.LAST_ONE_NAME)
	for layer_name: String in all_names:
		var volume: float = _bgm.current_volume(layer_name)
		if volume > BgmLayers.SILENT_DB + 1.0:
			names.append("%s %.1f" % [layer_name, volume])
	return "・".join(names)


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
