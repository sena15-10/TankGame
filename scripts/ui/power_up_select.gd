class_name PowerUpSelect
extends Control
## 「強化あり」で、面をクリアしたあとに、パーツか残機を選ぶ画面（仕様書 4-8）。ゲームの画面の上に重ねて出す。
## 候補のカード（3つまで）と、30面からは残機のカードを横に並べ、1枚だけ選ぶ。←→ と Enter、マウス、タッチ、パッドで選べる。
## 何が選ばれたかはシグナルで知らせるだけにして、効き目は PowerUpGame が付ける。

## カードが選ばれた（画面はもう閉じてある）。id はパーツの名前か、LIFE_ID。
signal selected(id: StringName)

const LIFE_ID: StringName = &"life"
const LIFE_ICON_FORMAT: String = "life_plus_%d"
const LIFE_LABEL: String = "残機 +%d"
const LIFE_TEXT: String = "残機が%d増える"
const HEADING_TEXT: String = "パーツを1つえらぶ"
const HEADING_WITH_LIFE_TEXT: String = "どれか1つをえらぶ"
const CLEAR_TEXT: String = "STAGE %d クリア"
const GAINED_TEXT: String = "STAGE %d クリア　残機 +%d"
const LIVES_TEXT: String = "残機 × %d"
const OWNED_TEXT: String = "持っているパーツ："
const NOTHING_OWNED_TEXT: String = "持っているパーツ：まだなし"
const HINT_TEXT: String = "←→ で選ぶ ・ Enter かクリックで決める"
const TOUCH_HINT_TEXT: String = "カードをタップして決める"
const DIM_COLOR: Color = Color(0.05, 0.05, 0.07, 0.93)
const SUB_COLOR: Color = Color(0.85, 0.87, 0.92)
const HEADING_FONT_SIZE: int = 32
const TEXT_FONT_SIZE: int = 18
const SEPARATION: int = 8
const CARD_SEPARATION: int = 18
const HINT_FONT_SIZE: int = 15
const OWNED_FONT_SIZE: int = 13
const LIVES_ROW_SEPARATION: int = 24
const LIFE_ICON_SIZE: float = 30.0
const LIFE_ICON: String = "life"
## 開いてから決められない時間（秒）。戦っていた手のまま、クリックやスペースで選んでしまわないように。
const LOCK_SECONDS: float = 0.5
const LOCKED_ALPHA: float = 0.5

var _lock_left: float = 0.0
var _content: VBoxContainer = null
var _cards: HBoxContainer = null
var _clear_label: Label = null
var _heading: Label = null
var _lives_label: Label = null
var _owned_label: Label = null
var _hint: Label = null
var _extra_note: ExtraNote = null


func _ready() -> void:
	name = "PowerUpSelect"
	hide()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var dimmer: ColorRect = ColorRect.new()
	dimmer.color = DIM_COLOR
	dimmer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dimmer)
	_content = VBoxContainer.new()
	_content.alignment = BoxContainer.ALIGNMENT_CENTER
	_content.add_theme_constant_override(&"separation", SEPARATION)
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_content)
	_clear_label = _label(TEXT_FONT_SIZE, SUB_COLOR)
	_content.add_child(_clear_label)
	_heading = _label(HEADING_FONT_SIZE, Color.WHITE)
	_content.add_child(_heading)
	_cards = HBoxContainer.new()
	_cards.alignment = BoxContainer.ALIGNMENT_CENTER
	_cards.add_theme_constant_override(&"separation", CARD_SEPARATION)
	_content.add_child(_cards)
	var lives_row: HBoxContainer = HBoxContainer.new()
	lives_row.alignment = BoxContainer.ALIGNMENT_CENTER
	lives_row.add_theme_constant_override(&"separation", LIVES_ROW_SEPARATION)
	_content.add_child(lives_row)
	if VisualStyle.use_images:
		var icon: TextureRect = TextureRect.new()
		icon.texture = load(PowerUpCard.ICON_PATH_FORMAT % LIFE_ICON) as Texture2D
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.custom_minimum_size = Vector2.ONE * LIFE_ICON_SIZE
		# おまけの知らせで行が高くなっても、ハートが縦にのびないようにする。
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lives_row.add_child(icon)
	_lives_label = _label(TEXT_FONT_SIZE, Color.WHITE)
	lives_row.add_child(_lives_label)
	_extra_note = ExtraNote.new()
	_extra_note.hide()
	lives_row.add_child(_extra_note)
	_owned_label = _label(OWNED_FONT_SIZE, SUB_COLOR)
	_owned_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_content.add_child(_owned_label)
	_hint = _label(HINT_FONT_SIZE, SUB_COLOR)
	_content.add_child(_hint)


func _process(delta: float) -> void:
	if not visible:
		return
	if _lock_left > 0.0:
		_lock_left -= delta
		_cards.modulate.a = 1.0 if _lock_left <= 0.0 else LOCKED_ALPHA
	# 一時停止の画面から戻ると、選んでいるカードがなくなるので、はじめのカードを選び直す。
	if get_viewport().gui_get_focus_owner() == null:
		_focus_first()


## 画面を出す。gained_lives はこのクリアでもう増えた残機、life_card は残機のカードで増える数（0 ならカードを出さない）。
## extra は、このクリアでもらったおまけ（なければ空）。
func open(stage_number: int, power_ups: PowerUps, candidates: Array[StringName], lives: int,
		gained_lives: int, life_card: int, extra: StringName = &"") -> void:
	for child: Node in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	for id: StringName in candidates:
		var rarity: PowerUps.Rarity = PowerUps.PARTS[id].rarity
		_add_card(id, String(id), _frame_of(rarity), power_ups.next_label(id), power_ups.next_text(id))
	if life_card > 0:
		_add_card(LIFE_ID, LIFE_ICON_FORMAT % life_card, PowerUpCard.Frame.LIFE, LIFE_LABEL % life_card,
				LIFE_TEXT % life_card)
	_link_focus()
	_clear_label.text = GAINED_TEXT % [stage_number, gained_lives] if gained_lives > 0 else CLEAR_TEXT % stage_number
	_heading.text = HEADING_WITH_LIFE_TEXT if life_card > 0 else HEADING_TEXT
	_lives_label.text = LIVES_TEXT % lives
	_extra_note.show_extra(extra)
	_owned_label.text = _owned_text(power_ups)
	_hint.text = TOUCH_HINT_TEXT if TouchTexts.prefers_touch() else HINT_TEXT
	_lock_left = LOCK_SECONDS
	_cards.modulate.a = LOCKED_ALPHA
	show()
	_focus_first()


## 並んでいるカード（左から順）。
func cards() -> Array[PowerUpCard]:
	var list: Array[PowerUpCard] = []
	for child: Node in _cards.get_children():
		list.append(child as PowerUpCard)
	return list


func _add_card(id: StringName, icon_name: String, frame: PowerUpCard.Frame, title: String, text: String) -> void:
	var card: PowerUpCard = PowerUpCard.new()
	card.setup(id, icon_name, frame, title, text)
	card.pressed.connect(_on_card_pressed.bind(id))
	_cards.add_child(card)


func _on_card_pressed(id: StringName) -> void:
	if _lock_left > 0.0 or not visible:
		return
	hide()
	selected.emit(id)


func _focus_first() -> void:
	if _cards.get_child_count() > 0:
		(_cards.get_child(0) as Control).grab_focus()


## ←→ でとなりのカードへ移り、はしからは反対のはしへ回る。上下では動かない。
func _link_focus() -> void:
	var list: Array[PowerUpCard] = cards()
	for index: int in list.size():
		var card: PowerUpCard = list[index]
		card.focus_neighbor_left = card.get_path_to(list[(index + list.size() - 1) % list.size()])
		card.focus_neighbor_right = card.get_path_to(list[(index + 1) % list.size()])
		card.focus_previous = card.focus_neighbor_left
		card.focus_next = card.focus_neighbor_right
		card.focus_neighbor_top = ^"."
		card.focus_neighbor_bottom = ^"."


static func _frame_of(rarity: PowerUps.Rarity) -> PowerUpCard.Frame:
	match rarity:
		PowerUps.Rarity.RARE:
			return PowerUpCard.Frame.RARE
		PowerUps.Rarity.SUPER_RARE:
			return PowerUpCard.Frame.SUPER_RARE
		_:
			return PowerUpCard.Frame.NORMAL


static func _owned_text(power_ups: PowerUps) -> String:
	if power_ups.levels.is_empty() and power_ups.extras.is_empty():
		return NOTHING_OWNED_TEXT
	var names: PackedStringArray = PackedStringArray()
	for id: StringName in power_ups.levels:
		names.append(power_ups.owned_label(id))
	for id: StringName in power_ups.extras:
		names.append(PowerUps.EXTRAS[id].label)
	return OWNED_TEXT + "・".join(names)


static func _label(font_size: int, color: Color) -> Label:
	var label: Label = Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	return label
