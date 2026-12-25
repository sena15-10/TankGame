class_name Player
extends Tank
## 自機。1P は WASD で8方向に動き、砲台は常にマウスカーソルを向く。左クリックで撃ち、右クリックかスペースで地雷を置く。
## 2P からはゲームパッドで動かす（左スティックで移動、右スティックで照準、Rトリガーで撃つ、Aボタンで地雷）。
## キーやパッドは PlayerInput が読み、自機はその中身だけを見て動く（scripts/player_input.gd）。

## 2P〜4P の色（仕様書 8-1: 2P 桃、3P 金色、4P 紺）。1P は stats（data/player_stats.tres）の色のまま。
const PLAYER_COLORS: Dictionary[int, Color] = {
	2: Color(0.95, 0.45, 0.7),
	3: Color(0.9, 0.75, 0.2),
	4: Color(0.15, 0.2, 0.5),
}
## 頭上の「1P」などの表示の、戦車の中心からの位置（px）と文字の大きさ。
const NUMBER_LABEL_OFFSET: Vector2 = Vector2(-16.0, -34.0)
const NUMBER_LABEL_WIDTH: float = 32.0
const NUMBER_LABEL_FONT_SIZE: int = 12

## 何番目の人か（1 から）。色と、PlayerInput を作るときの操作の割り当てに使う。
@export var player_number: int = 1
## 頭上に「1P」などを出すか。複数人で遊ぶときだけ World が true にする（1人のときは見た目を変えない）。
@export var show_number_label: bool = false

## この自機の操作。空のまま置かれたら、player_number から作る。オンラインにするときは、
## ネットから届いた操作を入れる別の PlayerInput をここに入れる。
var input: PlayerInput = null

@onready var _aim_line: AimLine = $AimLine

## 確認用の無敵。true のあいだは、弾や地雷の爆発が当たっても撃破されない。
## 面の最後まで倒れずに確かめるためのもので、エディタから動かしたときだけ game.gd の F2 キーで入れる
## （書き出したゲームでは入らないので、仕様書 4-2 の一撃ルールは変わらない）。
var invincible: bool = false


func _ready() -> void:
	super()
	collision_layer = Constants.LAYER_PLAYER
	# 穴（LAYER_HOLE）もマスクに入れて、戦車が穴で止まるようにする。
	# 自機（LAYER_PLAYER）も入れて、複数人プレイの味方どうしも、敵の戦車どうしと同じくぶつかって止まるようにする（仕様書 8-1）。
	collision_mask = (Constants.LAYER_WALL | Constants.LAYER_PLAYER | Constants.LAYER_ENEMY | Constants.LAYER_BULLET
			| Constants.LAYER_HOLE)
	if input == null:
		input = PlayerInput.for_player(player_number)
	update_aim_line()
	if PLAYER_COLORS.has(player_number):
		_body_sprite.modulate = PLAYER_COLORS[player_number]
		_turret_sprite.modulate = PLAYER_COLORS[player_number]
		# Wi-Fi の 2P はマウスや指で狙うので、エイム線が出る。1P の青のままだと、自分の線に見えないため。
		_aim_line.dot_color = PLAYER_COLORS[player_number]
	if show_number_label:
		_add_number_label()


func _physics_process(delta: float) -> void:
	input.read(self)
	update_aim_line()
	move_tank(input.move, delta)
	if not input.aim_direction.is_zero_approx():
		aim_turret_at(global_position + input.aim_direction)
	update_fire_cooldown(delta)
	# 押しっぱなしでも、射撃の間隔ごとに撃ち続ける。
	if input.fire_held:
		try_fire()
	if input.mine_pressed:
		try_place_mine()


## エイム線はマウスカーソルまでのびる線なので、マウスで狙っている間だけ出す。
## パッドで狙っている人に出すと、その人の狙いと関係のない、カーソルへの線になってしまうため。
func update_aim_line() -> void:
	_aim_line.visible = input.is_aiming_with_mouse()


## 自分の弾には、自分の色（戦車・エイム線と同じ色）の目印を付ける。だれの弾かを見分けられるように（仕様書 5-2）。
func get_bullet_aura_color() -> Color:
	return PLAYER_COLORS.get(player_number, stats.body_color) as Color


## 頭上に「1P」などを出す。だれがどの戦車か、色だけでなく文字でも分かるようにする（仕様書 8-1）。
func _add_number_label() -> void:
	var label: Label = Label.new()
	label.name = "NumberLabel"
	label.text = "%dP" % player_number
	label.position = NUMBER_LABEL_OFFSET
	label.size = Vector2(NUMBER_LABEL_WIDTH, 0.0)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", NUMBER_LABEL_FONT_SIZE)
	label.add_theme_color_override(&"font_color", PLAYER_COLORS.get(player_number, stats.body_color))
	label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	label.add_theme_constant_override(&"outline_size", 3)
	add_child(label)


## 無敵のときは撃破されない。当たった弾は弾の側（自分からぶつかったときは move_tank）で消すので、
## ここでは何もしなくてよい。
func take_hit() -> void:
	if invincible:
		return
	super()
