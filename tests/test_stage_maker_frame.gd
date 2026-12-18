extends Control
## ステージメイクの「面の外」と「敵の小さな一覧」の見た目の確認用。次のことを自動で調べて OK / NG を出す:
## ・床のはみ出し: 床の画像を並べる範囲が、どれも面の中に収まり、面をすきまなく1回ずつおおう
##   （ステージメイクでは面を縮めて置くので、はみ出すと面の外に床の木目が見えていた）
## ・一覧の地: 「敵」で開く一覧の地が、ほぼ不透明の暗い色（後ろの壁や床とまぎれない）
## ・名前の位置: 一覧の色のボタンの名前が、戦車の絵の下の真ん中に出る（絵と重ならない）
## ・列のそろい: 一覧の色のボタンが全部同じ大きさで、はみ出して切れている名前がない
## ・1行メモ: 全部の色に特徴の文があり、どの色でもメモの欄に1行で収まる
## ・長い名前: どの色を選んでも、下の段の説明が最後まで読め、左の欄の幅が変わらない（欄が広がるとステージにかかる）
## 調べ終わると、そのまま手でさわれる（E で一覧を開いて見られる）。

enum Check { WAITING, OK, NG }

const STAGE_MAKER_SCENE: PackedScene = preload("res://scenes/ui/stage_maker.tscn")
const TEST_SAVE_PATH: String = "user://test_stage_maker_frame_save.cfg"
## 床の画像の大きさとずらし（本物と同じ 512px と、ありそうなずらし）。
const TEXTURE_SIZE: Vector2 = Vector2(512.0, 512.0)
const OFFSETS: Array[Vector2] = [Vector2.ZERO, Vector2(96.0, 224.0), Vector2(480.0, 32.0)]
## 一覧の地が「ほぼ不透明」とみなす濃さ。
const MIN_PANEL_ALPHA: float = 0.9
const FONT_SIZE: int = 13
const TEXT_MARGIN: float = 8.0
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.75)
const CHECK_NAMES: Array[String] = ["床のはみ出し", "一覧の地", "名前の位置", "列のそろい", "1行メモ", "長い名前"]
const CHECK_TEXT: Array[String] = ["確認中", "OK", "NG"]

var _maker: StageMaker = null
var _panel: ColorRect = null
var _label: Label = null
var _checks: Array[Check] = []
var _notes: Array[String] = []


func _ready() -> void:
	_maker = STAGE_MAKER_SCENE.instantiate() as StageMaker
	_maker.title_scene_path = ""
	_maker.save_path = TEST_SAVE_PATH
	add_child(_maker)
	_make_panel()
	for index: int in CHECK_NAMES.size():
		_checks.append(Check.WAITING)
		_notes.append("-")
	_update_label()
	await get_tree().process_frame
	_set_check(0, _check_floor())
	var menu: StageMakerEnemyMenu = _maker.get_node("%EnemyMenu") as StageMakerEnemyMenu
	_set_check(1, _check_panel(menu))
	_set_check(2, _check_names(menu))
	# 一覧の中の部品の大きさは、開いて 1 フレームたつと決まる。
	menu.open()
	await get_tree().process_frame
	_set_check(3, _check_columns(menu))
	_set_check(4, _check_notes(menu))
	menu.close()
	_set_check(5, await _check_long_names())
	var parts: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		parts.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	print("面の外と一覧の見た目の確認: " + " / ".join(parts))


func _check_floor() -> bool:
	var stage_rect: Rect2 = Rect2(Vector2.ZERO,
			Vector2(Constants.STAGE_COLS, Constants.STAGE_ROWS) * float(Constants.TILE_SIZE))
	var all_inside: bool = true
	var all_cover: bool = true
	for offset: Vector2 in OFFSETS:
		var area: float = 0.0
		for region: Array in FloorPainter.texture_regions(TEXTURE_SIZE, offset):
			var target: Rect2 = region[0]
			var source: Rect2 = region[1]
			area += target.get_area()
			if not stage_rect.encloses(target) or not Rect2(Vector2.ZERO, TEXTURE_SIZE).encloses(source) \
					or source.size != target.size:
				all_inside = false
		if not is_equal_approx(area, stage_rect.get_area()):
			all_cover = false
	_notes[0] = "ずらし %d 通り: 面の中に収まる %s、すきまも重なりもなくおおう %s" % [
			OFFSETS.size(), _yes(all_inside), _yes(all_cover)]
	return all_inside and all_cover


func _check_panel(menu: StageMakerEnemyMenu) -> bool:
	var panel: PanelContainer = menu.find_child("EnemyPanel", true, false) as PanelContainer
	var box: StyleBoxFlat = panel.get_theme_stylebox(&"panel") as StyleBoxFlat if panel != null else null
	var alpha: float = box.bg_color.a if box != null else 0.0
	_notes[1] = "地の濃さ %.2f（%.2f 以上なら OK）" % [alpha, MIN_PANEL_ALPHA]
	return alpha >= MIN_PANEL_ALPHA


func _check_names(menu: StageMakerEnemyMenu) -> bool:
	var ok: int = 0
	var count: int = 0
	var icon_end: float = StageMakerEnemyMenu.ICON_TOP + StageMakerEnemyMenu.ICON_SIZE.y
	for type: String in Constants.ENEMY_LABELS:
		var item: Button = menu.find_child("EnemyButton_%s" % type, true, false) as Button
		if item == null:
			continue
		count += 1
		var box: StyleBox = item.get_theme_stylebox(&"normal")
		if item.alignment == HORIZONTAL_ALIGNMENT_CENTER and box.content_margin_top >= icon_end:
			ok += 1
	_notes[2] = "%d 色のうち %d 色が、絵の下（%.0f px より下）の真ん中" % [count, ok, icon_end]
	return count == Constants.ENEMY_LABELS.size() and ok == count


func _check_columns(menu: StageMakerEnemyMenu) -> bool:
	var same: int = 0
	var fit: int = 0
	for type: String in Constants.ENEMY_LABELS:
		var item: Button = menu.find_child("EnemyButton_%s" % type, true, false) as Button
		if item.size.is_equal_approx(StageMakerEnemyMenu.ITEM_SIZE):
			same += 1
		var box: StyleBox = item.get_theme_stylebox(&"normal")
		if _text_width(item, item.text) <= item.size.x - box.content_margin_left - box.content_margin_right:
			fit += 1
	_notes[3] = "同じ大きさ %d 色・名前が収まる %d 色" % [same, fit]
	return same == Constants.ENEMY_LABELS.size() and fit == same


func _check_notes(menu: StageMakerEnemyMenu) -> bool:
	var notes: Dictionary[String, String] = StageMakerEnemyMenu.EnemyNote.NOTES
	var name_label: Label = menu.find_child("NoteName", true, false) as Label
	var room: float = (name_label.get_parent() as Control).size.x
	var widest: float = 0.0
	var count: int = 0
	for type: String in Constants.ENEMY_LABELS:
		if notes.get(type, "").split(StageMakerEnemyMenu.EnemyNote.ARROW).size() != 2:
			continue
		count += 1
		widest = maxf(widest, _text_width(name_label, StageMakerEnemyMenu.EnemyNote.name_text(type) + notes[type]))
	_notes[4] = "%d 色に特徴と置き方がある・いちばん長い行 %.0f px（欄の中 %.0f px）" % [count, widest, room]
	return count == Constants.ENEMY_LABELS.size() and widest <= room


func _check_long_names() -> bool:
	var hint: Label = _maker.get_node("%HintLabel") as Label
	var side: StageMakerSidePanel = _maker.get_node("%Side") as StageMakerSidePanel
	side.show_enemy_name(Constants.ENEMY_ORDER[0])
	await get_tree().process_frame
	var side_width: float = side.size.x
	var cut: int = 0
	var wider: int = 0
	var widest: float = 0.0
	for type: String in Constants.ENEMY_LABELS:
		var width: float = _text_width(hint, StageMaker.GUIDE_TEXT % ("%sの敵" % Constants.ENEMY_LABELS[type]))
		widest = maxf(widest, width)
		if width > hint.size.x:
			cut += 1
		side.show_enemy_name(type)
		await get_tree().process_frame
		if not is_equal_approx(side.size.x, side_width):
			wider += 1
	side.show_enemy_name(Constants.ENEMY_ORDER[0])
	_notes[5] = "説明が切れる色 %d（いちばん長い行 %.0f px・欄 %.0f px）・欄が広がる色 %d" % [
			cut, widest, hint.size.x, wider]
	return cut == 0 and wider == 0


## control に出すときの、text の1行の幅（px）。
static func _text_width(control: Control, text: String) -> float:
	return control.get_theme_font(&"font").get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
			control.get_theme_font_size(&"font_size")).x


static func _yes(value: bool) -> String:
	return "はい" if value else "いいえ"


func _set_check(index: int, ok: bool) -> void:
	_checks[index] = Check.OK if ok else Check.NG
	_update_label()


func _make_panel() -> void:
	_panel = ColorRect.new()
	_panel.color = PANEL_COLOR
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_label = Label.new()
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_size_override("font_size", FONT_SIZE)
	_panel.add_child(_label)


func _update_label() -> void:
	var lines: PackedStringArray = PackedStringArray()
	for index: int in CHECK_NAMES.size():
		lines.append("%s %s（%s）" % [CHECK_NAMES[index], CHECK_TEXT[_checks[index]], _notes[index]])
	_label.text = "\n".join(lines)
	_label.reset_size()
	_panel.size = _label.get_minimum_size() + Vector2(TEXT_MARGIN * 2.0, 4.0)
