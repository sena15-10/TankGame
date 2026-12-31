class_name ExtraNote
extends PanelContainer
## カードを選ぶ画面に出す、もらったおまけの知らせ（仕様書 4-8）。白い枠の中に、アイコン・名前・説明を1行で出す。

const TEXT_FORMAT: String = "おまけ：%s\n%s"
const FONT_SIZE: int = 14
const ICON_SIZE: float = 40.0
const MARGIN: float = 6.0
const BORDER_WIDTH: int = 3
const SEPARATION: int = 10
const BACK_COLOR: Color = Color(0.11, 0.13, 0.19)
const BORDER_COLOR: Color = Color.WHITE

var _icon: TextureRect = TextureRect.new()
var _label: Label = Label.new()


func _init() -> void:
	name = "ExtraNote"
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = BACK_COLOR
	style.border_color = BORDER_COLOR
	style.set_border_width_all(BORDER_WIDTH)
	style.set_content_margin_all(MARGIN)
	add_theme_stylebox_override(&"panel", style)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override(&"separation", SEPARATION)
	add_child(row)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.custom_minimum_size = Vector2.ONE * ICON_SIZE
	_icon.visible = VisualStyle.use_images
	row.add_child(_icon)
	_label.add_theme_font_size_override(&"font_size", FONT_SIZE)
	row.add_child(_label)


## おまけ id の知らせを出す。もらっていなければ（空の名前）隠す。
func show_extra(id: StringName) -> void:
	visible = PowerUps.EXTRAS.has(id)
	if not visible:
		return
	var part: PowerUps.Part = PowerUps.EXTRAS[id]
	_label.text = TEXT_FORMAT % [part.label, part.texts[0]]
	if VisualStyle.use_images:
		_icon.texture = load(PowerUpCard.ICON_PATH_FORMAT % id) as Texture2D
