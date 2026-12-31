extends Control
## 「強化あり」で遊ぶ画面の確認用（仕様書 4-8）。面の敵を自動で倒して進み、次のことを調べて OK / NG を出す:
## ・5面: クリアするとカードが3枚出る。残機は 3 → 4。選ぶと6面へ進み、パーツが自機の性能に入る
## ・ミス: ミスしてやり直しても、パーツが残る
## ・30面: 残機のカードも出て、選ぶと残機が2増える
## ・ふつうの面: 5の倍数でない面では、カードが出ずに次の面へ進む
## ・残機の数え方: 残機8では +1 のカード、9ではカードなし
## ・ロード: 着いた面から、同じパーツと残機3で始まる。選ぶ前にやめたら、選ぶ画面から同じ候補で始まる
## ・前のつづき: あとから始めたゲームが途中で終わっても、先まで着いた記録は消えない
## ・本編のセーブ: 強化ありで遊んでも変わらない

const GAME_SCENE: PackedScene = preload("res://scenes/power_up_game.tscn")
const TEST_SAVE_PATH: String = "user://test_power_up_game_save.cfg"
const TEST_RECORD_PATH: String = "user://test_power_up_game_records.cfg"
const AUTO_TIME_SCALE: float = 4.0
const WAIT_TIMEOUT: float = 15.0

var _game: PowerUpGame = null
var _select: PowerUpSelect = null
var _results: PackedStringArray = PackedStringArray()
var _failed: bool = false


func _ready() -> void:
	Engine.time_scale = AUTO_TIME_SCALE
	_clean_up()
	await _check_first_choice()
	await _check_load()
	await _check_late_choice()
	_check_lives()
	_check("本編のセーブ", not FileAccess.file_exists(TEST_SAVE_PATH) and not FileAccess.file_exists(TEST_RECORD_PATH))
	_clean_up()
	print("強化ありで遊ぶ画面の確認: " + " / ".join(_results))
	print("結果: " + ("NG" if _failed else "全部 OK"))


func _exit_tree() -> void:
	Engine.time_scale = 1.0
	GameStart.mode = GameStart.Mode.TRIAL
	GameStart.stage_number = GameStart.FIRST_STAGE
	GameStart.continues_power_ups = false


func _check_first_choice() -> void:
	await _start_at(4)
	_defeat_all()
	var skipped: bool = await _wait_for(_is_playing.bind(5))
	_check("ふつうの面", skipped and not _select.visible)
	_defeat_all()
	var opened: bool = await _wait_for(func() -> bool: return _select.visible)
	_check("5面", opened and _select.cards().size() == 3 and _game._lives.count == 4)
	await _choose(0)
	var next: bool = await _wait_for(_is_playing.bind(6))
	var id: StringName = _game.power_ups.levels.keys()[0] if not _game.power_ups.levels.is_empty() else &""
	_check("パーツ", next and id != &"" and _has_part_stats())
	_game._world.player.take_hit()
	await _wait_for(func() -> bool: return _game._phase == PowerUpGame.Phase.MISSED)
	var retried: bool = await _wait_for(_is_playing.bind(6))
	_check("ミス", retried and _game._lives.count == 3 and _has_part_stats())
	_end()


func _check_load() -> void:
	# _check_first_choice で、6面に着いたところまで残っている。
	var slot: PowerUpSave.Slot = PowerUpSave.new(TEST_SAVE_PATH).read(Difficulty.Level.NORMAL)
	var saved: bool = slot.stage == 6 and not slot.choosing and slot.levels.size() == 1
	GameStart.continues_power_ups = true
	await _start_at(6)
	var loaded: bool = _game._lives.count == 3 and _has_part_stats() and _game.power_ups.levels == slot.levels
	_end()
	# 10面のカードを選ぶ前にやめたところ。
	slot.stage = 11
	slot.choosing = true
	slot.extras.assign([PowerUps.GHOST_EYE, PowerUps.REVENGE_TIME])
	PowerUpSave.new(TEST_SAVE_PATH).record(Difficulty.Level.NORMAL, slot)
	var seen: Array = []
	for attempt: int in 2:
		_open_game(11)
		await _wait_for(func() -> bool: return _select.visible)
		seen.append(_select.cards().map(func(card: PowerUpCard) -> StringName: return card.id))
		if attempt == 0:
			_end()
	await _choose(1)
	var resumed: bool = await _wait_for(_is_playing.bind(11))
	slot = PowerUpSave.new(TEST_SAVE_PATH).read(Difficulty.Level.NORMAL)
	# おまけも残り、白とじゅんびタイムに効く。
	var plain_seconds: float = _game._prepare_seconds()
	_game._is_retry = true
	saved = saved and slot.extras.size() == 2 and is_equal_approx(_game._prepare_seconds(), plain_seconds + 1.0)
	saved = saved and is_equal_approx(_game._stat_overrides()["white"][&"ghost_hide_delay"], 5.0)
	_check("ロード", saved and loaded and resumed and seen[0] == seen[1] and not slot.choosing)
	_end()
	GameStart.continues_power_ups = false
	var other: PowerUpSave.Slot = PowerUpSave.Slot.new()
	other.stage = 3
	other.run_seed = slot.run_seed + 1
	PowerUpSave.new(TEST_SAVE_PATH).record(Difficulty.Level.NORMAL, other)
	_check("前のつづき", PowerUpSave.new(TEST_SAVE_PATH).read(Difficulty.Level.NORMAL).stage == 11
			and LoadRows.power_up_rows(TEST_SAVE_PATH, 50)[0].text == "本編・ふつう（強化あり）　STAGE 11 から")


func _check_late_choice() -> void:
	await _start_at(30)
	_defeat_all()
	var opened: bool = await _wait_for(func() -> bool: return _select.visible)
	var four: bool = _select.cards().size() == 4 and _game._lives.count == 3
	await _choose(3)
	var next: bool = await _wait_for(_is_playing.bind(31))
	_check("30面", opened and four and next and _game._lives.count == 5 and _game.power_ups.levels.is_empty())
	_end()


func _check_lives() -> void:
	var lives: PowerUpLives = PowerUpLives.new()
	lives.count = 8
	var one: bool = lives.card_count(30) == 1 and lives.add_clear(30) == 0
	lives.count = 9
	_check("残機の数え方", one and lives.card_count(45) == 0 and lives.add_clear(25) == 0 and lives.card_count(25) == 0)


## いまの自機が、持っているパーツのとおりか（パーツごとの効き目は、test_power_up_parts で調べる）。
func _has_part_stats() -> bool:
	var player: PowerUpPlayer = _game._world.player as PowerUpPlayer
	return player != null and not player.power_ups.levels.is_empty() and player.power_ups.levels == _game.power_ups.levels


func _start_at(stage: int) -> void:
	_open_game(stage)
	await _wait_for(_is_playing.bind(stage))


func _open_game(stage: int) -> void:
	GameStart.course = RunRecord.Course.MAIN
	GameStart.mode = GameStart.Mode.POWER_UP
	GameStart.stage_number = stage
	GameStart.player_count = GameStart.MIN_PLAYERS
	GameStart.difficulty = Difficulty.Level.NORMAL
	_game = GAME_SCENE.instantiate() as PowerUpGame
	_game.save_path = TEST_SAVE_PATH
	_game.record_path = TEST_RECORD_PATH
	add_child(_game)
	_select = _game._select


func _end() -> void:
	remove_child(_game)
	_game.queue_free()


func _defeat_all() -> void:
	for enemy: Enemy in _game._world.get_enemies():
		enemy.take_hit()


func _choose(index: int) -> void:
	await get_tree().create_timer(PowerUpSelect.LOCK_SECONDS + 0.2).timeout
	_select.cards()[index].pressed.emit()


func _is_playing(stage: int) -> bool:
	return _game._phase == PowerUpGame.Phase.PLAYING and _game._stage_number == stage


func _wait_for(condition: Callable) -> bool:
	var waited: float = 0.0
	while not (condition.call() as bool):
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
		if waited > WAIT_TIMEOUT:
			return false
	return true


func _check(check_name: String, ok: bool) -> void:
	_results.append("%s %s" % [check_name, "OK" if ok else "NG"])
	_failed = _failed or not ok


func _clean_up() -> void:
	for path: String in [TEST_SAVE_PATH, TEST_RECORD_PATH, PowerUpSave.path_for(TEST_SAVE_PATH)]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
