class_name RunTitles
extends RefCounted
## 通しの記録（RunRecord）につける称号。「つづきから」を使わずに、何面クリアできたかで決まる。
## 名前は仮なので、ここだけ書きかえれば、タイトル画面にもリザルト画面にも同じ名前が出る。
## 例: 23 面でゲームオーバー → 22 面クリア → 20 面以上なので「伍長」。50 面をすべてクリア → 「英雄」。

## 何面クリアするごとに、称号が 1 つ上がるか。
const STAGES_PER_RANK: int = 5
## クリアした面の数を STAGES_PER_RANK で割った数の順に並べる（0〜4 面は 1 番目、5〜9 面は 2 番目…）。
## 並びより先まで進んだとき（面を増やしたとき）は、いちばん最後の名前にする。
const RANK_NAMES: Array[String] = [
	"見習い",  # 0〜4 面クリア
	"二等兵",  # 5 面〜
	"一等兵",  # 10 面〜
	"上等兵",  # 15 面〜
	"伍長",  # 20 面〜
	"軍曹",  # 25 面〜
	"曹長",  # 30 面〜
	"少尉",  # 35 面〜
	"中尉",  # 40 面〜
	"大尉",  # 45 面〜
]
## 最後の面までクリアしたときだけの称号。面の数で決めないのは、面の数がちがうエクストラでも同じに使えるようにするため。
const ALL_CLEAR_NAME: String = "英雄"


## クリアした面の数 cleared_stages と、最後の面までクリアしたか all_clear から、称号の名前を返す。
static func name_for(cleared_stages: int, all_clear: bool) -> String:
	if all_clear:
		return ALL_CLEAR_NAME
	var index: int = clampi(floori(float(maxi(cleared_stages, 0)) / float(STAGES_PER_RANK)), 0, RANK_NAMES.size() - 1)
	return RANK_NAMES[index]
