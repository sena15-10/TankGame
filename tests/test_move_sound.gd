extends Node2D
## 移動音の大きさの確認用: 自機（WASD で動かす）と、撃ってこない敵を置く。茶の敵は走り続ける。
## 上下キーで自機、左右キーで敵の移動音の大きさを 1 dB ずつ変えて、聞きながら試せる。
## ここで変えた大きさは保存されない。気に入った数字は、データに書いて残す
## （自機は data/player_stats.tres、敵は scripts/tank_stats.gd の move_sound_volume_db の最初の値）。

enum Check { WAITING, OK, NG }

## 茶の敵（動く敵）が1台いる面。
const STAGE_NUMBER: int = 2
## キーを1回押したときに変える大きさ（dB）と、変えられる範囲（dB）。
const STEP_DB: float = 1.0
const MIN_DB: float = -30.0
const MAX_DB: float = 6.0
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
var _data_check: Check = Check.WAITING
## データに書いてある大きさ（dB）。
var _player_data_db: float = 0.0
var _enemy_data_db: float = 0.0
## いま鳴らしている大きさ（dB）。
var _player_db: float = 0.0
var _enemy_db: float = 0.0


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
	_start()


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event == null or not key_event.pressed:
		return
	match key_event.physical_keycode:
		KEY_UP:
			_set_volumes(_player_db + STEP_DB, _enemy_db)
		KEY_DOWN:
			_set_volumes(_player_db - STEP_DB, _enemy_db)
		KEY_RIGHT:
			_set_volumes(_player_db, _enemy_db + STEP_DB)
		KEY_LEFT:
			_set_volumes(_player_db, _enemy_db - STEP_DB)
		KEY_R:
			if not key_event.echo:
				_start()


## 面を並べ直し、移動音がデータに書いた大きさで鳴るようになっているかを確かめる。
func _start() -> void:
	var data: StageData = StageLoader.load_stage(StageLoader.stage_path(STAGE_NUMBER))
	if data == null:
		return
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_world = World.new()
	add_child(_world)
	_world.build(data)

	_data_check = Check.OK
	_player_data_db = _world.player.stats.move_sound_volume_db
	_player_db = _player_data_db
	if not _is_playing_at(_world.player, _player_data_db):
		_data_check = Check.NG
	var has_moving_enemy: bool = false
	for enemy: Enemy in _world.get_enemies():
		# 聞き比べのじゃまにならないよう、敵は自機をねらわない（巡回だけを続ける）。
		enemy.target = null
		if enemy.stats.move_speed <= 0.0:
			continue
		has_moving_enemy = true
		_enemy_data_db = enemy.stats.move_sound_volume_db
		_enemy_db = _enemy_data_db
		if not _is_playing_at(enemy, _enemy_data_db):
			_data_check = Check.NG
	if not has_moving_enemy:
		_data_check = Check.NG
	_update_label()
	print("移動音の確認: 自機 %.1f dB / 敵 %.1f dB / データどおりの大きさで鳴る %s" % [
			_player_data_db, _enemy_data_db, CHECK_PLAIN[_data_check]])


## 自機と敵の移動音を、決めた大きさ（dB）に変える。
func _set_volumes(player_db: float, enemy_db: float) -> void:
	if _world == null:
		return
	_player_db = clampf(player_db, MIN_DB, MAX_DB)
	_enemy_db = clampf(enemy_db, MIN_DB, MAX_DB)
	if is_instance_valid(_world.player):
		_find_move_sound(_world.player).volume_db = _player_db
	for enemy: Enemy in _world.get_enemies():
		var move_sound: AudioStreamPlayer = _find_move_sound(enemy)
		if move_sound != null:
			move_sound.volume_db = _enemy_db
	_update_label()


## 戦車の移動音を鳴らすノードを返す（動かない戦車には無いので null）。
func _find_move_sound(tank: Tank) -> AudioStreamPlayer:
	for child: Node in tank.get_children():
		var move_sound: AudioStreamPlayer = child as AudioStreamPlayer
		if move_sound != null:
			return move_sound
	return null


func _is_playing_at(tank: Tank, volume_db: float) -> bool:
	var move_sound: AudioStreamPlayer = _find_move_sound(tank)
	return move_sound != null and is_equal_approx(move_sound.volume_db, volume_db)


func _update_label() -> void:
	_label.text = ("移動音の確認   WASD 移動   [↑][↓] 自機の音   [←][→] 敵の音   [R] データの大きさに戻す\n"
			+ "自機 %.0f dB（データ %.0f dB）   敵 %.0f dB（データ %.0f dB）   データどおりの大きさで鳴る %s") % [
			_player_db, _player_data_db, _enemy_db, _enemy_data_db, CHECK_BBCODE[_data_check]]
