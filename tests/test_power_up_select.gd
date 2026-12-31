extends Control
## 「強化あり」のカードを選ぶ画面の確認用（仕様書 4-8）。次のことを自動で調べて OK / NG を出したあと、
## パーツをたくさん持って40面をクリアしたときの画面を出したままにする（←→ と Enter、マウスで選べる。選ぶと、もう一度出る）:
## ・枚数: 25面までは3枚、30面からは残機のカードを足して4枚。残機が9のときは、残機のカードを出さない
## ・すぐ押せない: 開いてすぐは決まらず、少したつと決まる
## ・知らせる名前: 選んだカードの名前が届き、画面が閉じる
## ・はみ出し: 4枚ならべても、画面からはみ出さない
## ・いちばん多いとき: パーツとおまけをたくさん持っていても、縦にはみ出さない

const SCREEN_SIZE: Vector2 = Vector2(832.0, 576.0)
const CANDIDATES: Array[StringName] = [PowerUps.BOUNCE_BULLET, PowerUps.MORE_MINES, PowerUps.FAST_TANK]

var _select: PowerUpSelect = null
var _last: StringName = &""
var _results: PackedStringArray = PackedStringArray()
var _failed: bool = false
var _power_ups: PowerUps = PowerUps.new()


func _ready() -> void:
	_power_ups.add(PowerUps.BOUNCE_BULLET)
	_power_ups.add(PowerUps.FAST_BULLET)
	_select = PowerUpSelect.new()
	_select.selected.connect(func(id: StringName) -> void: _last = id)
	add_child(_select)
	_open(0)
	var three: int = _select.cards().size()
	_open(2)
	_check("枚数", three == 3 and _select.cards().size() == 4)
	_select.cards()[3].pressed.emit()
	var locked: bool = _last == &"" and _select.visible
	await get_tree().create_timer(PowerUpSelect.LOCK_SECONDS + 0.2).timeout
	var inside: bool = true
	for card: PowerUpCard in _select.cards():
		inside = inside and Rect2(Vector2.ZERO, SCREEN_SIZE).encloses(card.get_global_rect())
	_check("はみ出し", inside)
	_select.cards()[3].pressed.emit()
	_check("すぐ押せない", locked and _last != &"")
	_check("知らせる名前", _last == PowerUpSelect.LIFE_ID and not _select.visible)
	_open_full()
	await get_tree().process_frame
	await get_tree().process_frame
	_check("いちばん多いとき", _select._content.get_combined_minimum_size().y <= SCREEN_SIZE.y)
	print("カードを選ぶ画面の確認: " + " / ".join(_results))
	print("結果: " + ("NG" if _failed else "全部 OK"))
	_select.selected.connect(func(_id: StringName) -> void: _open.call_deferred(2))


## いちばん多く持っているとき（45面近く）。おまけの知らせも出しておく。
func _open_full() -> void:
	for id: StringName in [PowerUps.MORE_MINES, PowerUps.FAST_TANK, PowerUps.SNIPE_SCAN, PowerUps.FULL_MAGAZINE,
			PowerUps.RETURN_GUARD, PowerUps.AEGIS_BARRIER]:
		_power_ups.add(id)
	_power_ups.extras.assign([PowerUps.LUCKY_CLOVER, PowerUps.SLIM_BODY, PowerUps.GHOST_EYE, PowerUps.MINE_SCOPE])
	_select.open(40, _power_ups, [PowerUps.FAST_TANK, PowerUps.HEAVY_BULLET, PowerUps.PIERCE_CANNON] as Array[StringName],
			4, 0, 2, PowerUps.MINE_SCOPE)


func _open(life_card: int) -> void:
	_select.open(30 if life_card > 0 else 5, _power_ups, CANDIDATES, 4, 0 if life_card > 0 else 1, life_card)


func _check(check_name: String, ok: bool) -> void:
	_results.append("%s %s" % [check_name, "OK" if ok else "NG"])
	_failed = _failed or not ok
