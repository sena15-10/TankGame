class_name StageHints
extends RefCounted
## ステージの開始表示に出すヒント（仕様書 4-2）。その面で初めて役に立つ知識を 1 行で教える。
## 面とヒントの対応をここにまとめてあるので、面を入れかえたときは、この表だけを直せばよい。

## 面の番号 → ヒント。表にない面では、何も出さない。
## 4面: 敵が 5 台に増える最初の面で、敵の弾がほかの敵に当たることが初めて起こりやすくなる。
const HINTS: Dictionary[int, String] = {
	4: "敵の弾は敵にも当たる！",
}


## stage_number 面の開始表示に出すヒント。ヒントのない面は空文字。
static func get_hint(stage_number: int) -> String:
	return HINTS.get(stage_number, "")
