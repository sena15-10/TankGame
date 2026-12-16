class_name StageMaker
extends Control
## ステージメイクの編集画面（仕様書 8-2）。マス目に部品を置いて、ステージを作る。
## 今できること: 木の壁・赤い壁・穴・スタート位置（1P〜4P）・敵（色を選ぶ）を置く・消す（まわりの壁は変えられない）。
## 「消す」（X キー）を選ぶと、左クリックでも消せる（右クリックのないタッチパッドでも使えるように）。
## 全部の操作とキーは、下の段の「？ 操作一覧」（F1 キー）で開く表にまとめてある（scripts/ui/stage_maker_help.gd）。
## 左の欄の「床」のタブで、床を本編の5種類（木の板・畳・テーブルクロス・濃い木の机・コンクリート）から選べる。
## 「壁」のタブで、木の壁の見た目（ふつうの壁・黒い壁）を床とは別に選べる（例: 床は畳、壁は黒）。
## 「消す」を選んで左ドラッグすると、四角の中をまとめて消す。「部品」のタブの「全部消す」で、置いた物を全部消す（確かめてから）。
## 「メニュー」の「元のステージを借りる」で、本編の面の写しを開いて直せる（scripts/stage_borrow.gd。元の面は変わらない）。
## 左クリックで置く、右クリックで消す、押したまま動かすと続けて置く（消す）。数字キー 1〜7 でも部品を選べる。
## 敵の色は、「敵」のボタン（E キー）で開く一覧から選ぶ（scripts/ui/stage_maker_enemy_menu.gd）。
## Tab キーでは、画面の真ん中に 12 色を大きく並べた一覧が開く（scripts/ui/stage_maker_palette.gd）。
## 「テストプレイ」（Enter キー）で、作っている途中のステージをその場で遊べる（scripts/ui/stage_test_play.gd）。
## 「メニュー」の「みんなで遊ぶ（協力）」では、置いたスタート位置の数の人数で、同じように遊べる。
## 置ける敵の色と台数の上限は、本編の進み具合（セーブ）で増える（scripts/stage_maker_unlocks.gd）。
## エディタから動かしたときだけ、F9 で「全部使える」と「進み具合どおり」を切りかえられる（本編のステージを作るため）。
## 置く・消すときの決まりは scripts/stage_edit.gd にまとめてある。置けなかったときは、理由を下の行に出す。
## Ctrl+Z で元に戻す、Ctrl+Y（Ctrl+Shift+Z）でやり直す。1回のクリックやドラッグが1回分（scripts/stage_edit_history.gd）。
## 「メニュー」から保存（Ctrl+S）・読み込み（Ctrl+O）・タイトルへもどる（Esc）ができる（scripts/ui/stage_maker_file_menu.gd）。
## 同じメニューの「ファイルに書き出す」「ファイルを読み込む」で、ステージを1つのファイルにして友達に渡せる・もらえる。
## 保存していない変更があるときは、もどる・読み込む前に確かめる（うっかり消さないように）。
## 壁・赤い壁・穴・床は、本編と同じ Stage で描く（見た目を本編と同じにするため）。スタート位置と敵の印は Overlay が描く。
## 本編はステージが画面いっぱいなので、ここではステージを少し縮めて右下に寄せ、空いた所に欄を置く
## （欄をステージに重ねると、下になったマスが見えず、置けなくなるため）。
## 上の段: メニュー・保存・ステージの名前・戻す・やり直す・テストプレイ（いちばん押すので、緑で大きくする）。
## 左の欄: 部品を「地形」「スタート位置」「敵」に分けて並べる（scripts/ui/stage_maker_side_panel.gd）。
## 下の段: いま選んでいるものに合わせた操作の説明と、マウスの乗っているマスの番号。

## 「タイトルへもどる」か Esc が押された（title_scene_path が空のときは、シーンを切り替えずにこの合図だけを出す）。
signal back_selected
## テストプレイが終わって、編集に戻った。
signal test_play_finished(result: StageTestPlay.Result)

## 部品の欄に出す名前。StageEdit.Part と同じ順番。数字キーの番号（1 から）も、この順番。
const PART_LABELS: Array[String] = ["木の壁", "赤い壁", "穴", "1P", "2P", "3P", "4P"]
## 部品のボタンにマウスを乗せたときに出す、ひとことの説明。StageEdit.Part と同じ順番。
const PART_TIPS: Array[String] = [
	"弾は跳ね返る。地雷でも壊れない", "地雷の爆発で壊れる", "弾は通るが、戦車は通れない",
	"1P のスタート位置", "2P のスタート位置（協力プレイ用）", "3P のスタート位置（協力プレイ用）",
	"4P のスタート位置（協力プレイ用）",
]
## 下の段に出す、操作の説明の形。%s には「木の壁」「茶の敵」などが入る。
## Tab の大きな一覧は、ボタンがなく知らないと使えないので、いつも書いておく。
const GUIDE_TEXT: String = "左クリック: %s を置く ・ 右クリック: 消す ・ ドラッグ: 続けて ・ Tab: 敵の色の一覧"
## 「消す」を選んでいるときの、下の段の説明。
const ERASER_GUIDE: String = "左クリック: 消す ・ 左ドラッグ: 四角の中をまとめて消す ・ 右ドラッグ: なぞって消す"
## 四角く消したとき・全部消したとき・消すものがなかったときに、下の行に出す文。
const AREA_ERASED: String = "%d×%d マスの中を消しました（Ctrl+Z で戻せます）"
const CLEARED_ALL: String = "全部消しました（Ctrl+Z で戻せます）"
const NOTHING_TO_ERASE: String = "消すものがありません"
const CLEAR_LABEL: String = "全部消す"
const CLEAR_TIP: String = "置いた壁・赤い壁・穴・敵・2P〜4P を全部消す\n（まわりの壁・1P・床・壁の見た目はのこる。Ctrl+Z で戻せる）"
const CLEAR_DIALOG_TEXT: String = "置いた壁・赤い壁・穴・敵・2P〜4P のスタート位置を\n全部消しますか？（Ctrl+Z で戻せます）"
const CLEAR_DIALOG_SIZE: Vector2i = Vector2i(440, 120)
const ERASER_LABEL: String = "消す"
const ERASER_TIP: String = "消す（キー X）\n左クリックでも消せるようにする（右クリックがなくても消せる）"
## 下の段の右に出す、マスの番号の形。
const CELL_TEXT: String = "マス (%d, %d)"
## 上の段に出すステージの名前の文字の大きさ（ボタンと並ぶので、ボタンの文字と同じくらいにする）。
const TITLE_FONT_SIZE: int = 15
const NO_CELL: Vector2i = StageEdit.NO_CELL

## 「もどる」で移るシーン。空にすると、シーンを切り替えずに back_selected だけを出す（確認用シーンのため）。
@export_file("*.tscn") var title_scene_path: String = "res://scenes/ui/title.tscn"
## 置ける敵の台数の上限。開いたときに、進み具合から決め直す（はじめは 8 台、最後の面をクリアすると 12 台）。
@export_range(1, StageEdit.MAX_ENEMIES_FULL) var max_enemies: int = StageEdit.MAX_ENEMIES:
	set(value):
		max_enemies = value
		if is_node_ready():
			_update_count()

## 進み具合を読むセーブのファイル。
@export var save_path: String = SaveData.DEFAULT_PATH

## 編集中のステージ。本編と同じ StageData で持つ。
var data: StageData = StageEdit.make_new()
## いま選んでいる部品。敵の色を選んでいる間（selected_enemy が空でない間）は使わない。
var selected_part: StageEdit.Part = StageEdit.Part.WALL
## いま選んでいる敵の種類（"gray" など）。壁などの部品を選んでいる間は StageEdit.NO_ENEMY。
var selected_enemy: String = StageEdit.NO_ENEMY
## 「消す」を選んでいるか（左クリックでも消す）。選んでいる間は、selected_part と selected_enemy は使わない。
var eraser_selected: bool = false

var _part_buttons: Array[Button] = []
var _eraser_button: Button = null
## 「全部消す」の確かめの窓。
var _clear_dialog: ConfirmationDialog = null
## 全部の操作とキーの表（F1）。シーンを変えずにすむよう、ここで作る。
var _help: StageMakerHelp = null
## Tab で開く、敵の色の大きな一覧。シーンを変えずにすむよう、ここで作る。
var _palette: StageMakerPalette = null
## 押したままのボタン（置いている最中・消している最中）と、最後に置いた（消した）マス。
var _placing: bool = false
var _erasing: bool = false
var _last_cell: Vector2i = NO_CELL
## 「消す」を選んで左ボタンを押したマス（四角くドラッグして消している最中）。押していなければ NO_CELL。
var _rect_from: Vector2i = NO_CELL
## 保存していない変更があるか（開いたとき・保存したとき・読み込んだときから、1回でも変えたか）。
## 変えていなければ、確かめずにもどる・読み込む。
var _changed: bool = false:
	set(value):
		_changed = value
		_update_title()
## いま使えるもの（色と上限）と、開発用の「全部使える」にしているか。
var _unlocks: StageMakerUnlocks = null
## 元に戻す・やり直すの記録と、いまの操作（押してから離すまで）の前のステージ。
## 操作で何も変わらなかったら記録しない（Ctrl+Z を押しても何も起きない、とならないように）。
var _history: StageEditHistory = StageEditHistory.new()
var _stroke_before: StageData = null
## いちばん上に出す、ステージの名前と保存の有無。シーンを変えずにすむよう、ここで作る。
var _title: StageMakerTitle = null
var _unlock_all: bool = false

@onready var _view: Node2D = $View
@onready var _stage: Stage = $View/Stage
@onready var _overlay: StageMakerOverlay = $View/Overlay
@onready var _side: StageMakerSidePanel = %Side
@onready var _top_row: HBoxContainer = %TopRow
@onready var _save_button: Button = %SaveButton
@onready var _undo_button: Button = %UndoButton
@onready var _redo_button: Button = %RedoButton
@onready var _cell_label: Label = %CellLabel
@onready var _enemy_menu: StageMakerEnemyMenu = %EnemyMenu
@onready var _file_menu: StageMakerFileMenu = %FileMenu
## 上の段・左の欄・下の段をまとめたもの（テストプレイの間は、まとめて隠す）。
@onready var _bar: Control = $Bar
@onready var _test_play: StageTestPlay = $TestPlay
@onready var _test_play_button: Button = %TestPlayButton
@onready var _hint: StageMakerHint = %HintLabel
@onready var _back_dialog: ConfirmationDialog = %BackDialog


func _ready() -> void:
	_make_buttons()
	_enemy_menu.enemy_selected.connect(select_enemy)
	_palette = StageMakerPalette.new()
	_palette.name = "Palette"
	add_child(_palette)
	_palette.enemy_selected.connect(select_enemy)
	_palette.locked_selected.connect(_on_locked_selected)
	_enemy_menu.locked_selected.connect(_on_locked_selected)
	_file_menu.item_chosen.connect(_on_file_item_chosen)
	_file_menu.saved.connect(_on_saved)
	_file_menu.loaded.connect(_on_loaded)
	_file_menu.exported.connect(_on_exported)
	_file_menu.imported.connect(_on_imported)
	_file_menu.borrowed.connect(_on_borrowed)
	_file_menu.failed.connect(_hint.show_problem)
	_test_play_button.pressed.connect(start_test_play)
	_save_button.pressed.connect(save_stage)
	_side.add_floor_page()
	_side.add_wall_page()
	_help = StageMakerHelp.new()
	_help.name = "Help"
	add_child(_help)
	(%HelpButton as Button).pressed.connect(_help.toggle)
	_side.floor_selected.connect(select_floor)
	_side.wall_selected.connect(select_wall)
	_undo_button.pressed.connect(undo)
	_redo_button.pressed.connect(redo)
	_test_play.finished.connect(_on_test_play_finished)
	_back_dialog.confirmed.connect(_go_back)
	_make_clear_button()
	apply_unlocks(StageMakerUnlocks.from_save(save_path))
	# 欄のボタン（敵の一覧の色のボタンも）を、選んでいるものが黄色の枠で分かる見た目にする。
	StageMakerStyle.apply_to_buttons(_bar)
	StageMakerStyle.style_main_button(_test_play_button)
	for bar_panel: PanelContainer in [$Bar/TopBar as PanelContainer, $Bar/BottomBar as PanelContainer]:
		bar_panel.add_theme_stylebox_override(&"panel", StageMakerStyle.make_bar_box())
	# 名前は上の段の真ん中に出す（メニュー・保存の右、戻すの左）。長い名前は「…」で切る。
	_title = StageMakerTitle.new()
	_title.name = "Title"
	_top_row.add_child(_title)
	_top_row.move_child(_title, _save_button.get_index() + 1)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.add_theme_font_size_override(&"font_size", TITLE_FONT_SIZE)
	_refresh()
	_update_title()


## マウスがステージの外（下の欄など）に出たら、マスの下見と「禁止」の印を消す。
## 欄のボタンはマウスの動きを受け取ってしまい、_unhandled_input には来ないので、ここで先に見る
## （そのままだと、最後に乗っていたマスに印が残ったままになるため）。
func _input(event: InputEvent) -> void:
	var motion_event: InputEventMouseMotion = event as InputEventMouseMotion
	if motion_event != null and _screen_to_cell(motion_event.position) == NO_CELL:
		_overlay.hover_cell = NO_CELL
		_cell_label.text = ""
		_update_blocked()


func _unhandled_input(event: InputEvent) -> void:
	# テストプレイの間は、編集の操作（置く・消す・部品を選ぶ・もどる）をしない。
	if _test_play.is_playing() or _file_menu.is_dialog_open() or _clear_dialog.visible:
		return
	if _palette.is_open():
		_on_palette_key(event as InputEventKey)
		return
	# 操作一覧を開いている間は、F1 と Esc で閉じるだけにする（表を見ながら、うっかり置いたりもどったりしないように）。
	if _help.visible:
		var help_key: InputEventKey = event as InputEventKey
		if help_key != null and help_key.pressed and not help_key.echo \
				and (help_key.physical_keycode == KEY_F1 or help_key.physical_keycode == KEY_ESCAPE):
			get_viewport().set_input_as_handled()
			_help.close()
		return
	var button_event: InputEventMouseButton = event as InputEventMouseButton
	if button_event != null:
		# 敵の一覧が開いている間のクリックは、一覧を閉じるだけにする（閉じるつもりのクリックで、部品を置かないように）。
		if _enemy_menu.is_open():
			if button_event.pressed:
				_enemy_menu.close()
			return
		_on_mouse_button(button_event)
		return
	var motion_event: InputEventMouseMotion = event as InputEventMouseMotion
	if motion_event != null:
		_on_mouse_motion(motion_event)
		return
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		# 敵の一覧が開いているときの Esc は、一覧を閉じるだけ。
		if _enemy_menu.is_open():
			_enemy_menu.close()
		else:
			_ask_back()
		return
	if key_event.ctrl_pressed:
		_on_ctrl_key(key_event)
		return
	if key_event.physical_keycode == KEY_F9 and OS.has_feature("editor"):
		toggle_unlock_all()
		return
	if key_event.physical_keycode == KEY_TAB:
		get_viewport().set_input_as_handled()
		open_palette()
		return
	if key_event.physical_keycode == KEY_E:
		_enemy_menu.pressed.emit()
		return
	if key_event.physical_keycode == KEY_X:
		select_eraser()
		return
	if key_event.physical_keycode == KEY_F1:
		get_viewport().set_input_as_handled()
		_help.open()
		return
	if key_event.physical_keycode == KEY_ENTER or key_event.physical_keycode == KEY_KP_ENTER:
		get_viewport().set_input_as_handled()
		start_test_play()
		return
	# 数字キー 1〜7 で部品を選ぶ。
	var number: int = key_event.physical_keycode - KEY_1
	if number >= 0 and number < PART_LABELS.size():
		select_part(number as StageEdit.Part)


## 敵の色の大きな一覧を開く（いま選んでいる色、なければ最後に選んだ色を、選んでいる見た目にする）。
func open_palette() -> void:
	_enemy_menu.close()
	_placing = false
	_erasing = false
	_overlay.erasing = false
	_palette.open(selected_enemy if selected_enemy != StageEdit.NO_ENEMY else _enemy_menu.last_type)


func is_palette_open() -> bool:
	return _palette.is_open()


## 大きな一覧を開いている間のキー。Tab と Esc で閉じる。数字キーで部品を選んだら閉じる。
func _on_palette_key(key_event: InputEventKey) -> void:
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_TAB or key_event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_palette.close()
		return
	var number: int = key_event.physical_keycode - KEY_1
	if number >= 0 and number < PART_LABELS.size():
		_palette.close()
		select_part(number as StageEdit.Part)


## part を選ぶ（部品の欄のボタンも、その部品が押された見た目にする）。
func select_part(part: StageEdit.Part) -> void:
	selected_part = part
	selected_enemy = StageEdit.NO_ENEMY
	eraser_selected = false
	_enemy_menu.close()
	_update_buttons()


## 床を area（FloorPainter.FLOOR_TEXTURES の番号）にする。Ctrl+Z で戻せるよう、1回の操作として記録する。
func select_floor(area: int) -> void:
	if area == floor_area():
		_side.show_floor(area)
		return
	_history.record(StageEditHistory.copy(data))
	data.floor_area = area
	_changed = true
	_refresh()
	_hint.show_note("床を「%s」にしました" % FloorPainter.FLOOR_NAMES[area])


## 木の壁の見た目を style（WallDarkStyle.WALL_NORMAL か WALL_DARK）にする。床とは別に選べる
## （選んだあとは、床を変えても壁は変わらない）。Ctrl+Z で戻せるよう、1回の操作として記録する。
func select_wall(style: int) -> void:
	if style == data.wall_style:
		_side.show_wall(style)
		return
	_history.record(StageEditHistory.copy(data))
	data.wall_style = style
	_changed = true
	_refresh()
	_hint.show_note("壁を「%s」にしました" % WallDarkStyle.WALL_STYLE_NAMES[style])


## いまの床（FloorPainter.FLOOR_TEXTURES の番号）。選んでいないステージは、はじめの床（木の板）。
func floor_area() -> int:
	return maxi(data.floor_area, 0)


## 敵の種類（"gray" など）を選ぶ。まだ使えない色なら選ばずに、使えるようになる面を下の行に出す。
func select_enemy(type: String) -> void:
	if not Constants.ENEMY_LABELS.has(type):
		return
	if _enemy_menu.is_locked(type):
		_on_locked_selected(type)
		return
	selected_enemy = type
	eraser_selected = false
	_update_buttons()


## 「消す」を選ぶ。左クリックでも消せるようになる。
func select_eraser() -> void:
	eraser_selected = true
	selected_enemy = StageEdit.NO_ENEMY
	_enemy_menu.close()
	_update_buttons()


## 作っている途中のステージを、その場で遊ぶ。始められないときは、理由を下の行に出して true を返さない。
## 遊ぶのは写しのほうなので、遊んでいる間に赤い壁が壊れても、編集中のステージは変わらない。
func start_test_play() -> bool:
	return _start_play(StageEditProblem.for_play(data), GameStart.MIN_PLAYERS)


## 作っている途中のステージを、置いたスタート位置の数の人数で、その場で遊ぶ（仕様書 8-2「みんなで遊ぶ」の協力）。
## 終わり方はテストプレイと同じ（全員やられる・敵を全滅させる・Esc で、編集に戻る）。
func start_coop_play() -> bool:
	return _start_play(StageEditProblem.for_coop_play(data), StageEditProblem.start_count(data))


## problem が空なら、count 人で遊び始める。空でなければ、その理由を下の行に出して始めない。
func _start_play(problem: String, count: int) -> bool:
	if _test_play.is_playing():
		return false
	if not problem.is_empty():
		_hint.show_problem(problem)
		return false
	_enemy_menu.close()
	_placing = false
	_erasing = false
	_overlay.erasing = false
	_hint.clear_problem()
	# 本編と同じ大きさで遊べるよう、編集用のステージと欄を隠す。
	_view.hide()
	_bar.hide()
	_test_play.start(StageEdit.make_play_data(data), count)
	# 隠すだけでは、編集用のステージの壁の当たり判定が残る。編集用は縮めて置いてあるので、その壁が
	# テストプレイの面の右と下の端より内側（敵をよく置く所）にずれて、見えない壁になり、弾がはね返ってしまう
	# （敵が生きている間は敵に当たるので気づかず、倒したあとにその場所を撃つと「残骸ではね返る」ように見えた）。
	# 止めておけば、壁と穴の当たり判定は物理の世界から外れる（CollisionObject2D の disable_mode）。
	_view.process_mode = Node.PROCESS_MODE_DISABLED
	return true


func is_test_playing() -> bool:
	return _test_play.is_playing()


func _on_test_play_finished(result: StageTestPlay.Result) -> void:
	# 編集用のステージを動かしなおす（テストプレイの間だけ止めていた）。
	_view.process_mode = Node.PROCESS_MODE_INHERIT
	_test_play.stop()
	_view.show()
	_bar.show()
	_update_buttons()
	test_play_finished.emit(result)


## 使える色と上限を決める（開いたとき・開発用の切りかえ・確認用シーン）。
func apply_unlocks(unlocks: StageMakerUnlocks) -> void:
	_unlocks = unlocks
	max_enemies = unlocks.max_enemies()
	_enemy_menu.set_locked(unlocks.locked_colors())
	_palette.set_locked(unlocks.locked_colors())
	# 選んでいた色が使えなくなったら、木の壁にもどす（使えない色を置けてしまわないように）。
	if selected_enemy != StageEdit.NO_ENEMY and _enemy_menu.is_locked(selected_enemy):
		select_part(StageEdit.Part.WALL)


## 開発用: 「全部使える」と「進み具合どおり」を切りかえる。
func toggle_unlock_all() -> void:
	_unlock_all = not _unlock_all
	apply_unlocks(StageMakerUnlocks.everything() if _unlock_all else StageMakerUnlocks.from_save(save_path))
	_hint.show_note("開発用: 全部の色と %d 台が使えます" % max_enemies if _unlock_all
			else "進み具合どおりにもどしました")


func _on_locked_selected(type: String) -> void:
	_hint.show_problem(StageEditProblem.LOCKED_COLOR % [Constants.ENEMY_LABELS[type], StageMakerUnlocks.unlock_text(_enemy_menu.unlock_stage(type))])


## 1回前の操作を取り消す。戻せないときは、下の行にそう出す。
func undo() -> void:
	_restore(_history.undo(data), "元に戻しました", "これより前には戻せません")


## 元に戻した操作を、もう一度する。
func redo() -> void:
	_restore(_history.redo(data), "やり直しました", "やり直せる操作がありません")


func _restore(restored: StageData, note: String, nothing: String) -> void:
	_enemy_menu.close()
	if restored == null:
		_hint.show_problem(nothing)
		return
	data = restored
	_changed = true
	_last_cell = NO_CELL
	_refresh()
	_hint.show_note(note)


## いまのステージを保存する（はじめては名前を聞く）。保存できないときは、理由を下の行に出す。
func save_stage() -> void:
	var problem: String = StageEditProblem.for_save(data)
	if not problem.is_empty():
		_hint.show_problem(problem)
		return
	_enemy_menu.close()
	_file_menu.save(data)


## 保存したステージの一覧を出す（保存していない変更があれば、先に確かめる）。
func load_stage() -> void:
	_enemy_menu.close()
	_file_menu.ask_load(_changed)


## いまのステージを、友達に渡すファイルとして PC の好きな場所に書き出す。書き出せないときは、理由を下の行に出す。
func export_stage() -> void:
	var problem: String = StageEditProblem.for_export(data, not _file_menu.current_path.is_empty(), _changed)
	if not problem.is_empty():
		_hint.show_problem(problem)
		return
	_enemy_menu.close()
	_file_menu.ask_export(data)


## 友達からもらったファイルを選んで読み込む（保存していない変更があれば、先に確かめる）。
func import_stage() -> void:
	_enemy_menu.close()
	_file_menu.ask_import(_changed)


## 本編の面の一覧を出す（着いたことのある面まで。保存していない変更があれば、先に確かめる）。
func borrow_stage() -> void:
	_enemy_menu.close()
	_file_menu.ask_borrow(_changed, _unlocks.last_borrowable_stage())


func _on_ctrl_key(event: InputEventKey) -> void:
	match event.physical_keycode:
		KEY_S:
			get_viewport().set_input_as_handled()
			save_stage()
		KEY_O:
			get_viewport().set_input_as_handled()
			load_stage()
		KEY_Z:
			get_viewport().set_input_as_handled()
			if event.shift_pressed:
				redo()
			else:
				undo()
		KEY_Y:
			get_viewport().set_input_as_handled()
			redo()


func _on_file_item_chosen(item: StageMakerFileMenu.Item) -> void:
	match item:
		StageMakerFileMenu.Item.PLAY_COOP:
			start_coop_play()
		StageMakerFileMenu.Item.SAVE:
			save_stage()
		StageMakerFileMenu.Item.LOAD:
			load_stage()
		StageMakerFileMenu.Item.EXPORT:
			export_stage()
		StageMakerFileMenu.Item.IMPORT:
			import_stage()
		StageMakerFileMenu.Item.BORROW:
			borrow_stage()
		StageMakerFileMenu.Item.BACK:
			_ask_back()


func _on_saved(stage_name: String) -> void:
	_changed = false
	# はじめての保存で名前が付いたときも、いちばん上に出す（_changed が前から false だと、出し直されないため）。
	_update_title()
	_hint.show_note("保存しました: %s" % stage_name)


func _on_loaded(loaded_data: StageData, stage_name: String) -> void:
	_open_stage(loaded_data, "読み込みました: %s" % stage_name)


func _on_exported(file_name: String) -> void:
	_hint.show_note("書き出しました: %s" % file_name)


func _on_imported(loaded_data: StageData, stage_name: String) -> void:
	_open_stage(loaded_data, "ファイルを読み込みました: %s（保存したステージに入れました）" % stage_name)


## 借りた本編の面の写しを、編集画面に出す。まだどこにも保存していないので「保存していない変更あり」にする
## （そのままもどろうとしたら確かめる。保存すると名前を聞いて、新しいファイルにする）。
func _on_borrowed(borrowed_data: StageData, stage_name: String) -> void:
	_open_stage(borrowed_data, "「%s」を開きました。保存すると、自分のステージになります（元の面は変わりません）" % stage_name)
	_changed = true


## 読みこんだステージを編集画面に出す（ファイルにあるものと同じなので、変更なしにもどす）。
func _open_stage(loaded_data: StageData, note: String) -> void:
	data = loaded_data
	_changed = false
	# 別のステージを開いたので、前のステージへ戻れないようにする。
	_history.clear()
	_last_cell = NO_CELL
	_refresh()
	_hint.show_note(note)


## いちばん上の名前と保存の有無を出し直す（_changed が変わったとき・保存や読み込みで名前が変わったとき）。
func _update_title() -> void:
	if _title == null:
		return
	_title.show_state(_file_menu.current_name, _changed)


## マス cell の中心の、画面の上での位置（px）。確認用シーンが、そこをクリックするのに使う。
func cell_to_screen(cell: Vector2i) -> Vector2:
	return _view.to_global(StageData.cell_to_position(cell))


func _on_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index != MOUSE_BUTTON_LEFT and event.button_index != MOUSE_BUTTON_RIGHT:
		return
	var is_left: bool = event.button_index == MOUSE_BUTTON_LEFT
	# 「消す」を選んでいるときの左ドラッグは、四角い範囲をまとめて消す（右ドラッグは、なぞったマスだけ消す）。
	if is_left and (eraser_selected or _rect_from != NO_CELL):
		_on_rect_button(event)
		return
	if not event.pressed:
		if is_left:
			_placing = false
		if not is_left or eraser_selected:
			_erasing = false
		_overlay.erasing = _erasing or eraser_selected
		_update_blocked()
		return
	# この操作の前のステージを、元に戻す先の候補として持っておく。
	_stroke_before = StageEditHistory.copy(data)
	# 置くと消すを同時にはしない。あとから押したほうだけにする。
	# 「消す」を選んでいるときは、左クリックも消す。
	_erasing = not is_left or eraser_selected
	_placing = not _erasing
	_overlay.erasing = _erasing
	_update_blocked()
	_last_cell = NO_CELL
	_apply_to(_screen_to_cell(event.position))


## 「消す」を選んでいるときの左ボタン。押したマスから、離したマスまでの四角の中を、離したときにまとめて消す。
## 押している間は、消す範囲を赤い四角で出す（離す前に、どこまで消えるか分かるように）。
func _on_rect_button(event: InputEventMouseButton) -> void:
	var cell: Vector2i = _screen_to_cell(event.position)
	if event.pressed:
		if cell == NO_CELL:
			return
		_rect_from = cell
		_overlay.erase_rect = Rect2i(cell, Vector2i.ONE)
		return
	if _rect_from == NO_CELL:
		return
	var rect: Rect2i = _overlay.erase_rect
	_rect_from = NO_CELL
	_overlay.erase_rect = Rect2i()
	erase_area(rect)


## rect の中のマスを全部消す（まわりの壁はのこる）。Ctrl+Z 1回で、まとめて元にもどせる。消せたら true。
func erase_area(rect: Rect2i) -> bool:
	var before: StageData = StageEditHistory.copy(data)
	if not StageEdit.erase_rect(data, rect):
		# 1マスだけで消せなかったときは、そのわけ（まわりの壁など）を出す。
		var problem: String = StageEditProblem.for_erase(rect.position) if rect.size == Vector2i.ONE else ""
		_hint.show_problem(problem if not problem.is_empty() else NOTHING_TO_ERASE)
		_update_blocked()
		return false
	_history.record(before)
	_changed = true
	_refresh()
	if rect.size == Vector2i.ONE:
		_hint.clear_problem()
	else:
		_hint.show_note(AREA_ERASED % [rect.size.x, rect.size.y])
	return true


## 「全部消す」のボタン。押しまちがえても消えないよう、先に確かめる（消したあとも Ctrl+Z で戻せる）。
func ask_clear_all() -> void:
	_enemy_menu.close()
	if not _clear_dialog.visible:
		_clear_dialog.popup_centered()
		# Enter をうっかり押しても消えないよう、はじめは「やめる」を選んでおく。
		_clear_dialog.get_cancel_button().grab_focus()


## 置いた壁・赤い壁・穴・敵・2P〜4P を全部消す（まわりの壁・1P・床と壁の見た目はのこす）。消せたら true。
func clear_all() -> bool:
	var before: StageData = StageEditHistory.copy(data)
	if not StageEdit.clear_all(data):
		_hint.show_problem(NOTHING_TO_ERASE)
		return false
	_history.record(before)
	_changed = true
	_last_cell = NO_CELL
	_refresh()
	_hint.show_note(CLEARED_ALL)
	return true


func _on_mouse_motion(event: InputEventMouseMotion) -> void:
	var cell: Vector2i = _screen_to_cell(event.position)
	_overlay.hover_cell = cell
	# マスの番号を出す（仕様書やメモの「(12, 5)」と照らし合わせて置けるように）。
	_cell_label.text = CELL_TEXT % [cell.x, cell.y] if cell != NO_CELL else ""
	if _rect_from != NO_CELL and cell != NO_CELL:
		var top_left: Vector2i = Vector2i(mini(_rect_from.x, cell.x), mini(_rect_from.y, cell.y))
		var bottom_right: Vector2i = Vector2i(maxi(_rect_from.x, cell.x), maxi(_rect_from.y, cell.y))
		_overlay.erase_rect = Rect2i(top_left, bottom_right - top_left + Vector2i.ONE)
	if _placing or _erasing:
		_apply_to(cell)
	_update_blocked()


## マウスが乗っているマスに、いまの操作（置く・消す）ができないなら、Overlay に「禁止」の印を出させる。
## 理由は、クリックしたときに下の行に出すものと同じ（StageEditProblem）。
func _update_blocked() -> void:
	var cell: Vector2i = _overlay.hover_cell
	var reason: String = StageEditProblem.NONE
	if cell == NO_CELL:
		reason = StageEditProblem.NONE
	elif _erasing or eraser_selected:
		reason = StageEditProblem.for_erase(cell)
	elif selected_enemy != StageEdit.NO_ENEMY:
		reason = StageEditProblem.for_enemy(data, cell, max_enemies)
	else:
		reason = StageEditProblem.for_place(data, selected_part, cell)
	_overlay.blocked = not reason.is_empty()


## cell に、いまの操作（置く・消す）をする。押したまま速く動かしてもマスが飛ばないよう、
## 前のマスから cell までの間のマスにも、同じ操作をする。
func _apply_to(cell: Vector2i) -> void:
	if cell == NO_CELL or cell == _last_cell:
		return
	var from: Vector2i = cell if _last_cell == NO_CELL else _last_cell
	var steps: int = maxi(absi(cell.x - from.x), absi(cell.y - from.y))
	var changed: bool = false
	# 置けなかった・消せなかった理由（ドラッグで何マスも通ったときは、最後の理由）。
	var problem: String = StageEditProblem.NONE
	for step: int in range(1 if steps > 0 else 0, steps + 1):
		var weight: float = float(step) / float(maxi(steps, 1))
		var between: Vector2i = Vector2i(Vector2(from).lerp(Vector2(cell), weight).round())
		var done: bool = false
		var reason: String = StageEditProblem.NONE
		if _erasing:
			reason = StageEditProblem.for_erase(between)
			done = StageEdit.erase(data, between)
		elif selected_enemy != StageEdit.NO_ENEMY:
			reason = StageEditProblem.for_enemy(data, between, max_enemies)
			done = StageEdit.place_enemy(data, selected_enemy, between, max_enemies)
		else:
			reason = StageEditProblem.for_place(data, selected_part, between)
			done = StageEdit.place(data, selected_part, between)
		changed = changed or done
		if not done and not reason.is_empty():
			problem = reason
	_last_cell = cell
	if changed:
		# この操作で初めて変わったときだけ、操作の前のステージを記録する（ドラッグ全体を1回分にするため）。
		if _stroke_before != null:
			_history.record(_stroke_before)
			_stroke_before = null
		_changed = true
		_refresh()
	if not problem.is_empty():
		_hint.show_problem(problem)
	elif changed:
		_hint.clear_problem()


## 画面の上の位置（px）を、ステージのマスに直す。ステージの外なら NO_CELL。
func _screen_to_cell(screen_position: Vector2) -> Vector2i:
	var cell: Vector2i = Vector2i((_view.to_local(screen_position) / float(Constants.TILE_SIZE)).floor())
	return cell if StageEdit.is_inside(cell) else NO_CELL


## ステージが変わったので、壁・穴と、スタート位置の印を描き直す。
func _refresh() -> void:
	_stage.build(data)
	_overlay.show_data(data)
	# 戻す・読み込むで床が変わることがあるので、床のボタンの見た目も合わせる。
	_side.show_floor(floor_area())
	_side.show_wall(WallDarkStyle.style_of(data))
	_update_count()
	_update_blocked()


func _update_count() -> void:
	_enemy_menu.set_count(data.enemy_cells.size(), max_enemies)


func _update_buttons() -> void:
	var enemy_selected: bool = selected_enemy != StageEdit.NO_ENEMY
	for index: int in _part_buttons.size():
		_part_buttons[index].set_pressed_no_signal(not enemy_selected and not eraser_selected
				and index == int(selected_part))
	if _eraser_button != null:
		_eraser_button.set_pressed_no_signal(eraser_selected)
	# 「消す」を選んでいる間は、マウスの位置にいつも赤い「×」を出す（押す前から、消えることが分かるように）。
	if not _placing and not _erasing:
		_overlay.erasing = eraser_selected
	_enemy_menu.set_selected(selected_enemy)
	_side.show_enemy_name(_enemy_menu.last_type)
	var selected_name: String = ("%sの敵" % Constants.ENEMY_LABELS[selected_enemy]) if enemy_selected \
			else PART_LABELS[int(selected_part)]
	_hint.set_guide(ERASER_GUIDE if eraser_selected else GUIDE_TEXT % selected_name)
	# マウスの位置に、いま置く物の色を下見で出す（敵はその色の四角、スタート位置は丸）。
	if enemy_selected:
		_overlay.preview_color = StageMakerOverlay.enemy_color(selected_enemy)
		_overlay.preview_round = false
	else:
		_overlay.preview_round = selected_part >= StageEdit.Part.START_1
		_overlay.preview_color = StageMakerStyle.PART_COLORS[int(selected_part)]
	_update_blocked()


## 部品のボタンを作って、左の欄に入れる（数が多いので、シーンではなくここで作る）。
## 押したままの見た目で、選んでいる部品を表す。
func _make_buttons() -> void:
	for index: int in PART_LABELS.size():
		var part: StageEdit.Part = index as StageEdit.Part
		var is_start: bool = part >= StageEdit.Part.START_1
		var button: Button = Button.new()
		button.name = "PartButton%d" % index
		button.toggle_mode = true
		# キーボードの選択は持たせない（数字キーで選ぶので。Space や Enter で、思わぬ部品に変わらないように）。
		button.focus_mode = Control.FOCUS_NONE
		button.text = PART_LABELS[index]
		button.tooltip_text = "%s（キー %d）\n%s" % [PART_LABELS[index], index + 1, PART_TIPS[index]]
		# 文字だけでは探しにくいので、部品の色の四角を左に付ける（スタート位置は背が低いので小さめ）。
		button.icon = StageMakerStyle.make_swatch(part, StageMakerStyle.SMALL_SWATCH_SIZE if is_start
				else StageMakerStyle.LARGE_SWATCH_SIZE)
		button.pressed.connect(select_part.bind(part))
		_side.add_part_button(button, str(index + 1), is_start)
		_part_buttons.append(button)
		# 地形の3つのあとに「消す」を入れる（置く物と同じ所で選べるように）。
		if part == StageEdit.Part.HOLE:
			_make_eraser_button()
	_update_buttons()


func _make_eraser_button() -> void:
	_eraser_button = Button.new()
	_eraser_button.name = "EraserButton"
	_eraser_button.toggle_mode = true
	_eraser_button.focus_mode = Control.FOCUS_NONE
	_eraser_button.text = ERASER_LABEL
	_eraser_button.tooltip_text = ERASER_TIP
	_eraser_button.icon = StageMakerStyle.make_eraser_icon()
	_eraser_button.pressed.connect(select_eraser)
	_side.add_part_button(_eraser_button, "X", false)


## 「全部消す」のボタンと、確かめの窓を作る。ボタンは左の欄の「部品」のページのいちばん下に置く
## （よく使う部品のボタンから離して、うっかり押さないように）。
func _make_clear_button() -> void:
	var button: Button = Button.new()
	button.name = "ClearAllButton"
	button.focus_mode = Control.FOCUS_NONE
	button.text = CLEAR_LABEL
	button.tooltip_text = CLEAR_TIP
	button.pressed.connect(ask_clear_all)
	_side.add_clear_button(button)
	_clear_dialog = ConfirmationDialog.new()
	_clear_dialog.name = "ClearDialog"
	_clear_dialog.title = CLEAR_LABEL
	_clear_dialog.dialog_text = CLEAR_DIALOG_TEXT
	_clear_dialog.ok_button_text = CLEAR_LABEL
	_clear_dialog.cancel_button_text = "やめる"
	_clear_dialog.size = CLEAR_DIALOG_SIZE
	add_child(_clear_dialog)
	_clear_dialog.confirmed.connect(clear_all)


## 「タイトルへもどる」か Esc。保存していない変更があるときは、もどる前に確かめる（もどると消えるため）。
func _ask_back() -> void:
	if not _changed:
		_go_back()
	elif not _back_dialog.visible:
		_back_dialog.popup_centered()
		# Enter をうっかり押しても消えないよう、はじめは「つづける」を選んでおく。
		_back_dialog.get_cancel_button().grab_focus()


func _go_back() -> void:
	back_selected.emit()
	if not title_scene_path.is_empty():
		get_tree().change_scene_to_file(title_scene_path)
