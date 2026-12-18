class_name UiSound
extends Node
## メニューとステージメイクの効果音（仕様書 11-5。assets/sfx/ui_*.wav は tools/make_ui_sounds.py で作る）。
## 木のいちばん上（root）に1つだけ置いて、ボタンや窓が足されるのを見張る。新しい画面を作っても、音のためのコードを
## 書かなくてよい。今の画面の子にしないのは、決めた音が、すぐあとの画面の切りかえで途切れないようにするため。
## ・動いた: 矢印キー・Tab・パッドで、選んでいるものが変わったとき。画面がコードから選んだ（grab_focus）ときと、
##   クリックで選択が移ったときは鳴らさない。ステージメイクの部品のような「選ぶだけ」のボタン（toggle_mode）もこの音
## ・決めた: ボタンを押したとき
## ・もどる: 「もどる」「タイトルへ」のボタン、窓の「やめる」、Esc が何かに使われたとき（一時停止から「つづける」のは、決めた）
## ・できない: 灰色で押せないボタンをクリックしたとき
## ボタンを通らない動作（ステージメイクで置いた・消した・置けなかった など）だけは、その場所から play() を呼ぶ。
## 同じフレームに重なったら、いちばん大事な1つだけを鳴らす（Kind の大きい順。「保存」を押したができなかった → できない）。

## 音を鳴らした（確認用シーンが、どの音が鳴ったかを見るため）。
signal sound_played(kind: Kind)

## 音の種類。大きいほど大事。
enum Kind { NONE, MOVE, DECIDE, BACK, DENY, ERASE, PLACE }

## 「消す」は、「置く」の音を低く・小さくして鳴らす。
const STREAMS: Dictionary[Kind, AudioStream] = {
	Kind.MOVE: Sfx.UI_MOVE, Kind.DECIDE: Sfx.UI_DECIDE, Kind.BACK: Sfx.UI_BACK, Kind.DENY: Sfx.UI_DENY,
	Kind.ERASE: Sfx.UI_PLACE, Kind.PLACE: Sfx.UI_PLACE,
}
## 音の大きさ（dB）。戦いの効果音（Sfx.play は +2dB）より小さくして、メニューが耳につかないようにする。
const VOLUME_DB: float = -4.0
const ERASE_VOLUME_DB: float = -7.0
const ERASE_PITCH: float = 0.75
## 何度も続けて鳴る音だけ、高さを少しゆらす（± の割合）。同じ音のくり返しは、機械のように聞こえるため。
const PITCH_JITTER: Dictionary[Kind, float] = {Kind.MOVE: 0.02, Kind.ERASE: 0.03, Kind.PLACE: 0.03}
## 同じ音を次に鳴らすまでの時間（秒）。キーの押しっぱなしやドラッグで、つながって鳴らないように。
const MIN_INTERVAL: Dictionary[Kind, float] = {Kind.MOVE: 0.06, Kind.DENY: 0.4, Kind.ERASE: 0.07, Kind.PLACE: 0.07}
## 置いた・消した音のすぐあと（秒）は、「できない」を鳴らさない（ドラッグの途中に、置けないマスがまじったとき）。
const DENY_WAIT: float = 0.1
## 同じ音を続けて鳴らしたときに、前の音を切らずに重ねられる数。
const MAX_POLYPHONY: int = 3
## 選んでいるものを動かす操作（Godot がはじめから持っている名前。矢印・Tab・パッドの十字と左スティック）。
const CURSOR_ACTIONS: Array[StringName] = [
	&"ui_up", &"ui_down", &"ui_left", &"ui_right", &"ui_focus_next", &"ui_focus_prev",
]
## 「決めた」ではない音にするボタンの、ノード名の書き出し（名前は、どの画面でもそろえてある）。
const BUTTON_KINDS: Dictionary[String, Kind] = {
	"BackButton": Kind.BACK, "TitleButton": Kind.BACK, "UndoButton": Kind.MOVE, "RedoButton": Kind.MOVE,
}
## 「まだ一度も鳴らしていない」を表す時刻（秒）。
const NEVER: float = -1000.0

static var _current: UiSound = null

var _players: Dictionary[Kind, AudioStreamPlayer] = {}
## 動き始めてからの時間（秒）と、音ごとの、最後に鳴らした時刻。
var _clock: float = 0.0
var _played_at: Dictionary[Kind, float] = {}
## このフレームに鳴らす音。
var _requested: Kind = Kind.NONE
## いま、選んでいるものを動かす操作を処理しているか。
var _moving_cursor: bool = false
## Esc（パッドはスタート）が押され、「だれも使わなかった」とまだ分かっていないか。
var _escape_used: bool = false
var _was_paused: bool = false


## 見張りを始める（もういれば何もしない）。はじめに開くタイトル画面の _ready で1回呼べば、どの画面でも鳴る。
static func install(tree: SceneTree) -> void:
	if is_instance_valid(_current):
		return
	_current = UiSound.new()
	_current.name = "UiSound"
	# 画面の _ready の間は root に子を足せないので、同じフレームの少しあとに足す。
	tree.root.add_child.call_deferred(_current)


## ボタンを通らない動作の音を鳴らす。タイトルを通らずに開いた画面（確認用シーンなど）では、何もしない。
static func play(kind: Kind) -> void:
	if is_instance_valid(_current):
		_current._request(kind)


func _init() -> void:
	# 一時停止の画面のボタンでも鳴るように。
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	# 入力は後ろの子から順に届く。いちばん前に置くと、だれも使わなかった Esc だけが _unhandled_input まで来る。
	get_parent().move_child.call_deferred(self, 0)
	for kind: Kind in STREAMS:
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.stream = STREAMS[kind]
		player.volume_db = ERASE_VOLUME_DB if kind == Kind.ERASE else VOLUME_DB
		player.max_polyphony = MAX_POLYPHONY
		# 設定画面の「効果音」の音量が効くよう、効果音の通り道（SFX バス）に流す。
		player.bus = GameSettings.BUS_SFX
		add_child(player)
		_players[kind] = player
	get_tree().node_added.connect(_watch)
	get_tree().root.gui_focus_changed.connect(_on_focus_changed)
	# ここに来る前に作られた画面のボタンも見張る（窓の OK・やめるは、内側のノードなので true で数える）。
	_watch_children(get_tree().root)


## ゲームを閉じるときは、音を手放す（鳴っている途中の音を持ったまま終わらないように。bgm_layers.gd と同じ）。
func _exit_tree() -> void:
	for player: AudioStreamPlayer in _players.values():
		player.stop()
		player.stream = null


## kind の音が、いま鳴っているか（確認用シーンで調べる）。
func is_playing(kind: Kind) -> bool:
	return _players[kind].playing


func _process(delta: float) -> void:
	_clock += delta
	if _escape_used:
		# 止まっていたのに動き出したなら「つづける」。それ以外は、止める・閉じる・もどるに使われた。
		_request(Kind.DECIDE if _was_paused and not get_tree().paused else Kind.BACK)
	if _requested != Kind.NONE:
		_sound(_requested)
	_requested = Kind.NONE
	_moving_cursor = false
	_escape_used = false


func _input(event: InputEvent) -> void:
	_note_cursor_action(event)
	if _is_escape(event):
		_escape_used = true
		_was_paused = get_tree().paused


## ここまで届いた入力は、ほかのどのノードも使わなかったもの。
func _unhandled_input(event: InputEvent) -> void:
	if _is_escape(event):
		_escape_used = false


func _request(kind: Kind) -> void:
	_requested = maxi(_requested, kind) as Kind


func _sound(kind: Kind) -> void:
	if _seconds_since(kind) < MIN_INTERVAL.get(kind, 0.0):
		return
	if kind == Kind.DENY and minf(_seconds_since(Kind.PLACE), _seconds_since(Kind.ERASE)) < DENY_WAIT:
		return
	_played_at[kind] = _clock
	var jitter: float = PITCH_JITTER.get(kind, 0.0)
	_players[kind].pitch_scale = (ERASE_PITCH if kind == Kind.ERASE else 1.0) * randf_range(1.0 - jitter, 1.0 + jitter)
	_players[kind].play()
	sound_played.emit(kind)


func _seconds_since(kind: Kind) -> float:
	return _clock - _played_at.get(kind, NEVER)


func _watch(node: Node) -> void:
	if node is BaseButton:
		var button: BaseButton = node as BaseButton
		_connect_once(button.pressed, _on_button_pressed.bind(button))
		_connect_once(button.gui_input, _on_button_gui_input.bind(button))
	elif node is ItemList:
		_connect_once((node as ItemList).item_selected, _request.bind(Kind.MOVE).unbind(1))
		_connect_once((node as ItemList).item_activated, _request.bind(Kind.DECIDE).unbind(1))
	elif node is Window and node != get_tree().root:
		_watch_window(node as Window)


## 窓（保存の確かめなど）の中の入力と選択は、root とは別に届く。
func _watch_window(window: Window) -> void:
	_connect_once(window.window_input, _note_cursor_action)
	_connect_once(window.gui_focus_changed, _on_focus_changed)
	if window is AcceptDialog:
		# Enter や Esc で閉じたときも鳴るよう、ボタンだけでなく、窓の合図でも鳴らす。
		_connect_once((window as AcceptDialog).confirmed, _request.bind(Kind.DECIDE))
		_connect_once((window as AcceptDialog).canceled, _request.bind(Kind.BACK))
	elif window is PopupMenu:
		_connect_once((window as PopupMenu).id_focused, _request.bind(Kind.MOVE).unbind(1))
		_connect_once((window as PopupMenu).id_pressed, _request.bind(Kind.DECIDE).unbind(1))
		# 開いたメニューの Esc は、メニューが先に使って閉じるので、root の _input に届かない。ここで見る。
		_connect_once(window.window_input, _on_popup_input)


func _watch_children(node: Node) -> void:
	for child: Node in node.get_children(true):
		_watch(child)
		_watch_children(child)


## 並びの付けかえ（reparent）でも node_added は来るので、2回つながないようにする。
static func _connect_once(source: Signal, target: Callable) -> void:
	if not source.is_connected(target):
		source.connect(target)


func _on_button_pressed(button: BaseButton) -> void:
	for prefix: String in BUTTON_KINDS:
		if String(button.name).begins_with(prefix):
			_request(BUTTON_KINDS[prefix])
			return
	_request(Kind.MOVE if button.toggle_mode else Kind.DECIDE)


## 押せないボタンは pressed を出さないので、クリックされたことを直接調べる。
func _on_button_gui_input(event: InputEvent, button: BaseButton) -> void:
	var click: InputEventMouseButton = event as InputEventMouseButton
	if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and button.disabled:
		_request(Kind.DENY)


func _on_focus_changed(_control: Control) -> void:
	# 選択は入力を処理している間に変わるので、動かす操作の途中かを見れば、コードからの grab_focus() と分けられる。
	if _moving_cursor:
		_request(Kind.MOVE)


func _on_popup_input(event: InputEvent) -> void:
	if _is_escape(event):
		_request(Kind.BACK)


func _note_cursor_action(event: InputEvent) -> void:
	_moving_cursor = false
	for action: StringName in CURSOR_ACTIONS:
		# キーを押したままでくり返し動くときも鳴らす（true は、くり返しの入力も数える）。
		if event.is_action_pressed(action, true):
			_moving_cursor = true


static func _is_escape(event: InputEvent) -> bool:
	if not event.is_pressed() or event.is_echo():
		return false
	var key: InputEventKey = event as InputEventKey
	if key != null:
		return key.physical_keycode == KEY_ESCAPE
	var button: InputEventJoypadButton = event as InputEventJoypadButton
	return button != null and button.button_index == JOY_BUTTON_START
