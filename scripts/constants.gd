class_name Constants
extends RefCounted
## ゲーム全体で使う定数。

const TILE_SIZE: int = 32
const STAGE_COLS: int = 26
const STAGE_ROWS: int = 18

# 2D物理レイヤー（ビットマスク）。project.godot の [layer_names] と同じ並び。
# 番号は AGENTS.md の「6. 当たり判定レイヤー」で決まっているので、無断で変えない。
const LAYER_WALL: int = 1 << 0
const LAYER_PLAYER: int = 1 << 1
const LAYER_ENEMY: int = 1 << 2
const LAYER_BULLET: int = 1 << 3
const LAYER_MINE: int = 1 << 4
const LAYER_HOLE: int = 1 << 5

## ステージファイルで使える敵の種類の名前と、画面に出す色の名前（stages/README.txt と同じ）。
const ENEMY_LABELS: Dictionary[String, String] = {
	"gray": "灰",
	"brown": "茶",
	"blue": "青",
	"yellow": "黄",
	"lime": "黄緑",
	"orange": "橙",
	"purple": "紫",
	"red": "赤",
	"white": "白",
	"black": "黒",
	"cyan": "水色",
	"graybrown": "灰＋茶",
	"pink": "ピンク",
	"gold": "金",
	"darkred": "ダークレッド",
}
## 敵の種類の名前を、初登場の順（仕様書 6-1）に並べたもの。後ろほど新しくて強い。
## 協力プレイで足す弱い色（CoopEnemies）と、BGM で鳴らすいちばん新しい色（BgmLayers）が、ここを見る。
## 新しい色を作ったら、ENEMY_LABELS と一緒にここへも足す。
const ENEMY_ORDER: Array[String] = [
	"gray", "brown", "blue", "yellow", "lime", "purple", "red", "black", "white", "orange", "cyan", "graybrown",
	"pink", "gold", "darkred",
]
