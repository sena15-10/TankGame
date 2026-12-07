class_name Bgm
extends RefCounted
## 面ごとの BGM を決める。その面にいる敵のうち「いちばん新しく登場する色」の曲を流す
## （新しい色の敵が出る面から、曲が変わる）。
## 曲を足すときは、assets/bgm/ に音のファイルを置いて、TRACKS に「色の名前 → 曲」を1行足す。
## 同じ曲を、いくつかの色で使ってもよい（灰・茶・青は同じ曲）。曲が決まっていない色の面は、ベース曲を流す
## （色の曲はベース曲に音を足して作るので、あとで差しかえても雰囲気が大きく変わらない）。

## BGM の大きさ（dB）。効果音（ふだん +2dB）とほぼ同じ大きさにする（−6dB では、BGM が聞こえにくかったため）。
## +2dB にしないのは、曲のいちばん大きい所（約 −1.6dBFS）が 0dBFS をこえて、音が割れるおそれがあるため。
const VOLUME_DB: float = 0.0
## ベース曲。灰と茶の面の曲で、色の曲がまだない面でも流す。
const STAGE_BGM: AudioStream = preload("res://assets/bgm/stage_bgm.wav")
## 敵の色を、仕様書 6-1 の初登場の順（1面の灰 → 30面の灰＋茶）に並べたもの。後ろほど新しい。
const TYPE_ORDER: Array[String] = [
	"gray", "brown", "blue", "yellow", "lime", "purple",
	"red", "black", "white", "orange", "cyan", "graybrown",
]
## 色ごとの曲。ここに無い色は、まだ曲が決まっていない（その面ではベース曲を流す）。
const TRACKS: Dictionary[String, AudioStream] = {
	"gray": STAGE_BGM,
	"brown": STAGE_BGM,
	# 青は色の曲を作らず、ベース曲のままにする（人が決めたこと）。表に書いておくのは、
	# 「まだ曲がない色」ではなく「ベース曲に決まった色」だと分かるようにするため。
	"blue": STAGE_BGM,
	# 黄緑（スナイパー）: 2 小節に 1 回、やわらかいマリンバの 1 音を鳴らし、8 分音符ごとに小さくなるこだまを 2 回付けた曲。
	# 0.8kHz より上の倍音をおさえてあるのは、跳弾の音（約 835Hz）と地雷の「ピッ」を聞こえやすくしておくため。
	"lime": preload("res://assets/bgm/bgm_lime_sniper.wav"),
	# 紫（ハンター）: 暗いオルガンの長い音が 2 小節ごとに少しずつ大きくなり、ベース曲のすき間（裏拍）に
	# 短い 4 音の追いかけフレーズが入る曲（しつこく追いかけてくる敵を表す）。短い音ばかりのベース曲に
	# 長く伸ばす音を足したのは、元の曲に溶けこまず、違いがはっきり分かるようにするため。
	"purple": preload("res://assets/bgm/bgm_purple_hunter.wav"),
	# 赤（バーサーカー）: ベース曲の 2・4 拍目のスネアを太くし、短い金管の和音を足した曲。
	"red": preload("res://assets/bgm/bgm_red_berserker.wav"),
	# 黒（エース）: ベースの 1・3 拍目に 1 オクターブ下の低音を重ね、4 小節ごとにチューバを鳴らした曲。
	"black": preload("res://assets/bgm/bgm_black_ace.wav"),
	# 白（ゴースト）: ベース曲の 4kHz より上に、息や風のようなさらさらした音を足し、4 小節ごとにふくらませた曲。
	# 高い音だけを足すのは、白のエンジン音（120〜1100Hz）と地雷の「ピッ」を聞こえやすくしておくため。
	"white": preload("res://assets/bgm/bgm_white_ghost.wav"),
	# 水色（スナイパー亜種）: 4 小節のうち 2 小節だけ、暗いトロンボーンのような金管が下がっていく旋律を吹き、
	# 最後の短い音に 16 分ごとのこだまを 2 回付けた曲（黄緑の曲の「1 音＋こだま 2 回」を受け継ぐ）。
	# 残りの 2 小節を休むのは、29 面で白のエンジン音（120〜1100Hz）が聞こえる間を残すため。
	"cyan": preload("res://assets/bgm/bgm_cyan_fast_sniper.wav"),
}


## data の面で流す曲。その面でいちばん新しい色に曲が決まっていなければ、ベース曲。
## 知っている色の敵が1台もいない面だけは null（無音）。
static func pick(data: StageData) -> AudioStream:
	var newest: int = -1
	for type: String in data.enemy_types:
		newest = maxi(newest, TYPE_ORDER.find(type))
	if newest < 0:
		return null
	return TRACKS.get(TYPE_ORDER[newest], STAGE_BGM)
