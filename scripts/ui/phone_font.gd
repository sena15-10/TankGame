class_name PhoneFont
extends RefCounted
## スマホで日本語の文字を出すための助け。文字（フォント）はゲームに入れず、機械に入っているものを使っている。
## Godot は Android の文字の一覧表（/system/etc/fonts.xml）を見て日本語の文字を探す。ところが、一覧表を
## アプリから読めない場所に置いているスマホがあり（例: シャープの AQUOS）、日本語がぜんぶ四角い記号になる。
## 文字のファイルそのものは読めるので、一覧表が読めなかったときだけ、決まった場所のファイルを直接使う。

## Android に入っている日本語の文字。上から順に探す。
const ANDROID_FONTS: PackedStringArray = [
	"/system/fonts/NotoSansCJK-Regular.ttc",
	"/system/fonts/NotoSansJP-Regular.otf",
	"/system/fonts/NotoSerifCJK-Regular.ttc",
	"/system/fonts/DroidSansFallback.ttf",
]
## この字があれば、日本語の文字とみなす。
const SAMPLE: String = "あ"


## どの画面の文字も同じ「もとのフォント」を使うので、はじめに1回呼べば、全部の画面に効く。
static func install() -> void:
	if not OS.has_feature("android") or not OS.get_system_fonts().is_empty():
		return
	add_to(ThemeDB.fallback_font, ANDROID_FONTS)


## font に無い字を、paths の中で使えるファイルの字で出すようにする。使えるものがなければ false。
static func add_to(font: Font, paths: PackedStringArray) -> bool:
	if font.has_char(SAMPLE.unicode_at(0)):
		# タイトルへもどるたびに呼ばれるので、2回目からは何もしない。
		return true
	var found: FontFile = _find(paths)
	if found == null:
		return false
	var fallbacks: Array[Font] = font.fallbacks.duplicate()
	fallbacks.append(found)
	font.fallbacks = fallbacks
	return true


static func _find(paths: PackedStringArray) -> FontFile:
	for path: String in paths:
		if not FileAccess.file_exists(path):
			continue
		var font: FontFile = FontFile.new()
		if font.load_dynamic_font(path) == OK and font.has_char(SAMPLE.unicode_at(0)):
			return font
	return null
