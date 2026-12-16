extends Node
## メダル（Medals・MedalRow）の確認用。始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・条件: 本編 19 面クリアは無し、20 面で銅、30 面で銀、40 面で金、全クリアでプラチナ、ミス 5 回以内の全クリアで虹も。
##   エクストラの全クリアでプラチナ勲章、ノーミスなら虹勲章も
## ・記録: 新しくもらう・前より難しい難易度で星が増える（昇格）ときだけ返して書く。星は減らない。
##   通しの記録（[main]）の欄を消さない。無い・壊れた・知らない難易度の値は「持っていない」
## ・リザルト: 「銅メダル ★★★に昇格！」「銀・金メダル★★★ 獲得！」のように、昇格と獲得を 1 行ずつにまとめて、
##   記録更新の下に出す
## 画面には、リザルトの見本と、メダルの並び（左: 何も持っていない、右: いろいろ持っている。
## それぞれ上の段が本編の丸いメダル、下の段がエクストラの星形の勲章）を出す。
## 下の並びのメダルにマウスを重ねると、名前ともらい方が出る。
## 本物の記録（user://records.cfg）は使わない。確認用のファイルは、終わったら消す。

enum Check { WAITING, OK, NG }

const RESULT_SCENE: PackedScene = preload("res://scenes/ui/result_screen.tscn")
const TEST_PATH: String = "user://test_medals.cfg"
## 手で書きかえられたような記録と、読んだあとに銅メダルを持っているか。
const BROKEN_FILES: Dictionary[String, bool] = {
	"[medals]\nbronze=\"hard\"\n": true,
	"[medals]\nbronze=\"very_hard\"\n": false,
	"[medals]\nbronze=3\n": false,
	"[medals]\nbronze=\"\"\n": false,
	"こわれた": false,
}
## 見本の並びを置く位置（何も持っていない並び、いろいろ持っている並び）と、本編の段とエクストラの段の間。
const ROW_POSITIONS: Array[Vector2] = [Vector2(16.0, 16.0), Vector2(616.0, 16.0)]
const ROW_SIZE: Vector2 = Vector2(200.0, 56.0)
const EXTRA_ROW_OFFSET: Vector2 = Vector2(0.0, 60.0)
const PANEL_LAYER: int = 2
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _label: RichTextLabel = null
## 上から順に: 条件、記録、リザルト。
var _checks: Array[Check] = [Check.WAITING, Check.WAITING, Check.WAITING]


func _ready() -> void:
	_make_hud()
	_checks[0] = _result(_check_conditions())
	_checks[1] = _result(_check_records())
	_checks[2] = _result(_check_result_screen())
	_make_rows()
	DirAccess.remove_absolute(TEST_PATH)
	print("メダルの確認: " + _summary(CHECK_PLAIN))


func _process(_delta: float) -> void:
	_label.text = "メダルの確認\n" + _summary(CHECK_BBCODE)


func _summary(words: Array[String]) -> String:
	return "条件 %s   記録 %s   リザルト %s" % [words[_checks[0]], words[_checks[1]], words[_checks[2]]]


func _result(ok: bool) -> Check:
	return Check.OK if ok else Check.NG


func _check_conditions() -> bool:
	var cases: Array[Array] = [
		# [クリアした面, 全クリアか, ミス, 期待するメダル]
		[19, false, 0, []],
		[20, false, 9, [Medals.Kind.BRONZE]],
		[34, false, 0, [Medals.Kind.BRONZE, Medals.Kind.SILVER]],
		[49, false, 0, [Medals.Kind.BRONZE, Medals.Kind.SILVER, Medals.Kind.GOLD]],
		[50, true, 6, [Medals.Kind.BRONZE, Medals.Kind.SILVER, Medals.Kind.GOLD, Medals.Kind.PLATINUM]],
		[50, true, 5, [Medals.Kind.BRONZE, Medals.Kind.SILVER, Medals.Kind.GOLD, Medals.Kind.PLATINUM,
				Medals.Kind.RAINBOW]],
	]
	var ok: bool = true
	for case: Array in cases:
		var got: Array[Medals.Kind] = Medals.earned_in_main(case[0], case[1], case[2])
		if got != _kinds(case[3]):
			push_error("本編 %s のメダルが %s になった" % [str(case), str(got)])
			ok = false
	ok = ok and Medals.earned_in_extra(false, 0).is_empty()
	ok = ok and Medals.earned_in_extra(true, 1) == _kinds([Medals.Kind.EXTRA_PLATINUM])
	ok = ok and Medals.earned_in_extra(true, 0) == _kinds([Medals.Kind.EXTRA_PLATINUM, Medals.Kind.EXTRA_RAINBOW])
	ok = ok and Medals.display_name(Medals.Kind.SILVER) == "銀メダル" and Medals.display_name(Medals.Kind.EXTRA_RAINBOW) == "虹勲章"
	var extra_news: Array[String] = Medals.news_lines(
			_kinds([Medals.Kind.EXTRA_PLATINUM, Medals.Kind.EXTRA_RAINBOW]), Difficulty.Level.NORMAL, {})
	ok = ok and extra_news == _strings(["プラチナ・虹勲章★★ 獲得！"])
	ok = ok and Medals.stars_text(Difficulty.Level.EASY) == "★" and Medals.stars_text(Difficulty.Level.HARD) == "★★★"
	ok = ok and Medals.how_to_get(Medals.Kind.BRONZE) == "本編を20面クリア"
	return ok


func _check_records() -> bool:
	DirAccess.remove_absolute(TEST_PATH)
	# 通しの記録を先に書いておき、メダルを書いても消えないことを確かめる。
	var record: RunRecord = RunRecord.new(RunRecord.Course.MAIN, TEST_PATH)
	record.read()
	record.record_run(Difficulty.Level.NORMAL, 30, false)
	var medals: Medals = _read()
	var both: Array[Medals.Kind] = [Medals.Kind.BRONZE, Medals.Kind.SILVER]
	var ok: bool = medals.levels.is_empty()
	# ふつうで銅・銀 → 両方もらう。やさしいで同じ → 何も変わらない。むずかしいで銅だけ → 銅が昇格。
	ok = ok and medals.award(both, Difficulty.Level.NORMAL) == both
	ok = ok and medals.award(both, Difficulty.Level.EASY).is_empty()
	ok = ok and medals.award(both, Difficulty.Level.NORMAL).is_empty()
	ok = ok and medals.award(_kinds([Medals.Kind.BRONZE]), Difficulty.Level.HARD) == _kinds([Medals.Kind.BRONZE])
	var loaded: Medals = _read()
	ok = (ok and loaded.levels.get(Medals.Kind.BRONZE) == Difficulty.Level.HARD
			and loaded.levels.get(Medals.Kind.SILVER) == Difficulty.Level.NORMAL
			and not loaded.has_medal(Medals.Kind.GOLD))
	var reread: RunRecord = RunRecord.new(RunRecord.Course.MAIN, TEST_PATH)
	reread.read()
	ok = ok and reread.reached_stages[Difficulty.Level.NORMAL] == 30
	for text: String in BROKEN_FILES:
		var file: FileAccess = FileAccess.open(TEST_PATH, FileAccess.WRITE)
		file.store_string(text)
		file.close()
		if _read().has_medal(Medals.Kind.BRONZE) != BROKEN_FILES[text]:
			push_error("壊れたメダルの記録の読み方がちがう: " + text.c_escape())
			ok = false
	return ok


func _check_result_screen() -> bool:
	var result: ResultScreen = RESULT_SCENE.instantiate()
	add_child(result)
	var before: Dictionary[Medals.Kind, Difficulty.Level] = {Medals.Kind.BRONZE: Difficulty.Level.EASY}
	var info: ResultScreen.RunInfo = ResultScreen.RunInfo.new()
	info.counted = true
	info.title_name = RunTitles.name_for(50, true)
	info.new_record = true
	info.medal_news = Medals.news_lines(
			_kinds([Medals.Kind.BRONZE, Medals.Kind.SILVER, Medals.Kind.GOLD]), Difficulty.Level.HARD, before)
	var stats: GameStats = GameStats.new()
	stats.reached_stage = 50
	stats.cleared_all = true
	result.show_result(stats, info)
	var note: Label = result.get_node("%RunNoteLabel")
	var expected: String = "記録更新！\n銅メダル ★★★に昇格！\n銀・金メダル★★★ 獲得！"
	if note.text != expected:
		push_error("リザルトのお知らせが「%s」になった" % note.text.c_escape())
		return false
	return note.visible


func _make_rows() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = PANEL_LAYER
	add_child(hud)
	var samples: Array[Medals] = [Medals.new(TEST_PATH), Medals.new(TEST_PATH)]
	samples[1].levels = {
		Medals.Kind.BRONZE: Difficulty.Level.HARD,
		Medals.Kind.SILVER: Difficulty.Level.NORMAL,
		Medals.Kind.GOLD: Difficulty.Level.EASY,
		Medals.Kind.RAINBOW: Difficulty.Level.HARD,
		Medals.Kind.EXTRA_RAINBOW: Difficulty.Level.NORMAL,
	}
	for index: int in samples.size():
		for show_extra: bool in [false, true]:
			var row: MedalRow = MedalRow.new()
			row.show_extra = show_extra
			row.position = ROW_POSITIONS[index] + (EXTRA_ROW_OFFSET if show_extra else Vector2.ZERO)
			row.size = ROW_SIZE
			hud.add_child(row)
			row.set_medals(samples[index])


## ふつうの配列を、メダルの種類の配列にする（award に渡したり、結果とくらべたりするため）。
func _kinds(list: Array) -> Array[Medals.Kind]:
	var kinds: Array[Medals.Kind] = []
	kinds.assign(list)
	return kinds


func _strings(list: Array) -> Array[String]:
	var strings: Array[String] = []
	strings.assign(list)
	return strings


func _read() -> Medals:
	var medals: Medals = Medals.new(TEST_PATH)
	medals.read()
	return medals


func _make_hud() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = PANEL_LAYER
	add_child(hud)
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), PANEL_HEIGHT)
	panel.position = Vector2(0.0, float(Constants.STAGE_ROWS * Constants.TILE_SIZE) - PANEL_HEIGHT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.position = panel.position + Vector2(TEXT_MARGIN, 2.0)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, 2.0)
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)
