class_name MyStageHint
extends Label
## 一覧の画面のいちばん下の、説明の行（仕様書 8-2）。「（ボタンの説明） ・ （キーの説明）」を1行で出す。
## ボタンの説明は、マウスを乗せているボタン、なければキーで選んでいるボタンのもの（「名前」が何をするボタンか、
## 押す前に分かるように）。説明は、ボタンに describe() で付けておく。説明のないボタンでは、キーの説明だけを出す。

const KEYS_TEXT: String = "矢印キーで選ぶ ・ Enter で決める ・ Esc でもどる"
const JOINT: String = " ・ "
const META: StringName = &"my_stage_hint"
const FONT_SIZE: int = 16
const COLOR: Color = Color(0.85, 0.85, 0.85)

## いま出している説明のボタン（同じ間は、字を作り直さない）。
var _shown: Control = null


func _init() -> void:
	name = "Hint"
	text = KEYS_TEXT
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_theme_font_size_override(&"font_size", FONT_SIZE)
	add_theme_color_override(&"font_color", COLOR)
	# 長い説明で、画面の幅を広げない。
	text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


## control を選んだ・マウスを乗せたときに出す説明を付ける。
static func describe(control: Control, description: String) -> void:
	control.set_meta(META, description)


func _process(_delta: float) -> void:
	if not is_visible_in_tree():
		return
	var viewport: Viewport = get_viewport()
	var target: Control = viewport.gui_get_hovered_control()
	if target == null or not target.has_meta(META):
		target = viewport.gui_get_focus_owner()
	if target == _shown:
		return
	_shown = target
	var description: String = str(target.get_meta(META, "")) if target != null else ""
	text = KEYS_TEXT if description.is_empty() else description + JOINT + KEYS_TEXT
