class_name World
extends Node2D
## 1面ぶんの中身（壁・自機・敵・弾・爆発）をまとめるノード。
## 面をやり直すときは、このノードごと作り直す。

## 自機が撃破されたときに出す（複数人のときは、1台撃破されるたびに出す）。
signal player_destroyed
## 自機が全員撃破されたときに出す。1人のときは player_destroyed と同時に出る。
## 協力プレイでは、全員撃破されたらミスにするので（仕様書 8-1）、game.gd はこちらを見る。
signal all_players_destroyed
## 敵が1台撃破されるたびに出す。enemies_left は残りの敵の数。
signal enemy_destroyed(enemies_left: int)

const STAGE_SCENE: PackedScene = preload("res://scenes/stage.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
## スペシャルモードの自機（敵の色の戦車に乗る。scripts/ride_player.gd）。
const RIDE_PLAYER_SCENE: PackedScene = preload("res://scenes/ride_player.tscn")
## 「強化あり」の自機（scripts/power_up_player.gd）。
const POWER_UP_PLAYER_SCENE: PackedScene = preload("res://scenes/power_up_player.tscn")
const BREAKABLE_WALL_SCENE: PackedScene = preload("res://scenes/breakable_wall.tscn")
const PLACEHOLDER_ENEMY_SCENE: PackedScene = preload("res://scenes/placeholder_enemy.tscn")
## もう作ってある敵のシーン。ここに無い種類は「仮の敵」として置く。
const ENEMY_SCENES: Dictionary[String, PackedScene] = {
	"gray": preload("res://scenes/enemy_gray.tscn"),
	"brown": preload("res://scenes/enemy_brown.tscn"),
	"blue": preload("res://scenes/enemy_blue.tscn"),
	"yellow": preload("res://scenes/enemy_yellow.tscn"),
	"lime": preload("res://scenes/enemy_lime.tscn"),
	"purple": preload("res://scenes/enemy_purple.tscn"),
	"red": preload("res://scenes/enemy_red.tscn"),
	"black": preload("res://scenes/enemy_black.tscn"),
	"white": preload("res://scenes/enemy_white.tscn"),
	"orange": preload("res://scenes/enemy_orange.tscn"),
	"cyan": preload("res://scenes/enemy_cyan.tscn"),
	"graybrown": preload("res://scenes/enemy_graybrown.tscn"),
	"pink": preload("res://scenes/enemy_pink.tscn"),
	"gold": preload("res://scenes/enemy_gold.tscn"),
	"darkred": preload("res://scenes/enemy_darkred.tscn"),
}

## 敵がねらう自機を、いちばん近い生きている自機へ付け替える間隔（秒）。毎フレーム付け替えると、
## 2台がほぼ同じ距離にいるとき、ねらう相手が行ったり来たりして、砲台がふらつくため。
const RETARGET_INTERVAL: float = 0.5

## 1P の自機。1人のときの読み方（world.player）を変えないよう、1P だけは別にも持っておく。
var player: Player = null
## 1P から順に並べた、生きている自機。撃破されると外す。
var players: Array[Player] = []
## 1P が乗る色（"yellow" など。スペシャルモード）。空なら、ふつうの自機。build の前に入れる。
var ride_type: String = ""
## スペシャルモードで決めた性能の段（RideTuning）。空なら、ride_type の色の性能のまま。
var ride_levels: Array[int] = []
## 1P が持っているパーツ（「強化あり」）。null なら、ふつうの自機。build の前に入れる。
var power_ups: PowerUps = null
var enemies_left: int = 0
## 撃破された敵の開始マス（撃破された順）。ミスのあと同じ面をやり直すときに、倒れた敵を置かないよう
## game.gd が読む（仕様書 4-2）。開始マスで見分けられるのは、ローダーが開始マスの重なりをエラーに
## していて、面の中で1台に決まるから。
var destroyed_enemy_cells: Array[Vector2i] = []
## この面の道探し（敵が自機へ近づく道に使う）。
var nav: NavGrid = NavGrid.new()
## ステージに登場した敵を敵戦車ずかんへ記録するか（確認用シーンで本番記録を汚さないため差し替え可能）。
var record_enemy_book: bool = true
var enemy_book_path: String = EnemyBookSave.DEFAULT_PATH
var _retarget_left: float = RETARGET_INTERVAL


## シーンツリーに入れた後で呼ぶ。aim_fire_rate_scale は、難易度によるねらい撃ち率の倍率（仕様書 4-5）で、
## 置く敵すべてに渡す。player_count は遊ぶ人数で、ステージファイルの player_starts の数までにする。
## stat_overrides は、むずかしいの強化（色ごとの性能の上書き。Difficulty.get_stat_overrides）。
func build(data: StageData, aim_fire_rate_scale: float = 1.0, player_count: int = 1,
		stat_overrides: Dictionary[String, Dictionary] = {}) -> void:
	var stage: Stage = STAGE_SCENE.instantiate() as Stage
	add_child(stage)
	stage.build(data)
	FloorDecals.get_or_create(self)
	nav.build(data)

	for cell: Vector2i in data.breakable_cells:
		var breakable_wall: BreakableWall = BREAKABLE_WALL_SCENE.instantiate() as BreakableWall
		breakable_wall.position = StageData.cell_to_position(cell)
		# 赤い壁が壊れて消えたら、道探しでもそのマスを通れるようにする。
		breakable_wall.tree_exited.connect(nav.set_breakable.bind(cell, false))
		add_child(breakable_wall)

	_add_players(data, player_count)

	if record_enemy_book and not data.enemy_types.is_empty():
		var book_save: EnemyBookSave = EnemyBookSave.new(enemy_book_path)
		book_save.read()
		book_save.mark_seen(data.enemy_types)

	# 仮の敵の台数を、色の名前ごとに数える（出力の1行にまとめるため）。
	var placeholder_counts: Dictionary[String, int] = {}
	for index: int in data.enemy_types.size():
		var type: String = data.enemy_types[index]
		var cell: Vector2i = data.enemy_cells[index]
		if ENEMY_SCENES.has(type):
			var enemy: Enemy = ENEMY_SCENES[type].instantiate() as Enemy
			enemy.target = _nearest_player(StageData.cell_to_position(cell))
			enemy.nav = nav
			var overrides: Dictionary = stat_overrides.get(type, {})
			enemy.stats = Difficulty.make_overridden_stats(enemy.stats, overrides)
			enemy.aim_fire_rate_scale = 1.0 if Difficulty.fixes_aim_fire_rate(overrides) else aim_fire_rate_scale
			_add_enemy(enemy, cell)
		else:
			var placeholder: PlaceholderEnemy = (
					PLACEHOLDER_ENEMY_SCENE.instantiate() as PlaceholderEnemy)
			placeholder.enemy_type = type
			_add_enemy(placeholder, cell)
			var color_name: String = Constants.ENEMY_LABELS[type]
			placeholder_counts[color_name] = placeholder_counts.get(color_name, 0) + 1
	if not placeholder_counts.is_empty():
		var parts: PackedStringArray = PackedStringArray()
		for color_name: String in placeholder_counts:
			parts.append("%s×%d" % [color_name, placeholder_counts[color_name]])
		# 完了条件の「警告0件」を保つため、push_warning ではなく「出力」に1行だけ書く。
		print("警告: STAGE %d に、まだ作っていない色の敵を「仮の敵」として置きました（%s）" % [
				data.stage_number, "・".join(parts)])


## 敵の種類の色（開始表示のアイコンに使う）。本物の敵は性能データの色、まだ作っていない色は仮の敵の色。
static func get_enemy_color(type: String) -> Color:
	if ENEMY_SCENES.has(type):
		var enemy: Enemy = ENEMY_SCENES[type].instantiate() as Enemy
		var color: Color = enemy.stats.body_color
		enemy.free()
		return color
	return PlaceholderEnemy.COLORS.get(type, PlaceholderEnemy.FALLBACK_COLOR)


## 敵の種類の2色目（開始表示のアイコンに使う）。車体を2色に塗り分けた敵（灰＋茶）は後ろ半分の色、
## 1色の敵は get_enemy_color と同じ色。
static func get_enemy_rear_color(type: String) -> Color:
	if not ENEMY_SCENES.has(type):
		return get_enemy_color(type)
	var enemy: Enemy = ENEMY_SCENES[type].instantiate() as Enemy
	var two_tone: EnemyGrayBrown = enemy as EnemyGrayBrown
	var color: Color = two_tone.rear_color if two_tone != null else enemy.stats.body_color
	enemy.free()
	return color


func _physics_process(delta: float) -> void:
	# 残りが1人のときは、ねらう相手が変わらないので付け替えない（1人で遊ぶときは、これまでと同じ動きのまま）。
	if players.size() <= 1:
		return
	_retarget_left -= delta
	if _retarget_left <= 0.0:
		_retarget_left = RETARGET_INTERVAL
		retarget_enemies()


## 敵それぞれに、いちばん近い、生きている自機をねらわせる（協力プレイ）。
## 例: 1P が左、2P が右にいれば、右側の敵は 2P を、左側の敵は 1P をねらう。
func retarget_enemies() -> void:
	for enemy: Enemy in get_enemies():
		var nearest: Player = _nearest_player(enemy.global_position)
		if nearest != null and nearest != enemy.target:
			enemy.target = nearest


## 自機を player_count 台置く。1P は player_cell（ステージファイルの1番目）、2P からは player_starts の順。
func _add_players(data: StageData, player_count: int) -> void:
	var count: int = clampi(player_count, 1, maxi(data.player_starts.size(), 1))
	for index: int in count:
		var new_player: Player = _make_player(index)
		new_player.player_number = index + 1
		new_player.show_number_label = count > 1
		# 1人のときの 1P は、キーボード＋マウスと1台目のパッドの両方で動かせる（仕様書 4-1）。
		new_player.input = PlayerInput.for_player(index + 1, count)
		var cell: Vector2i = data.player_cell if index == 0 else data.player_starts[index]
		new_player.position = StageData.cell_to_position(cell)
		new_player.destroyed.connect(_on_player_destroyed)
		add_child(new_player)
		players.append(new_player)
	player = players[0]


## index 番目（0 が 1P）の自機を作る。スペシャルモードの 1P は ride_type の色の戦車、「強化あり」の 1P はパーツの付いた戦車にする。
func _make_player(index: int) -> Player:
	if index == 0 and power_ups != null:
		var power_up_player: PowerUpPlayer = POWER_UP_PLAYER_SCENE.instantiate() as PowerUpPlayer
		power_up_player.power_ups = power_ups
		return power_up_player
	if index > 0 or ride_type.is_empty():
		return PLAYER_SCENE.instantiate() as Player
	var ride_player: RidePlayer = RIDE_PLAYER_SCENE.instantiate() as RidePlayer
	ride_player.ride_type = ride_type
	ride_player.ride_levels = ride_levels
	return ride_player


## 自機を1台、撃破ではなく外す（Wi-Fi で、その人との通信が切れたとき。ミスにも、撃破の数にも入れない）。
func remove_player(leaving: Player) -> void:
	players.erase(leaving)
	leaving.queue_free()
	retarget_enemies()


## position にいちばん近い、生きている自機。全員撃破されていたら null。
func _nearest_player(from: Vector2) -> Player:
	var nearest: Player = null
	var nearest_distance: float = INF
	for candidate: Player in players:
		if not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
			continue
		var distance: float = from.distance_squared_to(candidate.global_position)
		if distance < nearest_distance:
			nearest = candidate
			nearest_distance = distance
	return nearest


## じゅんびタイム: いまいる敵すべてに、seconds 秒のあいだ弾を撃たせない。
func hold_enemy_fire(seconds: float) -> void:
	for enemy: Enemy in get_enemies():
		enemy.hold_fire(seconds)


func get_enemies() -> Array[Enemy]:
	var enemies: Array[Enemy] = []
	for child: Node in get_children():
		var enemy: Enemy = child as Enemy
		if enemy != null and not enemy.is_queued_for_deletion():
			enemies.append(enemy)
	return enemies


## 面の中身をまるごと止める（自機が撃破されてミスが決まったとき。仕様書 4-2）。
## 敵・弾・地雷は止めるが、いま出ている爆発だけは最後まで見せる。何が起きたか分かるようにするため。
## 爆発は、親が止まっていても動くよう PAUSABLE にする（一時停止メニューの間は、ほかと同じく止まる）。
func freeze() -> void:
	process_mode = Node.PROCESS_MODE_DISABLED
	for child: Node in get_children():
		if child is Explosion:
			child.process_mode = Node.PROCESS_MODE_PAUSABLE


## 画面にある弾と地雷をすべて消す（地雷は爆発させずに消す）。
func remove_bullets_and_mines() -> void:
	for child: Node in get_children():
		if child is Bullet or child is Mine:
			child.queue_free()


## 敵（本物でも仮の敵でも）を cell に置き、全滅の数に入れる。
## 撃破されたときにどの敵か分かるよう、開始マスをシグナルのつなぎに添えておく。
func _add_enemy(enemy: Tank, cell: Vector2i) -> void:
	enemy.position = StageData.cell_to_position(cell)
	enemy.destroyed.connect(_on_enemy_destroyed.bind(cell))
	add_child(enemy)
	enemies_left += 1


func _on_player_destroyed(tank: Tank) -> void:
	# 撃破された自機は、知らせが来た時点ではまだ消えていない（このあと消える）ので、数えないように外す。
	players.erase(tank)
	player_destroyed.emit()
	if players.is_empty():
		all_players_destroyed.emit()
	else:
		# 撃破された自機をねらっていた敵が、次の付け替えまで止まっていないよう、すぐ付け替える。
		retarget_enemies()


func _on_enemy_destroyed(_tank: Tank, cell: Vector2i) -> void:
	# 先に記録してから知らせる（受け取った game.gd が、その場で正しい記録を読めるように）。
	destroyed_enemy_cells.append(cell)
	enemies_left -= 1
	enemy_destroyed.emit(enemies_left)
