class_name TitleHint
extends Label
## タイトル画面のいちばん下の行（仕様書 4-3 の 1）。PC では、1行目に、マウスを乗せている（なければキーで選んでいる）
## ボタンの説明を、2行目にキーの説明を出す。「スペシャル」「ステージメイク」などは、名前だけでは何をするものか
## 分からないため。押せない「つづきから」とメダルは、マウスを乗せたときだけ説明を出す（キーでは選べないため）。
## タッチのときは、この行は出ない（TitleTouchLayout が隠す）ので、説明は出さず、シーンに書いてある元の字の、
## タッチの文（TouchTexts の表）にもどす。

## 2行目（キーの説明）。
const KEYS_TEXT: String = "↑↓ で選ぶ ・ Enter かクリックで決める"
## 説明（ノードの名前 → 文）。枠の中に1行で入るよう、全角 22 字までにする。
const TEXTS: Dictionary[String, String] = {
	"StartButton": "1面から遊ぶ。称号とメダルをねらえる",
	"ContinueButton": "つづきの面から1人で遊ぶ（称号には入らない）",
	"ExtraButton": "もっと手ごわい EX の面。EX-1 から遊ぶ",
	"SpecialButton": "敵の色の戦車に乗って、1人で遊ぶ",
	"HowToPlayButton": "うごかし方とルールを、5つの練習でおぼえる",
	"StageMakeButton": "自分でステージを作って、遊ぶ",
	"SettingsButton": "音の大きさなどを変える",
	"MedalRow": "メダル：「はじめから」で先へ進むともらえる",
	"ExtraMedalRow": "エクストラのメダル：EX の面を進むともらえる",
}
## セーブがまだ無いとき（「つづきから」が押せないとき）の文。
const FIRST_START_TEXT: String = "1面から遊ぶ。はじめてなら「あそびかた」が先"
const LOCKED_CONTINUE_TEXT: String = "1面をクリアすると、ここから遊べるよ"
const START_NAME: String = "StartButton"
const CONTINUE_NAME: String = "ContinueButton"

## 「つづきから」のボタン（押せるかどうかで、文が変わる）。
@export var continue_button: Button = null

## シーンに書いてある元の字。
var _plain_text: String = ""
var _shown_text: String = ""


func _ready() -> void:
	_plain_text = text


func _process(_delta: float) -> void:
	if TouchTexts.prefers_touch() or not is_visible_in_tree():
		if not _shown_text.is_empty():
			_shown_text = ""
			text = TouchTexts.text(_plain_text)
		return
	var viewport: Viewport = get_viewport()
	var description: String = _describe(viewport.gui_get_hovered_control())
	if description.is_empty():
		description = _describe(viewport.gui_get_focus_owner())
	var wanted: String = KEYS_TEXT if description.is_empty() else description + "\n" + KEYS_TEXT
	if wanted != _shown_text:
		_shown_text = wanted
		text = wanted


## control か、その親（メダルの1つ1つではなく、段）の説明。なければ空。
func _describe(control: Control) -> String:
	var node: Node = control
	while node != null and node != get_parent():
		var node_name: String = String(node.name)
		if TEXTS.has(node_name):
			var is_locked: bool = continue_button != null and continue_button.disabled
			if node_name == CONTINUE_NAME and is_locked:
				return LOCKED_CONTINUE_TEXT
			return FIRST_START_TEXT if node_name == START_NAME and is_locked else TEXTS[node_name]
		node = node.get_parent()
	return ""
