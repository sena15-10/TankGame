class_name MyStageSetPlay
extends Node
## ステージ集の「遊ぶ」を押してから、始まるまでの流れ（仕様書 8-2「ステージ集」）: ①どこから → ②人数 → 始まる。
## ステージ集の一覧（MyStageSetPage）と、作る画面（MyStageSetEditor）の「遊ぶ」の両方で使う。
## ・①は、いちばん先まで着いた面が 2面目より先のときだけ聞く（えらぶ窓 MyChoiceDialog）。着いた面から始めると、
## 　残機は最初の数にもどる。最後の面までクリアしたあとは、「1面目から」を初めに選んでおく
## ・②は、2人以上で遊べるときだけ聞く（PlayerSelect。入っている全部の面で遊べる人数まで）。Esc で①へもどる

## どこから・何人で遊ぶかが決まった。stage_number は始める面（1 から）。
signal play_selected(path: String, stage_number: int, player_count: int)
## 人数の画面を出した・閉じた（出している間、後ろの画面を隠してもらう）。
signal cover_changed(covered: bool)

const PLAYER_SELECT_SCENE: PackedScene = preload("res://scenes/ui/player_select.tscn")
const WHERE_TITLE: String = "どこから始める？"
const WHERE_NOTE_FORMAT: String = "%d面目から始めると、残機は %d にもどります"
const FROM_FORMAT: String = "%d面目から"

var _choice: MyChoiceDialog = null
## 人数をえらぶ画面（はじめて使うときに作る）。
var _player_select: PlayerSelect = null
var _path: String = ""
var _stage_number: int = GameStart.FIRST_STAGE
## ①を聞いたか（人数の画面で Esc を押したとき、①へもどるか、元の画面へもどるかを決める）。
var _asked_where: bool = false
var _reask: Callable = Callable()


func _init(choice: MyChoiceDialog) -> void:
	name = "StageSetPlay"
	_choice = choice


## いま、この流れの画面（えらぶ窓か、人数の画面）を出しているか。
func is_busy() -> bool:
	return _choice.visible or (_player_select != null and _player_select.visible)


## 流れをやめて、画面を閉じる（タッチに変わったときなど）。
func cancel() -> void:
	_choice.hide()
	if _player_select != null and _player_select.visible:
		_player_select.hide()
		cover_changed.emit(false)


## path のステージ集 stage_set を遊ぶ流れを始める。reached は着いた面、cleared は最後の面までクリアしたか、
## max_players は遊べる人数。
func start(path: String, stage_set: StageSet, reached: int, cleared: bool, max_players: int) -> void:
	_path = path
	_asked_where = reached > GameStart.FIRST_STAGE
	if not _asked_where:
		_choose_players(GameStart.FIRST_STAGE, max_players)
		return
	_reask = start.bind(path, stage_set, reached, cleared, max_players)
	_choice.ask(WHERE_TITLE, WHERE_NOTE_FORMAT % [reached, stage_set.start_lives],
			[FROM_FORMAT % reached, FROM_FORMAT % GameStart.FIRST_STAGE] as Array[String], 1 if cleared else 0,
			func(index: int) -> void:
				_choose_players(reached if index == 0 else GameStart.FIRST_STAGE, max_players))


func _choose_players(stage_number: int, max_players: int) -> void:
	_stage_number = stage_number
	if max_players <= GameStart.MIN_PLAYERS:
		play_selected.emit(_path, stage_number, GameStart.MIN_PLAYERS)
		return
	if _player_select == null:
		_player_select = PLAYER_SELECT_SCENE.instantiate() as PlayerSelect
		# 作ったステージは、相手のスマホや PC にはないので、Wi-Fi では遊べない（仕様書 8-1）。
		_player_select.offers_wifi = false
		_player_select.players_selected.connect(_on_players_selected)
		_player_select.cancelled.connect(_on_players_cancelled)
		get_parent().add_child(_player_select)
	_player_select.max_players = max_players
	cover_changed.emit(true)
	_player_select.open(GameStart.player_count)


func _on_players_selected(count: int) -> void:
	cover_changed.emit(false)
	play_selected.emit(_path, _stage_number, count)


func _on_players_cancelled() -> void:
	cover_changed.emit(false)
	if _asked_where:
		_reask.call()
