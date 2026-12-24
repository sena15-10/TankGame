class_name NetMine
extends Mine
## Wi-Fi で参加する側の画面に出す、見せるだけの地雷。点滅はホストの地雷と同じ速さで進む。
## 時間切れ・戦車・弾・爆風のどれでも自分からは爆発しない。爆発させるかを決めるのはホストだけなので、
## 知らせが来るまでは、時間を過ぎても点滅したまま待つ（先に爆発すると、ホストで生きている戦車まで倒れて見えるため）。


func _ready() -> void:
	super()
	collision_layer = 0


## seconds 秒前に置かれたことにする（面の用意がおくれて、知らせをあとから見せるとき）。点滅をそろえるため。
func start_late(seconds: float) -> void:
	_elapsed = seconds


func _physics_process(delta: float) -> void:
	_elapsed += delta
	_update_lamp()


## ホストで爆発したときに呼ぶ。絵と音だけを出して消える。
func explode() -> void:
	if _exploded:
		return
	_exploded = true
	_show_explosion()
	queue_free()
