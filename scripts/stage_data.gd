class_name StageData
extends RefCounted
## ステージファイルと地形ファイルから読み込んだ1面分のデータ。座標はマス単位（左上が 0,0）。

## floor_area で「床を選んでいない（面の番号から決める）」を表す値。
const NO_FLOOR: int = -1
## wall_style で「壁を選んでいない（床か面の番号から決める）」を表す値。
const NO_WALL_STYLE: int = -1

## ステージファイルの "stage"（面の番号）。地形だけを読んだときは 0。
var stage_number: int = 0
## 使っている地形ファイルの名前（例: "T8_b"）。地形だけを読んだときは空。
var terrain_name: String = ""
## 床の種類（FloorPainter.FLOOR_TEXTURES の番号）。NO_FLOOR（-1）なら、面の番号から決める（本編の面）。
## ステージメイクで床を選んだときと、エクストラステージ（ExtraRoadStyle.FLOOR_AREA）だけ 0 以上にする。
var floor_area: int = NO_FLOOR
## 木の壁（#）の見た目（WallDarkStyle.WALL_STYLE_KEYS の番号。0 ふつうの壁、1 黒い壁）。
## NO_WALL_STYLE（-1）なら、床（選んでいなければ面の番号）に合わせる（本編の面と、壁を選ぶ前に保存したステージ）。
## ステージメイクで「床は畳、壁は黒」のように、床と別に選んだときだけ 0 以上にする。
var wall_style: int = NO_WALL_STYLE
## 木の壁（#）のマス。
var wall_cells: Array[Vector2i] = []
## 赤い壁（~）のマス。地雷の爆風で壊れる。
var breakable_cells: Array[Vector2i] = []
## 穴（=）のマス。弾は通り、戦車は通れない。
var hole_cells: Array[Vector2i] = []
## 1Pのスタート位置。ステージファイルの player_starts の1番目（なければ地形ファイルの P）。
var player_cell: Vector2i = Vector2i.ZERO
## 1P〜4Pのスタート位置（ステージファイルの player_starts）。
## 2P〜4Pは協力プレイ用で、今は読み込んで持っておくだけ。
var player_starts: Array[Vector2i] = []
## 敵の種類の名前（"gray" など）と位置。同じ番号どうしが1台ぶん。
var enemy_types: Array[String] = []
var enemy_cells: Array[Vector2i] = []


## マスの中心をピクセル座標で返す。
static func cell_to_position(cell: Vector2i) -> Vector2:
	return (Vector2(cell) + Vector2(0.5, 0.5)) * float(Constants.TILE_SIZE)


## 戦車を置けるマス（床）か。木の壁・赤い壁・穴でなければ床とみなす。
func is_floor(cell: Vector2i) -> bool:
	return not (wall_cells.has(cell) or breakable_cells.has(cell) or hole_cells.has(cell))


## 開始マスが cells に入っている敵を外す（ミスのあとのやり直しで、倒れた敵を置かないため。仕様書 4-2）。
## enemy_types と enemy_cells は同じ番号どうしが1台ぶんなので、両方から同じ番号を外す。
## 後ろから見ていくのは、外したあとに、まだ見ていない番号がずれないようにするため。
func remove_enemies_at(cells: Array[Vector2i]) -> void:
	for index: int in range(enemy_cells.size() - 1, -1, -1):
		if cells.has(enemy_cells[index]):
			enemy_types.remove_at(index)
			enemy_cells.remove_at(index)
