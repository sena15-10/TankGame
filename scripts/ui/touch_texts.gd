class_name TouchTexts
extends CanvasLayer
## タッチで遊ぶとき（スマホなど）の、画面の言葉と出すものの切りかえ（仕様書 4-1）。
## CSS のメディアクエリのように、「PC の文 → タッチの文」の表（TEXTS）と、タッチでは使えないものの表
## （HIDDEN・PC_ONLY）をここに1つだけ持ち、画面に出たラベルとボタンに当てる。言葉を直すときは、この表だけ見ればよい。
## 文が途中で変わる所（遊び方の説明など）は、その画面のスクリプトが text や prefers_touch を使う。
## タッチか PC かは prefers_touch で決める。スマホ（アプリとブラウザ）は、はじめからタッチ。PC は、画面をさわったら
## （TouchControls.active）タッチの言葉に、マウスやキーを使ったら PC の言葉にもどす。
## タッチで縦向きの画面のときは、「横向きにしてください」を出して止める（縦ではステージがとても小さくなるため）。
## 使い方: はじめに開くタイトル画面の _ready で install を1回呼ぶ。

## この層。画面の切りかえの幕（ScreenWipe、100）よりも上に、縦向きの注意を出す。
const LAYER_INDEX: int = 110
## PC の文 → タッチの文。キーは、画面に出ている文とまったく同じにする（tests/test_touch_texts で確かめる）。
const TEXTS: Dictionary[String, String] = {
	"クリック または Enter で選ぶ": "タップで選ぶ",
	"↑↓ で選ぶ ・ Enter で決める ・ Esc でもどる": "タップで決める ・ 「もどる」でもどる",
	"矢印キーで選ぶ ・ Enter で決める ・ Esc でもどる": "タップで決める ・ 「もどる」でもどる",
	"↑↓ で選ぶ ・ ←→ で音量を変える ・ Enter で切替 ・ Esc でもどる":
		"タップで切りかえ ・ 音量はつまみを指で動かす ・ 「もどる」でもどる",
	# 一時停止の間は「II」ボタンも止まるので、「つづける」ボタンだけで十分。
	"Esc でもつづける": "",
	# 一時停止の見出し。指で遊ぶ人にも、ひと目で分かる言葉にする。
	"PAUSE": "一時停止",
	"Esc: タイトルへもどる": "左上の II: タイトルへもどる",
	"これで遊び方はばっちり。Enter かクリックでタイトルへもどろう": "これで遊び方はばっちり。画面をタップしてタイトルへもどろう",
	# ステージメイクの下の段の文（出すのは StageMakerHint）と、「全部消す」の確かめの窓（StageMakerTouchLayout）。
	"全部消しました（Ctrl+Z で戻せます）": "全部消しました（「戻す」で戻せます）",
	"%d×%d マスの中を消しました（Ctrl+Z で戻せます）": "%d×%d マスの中を消しました（「戻す」で戻せます）",
	"スタート位置の上には置けません（先に右クリックで消してください）":
		"スタート位置の上には置けません（先に「消す」で消してください）",
	"敵の上には置けません（先に右クリックで消してください）": "敵の上には置けません（先に「消す」で消してください）",
	"書き出すには、先に保存してください（Ctrl+S）": "書き出すには、先に「保存」を押してください",
	"置いた壁・赤い壁・穴・敵・2P〜4P のスタート位置を\n全部消しますか？（Ctrl+Z で戻せます）":
		"置いた壁・赤い壁・穴・敵・2P〜4P のスタート位置を\n全部消しますか？（「戻す」で戻せます）",
}
## タッチのときに隠すもの（場面のファイル → ノードの名前）。キーの割り当ては、タッチでは使わない。
const HIDDEN: Dictionary[String, Array] = {
	"res://scenes/ui/settings_screen.tscn": ["KeysHeading", "Keys", "ResetKeysButton"],
}
## タッチのときに押せなくするボタン（場面のファイル → ノードの名前 → タッチのときの文）。
## いまは1つもない（ステージメイクは、タッチ用の操作 StageMakerTouch ができたので、指でも使える）。
const PC_ONLY: Dictionary[String, Dictionary] = {}
## 縦向きの注意の文・文字の大きさ・うしろの色。
const PORTRAIT_TEXT: String = "横向きにしてください\n（縦向きでは、ステージがとても小さくなるため）"
const PORTRAIT_FONT_SIZE: int = 28
const PORTRAIT_SHADE_COLOR: Color = Color(0.04, 0.05, 0.08)
## 入れかえる前の文や、押せなくする前の状態を、ノードに覚えさせておく名前（PC にもどすときに使う）。
const PC_TEXT_META: StringName = &"touch_texts_pc_text"
const HIDDEN_META: StringName = &"touch_texts_hidden"
const PC_ONLY_META: StringName = &"touch_texts_pc_only"

static var _current: TouchTexts = null

## いま画面に当ててあるのがタッチの言葉か。
var _touch: bool = false
## 縦向きの注意を出すために、この層が止めたか（自分で止めたときだけ、もとにもどす）。
var _paused_by_notice: bool = false
var _shade: Node2D = Node2D.new()
var _notice: Label = Label.new()


## 切りかえを始める（もういれば何もしない）。
static func install(tree: SceneTree) -> void:
	if is_instance_valid(_current):
		return
	_current = TouchTexts.new()
	_current.name = "TouchTexts"
	# 画面の _ready の間は root に子を足せないので、同じフレームの少しあとに足す。
	tree.root.add_child.call_deferred(_current)


## タッチの言葉にするか。スマホはいつも、PC は画面をさわっている間だけ。
static func prefers_touch() -> bool:
	return TouchControls.active or OS.has_feature("mobile") or OS.has_feature("web_android") \
			or OS.has_feature("web_ios")


## 途中で文を出す画面のための入れかえ。タッチなら pc_text のタッチの文を、ちがえば pc_text をそのまま返す。
static func text(pc_text: String) -> String:
	if prefers_touch() and TEXTS.has(pc_text):
		return TEXTS[pc_text]
	return pc_text


## 「横向きにしてください」を出して止めているか（Wi-Fi の相手も止めるのに使う）。
static func is_notice_shown() -> bool:
	return is_instance_valid(_current) and _current._notice.visible


func _init() -> void:
	layer = LAYER_INDEX
	# 縦向きの注意で止めている間も、向きがもどったかを見るため。
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	# 注意のうしろは、窓いっぱいをぬる（Node2D なので、WideFrame の箱に合わせられない）。
	_shade.name = "Shade"
	_shade.visible = false
	_shade.draw.connect(_draw_shade)
	add_child(_shade)
	get_viewport().size_changed.connect(_shade.queue_redraw)
	# 文は WideFrame がゲームの画面の箱に合わせる。箱の中の部品（一時停止のメニューなど）を押せないよう、指を止める。
	_notice.name = "PortraitNotice"
	_notice.visible = false
	_notice.text = PORTRAIT_TEXT
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_notice.add_theme_font_size_override("font_size", PORTRAIT_FONT_SIZE)
	_notice.mouse_filter = Control.MOUSE_FILTER_STOP
	_notice.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_notice)
	get_tree().node_added.connect(_on_node_added)
	_touch = prefers_touch()
	if _touch:
		_apply_tree(get_tree().root)


func _process(_delta: float) -> void:
	var touch: bool = prefers_touch()
	if touch != _touch:
		_touch = touch
		_apply_tree(get_tree().root)
	_update_notice()


func _on_node_added(node: Node) -> void:
	# PC の言葉のときは、出てきた部品はもとから PC の言葉なので、何もしない。
	if not _touch or not node is Control:
		return
	# 画面のスクリプトが _ready で文を入れることがあるので、そのあとに当てる。
	_apply_later.call_deferred(node)


## 型は Variant にする（当てる前に消えた部品が来ても、引数を渡すところでエラーにならないように）。
func _apply_later(node: Variant) -> void:
	if is_instance_valid(node) and _touch:
		_apply(node as Node)


func _apply_tree(node: Node) -> void:
	_apply(node)
	for child: Node in node.get_children():
		_apply_tree(child)


func _apply(node: Node) -> void:
	var control: Control = node as Control
	if control == null:
		return
	var label: Label = control as Label
	if label != null:
		label.text = _swapped(label, label.text)
	var scene_path: String = control.owner.scene_file_path if control.owner != null else ""
	var pc_only: Dictionary = PC_ONLY.get(scene_path, {})
	var button: Button = control as Button
	if button != null and pc_only.has(String(button.name)):
		_set_pc_only(button, pc_only[String(button.name)])
	elif button != null:
		button.text = _swapped(button, button.text)
	var hidden_names: Array = HIDDEN.get(scene_path, [])
	if hidden_names.has(String(control.name)):
		_set_hidden(control)


## node に出す文。タッチなら表のタッチの文に（もとの文を覚えておく）、PC なら覚えておいた文にもどす。
## 入れかえたあとに画面のスクリプトが別の文にしたときは、その文をそのまま使う。
func _swapped(node: Control, current: String) -> String:
	if _touch:
		if not TEXTS.has(current):
			return current
		node.set_meta(PC_TEXT_META, current)
		return TEXTS[current]
	if not node.has_meta(PC_TEXT_META):
		return current
	var pc_text: String = node.get_meta(PC_TEXT_META)
	node.remove_meta(PC_TEXT_META)
	return pc_text if current == TEXTS.get(pc_text, "") else current


func _set_pc_only(button: Button, touch_text: String) -> void:
	if _touch and not button.has_meta(PC_ONLY_META):
		button.set_meta(PC_ONLY_META, [button.text, button.disabled, button.focus_mode])
		button.text = touch_text
		button.disabled = true
		# キーやパッドで選ぶときにも、飛ばされるように。
		button.focus_mode = Control.FOCUS_NONE
	elif not _touch and button.has_meta(PC_ONLY_META):
		var before: Array = button.get_meta(PC_ONLY_META)
		button.remove_meta(PC_ONLY_META)
		button.text = before[0]
		button.disabled = before[1]
		button.focus_mode = before[2]


func _set_hidden(control: Control) -> void:
	if _touch and control.visible and not control.has_meta(HIDDEN_META):
		control.set_meta(HIDDEN_META, true)
		control.hide()
	elif not _touch and control.has_meta(HIDDEN_META):
		control.remove_meta(HIDDEN_META)
		control.show()


## タッチで縦向きなら注意を出して止め、横向きにもどったら、自分で止めたときだけ動かす。
## 注意を出している間に、画面の切りかえなどで動き出しても、また止める。
func _update_notice() -> void:
	var view_size: Vector2 = get_viewport().get_visible_rect().size
	var portrait: bool = _touch and view_size.y > view_size.x
	if portrait != _notice.visible:
		_notice.visible = portrait
		_shade.visible = portrait
		_shade.queue_redraw()
	if portrait and not get_tree().paused:
		get_tree().paused = true
		_paused_by_notice = true
	elif not portrait and _paused_by_notice:
		_paused_by_notice = false
		get_tree().paused = false


func _draw_shade() -> void:
	_shade.draw_rect(get_viewport().get_visible_rect(), PORTRAIT_SHADE_COLOR)
