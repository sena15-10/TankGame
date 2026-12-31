extends Node
## スマホなど、タッチで遊ぶときの言葉の切りかえ（TouchTexts）の確認用。始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・言葉: タッチにすると、タイトル・難易度・人数・乗る色・設定の説明がタッチの文になり、マウスにもどすと PC の文にもどる
## ・あとから出た画面: タッチにしたあとに出した一時停止の画面も、タッチの文になる
## ・PC だけ: タッチのときは、設定のキーの割り当てが隠れる（「ステージメイク」は、タッチでも押せる）。PC にもどすと元どおり
## ・人数: タッチでパッドがないときは「1人」と「Wi-Fi で2人」だけを出す。Wi-Fi も使えなければ、画面を出さずに1人で進む。PC なら画面が出て 2人〜4人 も押せる
## ・練習: 遊び方の説明と最後の文が、タッチの文になる（キーの名前が出ない段は PC と同じ文）
## ・縦向き: タッチで縦長の窓にすると「横向きにしてください」が出て止まる。横にもどすと消えて動く。PC では出さない
## ・表: 表（TouchTexts.TEXTS）の PC の文が、どれも今の画面かスクリプトにある（文を直して表を直し忘れていないか）
## タッチかどうかは、画面をさわったときと同じく TouchControls.active で切りかえる。

enum Check { WAITING, OK, NG }

const TITLE_HINT_TEXT: String = "クリック または Enter で選ぶ"
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const PAUSE_SCENE: PackedScene = preload("res://scenes/ui/pause_menu.tscn")
## 説明の文があるラベル（タイトルの中の場所）。
const HINT_PATHS: Array[String] = [
	"HintLabel", "DifficultySelect/Content/HintLabel", "PlayerSelect/Content/HintLabel",
	"RideSelect/Content/HintLabel", "SettingsScreen/Content/HintLabel",
]
## 表の PC の文をさがすファイル。
const SOURCE_FILES: Array[String] = [
	"res://scenes/ui/title.tscn", "res://scenes/ui/difficulty_select.tscn", "res://scenes/ui/player_select.tscn",
	"res://scenes/ui/ride_select.tscn", "res://scenes/ui/settings_screen.tscn", "res://scenes/ui/pause_menu.tscn",
	"res://scripts/ui/tutorial.gd", "res://scripts/ui/stage_maker.gd", "res://scripts/ui/stage_maker_mouse.gd",
	"res://scripts/ui/stage_maker_parts.gd", "res://scripts/stage_edit_problem.gd",
]
const NORMAL_WINDOW: Vector2i = Vector2i(1248, 864)
const PORTRAIT_WINDOW: Vector2i = Vector2i(600, 1000)
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)

var _label: Label = null
var _title: Control = null


func _ready() -> void:
	# 縦向きの注意で止めている間も、調べ続けるため。
	process_mode = Node.PROCESS_MODE_ALWAYS
	TouchControls.active = false
	get_window().size = NORMAL_WINDOW
	_title = TITLE_SCENE.instantiate() as Control
	add_child(_title)
	_label = Label.new()
	_label.position = LABEL_POSITION
	add_child(_label)
	TouchTexts.install(get_tree())
	await _frames(5)
	var texts: Check = _result(await _check_texts(), "言葉")
	var later: Check = _result(await _check_later(), "あとから出た画面")
	var pc_only: Check = _result(await _check_pc_only(), "PC だけ")
	var players: Check = _result(await _check_players(), "人数")
	var tutorial: Check = _result(await _check_tutorial(), "練習")
	var portrait: Check = _result(await _check_portrait(), "縦向き")
	var table: Check = _result(_check_table(), "表")
	TouchControls.active = false
	_label.text = "タッチの言葉の確認: 言葉 %s / あとから出た画面 %s / PC だけ %s / 人数 %s / 練習 %s / 縦向き %s / 表 %s" % [
			CHECK_PLAIN[texts], CHECK_PLAIN[later], CHECK_PLAIN[pc_only], CHECK_PLAIN[players],
			CHECK_PLAIN[tutorial], CHECK_PLAIN[portrait], CHECK_PLAIN[table]]
	print(_label.text)


func _check_texts() -> bool:
	var pc_texts: Array[String] = _hint_texts()
	await _set_touch(true)
	var touch_texts: Array[String] = _hint_texts()
	await _set_touch(false)
	var back_texts: Array[String] = _hint_texts()
	var ok: bool = true
	for i: int in HINT_PATHS.size():
		var expected: String = TouchTexts.TEXTS.get(pc_texts[i], "（表にない）")
		# タイトルの下の行は、PC では選んでいるボタンの説明に変わる（TitleHint）。タッチでは、元の字のタッチの文。
		if pc_texts[i].ends_with(TitleHint.KEYS_TEXT):
			expected = TouchTexts.TEXTS[TITLE_HINT_TEXT]
		if touch_texts[i] != expected or back_texts[i] != pc_texts[i]:
			print("  言葉: %s 「%s」→「%s」→「%s」" % [HINT_PATHS[i], pc_texts[i], touch_texts[i], back_texts[i]])
			ok = false
	return ok


func _check_later() -> bool:
	await _set_touch(true)
	var pause: Control = PAUSE_SCENE.instantiate() as Control
	add_child(pause)
	await _frames(2)
	var hint: Label = pause.get_node("Content/HintLabel") as Label
	var touch_ok: bool = hint.text == TouchTexts.TEXTS["Esc でもつづける"]
	await _set_touch(false)
	var pc_ok: bool = hint.text == "Esc でもつづける"
	if not touch_ok or not pc_ok:
		print("  あとから出た画面: タッチ %s・PC にもどる %s（いま「%s」）" % [touch_ok, pc_ok, hint.text])
	pause.queue_free()
	await _frames(1)
	return touch_ok and pc_ok


func _check_pc_only() -> bool:
	var button: Button = _title.get_node("Menu/StageMakeButton") as Button
	var keys: Control = _title.get_node("SettingsScreen/Content/Keys") as Control
	var pc_text: String = button.text
	await _set_touch(true)
	# ステージメイクは、タッチ用の操作ができたので、タッチでも押せて、名前も変わらない。
	var touch_ok: bool = not button.disabled and button.text == pc_text and not keys.visible
	await _set_touch(false)
	var pc_ok: bool = not button.disabled and button.text == pc_text and button.focus_mode != Control.FOCUS_NONE \
			and keys.visible
	if not touch_ok or not pc_ok:
		print("  PC だけ: タッチ %s・PC にもどる %s" % [touch_ok, pc_ok])
	return touch_ok and pc_ok


func _check_players() -> bool:
	var select: PlayerSelect = _title.get_node("PlayerSelect") as PlayerSelect
	var pad_label: Label = select.get_node("Content/PadLabel") as Label
	await _set_touch(true)
	var two: Button = select.get_node("Content/CountList/Players2Button") as Button
	var wifi: Button = select.get_node("Content/CountList/WifiButton") as Button
	select.open(2)
	await _frames(1)
	var wifi_ok: bool = select.visible and wifi.visible and not two.visible and pad_label.text == PlayerSelect.TOUCH_SOLO_TEXT
	# すぐ上の「Wi-Fi で2人」と食いちがう言葉にしない。
	wifi_ok = wifi_ok and not pad_label.text.contains("1人です")
	select.hide()
	# Wi-Fi も使えない（スマホのブラウザ）ときは、1人しか選べないので、人数の画面は出さずに1人で進む（仕様書 4-1）。
	PlayerSelect.wifi_available = false
	var counts: Array[int] = []
	var record: Callable = func(count: int) -> void: counts.append(count)
	select.players_selected.connect(record)
	select.open(2)
	await _frames(1)
	select.players_selected.disconnect(record)
	PlayerSelect.wifi_available = true
	(_title.get_node("DifficultySelect") as Control).hide()
	var touch_ok: bool = wifi_ok and not select.visible and counts.size() == 1 and counts[0] == GameStart.MIN_PLAYERS
	await _set_touch(false)
	select.open(2)
	await _frames(1)
	var pc_ok: bool = two.visible and not two.disabled and pad_label.text != PlayerSelect.TOUCH_SOLO_TEXT
	select.hide()
	if not touch_ok or not pc_ok:
		print("  人数: タッチ %s・PC %s（パッド %d 台）" % [touch_ok, pc_ok, Input.get_connected_joypads().size()])
	return touch_ok and pc_ok


func _check_tutorial() -> bool:
	# タイトル画面を通ると、本物の設定が Bullet.hits_allies に入る。本物の設定が「当たらない」だと、練習の文から
	# 自分の弾の注意がぬけて「同じ文」が落ちるので、ここでは「当たる」にそろえる。
	Bullet.hits_allies = true
	await _set_touch(true)
	var move_ok: bool = TutorialSteps.guide(TutorialSteps.Step.MOVE) == TutorialSteps.TOUCH_GUIDES[TutorialSteps.Step.MOVE]
	var same_ok: bool = TutorialSteps.guide(TutorialSteps.Step.RICOCHET) == TutorialSteps.GUIDES[TutorialSteps.Step.RICOCHET]
	var done_ok: bool = TouchTexts.text(Tutorial.DONE_GUIDE) == TouchTexts.TEXTS[Tutorial.DONE_GUIDE]
	await _set_touch(false)
	var pc_ok: bool = TutorialSteps.guide(TutorialSteps.Step.MOVE) != TutorialSteps.TOUCH_GUIDES[TutorialSteps.Step.MOVE] \
			and TouchTexts.text(Tutorial.DONE_GUIDE) == Tutorial.DONE_GUIDE
	if not (move_ok and same_ok and done_ok and pc_ok):
		print("  練習: 動く %s・同じ文 %s・最後 %s・PC %s" % [move_ok, same_ok, done_ok, pc_ok])
	return move_ok and same_ok and done_ok and pc_ok


func _check_portrait() -> bool:
	var notice: Control = get_tree().root.get_node("TouchTexts/PortraitNotice") as Control
	await _set_touch(true)
	get_window().size = PORTRAIT_WINDOW
	await _frames(3)
	var shown: bool = notice.visible and get_tree().paused
	get_window().size = NORMAL_WINDOW
	await _frames(3)
	var hidden: bool = not notice.visible and not get_tree().paused
	await _set_touch(false)
	get_window().size = PORTRAIT_WINDOW
	await _frames(3)
	var pc_hidden: bool = not notice.visible and not get_tree().paused
	get_window().size = NORMAL_WINDOW
	await _frames(2)
	if not (shown and hidden and pc_hidden):
		print("  縦向き: 出して止める %s・横で消える %s・PC では出さない %s" % [shown, hidden, pc_hidden])
	return shown and hidden and pc_hidden


func _check_table() -> bool:
	var sources: String = ""
	for path: String in SOURCE_FILES:
		sources += FileAccess.get_file_as_string(path)
	var ok: bool = true
	for pc_text: String in TouchTexts.TEXTS:
		# スクリプトの中では、改行は「\n」と書いてある。
		if not sources.contains(pc_text.replace("\n", "\\n")):
			print("  表: 「%s」が見つからない" % pc_text)
			ok = false
	return ok


func _hint_texts() -> Array[String]:
	var texts: Array[String] = []
	for path: String in HINT_PATHS:
		texts.append((_title.get_node(path) as Label).text)
	return texts


## タッチ（画面をさわった）か PC（マウスを使った）かにして、切りかえが画面に当たるのを待つ。
func _set_touch(touch: bool) -> void:
	TouchControls.active = touch
	await _frames(3)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().process_frame


func _result(ok: bool, label: String) -> Check:
	if not ok:
		print("  %s: NG" % label)
	return Check.OK if ok else Check.NG
