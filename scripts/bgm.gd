class_name Bgm
extends RefCounted
## 面ごとの BGM を決める。その面にいる敵のうち「いちばん新しく登場する色」の曲を流す
## （新しい色の敵が出る面から、曲が変わる）。
## 曲を足すときは、assets/bgm/ に音のファイルを置いて、TRACKS に「色の名前 → 曲」を1行足す。
## 同じ曲を、いくつかの色で使ってもよい（灰と茶は同じ曲）。曲が決まっていない色は、曲なし（無音）。

## BGM の大きさ（dB）。効果音やジングルが聞こえるように、小さめにする。
const VOLUME_DB: float = -6.0
## 灰と茶の面（敵が灰と茶だけの面）の曲。
const STAGE_BGM: AudioStream = preload("res://assets/bgm/stage_bgm.wav")
## 敵の色を、仕様書 6-1 の初登場の順（1面の灰 → 30面の灰＋茶）に並べたもの。後ろほど新しい。
const TYPE_ORDER: Array[String] = [
	"gray", "brown", "blue", "yellow", "lime", "purple",
	"red", "black", "white", "orange", "cyan", "graybrown",
]
## 色ごとの曲。ここに無い色は、まだ曲が決まっていない。
const TRACKS: Dictionary[String, AudioStream] = {
	"gray": STAGE_BGM,
	"brown": STAGE_BGM,
}


## data の面で流す曲。その面でいちばん新しい色に曲が決まっていなければ null（無音）。
static func pick(data: StageData) -> AudioStream:
	var newest: int = -1
	for type: String in data.enemy_types:
		newest = maxi(newest, TYPE_ORDER.find(type))
	if newest < 0:
		return null
	return TRACKS.get(TYPE_ORDER[newest], null)
