extends Control
## 自作ステージのファイル（scripts/custom_stage_file.gd）と、入れておくフォルダ（scripts/custom_stage_store.gd）の確認用。
## 次のことを自動で調べて OK / NG を出す:
## ・往復: 壁・赤い壁・穴・1P〜4P・敵 12 台のステージを文字にして読み戻すと、同じステージと名前に戻る
## ・形: 1 行目が name=、続く 18 行が 26 文字の地図（P は 1P の位置）、そのあとに start と enemy の行
## ・壊れたファイル: 形のおかしいファイル（下の _broken_cases）を、どれも読めないと見分け、何行目か・なぜかを返す
## ・ゆるす: 先頭の BOM、行の終わりの \r、空の行があっても読める
## ・フォルダ: 名前は my_stage_01.txt から順につく。一覧に名前と日時が出て、読めないファイルは理由つきで出る
## 本物の保存場所はよごさないよう、確認用のフォルダ（TEST_FOLDER）を使い、終わったら消す。

enum Check { WAITING, OK, NG }

const TEST_FOLDER: String = "user://test_custom_stage_file"
const STAGE_NAME: String = "ためしのステージ"
const WALLS: Array[Vector2i] = [Vector2i(5, 5), Vector2i(6, 5), Vector2i(7, 5)]
const BREAKABLES: Array[Vector2i] = [Vector2i(10, 10), Vector2i(10, 11)]
const HOLES: Array[Vector2i] = [Vector2i(15, 3), Vector2i(16, 3)]
const STARTS: Array[Vector2i] = [Vector2i(2, 8), Vector2i(2, 10), Vector2i(4, 8), Vector2i(4, 10)]
## 敵は 12 台（いちばん上の上限）。色は前から 12 種類を1台ずつ、2 段に 6 台ずつ並べる（13 種類目からは上限で置けない）。
const ENEMY_ROW: int = 14
const FIRST_ENEMY_COL: int = 3
const ENEMY_COL_STEP: int = 3
const ENEMIES_PER_ROW: int = 6
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = ["往復", "形", "壊れたファイル", "ゆるす", "フォルダ"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]
## 壊れたファイルの作り方と、返ってくるはずの理由の一部。
## 作り方は「よいファイルの何行目を何に変えるか」（行は 1 から。-1 は最後に足す、0 は全部を置きかえる）。
var _broken_cases: Array[Array] = [
	[0, "", "1 行目"],
	[1, "stage=だめ", "1 行目"],
	[1, "name=", "名前は"],
	[1, "name=あいうえおかきくけこさしすせそたちつてとな", "名前は"],
	[3, "#" + ".".repeat(24) + "#.", "3 行目が 27 文字"],
	[3, "#" + ".".repeat(23) + "#", "3 行目が 25 文字"],
	[4, "#....X" + ".".repeat(19) + "#", "使えない記号「X」"],
	[5, ".".repeat(25) + "#", "まわりは #"],
	[10, "#" + ".".repeat(24) + "#", "P（1P のスタート位置）が 0 個"],
	[-1, "enemy silver 20 7", "敵の色「silver」"],
	[-1, "enemy gray 0 7", "床ではありません"],
	[-1, "enemy gray 6 5", "床ではありません"],
	[-1, "enemy gray 2 8", "ほかのもの"],
	[-1, "start 5 20 7", "番号は 2〜4"],
	[-1, "start 2 20 7", "2P のスタート位置が 2 つ"],
	[-1, "enemy gray 3", "読めません"],
	[-1, "enemy gray x 3", "読めません"],
	[-1, "door 3 4 5", "「door」"],
	[-1, "enemy gray 23 14", "敵は 12 台まで"],
]

var _label: Label = null
var _panel: ColorRect = null
var _checks: Array[Check] = []
var _notes: Array[String] = []


func _ready() -> void:
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_set_check(0, _check_round_trip())
	_set_check(1, _check_shape())
	_set_check(2, _check_broken())
	_set_check(3, _check_lenient())
	_set_check(4, _check_store())
	var parts: PackedStringArray = PackedStringArray()
	var failed: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
		if _checks[index] != Check.OK:
			failed.append(CHECK_NAMES[index])
	print("自作ステージのファイルの確認: " + " / ".join(parts))
	_label.text += "\n" + ("自作ステージのファイルの確認: %d 項目すべて OK" % CHECK_NAMES.size() if failed.is_empty()
			else "自作ステージのファイルの確認: NG（%s）" % "・".join(failed))
	_fit_panel()


func _check_round_trip() -> bool:
	var data: StageData = _make_stage()
	var parsed: CustomStageFile.Parsed = CustomStageFile.parse(CustomStageFile.to_text(data, STAGE_NAME))
	var same: bool = parsed.data != null and _same_stage(data, parsed.data)
	_notes[0] = "名前「%s」、ステージは%s、敵 %d 台%s" % [parsed.stage_name, "同じ" if same else "ちがう",
			0 if parsed.data == null else parsed.data.enemy_cells.size(),
			"" if parsed.error.is_empty() else "、理由: " + parsed.error]
	return same and parsed.stage_name == STAGE_NAME and parsed.error.is_empty()


func _check_shape() -> bool:
	var lines: PackedStringArray = _good_lines(true)
	var map_ok: bool = true
	for row: int in Constants.STAGE_ROWS:
		map_ok = map_ok and lines[1 + row].length() == Constants.STAGE_COLS
	var player_row: String = lines[1 + STARTS[0].y]
	var after_map: PackedStringArray = lines.slice(1 + Constants.STAGE_ROWS)
	var starts: int = 0
	var enemies: int = 0
	for line: String in after_map:
		starts += 1 if line.begins_with("start ") else 0
		enemies += 1 if line.begins_with("enemy ") else 0
	_notes[1] = "1 行目「%s」、地図 %d 行 %s、P の位置 %s、start %d 行、enemy %d 行" % [lines[0],
			Constants.STAGE_ROWS, "26 文字" if map_ok else "文字数ちがい", player_row[STARTS[0].x], starts, enemies]
	return (lines[0] == "name=" + STAGE_NAME and map_ok and player_row[STARTS[0].x] == "P"
			and starts == STARTS.size() - 1 and enemies == mini(Constants.ENEMY_LABELS.size(), StageEdit.MAX_ENEMIES_FULL))


func _check_broken() -> bool:
	var missed: PackedStringArray = PackedStringArray()
	for broken: Array in _broken_cases:
		var lines: PackedStringArray = _good_lines(broken[2] == "敵は 12 台まで")
		var line_number: int = broken[0]
		if line_number == 0:
			lines = PackedStringArray([broken[1]])
		elif line_number < 0:
			lines.append(broken[1])
		else:
			lines[line_number - 1] = broken[1]
		var parsed: CustomStageFile.Parsed = CustomStageFile.parse("\n".join(lines))
		if parsed.data != null or not parsed.error.contains(broken[2]):
			missed.append("「%s」→「%s」" % [broken[1], parsed.error])
	_notes[2] = "%d 通り中 %d 通りを見分けた%s" % [_broken_cases.size(), _broken_cases.size() - missed.size(),
			"" if missed.is_empty() else "。見分けられない: " + "、".join(missed)]
	return missed.is_empty()


func _check_lenient() -> bool:
	var lines: PackedStringArray = _good_lines(true)
	# 地図のあとに空の行をはさみ、行の終わりを \r\n にして、先頭に BOM をつける（Windows のメモ帳で保存した形）。
	lines.insert(1 + Constants.STAGE_ROWS, "")
	lines.insert(0, "")
	var text: String = CustomStageFile.BOM + "\r\n".join(lines) + "\r\n\r\n"
	var parsed: CustomStageFile.Parsed = CustomStageFile.parse(text)
	var same: bool = parsed.data != null and _same_stage(_make_stage(), parsed.data)
	_notes[3] = "BOM・\\r・空の行つき → %s" % ("読めた" if same else "読めない（%s）" % parsed.error)
	return same and parsed.stage_name == STAGE_NAME


func _check_store() -> bool:
	_clear_folder()
	var store: CustomStageStore = CustomStageStore.new(TEST_FOLDER)
	var empty: bool = store.list().is_empty()
	var first_path: String = store.next_path()
	var written: String = store.write(first_path, _make_stage(), STAGE_NAME)
	var second_path: String = store.next_path()
	# 読めないファイルも1つ置く（手で壊したつもり）。
	var broken: FileAccess = FileAccess.open(second_path, FileAccess.WRITE)
	broken.store_string("name=こわれた\n#####\n")
	broken.close()
	var entries: Array[CustomStageStore.Entry] = store.list()
	var ok_entry: bool = (entries.size() == 2 and entries[0].stage_name == STAGE_NAME and entries[0].error.is_empty()
			and entries[0].modified > 0)
	var broken_entry: bool = entries.size() == 2 and not entries[1].error.is_empty()
	var read_back: CustomStageFile.Parsed = store.read(first_path)
	var same: bool = read_back.data != null and _same_stage(_make_stage(), read_back.data)
	_notes[4] = "はじめは空 %s、1つ目 %s、2つ目 %s、一覧 %d 個（%s）、読み戻し %s" % [_yes(empty),
			first_path.get_file(), second_path.get_file(), entries.size(),
			"、".join(PackedStringArray(entries.map(func(entry: CustomStageStore.Entry) -> String:
				return entry.stage_name if entry.error.is_empty() else "読めない: " + entry.error))),
			"同じ" if same else "ちがう"]
	_clear_folder()
	return (empty and written.is_empty() and first_path.get_file() == "my_stage_01.txt"
			and second_path.get_file() == "my_stage_02.txt" and ok_entry and broken_entry and same)


func _make_stage() -> StageData:
	var data: StageData = StageEdit.make_new()
	for cell: Vector2i in WALLS:
		StageEdit.place(data, StageEdit.Part.WALL, cell)
	for cell: Vector2i in BREAKABLES:
		StageEdit.place(data, StageEdit.Part.BREAKABLE, cell)
	for cell: Vector2i in HOLES:
		StageEdit.place(data, StageEdit.Part.HOLE, cell)
	for index: int in STARTS.size():
		StageEdit.place(data, StageEdit.START_PARTS[index], STARTS[index])
	var types: Array = Constants.ENEMY_LABELS.keys()
	for index: int in types.size():
		StageEdit.place_enemy(data, types[index], _enemy_cell(index), StageEdit.MAX_ENEMIES_FULL)
	return data


## よいファイルの行（最後の空の行は外す）。full なら敵を上限の 12 台まで並べる（13 台目の確認のため）。
func _good_lines(full: bool = false) -> PackedStringArray:
	var data: StageData = _make_stage()
	if not full:
		data.enemy_types.resize(data.enemy_types.size() - 1)
		data.enemy_cells.resize(data.enemy_cells.size() - 1)
	var lines: PackedStringArray = CustomStageFile.to_text(data, STAGE_NAME).split("\n")
	lines.resize(lines.size() - 1)
	return lines


func _enemy_cell(index: int) -> Vector2i:
	return Vector2i(FIRST_ENEMY_COL + (index % ENEMIES_PER_ROW) * ENEMY_COL_STEP, ENEMY_ROW + int(index / float(ENEMIES_PER_ROW)))


static func _same_stage(a: StageData, b: StageData) -> bool:
	return (_sorted(a.wall_cells) == _sorted(b.wall_cells) and _sorted(a.breakable_cells) == _sorted(b.breakable_cells)
			and _sorted(a.hole_cells) == _sorted(b.hole_cells) and a.player_starts == b.player_starts
			and a.player_cell == b.player_cell and a.enemy_cells == b.enemy_cells and a.enemy_types == b.enemy_types)


static func _sorted(cells: Array[Vector2i]) -> Array[Vector2i]:
	var copy: Array[Vector2i] = cells.duplicate()
	copy.sort()
	return copy


func _clear_folder() -> void:
	if not DirAccess.dir_exists_absolute(TEST_FOLDER):
		return
	for file_name: String in DirAccess.get_files_at(TEST_FOLDER):
		DirAccess.remove_absolute(TEST_FOLDER.path_join(file_name))
	DirAccess.remove_absolute(TEST_FOLDER)


static func _yes(value: bool) -> String:
	return "はい" if value else "いいえ"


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
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.size.x = get_viewport_rect().size.x - TEXT_MARGIN * 2.0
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
	_panel.size = Vector2(get_viewport_rect().size.x, _label.get_combined_minimum_size().y + 4.0)
