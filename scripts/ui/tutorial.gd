class_name Tutorial
extends Node2D
## 遊び方の練習（チュートリアル）。うごく → ねらって撃つ → 跳ね返り → 地雷 → 実戦 の5段を、1段ずつ遊んで覚える。
## 段ごとの面の形と説明は scripts/tutorial_steps.gd にある。面の中身は、本編と同じ World を使う
## （練習で覚えた弾や地雷の動きが、本編とまったく同じになるように）。
## 練習なので、残機・セーブ・リザルトはない。やられたら、その段を最初からやり直すだけ。
## 段の流れ: 説明を見せる（面は止めておく）→ 遊ぶ → できたら「できた！」→ 次の段。
## Esc でいつでもやめられ、最後の段のあとは、Enter かクリックでやめる。やめたら finished を出し、
## title_scene_path があればタイトルへ戻る。

## 練習が終わった（最後までできた、または Esc でやめた）。
signal finished(completed: bool)
## step 段目ができた。
signal step_cleared(step: int)

enum Phase { INTRO, PLAYING, CLEARED, MISSED, DONE }

const DIFFICULTY_DATA: Difficulty = preload("res://data/difficulty.tres")
const STEP_TEXT: String = "れんしゅう %d/%d　%s"
const CLEAR_TEXT: String = "できた！"
const MISS_TEXT: String = "やられた…  もう一度"
const DONE_TEXT: String = "れんしゅう完了！"
const DONE_GUIDE: String = "これで遊び方はばっちり。Enter かクリックでタイトルへもどろう"
const FOOTER_TEXT: String = "Esc: タイトルへもどる"
## 撃ってこない段の灰に、弾を撃たせない時間（秒）。段のあいだ、ずっと撃たないよう十分に長くする。
const NO_FIRE_SECONDS: float = 1.0e9
## 目印のマスに着いたとみなす、自機の中心と目印の中心の距離（px）。
const MARKER_REACH: float = 12.0
## 目印の見た目。ゆっくり明るさが変わる輪と、何番目かの数字。
## 床の木目の上でも目立つよう、黒いふちを付けた黄色の輪にし、次に行く目印は中もうすく塗る。
const MARKER_RADIUS: float = 13.0
const MARKER_WIDTH: float = 4.0
const MARKER_EDGE_WIDTH: float = 7.0
const MARKER_COLOR: Color = Color(1.0, 0.92, 0.1)
const MARKER_FILL_ALPHA: float = 0.35
const MARKER_LATER_ALPHA: float = 0.55
const MARKER_EDGE_COLOR: Color = Color(0.0, 0.0, 0.0, 0.6)
const MARKER_PULSE_SPEED: float = 4.0
const MARKER_FONT_SIZE: int = 16
const MARKER_TEXT_OFFSET: Vector2 = Vector2(-5.0, 6.0)
const MARKER_TEXT_OUTLINE: int = 4

## 段の説明を見せる時間（秒）。この間は面を止めておき、読んでから動けるようにする。
@export var intro_seconds: float = 2.5
## 「できた！」を見せる時間（秒）。
@export var clear_seconds: float = 1.2
## 「やられた…」を見せてから、同じ段をやり直すまでの時間（秒）。
@export var miss_seconds: float = 1.5
## 実戦の段で、始まってから灰が撃たない時間（秒）。本編のじゅんびタイム（仕様書 4-2）と同じ長さ。
@export var prepare_seconds: float = 1.5
## やめたときに移るタイトルのシーン。空にすると、移らずに finished だけを出す（確認用シーンのため）。
@export_file("*.tscn") var title_scene_path: String = "res://scenes/ui/title.tscn"

var world: World = null
var step: int = 0
var phase: Phase = Phase.INTRO
## 「うごく」の段で、次に行く目印の番号（markers の何番目か）。
var marker_index: int = 0

var _markers: Array[Vector2i] = []
var _pulse_time: float = 0.0

@onready var _step_label: Label = $Hud/StepLabel
@onready var _guide_label: Label = $Hud/GuidePanel/GuideLabel
@onready var _message_label: Label = $Hud/MessageLabel
@onready var _footer_label: Label = $Hud/FooterLabel
@onready var _timer: Timer = $Timer
@onready var _marker_layer: Node2D = $MarkerLayer


func _ready() -> void:
	_timer.timeout.connect(_on_timer_timeout)
	_marker_layer.draw.connect(_draw_markers)
	_footer_label.text = FOOTER_TEXT
	start_step(0)


## step_index 段目を最初から始める（やられたときのやり直しも、これを呼ぶ）。
func start_step(step_index: int) -> void:
	step = step_index
	_clear_world()
	world = World.new()
	world.name = "World"
	add_child(world)
	# 目印は面の上に描くので、面より後ろ（手前に描かれる側）へ並べる。
	move_child(_marker_layer, -1)
	world.build(TutorialSteps.make_data(step),
			DIFFICULTY_DATA.get_aim_fire_rate_scale(Difficulty.DEFAULT_LEVEL))
	world.all_players_destroyed.connect(_on_all_players_destroyed)
	world.enemy_destroyed.connect(_on_enemy_destroyed)
	if not TutorialSteps.ENEMY_FIRES[step]:
		world.hold_enemy_fire(NO_FIRE_SECONDS)
	_markers = TutorialSteps.markers(step)
	marker_index = 0
	_step_label.text = STEP_TEXT % [step + 1, TutorialSteps.STEP_COUNT, TutorialSteps.TITLES[step]]
	_guide_label.text = TutorialSteps.guide(step)
	_message_label.text = TutorialSteps.TITLES[step]
	# 説明を読むあいだは、面の中身をまるごと止める。
	world.process_mode = Node.PROCESS_MODE_DISABLED
	phase = Phase.INTRO
	_marker_layer.queue_redraw()
	_timer.start(intro_seconds)


func _process(delta: float) -> void:
	if _markers.is_empty():
		return
	_pulse_time += delta
	if phase == Phase.PLAYING and marker_index < _markers.size() and is_instance_valid(world.player):
		var target: Vector2 = StageData.cell_to_position(_markers[marker_index])
		if world.player.global_position.distance_to(target) <= MARKER_REACH:
			marker_index += 1
			Sfx.play(self, Sfx.MINE_BEEP)
			if marker_index >= _markers.size():
				_clear_step()
	_marker_layer.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	var key_event: InputEventKey = event as InputEventKey
	if key_event != null and key_event.pressed and not key_event.echo:
		if key_event.physical_keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_finish(false)
			return
		if phase == Phase.DONE and (key_event.physical_keycode == KEY_ENTER
				or key_event.physical_keycode == KEY_KP_ENTER):
			get_viewport().set_input_as_handled()
			_finish(true)
			return
	var mouse_event: InputEventMouseButton = event as InputEventMouseButton
	if phase == Phase.DONE and mouse_event != null and mouse_event.pressed:
		get_viewport().set_input_as_handled()
		_finish(true)


func _on_timer_timeout() -> void:
	match phase:
		Phase.INTRO:
			phase = Phase.PLAYING
			_message_label.text = ""
			world.process_mode = Node.PROCESS_MODE_INHERIT
			if TutorialSteps.ENEMY_FIRES[step]:
				world.hold_enemy_fire(prepare_seconds)
		Phase.CLEARED:
			if step + 1 < TutorialSteps.STEP_COUNT:
				start_step(step + 1)
			else:
				_show_done()
		Phase.MISSED:
			start_step(step)


func _on_enemy_destroyed(enemies_left: int) -> void:
	if enemies_left <= 0:
		_clear_step()


func _on_all_players_destroyed() -> void:
	# 最後の敵と自機が同時にやられたときは、できたほうを先に決めているので、やり直さない。
	if phase != Phase.PLAYING:
		return
	phase = Phase.MISSED
	world.freeze()
	_message_label.text = MISS_TEXT
	_timer.start(miss_seconds)


func _clear_step() -> void:
	if phase != Phase.PLAYING:
		return
	phase = Phase.CLEARED
	world.freeze()
	_message_label.text = CLEAR_TEXT
	Sfx.play(self, Sfx.STAGE_CLEAR)
	step_cleared.emit(step)
	_timer.start(clear_seconds)


func _show_done() -> void:
	phase = Phase.DONE
	_markers.clear()
	_marker_layer.queue_redraw()
	_message_label.text = DONE_TEXT
	_guide_label.text = TouchTexts.text(DONE_GUIDE)


func _finish(completed: bool) -> void:
	_timer.stop()
	if completed:
		UiSound.play(UiSound.Kind.DECIDE)
	finished.emit(completed)
	if not title_scene_path.is_empty():
		ScreenWipe.change_scene(self, title_scene_path)


func _clear_world() -> void:
	if world == null:
		return
	remove_child(world)
	world.queue_free()
	world = null


## 目印を描く。次に行く目印は明るく点滅させ、そのあとの目印はうすく出す（どこへ行くか先に分かるように）。
func _draw_markers() -> void:
	for index: int in range(marker_index, _markers.size()):
		var center: Vector2 = StageData.cell_to_position(_markers[index])
		var color: Color = MARKER_COLOR
		color.a = MARKER_LATER_ALPHA
		if index == marker_index:
			color.a = 0.7 + 0.3 * sin(_pulse_time * MARKER_PULSE_SPEED)
			var fill: Color = MARKER_COLOR
			fill.a = MARKER_FILL_ALPHA
			_marker_layer.draw_circle(center, MARKER_RADIUS, fill)
		_marker_layer.draw_arc(center, MARKER_RADIUS, 0.0, TAU, 32, MARKER_EDGE_COLOR, MARKER_EDGE_WIDTH)
		_marker_layer.draw_arc(center, MARKER_RADIUS, 0.0, TAU, 32, color, MARKER_WIDTH)
		_marker_layer.draw_string_outline(ThemeDB.fallback_font, center + MARKER_TEXT_OFFSET, str(index + 1),
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, MARKER_FONT_SIZE, MARKER_TEXT_OUTLINE, Color.BLACK)
		_marker_layer.draw_string(ThemeDB.fallback_font, center + MARKER_TEXT_OFFSET, str(index + 1),
				HORIZONTAL_ALIGNMENT_LEFT, -1.0, MARKER_FONT_SIZE, color)
