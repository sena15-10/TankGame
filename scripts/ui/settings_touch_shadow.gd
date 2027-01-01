class_name SettingsTouchShadow
extends RefCounted
## タッチで遊ぶときの、設定画面のいちばん上の行（SettingsTouch が使う。仕様書 4-1）。
## 左に見出し「設定」、右に「影」の「あり」「なし」の2つのボタンを並べ、いまの方に印（太いふち・✓・「いま」）を付ける。
## エイム線のような見出し付きの行をもう1つ足すと画面の高さに収まらないので、見出しの行にまとめる。
## PC の見出しの行は、タッチのときは SettingsTouch が隠す。

## いまでない方のボタンが押された（shadows は、押したボタンが「あり」か）。
signal choice_pressed(shadows: bool)

const ON_TEXT: String = "あり"
const OFF_TEXT: String = "なし"
const BUTTON_SIZE: Vector2 = Vector2(220.0, 76.0)
const SEPARATION: int = 16

## 見出しと影のボタンをまとめた行（タッチのときだけ出す）。
var row: HBoxContainer = HBoxContainer.new()
var on_button: Button = null
var off_button: Button = null


func _init(screen: SettingsScreen) -> void:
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
	var shadow_name: Label = SettingsTouch.make_label("TouchShadowName",
			(screen.get_node("Content/DisplayRow/ShadowName") as Label).text, SettingsTouchAim.NAME_FONT_SIZE, 0.0)
	on_button = SettingsTouch.make_button("TouchShadowOnButton", ON_TEXT, BUTTON_SIZE, SettingsTouchAim.FONT_SIZE)
	off_button = SettingsTouch.make_button("TouchShadowOffButton", OFF_TEXT, BUTTON_SIZE, SettingsTouchAim.FONT_SIZE)
	on_button.pressed.connect(choice_pressed.emit.bind(true))
	off_button.pressed.connect(choice_pressed.emit.bind(false))
	row.add_child(title)
	# 中身は出しておき、row ごと出し入れする。
	for node: Control in [shadow_name, on_button, off_button] as Array[Control]:
		node.show()
		row.add_child(node)
	row.hide()
	heading.add_sibling(row)


## いまの設定（shadows）のボタンに、印と「いま」を付ける。前の印は、呼ぶ側が先に全部消しておく。
func mark(look: TouchMenuLook, shadows: bool) -> void:
	look.mark(on_button if shadows else off_button, SettingsTouchAim.CURRENT_NOTE)
