class_name SettingsTouchAim
extends RefCounted
## タッチで遊ぶときの、設定画面のエイム線の行（SettingsTouch が使う。仕様書 4-1）。
## PC の「押すたびにオンとオフが入れかわる1つのボタン」は、指ではいまどちらなのか分かりにくいので、
## 「跳ね返りの先まで」「指まで」の2つのボタンを並べ、いまの方に印（太いふち・✓・「いま」）を付ける。
## 見出しの横には、PC ではマウスを乗せると出る説明を字で出す（指では見られないため）。
## 「自分と味方の弾」の行も、同じ形なので同じ作りで出す（for_ally_bullets）。
## 部品は PC のエイム線の行のすぐ下に入れ、block ごと出し入れする（PC の行は、タッチのときは SettingsTouch が隠す）。

## いまでない方のボタンが押された（guide は、押したボタンが左の「跳ね返りの先まで」「当たる」か）。
signal choice_pressed(guide: bool)

const ON_TEXT: String = "跳ね返りの先まで"
const OFF_TEXT: String = "指まで"
const ALLY_ON_TEXT: String = "当たる"
const ALLY_OFF_TEXT: String = "当たらない"
## ボタンの大きさ。幅は、✓ と「いま」を付けても字に重ならない幅にする（長い「跳ね返りの先まで」を広くする）。
## 2つとすきまを合わせた幅（782）は、音量の行の幅と同じ。
const ON_BUTTON_SIZE: Vector2 = Vector2(430.0, 76.0)
const OFF_BUTTON_SIZE: Vector2 = Vector2(330.0, 76.0)
const FONT_SIZE: int = 30
const SEPARATION: int = 22
const NAME_FONT_SIZE: int = 26
const NOTE_FONT_SIZE: int = 22
const NOTE_COLOR: Color = Color(0.85, 0.85, 0.85)
const HEADER_SEPARATION: int = 16
const BLOCK_SEPARATION: int = 10
## いまの設定のボタンに書くひとこと。
const CURRENT_NOTE: String = "いま"

## 見出しと2つのボタンをまとめたもの（タッチのときだけ出す）。
var block: VBoxContainer = VBoxContainer.new()
var on_button: Button = null
var off_button: Button = null


## 「自分と味方の弾」の行。
static func for_ally_bullets(screen: SettingsScreen) -> SettingsTouchAim:
	return SettingsTouchAim.new(screen, "AllyBullets", "TouchAlly", ALLY_ON_TEXT, ALLY_OFF_TEXT)


## screen の PC の行（row の名前で始まる部品）の文と説明を使って作り、その行のすぐ下に入れる（はじめは隠しておく）。
## prefix は、作る部品の名前の書き出し。
func _init(screen: SettingsScreen, row: String = "AimGuide", prefix: String = "TouchAim",
		on_text: String = ON_TEXT, off_text: String = OFF_TEXT) -> void:
	var pc_button: Button = screen.get_node("%" + row + "Button") as Button
	var pc_row: Control = screen.get_node("Content/" + row + "Row") as Control
	block.name = prefix + "Block"
	block.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	block.add_theme_constant_override(&"separation", BLOCK_SEPARATION)
	var header: HBoxContainer = HBoxContainer.new()
	header.name = prefix + "Header"
	header.add_theme_constant_override(&"separation", HEADER_SEPARATION)
	var aim_name: Label = SettingsTouch.make_label(prefix + "Name",
			(pc_row.get_node(row + "Name") as Label).text, NAME_FONT_SIZE, 0.0)
	var note: Label = SettingsTouch.make_label(prefix + "Note", pc_button.tooltip_text, NOTE_FONT_SIZE, 0.0)
	note.add_theme_color_override(&"font_color", NOTE_COLOR)
	header.add_child(aim_name)
	header.add_child(note)
	var choices: HBoxContainer = HBoxContainer.new()
	choices.name = prefix + "Choices"
	choices.add_theme_constant_override(&"separation", SEPARATION)
	on_button = SettingsTouch.make_button(prefix + "OnButton", on_text, ON_BUTTON_SIZE, FONT_SIZE)
	off_button = SettingsTouch.make_button(prefix + "OffButton", off_text, OFF_BUTTON_SIZE, FONT_SIZE)
	on_button.pressed.connect(choice_pressed.emit.bind(true))
	off_button.pressed.connect(choice_pressed.emit.bind(false))
	choices.add_child(on_button)
	choices.add_child(off_button)
	# 中身は出しておき、block ごと出し入れする。
	for node: Control in [aim_name, note, on_button, off_button] as Array[Control]:
		node.show()
	block.add_child(header)
	block.add_child(choices)
	block.hide()
	pc_row.add_sibling(block)


## いまの設定（guide）のボタンに、印と「いま」を付ける。前の印は、呼ぶ側が先に全部消しておく
## （印は画面で1つにまとめて持っているので、ここで消すと、ほかの行の印まで消えるため）。
func mark(look: TouchMenuLook, guide: bool) -> void:
	look.mark(on_button if guide else off_button, CURRENT_NOTE)
