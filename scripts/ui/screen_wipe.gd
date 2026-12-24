class_name ScreenWipe
extends CanvasLayer
## 画面の切りかえ（仕様書 4-3）。積み木の壁が、外わくから中心へ 1 列ずつ組み上がって画面をふさぎ、
## その裏で画面を入れかえたあと、中心から外わくへ片づいて、次の画面が見える。
## ・壁は、面の壁と同じ描き方（WallPainter）で描く。画面の大きさは面と同じ 26×18 マスなので、外周の枠が
##   そのまま内がわへ積み上がったように見える。
## ・最後にふさがって最初に開くのは、まん中の横 10 × 縦 2 マス。「CLEAR」や「STAGE 5」の所なので、文字が長く読める。
## ・シーンを切りかえても消えないよう、シーンの中ではなく、いちばん上の窓（root）の下に置く。終わったら自分で消える。
## 使い方: ScreenWipe.change_scene(self, シーンのパス) か、ScreenWipe.run(self, ふさがったときに呼ぶ関数)。

enum State { CLOSING, COVERED, OPENING }

## ふさぐ時間・開く時間（秒）。面のあいだの切りかえでは、ふさぐ時間を CLEAR / MISS の表示時間の中に入れる（game.gd）。
const CLOSE_SECONDS: float = 0.24
const OPEN_SECONDS: float = 0.30
## 入れかえてから開き始めるまでのコマ数。作りたての画面の 1 コマ目は重く、止まって見えるので、ふさいだまま待つ。
const COVERED_FRAMES: int = 2
## 1 コマで進める時間の上限（秒）。読みこみで止まったあとに、開く動きが飛ばないようにする。
const MAX_STEP: float = 1.0 / 30.0
## 全体を 1 としたとき、積み木 1 個が大きくなりきるまでの割合。残りは、外がわと中の始まる時刻のずれに使う。
const BLOCK_PART: float = 0.4
## となりどうしをずらす量（列）。1 個ずつ置いているように見せる。
const STAGGER: float = 0.5
## いちばん中の積み木の順番（列）。外わくを 0 として数える。
const LAST_ORDER: float = Constants.STAGE_ROWS * 0.5 - 1.0 + STAGGER
## ふさがっている割合がこれより小さくなったら、キーとボタンを受けつける。
const INPUT_COVER: float = 0.5
## どの画面（一時停止・リザルトもふくむ）よりも手前に出す。
const LAYER: int = 100

## いま動いている切りかえ（動いていなければ null）。続けて 2 回切りかわらないようにするために覚えておく。
static var _current: ScreenWipe = null

var _state: State = State.CLOSING
## どこまでふさがっているか（0 なら何もなし、1 なら全部）。
var _cover: float = 0.0
var _covered_frames: int = 0
var _host: Node = null
var _swap: Callable = Callable()
var _board: Node2D = Node2D.new()


## 画面をふさぎ、シーン scene_path に切りかえて開く。
static func change_scene(host: Node, scene_path: String) -> void:
	var tree: SceneTree = host.get_tree()
	run(host, func() -> void:
		# 一時停止から来たときは、ふさがるまで止めたままにする（敵や弾が動いて見えないように）。
		# 切りかえられなかったときは前の画面が残るので、止まっていたなら、そのまま止めておく。
		if tree.change_scene_to_file(scene_path) == OK:
			tree.paused = false)


## 画面をふさぎ、swap（面の作り直しなど）を呼んで開く。ふさいでいる間に、もう一度呼ばれても何もしない。
## ふさがる前に host が消えたら、swap は呼ばずに開く。
## 切りかえを始められたら true（false なら swap は呼ばれない。Wi-Fi の相手に合わせる側は、あとでもう一度呼ぶ）。
static func run(host: Node, swap: Callable) -> bool:
	if not is_instance_valid(_current):
		_current = ScreenWipe.new()
		host.get_tree().root.add_child(_current)
	elif _current._state != State.OPENING:
		return false
	_current._host = host
	_current._swap = swap
	_current._state = State.CLOSING
	return true


func _init() -> void:
	layer = LAYER
	# 一時停止の画面からも使うので、止まっている間も動く。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_board.draw.connect(_draw_board)
	add_child(_board)


func _exit_tree() -> void:
	if _current == self:
		_current = null


## ふさいでいる間と、開く動きの前半は、キーとボタンを受けつけない。連打で 2 回切りかわったり、
## まだ見えていない画面のボタンを押したりしないように。マウスの動きは通す（ボタンの光り方が遅れないように）。
func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		return
	if _state != State.OPENING or _cover > INPUT_COVER:
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	var step: float = minf(delta, MAX_STEP)
	match _state:
		State.CLOSING:
			if _cover >= 1.0:
				# 全部ふさがったコマを 1 回見せてから入れかえる。
				_state = State.COVERED
				_covered_frames = 0
				if is_instance_valid(_host) and _host.is_inside_tree():
					_swap.call()
				return
			_cover = minf(_cover + step / CLOSE_SECONDS, 1.0)
		State.COVERED:
			_covered_frames += 1
			if _covered_frames >= COVERED_FRAMES:
				_state = State.OPENING
				# 新しいシーンは、この後ろに足される。入力は後ろの子から順に届くので、いちばん後ろへ移って先に受け取る。
				get_parent().move_child(self, -1)
		State.OPENING:
			_cover = maxf(_cover - step / OPEN_SECONDS, 0.0)
			if _cover <= 0.0:
				queue_free()
	_board.queue_redraw()


func _draw_board() -> void:
	var scales: Dictionary[Vector2i, float] = {}
	# 大きくなりきった積み木どうしは、面の壁と同じように、つながった 1 つの壁に見せる。
	var solid: Dictionary[Vector2i, bool] = {}
	for y: int in Constants.STAGE_ROWS:
		for x: int in Constants.STAGE_COLS:
			var cell: Vector2i = Vector2i(x, y)
			var block_scale: float = _block_scale(cell)
			if block_scale > 0.0:
				scales[cell] = block_scale
			if block_scale >= 1.0:
				solid[cell] = true
	for cell: Vector2i in scales:
		var center: Vector2 = (Vector2(cell) + Vector2(0.5, 0.5)) * float(Constants.TILE_SIZE)
		_board.draw_set_transform(center * (1.0 - scales[cell]), 0.0, Vector2.ONE * scales[cell])
		WallPainter.draw_block(_board, cell, solid, WallPainter.Style.WOOD)
	_board.draw_set_transform(Vector2.ZERO)


## cell の積み木の、いまの大きさ（0 なら無し、1 なら 1 マスいっぱい）。外がわの列ほど先に大きくなる。
func _block_scale(cell: Vector2i) -> float:
	var ring: int = mini(mini(cell.x, Constants.STAGE_COLS - 1 - cell.x), mini(cell.y, Constants.STAGE_ROWS - 1 - cell.y))
	var order: float = (float(ring) + STAGGER * float((cell.x + cell.y) % 2)) / LAST_ORDER
	var grow: float = clampf((_cover - order * (1.0 - BLOCK_PART)) / BLOCK_PART, 0.0, 1.0)
	# はじめ速く、終わりはゆっくり（手で置いたように見せる）。
	return 1.0 - (1.0 - grow) * (1.0 - grow)
