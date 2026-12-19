class_name AimLine
extends Node2D
## 自機の砲口からマウスカーソルまでのびる点線（エイム線）。
## 戦車が動き回っていてもカーソルを見失わず、いまどこを狙っているかが一目で分かるようにするため。
## 線は壁でも戦車でも止めない。戦車で止めると、透明な白（ゴースト）の上で線が止まり、
## 見えないはずの白の場所が分かってしまうため。跳ね返りの先も見せない（跳ね返りを読むのは遊びの一部のため）。
## 自機の位置や向きに引きずられないよう、シーンで top_level にして、画面の座標そのままで描く。

## 点（正方形）の1辺（px）。
@export var dot_size: float = 4.0
## となりの点の中心どうしの間隔（px）。
@export var dot_spacing: float = 12.0
## 点の色。カーソルを見失わないよう不透明にし、自機の車体の色に合わせる。
@export var dot_color: Color = Color(0.2, 0.45, 0.85, 1.0)
## 砲口。線はここから始まり、砲台の向き（この Node2D の x 軸）の前にあるときだけ描く。
@export var muzzle: Node2D = null


func _process(_delta: float) -> void:
	# カーソルも自機も毎フレーム動くので、毎フレーム描き直す。
	queue_redraw()


func _draw() -> void:
	if muzzle == null:
		return
	var size: Vector2 = Vector2(dot_size, dot_size)
	var dots: PackedVector2Array = get_dot_positions(
			muzzle.global_position, _target_position(), muzzle.global_transform.x)
	for dot: Vector2 in dots:
		# top_level なので、グローバル座標をそのまま自分の座標に直して描く。
		draw_rect(Rect2(to_local(dot) - size / 2.0, size), dot_color)


## 線の行き先。ふだんはマウスカーソル、タッチで遊んでいるときは撃つための指（TouchControls）。
func _target_position() -> Vector2:
	if TouchControls.active:
		return TouchControls.aim_world(get_viewport())
	return get_global_mouse_position()


## from（砲口）から to（カーソル）へ、dot_spacing ごとに並べた点の中心（グローバル座標）を返す。
## 最初の点は砲口、最後の点はカーソルの手前 dot_spacing 以内。カーソルが砲口より後ろ
## （facing と逆向き。カーソルが自機の上にあるときなど）なら、線が自機の上を逆向きにのびないよう、点を出さない。
func get_dot_positions(from: Vector2, to: Vector2, facing: Vector2) -> PackedVector2Array:
	var dots: PackedVector2Array = PackedVector2Array()
	var to_target: Vector2 = to - from
	if dot_spacing <= 0.0 or to_target.dot(facing) <= 0.0:
		return dots
	var direction: Vector2 = to_target.normalized()
	var count: int = floori(to_target.length() / dot_spacing) + 1
	for i: int in count:
		dots.append(from + direction * dot_spacing * float(i))
	return dots
