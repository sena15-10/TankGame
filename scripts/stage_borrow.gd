class_name StageBorrow
extends RefCounted
## ステージメイクの「元のステージを借りる」。本編の面（stages/stage_XX.json）を読んで、編集画面で直せる形の写しにする。
## 例: 23面を借りる → 敵を1台足す → 「23面のアレンジ」として、自作ステージに保存する。
## 本編のファイル（stages/）は読むだけで、決して書きかえない。保存は、いつも自作ステージのフォルダに「新しく」する。
## 本編の地形は、自作ステージと同じ記号（# ~ = . P）だけでできているので、そのまま編集画面に出せる
## （本編にしかない特別な壁はない。T13 なども、木の壁・赤い壁・穴の組み合わせ）。

## 借りたステージに付ける、はじめの名前（例: 「23面のアレンジ」）。保存するときに変えられる。
const COPY_NAME: String = "%d面のアレンジ"
## 敵の配置は「ふつう」の難易度のものを使う（どの面にも必ず書いてあるため。仕様書 8章）。
const DIFFICULTY: Difficulty.Level = Difficulty.Level.NORMAL


## 本編の stage_number 面を、編集用の写しにして返す。読めないときは null。
## ・スタート位置は、編集画面と同じく4つぶん持たせる（書いていない番号は「まだ置いていない」）
## ・床は、その面と同じ床を「選んだ」ことにする（自作ステージには面の番号がないので、番号まかせにできないため）。
##   壁は選ばずに、床に合わせる（41〜50面ならコンクリートの床なので、黒い壁になる。本編と同じ見た目）
static func make_copy(stage_number: int) -> StageData:
	var path: String = StageLoader.stage_path(stage_number)
	if not FileAccess.file_exists(path):
		return null
	var loaded: StageData = StageLoader.load_stage(path, DIFFICULTY)
	if loaded == null:
		return null
	var copy: StageData = StageEditHistory.copy(loaded)
	copy.stage_number = 0
	copy.terrain_name = ""
	copy.floor_area = FloorPainter.area_of(stage_number)
	copy.wall_style = StageData.NO_WALL_STYLE
	while copy.player_starts.size() < StageEdit.START_PARTS.size():
		copy.player_starts.append(StageEdit.NO_CELL)
	copy.player_cell = copy.player_starts[0]
	return copy


## 借りたステージの、はじめの名前。
static func copy_name(stage_number: int) -> String:
	return COPY_NAME % stage_number
