extends Node
## 「面をえらぶ（テスト用）」の確認用。タイトル画面を出し、次のことを自動で調べて OK / NG を出す:
## ・ボタン: エディタから動かすと、左下に「面をえらぶ（テスト用）」が出る。タイトルの5つの並び（Menu。「ロード」は、つづきがないので出ない）には入らない
## ・面のボタン: 押すと、ステージファイルの数だけ「1」「2」…のボタンが並び、最初の面が選ばれている
## ・もどる: 「もどる」でタイトルの5つの並びに戻る
## ・選んだ面: 面のボタンを押して難易度を選ぶと、その面が GameStart に入る
## ・ゲーム: ゲームの画面が、選んだ面から始まる。リザルトの「やり直す」も、同じ面から始める
## ・はじめから: 「はじめから」を押して難易度を選ぶと、1面に戻る
## 人数は「1人」、難易度は「ふつう」を選ぶ（くわしい確認は test_player_select と test_difficulty_select）。
## 確認用なので、ボタンを押してもゲームの画面には移らない（ゲームは、この中に作って確かめる）。

enum Check { WAITING, OK, NG }

const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const GAME_SCENE: PackedScene = preload("res://scenes/main.tscn")
## 選んでみる面。面がそれより少なければ、最後の面を選ぶ。
const PICK_STAGE: int = 25
const MENU_BUTTONS: int = 5
## 本物のセーブの代わりに読むファイル（作らないので、いつも「まだ何もクリアしていない」になる）。
const TEST_SAVE_PATH: String = "user://test_stage_select_save.cfg"
## 面や「はじめから」のあとに選ぶ難易度のボタンの文字（仕様書 4-5）。
const NORMAL_LABEL: String = "ふつう"
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _title: Title = null
var _label: RichTextLabel = null
var _checks: Dictionary[String, Check] = {
	"ボタン": Check.WAITING, "面のボタン": Check.WAITING, "もどる": Check.WAITING,
	"選んだ面": Check.WAITING, "ゲーム": Check.WAITING, "はじめから": Check.WAITING,
}
var _notes: Dictionary[String, String] = {}
var _selected_signal: int = 0


func _ready() -> void:
	_title = TITLE_SCENE.instantiate() as Title
	# 確認用シーンに残って結果を見られるよう、ゲームへは移らない設定にする。
	_title.game_scene_path = ""
	# 本編をクリア済みの人が動かしても、「エクストラ」が増えてボタンの数が変わらないように。
	_title.save_path = TEST_SAVE_PATH
	# 本物のステージ集の進み具合で、「ロード」が出たり消えたりしないように。
	_title.stage_sets_folder = "user://test_no_stage_sets"
	_title.stage_set_record_path = "user://test_no_stage_set_records.cfg"
	add_child(_title)
	_title.stage_selected.connect(func(stage_number: int) -> void: _selected_signal = stage_number)
	_make_hud()
	await get_tree().process_frame
	await _run_checks()


func _process(_delta: float) -> void:
	var parts: PackedStringArray = PackedStringArray()
	for key: String in _checks:
		parts.append("%s %s" % [key, CHECK_BBCODE[_checks[key]]])
	_label.text = "面えらび（テスト用）の確認   %s\n%s" % [_note_text(), "   ".join(parts)]


func _run_checks() -> void:
	var menu: Control = _title.get_node("Menu") as Control
	var select_button: Button = _title.get_node("%StageSelectButton") as Button
	# 隠れているボタン（本編をクリアするまで出ない「エクストラ」と、つづきがないと出ない「ロード」）は数えない。
	var menu_buttons: int = 0
	for button: Button in menu.find_children("*", "Button", true, false):
		menu_buttons += 1 if button.visible else 0
	_record("ボタン", select_button.visible and select_button.get_parent() != menu
			and menu_buttons == MENU_BUTTONS, "Menu のボタン %d 個" % menu_buttons)

	select_button.pressed.emit()
	await get_tree().process_frame
	var grid: GridContainer = _title.get_node("%StageGrid") as GridContainer
	var stage_count: int = StageLoader.count_stages()
	var texts_ok: bool = grid.get_child_count() == stage_count and stage_count > 0
	for index: int in grid.get_child_count():
		if (grid.get_child(index) as Button).text != str(index + 1):
			texts_ok = false
	var first_focused: bool = stage_count > 0 and (grid.get_child(0) as Button).has_focus()
	_record("面のボタン", texts_ok and first_focused and not menu.visible,
			"面のボタン %d 個・面のファイル %d 個" % [grid.get_child_count(), stage_count])

	(_title.get_node("%BackButton") as Button).pressed.emit()
	_record("もどる", menu.visible and not (_title.get_node("%StageSelectPanel") as Control).visible, "")

	var pick: int = mini(PICK_STAGE, stage_count)
	select_button.pressed.emit()
	(grid.get_child(pick - 1) as Button).pressed.emit()
	_press_difficulty(NORMAL_LABEL)
	_record("選んだ面", GameStart.stage_number == pick and _selected_signal == pick,
			"%d面を押した" % pick)

	var game: Node = GAME_SCENE.instantiate()
	add_child(game)
	await get_tree().process_frame
	var first: int = game.get("_stage_number") as int
	# リザルトの「やり直す」と同じく、新しくゲームを始め直す。
	game.call("_start_new_game")
	var retried: int = game.get("_stage_number") as int
	game.queue_free()
	_record("ゲーム", first == pick and retried == pick, "始まった面 %d・やり直した面 %d" % [first, retried])

	(_title.get_node("%StartButton") as Button).pressed.emit()
	_press_difficulty(NORMAL_LABEL)
	_record("はじめから", GameStart.stage_number == GameStart.FIRST_STAGE,
			"はじめからのあと %d面" % GameStart.stage_number)

	var lines: PackedStringArray = PackedStringArray()
	for key: String in _checks:
		lines.append("%s %s" % [key, CHECK_PLAIN[_checks[key]]])
	print("面えらびの確認: %s（%s）" % [" / ".join(lines), _note_text()])


## 人数をえらぶ画面で「1人」を選び、難易度をえらぶ画面で、text の文字のボタンを押す
## （見つからなければ何もしない。そのときは確認が NG になる）。
func _press_difficulty(text: String) -> void:
	(_title.get_node("PlayerSelect/%CountList/Players1Button") as Button).pressed.emit()
	for node: Node in _title.get_node("DifficultySelect").find_children("*", "Button", true, false):
		if (node as Button).text == text:
			(node as Button).pressed.emit()
	# 本編の「はじめから」の1人用では、このあと「強化なし」「強化あり」も選ぶ（仕様書 4-8）。
	var power_select: PowerModeSelect = _title.get_node("PowerModeSelect") as PowerModeSelect
	if power_select.visible:
		(power_select.get_node("Content/PlainButton") as Button).pressed.emit()


func _record(key: String, ok: bool, note: String) -> void:
	_checks[key] = Check.OK if ok else Check.NG
	if not note.is_empty():
		_notes[key] = note


func _note_text() -> String:
	return "・".join(PackedStringArray(_notes.values()))


func _make_hud() -> void:
	# タイトル画面より手前に結果を出す。
	var hud: CanvasLayer = CanvasLayer.new()
	hud.layer = 2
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
