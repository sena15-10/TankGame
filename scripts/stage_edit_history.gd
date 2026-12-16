class_name StageEditHistory
extends RefCounted
## ステージメイクの「元に戻す（Ctrl+Z）」と「やり直す（Ctrl+Y）」のための記録。
## 1回の操作（ボタンを押してから離すまで。ドラッグで何マス置いても1回）ごとに、操作の前のステージの写しを持つ。
## 例: 右ドラッグで壁を10マス消しすぎても、Ctrl+Z を1回押せば、10マスまとめて元にもどる。

## 覚えておく回数。これより古いものから捨てる（写しは小さいが、際限なく増やさないため）。
const MAX_STEPS: int = 100

var _undo: Array[StageData] = []
var _redo: Array[StageData] = []


## これから data を変える前に呼ぶ（data の写しを、元に戻す先として覚える）。新しく変えたので、やり直しは消す。
func record(data: StageData) -> void:
	_undo.append(copy(data))
	if _undo.size() > MAX_STEPS:
		_undo.pop_front()
	_redo.clear()


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


## 1つ前のステージを返す（current は、やり直す先として覚える）。戻せないときは null。
func undo(current: StageData) -> StageData:
	if _undo.is_empty():
		return null
	_redo.append(copy(current))
	return _undo.pop_back()


## 元に戻す前のステージを返す（current は、また元に戻せるよう覚える）。やり直せないときは null。
func redo(current: StageData) -> StageData:
	if _redo.is_empty():
		return null
	_undo.append(copy(current))
	return _redo.pop_back()


## 記録を全部消す（別のステージを開いたとき。前のステージに戻ってしまわないように）。
func clear() -> void:
	_undo.clear()
	_redo.clear()


## data の写し（編集で変わるものを全部）。まだ置いていないスタート位置（NO_CELL）も、そのまま写す。
static func copy(data: StageData) -> StageData:
	var result: StageData = StageData.new()
	result.stage_number = data.stage_number
	result.terrain_name = data.terrain_name
	result.floor_area = data.floor_area
	result.wall_style = data.wall_style
	result.wall_cells = data.wall_cells.duplicate()
	result.breakable_cells = data.breakable_cells.duplicate()
	result.hole_cells = data.hole_cells.duplicate()
	result.player_cell = data.player_cell
	result.player_starts = data.player_starts.duplicate()
	result.enemy_types = data.enemy_types.duplicate()
	result.enemy_cells = data.enemy_cells.duplicate()
	return result
