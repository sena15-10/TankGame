extends Node2D
## 黄の敵の確認用: 7面（灰4台・黄1台）で撃ち合える。R キーでやり直す。
## 始まってすぐ、画面の外に置いた黄の戦車と地雷で、次のことを自動で調べて OK / NG を出す。
## ・黄は巡回しながら地雷を置く
## ・黄は自分の地雷の爆風の範囲に入らない（前に地雷があれば向きを変える）
## ・敵が置いた地雷は、味方の敵が近づいても爆発しない
## ・敵が置いた地雷は、自機が近づくと爆発する
## ・黄は、自機が爆風の届く所にいる地雷を撃って爆発させ、爆風で自機を倒す

enum Check { WAITING, OK, NG }

const STAGE_NUMBER: int = 7
const YELLOW_SCENE: PackedScene = preload("res://scenes/enemy_yellow.tscn")
const GRAY_SCENE: PackedScene = preload("res://scenes/enemy_gray.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
## 画面の外に作る、1マス幅の通路の左端（本編の戦車や弾とぶつからないように離す）。
const LANE_PLACE_ORIGIN: Vector2 = Vector2(400.0, 2000.0)
const LANE_AVOID_ORIGIN: Vector2 = Vector2(400.0, 2200.0)
const LANE_LENGTH_TILES: int = 12
## 通路の左端から、黄を置くマスと、よける確認の地雷を置くマス。
const YELLOW_START_TILES: float = 1.5
const MINE_AHEAD_TILES: float = 6.5
## 地雷の爆発の確認に使う場所と、戦車を地雷からどれだけ離して置くか（反応する距離の中）。
const TRIGGER_ALLY_POSITION: Vector2 = Vector2(400.0, 2400.0)
const TRIGGER_PLAYER_POSITION: Vector2 = Vector2(400.0, 2600.0)
const TRIGGER_OFFSET: Vector2 = Vector2(20.0, 0.0)
## 地雷を撃つ確認に使う場所。黄を左、地雷を右に置き、自機は地雷の少し下（反応する距離の外・爆風の中）。
const SHOT_YELLOW_POSITION: Vector2 = Vector2(400.0, 2900.0)
const SHOT_MINE_OFFSET: Vector2 = Vector2(220.0, 0.0)
const SHOT_PLAYER_OFFSET: Vector2 = Vector2(0.0, 40.0)
## 地雷が時間切れで爆発する（10秒）より十分前に、撃って爆発させていれば OK。
const SHOT_WAIT: float = 5.0
## 待つ時間（秒）。地雷は置いてから ARM_SECONDS たつと反応するので、それより長く待つ。
const PLACE_WAIT: float = 7.0
const AVOID_WAIT: float = 4.0
const TRIGGER_WAIT: float = Mine.ARM_SECONDS + 1.5
const PANEL_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const PANEL_HEIGHT: float = 44.0
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
## Check の順番（確認中・OK・NG）に合わせた、画面用と「出力」用の文字。
const CHECK_BBCODE: Array[String] = [
	"[color=yellow]確認中[/color]", "[color=lime]OK[/color]", "[color=red]NG[/color]",
]
const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]

var _world: World = null
var _label: RichTextLabel = null
var _place_check: Check = Check.WAITING
var _avoid_check: Check = Check.WAITING
var _ally_check: Check = Check.WAITING
var _player_check: Check = Check.WAITING
var _shot_check: Check = Check.WAITING
var _place_yellow: EnemyMineLayer = null
var _placed_mine_ids: Dictionary[int, bool] = {}
var _avoid_yellow: EnemyMineLayer = null
var _avoid_mine: Mine = null
## よける確認で、黄が自分の地雷にいちばん近づいた距離（px）。
var _min_distance: float = INF


func _ready() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	add_child(hud)
	var panel: ColorRect = ColorRect.new()
	panel.color = PANEL_COLOR
	panel.size = Vector2(float(Constants.STAGE_COLS * Constants.TILE_SIZE), PANEL_HEIGHT)
	hud.add_child(panel)
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.position = Vector2(TEXT_MARGIN, 2.0)
	_label.size = panel.size - Vector2(TEXT_MARGIN * 2.0, 2.0)
	_label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	hud.add_child(_label)
	_start_stage()
	_start_place_check()
	_start_avoid_check()
	_start_trigger_checks()
	_start_shot_check()


func _process(_delta: float) -> void:
	if _world == null:
		return
	var player_text: String = "生存" if is_instance_valid(_world.player) else "撃破"
	_label.text = ("黄の確認（STAGE %d）   自機 %s   敵 %d   WASD 移動 ・ 左クリック 発射 ・ 右クリック 地雷 ・ [R] やり直し\n"
			+ "地雷を置く %s   自分の地雷をよける %s（最短 %s px）"
			+ "   敵の地雷は 味方で爆発しない %s ・ 自機で爆発する %s   地雷を撃って倒す %s") % [
			STAGE_NUMBER, player_text, _world.enemies_left,
			CHECK_BBCODE[_place_check], CHECK_BBCODE[_avoid_check], _min_distance_text(),
			CHECK_BBCODE[_ally_check], CHECK_BBCODE[_player_check], CHECK_BBCODE[_shot_check]]


func _physics_process(_delta: float) -> void:
	if _place_check == Check.WAITING and is_instance_valid(_place_yellow):
		for mine: Mine in _find_mines_of(_place_yellow):
			_placed_mine_ids[mine.get_instance_id()] = true
	if (_avoid_check == Check.WAITING and is_instance_valid(_avoid_yellow)
			and is_instance_valid(_avoid_mine)):
		_min_distance = minf(_min_distance,
				_avoid_yellow.global_position.distance_to(_avoid_mine.global_position))


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	if key_event.physical_keycode == KEY_R:
		_start_stage()


func _start_stage() -> void:
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(STAGE_NUMBER))
	if data == null:
		return
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_world = World.new()
	add_child(_world)
	_world.build(data)


## 通路に黄を1台置き、しばらく待って、自分で地雷を置いたかを調べる。
func _start_place_check() -> void:
	var root: Node2D = _make_lane(LANE_PLACE_ORIGIN)
	_place_yellow = YELLOW_SCENE.instantiate() as EnemyMineLayer
	_place_yellow.position = LANE_PLACE_ORIGIN + Vector2(YELLOW_START_TILES * Constants.TILE_SIZE, 0.0)
	root.add_child(_place_yellow)
	await get_tree().create_timer(PLACE_WAIT, true, true).timeout
	_place_check = Check.NG if _placed_mine_ids.is_empty() else Check.OK
	_place_yellow = null
	root.queue_free()
	_print_result_if_done()


## 通路に黄と、その黄が置いたことにした地雷を置く。黄は地雷の手前で向きを変えるはずなので、
## 爆風の半径より近づかなければ OK。
func _start_avoid_check() -> void:
	var root: Node2D = _make_lane(LANE_AVOID_ORIGIN)
	_avoid_yellow = YELLOW_SCENE.instantiate() as EnemyMineLayer
	# この確認では、黄が新しく地雷を置かないようにする（置いた瞬間は距離が 0 になるため）。
	var stats_copy: TankStats = _avoid_yellow.stats.duplicate() as TankStats
	stats_copy.mine_interval = 0.0
	_avoid_yellow.stats = stats_copy
	_avoid_yellow.position = LANE_AVOID_ORIGIN + Vector2(YELLOW_START_TILES * Constants.TILE_SIZE, 0.0)
	root.add_child(_avoid_yellow)
	_avoid_mine = _place_enemy_mine(root,
			LANE_AVOID_ORIGIN + Vector2(MINE_AHEAD_TILES * Constants.TILE_SIZE, 0.0), _avoid_yellow)
	await get_tree().create_timer(AVOID_WAIT, true, true).timeout
	_avoid_check = Check.OK if (is_instance_valid(_avoid_yellow)
			and _min_distance >= Mine.BLAST_RADIUS) else Check.NG
	_avoid_yellow = null
	_avoid_mine = null
	root.queue_free()
	_print_result_if_done()


## 敵が置いた地雷のそばに、味方の敵（灰）と自機を1台ずつ置き、反応するようになる時間まで待つ。
## 灰のそばの地雷は残り、自機のそばの地雷は爆発していれば OK。
func _start_trigger_checks() -> void:
	var root: Node2D = Node2D.new()
	add_child(root)
	var ally: Enemy = GRAY_SCENE.instantiate() as Enemy
	ally.position = TRIGGER_ALLY_POSITION + TRIGGER_OFFSET
	root.add_child(ally)
	ally.set_physics_process(false)
	var player: Player = PLAYER_SCENE.instantiate() as Player
	player.position = TRIGGER_PLAYER_POSITION + TRIGGER_OFFSET
	root.add_child(player)
	player.set_physics_process(false)
	# どちらの地雷も「敵（灰）が置いた」ことにする。
	var ally_mine: Mine = _place_enemy_mine(root, TRIGGER_ALLY_POSITION, ally)
	var player_mine: Mine = _place_enemy_mine(root, TRIGGER_PLAYER_POSITION, ally)
	await get_tree().create_timer(TRIGGER_WAIT, true, true).timeout
	_ally_check = Check.OK if _is_alive(ally_mine) else Check.NG
	_player_check = Check.NG if _is_alive(player_mine) else Check.OK
	root.queue_free()
	_print_result_if_done()


## 動かない黄と、地雷と、その地雷の爆風の中（反応する距離の外）にいる自機を置く。
## 黄が地雷を撃って爆発させ、爆風で自機が撃破されれば OK。
## 黄が自機を直接撃って倒したのと区別するため、この黄は自機を狙わないようにしておく。
func _start_shot_check() -> void:
	var root: Node2D = Node2D.new()
	add_child(root)
	var player: Player = PLAYER_SCENE.instantiate() as Player
	player.position = SHOT_YELLOW_POSITION + SHOT_MINE_OFFSET + SHOT_PLAYER_OFFSET
	root.add_child(player)
	player.set_physics_process(false)
	var yellow: EnemyMineLayer = YELLOW_SCENE.instantiate() as EnemyMineLayer
	var stats_copy: TankStats = yellow.stats.duplicate() as TankStats
	stats_copy.move_speed = 0.0
	stats_copy.max_mines = 0
	stats_copy.aim_fire_rate = 0.0
	yellow.stats = stats_copy
	yellow.position = SHOT_YELLOW_POSITION
	yellow.target = player
	root.add_child(yellow)
	var mine: Mine = _place_enemy_mine(root, SHOT_YELLOW_POSITION + SHOT_MINE_OFFSET, yellow)
	await get_tree().create_timer(SHOT_WAIT, true, true).timeout
	_shot_check = Check.OK if (not _is_alive(mine) and not _is_alive(player)
			and _is_alive(yellow)) else Check.NG
	root.queue_free()
	_print_result_if_done()


## 1マス幅・LANE_LENGTH_TILES マスの長さの、壁で囲んだ通路を origin（左端）から右へ作る。
func _make_lane(origin: Vector2) -> Node2D:
	var root: Node2D = Node2D.new()
	add_child(root)
	var tile: float = float(Constants.TILE_SIZE)
	var length: float = LANE_LENGTH_TILES * tile
	var long_size: Vector2 = Vector2(length + tile * 2.0, tile)
	var cap_size: Vector2 = Vector2(tile, tile * 3.0)
	_make_wall(root, origin + Vector2(length * 0.5, -tile), long_size)
	_make_wall(root, origin + Vector2(length * 0.5, tile), long_size)
	_make_wall(root, origin + Vector2(-tile * 0.5, 0.0), cap_size)
	_make_wall(root, origin + Vector2(length + tile * 0.5, 0.0), cap_size)
	return root


## 当たり判定だけの壁（見えない場所に置くので、絵は付けない）を作る。
func _make_wall(parent: Node, wall_position: Vector2, wall_size: Vector2) -> void:
	var wall: StaticBody2D = StaticBody2D.new()
	wall.collision_layer = Constants.LAYER_WALL
	wall.collision_mask = 0
	wall.position = wall_position
	var shape: RectangleShape2D = RectangleShape2D.new()
	shape.size = wall_size
	var collision: CollisionShape2D = CollisionShape2D.new()
	collision.shape = shape
	wall.add_child(collision)
	parent.add_child(wall)


## placer（敵）が置いたことにした地雷を mine_position に置く。
func _place_enemy_mine(parent: Node, mine_position: Vector2, placer: Tank) -> Mine:
	var mine: Mine = Tank.MINE_SCENE.instantiate() as Mine
	mine.position = mine_position
	mine.setup(placer)
	parent.add_child(mine)
	return mine


func _find_mines_of(tank: Tank) -> Array[Mine]:
	var mines: Array[Mine] = []
	for node: Node in get_tree().get_nodes_in_group(Mine.GROUP):
		var mine: Mine = node as Mine
		if mine != null and mine.placer_id == tank.get_instance_id():
			mines.append(mine)
	return mines


## 爆発して消えた地雷（もう無いオブジェクト）も渡せるように、引数の型は Variant にしてある。
func _is_alive(node: Variant) -> bool:
	return is_instance_valid(node) and not (node as Node).is_queued_for_deletion()


func _min_distance_text() -> String:
	return "%.0f" % _min_distance if _min_distance < INF else "-"


## 自動の確認がすべて終わったら、結果を「出力」に1行で出す。
func _print_result_if_done() -> void:
	if (_place_check == Check.WAITING or _avoid_check == Check.WAITING
			or _ally_check == Check.WAITING or _player_check == Check.WAITING
			or _shot_check == Check.WAITING):
		return
	print(("黄の確認: 地雷を置く %s / 自分の地雷の爆風に入らない %s（いちばん近づいた距離 %s px）"
			+ " / 敵の地雷は味方では爆発しない %s / 自機では爆発する %s / 地雷を撃って爆風で倒す %s") % [
			CHECK_PLAIN[_place_check], CHECK_PLAIN[_avoid_check], _min_distance_text(),
			CHECK_PLAIN[_ally_check], CHECK_PLAIN[_player_check], CHECK_PLAIN[_shot_check]])
