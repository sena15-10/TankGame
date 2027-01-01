class_name TuneBackdrop
extends Control
## 性能を決める画面の、地と飾り（RideSelect と RideTuneScreen）。戦闘中の上の列・開始の帯（HudArt）と同じ、紺・金・ななめの板。
## ・上: 見出しと、いまどの段か（1 色 → 2 性能 → 3 敵 → 4 相手）
## ・下: 選んでいる性能の説明の板

const STEP_LABELS: Array[String] = ["色", "性能", "敵", "相手"]
const HEADER_COLOR: Color = Color(0.09, 0.11, 0.19)
const LIGHT_COLOR: Color = Color(0.16, 0.20, 0.33)
const HEADER_TOP: float = 10.0
const HEADER_HEIGHT: float = 48.0
const SLANT: float = 14.0
const HEADING_FONT_SIZE: int = 28
const TEXT_SLANT: float = 0.14
const STEP_FONT_SIZE: int = 16
const STEP_SIZE: Vector2 = Vector2(84.0, 32.0)
const STEP_GAP: float = 6.0
const DIM_COLOR: Color = Color(0.035, 0.045, 0.085)
const NUMBER_FORMAT: String = "%d %s"
const HINT_TOP: float = 530.0
const NOTE_FONT_SIZE: int = 18
const NOTE_SUB_FONT_SIZE: int = 14

var heading: String = ""
var step: int = 0
## 見出しの左はし（タッチでは「もどる」の右から始める）。
var header_left: float = 0.0
var note_rect: Rect2 = Rect2()
var note: String = ""
## 説明の2行目（もとの値や、開く条件）。
var sub_note: String = ""
var sub_color: Color = HudArt.SOFT_TEXT
## 下のボタンの間に出す、キーの使い方（PC だけ。2行）。
var hint: String = ""
var hint_left: float = 0.0


func _init() -> void:
	name = "Backdrop"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = WideFrame.GAME_SIZE
	# 見出しの板は左右へはみ出して描くので、横に長い画面の枠にかからないように切る。
	clip_contents = true


func _draw() -> void:
	# ななめの広い光の帯。まん中の中身のじゃまをしないよう、ごくうすくする。
	for x: float in [60.0, 420.0]:
		HudArt.draw_plate(self, Rect2(x, 0.0, 170.0, size.y), 190.0, Color(LIGHT_COLOR, 0.16), Color.TRANSPARENT)
	var plate: Rect2 = Rect2(header_left - SLANT, HEADER_TOP, size.x - header_left + SLANT * 2.0, HEADER_HEIGHT)
	HudArt.draw_plate(self, plate, SLANT, HEADER_COLOR, HudArt.GOLD)
	HudArt.draw_plate(self, Rect2(plate.position, Vector2(SLANT * 1.6, HEADER_HEIGHT)), SLANT, HudArt.GOLD, HudArt.GOLD)
	var steps_left: float = size.x - 16.0 - (STEP_SIZE.x + STEP_GAP) * float(STEP_LABELS.size())
	HudArt.draw_text(self, heading, Vector2(header_left + 30.0, HEADER_TOP + 34.0),
			HudArt.fit_size(heading, HEADING_FONT_SIZE, steps_left - header_left - 44.0), Color.WHITE, 0.0, TEXT_SLANT)
	for index: int in STEP_LABELS.size():
		var right_index: int = STEP_LABELS.size() - index
		var rect: Rect2 = Rect2(Vector2(size.x - 16.0 - (STEP_SIZE.x + STEP_GAP) * float(right_index), HEADER_TOP + 8.0), STEP_SIZE)
		var current: bool = index == step
		var done: bool = index < step
		HudArt.draw_plate(self, rect, 8.0, HudArt.GOLD if current else LIGHT_COLOR, HudArt.PALE_GOLD if current else (HudArt.GOLD.darkened(0.25) if done else LIGHT_COLOR))
		HudArt.draw_text(self, NUMBER_FORMAT % [index + 1, STEP_LABELS[index]], rect.get_center() + Vector2(4.0, 6.0), STEP_FONT_SIZE,
				HudArt.INK if current else (HudArt.GOLD if done else HudArt.SOFT_TEXT), 0.5)
	_draw_note()
	_draw_hint()


func _draw_note() -> void:
	if not note_rect.has_area():
		return
	draw_rect(note_rect, HEADER_COLOR)
	draw_rect(Rect2(note_rect.position, Vector2(5.0, note_rect.size.y)), HudArt.GOLD)
	var left: float = note_rect.position.x + 20.0
	var room: float = note_rect.size.x - 32.0
	HudArt.draw_text(self, note, Vector2(left, note_rect.position.y + 23.0), HudArt.fit_size(note, NOTE_FONT_SIZE, room), Color.WHITE)
	HudArt.draw_text(self, sub_note, Vector2(left, note_rect.position.y + 44.0), HudArt.fit_size(sub_note, NOTE_SUB_FONT_SIZE, room),
			sub_color)


func _draw_hint() -> void:
	var y: float = HINT_TOP
	for line: String in hint.split("\n"):
		HudArt.draw_text(self, line, Vector2(hint_left, y), NOTE_SUB_FONT_SIZE, HudArt.SOFT_TEXT.darkened(0.2))
		y += 20.0


func show_note(text: String, sub_text: String, highlight: bool = false) -> void:
	note = text
	sub_note = sub_text
	sub_color = HudArt.GOLD if highlight else HudArt.SOFT_TEXT
	queue_redraw()
