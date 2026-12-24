class_name NetGame
extends "res://scripts/game.gd"
## Wi-Fi の2人のゲーム画面で、ホスト（NetHostGame）と参加する側（NetGuestGame）に共通すること（仕様書 8-1）。
## 1台で遊ぶときの game.gd に「もし Wi-Fi なら」を増やさないよう、受けついだ別のスクリプトに分けてある。

## 部屋などをまとめたもの。ふだんは root の下のものを使う（確認用シーンは、先に入れておく）。
var net: NetHolder = null


func _ready() -> void:
	if net == null:
		net = NetHolder.install(get_tree())
	GameStart.player_count = NetRoom.MAX_MEMBERS
	# スペシャルの色えらびとランダムな敵は、Wi-Fi では使わない。前に遊んだときの設定が残っていても、入らないように。
	if GameStart.mode == GameStart.Mode.SPECIAL:
		GameStart.mode = GameStart.Mode.TRIAL
	super()


func _exit_tree() -> void:
	# ゲームごと終わるときは、先に消えていることがある。
	if is_instance_valid(net):
		net.play.stop()


func _on_title_selected() -> void:
	super()
	net.close()


## 確認用の面の切り替えと無敵は、片方の機械だけで変わると画面が食いちがうので、Wi-Fi では使わない。
func _debug_change_stage(_step: int) -> void:
	pass


func _debug_toggle_invincible() -> void:
	pass
