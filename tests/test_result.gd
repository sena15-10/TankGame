extends Node
## リザルト画面と、記録の数え方（GameStats）の確認用。次のことを自動で調べて OK / NG を出す:
## ・時間の書き方（59.9 秒は「0分59秒」、245.5 秒は「4分05秒」など。小数は切り捨て）
## ・時間の数え方（開始表示 2 秒＋プレイ 30 秒＋ミス表示 1.5 秒なら、プレイ 30 秒・合計 33.5 秒）
## ・reset() で記録が最初に戻る
## ・リザルト画面の表示（GAME OVER / ALL CLEAR の見出しと、5つの記録）
## ・「やり直す」「タイトルへ」で、それぞれのシグナルが出る。最初は「やり直す」が選ばれている
## [1] で GAME OVER、[2] で ALL CLEAR の見本を出す。自分でボタンを押した回数も表示する。

enum Check { WAITING, OK, NG }

const RESULT_SCENE: PackedScene = preload("res://scenes/ui/result_screen.tscn")
## format_time の入力と、期待する文字。
const TIME_CASES: Dictionary[float, String] = {
	0.0: "0分00秒",
	59.9: "0分59秒",
	60.0: "1分00秒",
	245.5: "4分05秒",
	3725.0: "62分05秒",
	-1.0: "0分00秒",
}
## 見本の記録（仕様書 4-3 のリザルトに出す項目）。
const SAMPLE_STAGE: int = 5
const SAMPLE_KILLS: int = 12
const SAMPLE_MISSES: int = 3
const SAMPLE_PLAY_SECONDS: float = 252.4
const SAMPLE_TOTAL_SECONDS: float = 288.9
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]

var _result: ResultScreen = null
var _label: RichTextLabel = null
var _format_check: Check = Check.WAITING
var _count_check: Check = Check.WAITING
var _reset_check: Check = Check.WAITING
var _display_check: Check = Check.WAITING
var _button_check: Check = Check.WAITING
var _focus_check: Check = Check.WAITING
## 自動の確認でボタンを押している間は true（自分で押した回数に数えないため）。
var _auto_pressing: bool = false
var _auto_retry: int = 0
var _auto_title: int = 0
var _manual_retry: int = 0
var _manual_title: int = 0


func _ready() -> void:
	_result = RESULT_SCENE.instantiate() as ResultScreen
	add_child(_result)
	_result.retry_selected.connect(_on_retry_selected)
	_result.title_selected.connect(_on_title_selected)
	_make_hud()
	_check_format()
	_check_count()
	_check_reset()
	_check_display()
	_check_buttons()
	# grab_focus() が効くのを待ってから、選ばれているボタンを調べる。
	await get_tree().process_frame
	var retry_button: Button = _result.get_node("%RetryButton") as Button
	_focus_check = Check.OK if retry_button.has_focus() else Check.NG


func _process(_delta: float) -> void:
	_label.text = ("リザルト画面の確認   [1] GAME OVER ・ [2] ALL CLEAR   "
			+ "押した回数: やり直す %d ・ タイトルへ %d\n"
			+ "時間の書き方 %s   時間の数え方 %s   リセット %s   表示 %s   ボタン %s   最初の選択 %s") % [
			_manual_retry, _manual_title, CHECK_BBCODE[_format_check],
			CHECK_BBCODE[_count_check], CHECK_BBCODE[_reset_check],
			CHECK_BBCODE[_display_check], CHECK_BBCODE[_button_check],
			CHECK_BBCODE[_focus_check]]


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	match key_event.physical_keycode:
		KEY_1:
			_result.show_result(_make_sample(false))
		KEY_2:
			_result.show_result(_make_sample(true))


func _make_hud() -> void:
	# リザルト画面より手前に結果を出す。
	var hud: CanvasLayer = CanvasLayer.new()
	add_child(hud)
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), PANEL_HEIGHT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, 2.0)
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)


func _make_sample(cleared_all: bool) -> GameStats:
	var stats: GameStats = GameStats.new()
	stats.reached_stage = SAMPLE_STAGE
	stats.enemies_destroyed = SAMPLE_KILLS
	stats.misses = SAMPLE_MISSES
	stats.play_seconds = SAMPLE_PLAY_SECONDS
	stats.total_seconds = SAMPLE_TOTAL_SECONDS
	stats.cleared_all = cleared_all
	return stats


func _check_format() -> void:
	_format_check = Check.OK
	for seconds: float in TIME_CASES:
		var text: String = GameStats.format_time(seconds)
		if text != TIME_CASES[seconds]:
			_format_check = Check.NG
			push_error("format_time(%s) が「%s」になった（期待は「%s」）" % [
					seconds, text, TIME_CASES[seconds]])


func _check_count() -> void:
	# 仕様書 4-3 の例と同じ流れ: 開始表示 2 秒 → プレイ 30 秒 → ミス表示 1.5 秒。
	var stats: GameStats = GameStats.new()
	stats.add_time(2.0, false)
	stats.add_time(30.0, true)
	stats.add_time(1.5, false)
	var ok: bool = (is_equal_approx(stats.play_seconds, 30.0)
			and is_equal_approx(stats.total_seconds, 33.5))
	_count_check = Check.OK if ok else Check.NG


func _check_reset() -> void:
	var stats: GameStats = _make_sample(true)
	stats.reset()
	var ok: bool = (stats.reached_stage == 1 and stats.enemies_destroyed == 0
			and stats.misses == 0 and is_zero_approx(stats.play_seconds)
			and is_zero_approx(stats.total_seconds) and not stats.cleared_all)
	_reset_check = Check.OK if ok else Check.NG


func _check_display() -> void:
	# 見本: プレイ 252.4 秒 → 4分12秒、合計 288.9 秒 → 4分48秒。
	var expected: Dictionary[String, String] = {
		"%HeadingLabel": "GAME OVER",
		"%StageValue": "STAGE 5",
		"%KillsValue": "12 台",
		"%MissesValue": "3 回",
		"%PlayTimeValue": "4分12秒",
		"%TotalTimeValue": "4分48秒",
	}
	# 最初は隠れていて、show_result で出ること。
	_display_check = Check.NG if _result.visible else Check.OK
	_result.show_result(_make_sample(true))
	if (_result.get_node("%HeadingLabel") as Label).text != "ALL CLEAR":
		_display_check = Check.NG
	_result.show_result(_make_sample(false))
	if not _result.visible:
		_display_check = Check.NG
	for path: String in expected:
		var text: String = (_result.get_node(path) as Label).text
		if text != expected[path]:
			_display_check = Check.NG
			push_error("%s が「%s」になった（期待は「%s」）" % [path, text, expected[path]])


func _check_buttons() -> void:
	_auto_pressing = true
	(_result.get_node("%RetryButton") as Button).pressed.emit()
	(_result.get_node("%TitleButton") as Button).pressed.emit()
	_auto_pressing = false
	_button_check = Check.OK if _auto_retry == 1 and _auto_title == 1 else Check.NG


func _on_retry_selected() -> void:
	if _auto_pressing:
		_auto_retry += 1
	else:
		_manual_retry += 1


func _on_title_selected() -> void:
	if _auto_pressing:
		_auto_title += 1
	else:
		_manual_title += 1
