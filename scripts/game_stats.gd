class_name GameStats
extends RefCounted
## 1回のゲーム（「はじめから」から、ゲームオーバーか最後の面のクリアまで）の記録。リザルト画面に出す。
## game.gd から分けたのは、ゲームの流れの管理と「数えること」を別々に確かめられるようにするため。

## 最後に遊んだ面の番号。
var reached_stage: int = 1
## 撃破された敵の台数。やり直す前の面で倒した分も、敵どうしの弾で倒れた分も入れる。
var enemies_destroyed: int = 0
## 自機が撃破された回数。
var misses: int = 0
## 自機を動かせていた時間（秒）。開始表示・クリア表示・ミス表示の間は数えない。
var play_seconds: float = 0.0
## 開始表示などの待ち時間も入れた、ゲーム全体の時間（秒）。
var total_seconds: float = 0.0
## 最後の面までクリアしたか（false ならゲームオーバー）。
var cleared_all: bool = false


func reset() -> void:
	reached_stage = 1
	enemies_destroyed = 0
	misses = 0
	play_seconds = 0.0
	total_seconds = 0.0
	cleared_all = false


## delta 秒たったことを足す。playing が true の間だけ、プレイ時間にも足す。
func add_time(delta: float, playing: bool) -> void:
	total_seconds += delta
	if playing:
		play_seconds += delta


## 秒を「4分05秒」の形にする。秒の小数は切り捨てる（59.9 秒は「0分59秒」）。
static func format_time(seconds: float) -> String:
	var whole_seconds: int = floori(maxf(seconds, 0.0))
	var minutes: int = floori(float(whole_seconds) / 60.0)
	return "%d分%02d秒" % [minutes, whole_seconds - minutes * 60]
