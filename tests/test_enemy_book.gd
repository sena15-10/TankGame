extends Control
## 敵戦車ずかん（ステップ1）の単体確認用シーン。
## ・マテリアル風の本アイコンボタン（EnemyBookButton）にマウスを乗せると「図鑑」と表示される
## ・押すと敵戦車ずかん（EnemyBook）が開き、15色の解放状態・説明文・攻略ヒント・BGM試聴を確認できる

const TEST_SAVE_PATH: String = "user://test_enemy_book.cfg"
const SAMPLE_TYPES: Array[String] = ["gray", "brown", "yellow", "pink", "gold", "darkred"]

var _book: EnemyBook = null
var _status_label: Label = null


func _ready() -> void:
	UiSound.install(get_tree())
	var bg: ColorRect = ColorRect.new()
	bg.color = Color(0.14, 0.16, 0.18)
	bg.size = EnemyBook.SCREEN_SIZE
	add_child(bg)
	var title: Label = Label.new()
	title.text = "敵戦車ずかん 確認用シーン（ステップ1）"
	title.position = Vector2(36.0, 28.0)
	title.add_theme_font_size_override(&"font_size", 26)
	add_child(title)
	var note: Label = Label.new()
	note.text = "下の本アイコンにマウスを乗せると「図鑑」と表示され、クリックで開きます。"
	note.position = Vector2(36.0, 72.0)
	note.add_theme_font_size_override(&"font_size", 18)
	note.add_theme_color_override(&"font_color", Color(0.85, 0.85, 0.82))
	add_child(note)
	var book_button: EnemyBookButton = EnemyBookButton.new()
	book_button.position = Vector2(388.0, 140.0)
	book_button.pressed.connect(_open_book)
	add_child(book_button)
	var controls: HBoxContainer = HBoxContainer.new()
	controls.position = Vector2(36.0, 260.0)
	controls.add_theme_constant_override(&"separation", 12)
	add_child(controls)
	_add_action_button(controls, "6色だけ出会ったことにする", _mark_sample)
	_add_action_button(controls, "全15色を解放する", _mark_all)
	_add_action_button(controls, "記録をリセット（0/15）", _reset_book)
	_status_label = Label.new()
	_status_label.position = Vector2(36.0, 324.0)
	_status_label.add_theme_font_size_override(&"font_size", 18)
	_status_label.add_theme_color_override(&"font_color", Color(1.0, 0.88, 0.45))
	add_child(_status_label)
	_book = EnemyBook.new()
	_book.save_path = TEST_SAVE_PATH
	add_child(_book)
	_mark_sample()


func _add_action_button(parent: HBoxContainer, label_text: String, callback: Callable) -> void:
	var btn: Button = Button.new()
	btn.text = label_text
	btn.custom_minimum_size = Vector2(230.0, 44.0)
	btn.add_theme_font_size_override(&"font_size", 16)
	btn.pressed.connect(callback)
	parent.add_child(btn)


func _open_book() -> void:
	_book.open()


func _mark_sample() -> void:
	var save: EnemyBookSave = EnemyBookSave.new(TEST_SAVE_PATH)
	save.clear_all()
	save.mark_seen(SAMPLE_TYPES)
	_update_status(save)


func _mark_all() -> void:
	var save: EnemyBookSave = EnemyBookSave.new(TEST_SAVE_PATH)
	save.read()
	save.mark_seen(Constants.ENEMY_ORDER)
	_update_status(save)


func _reset_book() -> void:
	var save: EnemyBookSave = EnemyBookSave.new(TEST_SAVE_PATH)
	save.clear_all()
	_update_status(save)


func _update_status(save: EnemyBookSave) -> void:
	_status_label.text = "いまのテスト記録：発見 %d / %d" % [save.seen_count(), Constants.ENEMY_ORDER.size()]
