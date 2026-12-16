class_name StageMakerFiles
extends RefCounted
## ステージメイクの編集画面（StageMaker）の、「メニュー」のファイルの操作。保存・読み込み・書き出し・
## 友達のファイルの読み込み・本編の面を借りる、を受け持つ。
## ファイルを選ぶ窓や、書く・読むことそのものは StageMakerFileMenu がする。ここは、始める前の確かめ（保存できる形か・
## 保存していない変更があるか）と、終わったあとの知らせ・編集画面への反映をつなぐ。

var _maker: StageMaker = null
var _file_menu: StageMakerFileMenu = null
var _enemy_menu: StageMakerEnemyMenu = null
var _hint: StageMakerHint = null


func _init(maker: StageMaker, file_menu: StageMakerFileMenu, enemy_menu: StageMakerEnemyMenu,
		hint: StageMakerHint) -> void:
	_maker = maker
	_file_menu = file_menu
	_enemy_menu = enemy_menu
	_hint = hint
	_file_menu.item_chosen.connect(_on_item_chosen)
	_file_menu.saved.connect(_on_saved)
	_file_menu.loaded.connect(_on_loaded)
	_file_menu.exported.connect(_on_exported)
	_file_menu.imported.connect(_on_imported)
	_file_menu.borrowed.connect(_on_borrowed)
	_file_menu.failed.connect(_hint.show_problem)


## いまのステージを保存する（はじめては名前を聞く）。保存できないときは、理由を下の行に出す。
func save() -> void:
	var problem: String = StageEditProblem.for_save(_maker.data)
	if not problem.is_empty():
		_hint.show_problem(problem)
		return
	_enemy_menu.close()
	_file_menu.save(_maker.data)


## 保存したステージの一覧を出す（保存していない変更があれば、先に確かめる）。
func load_saved() -> void:
	_enemy_menu.close()
	_file_menu.ask_load(_maker.is_changed())


## いまのステージを、友達に渡すファイルとして PC の好きな場所に書き出す。書き出せないときは、理由を下の行に出す。
func export_file() -> void:
	var problem: String = StageEditProblem.for_export(
			_maker.data, not _file_menu.current_path.is_empty(), _maker.is_changed())
	if not problem.is_empty():
		_hint.show_problem(problem)
		return
	_enemy_menu.close()
	_file_menu.ask_export(_maker.data)


## 友達からもらったファイルを選んで読み込む（保存していない変更があれば、先に確かめる）。
func import_file() -> void:
	_enemy_menu.close()
	_file_menu.ask_import(_maker.is_changed())


## 本編の面の一覧を出す（着いたことのある面まで。保存していない変更があれば、先に確かめる）。
func borrow() -> void:
	_enemy_menu.close()
	_file_menu.ask_borrow(_maker.is_changed(), _maker.last_borrowable_stage())


func _on_item_chosen(item: StageMakerFileMenu.Item) -> void:
	match item:
		StageMakerFileMenu.Item.PLAY_COOP:
			_maker.start_coop_play()
		StageMakerFileMenu.Item.SAVE:
			save()
		StageMakerFileMenu.Item.LOAD:
			load_saved()
		StageMakerFileMenu.Item.EXPORT:
			export_file()
		StageMakerFileMenu.Item.IMPORT:
			import_file()
		StageMakerFileMenu.Item.BORROW:
			borrow()
		StageMakerFileMenu.Item.BACK:
			_maker.ask_back()


func _on_saved(stage_name: String) -> void:
	_maker.mark_saved()
	_hint.show_note("保存しました: %s" % stage_name)


func _on_loaded(loaded_data: StageData, stage_name: String) -> void:
	_maker.open_stage(loaded_data, "読み込みました: %s" % stage_name)


func _on_exported(file_name: String) -> void:
	_hint.show_note("書き出しました: %s" % file_name)


func _on_imported(loaded_data: StageData, stage_name: String) -> void:
	_maker.open_stage(loaded_data, "ファイルを読み込みました: %s（保存したステージに入れました）" % stage_name)


## 借りた本編の面の写しを、編集画面に出す。まだどこにも保存していないので「保存していない変更あり」にする
## （そのままもどろうとしたら確かめる。保存すると名前を聞いて、新しいファイルにする）。
func _on_borrowed(borrowed_data: StageData, stage_name: String) -> void:
	_maker.open_stage(borrowed_data,
			"「%s」を開きました。保存すると、自分のステージになります（元の面は変わりません）" % stage_name, true)
