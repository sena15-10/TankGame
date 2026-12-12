class_name StageMakerTitle
extends Label
## ステージメイクの編集画面で、いちばん上（外周の壁の上）に出す、編集中のステージの名前と保存の有無。
## 例: 「わたしのステージ」「新しいステージ　＊ 保存していない変更があります」
## どのステージを直しているのか、保存し忘れていないかが、画面を見ただけで分かるようにする。
## 編集用のステージ（View）の子にして、面と同じ座標で外周の壁の1行目に重ね、テストプレイの間は面と一緒に隠れる。

## まだ一度も保存・読み込みしていないときの名前。
const NEW_NAME: String = "新しいステージ"
## 保存していない変更があるときに、名前の後ろに足す文字。
const UNSAVED_TEXT: String = "　＊ 保存していない変更があります"
## 文字の大きさ（面と一緒に縮むので、画面では少し小さく見える）と縁取り。暗い壁の上でも読めるようにする。
const FONT_SIZE: int = 17
const OUTLINE_SIZE: int = 5
const OUTLINE_COLOR: Color = Color(0.0, 0.0, 0.0, 0.85)
## ふだんの色と、保存していない変更があるときの色（目に入るよう、あたたかい黄色）。
const SAVED_COLOR: Color = Color(0.9, 0.9, 0.88)
const UNSAVED_COLOR: Color = Color(1.0, 0.82, 0.35)


func _ready() -> void:
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	position = Vector2.ZERO
	size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), float(Constants.TILE_SIZE))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_size_override(&"font_size", FONT_SIZE)
	add_theme_constant_override(&"outline_size", OUTLINE_SIZE)
	add_theme_color_override(&"font_outline_color", OUTLINE_COLOR)


## 名前（空ならまだ名前がない）と、保存していない変更があるかを出す。
func show_state(stage_name: String, unsaved: bool) -> void:
	var shown: String = NEW_NAME if stage_name.is_empty() else stage_name
	text = shown + (UNSAVED_TEXT if unsaved else "")
	add_theme_color_override(&"font_color", UNSAVED_COLOR if unsaved else SAVED_COLOR)
