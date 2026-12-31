extends Control
## ステージ集のデータ（scripts/stage_set.gd・stage_set_store.gd・stage_set_lives.gd・stage_set_record.gd）の確認用。
## 次のことを自動で調べて OK / NG を出す:
## ・往復: 名前・最初の残機・面の順番・面ごとの増える残機を文字にして読み戻すと、同じに戻る
## ・並べかえ: 面を足す・外す・前後に動かすと、増える残機もいっしょに動く。99 面より多くは入らない
## ・壊れたファイル: 形のおかしいファイルを、読めないと見分けて理由を返す。BOM・\r・空の行はゆるす
## ・範囲: 残機は 1〜9、増える残機は 0〜9 に直す。フォルダの外を指すファイル名は、名前だけにする
## ・残機: 決めた数から始まり、決めた面のクリアで、決めた数だけ増える。最大 9 で止まる
## ・フォルダ: 名前は set_01.txt から順につく。一覧に出て、読めないファイルは理由つきで出る。消せる
## ・記録: いちばん先まで着いた面を、ステージ集ごとに覚える。前の面に着いても、もどらない。消せる
## ・回数: 面ごとに、遊んだ回数とやられた回数を覚える。1つの面だけ・全部の面を消せる。形のちがう値は 0 と読む
## 本物の保存場所はよごさないよう、確認用の場所を使い、終わったら消す。

const TEST_FOLDER: String = "user://test_stage_set"
const RECORD_PATH: String = "user://test_stage_set_records.cfg"
const SET_NAME: String = "わたしの冒険"
const FILES: Array[String] = ["my_stage_03.txt", "my_stage_01.txt", "my_stage_03.txt"]
const BONUSES: Array[int] = [0, 2, 1]
const START_LIVES: int = 4
const CHECK_NAMES: Array[String] = ["往復", "並べかえ", "壊れたファイル", "範囲", "残機", "フォルダ", "記録", "回数"]
const FONT_SIZE: int = 14
const TEXT_MARGIN: float = 8.0
## 壊れたファイルの中身と、返ってくるはずの理由の一部。
const BROKEN_CASES: Array[Array] = [
	["", "1 行目"],
	["lives=3\n", "1 行目"],
	["name=\n", "1 行目"],
	["name=あいうえおかきくけこさしすせそたちつてとな\n", "1 行目"],
	["name=a\nlives=たくさん\n", "2 行目"],
	["name=a\nlives=3\nstage my_stage_01.txt\n", "3 行目"],
	["name=a\nlives=3\nstage my_stage_01.txt x\n", "3 行目"],
	["name=a\nlives=3\ndoor my_stage_01.txt 0\n", "3 行目"],
]

var _results: PackedStringArray = PackedStringArray()


func _ready() -> void:
	_clean()
	_check(0, _round_trip())
	_check(1, _reorder())
	_check(2, _broken())
	_check(3, _ranges())
	_check(4, _lives())
	_check(5, _folder())
	_check(6, _record())
	_check(7, _counts())
	_clean()
	var label: Label = Label.new()
	label.position = Vector2(TEXT_MARGIN, TEXT_MARGIN)
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	label.text = "\n".join(_results)
	add_child(label)
	print("ステージ集のデータの確認: " + " / ".join(_results))


func _check(index: int, problem: String) -> void:
	_results.append("%s %s" % [CHECK_NAMES[index], "OK" if problem.is_empty() else "NG（%s）" % problem])


func _make_set() -> StageSet:
	var stage_set: StageSet = StageSet.new()
	stage_set.set_name = SET_NAME
	stage_set.start_lives = START_LIVES
	for index: int in FILES.size():
		stage_set.add_stage(FILES[index], BONUSES[index])
	return stage_set


func _round_trip() -> String:
	var text: String = _make_set().to_text()
	if text != "name=わたしの冒険\nlives=4\nstage my_stage_03.txt 0\nstage my_stage_01.txt 2\nstage my_stage_03.txt 1\n":
		return "文字の形がちがう: " + text.c_escape()
	var parsed: StageSet.Parsed = StageSet.parse(text)
	if not parsed.error.is_empty():
		return parsed.error
	var read: StageSet = parsed.stage_set
	if read.set_name != SET_NAME or read.start_lives != START_LIVES or read.stage_files != FILES or read.bonuses != BONUSES:
		return "読み戻すとちがう"
	return ""


func _reorder() -> String:
	var stage_set: StageSet = _make_set()
	if not stage_set.move_stage(0, 1) or stage_set.stage_files[1] != FILES[0] or stage_set.bonuses[0] != BONUSES[1]:
		return "後ろへ動かない"
	if stage_set.move_stage(0, -1) or stage_set.move_stage(2, 1):
		return "端より先へ動いた"
	stage_set.remove_stage(0)
	if stage_set.stage_count() != 2 or stage_set.stage_files[0] != FILES[0] or stage_set.bonuses[0] != BONUSES[0]:
		return "外したあとがちがう"
	stage_set.set_bonus(1, 3)
	if stage_set.bonuses[1] != 3:
		return "増える残機を変えられない"
	var copy: StageSet = stage_set.duplicate_set()
	copy.remove_stage(0)
	if stage_set.stage_count() != 2:
		return "写しを変えたら、元も変わった"
	while stage_set.add_stage(FILES[0]):
		pass
	if not stage_set.has_stage(FILES[0]) or stage_set.has_stage("my_stage_55.txt"):
		return "入っているかが分からない"
	if stage_set.stage_count() != StageSet.MAX_STAGES or stage_set.bonuses.size() != StageSet.MAX_STAGES:
		return "入る数が %d" % stage_set.stage_count()
	return ""


func _broken() -> String:
	for case: Array in BROKEN_CASES:
		var parsed: StageSet.Parsed = StageSet.parse(case[0] as String)
		if parsed.stage_set != null or not parsed.error.contains(case[1] as String):
			return "「%s」→「%s」" % [(case[0] as String).c_escape(), parsed.error]
	var gentle: StageSet.Parsed = StageSet.parse("\uFEFF\r\nname=a\r\n\r\nlives=2\r\nstage my_stage_01.txt 1\r\n\r\n")
	if gentle.stage_set == null or gentle.stage_set.stage_count() != 1 or gentle.stage_set.start_lives != 2:
		return "BOM・\\r・空の行で読めない: " + gentle.error
	var empty: StageSet.Parsed = StageSet.parse("name=a\n")
	if empty.stage_set == null or empty.stage_set.stage_count() != 0 \
			or empty.stage_set.start_lives != StageSet.DEFAULT_START_LIVES:
		return "面のないステージ集が読めない"
	return ""


func _ranges() -> String:
	var parsed: StageSet.Parsed = StageSet.parse(
			"name=a\nlives=50\nstage ../secret/my_stage_01.txt 30\nstage my_stage_02.txt -4\n")
	if parsed.stage_set == null:
		return parsed.error
	var read: StageSet = parsed.stage_set
	if read.start_lives != StageSet.MAX_START_LIVES or read.bonuses != ([StageSet.MAX_BONUS, 0] as Array[int]):
		return "残機 %d、増える残機 %s" % [read.start_lives, read.bonuses]
	if read.stage_files[0] != "my_stage_01.txt":
		return "ファイル名が「%s」" % read.stage_files[0]
	if StageSet.parse("name=a\nlives=0\n").stage_set.start_lives != StageSet.MIN_START_LIVES:
		return "残機 0 が直らない"
	return ""


func _lives() -> String:
	var lives: StageSetLives = StageSetLives.new(_make_set())
	if lives.count != START_LIVES:
		return "最初が %d" % lives.count
	lives.lose_one()
	if lives.add_clear(1) != 0 or lives.add_clear(2) != 2 or lives.count != START_LIVES + 1:
		return "増え方がちがう（残機 %d）" % lives.count
	var big: StageSet = _make_set()
	big.set_bonus(0, StageSet.MAX_BONUS)
	var full: StageSetLives = StageSetLives.new(big)
	if full.add_clear(1) != Lives.MAX_COUNT - START_LIVES or full.count != Lives.MAX_COUNT or full.add_clear(2) != 0:
		return "最大で止まらない（残機 %d）" % full.count
	if full.add_clear(0) != 0 or full.add_clear(99) != 0:
		return "ない面で増えた"
	full.reset()
	if full.count != START_LIVES:
		return "始め直すと %d" % full.count
	return ""


func _folder() -> String:
	var store: StageSetStore = StageSetStore.new(TEST_FOLDER)
	if not store.list().is_empty() or store.next_path().get_file() != "set_01.txt":
		return "空のフォルダがちがう"
	var first: String = store.next_path()
	var problem: String = store.write(first, _make_set())
	if not problem.is_empty():
		return problem
	if store.next_path().get_file() != "set_02.txt":
		return "次の名前が %s" % store.next_path().get_file()
	var broken: FileAccess = FileAccess.open(store.next_path(), FileAccess.WRITE)
	broken.store_string("こわれた")
	broken.close()
	var entries: Array[StageSetStore.Entry] = store.list()
	if entries.size() != 2 or entries[0].stage_set == null or entries[0].stage_set.set_name != SET_NAME \
			or entries[0].modified <= 0:
		return "一覧の1つ目がちがう"
	if entries[1].stage_set != null or entries[1].error.is_empty():
		return "読めないファイルが、理由つきで出ない"
	if not store.remove(first).is_empty() or store.list().size() != 1 or store.next_path() != first:
		return "消せない"
	if store.read(first).error != StageSetStore.CANNOT_OPEN:
		return "ないファイルを読めた"
	return ""


func _record() -> String:
	var record: StageSetRecord = StageSetRecord.new(RECORD_PATH)
	if record.reached_stage("set_01.txt", 5) != 1:
		return "はじめが 1 でない"
	if not record.record_reached("set_01.txt", 4) or not record.record_reached("set_01.txt", 2):
		return "書けない"
	var again: StageSetRecord = StageSetRecord.new(RECORD_PATH)
	if again.reached_stage("set_01.txt", 5) != 4 or again.reached_stage("set_02.txt", 5) != 1:
		return "読み直すと %d" % again.reached_stage("set_01.txt", 5)
	if again.reached_stage("set_01.txt", 3) != 3 or again.reached_stage("set_01.txt", 0) != 1:
		return "面が減ったときに、最後の面にならない"
	if again.is_cleared("set_01.txt") or not again.set_cleared("set_01.txt", true) \
			or not StageSetRecord.new(RECORD_PATH).is_cleared("set_01.txt"):
		return "全部クリアの印が付かない"
	if not again.set_reached("set_01.txt", 2) or StageSetRecord.new(RECORD_PATH).reached_stage("set_01.txt", 5) != 2:
		return "着いた面を、手前にできない"
	if not again.clear("set_01.txt") or StageSetRecord.new(RECORD_PATH).is_cleared("set_01.txt") or StageSetRecord.new(RECORD_PATH).reached_stage("set_01.txt", 5) != 1:
		return "消せない"
	return ""


func _counts() -> String:
	var record: StageSetRecord = StageSetRecord.new(RECORD_PATH)
	if record.tries("set_03.txt", "a.txt") != 0 or record.losses("set_03.txt", "a.txt") != 0:
		return "はじめが 0 でない"
	record.record_reached("set_03.txt", 3)
	record.set_cleared("set_03.txt", true)
	# a は 3回遊んで 2回やられた。b は 1回遊んで、やられていない。
	for lost: bool in [true, false, true] as Array[bool]:
		if not record.record_try("set_03.txt", "a.txt", lost):
			return "書けない"
	record.record_try("set_03.txt", "b.txt", false)
	record.record_try("set_04.txt", "a.txt", true)
	var again: StageSetRecord = StageSetRecord.new(RECORD_PATH)
	var counts: Array[int] = [again.tries("set_03.txt", "a.txt"), again.losses("set_03.txt", "a.txt"),
			again.tries("set_03.txt", "b.txt"), again.losses("set_03.txt", "b.txt"), again.tries("set_04.txt", "a.txt")]
	if counts != [3, 2, 1, 0, 1]:
		return "読み直すと %s" % [counts]
	if not again.clear_counts("set_03.txt", "a.txt"):
		return "1つの面を消せない"
	again = StageSetRecord.new(RECORD_PATH)
	if again.tries("set_03.txt", "a.txt") != 0 or again.losses("set_03.txt", "a.txt") != 0 or again.tries("set_03.txt", "b.txt") != 1:
		return "1つの面だけが消えない"
	again.record_try("set_03.txt", "a.txt", true)
	again.clear_counts("set_03.txt")
	again = StageSetRecord.new(RECORD_PATH)
	if again.tries("set_03.txt", "a.txt") != 0 or again.tries("set_03.txt", "b.txt") != 0 or again.losses("set_03.txt", "a.txt") != 0:
		return "全部の面が消えない"
	if again.reached_stage("set_03.txt", 5) != 3 or not again.is_cleared("set_03.txt") or again.tries("set_04.txt", "a.txt") != 1:
		return "回数のほかまで消えた"
	# 手で書きかえて、形がちがうとき。
	var config: ConfigFile = ConfigFile.new()
	config.set_value("set_05.txt", StageSetRecord.TRIES_KEY, "たくさん")
	config.set_value("set_05.txt", StageSetRecord.LOSSES_KEY, {"a.txt": "いっぱい", "b.txt": -4})
	config.save(RECORD_PATH)
	var odd: StageSetRecord = StageSetRecord.new(RECORD_PATH)
	if odd.tries("set_05.txt", "a.txt") != 0 or odd.losses("set_05.txt", "a.txt") != 0 or odd.losses("set_05.txt", "b.txt") != 0:
		return "形のちがう値を 0 と読まない"
	if not odd.record_try("set_05.txt", "a.txt", true) or StageSetRecord.new(RECORD_PATH).tries("set_05.txt", "a.txt") != 1 \
			or StageSetRecord.new(RECORD_PATH).losses("set_05.txt", "a.txt") != 1:
		return "形のちがう値のあとに、足せない"
	if not odd.clear("set_05.txt") or StageSetRecord.new(RECORD_PATH).tries("set_05.txt", "a.txt") != 0:
		return "ステージ集ごと消せない"
	return ""


func _clean() -> void:
	if DirAccess.dir_exists_absolute(TEST_FOLDER):
		for file_name: String in DirAccess.get_files_at(TEST_FOLDER):
			DirAccess.remove_absolute(TEST_FOLDER.path_join(file_name))
		DirAccess.remove_absolute(TEST_FOLDER)
	if FileAccess.file_exists(RECORD_PATH):
		DirAccess.remove_absolute(RECORD_PATH)
