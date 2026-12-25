extends Node
## スマホの日本語の文字（PhoneFont）の確認用。始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・足す: 日本語のないフォントに、ファイルの文字を足すと「あ」や「戦」が出せる。2回呼んでも1つしか足さない
## ・無い: ファイルが無いときは、何も足さず、止まりもしない
## ・PC: Android でなければ、もとのフォントを変えない
## Android の本物のファイルは PC に無いので、Windows に入っている日本語の文字でまねをする。

const WINDOWS_FONTS: PackedStringArray = ["C:/Windows/Fonts/msgothic.ttc", "C:/Windows/Fonts/YuGothM.ttc"]
const MISSING: String = "/system/fonts/no_such_font.ttc"
const SAMPLES: String = "あ戦車ゲーム"


func _ready() -> void:
	var results: PackedStringArray = PackedStringArray()
	var paths: PackedStringArray = PackedStringArray([MISSING])
	paths.append_array(WINDOWS_FONTS)
	var font: FontVariation = FontVariation.new()
	font.base_font = FontFile.new()
	var added: bool = PhoneFont.add_to(font, paths) and PhoneFont.add_to(font, paths)
	var has_all: bool = true
	for index: int in SAMPLES.length():
		has_all = has_all and font.has_char(SAMPLES.unicode_at(index))
	results.append("足す " + ("OK" if added and has_all and font.fallbacks.size() == 1 else "NG"))
	var empty: FontVariation = FontVariation.new()
	empty.base_font = FontFile.new()
	var refused: bool = not PhoneFont.add_to(empty, PackedStringArray([MISSING]))
	results.append("無い " + ("OK" if refused and empty.fallbacks.is_empty() else "NG"))
	var before: int = ThemeDB.fallback_font.fallbacks.size()
	PhoneFont.install()
	results.append("PC " + ("OK" if ThemeDB.fallback_font.fallbacks.size() == before else "NG"))
	print("スマホの文字の確認: ", " / ".join(results))
