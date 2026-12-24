class_name StageMakerTouchTool
extends Button
## タッチのステージメイクの「置くもの」のボタン（仕様書 4-1）。いま選んでいる部品（敵の色）の絵と名前を出す。
## 押すと、置くものをえらぶ一覧（StageMakerTouchChooser）が開く（開くのは StageMakerTouch）。
## PC の左の欄は、選んでいるボタンの黄色い枠で「いま何を置くか」を見せるが、タッチでは欄を隠すので、ここで見せる。
## 見た目は、色の大きな一覧（StageMakerPalette）のボタンとそろえる（絵が上、名前が下）。

## 絵の大きさ・上のすきま・名前の文字の大きさと、下の小さな文字。
const ICON_SIZE: Vector2 = Vector2(34.0, 34.0)
const ICON_TOP: float = 5.0
const FONT_SIZE: int = 18
const CAPTION: String = "置くもの（かえる）"
const CAPTION_FONT_SIZE: int = 13
const CAPTION_HEIGHT: float = 19.0
const ENEMY_NAME: String = "%sの敵"
const ICON_NAME: StringName = &"Icon"

## いま出している名前（変わったときだけ、絵を作り直す）。
var _shown: String = ""


func _init() -> void:
	name = "ToolButton"
	focus_mode = Control.FOCUS_NONE
	# 帯のない画面では幅が狭いので、長い名前（ダークレッドの敵）は切る（ボタンが広がって、ステージにかからないように）。
	clip_text = true
	add_theme_font_size_override(&"font_size", FONT_SIZE)
	StageMakerStyle.style_list_item(self, false, ICON_TOP + ICON_SIZE.y, CAPTION_HEIGHT)
	var caption: Label = Label.new()
	caption.text = CAPTION
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.add_theme_font_size_override(&"font_size", CAPTION_FONT_SIZE)
	caption.add_theme_color_override(&"font_color", StageMakerStyle.LIST_SUB_FONT_COLOR)
	add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	caption.offset_top = -CAPTION_HEIGHT


## 選んでいる部品 part（敵の色 enemy を選んでいれば、その色）の名前と絵を出す。毎フレーム呼んでよい。
func show_tool(part: StageEdit.Part, enemy: String) -> void:
	var is_enemy: bool = enemy != StageEdit.NO_ENEMY
	var tool_name: String = ENEMY_NAME % Constants.ENEMY_LABELS[enemy] if is_enemy \
			else StageMaker.PART_LABELS[int(part)]
	var mark: Control = get_node_or_null(NodePath(ICON_NAME)) as Control
	if tool_name != _shown:
		_shown = tool_name
		text = tool_name
		if mark != null:
			remove_child(mark)
			mark.queue_free()
		if is_enemy:
			mark = StageMakerOverlay.make_enemy_icon(enemy, ICON_SIZE)
		else:
			var swatch: TextureRect = TextureRect.new()
			swatch.texture = StageMakerStyle.make_swatch(part, int(ICON_SIZE.x))
			mark = swatch
		mark.name = ICON_NAME
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(mark)
	# ボタンの幅は帯の広さで変わるので、絵はいつも横のまん中に置き直す。
	mark.position = Vector2((size.x - ICON_SIZE.x) * 0.5, ICON_TOP)
