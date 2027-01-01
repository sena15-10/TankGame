class_name EnemyBookDetail
extends PanelContainer
## 敵戦車ずかんの下段に出す詳細パネル。
## 選んだ敵の戦車アイコン・名前・初登場・性能・説明文・攻略ヒントと、BGM 試聴ボタンをまとめて表示する。

## BGM 試聴／停止ボタンが押された。
signal bgm_pressed

const ICON_SIZE: Vector2 = Vector2(46.0, 46.0)
const BGM_BUTTON_SIZE: Vector2 = Vector2(210.0, 42.0)
const PANEL_BG: Color = Color(0.14, 0.13, 0.12, 0.98)
const PANEL_BORDER: Color = Color(0.55, 0.48, 0.38)
const PANEL_BORDER_WIDTH: int = 2
const PANEL_CORNER_RADIUS: int = 10
const PANEL_PADDING: int = 14
const ROW_SEPARATION: int = 8
const TOP_SEPARATION: int = 14
const NAME_FONT_SIZE: int = 24
const STATS_FONT_SIZE: int = 17
const BODY_FONT_SIZE: int = 18
const BGM_FONT_SIZE: int = 17
const TEXT_MAIN: Color = Color(0.95, 0.94, 0.90)
const TEXT_SUB: Color = Color(0.78, 0.78, 0.76)
const TEXT_HINT: Color = Color(1.0, 0.86, 0.42)
const LOCKED_NAME: String = "？？？"
const LOCKED_DESC: String = "ステージで出会うと、この戦車の情報が解放されます。"
const LOCKED_BGM_TEXT: String = "♪ 未解放"

var _icon_holder: CenterContainer = null
var _name_label: Label = null
var _stats_label: Label = null
var _desc_label: Label = null
var _hint_label: Label = null
var _bgm_button: Button = null


func _ready() -> void:
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = PANEL_BG
	style.border_color = PANEL_BORDER
	style.set_border_width_all(PANEL_BORDER_WIDTH)
	style.set_corner_radius_all(PANEL_CORNER_RADIUS)
	style.set_content_margin_all(PANEL_PADDING)
	add_theme_stylebox_override(&"panel", style)
	_build_contents()


## 選んだ敵の情報を詳細パネルへ反映する。
func show_enemy(type: String, seen: bool, front: Color, rear: Color, is_playing_bgm: bool) -> void:
	for child: Node in _icon_holder.get_children():
		_icon_holder.remove_child(child)
		child.queue_free()
	var icon: StageIntro.TankIcon = StageIntro.TankIcon.new(front, rear)
	icon.custom_minimum_size = ICON_SIZE
	_icon_holder.add_child(icon)
	if not seen:
		_name_label.text = LOCKED_NAME
		_stats_label.text = ""
		_desc_label.text = LOCKED_DESC
		_hint_label.text = ""
		_bgm_button.disabled = true
		_bgm_button.text = LOCKED_BGM_TEXT
		return
	var info: Dictionary = EnemyBookData.entry(type)
	_name_label.text = "%s：%s（初登場：%s）" % [
		Constants.ENEMY_LABELS[type], info.get("title", ""), info.get("first", ""),
	]
	_stats_label.text = _format_stats(RideTank.enemy_stats(type))
	_desc_label.text = str(info.get("desc", ""))
	_hint_label.text = "攻略ヒント：%s" % str(info.get("hint", ""))
	_bgm_button.disabled = false
	update_bgm_button(type, is_playing_bgm)


## BGM 試聴ボタンの文字だけを再生状態に合わせて更新する。
func update_bgm_button(type: String, is_playing: bool) -> void:
	if _bgm_button == null or _bgm_button.disabled:
		return
	var bgm_title: String = EnemyBookData.bgm_name(type)
	_bgm_button.text = "■ 停止（%s）" % bgm_title if is_playing else "♪ 試聴（%s）" % bgm_title


## フォーカス移動のつなぎ先として BGM 試聴ボタンを返す。
func bgm_button() -> Button:
	return _bgm_button


func _build_contents() -> void:
	var vbox: VBoxContainer = VBoxContainer.new()
	vbox.add_theme_constant_override(&"separation", ROW_SEPARATION)
	add_child(vbox)
	var top: HBoxContainer = HBoxContainer.new()
	top.add_theme_constant_override(&"separation", TOP_SEPARATION)
	vbox.add_child(top)
	_icon_holder = CenterContainer.new()
	_icon_holder.custom_minimum_size = ICON_SIZE
	top.add_child(_icon_holder)
	_name_label = _make_label(NAME_FONT_SIZE, TEXT_MAIN)
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_name_label)
	_bgm_button = Button.new()
	_bgm_button.name = "BgmPreviewButton"
	_bgm_button.custom_minimum_size = BGM_BUTTON_SIZE
	_bgm_button.add_theme_font_size_override(&"font_size", BGM_FONT_SIZE)
	_bgm_button.pressed.connect(bgm_pressed.emit)
	top.add_child(_bgm_button)
	_stats_label = _make_label(STATS_FONT_SIZE, TEXT_SUB)
	vbox.add_child(_stats_label)
	_desc_label = _make_label(BODY_FONT_SIZE, TEXT_MAIN, true)
	vbox.add_child(_desc_label)
	_hint_label = _make_label(BODY_FONT_SIZE, TEXT_HINT, true)
	vbox.add_child(_hint_label)


func _format_stats(stats: TankStats) -> String:
	if stats == null:
		return ""
	var tile: float = float(Constants.TILE_SIZE)
	var move_text: String = "動かない" if stats.move_speed <= 0.0 else "速さ %.1f マス/秒" % (stats.move_speed / tile)
	var extra: String = "・3方向撃ち" if stats.fan_shots > 1 else ""
	return "%s ／ 弾速 %.1f ／ 同時弾 %d ／ 跳ね返り %d回 ／ 地雷 %d個%s" % [
		move_text, stats.bullet_speed / tile, stats.max_bullets, stats.max_bounces, stats.max_mines, extra,
	]


func _make_label(font_size: int, color: Color, wrapped: bool = false) -> Label:
	var label: Label = Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	if wrapped:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label
