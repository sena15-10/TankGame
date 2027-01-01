extends Node
## 画面まわり（上の列 StatusBar・開始などの帯 StageBanner・リザルトの板と次のメダル）の確認用。
## 本編を中で動かし、絵にわたす中身と、場面ごとの帯を自動で確かめる。終わったら、5 面からふつうに遊べる。

const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const TEST_STAGE: int = 5
const SAVE_PATH: String = "user://test_stage_banner_save.cfg"
const RECORD_PATH: String = "user://test_stage_banner_records.cfg"
const LABEL_POSITION: Vector2 = Vector2(8.0, 540.0)
const SETTLE_FRAMES: int = 3

var _main: Node2D = null
var _label: Label = null


func _ready() -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_label = Label.new()
	_label.position = LABEL_POSITION
	layer.add_child(_label)
	GameStart.mode = GameStart.Mode.STAGE_SELECT
	GameStart.stage_number = TEST_STAGE
	_main = MAIN_SCENE.instantiate() as Node2D
	_main.set("save_path", SAVE_PATH)
	_main.set("record_path", RECORD_PATH)
	add_child(_main)
	await _settle()
	var results: PackedStringArray = []
	results.append("面の呼び方 %s" % _mark(_check_split()))
	results.append("次のメダル %s" % _mark(_check_goals()))
	results.append("開始 %s" % _mark(_check_intro()))
	results.append("上の列 %s" % _mark(await _check_bar()))
	results.append("帯 %s" % _mark(await _check_banners()))
	results.append("リザルト %s" % _mark(await _check_result()))
	_label.text = "画面まわりの確認: " + "   ".join(results)
	print(_label.text)


func _check_split() -> bool:
	return (HudArt.split_label("STAGE 5") == PackedStringArray(["STAGE", "05"])
			and HudArt.split_label("EX-3") == PackedStringArray(["EX", "03"])
			and HudArt.split_label("たろうの面 2").is_empty() and HudArt.split_label("").is_empty())


## 例: 5 面で終わる（4 面クリア）→ 銅まで。銅を持っていれば銀まで。全クリアなら次はない。
func _check_goals() -> bool:
	var main_course: RunRecord.Course = RunRecord.Course.MAIN
	var normal: Difficulty.Level = Difficulty.Level.NORMAL
	var medals: Medals = Medals.new(RECORD_PATH)
	var first: bool = medals.next_goal(main_course, 4, 50, normal) == [Medals.BRONZE_CLEARED_STAGES, "銅メダル"]
	medals.levels[Medals.Kind.BRONZE] = normal
	var skipped: bool = medals.next_goal(main_course, 4, 50, normal) == [Medals.SILVER_CLEARED_STAGES, "銀メダル"]
	# 星を増やせる、もっと難しい難易度では、持っているメダルもまた目標になる。
	var again: bool = medals.next_goal(main_course, 4, 50, Difficulty.Level.HARD)[1] == "銅メダル"
	var none: bool = medals.next_goal(main_course, 50, 50, normal).is_empty()
	var extra: bool = medals.next_goal(RunRecord.Course.EXTRA, 2, 10, normal) == [10, "プラチナ勲章"]
	return first and skipped and again and none and extra


func _check_intro() -> bool:
	var intro: StageIntro = _main.get_node("Hud/StageIntro") as StageIntro
	var row: Rect2 = intro._row.get_rect()
	return (_banner()._kind == StageBanner.Kind.INTRO and _banner().visible and StageBanner.SIDE_AREA.encloses(row)
			and not _banner().number_rect().intersects(row) and is_zero_approx(_message().self_modulate.a))


func _check_bar() -> bool:
	while not _message().text.is_empty():
		await get_tree().process_frame
	await _settle()
	var world: World = _main.get_node("World") as World
	var bar: StatusBar = _main.get_node("Hud/StatusLabel/StatusBar") as StatusBar
	var before: bool = bar._alive.size() == world.enemies_left and not bar._alive.has(false) and bar._lives == 3
	world.get_enemies()[0].take_hit()
	await _settle()
	return before and not _banner().visible and bar._alive.count(false) == 1 and not bar._alive[0]


func _check_banners() -> bool:
	_main.call("_show_clear", 1)
	await _settle()
	var clear: bool = _banner()._kind == StageBanner.Kind.CLEAR and _message().text == "CLEAR"
	_main.call("_show_miss")
	await _settle()
	return clear and _banner()._kind == StageBanner.Kind.MISS


## PC では、着いた面を左に大きく出して、記録の行は隠す。次のメダルの線は、記録に入るゲームだけに出す。
func _check_result() -> bool:
	(_main.get_node("PhaseTimer") as Timer).stop()
	_main.call("_show_result")
	await _settle()
	var screen: ResultScreen = _main.get_node("Hud/ResultScreen") as ResultScreen
	var big: bool = screen._panel.number == PackedStringArray(["STAGE", "05"]) and not screen._stage_value.visible
	var hidden: bool = not screen._medal_progress.visible
	_main.set("_counts_as_run", true)
	_main.call("_show_result")
	await _settle()
	return big and hidden and screen._medal_progress.visible and screen._medal_progress._cleared == TEST_STAGE - 1


func _banner() -> StageBanner:
	return _main.get_node("Hud/StageBanner") as StageBanner


func _message() -> Label:
	return _main.get_node("Hud/MessageLabel") as Label


func _settle() -> void:
	for i: int in SETTLE_FRAMES:
		await get_tree().process_frame


func _mark(ok: bool) -> String:
	return "OK" if ok else "NG"
