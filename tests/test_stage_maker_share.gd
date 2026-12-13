extends Control
## ステージメイクの「ファイルに書き出す」と「ファイルを読み込む」（友達に渡す・もらう）の確認用。
## 編集画面を出し、メニューとファイルを選ぶ窓の操作をプログラムから送って、次のことを自動で調べて OK / NG を出す:
## ・書き出せない: 保存していない・保存したあとに変えた・敵がいない・1P がないときは、ファイルを選ぶ窓を出さずに理由を出す
## ・書き出す: メニューに 2 つの項目がある。保存したステージで「ファイルに書き出す」を選ぶと窓が出る
##   （はじめの名前は「ステージの名前.txt」）。場所を選ぶと、保存したファイルと同じ中身のファイルができ、
##   「書き出しました」と出る。保存したステージは増えず、保存したままのあつかい（Esc で確かめずにもどる）
## ・ファイルの名前: 名前の案では、ファイル名に使えない文字が _ に変わる（ファイルの中に書く名前は変わらない）。
##   .txt のついていない場所には .txt を足す。足した先に別のファイルがあるときは、書かずに理由を出す
## ・読み込む: メモ帳で保存した形（BOM と \r つき）で、敵 12 台・まだ使えない色も入ったファイルを選ぶと、
##   保存したステージに次の番号で入り、編集画面に同じステージが出る。もらったファイルは変わらない。
##   そのあとの Ctrl+S は、もらったファイルではなく、入れたほうに上書きする
## ・壊れたファイル: 1 行が短い・Shift-JIS・大きすぎる・ステージではない・ないファイルは、読み込まずに理由を出す。
##   保存したステージも、編集中のステージも変わらない
## ・確かめる: 保存していない変更があるときは、窓の前に確かめる。「つづける」で窓は出ない。
##   「読み込む」で、ファイルを選ぶ窓が出る（保存したステージの一覧ではなく）。Ctrl+O のときは一覧が出る
## ・往復: 壁・赤い壁・穴・2P〜4P・敵を置いて書き出したファイルを、新しい編集画面で読み込むと、同じステージになる
## ・OS の窓: OS の窓のように、窓が開いていても visible が false のままのときも、窓が出ているあつかいになり、
##   編集の操作（Esc・敵を置く）を受けつけない。選ばれたときは、開いたときの用事（書き出し）で動く。やめると閉じたあつかい
## ・写しの失敗: もらったファイルは正しいが、写しを入れるフォルダに書けないときは、「保存できません」と出す
## 本物の保存場所や PC のほかの場所はよごさないよう、確認用のフォルダ（TEST_FOLDER・OUT_FOLDER）だけを使い、終わったら消す。
## 調べている間は、どの PC でも同じに動くよう、OS の窓ではなく Godot の窓を使う（OS の窓は、プログラムから操作できないため）。
## 調べ終わると、新しいステージの編集画面を手でさわれる。そこでは OS の窓が出るので、本物の窓を手で確かめられる
## （保存は確認用のフォルダに入る。タイトルへは移らない）。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
## 保存したステージを入れるフォルダ（本物の user://my_stages の代わり）。
const TEST_FOLDER: String = "user://test_stage_maker_share"
## 書き出す先と、もらったファイルを置く場所（PC の「デスクトップ」などの代わり）。
const OUT_FOLDER: String = "user://test_stage_maker_share_out"
const STAGE_NAME: String = "たろうの面"
## ファイル名に使えない文字の入った名前と、そのファイルの名前の案。
const HARD_NAME: String = "星<1>:面"
const HARD_FILE_NAME: String = "星_1__面.txt"
const ALL_FORBIDDEN: String = "a/b\\c:d*e?f\"g<h>i|j"
const ALL_FORBIDDEN_FILE_NAME: String = "a_b_c_d_e_f_g_h_i_j.txt"
## Windows で使えない名前（機械の名前）と、その名前の案。
const RESERVED_NAME: String = "con"
const RESERVED_FILE_NAME: String = "con_.txt"
## 写しを入れるフォルダの代わりに置く、同じ名前のファイル（フォルダを作れなくするため）。
const BLOCKING_TEXT: String = "フォルダのじゃま"
## 確認に使うマス（新しいステージでは床）。
const ENEMY_CELL: Vector2i = Vector2i(20, 8)
const WALL_CELL: Vector2i = Vector2i(12, 6)
const BREAKABLE_CELL: Vector2i = Vector2i(13, 6)
const HOLE_CELL: Vector2i = Vector2i(14, 6)
const START_CELLS: Array[Vector2i] = [Vector2i(2, 12), Vector2i(4, 12), Vector2i(6, 12)]
const ROUND_ENEMIES: Dictionary[String, Vector2i] = {
	"gray": Vector2i(18, 4), "red": Vector2i(20, 10), "graybrown": Vector2i(22, 14),
}
## 敵 12 台のステージの、敵を置くマス（1 行に並べる）。
const FULL_ENEMY_ROW: int = 12
const FULL_FIRST_COL: int = 2
const FULL_COL_STEP: int = 2
## 壊れたファイルで、1 文字へらす行（ファイルの 5 行目 ＝ 地図の 4 行目）。
const SHORT_LINE: int = 5
## 入力を送ってから、画面が受け取るまでに待つフレーム数。
const INPUT_FRAMES: int = 2
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = [
	"書き出せない", "書き出す", "ファイルの名前", "読み込む", "壊れたファイル", "確かめる", "往復",
	"OS の窓", "写しの失敗",
]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

## 「たろう」を Shift-JIS で書いたバイト（UTF-8 ではないファイルを作るため）。
var _sjis_name: PackedByteArray = PackedByteArray([0x82, 0xBD, 0x82, 0xEB, 0x82, 0xA4])
var _maker: StageMaker = null
var _menu: StageMakerFileMenu = null
var _dialog: StageFileDialog = null
var _hint: StageMakerHint = null
var _panel: ColorRect = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []
var _back_count: int = 0


func _ready() -> void:
	# この確認の画面がクリックを受け取ってしまわないよう、マウスは下の編集画面へ通す。
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	_clear_folders()
	DirAccess.make_dir_recursive_absolute(OUT_FOLDER)
	_set_check(0, await _check_cannot_export())
	_set_check(1, await _check_export())
	_set_check(2, await _check_file_name())
	_set_check(3, await _check_import())
	_set_check(4, await _check_broken())
	_set_check(5, await _check_ask())
	_set_check(6, await _check_round_trip())
	_set_check(7, await _check_native_like())
	_set_check(8, await _check_copy_failed())
	_clear_folders(false)
	var parts: PackedStringArray = PackedStringArray()
	var failed: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
		if _checks[index] != Check.OK:
			failed.append(CHECK_NAMES[index])
	print("書き出しと読み込みの確認: " + " / ".join(parts))
	# 調べ終わったら、新しいステージを手でさわれるようにする（ここからは OS の窓が出る）。
	await _new_maker(true, true)
	_label.text = ("書き出しと読み込みの確認: %d 項目すべて OK" % CHECK_NAMES.size() if failed.is_empty()
			else "書き出しと読み込みの確認: NG（%s）" % "・".join(failed))
	_fit_panel()


func _check_cannot_export() -> bool:
	await _new_maker()
	await _place_enemy("gray", ENEMY_CELL)
	# 一度も保存していないステージ。
	await _choose_item(StageMakerFileMenu.Item.EXPORT)
	var not_saved: String = _hint.problem
	var shown: bool = _dialog.visible
	# 保存したあとに、敵を 1 台足す。
	await _save_as(STAGE_NAME)
	await _place_enemy("brown", WALL_CELL)
	await _choose_item(StageMakerFileMenu.Item.EXPORT)
	var changed: String = _hint.problem
	shown = shown or _dialog.visible
	# 保存し直すと、書き出せる。
	await _press_key(KEY_S, true)
	await _choose_item(StageMakerFileMenu.Item.EXPORT)
	var after_save: bool = _dialog.visible
	_close_dialog()
	await _wait()
	# 1P・敵の条件（メモ帳で書きかえたファイルを読み込んだとき）。
	var empty: StageData = StageEdit.make_new()
	var no_enemy: String = StageEditProblem.for_export(empty, true, false)
	StageEdit.erase(empty, StageEdit.DEFAULT_START)
	StageEdit.place_enemy(empty, "gray", ENEMY_CELL, StageEdit.MAX_ENEMIES)
	var no_start: String = StageEditProblem.for_export(empty, true, false)
	_notes[0] = "保存していない → 「%s」、保存したあとに変えた → 「%s」、窓 %s、保存し直す → 窓 %s、敵 0 台 → 「%s」、1P なし → 「%s」、できたファイル %d 個" % [
			not_saved, changed, _shown(shown), _shown(after_save), no_enemy, no_start, _out_count()]
	return (not_saved == StageEditProblem.EXPORT_NOT_SAVED and changed == StageEditProblem.EXPORT_CHANGED
			and not shown and after_save and no_enemy == StageEditProblem.EXPORT_NO_ENEMY
			and no_start == StageEditProblem.EXPORT_NO_START and _out_count() == 0)


func _check_export() -> bool:
	_clear_folders()
	await _new_maker()
	await _place_enemy("blue", ENEMY_CELL)
	await _save_as(STAGE_NAME)
	var saved_text: String = _read_text(_menu.current_path)
	var popup: PopupMenu = _menu.get_popup()
	var export_index: int = popup.get_item_index(StageMakerFileMenu.Item.EXPORT)
	var import_index: int = popup.get_item_index(StageMakerFileMenu.Item.IMPORT)
	var in_menu: bool = (popup.item_count == StageMakerFileMenu.ITEM_LABELS.size()
			and export_index == popup.get_item_index(StageMakerFileMenu.Item.LOAD) + 1
			and import_index == export_index + 1
			and popup.get_item_index(StageMakerFileMenu.Item.BACK) == import_index + 1
			and popup.get_item_text(export_index).begins_with(StageFileDialog.EXPORT_TITLE)
			and popup.get_item_text(import_index).begins_with(StageFileDialog.IMPORT_TITLE))
	await _choose_item(StageMakerFileMenu.Item.EXPORT)
	var asked: bool = (_dialog.visible and _dialog.file_mode == FileDialog.FILE_MODE_SAVE_FILE
			and _dialog.title == StageFileDialog.EXPORT_TITLE)
	var suggested: String = _dialog.current_file
	# 窓が出ている間は、編集の操作を受けつけない。
	var blocked: bool = _menu.is_dialog_open()
	var path: String = _out_path("abc.txt")
	await _pick(path)
	var same: bool = _read_text(path) == saved_text
	var closed: bool = not _dialog.visible and not _menu.is_dialog_open()
	var note: String = _hint.note
	_back_count = 0
	await _press_key(KEY_ESCAPE)
	var back_dialog: ConfirmationDialog = _maker.find_child("BackDialog", true, false) as ConfirmationDialog
	# 書き出しても、保存したままのあつかいは変わらない（Esc で、確かめずにもどる）。
	var left: bool = not back_dialog.visible and _back_count == 1
	_notes[1] = "メニューの項目 %s、窓 %s（はじめの名前「%s」、出ている間は編集を止める %s）、ファイルの中身は保存と%s、知らせ「%s」、保存したステージ %d 個、Esc → 確かめずにもどる %s" % [
			"あり" if in_menu else "なし", _shown(asked), suggested, _yes(blocked), "同じ" if same else "ちがう",
			note, _file_count(), _yes(left)]
	return (in_menu and asked and suggested == STAGE_NAME + CustomStageStore.FILE_EXTENSION
			and blocked and same and closed and note == "書き出しました: abc.txt" and _file_count() == 1
			and left)


func _check_file_name() -> bool:
	var all_replaced: String = CustomStageStore.suggest_file_name(ALL_FORBIDDEN)
	var reserved: String = CustomStageStore.suggest_file_name(RESERVED_NAME)
	var reserved_upper: String = CustomStageStore.suggest_file_name(RESERVED_NAME.to_upper())
	# 使えない文字の入った名前で保存してから、書き出す。
	await _new_maker()
	await _place_enemy("blue", ENEMY_CELL)
	await _save_as(HARD_NAME)
	await _choose_item(StageMakerFileMenu.Item.EXPORT)
	var suggested: String = _dialog.current_file
	# .txt のついていない場所は、窓を通さずに渡す（Godot の窓は自分で .txt を足すが、OS の窓は足さないことがあるため）。
	_close_dialog()
	var bare: String = _out_path("bare")
	_menu.export_to_path(bare)
	await _wait()
	var added: bool = FileAccess.file_exists(bare + CustomStageStore.FILE_EXTENSION) and not FileAccess.file_exists(bare)
	var inner: bool = _read_text(bare + CustomStageStore.FILE_EXTENSION).begins_with(
			CustomStageFile.NAME_PREFIX + HARD_NAME + "\n")
	var note: String = _hint.note
	# .txt を足した先に、別のファイルがあるとき。
	var taken: String = _out_path("taken.txt")
	_write_text(taken, "だいじなメモ")
	await _choose_item(StageMakerFileMenu.Item.EXPORT)
	_close_dialog()
	_menu.export_to_path(taken.trim_suffix(CustomStageStore.FILE_EXTENSION))
	await _wait()
	var refused: bool = (_hint.problem == CustomStageStore.EXPORT_EXISTS % "taken.txt"
			and _read_text(taken) == "だいじなメモ")
	_notes[2] = "「%s」→「%s」、「%s」→「%s」、「%s」→ 窓の名前「%s」・中の名前は元のまま %s、.txt なし →「%s」、足した先にファイルあり →「%s」・中身 %s" % [
			ALL_FORBIDDEN, all_replaced, RESERVED_NAME, reserved, HARD_NAME, suggested, _yes(inner), note, _hint.problem,
			"そのまま" if _read_text(taken) == "だいじなメモ" else "変わった"]
	return (all_replaced == ALL_FORBIDDEN_FILE_NAME and reserved == RESERVED_FILE_NAME
			and reserved_upper == RESERVED_NAME.to_upper() + "_" + CustomStageStore.FILE_EXTENSION and suggested == HARD_FILE_NAME and added and inner
			and note == "書き出しました: bare.txt" and refused)


func _check_import() -> bool:
	_clear_folders()
	var canonical: String = CustomStageFile.to_text(_full_enemy_stage(), STAGE_NAME)
	var source: String = _out_path("tomo.txt")
	# メモ帳で保存した形（先頭に BOM、行の終わりに \r）にしておく。
	_write_text(source, CustomStageFile.BOM + canonical.replace("\n", "\r\n"))
	var before: PackedByteArray = FileAccess.get_file_as_bytes(source)
	# 進み具合ははじめのまま（置けるのは灰と茶だけ、8 台まで）。それでも、もらったステージは開ける。
	await _new_maker(false)
	await _choose_item(StageMakerFileMenu.Item.IMPORT)
	var asked: bool = (_dialog.visible and _dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE
			and _dialog.title == StageFileDialog.IMPORT_TITLE)
	await _pick(source)
	var copy_name: String = _menu.current_path.get_file()
	var copy_same: bool = _read_text(_menu.current_path) == canonical
	var opened: bool = CustomStageFile.to_text(_maker.data, _menu.current_name) == canonical
	var count_text: String = (_maker.find_child("EnemyMenu", true, false) as Button).text
	var note: String = _hint.note
	_back_count = 0
	await _press_key(KEY_ESCAPE)
	var back_dialog: Window = _maker.find_child("BackDialog", true, false) as Window
	var no_ask: bool = _back_count == 1 and not back_dialog.visible
	# 壁を足して Ctrl+S → 入れたほうに上書きする（もらったファイルは変わらない）。
	_maker.select_part(StageEdit.Part.WALL)
	await _click(WALL_CELL, MOUSE_BUTTON_LEFT)
	await _press_key(KEY_S, true)
	var saved: CustomStageFile.Parsed = CustomStageStore.new(TEST_FOLDER).read(_menu.current_path)
	var copy_updated: bool = saved.data != null and saved.data.wall_cells.has(WALL_CELL) and _file_count() == 1
	var source_same: bool = FileAccess.get_file_as_bytes(source) == before
	# 同じファイルをもう一度読み込むと、次の番号で入る。
	await _choose_item(StageMakerFileMenu.Item.IMPORT)
	await _pick(source)
	var second_name: String = _menu.current_path.get_file()
	_notes[3] = "窓 %s、入った先 %s（中身はこのゲームの形 %s）、開いたステージ %s（%s）、知らせ「%s」、Esc → もどる %d 回、Ctrl+S → 入れたほうに上書き %s・もらったファイルはそのまま %s、もう一度 → %s（保存したステージ %d 個）" % [
			_shown(asked), copy_name, _yes(copy_same), "同じ" if opened else "ちがう", count_text, note, _back_count,
			_yes(copy_updated), _yes(source_same), second_name, _file_count()]
	return (asked and copy_name == "my_stage_01.txt" and copy_same and opened and count_text.contains("12/8")
			and note == "ファイルを読み込みました: %s（保存したステージに入れました）" % STAGE_NAME and no_ask
			and copy_updated and source_same and second_name == "my_stage_02.txt" and _file_count() == 2)


func _check_broken() -> bool:
	# 前の確認の続き（保存したステージが 2 つあり、編集画面には、もらったステージが出ている）。
	var good: String = CustomStageFile.to_text(_full_enemy_stage(), STAGE_NAME)
	var lines: PackedStringArray = good.split("\n")
	lines[SHORT_LINE - 1] = lines[SHORT_LINE - 1].left(Constants.STAGE_COLS - 1)
	var map_and_items: String = good.substr(good.find("\n"))
	# ファイルの名前 → [中身（null なら、ファイルを作らない）, 出るはずの理由]
	var cases: Dictionary[String, Array] = {
		"short.txt": ["\n".join(lines).to_utf8_buffer(), "%d 行目が %d 文字です（%d 文字必要）" % [
				SHORT_LINE, Constants.STAGE_COLS - 1, Constants.STAGE_COLS]],
		"sjis.txt": [CustomStageFile.NAME_PREFIX.to_utf8_buffer() + _sjis_name + map_and_items.to_utf8_buffer(),
				CustomStageStore.NOT_UTF8],
		"big.txt": [(good + "\n".repeat(CustomStageStore.MAX_FILE_BYTES)).to_utf8_buffer(), "ファイルが大きすぎます"],
		"memo.txt": ["きょうの宿題\n".to_utf8_buffer(), "1 行目に「%s名前」がありません" % CustomStageFile.NAME_PREFIX],
		"nothing.txt": [null, "ファイルが開けません"],
	}
	var before_text: String = CustomStageFile.to_text(_maker.data, _menu.current_name)
	var before_path: String = _menu.current_path
	var before_count: int = _file_count()
	var results: PackedStringArray = PackedStringArray()
	var all_ok: bool = true
	for file_name: String in cases:
		var path: String = _out_path(file_name)
		await _choose_item(StageMakerFileMenu.Item.IMPORT)
		if cases[file_name][0] == null:
			# ないファイルは窓では選べないので、選ばれたあとの処理を直接呼ぶ（選んだあとで消された場合にあたる）。
			_close_dialog()
			_menu.import_from_path(path)
			await _wait()
		else:
			_write_bytes(path, cases[file_name][0])
			await _pick(path)
		var unchanged: bool = (_file_count() == before_count and _menu.current_path == before_path
				and CustomStageFile.to_text(_maker.data, _menu.current_name) == before_text)
		var ok: bool = (_hint.problem == StageMakerFileMenu.IMPORT_FAILED % cases[file_name][1] and unchanged
				and not _dialog.visible)
		all_ok = all_ok and ok
		results.append("%s →「%s」%s" % [file_name, _hint.problem, "" if unchanged else "（ステージが変わった）"])
	_notes[4] = "%s、保存したステージ %d 個のまま %s" % ["、".join(results), before_count,
			_yes(_file_count() == before_count)]
	return all_ok


func _check_ask() -> bool:
	# 前の確認の続きのフォルダ（保存したステージが 2 つある）で、新しい編集画面を使う。
	await _new_maker()
	await _place_enemy("red", ENEMY_CELL)
	var discard_dialog: ConfirmationDialog = _find_window("DiscardDialog") as ConfirmationDialog
	var load_dialog: Window = _find_window("LoadDialog")
	await _choose_item(StageMakerFileMenu.Item.IMPORT)
	var asked: bool = discard_dialog.visible and not _dialog.visible
	var cancel_focused: bool = discard_dialog.get_cancel_button().has_focus()
	discard_dialog.get_cancel_button().pressed.emit()
	await _wait()
	var stayed: bool = not _dialog.visible and not discard_dialog.visible
	await _choose_item(StageMakerFileMenu.Item.IMPORT)
	discard_dialog.get_ok_button().pressed.emit()
	await _wait()
	var file_asked: bool = (_dialog.visible and _dialog.file_mode == FileDialog.FILE_MODE_OPEN_FILE
			and not load_dialog.visible)
	# ファイルを選ばずに窓を閉じると、何も変わらない。
	_dialog.get_cancel_button().pressed.emit()
	await _wait()
	var kept: bool = not _dialog.visible and _maker.data.enemy_cells.has(ENEMY_CELL)
	# そのあとの Ctrl+O は、ファイルを選ぶ窓ではなく、保存したステージの一覧へ進む。
	await _press_key(KEY_O, true)
	discard_dialog.get_ok_button().pressed.emit()
	await _wait()
	var list_asked: bool = load_dialog.visible and not _dialog.visible
	load_dialog.hide()
	await _wait()
	_notes[5] = "変更ありで「ファイルを読み込む」→ 確かめの窓 %s（はじめは「つづける」%s）、「つづける」→ 窓 %s、「読み込む」→ ファイルを選ぶ窓 %s、閉じる → 敵 %s、Ctrl+O →「読み込む」→ 一覧 %s" % [
			_shown(asked), _yes(cancel_focused), _shown(not stayed), _shown(file_asked), "残る" if kept else "消えた",
			_shown(list_asked)]
	return asked and cancel_focused and stayed and file_asked and kept and list_asked


func _check_round_trip() -> bool:
	_clear_folders()
	await _new_maker()
	StageEdit.place(_maker.data, StageEdit.Part.WALL, WALL_CELL)
	StageEdit.place(_maker.data, StageEdit.Part.BREAKABLE, BREAKABLE_CELL)
	StageEdit.place(_maker.data, StageEdit.Part.HOLE, HOLE_CELL)
	for index: int in START_CELLS.size():
		StageEdit.place(_maker.data, StageEdit.START_PARTS[index + 1], START_CELLS[index])
	for type: String in ROUND_ENEMIES:
		StageEdit.place_enemy(_maker.data, type, ROUND_ENEMIES[type], StageEdit.MAX_ENEMIES)
	await _place_enemy("blue", ENEMY_CELL)
	await _save_as(STAGE_NAME)
	var saved_text: String = _read_text(_menu.current_path)
	await _choose_item(StageMakerFileMenu.Item.EXPORT)
	var suggested: String = _dialog.current_file
	var path: String = _out_path("round.txt")
	await _pick(path)
	var exported_same: bool = _read_text(path) == saved_text
	# 新しい編集画面（もらった人の画面にあたる）で読み込む。
	await _new_maker()
	await _choose_item(StageMakerFileMenu.Item.IMPORT)
	await _pick(path)
	var data: StageData = _maker.data
	var back_same: bool = CustomStageFile.to_text(data, _menu.current_name) == saved_text
	var has_all: bool = (data.wall_cells.has(WALL_CELL) and data.breakable_cells.has(BREAKABLE_CELL)
			and data.hole_cells.has(HOLE_CELL) and data.player_starts.slice(1) == START_CELLS
			and data.enemy_cells.size() == ROUND_ENEMIES.size() + 1)
	_notes[6] = "窓の名前「%s」、書き出したファイルは保存と%s、読み込んだステージは%s（名前「%s」、壁・赤い壁・穴・2P〜4P・敵 %d 台 %s）、入った先 %s" % [
			suggested, "同じ" if exported_same else "ちがう", "同じ" if back_same else "ちがう", _menu.current_name,
			data.enemy_cells.size(), "あり" if has_all else "なし", _menu.current_path.get_file()]
	return (suggested == STAGE_NAME + CustomStageStore.FILE_EXTENSION and exported_same and back_same and has_all
			and _menu.current_name == STAGE_NAME and _menu.current_path.get_file() == "my_stage_02.txt")


## 編集画面を新しく作り直す（保存は確認用のフォルダへ。「もどる」でも、タイトルへは移らない）。
## all_colors が true なら、進み具合に関係なく 12 色を置けるようにする（上限は、はじめの 8 台のまま）。
## native が false なら、ファイルを選ぶ窓を Godot の窓にする（プログラムから操作するため）。
func _check_native_like() -> bool:
	await _new_maker()
	await _place_enemy("blue", ENEMY_CELL)
	await _save_as(STAGE_NAME)
	var enemies: int = _maker.data.enemy_cells.size()
	await _choose_item(StageMakerFileMenu.Item.EXPORT)
	# OS の窓では、Godot の窓は出ない（visible は false のまま）。それと同じ形にする。
	_dialog.hide()
	await _wait()
	var open: bool = _menu.is_dialog_open()
	_back_count = 0
	await _press_key(KEY_ESCAPE)
	var back_dialog: ConfirmationDialog = _maker.find_child("BackDialog", true, false) as ConfirmationDialog
	var esc_blocked: bool = not back_dialog.visible and _back_count == 0
	await _place_enemy("red", WALL_CELL)
	var place_blocked: bool = _maker.data.enemy_cells.size() == enemies
	# 窓の状態が読み込み用に変わっていても、開いたときの用事（書き出し）で動く。
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	var saved: int = _file_count()
	var path: String = _out_path("native.txt")
	_dialog.file_selected.emit(path)
	await _wait()
	var exported: bool = FileAccess.file_exists(path) and _file_count() == saved
	var closed_after_pick: bool = not _menu.is_dialog_open()
	# 読み込みの窓を開いて、選ばずにやめたとき。
	await _choose_item(StageMakerFileMenu.Item.IMPORT)
	var discard_dialog: ConfirmationDialog = _find_window("DiscardDialog") as ConfirmationDialog
	if discard_dialog.visible:
		discard_dialog.get_ok_button().pressed.emit()
		await _wait()
	_dialog.hide()
	var open_import: bool = _menu.is_dialog_open()
	_dialog.canceled.emit()
	await _wait()
	var closed_after_cancel: bool = not _menu.is_dialog_open()
	_notes[7] = "窓が見えなくても開いている %s、Esc %s、敵を置く %s、選ぶ → 書き出し %s・閉じた %s、読み込みの窓 %s → やめる → 閉じた %s" % [
			_yes(open), "効かない" if esc_blocked else "効いた", "効かない" if place_blocked else "置けた",
			_yes(exported), _yes(closed_after_pick), _shown(open_import), _yes(closed_after_cancel)]
	return (open and esc_blocked and place_blocked and exported and closed_after_pick and open_import
			and closed_after_cancel)


func _check_copy_failed() -> bool:
	_clear_folders()
	await _new_maker()
	await _place_enemy("blue", ENEMY_CELL)
	var source: String = _out_path("copy_source.txt")
	CustomStageStore.export_to(source, _maker.data, STAGE_NAME)
	# 写しを入れるフォルダの場所に、同じ名前のファイルを置いて、フォルダを作れなくする。
	_write_text(TEST_FOLDER, BLOCKING_TEXT)
	await _new_maker()
	await _choose_item(StageMakerFileMenu.Item.IMPORT)
	await _pick(source)
	var problem: String = _hint.problem
	var told: bool = (problem.begins_with(StageMakerFileMenu.IMPORT_COPY_FAILED.get_slice("%s", 0))
			and not problem.begins_with(StageMakerFileMenu.IMPORT_FAILED.get_slice("%s", 0)))
	var kept: bool = _menu.current_path.is_empty() and _read_text(TEST_FOLDER) == BLOCKING_TEXT
	_close_dialog()
	DirAccess.remove_absolute(TEST_FOLDER)
	_notes[8] = "出た文「%s」、じゃまなファイル・編集中のステージ %s" % [problem, "そのまま" if kept else "変わった"]
	return told and kept


func _new_maker(all_colors: bool = true, native: bool = false) -> void:
	if _maker != null:
		remove_child(_maker)
		_maker.queue_free()
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.back_selected.connect(func() -> void: _back_count += 1)
	_menu = _maker.find_child("FileMenu", true, false) as StageMakerFileMenu
	_menu.folder = TEST_FOLDER
	add_child(_maker)
	_maker.apply_unlocks(StageMakerUnlocks.new(StageMakerUnlocks.EVERY_STAGE if all_colors else GameStart.FIRST_STAGE, false))
	move_child(_maker, 0)
	_hint = _maker.find_child("HintLabel", true, false) as StageMakerHint
	_dialog = _find_window("FileDialog") as StageFileDialog
	_dialog.use_native_dialog = native
	await _wait()


## 敵 12 台（12 色を 1 台ずつ）のステージ。はじめの進み具合では、置けない色と台数。
func _full_enemy_stage() -> StageData:
	var data: StageData = StageEdit.make_new()
	var types: Array = Constants.ENEMY_LABELS.keys()
	for index: int in types.size():
		var cell: Vector2i = Vector2i(FULL_FIRST_COL + index * FULL_COL_STEP, FULL_ENEMY_ROW)
		StageEdit.place_enemy(data, types[index], cell, StageEdit.MAX_ENEMIES_FULL)
	return data


## いまのステージを、stage_name という名前で保存する（はじめての保存で出る、名前の窓に入れる）。
func _save_as(stage_name: String) -> void:
	await _press_key(KEY_S, true)
	var name_dialog: ConfirmationDialog = _find_window("NameDialog") as ConfirmationDialog
	(name_dialog.find_child("NameEdit", true, false) as LineEdit).text = stage_name
	name_dialog.get_ok_button().pressed.emit()
	await _wait()


func _choose_item(item: StageMakerFileMenu.Item) -> void:
	_menu.get_popup().id_pressed.emit(item)
	await _wait()


## ファイルを選ぶ窓で path を選ぶ（場所と名前を入れて、決めるボタンを押す）。
func _pick(path: String) -> void:
	_dialog.current_path = path
	_dialog.get_ok_button().pressed.emit()
	await _wait()


func _place_enemy(type: String, cell: Vector2i) -> void:
	_maker.select_enemy(type)
	await _click(cell, MOUSE_BUTTON_LEFT)


## ファイルを選ぶ窓を、選ばずに閉じる（やめるのと同じ）。
func _close_dialog() -> void:
	_dialog.hide()
	_dialog.canceled.emit()


func _find_window(window_name: String) -> Window:
	return _menu.find_child(window_name, true, false) as Window


## ファイルを選ぶ窓は PC の中の場所で選ぶので、user:// を PC の中の場所に直す。
func _out_path(file_name: String) -> String:
	return ProjectSettings.globalize_path(OUT_FOLDER).path_join(file_name)


func _file_count() -> int:
	return CustomStageStore.new(TEST_FOLDER).list().size()


func _out_count() -> int:
	return DirAccess.get_files_at(OUT_FOLDER).size()


func _read_text(path: String) -> String:
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""


func _write_text(path: String, text: String) -> void:
	_write_bytes(path, text.to_utf8_buffer())


func _write_bytes(path: String, bytes: PackedByteArray) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_buffer(bytes)
	file.close()


## 確認用のフォルダを空にする。keep_out なら、書き出す先のフォルダは空のまま作り直す（このあとの確認で使うため）。
## 最後のあと片づけでは作り直さず、何も残さない。
func _clear_folders(keep_out: bool = true) -> void:
	for folder: String in [TEST_FOLDER, OUT_FOLDER]:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for file_name: String in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file_name))
		DirAccess.remove_absolute(folder)
	if keep_out:
		DirAccess.make_dir_recursive_absolute(OUT_FOLDER)


static func _yes(value: bool) -> String:
	return "はい" if value else "いいえ"


static func _shown(value: bool) -> String:
	return "出た" if value else "出ない"


func _click(cell: Vector2i, button: MouseButton) -> void:
	var point: Vector2 = _maker.cell_to_screen(cell)
	await _send_button(point, button, true)
	await _send_button(point, button, false)


func _send_button(point: Vector2, button: MouseButton, pressed: bool) -> void:
	var event: InputEventMouseButton = InputEventMouseButton.new()
	# 送る位置は、ウィンドウの上の位置に直す（画面の大きさが変わっていても、同じマスに届くように）。
	event.position = get_viewport().get_final_transform() * point
	event.global_position = event.position
	event.button_index = button
	event.pressed = pressed
	Input.parse_input_event(event)
	await _wait()


func _press_key(key: Key, ctrl: bool = false) -> void:
	for pressed: bool in [true, false]:
		var event: InputEventKey = InputEventKey.new()
		event.physical_keycode = key
		event.ctrl_pressed = ctrl
		event.pressed = pressed
		Input.parse_input_event(event)
		await _wait()


func _wait() -> void:
	for frame: int in INPUT_FRAMES:
		await get_tree().process_frame


func _set_check(index: int, ok: bool) -> void:
	_checks[index] = Check.OK if ok else Check.NG
	_update_label()


func _make_panel() -> void:
	_panel = ColorRect.new()
	_panel.color = PANEL_COLOR
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_label = Label.new()
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_panel.add_child(_label)


func _update_label() -> void:
	var lines: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		lines.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	_label.text = "\n".join(lines)
	_fit_panel()


func _fit_panel() -> void:
	_label.reset_size()
	_panel.size = _label.get_combined_minimum_size() + Vector2(TEXT_MARGIN * 2.0, 4.0)
