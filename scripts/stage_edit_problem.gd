class_name StageEditProblem
extends RefCounted
## ステージメイクで、置けない・消せないときに、その理由を言葉で返す。
## 編集画面は、クリックしても何も起きなかったときに、この理由を下の行に出す（なぜ置けないかが分かるように）。
## 置ける・消せるとき、同じものがもう置いてあるとき、何もないマスを消そうとしたときは、空の文字を返す
## （知らせることがないため）。決まりそのものは scripts/stage_edit.gd にある。

const NONE: String = ""
const BORDER: String = "まわりの壁は変えられません"
const ON_START: String = "スタート位置の上には置けません（先に右クリックで消してください）"
const ON_ENEMY: String = "敵の上には置けません（先に右クリックで消してください）"
const ENEMY_LIMIT: String = "敵は %d 台までです"
const PLAY_NO_START: String = "テストプレイには、1P のスタート位置が必要です"
const PLAY_NO_ENEMY: String = "テストプレイには、敵が 1 台以上必要です"
## 保存にも同じ条件が要る（本編の仕組みは 1P の位置から始めるので、1P のないステージは遊べないため）。
const SAVE_NO_START: String = "保存するには、1P のスタート位置が必要です"
const SAVE_NO_ENEMY: String = "保存するには、敵が 1 台以上必要です"
## 書き出しにも同じ条件が要る（もらった人が遊べないファイルを渡さないように）。
const EXPORT_NO_START: String = "書き出すには、1P のスタート位置が必要です"
const EXPORT_NO_ENEMY: String = "書き出すには、敵が 1 台以上必要です"
## 書き出せるのは、保存したステージだけ（仕様書 8-2）。画面とファイルの中身がちがうものを、友達に渡さないように。
const EXPORT_NOT_SAVED: String = "書き出すには、先に保存してください（Ctrl+S）"
const EXPORT_CHANGED: String = "保存していない変更があります。保存してから書き出してください"
## みんなで遊ぶのに要るスタート位置の数（人数は置いたスタート位置の数で決まる。1人なら、テストプレイで遊べるため）。
const COOP_MIN_STARTS: int = 2
## みんなで遊ぶ（協力）にも、1P と敵が要る。
const COOP_NO_START: String = "みんなで遊ぶには、1P のスタート位置が必要です"
const COOP_NO_ENEMY: String = "みんなで遊ぶには、敵が 1 台以上必要です"
const COOP_ONE_START: String = "みんなで遊ぶには、スタート位置を %d つ以上置いてください（2P〜4P）" % COOP_MIN_STARTS
## まだ使えない敵の色を選ぼうとした（例: 「青は、5 面をクリアすると使えます」）。
const LOCKED_COLOR: String = "%sは、%d 面をクリアすると使えます"


## cell に part を置けない理由。
static func for_place(data: StageData, part: StageEdit.Part, cell: Vector2i) -> String:
	if not StageEdit.is_inside(cell):
		return NONE
	if StageEdit.is_border(cell):
		# 外周に木の壁を置くのは「もう置いてある」のと同じなので、知らせない。
		return NONE if part == StageEdit.Part.WALL else BORDER
	if StageEdit.part_at(data, cell) == part:
		return NONE
	if data.enemy_cells.has(cell):
		return ON_ENEMY
	return ON_START if data.player_starts.has(cell) else NONE


## cell に敵を置けない理由（どの色でも同じ）。limit は、置ける敵の台数の上限。
static func for_enemy(data: StageData, cell: Vector2i, limit: int) -> String:
	if not StageEdit.is_inside(cell):
		return NONE
	if StageEdit.is_border(cell):
		return BORDER
	if data.player_starts.has(cell):
		return ON_START
	# 敵のいるマスは、色の置きかえなので、上限でも置ける。
	if StageEdit.enemy_at(data, cell) == StageEdit.NO_ENEMY and data.enemy_cells.size() >= limit:
		return ENEMY_LIMIT % limit
	return NONE


## テストプレイを始められない理由（1人で遊ぶので、1P のスタート位置と、倒す敵が要る）。
static func for_play(data: StageData) -> String:
	if data.player_starts.is_empty() or data.player_starts[0] == StageEdit.NO_CELL:
		return PLAY_NO_START
	return PLAY_NO_ENEMY if data.enemy_cells.is_empty() else NONE


## みんなで遊ぶ（協力）を始められない理由。遊ぶ人数は、置いたスタート位置の数（仕様書 8-2「遊ぶ人数分」）。
static func for_coop_play(data: StageData) -> String:
	match for_play(data):
		PLAY_NO_START:
			return COOP_NO_START
		PLAY_NO_ENEMY:
			return COOP_NO_ENEMY
	return COOP_ONE_START if start_count(data) < COOP_MIN_STARTS else NONE


## 置いてあるスタート位置の数（1P〜4P のうち、置いていない番号は数えない）。
static func start_count(data: StageData) -> int:
	return data.player_starts.size() - data.player_starts.count(StageEdit.NO_CELL)


## data を保存できない理由。
static func for_save(data: StageData) -> String:
	match for_play(data):
		PLAY_NO_START:
			return SAVE_NO_START
		PLAY_NO_ENEMY:
			return SAVE_NO_ENEMY
	return NONE


## data を書き出せない理由。saved は一度でも保存したか、changed は保存したあとに変えたか。
## 1P・敵の条件は保存のときにも調べるので、ふつうは出ない。メモ帳で書きかえたファイルを読み込んだときのための守り。
static func for_export(data: StageData, saved: bool, changed: bool) -> String:
	if not saved:
		return EXPORT_NOT_SAVED
	if changed:
		return EXPORT_CHANGED
	match for_play(data):
		PLAY_NO_START:
			return EXPORT_NO_START
		PLAY_NO_ENEMY:
			return EXPORT_NO_ENEMY
	return NONE


## cell のものを消せない理由。
static func for_erase(cell: Vector2i) -> String:
	return BORDER if StageEdit.is_inside(cell) and StageEdit.is_border(cell) else NONE
