extends PanelContainer
## ステージメイクの敵の色の一覧の、いちばん下に出す1行メモ。マウスを乗せた色の特徴と、置き方のヒントを出す。
## まだ使えない色なら、使えるようになる面だけを出す（いちばん知りたいのは「どうすれば使えるか」で、
## 特徴は、本編で初めて戦うときの楽しみに取っておくため）。
## class_name は付けず、使う側で preload する（付けると、エディタを一度開くまで名前が見つからず、一覧が出なくなるため）。

## メモの文。「特徴 → 置き方のヒント」。仕様書 6-1・6-2 と data/enemy_*_stats.tres に合わせてある（性能を変えたら直す）。
## 1行に入る長さにする。新しい色を作ったら、ここへも足す（どちらも tests/test_stage_maker_frame が調べる）。
const NOTES: Dictionary[String, String] = {
	"gray": "動かず、撃つのもゆっくり → 通り道の見張りに",
	"brown": "ゆっくり近づき、ときどき仲間の所へ下がる → うしろに別の敵を",
	"blue": "まっすぐ飛ぶ速い弾。跳ね返らない → 長い通路のおくに",
	"yellow": "動きながら地雷をまき、赤い壁もこわす → 赤い壁の近くに",
	"lime": "動かず、2回跳ね返る弾で壁の向こうからねらう → 壁のかげに",
	"purple": "速く回りこみ、2台いると、はさみうちにする → 道の多い所に",
	"red": "4発続けて撃って1回休む。弾はよけない → 柱の多い所に",
	"black": "とても速く動き、先を読んで速い弾を撃つ → 広い所に",
	"white": "3秒で見えなくなり、走ったあとだけが床に残る → ほかの敵にまぜて",
	"orange": "近づいて3方向へ同時に撃つ。近いほど強い → 曲がり角に",
	"cyan": "動かず、速い弾が2回跳ね返って飛んでくる → 穴の向こうに",
	"graybrown": "弾をよくよけ、正確な弾を続けて撃つ → 柱のある広い所に",
	"pink": "跳ね返る弾を続けて撃つ。弱点は地雷 → せまい通り道に",
	"gold": "跳ね返る速い弾だけで撃ち、まっすぐは撃たない → 広い所に",
	"darkred": "ねらわれない所へ動き、2回跳ね返る速い弾を撃つ → ボスに1台",
}
## 小学校で習わない（習うのがおそい）漢字の名前の読み方。色が見分けにくい人は名前だけが頼りなので、読めるようにする。
const READINGS: Dictionary[String, String] = {"gray": "はい", "purple": "むらさき", "orange": "だいだい"}
const READING_FORMAT: String = "%s（%s）"
## 特徴と置き方の間の印。ここで文を2つに分けて、置き方だけ色を変える（どこが置き方か、ひと目で分かるように）。
const ARROW: String = " → "
const NAME_FORMAT: String = "%s："
const FONT_SIZE: int = 14
## 地の色と角の丸み、中のすきま（左右・上下 px）。一覧の地より暗くして、ボタンではないことを見せる。
const BACK_COLOR: Color = Color(0.035, 0.055, 0.1)
const CORNER_RADIUS: int = 4
const MARGIN: Vector2 = Vector2(8.0, 3.0)
## 色の名前・置き方・まだ使えない色の文の色。
const NAME_COLOR: Color = Color(1.0, 0.88, 0.45)
const TIP_COLOR: Color = Color(0.62, 0.9, 1.0)
const LOCKED_COLOR: Color = Color(0.95, 0.82, 0.5)

var _name_label: Label = _make_label(&"NoteName", NAME_COLOR)
var _text_label: Label = _make_label(&"NoteText", StageMakerStyle.LIST_FONT_COLOR)
var _tip_label: Label = _make_label(&"NoteTip", TIP_COLOR)


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box: StyleBoxFlat = StyleBoxFlat.new()
	box.bg_color = BACK_COLOR
	box.set_corner_radius_all(CORNER_RADIUS)
	box.content_margin_left = MARGIN.x
	box.content_margin_right = MARGIN.x
	box.content_margin_top = MARGIN.y
	box.content_margin_bottom = MARGIN.y
	add_theme_stylebox_override(&"panel", box)
	var row: HBoxContainer = HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override(&"separation", 0)
	add_child(row)
	for label: Label in [_name_label, _text_label, _tip_label]:
		row.add_child(label)
	# 文の長さで一覧の幅が変わらないようにする（はみ出した分は切る）。
	_tip_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tip_label.clip_text = true


## type の特徴と置き方を出す。unlock_stage が 0 でなければ（まだ使えない色なら）、使えるようになる面だけを出す。
func show_note(type: String, unlock_stage: int) -> void:
	var label: String = Constants.ENEMY_LABELS[type]
	var locked: bool = unlock_stage != 0
	var parts: PackedStringArray = NOTES[type].split(ARROW)
	_name_label.text = "" if locked else name_text(type)
	_text_label.text = StageEditProblem.LOCKED_COLOR % [label, StageMakerUnlocks.unlock_text(unlock_stage)] \
			if locked else parts[0]
	_text_label.add_theme_color_override(&"font_color",
			LOCKED_COLOR if locked else StageMakerStyle.LIST_FONT_COLOR)
	_tip_label.text = "" if locked or parts.size() < 2 else ARROW + parts[1]


## メモの先頭に出す名前（例: 「青：」「橙（だいだい）」）。
static func name_text(type: String) -> String:
	var label: String = Constants.ENEMY_LABELS[type]
	return READING_FORMAT % [label, READINGS[type]] if READINGS.has(type) else NAME_FORMAT % label


static func _make_label(label_name: StringName, color: Color) -> Label:
	var label: Label = Label.new()
	label.name = label_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", FONT_SIZE)
	label.add_theme_color_override(&"font_color", color)
	return label
