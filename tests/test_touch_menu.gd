extends Node
## タッチで遊ぶときの、重ねる画面の共通の部品（TouchMenuKit・TouchMenuLook）と、人数・難易度の画面の確認用。
## 始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・人数を飛ばす: タッチでパッドがなく、「Wi-Fi で2人」も使えないとき（スマホのブラウザ）、「はじめから」で人数の画面を出さずに難易度の画面を出す。
## 　難易度の画面の「もどる」で、人数の画面も通りこしてタイトルまでもどる
## ・もどる: 左の帯の中に大きな「もどる」が出て、元の「もどる」とキーの操作の説明は隠れる
## ・大きさ: 難易度のボタンが高さ 76 以上・文字 30・すきま 22。幕が窓ぜんぶをおおい、濃い
## ・押せない時間: 開いてすぐは、指で押しても決まらず、うすく見える。少したつと濃くなり、押すと決まる
## ・前回: 選ぶ前は印がない。一度選ぶと、次に開いたとき、その難易度だけに ✓ と「前回」が付く
## ・PC にもどす: マウスを使ったことにすると、大きさ・すきま・見た目・幕・隠したものが、タッチにする前と
## 　まったく同じにもどり、タッチ用に足した部品は隠れる。人数の画面も、いつもどおり出る
## タッチかどうかは、画面をさわったときと同じく TouchControls.active で切りかえる（ここではパッドをつながない）。

enum Check { WAITING, OK, NG }

const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
## 横長のスマホ（左右の帯が広い）。
const WIDE_WINDOW: Vector2i = Vector2i(2340, 1080)
## 本物の設定とセーブのファイルを書きかえないよう、確かめる間だけ使うファイル。
const SETTINGS_PATH: String = "user://test_touch_menu_settings.cfg"
const SAVE_PATH: String = "user://test_touch_menu_save.cfg"
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)
## 押せない時間が終わったと言える時間（秒）。
const AFTER_LOCK_SECONDS: float = TouchMenuKit.LOCK_SECONDS + 0.15
const MIN_BUTTON_HEIGHT: float = 76.0
## タッチになったときに、重ねる画面へ足す部品（PC にもどしたら隠れていること）。
const TOUCH_PARTS: Array[String] = ["TouchBackButton", "TouchBackCaption", "TouchLockBlocker"]

var _label: Label = null
var _title: Title = null
var _difficulty: DifficultySelect = null
var _players: PlayerSelect = null
## 難易度の画面で決まった難易度（決まった順）。
var _selected: Array[Difficulty.Level] = []
## はじめて開いたときの印の数（選ぶ前なので 0 のはず）。
var _first_marks: int = -1


func _ready() -> void:
	# 結果の文字は、タイトル画面より手前に出す。
	process_mode = Node.PROCESS_MODE_ALWAYS
	TouchControls.active = false
	get_window().size = WIDE_WINDOW
	_title = TITLE_SCENE.instantiate() as Title
	# 確認用シーンに残って結果を見られるよう、ほかの画面へは移らない設定にする。
	_title.game_scene_path = ""
	_title.stage_maker_scene_path = ""
	_title.tutorial_scene_path = ""
	_title.settings_path = SETTINGS_PATH
	_title.save_path = SAVE_PATH
	# 本物と同じく窓のいちばん上に置く（WideFrame がゲームの画面の箱に合わせるため）。
	get_tree().root.add_child.call_deferred(_title)
	var layer: CanvasLayer = CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	_label = Label.new()
	_label.position = LABEL_POSITION
	layer.add_child(_label)
	await _frames(6)
	_difficulty = _title.get_node("DifficultySelect") as DifficultySelect
	_players = _title.get_node("PlayerSelect") as PlayerSelect
	_difficulty.difficulty_selected.connect(func(level: Difficulty.Level) -> void: _selected.append(level))
	var before: Array = _snapshot()
	TouchControls.active = true
	await _frames(3)
	PlayerSelect.wifi_available = false
	var skip: Check = _result(await _check_skip(), "人数を飛ばす")
	var back: Check = _result(await _check_back(), "もどる")
	var size: Check = _result(_check_size(), "大きさ")
	var lock: Check = _result(await _check_lock(), "押せない時間")
	var previous: Check = _result(await _check_previous(), "前回")
	PlayerSelect.wifi_available = true
	var pc: Check = _result(await _check_pc(before), "PC にもどす")
	_label.text = "タッチの重ねる画面の確認: 人数を飛ばす %s / もどる %s / 大きさ %s / 押せない時間 %s / 前回 %s / PC にもどす %s" % [
			CHECK_PLAIN[skip], CHECK_PLAIN[back], CHECK_PLAIN[size], CHECK_PLAIN[lock], CHECK_PLAIN[previous],
			CHECK_PLAIN[pc]]
	print(_label.text)
	for path: String in [SETTINGS_PATH, SAVE_PATH]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _check_skip() -> bool:
	_title._on_start_button_pressed()
	await _frames(2)
	var skipped: bool = not _players.visible and _difficulty.visible
	_first_marks = _kit().look._marks.size()
	await _wait(AFTER_LOCK_SECONDS)
	_touch_back().pressed.emit()
	await _frames(2)
	var to_title: bool = not _players.visible and not _difficulty.visible
	if not (skipped and to_title):
		print("  人数を飛ばす: 難易度の画面へ %s・もどるでタイトルへ %s" % [skipped, to_title])
	return skipped and to_title


func _check_back() -> bool:
	_title._on_start_button_pressed()
	await _frames(2)
	var back: Button = _touch_back()
	var caption: Label = _difficulty.get_node("TouchBackCaption") as Label
	# 重ねる画面の中の位置は、ゲームの画面の座標（左の帯は 0 より左）。
	var band: float = WideFrame.game_rect(get_viewport()).position.x
	var rect: Rect2 = Rect2(back.position, back.size)
	var in_band: bool = rect.position.x >= -band and rect.end.x <= 0.0 and rect.position.y >= 0.0 \
			and rect.size.x >= TouchMenuKit.BACK_SIZE.x and rect.size.y >= TouchMenuKit.BACK_SIZE.y
	var hidden: bool = not (_difficulty.get_node("Content/BackButton") as CanvasItem).visible \
			and not (_difficulty.get_node("Content/HintLabel") as CanvasItem).visible
	if not (back.visible and caption.visible and in_band and hidden):
		print("  もどる: 出ている %s・字幕 %s・左の帯の中 %s・元のものを隠す %s" % [back.visible, caption.visible,
				in_band, hidden])
	return back.visible and caption.visible and in_band and hidden


func _check_size() -> bool:
	var list: VBoxContainer = _difficulty.get_node("%LevelList") as VBoxContainer
	var big: bool = list.get_theme_constant("separation") == DifficultySelect.TOUCH_SEPARATION
	for button: Button in _level_buttons():
		big = big and button.size.y >= MIN_BUTTON_HEIGHT \
				and button.get_theme_font_size("font_size") == DifficultySelect.TOUCH_FONT_SIZE
	var dimmer: ColorRect = _difficulty.get_node("Dimmer") as ColorRect
	var dim_rect: Rect2 = Rect2(dimmer.get_global_transform_with_canvas().origin, dimmer.size).grow(0.5)
	var view: Rect2 = Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	# 色の濃さは細かい桁が少しずれる（0.95 が 0.9499…）ので、少しゆるめてくらべる。
	var dim: bool = dim_rect.encloses(view) and dimmer.color.a >= TouchMenuKit.DIM_ALPHA - 0.001
	if not (big and dim):
		print("  大きさ: ボタン %s・幕 %s（幕 %s・窓 %s・濃さ %.2f）" % [big, dim, dim_rect, view, dimmer.color.a])
	return big and dim


func _check_lock() -> bool:
	_touch_back().pressed.emit()
	await _frames(2)
	_selected.clear()
	_title._on_start_button_pressed()
	await _frames(2)
	var content: CanvasItem = _difficulty.get_node("Content") as CanvasItem
	var faded: bool = content.modulate.a < 1.0 and _kit().is_locked()
	var hard: Button = _level_buttons()[Difficulty.Level.HARD]
	await _tap(hard)
	var blocked: bool = _selected.is_empty() and _difficulty.visible
	await _wait(AFTER_LOCK_SECONDS)
	var clear: bool = is_equal_approx(content.modulate.a, 1.0) and not _kit().is_locked()
	await _tap(hard)
	var chosen: bool = _selected.size() == 1 and _selected[0] == Difficulty.Level.HARD
	if not (faded and blocked and clear and chosen):
		print("  押せない時間: うすい %s・押しても決まらない %s・濃くなる %s・あとで押すと決まる %s" % [faded, blocked,
				clear, chosen])
	return faded and blocked and clear and chosen


func _check_previous() -> bool:
	_title._on_start_button_pressed()
	await _frames(2)
	var marks: Dictionary[Button, String] = _kit().look._marks
	var hard: Button = _level_buttons()[Difficulty.Level.HARD]
	var marked: bool = marks.size() == 1 and marks.get(hard, "") == DifficultySelect.PREVIOUS_NOTE
	if not (_first_marks == 0 and marked):
		print("  前回: 選ぶ前は印なし %s・選んだものに印 %s" % [_first_marks == 0, marked])
	return _first_marks == 0 and marked


func _check_pc(before: Array) -> bool:
	await _wait(AFTER_LOCK_SECONDS)
	_touch_back().pressed.emit()
	await _frames(2)
	TouchControls.active = false
	await _frames(3)
	var after: Array = _snapshot()
	var same: bool = after == before
	for host: Control in [_players, _difficulty] as Array[Control]:
		for path: String in TOUCH_PARTS:
			var part: CanvasItem = host.get_node_or_null(path) as CanvasItem
			same = same and (part == null or not part.visible)
	_title._on_start_button_pressed()
	await _frames(2)
	var players_shown: bool = _players.visible and not _difficulty.visible
	(_players.get_node("%BackButton") as Button).pressed.emit()
	await _frames(2)
	if not (same and players_shown):
		print("  PC にもどす: 元と同じ %s・人数の画面が出る %s" % [same, players_shown])
		if not same:
			print("    前: %s\n    後: %s" % [before, after])
	return same and players_shown


## 人数・難易度の画面の、PC の並べ方を、あとでくらべられる形で書き出す。
func _snapshot() -> Array:
	var values: Array = []
	for host: Control in [_players, _difficulty] as Array[Control]:
		var dimmer: ColorRect = host.get_node("Dimmer") as ColorRect
		values.append([host.theme, dimmer.color, dimmer.offset_left, dimmer.offset_top, dimmer.offset_right,
				dimmer.offset_bottom, (host.get_node("Content") as CanvasItem).modulate])
		for node: Node in host.find_children("*", "Control", true, false):
			var control: Control = node as Control
			if String(control.name) in TOUCH_PARTS:
				continue
			values.append([control.name, control.visible, control.custom_minimum_size,
					control.has_theme_font_size_override("font_size"), control.get_theme_font_size("font_size"),
					control.get_theme_constant("separation")])
	return values


func _kit() -> TouchMenuKit:
	return _difficulty.get_node("TouchMenuKit") as TouchMenuKit


func _touch_back() -> Button:
	return _difficulty.get_node("TouchBackButton") as Button


func _level_buttons() -> Array[Button]:
	var buttons: Array[Button] = []
	buttons.assign((_difficulty.get_node("%LevelList") as Node).get_children())
	return buttons


## control のまん中を、指で押して離す（窓の位置で知らせる。Godot がマウスのふりの知らせも作る）。
func _tap(control: Control) -> void:
	var center: Vector2 = control.get_global_transform_with_canvas() * (control.size * 0.5)
	for pressed: bool in [true, false]:
		var touch: InputEventScreenTouch = InputEventScreenTouch.new()
		touch.position = get_tree().root.get_final_transform() * center
		touch.pressed = pressed
		Input.parse_input_event(touch)
		await _frames(2)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _result(ok: bool, label: String) -> Check:
	if not ok:
		print("  %s: NG" % label)
	return Check.OK if ok else Check.NG
