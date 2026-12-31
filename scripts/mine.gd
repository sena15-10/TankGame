class_name Mine
extends StaticBody2D
## 地雷。次のどれかで爆発する:
## ・置いてから FUSE_SECONDS たった
## ・弾が当たった
## ・置いてから ARM_SECONDS たった後に、戦車が TRIGGER_RADIUS 以内に近づいた
## 　（敵が置いた地雷は、自機が近づいたときだけ。味方の敵が踏んでも爆発しない）
## 爆風は BLAST_RADIUS の円で、かかった戦車（置いた本人もふくむ）を撃破し、
## 弾を消し、ほかの地雷を誘爆させ、壊れる壁を壊す。壁では防げない。

## 爆発が始まったときに出す（爆発せずに消えたときは出さない）。Wi-Fi で相手の画面でも爆発させるため。
signal exploded

## 置いてから自動で爆発するまでの時間（秒）。
const FUSE_SECONDS: float = 10.0
## 置いてから、戦車が近づいても反応しない時間（秒）。置いた本人が逃げるため。
const ARM_SECONDS: float = 2.0
## 爆発の直前、点滅が速くなる時間（秒）。
const WARNING_SECONDS: float = 2.0
const RADIUS: float = 8.0
## 戦車の中心がこの距離以内に入ると爆発する。
const TRIGGER_RADIUS: float = 30.0
## 爆風の半径（1.5マス）。
const BLAST_RADIUS: float = 48.0
const MAX_BLAST_HITS: int = 64
const BLINK_SECONDS: float = 0.5
const WARNING_BLINK_SECONDS: float = 0.125
const BODY_COLOR: Color = Color(0.95, 0.8, 0.15)
const OUTLINE_COLOR: Color = Color(0.1, 0.1, 0.1)
const OUTLINE_WIDTH: float = 2.0
const LAMP_RADIUS: float = 3.0
const LAMP_OFF_COLOR: Color = Color(0.35, 0.3, 0.1)
const LAMP_ON_COLOR: Color = Color(0.95, 0.1, 0.1)
const EXPLOSION_SCENE: PackedScene = preload("res://scenes/explosion.tscn")
const GROUP: StringName = &"mines"

## 置いた戦車の instance id。黄の敵が、自分の地雷を見分けてよけるのに使う。
var placer_id: int = 0
## 敵が置いた地雷か。敵が置いた地雷は、自機が近づいたときだけ爆発する
## （敵どうしで勝手に自滅していかないようにするため。時間切れと、弾が当たったときは爆発する）。
var placed_by_enemy: bool = false
## この地雷の爆風の半径。「強化あり」のパーツで広くなる。
var blast_radius: float = BLAST_RADIUS
## この地雷の、自動で爆発するまでの時間と、近づいても反応しない時間（秒）。「強化あり」のおまけで変わる。
var fuse_seconds: float = FUSE_SECONDS
var arm_seconds: float = ARM_SECONDS

var _elapsed: float = 0.0
var _exploded: bool = false
var _lamp_was_on: bool = false


## シーンツリーに入れる前に呼ぶ。placer は置いた戦車。
func setup(placer: Tank) -> void:
	placer_id = placer.get_instance_id()
	placed_by_enemy = (placer.collision_layer & Constants.LAYER_ENEMY) != 0


func _ready() -> void:
	add_to_group(GROUP)
	collision_layer = Constants.LAYER_MINE
	collision_mask = 0
	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = RADIUS
	($CollisionShape2D as CollisionShape2D).shape = circle


func _physics_process(delta: float) -> void:
	_elapsed += delta
	if _elapsed >= fuse_seconds:
		explode()
		return
	if _elapsed >= arm_seconds and _is_tank_near():
		explode()
		return
	_update_lamp()


## ランプの点滅を描き直し、ついた瞬間に音を鳴らす。
func _update_lamp() -> void:
	var lamp_on: bool = _is_lamp_on()
	if lamp_on and not _lamp_was_on:
		Sfx.play(self, Sfx.MINE_BEEP, 0.0, 0.0)
	_lamp_was_on = lamp_on
	queue_redraw()


## 爆発する。爆風の中の戦車を撃破し、弾を消し、ほかの地雷を誘爆させる。
func explode() -> void:
	if _exploded:
		return
	_exploded = true
	_show_explosion()
	exploded.emit()

	var circle: CircleShape2D = CircleShape2D.new()
	circle.radius = blast_radius
	var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
	query.shape = circle
	query.transform = Transform2D(0.0, global_position)
	# 壊れる壁は壁のレイヤーにあるので、壁もふくめて調べる（普通の壁は何もしない）。
	query.collision_mask = (Constants.LAYER_PLAYER | Constants.LAYER_ENEMY
			| Constants.LAYER_BULLET | Constants.LAYER_MINE | Constants.LAYER_WALL)
	query.exclude = [get_rid()]
	var hits: Array[Dictionary] = get_world_2d().direct_space_state.intersect_shape(
			query, MAX_BLAST_HITS)
	for hit: Dictionary in hits:
		var collider: Object = hit["collider"] as Object
		if collider is Tank:
			(collider as Tank).take_blast(self)
		elif collider is Bullet:
			(collider as Bullet).queue_free()
		elif collider is Mine:
			(collider as Mine).explode()
		elif collider is BreakableWall:
			(collider as BreakableWall).destroy(global_position)
	queue_free()


## 爆発の音と絵だけを出す（まわりのものは壊さない）。
func _show_explosion() -> void:
	Sfx.play(self, Sfx.MINE_EXPLODE, 4.0, 0.03)
	var explosion: Explosion = EXPLOSION_SCENE.instantiate() as Explosion
	explosion.position = position
	explosion.setup_mine()
	# 広い爆風は、絵も同じだけ大きくする（どこまで届くかが、見て分かるように）。
	explosion.scale = Vector2.ONE * (blast_radius / BLAST_RADIUS)
	get_parent().add_child(explosion)


func _is_tank_near() -> bool:
	for node: Node in get_tree().get_nodes_in_group(Tank.GROUP):
		var tank: Tank = node as Tank
		if tank == null or tank.is_queued_for_deletion():
			continue
		if placed_by_enemy and (tank.collision_layer & Constants.LAYER_ENEMY) != 0:
			continue
		if not tank.triggers_mine(self):
			continue
		if tank.global_position.distance_to(global_position) <= TRIGGER_RADIUS:
			return true
	return false


func _is_lamp_on() -> bool:
	if _elapsed < arm_seconds:
		return false
	var blink: float = BLINK_SECONDS
	if _elapsed >= fuse_seconds - WARNING_SECONDS:
		blink = WARNING_BLINK_SECONDS
	return fmod(_elapsed, blink * 2.0) < blink


func _draw() -> void:
	draw_circle(Vector2.ZERO, RADIUS, OUTLINE_COLOR)
	draw_circle(Vector2.ZERO, RADIUS - OUTLINE_WIDTH, BODY_COLOR)
	# ランプ: 反応しない間は消灯、反応するようになると点滅、爆発の直前は速く点滅。
	var lamp_color: Color = LAMP_ON_COLOR if _is_lamp_on() else LAMP_OFF_COLOR
	draw_circle(Vector2.ZERO, LAMP_RADIUS, lamp_color)
