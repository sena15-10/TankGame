class_name StageMakerParts
extends RefCounted
## ステージメイクの編集画面（StageMaker）の、左の欄の部品のボタン。木の壁〜4P と「消す」「全部消す」のボタンを作り、
## 選んでいるものを押したままの見た目にする。「全部消す」の確かめの窓も、ここで作る。
## ボタンを並べる場所は StageMakerSidePanel が決める。何を選んでいるかは StageMaker が持つ。

## 部品のボタンが押された。
signal part_pressed(part: StageEdit.Part)
## 「消す」のボタンが押された。
signal eraser_pressed
## 「全部消す」のボタンが押された（まだ確かめていない）。
signal clear_pressed
## 確かめの窓で「全部消す」が選ばれた。
signal clear_confirmed

## 部品のボタンにマウスを乗せたときに出す、ひとことの説明。StageEdit.Part と同じ順番。
const PART_TIPS: Array[String] = [
	"弾は跳ね返る。地雷でも壊れない", "地雷の爆発で壊れる", "弾は通るが、戦車は通れない",
	"1P のスタート位置", "2P のスタート位置（協力プレイ用）", "3P のスタート位置（協力プレイ用）",
	"4P のスタート位置（協力プレイ用）",
]
const CLEAR_LABEL: String = "全部消す"
const CLEAR_TIP: String = "置いた壁・赤い壁・穴・敵・2P〜4P を全部消す\n（まわりの壁・1P・床・壁の見た目はのこる。Ctrl+Z で戻せる）"
const CLEAR_DIALOG_TEXT: String = "置いた壁・赤い壁・穴・敵・2P〜4P のスタート位置を\n全部消しますか？（Ctrl+Z で戻せます）"
const CLEAR_DIALOG_SIZE: Vector2i = Vector2i(440, 120)
const ERASER_LABEL: String = "消す"
const ERASER_TIP: String = "消す（キー X）\n左クリックでも消せるようにする（右クリックがなくても消せる）"

var _side: StageMakerSidePanel = null
var _part_buttons: Array[Button] = []
var _eraser_button: Button = null
## 「全部消す」の確かめの窓。
var _clear_dialog: ConfirmationDialog = null


func _init(side: StageMakerSidePanel) -> void:
	_side = side


## 選んでいる部品 part のボタンを、押した見た目にする。敵や「消す」を選んでいて、部品を選んでいなければ has_part は false。
func show_selected(part: StageEdit.Part, has_part: bool, eraser_selected: bool) -> void:
	for index: int in _part_buttons.size():
		_part_buttons[index].set_pressed_no_signal(has_part and index == int(part))
	if _eraser_button != null:
		_eraser_button.set_pressed_no_signal(eraser_selected)


func is_clear_dialog_open() -> bool:
	return _clear_dialog.visible


## 「全部消す」を、する前に確かめる（押しまちがえても消えないように）。
func ask_clear() -> void:
	if not _clear_dialog.visible:
		_clear_dialog.popup_centered()
		# Enter をうっかり押しても消えないよう、はじめは「やめる」を選んでおく。
		_clear_dialog.get_cancel_button().grab_focus()


## 部品のボタンを作って、左の欄に入れる（数が多いので、シーンではなくここで作る）。
## 押したままの見た目で、選んでいる部品を表す。
func make_part_buttons() -> void:
	for index: int in StageMaker.PART_LABELS.size():
		var part: StageEdit.Part = index as StageEdit.Part
		var is_start: bool = part >= StageEdit.Part.START_1
		var button: Button = Button.new()
		button.name = "PartButton%d" % index
		button.toggle_mode = true
		# キーボードの選択は持たせない（数字キーで選ぶので。Space や Enter で、思わぬ部品に変わらないように）。
		button.focus_mode = Control.FOCUS_NONE
		button.text = StageMaker.PART_LABELS[index]
		button.tooltip_text = "%s（キー %d）\n%s" % [
				StageMaker.PART_LABELS[index], index + 1, PART_TIPS[index]]
		# 文字だけでは探しにくいので、部品の色の四角を左に付ける（スタート位置は背が低いので小さめ）。
		button.icon = StageMakerStyle.make_swatch(part, StageMakerStyle.SMALL_SWATCH_SIZE if is_start
				else StageMakerStyle.LARGE_SWATCH_SIZE)
		button.pressed.connect(part_pressed.emit.bind(part))
		_side.add_part_button(button, str(index + 1), is_start)
		_part_buttons.append(button)
		# 地形の3つのあとに「消す」を入れる（置く物と同じ所で選べるように）。
		if part == StageEdit.Part.HOLE:
			_make_eraser_button()


func _make_eraser_button() -> void:
	_eraser_button = Button.new()
	_eraser_button.name = "EraserButton"
	_eraser_button.toggle_mode = true
	_eraser_button.focus_mode = Control.FOCUS_NONE
	_eraser_button.text = ERASER_LABEL
	_eraser_button.tooltip_text = ERASER_TIP
	_eraser_button.icon = StageMakerStyle.make_eraser_icon()
	_eraser_button.pressed.connect(eraser_pressed.emit)
	_side.add_part_button(_eraser_button, "X", false)


## 「全部消す」のボタンと、確かめの窓を作る。ボタンは左の欄の「部品」のページのいちばん下に置く
## （よく使う部品のボタンから離して、うっかり押さないように）。窓は dialog_parent の子にする。
func make_clear_button(dialog_parent: Node) -> void:
	var button: Button = Button.new()
	button.name = "ClearAllButton"
	button.focus_mode = Control.FOCUS_NONE
	button.text = CLEAR_LABEL
	button.tooltip_text = CLEAR_TIP
	button.pressed.connect(clear_pressed.emit)
	_side.add_clear_button(button)
	_clear_dialog = ConfirmationDialog.new()
	_clear_dialog.name = "ClearDialog"
	_clear_dialog.title = CLEAR_LABEL
	_clear_dialog.dialog_text = CLEAR_DIALOG_TEXT
	_clear_dialog.ok_button_text = CLEAR_LABEL
	_clear_dialog.cancel_button_text = "やめる"
	_clear_dialog.size = CLEAR_DIALOG_SIZE
	dialog_parent.add_child(_clear_dialog)
	_clear_dialog.confirmed.connect(clear_confirmed.emit)
