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
## 「メニュー」から保存（Ctrl+S）・読み込み（Ctrl+O）・ステージ一覧へもどる（Esc）ができる（scripts/ui/stage_maker_file_menu.gd）。
## 同じメニューの「ファイルに書き出す」「ファイルを読み込む」で、ステージを1つのファイルにして友達に渡せる・もらえる。
## 保存していない変更があるときは、もどる・読み込む前に確かめる（うっかり消さないように）。
## 壁・赤い壁・穴・床は、本編と同じ Stage で描く（見た目を本編と同じにするため）。スタート位置と敵の印は Overlay が描く。
## 本編はステージが画面いっぱいなので、ここではステージを少し縮めて右下に寄せ、空いた所に欄を置く
## （欄をステージに重ねると、下になったマスが見えず、置けなくなるため）。
## 上の段: メニュー・保存・ステージの名前・戻す・やり直す・テストプレイ（いちばん押すので、緑で大きくする）。
## 部品のボタン作りは stage_maker_parts.gd、マウスの操作は stage_maker_mouse.gd、ファイルの操作は stage_maker_files.gd に分けてある。
## タッチ（スマホなど）では、わく・十字キー・「置く」「消す」のボタンで操作する（scripts/ui/stage_maker_touch.gd。仕様書 4-1）。
## 左の欄: 部品を「地形」「スタート位置」「敵」に分けて並べる（scripts/ui/stage_maker_side_panel.gd）。
## 下の段: いま選んでいるものに合わせた操作の説明と、マウスの乗っているマスの番号。

## 「ステージ一覧へもどる」か Esc が押された（title_scene_path が空のときは、シーンを切り替えずにこの合図だけを出す）。
signal back_selected
## テストプレイが終わって、編集に戻った。
signal test_play_finished(result: StageTestPlay.Result)

## 部品の欄に出す名前。StageEdit.Part と同じ順番。数字キーの番号（1 から）も、この順番。
const PART_LABELS: Array[String] = ["木の壁", "赤い壁", "穴", "1P", "2P", "3P", "4P"]
## 下の段に出す、操作の説明の形。%s には「木の壁」「茶の敵」などが入る。
## Tab の大きな一覧は、ボタンがなく知らないと使えないので、いつも書いておく。
## 名前が長い「ダークレッドの敵」でも、最後まで読める長さにする（前は「ピンクの敵」でも、終わりが切れていた）。
const GUIDE_TEXT: String = "左クリック: %s を置く・右クリック: 消す・ドラッグ: 続けて・Tab: 色の一覧"
## 「消す」を選んでいるときの、下の段の説明。
const ERASER_GUIDE: String = "左クリック: 消す ・ 左ドラッグ: 四角の中をまとめて消す ・ 右ドラッグ: なぞって消す"
## 全部消したとき・消すものがなかったときに、下の行に出す文。
const CLEARED_ALL: String = "全部消しました（Ctrl+Z で戻せます）"
const NOTHING_TO_ERASE: String = "消すものがありません"
## 上の段に出すステージの名前の文字の大きさ（ボタンと並ぶので、ボタンの文字と同じくらいにする）。
const TITLE_FONT_SIZE: int = 15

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

## 部品のボタン・ファイルの操作・マウスの操作は、長くなるので別の部品に分けてある（_ready で作る）。
var _parts: StageMakerParts = null
var _files: StageMakerFiles = null
var _mouse: StageMakerMouse = null
## タッチ（スマホなど）のときの操作と並べ方（scripts/ui/stage_maker_touch.gd。PC の間は何もしない）。
var _touch: StageMakerTouch = null
## 全部の操作とキーの表（F1）。シーンを変えずにすむよう、ここで作る。
var _help: StageMakerHelp = null
## Tab で開く、敵の色の大きな一覧。シーンを変えずにすむよう、ここで作る。
var _palette: StageMakerPalette = null
## 保存していない変更があるか（開いたとき・保存したとき・読み込んだときから、1回でも変えたか）。
## 変えていなければ、確かめずにもどる・読み込む。
var _changed: bool = false:
	set(value):
		_changed = value
		_update_title()
## いま使えるもの（色と上限）と、開発用の「全部使える」にしているか。
var _unlocks: StageMakerUnlocks = null
## 元に戻す・やり直すの記録。
var _history: StageEditHistory = StageEditHistory.new()
## いちばん上に出す、ステージの名前と保存の有無。シーンを変えずにすむよう、ここで作る。
var _title: StageMakerTitle = null
var _unlock_all: bool = false

@onready var _background: ColorRect = $Background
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
	_mouse = StageMakerMouse.new(self, _view, _overlay, _cell_label, _hint)
	_touch = StageMakerTouch.new(self, _mouse)
	_files = StageMakerFiles.new(self, _file_menu, _enemy_menu, _hint)
	_parts = StageMakerParts.new(_side)
	_parts.part_pressed.connect(select_part)
	_parts.eraser_pressed.connect(select_eraser)
	_parts.clear_pressed.connect(ask_clear_all)
	_parts.clear_confirmed.connect(clear_all)
	_parts.make_part_buttons()
	_update_buttons()
	_enemy_menu.enemy_selected.connect(select_enemy)
	# 一覧を開いたら、ドラッグはそこで終わりにする（開いている間はボタンを離したことが伝わらず、閉じたあと
	# マウスを動かすだけで、置いたり消したりし続けていたため）。Tab の大きい一覧と同じ動きにする。
	_enemy_menu.pressed.connect(_mouse.stop)
	_palette = StageMakerPalette.new()
	_palette.name = "Palette"
	add_child(_palette)
	_palette.enemy_selected.connect(select_enemy)
	_palette.locked_selected.connect(_on_locked_selected)
	_enemy_menu.locked_selected.connect(_on_locked_selected)
	_test_play_button.pressed.connect(start_test_play)
	_save_button.pressed.connect(save_stage)
	_side.add_floor_page()
	_side.add_wall_page()
	_help = StageMakerHelp.new()
	_help.name = "Help"
	add_child(_help)
	# 操作一覧を開くときは、敵の小さい一覧を閉じる（開いたままだと、操作一覧の表の上に重なって読めないため）。
	(%HelpButton as Button).pressed.connect(func() -> void:
		_enemy_menu.close()
		_help.toggle())
	# 床・壁のタブに切りかえたら、敵の一覧を閉じる（「敵」のボタンが隠れて、一覧だけが残らないように）。
	_side.page_changed.connect(func(_index: int) -> void: _enemy_menu.close())
	_side.floor_selected.connect(select_floor)
	_side.wall_selected.connect(select_wall)
	_undo_button.pressed.connect(undo)
	_redo_button.pressed.connect(redo)
	_test_play.finished.connect(_on_test_play_finished)
	_back_dialog.confirmed.connect(_go_back)
	_parts.make_clear_button(self)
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
	add_child(_touch)
	# タイトルのステージ一覧の「編集」から来たときは、選んだステージを開いて始める。
	if not GameStart.edit_stage_path.is_empty():
		var path: String = GameStart.edit_stage_path
		GameStart.edit_stage_path = ""
		_file_menu.load_path(path)


## マウスがステージの外（下の欄など）に出たら、マスの下見と「禁止」の印を消す。
## 欄のボタンはマウスの動きを受け取ってしまい、_unhandled_input には来ないので、ここで先に見る
## （そのままだと、最後に乗っていたマスに印が残ったままになるため）。
func _input(event: InputEvent) -> void:
	var motion_event: InputEventMouseMotion = event as InputEventMouseMotion
	# タッチの間は、わくを残す（指を離した所に、わくが残っていてほしいため）。
	if motion_event != null and not _touch.swallows_mouse(event):
		_mouse.leave_if_outside(motion_event.position)


func _unhandled_input(event: InputEvent) -> void:
	# テストプレイの間は、編集の操作（置く・消す・部品を選ぶ・もどる）をしない。
	if _test_play.is_playing() or _file_menu.is_dialog_open() or _parts.is_clear_dialog_open():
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
	# 指の操作は、わくを動かすだけにする（さわっただけで置かないように。置くのは「置く」ボタン）。
	if _touch.on_stage_event(event):
		return
	var button_event: InputEventMouseButton = event as InputEventMouseButton
	if button_event != null:
		# 敵の一覧が開いている間のクリックは、一覧を閉じるだけにする（閉じるつもりのクリックで、部品を置かないように）。
		if _enemy_menu.is_open():
			if button_event.pressed:
				_enemy_menu.close()
			return
		_mouse.on_button(button_event)
		return
	var motion_event: InputEventMouseMotion = event as InputEventMouseMotion
	if motion_event != null:
		_mouse.on_motion(motion_event)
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
			ask_back()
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
		# 床・壁のタブを出しているときは、「敵」のボタンのある部品のタブにもどしてから開く
		# （そのままだと、一覧は開いた扱いなのに見えず、次のクリックが閉じるだけになるため）。
		if _side.current_page() != 0:
			_side.show_page(0)
		_enemy_menu.pressed.emit()
		return
	if key_event.physical_keycode == KEY_X:
		select_eraser()
		return
	if key_event.physical_keycode == KEY_F1:
		get_viewport().set_input_as_handled()
		UiSound.play(UiSound.Kind.DECIDE)
		_enemy_menu.close()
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
	UiSound.play(UiSound.Kind.MOVE)
	_enemy_menu.close()
	_mouse.stop()
	_palette.open(selected_enemy if selected_enemy != StageEdit.NO_ENEMY else _enemy_menu.last_type)


func is_palette_open() -> bool:
	return _palette.is_open()


## 大きな一覧を開いている間のキー。Tab と Esc で閉じる。数字キーで部品を選んだら閉じる。
func _on_palette_key(key_event: InputEventKey) -> void:
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_TAB or key_event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		UiSound.play(UiSound.Kind.MOVE)
		_palette.close()
		return
	var number: int = key_event.physical_keycode - KEY_1
	if number >= 0 and number < PART_LABELS.size():
		_palette.close()
		select_part(number as StageEdit.Part)


## part を選ぶ（部品の欄のボタンも、その部品が押された見た目にする）。
## 音は、数字キーで選んだときも鳴るように、ここで鳴らす（ボタンの音と重なっても、UiSound が1回にまとめる）。
func select_part(part: StageEdit.Part) -> void:
	UiSound.play(UiSound.Kind.MOVE)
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
	var before: StageData = StageEditHistory.copy(data)
	data.floor_area = area
	commit_edit(before)
	_hint.show_note("床を「%s」にしました" % FloorPainter.FLOOR_NAMES[area])


## 木の壁の見た目を style（WallDarkStyle.WALL_NORMAL か WALL_DARK）にする。床とは別に選べる
## （選んだあとは、床を変えても壁は変わらない）。Ctrl+Z で戻せるよう、1回の操作として記録する。
func select_wall(style: int) -> void:
	if style == data.wall_style:
		_side.show_wall(style)
		return
	var before: StageData = StageEditHistory.copy(data)
	data.wall_style = style
	commit_edit(before)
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
	UiSound.play(UiSound.Kind.MOVE)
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
	UiSound.play(UiSound.Kind.DECIDE)
	_enemy_menu.close()
	_mouse.stop()
	_hint.clear_problem()
	# 本編と同じ大きさで遊べるよう、編集用のステージと欄を隠す。背景も隠すのは、遊んでいる間はカメラで映すので、
	# 横長の画面では、背景だけが右にずれて、右の帯の飾りの上に出てしまうため。
	_background.hide()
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
	_background.show()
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


## data を変えたあとに呼ぶ。変える前の before を「元に戻す」の記録に入れ、保存していない印を付けて、描き直す。
## before が null のときは記録しない（ドラッグの続き。ドラッグ全体を1回分にするため）。
func commit_edit(before: StageData) -> void:
	if before != null:
		_history.record(before)
	_changed = true
	_refresh()


## 保存していない変更があるか。
func is_changed() -> bool:
	return _changed


## 保存し終わった。はじめての保存で名前が付いたときも、いちばん上に出す
## （_changed が前から false だと、出し直されないため）。
func mark_saved() -> void:
	_changed = false
	_update_title()


## 「元のステージを借りる」で選べる、最後の面（進み具合で決まる）。
func last_borrowable_stage() -> int:
	return _unlocks.last_borrowable_stage()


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
	UiSound.play(UiSound.Kind.MOVE)
	data = restored
	_changed = true
	_mouse.forget_last_cell()
	_refresh()
	_hint.show_note(note)


## いまのステージを保存する（はじめては名前を聞く）。保存できないときは、理由を下の行に出す。
func save_stage() -> void:
	UiSound.play(UiSound.Kind.DECIDE)
	_files.save()


func _on_ctrl_key(event: InputEventKey) -> void:
	match event.physical_keycode:
		KEY_S:
			get_viewport().set_input_as_handled()
			save_stage()
		KEY_O:
			get_viewport().set_input_as_handled()
			UiSound.play(UiSound.Kind.DECIDE)
			_files.load_saved()
		KEY_Z:
			get_viewport().set_input_as_handled()
			if event.shift_pressed:
				redo()
			else:
				undo()
		KEY_Y:
			get_viewport().set_input_as_handled()
			redo()


## 読みこんだステージを編集画面に出す。ファイルにあるものと同じなら、changed は false（保存していない変更なし）にする。
func open_stage(loaded_data: StageData, note: String, changed: bool = false) -> void:
	data = loaded_data
	_changed = changed
	# 別のステージを開いたので、前のステージへ戻れないようにする。
	_history.clear()
	_mouse.forget_last_cell()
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


## 「全部消す」のボタン。押しまちがえても消えないよう、先に確かめる（消したあとも Ctrl+Z で戻せる）。
func ask_clear_all() -> void:
	_enemy_menu.close()
	_parts.ask_clear()


## 置いた壁・赤い壁・穴・敵・2P〜4P を全部消す（まわりの壁・1P・床と壁の見た目はのこす）。消せたら true。
func clear_all() -> bool:
	var before: StageData = StageEditHistory.copy(data)
	if not StageEdit.clear_all(data):
		_hint.show_problem(NOTHING_TO_ERASE)
		return false
	_mouse.forget_last_cell()
	commit_edit(before)
	_hint.show_note(CLEARED_ALL)
	return true


## ステージが変わったので、壁・穴と、スタート位置の印を描き直す。
func _refresh() -> void:
	_stage.build(data)
	_overlay.show_data(data)
	# 戻す・読み込むで床が変わることがあるので、床のボタンの見た目も合わせる。
	_side.show_floor(floor_area())
	_side.show_wall(WallDarkStyle.style_of(data))
	_update_count()
	_mouse.update_blocked()


func _update_count() -> void:
	_enemy_menu.set_count(data.enemy_cells.size(), max_enemies)


func _update_buttons() -> void:
	var enemy_selected: bool = selected_enemy != StageEdit.NO_ENEMY
	_parts.show_selected(selected_part, not enemy_selected and not eraser_selected, eraser_selected)
	_mouse.show_eraser_mark()
	_enemy_menu.set_selected(selected_enemy)
	_side.show_enemy_name(_enemy_menu.last_type)
	var selected_name: String = ("%sの敵" % Constants.ENEMY_LABELS[selected_enemy]) if enemy_selected \
			else PART_LABELS[int(selected_part)]
	_hint.set_guide(_touch.guide(ERASER_GUIDE if eraser_selected else GUIDE_TEXT % selected_name))
	# マウスの位置に、いま置く物の色を下見で出す（敵はその色の四角、スタート位置は丸）。
	if enemy_selected:
		_overlay.preview_color = StageMakerOverlay.enemy_color(selected_enemy)
		_overlay.preview_round = false
	else:
		_overlay.preview_round = selected_part >= StageEdit.Part.START_1
		_overlay.preview_color = StageMakerStyle.PART_COLORS[int(selected_part)]
	_mouse.update_blocked()


## 「ステージ一覧へもどる」か Esc。保存していない変更があるときは、もどる前に確かめる（もどると消えるため）。
func ask_back() -> void:
	# メニューから選んだときも、Esc と同じ「もどる」の音にする（メニューの項目は、ふつう「決めた」になるため。
	# 同じフレームなら「もどる」のほうが大事なので、こちらが鳴る）。
	UiSound.play(UiSound.Kind.BACK)
	if not _changed:
		_go_back()
	elif not _back_dialog.visible:
		_back_dialog.popup_centered()
		# Enter をうっかり押しても消えないよう、はじめは「つづける」を選んでおく。
		_back_dialog.get_cancel_button().grab_focus()


func _go_back() -> void:
	# 確かめの窓の「消してもどる」も、ほかの画面の「タイトルへ」と同じ「もどる」の音にする。
	UiSound.play(UiSound.Kind.BACK)
	back_selected.emit()
	if not title_scene_path.is_empty():
		# ステージ集の画面から来たときは、保存したステージをそのステージ集に入れて、ステージ集の画面へもどす。
		# そうでなければ、タイトルのステージ一覧へもどす。編集していたステージを選んでおき、すぐ「遊ぶ」を押せるようにする。
		if not StageSetMake.finish(_file_menu.current_path):
			GameStart.opens_my_stages = true
			GameStart.my_stage_path = _file_menu.current_path
		ScreenWipe.change_scene(self, title_scene_path)
