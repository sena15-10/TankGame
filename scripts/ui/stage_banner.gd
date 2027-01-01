class_name StageBanner
extends Control
## 開始・クリア・ミス・ゲームの終わりに出す、大きな帯（仕様書 4-3）。
## ・開始: 暗い帯に、大きな面の番号。右に、出てくる敵（StageIntro）を並べる場所をあける
## ・クリア: 金色の帯と光の線。残機が増えたら、下に出す
## ・ミス・GAME OVER: 赤い帯
## もとの字（MessageLabel・HintLabel）は、中身をそのままにして見えなくし、この帯が同じ字を大きく描く。
## 帯は左からさっと入る。待ち時間は増やさない。

enum Kind { NONE, INTRO, CLEAR, MISS, GAME_OVER, ALL_CLEAR }

## 帯が入りきるまでの時間（秒）。
const SLIDE_SECONDS: float = 0.18
## 左はしを下げ、右はしを上げる量（px）。
const SKEW: float = 22.0
const LINE_WIDTH: float = 5.0
const INTRO_TOP: float = 168.0
const INTRO_BOTTOM: float = 400.0
const BAND_TOP: float = 212.0
const BAND_BOTTOM: float = 368.0
## 開始の帯の中で、敵を並べる場所。番号が左にあるときと、まん中に名前を出すとき。
const SIDE_AREA: Rect2 = Rect2(272.0, 184.0, 544.0, 200.0)
const CENTER_AREA: Rect2 = Rect2(16.0, 256.0, 800.0, 130.0)
const SHADE_COLOR: Color = Color(0.02, 0.03, 0.08)
const INTRO_SHADE: float = 0.42
const BAND_SHADE: float = 0.3
const MISS_COLOR: Color = Color(0.5, 0.08, 0.09, 0.95)
const MISS_LINE_COLOR: Color = Color(1.0, 0.45, 0.35)
const CLEAR_COLOR: Color = Color(0.9, 0.58, 0.1, 0.96)
const RAY_COLOR: Color = Color(1.0, 0.85, 0.4, 0.1)
const RAY_COUNT: int = 18
const RAY_LENGTH: float = 620.0
const RAY_WIDTH: float = 0.17
## 光の線が回る速さ（ラジアン/秒）。点滅はさせない。
const RAY_SPEED: float = 0.12
const TITLE_FONT_SIZE: int = 78
const NAME_FONT_SIZE: int = 54
const TEXT_MAX_WIDTH: float = 760.0
const SLANT: float = 0.16
const HINT_FONT_SIZE: int = 30
const HINT_BASELINE: float = 418.0
## 「CLEAR」だけは、大きな帯に合わせて「STAGE CLEAR」と出す。
const CLEAR_MESSAGE: String = "CLEAR"
const CLEAR_TITLE: String = "STAGE CLEAR"

var _kind: Kind = Kind.NONE
var _title: String = ""
var _hint: String = ""
var _time: float = 0.0
var _message_label: Label = null
var _hint_label: Label = null
var _stage_intro: StageIntro = null


func _init(message_label: Label, hint_label: Label, stage_intro: StageIntro) -> void:
	name = "StageBanner"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# ななめの帯と光の線が、横長の画面の左右の枠へはみ出さないようにする。
	clip_contents = true
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_message_label = message_label
	_hint_label = hint_label
	_stage_intro = stage_intro
	hide()


## 帯を出す。title が空なら消す。同じ帯を出し直したときは、入る動きをくり返さない。
func present(kind: Kind, title: String, hint: String) -> void:
	var shown_kind: Kind = Kind.NONE if title.is_empty() else kind
	if shown_kind != _kind or title != _title:
		_time = 0.0
	_kind = shown_kind
	_title = title
	_hint = hint
	visible = _kind != Kind.NONE
	_message_label.self_modulate.a = 0.0 if visible else 1.0
	# 残機のお知らせは帯が描く。Wi-Fi の「待っています」などは、もとの字のまま出す。
	_hint_label.self_modulate.a = 0.0 if _kind == Kind.CLEAR else 1.0
	if _kind == Kind.INTRO:
		_stage_intro.area = CENTER_AREA if HudArt.split_label(_title).is_empty() else SIDE_AREA
	queue_redraw()


## 開始の帯で、面の番号を描く四角（敵の絵の印と重ならないことを、確認用シーンで調べる）。
func number_rect() -> Rect2:
	return Rect2(40.0, 200.0, 200.0, 180.0)


func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta
	if _time - delta < SLIDE_SECONDS or _kind in [Kind.CLEAR, Kind.ALL_CLEAR]:
		queue_redraw()


func _draw() -> void:
	match _kind:
		Kind.INTRO:
			_draw_intro()
		Kind.CLEAR, Kind.ALL_CLEAR:
			_shade(BAND_SHADE)
			_draw_rays()
			_draw_band(BAND_TOP, BAND_BOTTOM, CLEAR_COLOR, HudArt.PALE_GOLD)
			_draw_title(CLEAR_TITLE if _kind == Kind.CLEAR and _title == CLEAR_MESSAGE else _title)
			_draw_bonus()
		Kind.MISS, Kind.GAME_OVER:
			_shade(BAND_SHADE)
			_draw_band(BAND_TOP, BAND_BOTTOM, MISS_COLOR, MISS_LINE_COLOR)
			_draw_title(_title)


## 帯が入った割合（0 で始まり、1 で入りきる）。はじめは速く、終わりはゆっくり。
func _progress() -> float:
	return ease(minf(_time / SLIDE_SECONDS, 1.0), 0.3)


func _shade(alpha: float) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(SHADE_COLOR, alpha * _progress()))


func _draw_band(top: float, bottom: float, color: Color, line: Color) -> void:
	_draw_strip(top, bottom, color)
	_draw_strip(top, top + LINE_WIDTH, line)
	_draw_strip(bottom - LINE_WIDTH, bottom, line)


func _draw_strip(top: float, bottom: float, color: Color) -> void:
	var right: float = maxf(size.x * _progress(), 1.0)
	var end_skew: float = SKEW - SKEW * 2.0 * right / size.x
	draw_colored_polygon(PackedVector2Array([Vector2(0.0, top + SKEW), Vector2(right, top + end_skew),
			Vector2(right, bottom + end_skew), Vector2(0.0, bottom + SKEW)]), color)


func _draw_intro() -> void:
	_shade(INTRO_SHADE)
	_draw_band(INTRO_TOP, INTRO_BOTTOM, Color(HudArt.INK, 0.93), HudArt.GOLD)
	var shift: float = (_progress() - 1.0) * 120.0
	var parts: PackedStringArray = HudArt.split_label(_title)
	if parts.is_empty():
		HudArt.draw_text(self, _title, Vector2(size.x * 0.5 + shift, 244.0),
				HudArt.fit_size(_title, NAME_FONT_SIZE, TEXT_MAX_WIDTH), Color.WHITE, 0.5, 0.0, 8)
		return
	HudArt.draw_text(self, parts[0], Vector2(66.0 + shift, 258.0), 30, HudArt.GOLD, 0.0, 0.2)
	HudArt.draw_text(self, parts[1], Vector2(58.0 + shift, 366.0), 116, Color.WHITE, 0.0, 0.18, 8)


func _draw_rays() -> void:
	var center: Vector2 = Vector2(size.x * 0.5, (BAND_TOP + BAND_BOTTOM) * 0.5)
	for i: int in RAY_COUNT:
		var angle: float = TAU * i / RAY_COUNT + _time * RAY_SPEED
		draw_colored_polygon(PackedVector2Array([center, center + Vector2.from_angle(angle) * RAY_LENGTH,
				center + Vector2.from_angle(angle + RAY_WIDTH) * RAY_LENGTH]), RAY_COLOR)


func _draw_title(title: String) -> void:
	var font_size: int = HudArt.fit_size(title, TITLE_FONT_SIZE, TEXT_MAX_WIDTH)
	var baseline: float = (BAND_TOP + BAND_BOTTOM) * 0.5 + font_size * 0.36
	HudArt.draw_text(self, title, Vector2(size.x * 0.5 + (_progress() - 1.0) * 160.0, baseline), font_size, Color.WHITE,
			0.5, SLANT, 14)


## 増えた残機。自機の絵と「残機 +1」を、帯の下に並べる。
func _draw_bonus() -> void:
	if _kind != Kind.CLEAR or _hint.is_empty():
		return
	var width: float = HudArt.text_width(_hint, HINT_FONT_SIZE)
	var color: Color = StatusBar.PLAYER_STATS.body_color
	var left: float = (size.x - width) * 0.5 + 24.0
	HudArt.draw_tank(self, Vector2(left - 30.0, HINT_BASELINE - 11.0), 40.0, color, color)
	HudArt.draw_text(self, _hint, Vector2(left, HINT_BASELINE), HINT_FONT_SIZE, HudArt.PALE_GOLD, 0.0, 0.0, 8)
