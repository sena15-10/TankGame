extends Control
## 難易度ごとの敵の配置（仕様書 4-5）が、すべての面で正しく読めるかの確認用。
## ステージファイルに "easy"（やさしい）と "hard"（むずかしい）の配置を書いたあと、このシーンを動かす。
## 始まるとすぐ、すべての面を3つの難易度で読み、次のことを調べて OK / NG を出す:
## ・読める: どの面も、3つの難易度すべてで読める（種類の名前が正しい・床の上にある・ほかの戦車と重ならない）
## ・敵がいる: どの配置にも、敵が1台以上いる（0台だと、始まってもクリアにならない）
## ・名前: enemies の中の名前が easy・normal・hard のどれか（"esay" のような書きまちがいは、読まれずに
##   ふつうの配置になってしまうので、ここで見つける）
## 面ごとに、3つの難易度の台数を並べて出す。その難易度の配置を書いていない面は「－」
## （ゲームでは、ふつうの配置が使われる）。書いていないことは NG にしない（少しずつ書き足せるように）。
## ゲームは、遊ぶ難易度の配置しか読まない。そのため、書きまちがいは、その難易度でその面まで遊ばないと
## 気づけない。このシーンは、全部の面を先にまとめて調べる。

enum Check { WAITING, OK, NG }

## 1列に並べる面の数（40面なら 2列）。
const ROWS_PER_COLUMN: int = 20
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const COLUMN_WIDTH: float = 400.0
const HEADER_HEIGHT: float = 84.0
## その難易度の配置を書いていない面に出す印。
const NOT_WRITTEN: String = "－"
const BACKGROUND_COLOR: Color = Color(0.08, 0.08, 0.08)
const CHECK_NAMES: Array[String] = ["読める", "敵がいる", "名前"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _checks: Array[Check] = [Check.OK, Check.OK, Check.OK]
## NG だった面と理由（出力にも出す）。
var _problems: PackedStringArray = PackedStringArray()
## 難易度ごとの、配置を書いてある面の数。
var _written: Dictionary[Difficulty.Level, int] = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var background: ColorRect = ColorRect.new()
	background.color = BACKGROUND_COLOR
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	for level: Difficulty.Level in Difficulty.KEYS:
		_written[level] = 0
	var stage_count: int = StageLoader.count_stages()
	var rows: PackedStringArray = PackedStringArray()
	for stage: int in range(1, stage_count + 1):
		rows.append(_check_stage(stage))
	if stage_count <= 0:
		_checks[0] = Check.NG
		_problems.append("ステージファイルが1つもない")
	_show(stage_count, rows)


## stage 面を3つの難易度で読み、台数を並べた1行を返す。例: "04面  やさしい 3  ふつう 5  むずかしい 5"
func _check_stage(stage: int) -> String:
	var path: String = StageLoader.stage_path(stage)
	var keys: Array = _enemy_set_keys(path)
	for key: Variant in keys:
		if not Difficulty.KEYS.values().has(key):
			_checks[2] = Check.NG
			_problems.append("%d面: enemies の中の名前「%s」は使えない（easy・normal・hard のどれかにする）" % [
					stage, str(key)])
	var parts: PackedStringArray = PackedStringArray()
	for level: Difficulty.Level in Difficulty.KEYS:
		var label: String = Difficulty.LABELS[level]
		if not keys.has(Difficulty.KEYS[level]):
			parts.append("%s %s" % [label, NOT_WRITTEN])
			continue
		_written[level] += 1
		# 読めないときは、理由が StageLoader から「出力」と「デバッガー」にエラーで出る。
		var data: StageData = StageLoader.load_stage(path, level)
		if data == null:
			_checks[0] = Check.NG
			_problems.append("%d面: %sの配置が読めない（理由は出力のエラーを見る）" % [stage, label])
			parts.append("%s NG" % label)
			continue
		if data.enemy_cells.is_empty():
			_checks[1] = Check.NG
			_problems.append("%d面: %sの配置に敵が1台もいない" % [stage, label])
		parts.append("%s %d" % [label, data.enemy_cells.size()])
	return "%02d面  %s" % [stage, "  ".join(parts)]


## ステージファイルの enemies の中に書いてある名前（"normal" など）。読めないときは空。
func _enemy_set_keys(path: String) -> Array:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return []
	var enemies: Variant = (parsed as Dictionary).get("enemies")
	return (enemies as Dictionary).keys() if enemies is Dictionary else []


func _show(stage_count: int, rows: PackedStringArray) -> void:
	var results: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		results.append("%s %s" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]]])
	var written: PackedStringArray = PackedStringArray()
	for level: Difficulty.Level in Difficulty.KEYS:
		written.append("%s %d/%d面" % [Difficulty.LABELS[level], _written[level], stage_count])
	var header: PackedStringArray = PackedStringArray()
	header.append("難易度ごとの敵の配置の確認: " + " / ".join(results))
	header.append("配置を書いてある面: %s（「%s」は書いていない面。ふつうの配置が使われる）" % [
			"・".join(written), NOT_WRITTEN])
	header.append("問題なし" if _problems.is_empty() else "問題: " + " ／ ".join(_problems))
	_add_label("\n".join(header), Vector2(TEXT_MARGIN, TEXT_MARGIN))
	for start: int in range(0, rows.size(), ROWS_PER_COLUMN):
		@warning_ignore("integer_division")
		var column: int = start / ROWS_PER_COLUMN
		_add_label("\n".join(rows.slice(start, start + ROWS_PER_COLUMN)),
				Vector2(TEXT_MARGIN + COLUMN_WIDTH * float(column), HEADER_HEIGHT))
	print("\n".join(header))
	print("\n".join(rows))


func _add_label(text: String, at: Vector2) -> void:
	var label: Label = Label.new()
	label.text = text
	label.position = at
	label.add_theme_font_size_override("font_size", FONT_SIZE)
	add_child(label)
