extends Node2D
## 味方の戦車どうしがぶつかるか（仕様書 8-1）の確認用。始まるとすぐ、次のことを自動で調べて OK / NG を出す:
## ・味方: 1P が 2P のほうへ進むと、2P にぶつかって止まる（すり抜けない）
## ・敵: 自機は、これまでどおり敵の戦車にもぶつかって止まる
## ・弾: 自機は、これまでどおり弾に当たる（当たる相手を足しても、弾の当たり方は変わらない）

enum Check { WAITING, OK, NG }

const CHECK_PLAIN: Array[String] = ["確認中", "OK", "NG"]
const PLAYER_SCENE: PackedScene = preload("res://scenes/player.tscn")
const ENEMY_SCENE: PackedScene = preload("res://scenes/enemy_gray.tscn")
const PLAYER_START: Vector2 = Vector2(300.0, 288.0)
## 2台の中心の間（px）。戦車の大きさより少し広くして、はじめは重ならないようにする。
const GAP: float = 48.0
## 相手へ向かって進ませる長さ（px）。間より長いので、ぶつからなければ相手を通りこす。
const PUSH: Vector2 = Vector2(96.0, 0.0)
const LABEL_POSITION: Vector2 = Vector2(8.0, 8.0)

var _label: Label = null


func _ready() -> void:
	_label = Label.new()
	_label.position = LABEL_POSITION
	add_child(_label)
	var player: Player = _add_player(1, PLAYER_START)
	var ally: Player = _add_player(2, PLAYER_START + Vector2(GAP, 0.0))
	await _frames(3)
	var ally_check: Check = _result(player.test_move(player.global_transform, PUSH)
			and ally.test_move(ally.global_transform, -PUSH), "味方")
	ally.queue_free()
	await _frames(2)
	var enemy: Node2D = ENEMY_SCENE.instantiate() as Node2D
	enemy.position = PLAYER_START + Vector2(GAP, 0.0)
	add_child(enemy)
	await _frames(3)
	var enemy_check: Check = _result(player.test_move(player.global_transform, PUSH), "敵")
	var bullet_check: Check = _result((player.collision_layer & Constants.LAYER_PLAYER) != 0
			and (player.collision_mask & Constants.LAYER_BULLET) != 0, "弾")
	_label.text = "味方の戦車の当たり方の確認: 味方 %s / 敵 %s / 弾 %s" % [
			CHECK_PLAIN[ally_check], CHECK_PLAIN[enemy_check], CHECK_PLAIN[bullet_check]]
	print(_label.text)


func _add_player(number: int, at: Vector2) -> Player:
	var player: Player = PLAYER_SCENE.instantiate() as Player
	player.player_number = number
	player.position = at
	add_child(player)
	return player


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _result(ok: bool, label: String) -> Check:
	if not ok:
		print("  %s: NG" % label)
	return Check.OK if ok else Check.NG
