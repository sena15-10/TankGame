extends Node
## 敵戦車ずかん（ステップ2：タイトル接続＋ステージ登場時の自動解放）の確認用シーン。
## 自動で以下を検証し、コンソールと画面上部に OK / NG を出す。
## 1. World.build() でステージに登場した敵が自動で図鑑に記録される
## 2. タイトル画面に EnemyBookButton が配置され、ホバー時に「図鑑」ラベルが出る
## 3. ボタンを押すと EnemyBook が開き、タイトル BGM が一時停止し、閉じると再開する
## 4. 図鑑内で解放済みの敵は詳細・ヒント・BGM試聴ができ、未遭遇は未解放になる

const TITLE_SCENE: PackedScene = preload("res://scenes/ui/title.tscn")
const TEST_BOOK_PATH: String = "user://test_enemy_book_integration.cfg"
const TEST_SETTINGS_PATH: String = "user://test_enemy_book_settings.cfg"
const TEST_SAVE_PATH: String = "user://test_enemy_book_save.cfg"

var _title: Title = null
var _results: Array[String] = []


func _ready() -> void:
	var save: EnemyBookSave = EnemyBookSave.new(TEST_BOOK_PATH)
	save.clear_all()
	_check_world_auto_unlock()
	_title = TITLE_SCENE.instantiate() as Title
	_title.game_scene_path = ""
	_title.stage_maker_scene_path = ""
	_title.tutorial_scene_path = ""
	_title.settings_path = TEST_SETTINGS_PATH
	_title.save_path = TEST_SAVE_PATH
	_title.stage_sets_folder = "user://test_no_stage_sets"
	_title.stage_set_record_path = "user://test_no_stage_set_records.cfg"
	_title.enemy_book_path = TEST_BOOK_PATH
	add_child(_title)
	await get_tree().process_frame
	_check_title_book_flow()
	var summary: String = "敵戦車ずかん結合確認: " + " / ".join(_results)
	print(summary)
	_show_banner(summary)


func _check_world_auto_unlock() -> void:
	var stage_data: StageData = StageLoader.load_stage(StageLoader.stage_path(1))
	var world: World = World.new()
	world.enemy_book_path = TEST_BOOK_PATH
	add_child(world)
	world.build(stage_data)
	var save: EnemyBookSave = EnemyBookSave.new(TEST_BOOK_PATH)
	save.read()
	var ok: bool = stage_data != null and not stage_data.enemy_types.is_empty()
	if ok:
		for type: String in stage_data.enemy_types:
			if not save.is_seen(type):
				ok = false
	# 1面に出ないダークレッドは未解放のままであること。
	ok = ok and not save.is_seen("darkred")
	world.queue_free()
	_results.append("自動解放 %s" % ("OK" if ok else "NG"))


func _check_title_book_flow() -> void:
	var btn: EnemyBookButton = _title.get_node_or_null("EnemyBookButton") as EnemyBookButton
	var book: EnemyBook = _title.get_node_or_null("EnemyBook") as EnemyBook
	var btn_ok: bool = btn != null and book != null and not book.visible
	_results.append("ボタン配置 %s" % ("OK" if btn_ok else "NG"))
	if not btn_ok:
		return
	btn.grab_focus()
	var hover_ok: bool = btn.is_hover_label_visible()
	_results.append("ホバー表示 %s" % ("OK" if hover_ok else "NG"))
	btn.pressed.emit()
	var opened_ok: bool = book.visible and _title._bgm_player.stream_paused
	_results.append("図鑑開閉・BGM一時停止 %s" % ("OK" if opened_ok else "NG"))
	var preview_btn: Button = book.find_child("BgmPreviewButton", true, false) as Button
	var bgm_ok: bool = false
	if preview_btn != null and not preview_btn.disabled:
		preview_btn.pressed.emit()
		bgm_ok = not book.playing_bgm_type().is_empty()
	book.close()
	var closed_ok: bool = (not book.visible and book.playing_bgm_type().is_empty()
			and not _title._bgm_player.stream_paused)
	_results.append("BGM試聴・終了復帰 %s" % ("OK" if (bgm_ok and closed_ok) else "NG"))


func _show_banner(text: String) -> void:
	var layer: CanvasLayer = CanvasLayer.new()
	add_child(layer)
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.0, 0.0, 0.0, 0.72)
	bg.size = Vector2(EnemyBook.SCREEN_SIZE.x, 36.0)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(bg)
	var lbl: Label = Label.new()
	lbl.text = text
	lbl.position = Vector2(10.0, 6.0)
	lbl.add_theme_font_size_override(&"font_size", 15)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(lbl)
