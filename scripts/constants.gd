class_name Constants
extends RefCounted
## ゲーム全体で使う定数。

const TILE_SIZE: int = 32
const STAGE_COLS: int = 22
const STAGE_ROWS: int = 16

# 2D物理レイヤー（ビットマスク）。project.godot の [layer_names] と同じ並び。
# AGENTS.md が無いための仮の割り当て。番号を変えるときはここと project.godot だけを直す。
const LAYER_WALL: int = 1 << 0
const LAYER_PLAYER: int = 1 << 1
const LAYER_ENEMY: int = 1 << 2
const LAYER_BULLET: int = 1 << 3
const LAYER_MINE: int = 1 << 4
const LAYER_HOLE: int = 1 << 5
