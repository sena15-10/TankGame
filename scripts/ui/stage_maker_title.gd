class_name StageMakerTitle
extends Label
## ステージメイクの編集画面で、いちばん上の段に出す、編集中のステージの名前と保存の有無。
## 例: 「わたしのステージ」「新しいステージ　＊ 保存していない変更があります」
## どのステージを直しているのか、保存し忘れていないかが、画面を見ただけで分かるようにする。
## StageMaker が上の段のボタンの並びに入れる（並びが大きさと場所を決める）。テストプレイの間は、上の段と一緒に隠れる。
## タッチのときは、ボタンが大きくて名前の場所がせまいので、名前と「保存していません」を別の行に分け、
## 名前が長ければ文字を小さくして2行にする（set_touch。20文字の名前も最後まで読める）。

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
## タッチのときに、名前の下の行に出す文と、文字の大きさ（入るなかで、いちばん大きいものを使う）。
const TOUCH_UNSAVED_TEXT: String = "\n＊ 保存していません"
const TOUCH_FONT_MAX: int = 20
const TOUCH_FONT_MIN: int = 12

var _shown_name: String = NEW_NAME
var _unsaved: bool = false
var _touch: bool = false
## PC の文字の大きさと、たての置き方（PC にもどすときに使う）。
var _pc_font_size: int = FONT_SIZE
var _pc_size_flags: int = 0


func _ready() -> void:
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	position = Vector2.ZERO
	size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), float(Constants.TILE_SIZE))
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_font_size_override(&"font_size", FONT_SIZE)
	add_theme_constant_override(&"outline_size", OUTLINE_SIZE)
	add_theme_color_override(&"font_outline_color", OUTLINE_COLOR)
	# タッチの文字の大きさは、並びが決めた幅に合わせる。
	resized.connect(_fit_touch)


## 名前（空ならまだ名前がない）と、保存していない変更があるかを出す。
func show_state(stage_name: String, unsaved: bool) -> void:
	_shown_name = NEW_NAME if stage_name.is_empty() else stage_name
	_unsaved = unsaved
	_update_text()
	add_theme_color_override(&"font_color", UNSAVED_COLOR if unsaved else SAVED_COLOR)


## タッチの出し方（2段・文字の大きさは自動）にする・PC の出し方にもどす。
func set_touch(touch: bool) -> void:
	if touch == _touch:
		return
	_touch = touch
	if touch:
		_pc_font_size = get_theme_font_size(&"font_size")
		_pc_size_flags = size_flags_vertical
		# ことばの切れ目がなくても折り返す（自由に付ける名前なので）。
		autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		# 折り返すラベルは、自分からは高さを取らないので、上の段の高さいっぱいに広げる。
		size_flags_vertical = Control.SIZE_FILL
		add_theme_constant_override(&"line_spacing", 0)
	else:
		autowrap_mode = TextServer.AUTOWRAP_OFF
		size_flags_vertical = _pc_size_flags as Control.SizeFlags
		remove_theme_constant_override(&"line_spacing")
		add_theme_font_size_override(&"font_size", _pc_font_size)
	_update_text()


func _update_text() -> void:
	if _touch:
		text = _shown_name + (TOUCH_UNSAVED_TEXT if _unsaved else "")
		_fit_touch()
	else:
		text = _shown_name + (UNSAVED_TEXT if _unsaved else "")


## タッチのとき、全部の行が入る、いちばん大きい文字にする。
func _fit_touch() -> void:
	if not _touch:
		return
	for font_size: int in range(TOUCH_FONT_MAX, TOUCH_FONT_MIN - 1, -1):
		add_theme_font_size_override(&"font_size", font_size)
		if get_line_count() * get_line_height() <= size.y:
			return
