class_name SettingsTouchHeader
extends RefCounted
## タッチで遊ぶときの、設定画面のいちばん上の行（SettingsTouch が使う。仕様書 4-1）。
## 左に見出し「設定」、右に「影」と「光」の2つのボタンを並べる。ボタンには、いまの値を書き（「影：あり」「光：ふつう」）、
## 押すたびに次の値に変わる。エイム線のように値を全部ならべると画面の高さに収まらないので、この形にした。
## PC の見出しの行は、タッチのときは SettingsTouch が隠す。

const SHADOW_FORMAT: String = "影：%s"
const LIGHT_FORMAT: String = "光：%s"
const BUTTON_SIZE: Vector2 = Vector2(230.0, 76.0)
const SEPARATION: int = 16

## 見出しと2つのボタンをまとめた行（タッチのときだけ出す）。
var row: HBoxContainer = HBoxContainer.new()
var shadow_button: Button = null
var light_button: Button = null

var _screen: SettingsScreen = null


func _init(screen: SettingsScreen) -> void:
	_screen = screen
	var heading: Label = screen.get_node("Content/HeadingLabel") as Label
	row.name = "TouchHeaderRow"
	row.add_theme_constant_override(&"separation", SEPARATION)
	# 見出しは PC の見出しを写して、同じ字の大きさとふち取りにする。左の大きな「もどる」に重ならないよう、
	# ボタンを除いた幅のまん中に置く。
	var title: Label = heading.duplicate() as Label
	title.name = "TouchHeading"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.show()
	shadow_button = SettingsTouch.make_button("TouchShadowButton", "", BUTTON_SIZE, SettingsTouchAim.FONT_SIZE)
	light_button = SettingsTouch.make_button("TouchLightButton", "", BUTTON_SIZE, SettingsTouchAim.FONT_SIZE)
	row.add_child(title)
	# 中身は出しておき、row ごと出し入れする。
	for button: Button in [shadow_button, light_button] as Array[Button]:
		button.show()
		row.add_child(button)
	row.hide()
	heading.add_sibling(row)


## 2つのボタンの字を、いまの値にする（値の言葉は PC のボタンと同じ）。
func refresh() -> void:
	shadow_button.text = SHADOW_FORMAT % (_screen.get_node("%ShadowButton") as Button).text
	light_button.text = LIGHT_FORMAT % (_screen.get_node("%LightButton") as Button).text
