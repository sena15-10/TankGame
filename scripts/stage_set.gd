class_name StageSet
extends RefCounted
## ステージ集: 作ったステージを順番に並べて、本編のように続けて遊ぶための「順番の表」（仕様書 8-2「ステージ集」）。
## ステージの中身は持たず、作ったステージのファイル名だけを持つ（元のステージを直すと、ステージ集でも直るように。
## 同じステージを、いくつものステージ集に入れてもよい）。
## ファイルの形（メモ帳で開いて直せるように、作ったステージと同じく、ふつうの文字で書く）:
##   name=ステージ集の名前
##   lives=3                      ← 最初の残機
##   stage my_stage_03.txt 0      ← 1面目（stage ファイル名 クリアしたときに増える残機）
##   stage my_stage_01.txt 2      ← 2面目
## 空の行は読みとばす。読めないところがあったら、理由を error に入れる（push_error は使わない）。

## 読んだ結果。読めなかったら error に理由が入る（stage_set は null）。
class Parsed:
	extends RefCounted
	var stage_set: StageSet = null
	var error: String = ""


const NAME_PREFIX: String = "name="
const LIVES_PREFIX: String = "lives="
const STAGE_WORD: String = "stage"
## stage は「stage ファイル名 増える残機」で、3 つに区切られる。
const STAGE_LINE_PARTS: int = 3
## 名前の長さの上限（文字）。作ったステージの名前と同じ。
const MAX_NAME_LENGTH: int = CustomStageFile.MAX_NAME_LENGTH
## 最初の残機の、決められる範囲と、はじめの数（本編と同じ 3）。
const MIN_START_LIVES: int = 1
const MAX_START_LIVES: int = Lives.MAX_COUNT
const DEFAULT_START_LIVES: int = Lives.START_COUNT
## 1つの面をクリアしたときに増やせる残機の上限（残機は、本編と同じ最大 9 で止まる）。
const MAX_BONUS: int = Lives.MAX_COUNT
## 1つのステージ集に入れられる面の数（手で書いたファイルを読むときの上限）。
const MAX_STAGES: int = 99
## 画面から決められる上限。面は本編と同じ 50 面まで、1つの面のクリアで増やせる残機は 3 まで
## （本編でいちばん多く増えるエクストラと同じ）。ファイルの読み方は変えない。
const EDIT_MAX_STAGES: int = 50
const EDIT_MAX_BONUS: int = 3

var set_name: String = ""
var start_lives: int = DEFAULT_START_LIVES
## 面の順番に、作ったステージのファイル名（"my_stage_03.txt"。フォルダは付けない）。
var stage_files: Array[String] = []
## 面の順番に、その面をクリアしたときに増える残機。stage_files と同じ長さ。
var bonuses: Array[int] = []


func stage_count() -> int:
	return stage_files.size()


## file_name のステージが、もう入っているか（画面からは、同じステージを2回入れない）。
func has_stage(file_name: String) -> bool:
	return stage_files.has(file_name)


## 面を、いちばん後ろに足す。もう入れられなければ false。
func add_stage(file_name: String, bonus: int = 0) -> bool:
	if stage_files.size() >= MAX_STAGES:
		return false
	stage_files.append(file_name)
	bonuses.append(clampi(bonus, 0, MAX_BONUS))
	return true


func remove_stage(index: int) -> void:
	if index < 0 or index >= stage_files.size():
		return
	stage_files.remove_at(index)
	bonuses.remove_at(index)


## index の面を、step（-1 で前へ、+1 で後ろへ）だけ動かす。動かせたら true。
func move_stage(index: int, step: int) -> bool:
	var target: int = index + step
	if index < 0 or index >= stage_files.size() or target < 0 or target >= stage_files.size():
		return false
	var file_name: String = stage_files[index]
	var bonus: int = bonuses[index]
	stage_files[index] = stage_files[target]
	bonuses[index] = bonuses[target]
	stage_files[target] = file_name
	bonuses[target] = bonus
	return true


func set_bonus(index: int, bonus: int) -> void:
	if index >= 0 and index < bonuses.size():
		bonuses[index] = clampi(bonus, 0, MAX_BONUS)


func duplicate_set() -> StageSet:
	var copy: StageSet = StageSet.new()
	copy.set_name = set_name
	copy.start_lives = start_lives
	copy.stage_files = stage_files.duplicate()
	copy.bonuses = bonuses.duplicate()
	return copy


## ファイルの中身（文字）にする。
func to_text() -> String:
	var lines: PackedStringArray = PackedStringArray([NAME_PREFIX + set_name, LIVES_PREFIX + str(start_lives)])
	for index: int in stage_files.size():
		lines.append("%s %s %d" % [STAGE_WORD, stage_files[index], bonuses[index]])
	return "\n".join(lines) + "\n"


## ファイルの中身（文字）を読む。
static func parse(text: String) -> Parsed:
	var result: Parsed = Parsed.new()
	var stage_set: StageSet = StageSet.new()
	var has_name: bool = false
	var line_number: int = 0
	for raw_line: String in text.trim_prefix(CustomStageFile.BOM).replace("\r", "").split("\n"):
		line_number += 1
		var line: String = raw_line.strip_edges()
		if line.is_empty():
			continue
		if not has_name:
			stage_set.set_name = line.substr(NAME_PREFIX.length()).strip_edges()
			if not line.begins_with(NAME_PREFIX) or stage_set.set_name.is_empty() \
					or stage_set.set_name.length() > MAX_NAME_LENGTH:
				result.error = "1 行目に「%s名前」（%d 文字まで）がありません" % [NAME_PREFIX, MAX_NAME_LENGTH]
				return result
			has_name = true
		elif line.begins_with(LIVES_PREFIX):
			var lives_text: String = line.substr(LIVES_PREFIX.length()).strip_edges()
			if not lives_text.is_valid_int():
				result.error = "%d 行目: 残機が数字ではありません" % line_number
				return result
			stage_set.start_lives = clampi(lives_text.to_int(), MIN_START_LIVES, MAX_START_LIVES)
		else:
			var parts: PackedStringArray = line.split(" ", false)
			if parts.size() != STAGE_LINE_PARTS or parts[0] != STAGE_WORD or not parts[2].is_valid_int():
				result.error = "%d 行目が読めません" % line_number
				return result
			# フォルダの外のファイルを指せないよう、ファイル名だけを使う。
			if not stage_set.add_stage(parts[1].get_file(), parts[2].to_int()):
				result.error = "面が多すぎます（%d 面まで）" % MAX_STAGES
				return result
	if not has_name:
		result.error = "1 行目に「%s名前」がありません" % NAME_PREFIX
		return result
	result.stage_set = stage_set
	return result
