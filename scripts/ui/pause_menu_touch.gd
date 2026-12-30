class_name PauseMenuTouch
extends Node
## タッチで遊ぶとき（スマホなど）の一時停止の画面（仕様書 4-1）。PauseMenu が _ready で子に足す。
## ・見出しは「一時停止」（TouchTexts の表）。ボタンを大きくし、「つづける」を黄色にする。「タイトルへ」は少し離す
## ・左上の「▶」（下に「つづける」。TouchMenuKit の「もどる」の場所）でも、つづけられる
## ・幕は、止めた戦いがうっすら見える濃さにする（戦いのとちゅうで止めていると分かるように）
## ・「タイトルへ」は2回押す。1回目はオレンジにして「もう一度押すとタイトルへ」と出し、下に、やめると何がなくなるかを
## 　出す。1回目から 0.4 秒たたないうちの2回目は数えない（すばやい2回押しで、まちがえてやめないように）。
## 　5 秒たつか、ほかのボタンを押すか、画面を閉じたら元にもどす
## ・設定を開いている間は「▶」を隠し、閉じたら少しの間は押せなくする（閉じた指で、下のボタンまで押さないように）
## PC の並べ方と見た目は pause_menu.tscn のまま。マウスやキーを使ったら、元にもどす。

## ボタンの大きさ・文字・すきまは、難易度の画面と同じ（どの重ねる画面も、同じ押しやすさにする）。
const BUTTON_SIZE: Vector2 = DifficultySelect.TOUCH_BUTTON_SIZE
const FONT_SIZE: int = DifficultySelect.TOUCH_FONT_SIZE
const SEPARATION: int = DifficultySelect.TOUCH_SEPARATION
## 「設定」と「タイトルへ」の間に、ふだんのすきまに足す分（px）。
const TITLE_EXTRA_GAP: float = 48.0
## 幕の濃さ（PC は 0.6。指で押す大きなボタンの後ろで、戦車や弾が字とまざらないよう少し濃くする。
## 重ねる画面ふつうの 0.985 では、止めた戦いが見えなくなるので、うっすら見える濃さにとどめる）。
const DIM_ALPHA: float = 0.8
const RESUME_TEXT: String = "▶"
const RESUME_CAPTION: String = "つづける"
## 「タイトルへ」を1回押したときの字・色・ふちの太さ（色だけでなく、字とふちでも分かるように）。
const ARMED_TEXT: String = "もう一度押すとタイトルへ"
const ARMED_COLOR: Color = Color(0.95, 0.55, 0.2)
const ARMED_BORDER_WIDTH: int = 6
## 1回目からこれより早い2回目は数えない（秒）。1回目からこの時間がたったら、1回目を取り消す（秒）。
const CONFIRM_MIN_SECONDS: float = 0.4
const ARMED_SECONDS: float = 5.0
## 「タイトルへ」の下に出す、やめると何がなくなるか。セーブは面をクリアしたときだけなので、面のとちゅうの進みと
## 残機は残らず、「つづきから」はその面のはじめから。%s に、つづきから始まる面（例: 「STAGE 12」）が入る。
const NOTE_CONTINUE: String = "つづきからは %s のはじめから"
## セーブしない遊び方（エクストラ・スペシャル・面えらび）と、まだ「つづきから」で始められないとき。
const NOTE_NO_SAVE: String = "ここまでの進みは残りません"
const NOTE_FONT_SIZE: int = 22
const NOTE_HEIGHT: float = 30.0
const NOTE_COLOR: Color = Color(1.0, 0.85, 0.6)
const NOTE_OUTLINE_COLOR: Color = Color(0.0, 0.0, 0.0)
const NOTE_OUTLINE_SIZE: int = 6

## 「タイトルへ」を1回押したときの字（もどる先がタイトルでない画面は、PauseMenu.set_leave_text で変える）。
var armed_text: String = ARMED_TEXT
## 重ねる画面の共通の部品（「▶ つづける」・幕・押せない時間・ボタンの見た目）。
var kit: TouchMenuKit = null
var _resume_button: Button = null
var _settings_button: Button = null
var _title_button: Button = null
var _buttons: VBoxContainer = null
var _settings: CanvasItem = null
## タッチのときだけ足す、「タイトルへ」の上のすきまと、下のひとこと（はじめてタッチになったときに作る）。
var _gap: Control = null
var _note: Label = null
## 「タイトルへ」を1回押してから、たった時間（秒）。押していなければ -1。
var _armed_seconds: float = -1.0
## 1回目を押したフレームか（そのフレームの delta は押す前にたった時間なので、数えない）。
var _armed_this_frame: bool = false
var _title_text: String = ""


## host は一時停止の画面、resume は「つづける」で呼ぶもの。
func _init(host: Control, resume: Callable) -> void:
	name = "PauseMenuTouch"
	_resume_button = host.get_node(^"%ResumeButton") as Button
	_settings_button = host.get_node(^"%SettingsButton") as Button
	_title_button = host.get_node(^"%TitleButton") as Button
	_buttons = _title_button.get_parent() as VBoxContainer
	_settings = host.get_node(^"SettingsScreen") as CanvasItem
	kit = TouchMenuKit.new(host, resume, host.get_node(^"Content") as CanvasItem)
	kit.dim_alpha = DIM_ALPHA
	kit.back_text = RESUME_TEXT
	kit.back_caption = RESUME_CAPTION
	kit.look.hide_in_touch([host.get_node(^"Content/HintLabel")] as Array[CanvasItem])
	kit.look.enlarge([_resume_button, _settings_button, _title_button] as Array[Button], BUTTON_SIZE, FONT_SIZE)
	kit.look.spread(_buttons, SEPARATION)
	kit.look.primary(_resume_button)
	kit.touch_changed.connect(_on_touch_changed)
	add_child(kit)
	# ほかのボタンを押したときと、画面を閉じたときは、「タイトルへ」の1回目を取り消す。
	_resume_button.pressed.connect(disarm)
	_settings_button.pressed.connect(disarm)
	host.visibility_changed.connect(disarm)
	_settings.visibility_changed.connect(_on_settings_visibility_changed)


## 「タイトルへ」が押された。タイトルへもどるなら true。タッチでは、1回目は構えるだけで false、構えてから 0.4 秒より
## あとの2回目で true。PC はいつも true（いままでどおり1回でもどる）。
## continue_label は、いまやめたら「つづきから」で始まる面の呼び方（空なら、セーブしない遊び方）。
func confirm_title(continue_label: String) -> bool:
	if not kit.is_touch():
		return true
	if _armed_seconds < 0.0:
		_arm(continue_label)
		return false
	if _armed_seconds < CONFIRM_MIN_SECONDS:
		return false
	disarm()
	return true


## 「タイトルへ」を1回押したあとか。
func is_armed() -> bool:
	return _armed_seconds >= 0.0


## 「タイトルへ」の1回目を取り消す（字・色・下のひとことを元にもどす）。
func disarm() -> void:
	if _armed_seconds < 0.0:
		return
	_armed_seconds = -1.0
	_title_button.text = _title_text
	TouchMenuLook.unpaint(_title_button)
	_note.text = ""


func _process(delta: float) -> void:
	if _armed_seconds < 0.0:
		return
	if _armed_this_frame:
		_armed_this_frame = false
		return
	_armed_seconds += delta
	if _armed_seconds >= ARMED_SECONDS:
		disarm()


func _arm(continue_label: String) -> void:
	_armed_seconds = 0.0
	_armed_this_frame = true
	_title_text = _title_button.text
	_title_button.text = armed_text
	TouchMenuLook.paint(_title_button, ARMED_COLOR, ARMED_BORDER_WIDTH)
	_note.text = NOTE_CONTINUE % continue_label if not continue_label.is_empty() else NOTE_NO_SAVE


func _on_touch_changed(touch: bool) -> void:
	disarm()
	if touch and _gap == null:
		_make_parts()
	if _gap != null:
		_gap.visible = touch
		_note.visible = touch


## タッチのときだけ足すもの（PC で遊ぶ間は画面の中身を何も足さないよう、はじめてタッチになったときに作る）。
func _make_parts() -> void:
	_gap = Control.new()
	_gap.name = "TouchTitleGap"
	# 並びのすきまが、この上と下の両方に入るので、その1つ分を引く。
	_gap.custom_minimum_size = Vector2(0.0, TITLE_EXTRA_GAP - float(SEPARATION))
	_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_buttons.add_child(_gap)
	_buttons.move_child(_gap, _title_button.get_index())
	# 1回目を押す前から場所をとっておく（字が出たときにボタンが動いて、2回目を押しそこねないように）。
	_note = Label.new()
	_note.name = "TouchQuitNote"
	_note.custom_minimum_size = Vector2(0.0, NOTE_HEIGHT)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_note.add_theme_font_size_override("font_size", NOTE_FONT_SIZE)
	_note.add_theme_color_override("font_color", NOTE_COLOR)
	_note.add_theme_color_override("font_outline_color", NOTE_OUTLINE_COLOR)
	_note.add_theme_constant_override("outline_size", NOTE_OUTLINE_SIZE)
	_buttons.add_child(_note)


## 設定を開いている間は「▶」を隠し（設定の画面の上に残って、押せてしまわないように）、閉じたら少しの間は押せなくする。
func _on_settings_visibility_changed() -> void:
	kit.back_shown = not _settings.visible
	if not _settings.visible:
		kit.lock()
