class_name StageMakerHint
extends Label
## ステージメイクの編集画面の、いちばん下の段の説明。
## ふだんは操作の説明を出し、置けなかった・消せなかったときは、その理由を目立つ色でしばらく出す。
## 保存できた・読み込めたときの知らせ（note）も、同じ行にしばらく出す。

## 理由を出しておく時間（秒）。読める長さで、次の操作のじゃまにならない長さ。
@export var problem_seconds: float = 3.0
@export var problem_color: Color = Color(1.0, 0.5, 0.4)
@export var note_color: Color = Color(0.55, 0.95, 0.55)

## いま出している理由。出していないときは空。
var problem: String = ""
## いま出している知らせ（保存しました など）。出していないときは空。
var note: String = ""

## いま出している文の、PC の文（数を入れる前）と、そこに入れる数。
var _message: String = ""
var _values: Array[int] = []
var _hint_text: String = ""
var _hint_color: Color = Color.WHITE
var _time_left: float = 0.0


func _ready() -> void:
	_hint_text = text
	_hint_color = get_theme_color(&"font_color")
	set_process(false)


func _process(delta: float) -> void:
	_time_left -= delta
	if _time_left <= 0.0:
		clear_problem()
		return
	# 出している間にタッチと PC が入れかわったら、文もその言葉にする。
	text = _shown_text()


## 置けない・消せない理由を出す。
## with_sound が false なら「できない」の音は鳴らさない（ドラッグの途中で、置けないマスを通ったとき。仕様書 11-5）。
func show_problem(message: String, with_sound: bool = true) -> void:
	if with_sound:
		UiSound.play(UiSound.Kind.DENY)
	note = ""
	problem = message
	_show(message, problem_color)


## 保存できた・読み込めたことを知らせる。
## message に入れる数（「%d×%d マス」など）は values で渡す（数を入れたあとの文は、タッチの言葉の表にないため）。
func show_note(message: String, values: Array[int] = []) -> void:
	problem = ""
	note = message if values.is_empty() else message % values
	_show(message, note_color, values)


## ふだん出す操作の説明を変える（選んでいる部品に合わせて「左クリック: 木の壁 を置く」などにする）。
## 理由や知らせを出している間は、それが消えてから出す（読んでいる途中で消えないように）。
func set_guide(guide: String) -> void:
	_hint_text = guide
	if problem.is_empty() and note.is_empty():
		text = guide


## 理由を消して、操作の説明に戻す（置けた・消せたときにも呼ぶ。古い理由が残らないように）。
func clear_problem() -> void:
	if problem.is_empty() and note.is_empty():
		return
	problem = ""
	note = ""
	text = _hint_text
	add_theme_color_override(&"font_color", _hint_color)
	set_process(false)


## problem と note には PC の文のまま覚え、画面にだけ、タッチならタッチの言葉（「戻す」で戻せます など）で出す。
func _show(message: String, color: Color, values: Array[int] = []) -> void:
	_message = message
	_values = values
	text = _shown_text()
	add_theme_color_override(&"font_color", color)
	_time_left = problem_seconds
	set_process(true)


## いまの文を、タッチか PC の言葉にしてから、数を入れる。
func _shown_text() -> String:
	var shown: String = TouchTexts.text(_message)
	return shown if _values.is_empty() else shown % _values
