class_name ExtraRoadStyle
extends RefCounted
## エクストラステージ（EX-1〜EX-10）だけの床と赤い壁の見た目。床は戦いでこわれた道路、赤い壁は道路工事のバリケード。
## 本編の10面ごとの床（FloorPainter.FLOOR_TEXTURES）とは別に置く。あの一覧はステージメイクの「床」にもそのまま出て、
## 51面より先の床も「一覧の最後」と決めているので、足すとエクストラ以外の見た目まで変わってしまうため。
## 木の壁（#）は、床の番号が WallDarkStyle.FIRST_AREA より大きいので、41〜50面と同じ黒い壁になる。
## 描くだけの道具で、当たり判定には関わらない。床のくぼみは絵だけで、戦車も弾もそのまま通れる（穴は今までどおり黒い丸）。

## StageData.floor_area に入れる、この床の番号。本編の床が増えても重ならないよう、離れた番号にする。
const FLOOR_AREA: int = 100

## 床（512×512）と赤い壁（256×256）の画像。どちらもつなぎ目なし。作り方は tools/make_extra_textures.py。
const FLOOR_TEXTURE: Texture2D = preload("res://assets/textures/floor_road.png")
const BARRICADE_TEXTURE: Texture2D = preload("res://assets/textures/wall_barricade.png")
## 図形で描くとき（画像を使わないとき）の、床の地の色。画像の床の色に合わせる。
const FLOOR_COLOR: Color = Color(0.37, 0.39, 0.45)

## 赤い壁の色。「赤い壁は地雷で壊せる」がそのまま通じるよう、本編のレンガに近い赤にする。
const BARRICADE_TOP_COLOR: Color = Color(0.80, 0.20, 0.15)
const BARRICADE_SIDE_COLOR: Color = Color(0.46, 0.11, 0.09)
const BARRICADE_EDGE_COLOR: Color = Color(0.28, 0.08, 0.07)
const BARRICADE_HIGHLIGHT_COLOR: Color = Color(0.95, 0.50, 0.40)


## この面を、エクストラの見た目で描くか。
static func applies_to(data: StageData) -> bool:
	return data.floor_area == FLOOR_AREA
