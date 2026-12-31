class_name ResultScreenTouch
extends Node
## タッチで遊ぶとき（スマホなど）のリザルト画面（仕様書 4-1・4-3）。ResultScreen が _ready で子に足す。
## ・ボタンの並びは PC と同じ（左が「やり直す」、右が「タイトルへ」）。大きくして、間を広くあける
## ・「やり直す」を黄色にし、どの面からやり直すかを書く（例: 「やり直す（STAGE 1 から）」）
## ・出てから 0.8 秒は押せず、うすく出してから濃くする（戦っていた指で、そのまま押してしまわないように）。
## 　もどる先はないので、左上の「もどる」は出さない
## ・メダルのお知らせは、1行ずつ、もらったメダルの絵（MedalRow と同じ描き方）をそえる
## ・記録は、名前と値の2組ずつを横に並べる（ボタンとメダルの絵で高くなっても、画面に収まるように）
## PC の並べ方と見た目は result_screen.tscn のまま。マウスやキーを使ったら、元にもどす。

## ボタンの大きさと文字の大きさ。字が長い「やり直す（STAGE 23 から）」は、字の左右に RETRY_PADDING ずつあけた幅にする
## （ふつうの余白では、字がふちにつきそうに見えるため）。
const BUTTON_SIZE: Vector2 = Vector2(240.0, 76.0)
const FONT_SIZE: int = DifficultySelect.TOUCH_FONT_SIZE
const RETRY_PADDING: float = 28.0
## ボタンの間（px）。横に並ぶので、たてに並べる画面のすきまより広くして、となりを押しにくくする。
const BUTTON_SEPARATION: int = 48
## 出てから押せない時間（秒）。重ねる画面ふつうの 0.32 秒より長くする（GAME OVER の直前まで、指で戦っているため）。
const LOCK_SECONDS: float = 0.8
## 「やり直す」の字。1つめの %s に PC の字、2つめに、やり直す面（例: 「STAGE 1」）が入る。
const RETRY_FROM_TEXT: String = "%s（%s から）"
## 記録の列の数（名前・値・名前・値）。
const RECORD_COLUMNS: int = 4
## メダルのお知らせの字（RunNoteLabel と同じ大きさと色）と、行の間・絵と字の間（px）。
const NEWS_FONT_SIZE: int = 22
const NEWS_COLOR: Color = Color(1.0, 0.85, 0.3)
const NEWS_OUTLINE_COLOR: Color = Color(0.0, 0.0, 0.0)
const NEWS_OUTLINE_SIZE: int = 6
const NEWS_ROW_SEPARATION: int = 6
const NEWS_ICON_SEPARATION: int = 4
## お知らせの行のメダルの絵の大きさ（MedalRow のふつうより少し大きくして、指で持つスマホでも形と星が見えるように）。
const NEWS_MEDAL_RADIUS: float = 16.0
const NEWS_MEDAL_SPACING: float = 42.0
const NEWS_RIBBON_HEIGHT: float = 9.0
const NEWS_STAR_RADIUS: float = 5.5


## お知らせの1行のメダルだけを描く（MedalRow の描き方をそのまま使い、並べる種類だけを変える）。
class NewsMedals:
	extends MedalRow
	var kinds: Array[Medals.Kind] = []

	func _kinds() -> Array[Medals.Kind]:
		return kinds


## 重ねる画面の共通の部品（幕・押せない時間・ボタンの見た目）。
var kit: TouchMenuKit = null
var _content: VBoxContainer = null
var _retry_button: Button = null
var _note_label: Label = null
var _records: GridContainer = null
var _retry_pc_text: String = ""
var _pc_columns: int = 0
## タッチのときの、記録の列の数。
var _touch_columns: int = RECORD_COLUMNS
## やり直す面の呼び方（ResultScreen.show_result で受けとる）。空なら、PC と同じ「やり直す」のまま。
var _retry_from: String = ""
## メダルのお知らせ（Medals.news_lines の文）と、PC のときの RunNoteLabel の文・出していたか（お知らせは、
## その終わりの行に並んでいる）。_note_known は、一度でも受けとったか（受けとる前は RunNoteLabel にさわらない）。
var _medal_news: Array[String] = []
var _pc_note_text: String = ""
var _pc_note_visible: bool = false
var _note_known: bool = false
## タッチのときだけ足す、メダルの絵つきのお知らせの行（はじめて使うときに作る）。
var _news_box: VBoxContainer = null


func _init(host: Control) -> void:
	name = "ResultScreenTouch"
	_content = host.get_node(^"Content") as VBoxContainer
	_retry_button = host.get_node(^"%RetryButton") as Button
	_note_label = host.get_node(^"%RunNoteLabel") as Label
	_records = host.get_node(^"Content/Records") as GridContainer
	_retry_pc_text = _retry_button.text
	_pc_columns = _records.columns
	var title_button: Button = host.get_node(^"%TitleButton") as Button
	kit = TouchMenuKit.new(host, func() -> void: pass, _content)
	kit.lock_seconds = LOCK_SECONDS
	kit.back_shown = false
	kit.look.enlarge([_retry_button, title_button] as Array[Button], BUTTON_SIZE, FONT_SIZE)
	kit.look.spread(_retry_button.get_parent() as BoxContainer, BUTTON_SEPARATION)
	kit.look.primary(_retry_button)
	kit.touch_changed.connect(_on_touch_changed)
	add_child(kit)


## 作ったステージで遊ぶ画面用にする（ResultScreen.use_for_my_stage）。retry_text は「やり直す」のかわりの字。
## 記録が3つだけで、ステージの名前が長いこともあるので、記録は、タッチでも PC と同じく1組ずつ縦に並べる。
func use_for_my_stage(retry_text: String) -> void:
	_retry_pc_text = retry_text
	_touch_columns = _pc_columns
	_on_touch_changed(kit.is_touch())


## 「やり直す」のかわりの字にする（ResultScreen.set_retry_text）。
func set_retry_text(retry_text: String) -> void:
	_retry_pc_text = retry_text
	_update_retry_text()


## タッチの「やり直す」に書く、やり直す面の呼び方（例: 「STAGE 1」）。
func set_retry_from(stage_label: String) -> void:
	_retry_from = stage_label
	_update_retry_text()


## メダルのお知らせ。ResultScreen が RunNoteLabel に PC の文を入れたあとに呼ぶ。
func set_medal_news(news: Array[String]) -> void:
	_medal_news = news
	_pc_note_text = _note_label.text
	_pc_note_visible = _note_label.visible
	_note_known = true
	_update_news()


func _on_touch_changed(touch: bool) -> void:
	_records.columns = _touch_columns if touch else _pc_columns
	_update_retry_text()
	_update_news()


func _update_retry_text() -> void:
	var touch_text: bool = kit.is_touch() and not _retry_from.is_empty()
	_retry_button.text = RETRY_FROM_TEXT % [_retry_pc_text, _retry_from] if touch_text else _retry_pc_text
	# 幅は、タッチのときだけ変える（PC にもどすと、TouchMenuLook が PC の大きさにもどす）。
	if kit.is_touch():
		var font: Font = _retry_button.get_theme_font(&"font")
		var width: float = font.get_string_size(_retry_button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
		_retry_button.custom_minimum_size.x = maxf(BUTTON_SIZE.x, width + RETRY_PADDING * 2.0)


## PC は RunNoteLabel に全部の行を出す。タッチは、メダルの行だけをぬいて、絵つきの行で出す。
func _update_news() -> void:
	if not _note_known:
		return
	if not kit.is_touch():
		_note_label.text = _pc_note_text
		_note_label.visible = _pc_note_visible
		if _news_box != null:
			_news_box.hide()
		return
	var lines: PackedStringArray = _pc_note_text.split("\n", false)
	var rest: String = "\n".join(lines.slice(0, maxi(lines.size() - _medal_news.size(), 0)))
	_note_label.text = rest
	_note_label.visible = _pc_note_visible and not rest.is_empty()
	_fill_news_box()


func _fill_news_box() -> void:
	if _news_box == null:
		_news_box = VBoxContainer.new()
		_news_box.name = "TouchMedalNews"
		_news_box.add_theme_constant_override("separation", NEWS_ROW_SEPARATION)
		_news_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_content.add_child(_news_box)
		_content.move_child(_news_box, _note_label.get_index() + 1)
	for child: Node in _news_box.get_children():
		_news_box.remove_child(child)
		child.queue_free()
	for line: String in _medal_news:
		_news_box.add_child(_make_news_row(line))
	_news_box.visible = not _medal_news.is_empty()


func _make_news_row(line: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", NEWS_ICON_SEPARATION)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var kinds: Array[Medals.Kind] = kinds_in(line)
	if not kinds.is_empty():
		var icons: NewsMedals = NewsMedals.new()
		icons.kinds = kinds
		icons.medal_radius = NEWS_MEDAL_RADIUS
		icons.medal_spacing = NEWS_MEDAL_SPACING
		icons.ribbon_height = NEWS_RIBBON_HEIGHT
		icons.star_radius = NEWS_STAR_RADIUS
		icons.show_extra = Medals.is_extra(kinds[0])
		icons.set_medals(_medals_for(kinds, line.count(Medals.STAR_TEXT)))
		row.add_child(icons)
	var label: Label = Label.new()
	label.text = line
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", NEWS_FONT_SIZE)
	label.add_theme_color_override("font_color", NEWS_COLOR)
	label.add_theme_color_override("font_outline_color", NEWS_OUTLINE_COLOR)
	label.add_theme_constant_override("outline_size", NEWS_OUTLINE_SIZE)
	row.add_child(label)
	return row


## お知らせの1行（Medals.news_lines の「銀・金メダル★★ 獲得！」の形）から、メダルの種類を読む。読めなければ空
## （その行は字だけで出す）。お知らせの文は Medals の名前と区切りで作られるので、同じものを使って分ける。
static func kinds_in(line: String) -> Array[Medals.Kind]:
	var kinds: Array[Medals.Kind] = []
	var extra: bool = line.contains(Medals.EXTRA_SUFFIX)
	var end: int = line.find(Medals.EXTRA_SUFFIX if extra else Medals.MAIN_SUFFIX)
	if end <= 0:
		return kinds
	for short_name: String in line.substr(0, end).split(Medals.NAME_SEPARATOR):
		for kind: Medals.Kind in Medals.SHORT_NAMES:
			if Medals.is_extra(kind) == extra and Medals.SHORT_NAMES[kind] == short_name:
				kinds.append(kind)
	return kinds


## kinds のメダルを、星 stars 個の難易度で持っていることにした Medals（絵を描くためだけ。ファイルは読み書きしない）。
static func _medals_for(kinds: Array[Medals.Kind], stars: int) -> Medals:
	var level: Difficulty.Level = Difficulty.DEFAULT_LEVEL
	for each: Difficulty.Level in Difficulty.KEYS:
		if Medals.star_count(each) == stars:
			level = each
	var medals: Medals = Medals.new()
	for kind: Medals.Kind in kinds:
		medals.levels[kind] = level
	return medals
