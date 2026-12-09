extends Node2D
## 壁の立体感と影の確認用（仕様書 11-4）。いろいろな形に並べた木の壁（#）と赤い壁（~）、穴（=）を置く。
## 見るところ:
## - 壁の上の面が明るく、下が床のマスだけ、下側に暗い「横の面」がある
## - 壁の右下に、少しずれた影が床に落ちている（影どうしが重なって濃くなっていない）
## - つながった壁は1つのかたまりに見え、木の壁には積み木の継ぎ目、赤い壁にはレンガ模様がある
## - 地雷（右クリック/スペース）で赤い壁を壊すと、そのマスの影が消え、上の木の壁に横の面が出る
## R キーでやり直す。敵はいない。

const STAGE_LINES: PackedStringArray = [
	"##########################",
	"#........................#",
	"#..#....###.....~~~......#",
	"#..#....#.#.....~#~......#",
	"#..#....###.....~~~......#",
	"#........................#",
	"#.....#..........#.......#",
	"#.....~...====...~.......#",
	"#..P..#...====...~.......#",
	"#.....~..........#.......#",
	"#........................#",
	"#..~~~~~~.......######...#",
	"#...............#....#...#",
	"#..######.......#.~~.#...#",
	"#..#....#.......#....#...#",
	"#........................#",
	"#........................#",
	"##########################",
]

var _world: World = null
var _label: Label = null


func _ready() -> void:
	var hud: CanvasLayer = CanvasLayer.new()
	add_child(hud)
	_label = Label.new()
	_label.position = Vector2(8.0, 4.0)
	_label.text = "壁の立体感と影の確認  [右クリック/スペース] 地雷で赤い壁を壊す  [R] やり直し"
	hud.add_child(_label)
	_start()


func _unhandled_key_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo \
			and key_event.physical_keycode == KEY_R:
		_start()


func _start() -> void:
	var data: StageData = StageLoader.parse("\n".join(STAGE_LINES), "test_wall_depth")
	if data == null:
		return
	if _world != null:
		remove_child(_world)
		_world.queue_free()
	_world = World.new()
	add_child(_world)
	_world.build(data)
