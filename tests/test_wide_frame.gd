extends Node
## 横長・縦長の窓で、ゲームの画面を真ん中に置き、あまった所に飾りの枠を出すこと（WideFrame）の確認用。
## 始まるとすぐ、窓の大きさを変えながら、次のことを自動で調べて OK / NG を出す:
## ・横長（1920×1080）: 画面は横 1024 になり、左右に 96 ずつの帯ができる。部品だけの画面（難易度をえらぶ）、
##   自分の _ready で画面いっぱいに置き直す部品（ステージメイクの操作一覧）、本編の上の文字と世界（ステージ）が、
##   どれも真ん中の 832×576 に出る。帯は、画像でも図形でも描ける
## ・縦長（1248×1080）: 上下に帯ができ、部品も上下の真ん中に出る
## ・もとの形（1248×864）: 帯はなく、部品はいままでと同じ所に出る
## 調べ終わると横長の窓にもどすので、枠の見た目を目で確かめられる。

enum Check { WAITING, OK, NG }

const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
const MENU_SCENE: PackedScene = preload("res://scenes/ui/difficulty_select.tscn")
## 仕様書 4-1 の画面の大きさ（832×576）。本体の定数ではなく仕様書の値とくらべる。
const SPEC_GAME_SIZE: Vector2 = Vector2(832.0, 576.0)
const WIDE_WINDOW: Vector2i = Vector2i(1920, 1080)
const TALL_WINDOW: Vector2i = Vector2i(1248, 1080)
const NORMAL_WINDOW: Vector2i = Vector2i(1248, 864)
## 1920×1080 では、縦 576 に合わせると横は 1024。左右の帯は (1024 - 832) / 2 = 96。
const WIDE_VISIBLE: Vector2 = Vector2(1024.0, 576.0)
## 1248×1080 では、横 832 に合わせると縦は 720。上下の帯は (720 - 576) / 2 = 72。
const TALL_VISIBLE: Vector2 = Vector2(832.0, 720.0)
## 本編の左上の文字（main.tscn の StatusLabel）の、ゲームの画面の中での位置。
const STATUS_POSITION: Vector2 = Vector2(8.0, 4.0)
const SETTLE_FRAMES: int = 3
const EPSILON: float = 0.5
## 見える広さは、窓の大きさを整数の倍率で割るため 1 px ほどずれることがある（1248×1080 で縦 719 など）。
const VIEW_EPSILON: float = 1.5
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)

var _label: Label = null
var _menu: Control = null
var _help_layer: CanvasLayer = null
var _help: Control = null
var _main: Node = null


func _ready() -> void:
	_label = Label.new()
	_label.position = LABEL_POSITION
	add_child(_label)
	WideFrame.install(get_tree())
	await _settle()
	_menu = MENU_SCENE.instantiate() as Control
	get_tree().root.add_child(_menu)
	_help_layer = CanvasLayer.new()
	add_child(_help_layer)
	_help = StageMakerHelp.new()
	_help_layer.add_child(_help)
	_main = MAIN_SCENE.instantiate()
	add_child(_main)
	var wide: Check = _result(await _check_size(WIDE_WINDOW, WIDE_VISIBLE, 2), "横長")
	var tall: Check = _result(await _check_size(TALL_WINDOW, TALL_VISIBLE, 2), "縦長")
	var normal: Check = _result(await _check_size(NORMAL_WINDOW, SPEC_GAME_SIZE, 0), "もとの形")
	var shapes: Check = _result(await _check_shapes(), "図形の枠")
	_label.text = "横長の窓の枠の確認: 横長 %s / 縦長 %s / もとの形 %s / 図形の枠 %s" % [
			CHECK_PLAIN[wide], CHECK_PLAIN[tall], CHECK_PLAIN[normal], CHECK_PLAIN[shapes]]
	print(_label.text)
	get_window().size = WIDE_WINDOW


func _exit_tree() -> void:
	VisualStyle.use_images = true
	if is_instance_valid(_menu):
		_menu.queue_free()


## 窓を window にして、見える広さが visible になり、帯が band_count 本でき、部品と世界が真ん中の箱に出るか。
func _check_size(window: Vector2i, visible: Vector2, band_count: int) -> bool:
	get_window().size = window
	await _settle()
	var seen: Vector2 = get_viewport().get_visible_rect().size
	# 箱は、実際に見えている広さの真ん中（見える広さの 1 px ほどのずれに合わせる）。
	var game: Rect2 = Rect2((seen - SPEC_GAME_SIZE) * 0.5, SPEC_GAME_SIZE)
	var bands: Array[Rect2] = _frame().band_rects()
	var status: Control = _main.get_node("Hud/StatusLabel") as Control
	# 世界の左上（0, 0）が、画面のどこに映っているか（カメラが真ん中を映すので、箱の左上に来るはず）。
	var world_origin: Vector2 = _main.get_viewport().get_canvas_transform() * Vector2.ZERO
	var checks: Dictionary[String, bool] = {
		"見える広さ": seen.distance_to(visible) < VIEW_EPSILON,
		"帯の数": bands.size() == band_count,
		"帯がゲームの画面にかからない": bands.all(func(band: Rect2) -> bool:
			return not band.grow(-EPSILON).intersects(game)),
		"部品だけの画面": _same_rect(_menu.get_global_rect(), game),
		"あとで置き直す部品": _same_rect(_help.get_global_rect(), game),
		"本編の文字": status.get_global_rect().position.distance_to(game.position + STATUS_POSITION) < EPSILON,
		"本編の世界": world_origin.distance_to(game.position) < EPSILON,
	}
	var failed: Array[String] = []
	for key: String in checks:
		if not checks[key]:
			failed.append(key)
	if not failed.is_empty():
		print("  %s: NG の項目 %s（見える広さ %s・帯 %d 本・難易度の画面 %s・操作一覧 %s・文字 %s・世界の左上 %s）" % [
				window, ", ".join(failed), seen, bands.size(), _menu.get_global_rect(),
				_help.get_global_rect(), status.get_global_rect().position, world_origin])
	return failed.is_empty()


## 画像を使わないとき（図形だけ）も、横長の窓で枠を描けるか（エラーを出さずに描き終わるか）。
func _check_shapes() -> bool:
	VisualStyle.use_images = false
	get_window().size = WIDE_WINDOW
	await _settle()
	var painter: Control = _frame().get_node("Painter") as Control
	painter.queue_redraw()
	await _settle()
	VisualStyle.use_images = true
	painter.queue_redraw()
	return painter.is_visible_in_tree() and _frame().band_rects().size() == 2


func _frame() -> WideFrame:
	return get_tree().root.get_node("WideFrame") as WideFrame


func _same_rect(a: Rect2, b: Rect2) -> bool:
	return a.position.distance_to(b.position) < EPSILON and a.size.distance_to(b.size) < EPSILON


func _settle() -> void:
	for i: int in SETTLE_FRAMES:
		await get_tree().process_frame


func _result(ok: bool, label: String) -> Check:
	if not ok:
		print("  %s: NG" % label)
	return Check.OK if ok else Check.NG
