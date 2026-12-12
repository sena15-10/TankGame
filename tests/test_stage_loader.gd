extends Node2D
## ステージ読み込みの確認用: 1面から最後の面までを順に読み込んで並べ、
## 壁・赤い壁・穴・敵の数が、地形ファイルとステージファイルの数と合っているかを OK / NG で出す。
## 「ファイルの数」は StageLoader を通さずに文字と行を直接数えるので、読み込みの間違いに気づける。

const BACKGROUND_COLOR: Color = Color(0.10, 0.11, 0.13)
const TEXT_MARGIN: float = 8.0
const FONT_SIZE: int = 13
const OK_TEXT: String = "[color=lime]OK[/color]"
const NG_TEXT: String = "[color=red]NG[/color]"

var _lines: PackedStringArray = PackedStringArray()
var _ok_count: int = 0


func _ready() -> void:
	var stage_count: int = StageLoader.count_stages()
	for stage_number: int in range(1, stage_count + 1):
		_check_stage(stage_number)
	_show_result(stage_count)


## 1面ぶんを読み込んで並べ、数を比べて1行にまとめる。
func _check_stage(stage_number: int) -> void:
	var path: String = StageLoader.stage_path(stage_number)
	var data: StageData = StageLoader.load_stage(path)
	if data == null:
		_add_line("STAGE %02d   読み込めません（エラーの内容は「出力」を見る）" % stage_number, false)
		return

	# ファイルにある数。
	var stage_json: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var enemy_sets: Dictionary = stage_json["enemies"]
	var file_enemies: Array = enemy_sets[StageLoader.ENEMY_SET_KEY]
	var terrain_text: String = FileAccess.get_file_as_string(
			StageLoader.terrain_path(data.terrain_name))
	var file_walls: int = terrain_text.count(StageLoader.SYMBOL_WALL)
	var file_red_walls: int = terrain_text.count(StageLoader.SYMBOL_BREAKABLE_WALL)
	var file_holes: int = terrain_text.count(StageLoader.SYMBOL_HOLE)

	# 実際に並べた数。
	var world: World = World.new()
	add_child(world)
	# 数えるだけなので、敵が動いたり撃ったりしないように止めておく。
	world.process_mode = Node.PROCESS_MODE_DISABLED
	world.build(data)
	var placed_walls: int = 0
	var placed_red_walls: int = 0
	var real_enemies: int = 0
	var placeholder_enemies: int = 0
	for child: Node in world.get_children():
		if child is Stage:
			placed_walls = _count_wall_cells(child as Stage)
		elif child is BreakableWall:
			placed_red_walls += 1
		elif child is PlaceholderEnemy:
			placeholder_enemies += 1
		elif child is Enemy:
			real_enemies += 1
	var placed_enemies: int = real_enemies + placeholder_enemies
	var player_ok: bool = (world.player.position
			== StageData.cell_to_position(_expected_player_cell(stage_json, terrain_text)))
	remove_child(world)
	world.queue_free()

	var is_ok: bool = (data.stage_number == stage_number
			and placed_walls == file_walls
			and placed_red_walls == file_red_walls
			and data.hole_cells.size() == file_holes
			and placed_enemies == file_enemies.size()
			and world.enemies_left == file_enemies.size()
			and _has_same_types(data, file_enemies)
			and player_ok)
	_add_line("STAGE %02d (%s)   壁 %d/%d   赤い壁 %d/%d   穴 %d/%d   敵 %d/%d（本物 %d・仮 %d）   1Pの位置 %s" % [
			stage_number, data.terrain_name, placed_walls, file_walls,
			placed_red_walls, file_red_walls, data.hole_cells.size(), file_holes,
			placed_enemies, file_enemies.size(), real_enemies, placeholder_enemies,
			"合っている" if player_ok else "ちがう"], is_ok)


## 木の壁の当たり判定（まとめた長方形）の面積から、壁のマスの数を数える。
func _count_wall_cells(stage: Stage) -> int:
	var tile_area: float = float(Constants.TILE_SIZE * Constants.TILE_SIZE)
	var area: float = 0.0
	for child: Node in stage.get_node("Walls").get_children():
		var collision: CollisionShape2D = child as CollisionShape2D
		var rectangle: RectangleShape2D = collision.shape as RectangleShape2D
		area += rectangle.size.x * rectangle.size.y
	return roundi(area / tile_area)


## 1P が置かれるはずのマス。ステージファイルの player_starts の1番目を、地形の P より優先する。
func _expected_player_cell(stage_json: Dictionary, terrain_text: String) -> Vector2i:
	var starts: Array = stage_json.get("player_starts", []) as Array
	if not starts.is_empty() and starts[0] is Array and (starts[0] as Array).size() == 2:
		var first: Array = starts[0]
		return Vector2i(roundi(float(first[0])), roundi(float(first[1])))
	return _find_player_cell(terrain_text)


## 地形のテキストから P のマスを探す。
func _find_player_cell(terrain_text: String) -> Vector2i:
	var lines: PackedStringArray = terrain_text.replace("\r", "").split("\n")
	for row: int in lines.size():
		var col: int = lines[row].find(StageLoader.SYMBOL_PLAYER)
		if col >= 0:
			return Vector2i(col, row)
	return StageLoader.INVALID_CELL


## 読み込んだ敵の種類が、ステージファイルの並びと同じか。
func _has_same_types(data: StageData, file_enemies: Array) -> bool:
	if data.enemy_types.size() != file_enemies.size():
		return false
	for index: int in file_enemies.size():
		var file_enemy: Dictionary = file_enemies[index]
		if data.enemy_types[index] != file_enemy["type"]:
			return false
	return true


func _add_line(text: String, is_ok: bool) -> void:
	if is_ok:
		_ok_count += 1
	_lines.append("%s   %s" % [text, OK_TEXT if is_ok else NG_TEXT])
	print("%s   %s" % [text, "OK" if is_ok else "NG"])


func _show_result(stage_count: int) -> void:
	var all_ok: bool = stage_count > 0 and _ok_count == stage_count
	var summary: String = "ステージ読み込みの確認: %d 面のうち %d 面が OK（数字は「並べた数/ファイルの数」）" % [
			stage_count, _ok_count]
	print("%s   %s" % [summary, "すべて OK" if all_ok else "NG あり"])

	var background: ColorRect = ColorRect.new()
	background.color = BACKGROUND_COLOR
	background.size = Vector2(Constants.STAGE_COLS, Constants.STAGE_ROWS) * float(Constants.TILE_SIZE)
	add_child(background)
	var label: RichTextLabel = RichTextLabel.new()
	label.bbcode_enabled = true
	label.position = Vector2(TEXT_MARGIN, TEXT_MARGIN)
	label.size = background.size - Vector2(TEXT_MARGIN, TEXT_MARGIN) * 2.0
	label.add_theme_font_size_override("normal_font_size", FONT_SIZE)
	label.text = "%s   %s\n\n%s" % [summary, OK_TEXT if all_ok else NG_TEXT, "\n".join(_lines)]
	add_child(label)
