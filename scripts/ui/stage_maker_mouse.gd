class_name StageMakerMouse
extends RefCounted
## ステージメイクの編集画面（StageMaker）の、マウスの操作。左クリックで置く・右クリックで消す・押したまま続けて置く（消す）・
## 「消す」を選んで左ドラッグで四角くまとめて消す、の4つと、マウスの乗っているマスの下見・「禁止」の印を受け持つ。
## 何を置くか（選んでいる部品・敵の色）とステージは StageMaker が持っていて、ここはそれを読む。
## ステージを変えたら StageMaker.commit_edit を呼ぶ（戻す記録・保存していない印・描き直しは、あちらでまとめてする）。
## 例: 木の壁を選んで (3, 4) で左ボタンを押し、(6, 4) まで動かして離すと、壁が4つ並び、Ctrl+Z 1回で4つとも消える。

const NO_CELL: Vector2i = StageEdit.NO_CELL
## 下の段の右に出す、マスの番号の形。
const CELL_TEXT: String = "マス (%d, %d)"
## 四角く消したときに、下の行に出す文。
const AREA_ERASED: String = "%d×%d マスの中を消しました（Ctrl+Z で戻せます）"

var _maker: StageMaker = null
var _view: Node2D = null
var _overlay: StageMakerOverlay = null
var _cell_label: Label = null
var _hint: StageMakerHint = null
## 押したままのボタン（置いている最中・消している最中）と、最後に置いた（消した）マス。
var _placing: bool = false
var _erasing: bool = false
var _last_cell: Vector2i = NO_CELL
## 「消す」を選んで左ボタンを押したマス（四角くドラッグして消している最中）。押していなければ NO_CELL。
var _rect_from: Vector2i = NO_CELL
## いまの操作（押してから離すまで）の前のステージ。
## 操作で何も変わらなかったら記録しない（Ctrl+Z を押しても何も起きない、とならないように）。
var _stroke_before: StageData = null


func _init(maker: StageMaker, view: Node2D, overlay: StageMakerOverlay, cell_label: Label,
		hint: StageMakerHint) -> void:
	_maker = maker
	_view = view
	_overlay = overlay
	_cell_label = cell_label
	_hint = hint


## 置く・消すの途中なら、やめる（敵の色の一覧を開くとき・テストプレイを始めるとき）。
## それまでに置いた・消した分は残す（Ctrl+Z 1回で戻せる）。四角く消している途中なら、何も消さずに取りやめる
## （赤い四角が残ったままになり、次に離したときに、思わぬ範囲が消えないように）。
func stop() -> void:
	_placing = false
	_erasing = false
	_rect_from = NO_CELL
	_overlay.erase_rect = Rect2i()
	_overlay.erasing = _maker.eraser_selected


## 最後に置いたマスを忘れる（ステージが丸ごと入れかわったとき。次に置くマスまで、線でつながないように）。
func forget_last_cell() -> void:
	_last_cell = NO_CELL


## マウスがステージの外（screen_position がステージの外）に出たら、マスの下見と「禁止」の印を消す。
func leave_if_outside(screen_position: Vector2) -> void:
	if _screen_to_cell(screen_position) != NO_CELL:
		return
	_overlay.hover_cell = NO_CELL
	_cell_label.text = ""
	update_blocked()


## 「消す」を選んでいる間は、マウスの位置にいつも赤い「×」を出す（押す前から、消えることが分かるように）。
func show_eraser_mark() -> void:
	if not _placing and not _erasing:
		_overlay.erasing = _maker.eraser_selected


## ボタンを押した・離した。押したら置く（消す）のを始め、離したらやめる。
func on_button(event: InputEventMouseButton) -> void:
	if event.button_index != MOUSE_BUTTON_LEFT and event.button_index != MOUSE_BUTTON_RIGHT:
		return
	var is_left: bool = event.button_index == MOUSE_BUTTON_LEFT
	# 「消す」を選んでいるときの左ドラッグは、四角い範囲をまとめて消す（右ドラッグは、なぞったマスだけ消す）。
	if is_left and (_maker.eraser_selected or _rect_from != NO_CELL):
		_on_rect_button(event)
		return
	if not event.pressed:
		if is_left:
			_placing = false
		if not is_left or _maker.eraser_selected:
			_erasing = false
		_overlay.erasing = _erasing or _maker.eraser_selected
		update_blocked()
		return
	# この操作の前のステージを、元に戻す先の候補として持っておく。
	_stroke_before = StageEditHistory.copy(_maker.data)
	# 置くと消すを同時にはしない。あとから押したほうだけにする。
	# 「消す」を選んでいるときは、左クリックも消す。
	_erasing = not is_left or _maker.eraser_selected
	_placing = not _erasing
	_overlay.erasing = _erasing
	update_blocked()
	_last_cell = NO_CELL
	_apply_to(_screen_to_cell(event.position))


## 「消す」を選んでいるときの左ボタン。押したマスから、離したマスまでの四角の中を、離したときにまとめて消す。
## 押している間は、消す範囲を赤い四角で出す（離す前に、どこまで消えるか分かるように）。
func _on_rect_button(event: InputEventMouseButton) -> void:
	var cell: Vector2i = _screen_to_cell(event.position)
	if event.pressed:
		if cell == NO_CELL:
			return
		_rect_from = cell
		_overlay.erase_rect = Rect2i(cell, Vector2i.ONE)
		return
	if _rect_from == NO_CELL:
		return
	var rect: Rect2i = _overlay.erase_rect
	_rect_from = NO_CELL
	_overlay.erase_rect = Rect2i()
	erase_area(rect)


## rect の中のマスを全部消す（まわりの壁はのこる）。Ctrl+Z 1回で、まとめて元にもどせる。消せたら true。
func erase_area(rect: Rect2i) -> bool:
	var before: StageData = StageEditHistory.copy(_maker.data)
	if not StageEdit.erase_rect(_maker.data, rect):
		# 1マスだけで消せなかったときは、そのわけ（まわりの壁など）を出す。
		var problem: String = StageEditProblem.for_erase(rect.position) if rect.size == Vector2i.ONE else ""
		_hint.show_problem(problem if not problem.is_empty() else StageMaker.NOTHING_TO_ERASE)
		update_blocked()
		return false
	UiSound.play(UiSound.Kind.ERASE)
	_maker.commit_edit(before)
	if rect.size == Vector2i.ONE:
		_hint.clear_problem()
	else:
		# 数を入れたあとの文は表にないので、入れる前に、タッチの言葉に入れかえる。
		_hint.show_note(TouchTexts.text(AREA_ERASED) % [rect.size.x, rect.size.y])
	return true


## マウスが動いた。乗っているマスを出し、押したままなら続けて置く（消す）。
func on_motion(event: InputEventMouseMotion) -> void:
	var cell: Vector2i = _screen_to_cell(event.position)
	_overlay.hover_cell = cell
	# マスの番号を出す（仕様書やメモの「(12, 5)」と照らし合わせて置けるように）。
	_cell_label.text = CELL_TEXT % [cell.x, cell.y] if cell != NO_CELL else ""
	if _rect_from != NO_CELL and cell != NO_CELL:
		var top_left: Vector2i = Vector2i(mini(_rect_from.x, cell.x), mini(_rect_from.y, cell.y))
		var bottom_right: Vector2i = Vector2i(maxi(_rect_from.x, cell.x), maxi(_rect_from.y, cell.y))
		_overlay.erase_rect = Rect2i(top_left, bottom_right - top_left + Vector2i.ONE)
	if _placing or _erasing:
		_apply_to(cell)
	update_blocked()


## タッチ: わく（下見のマス）を cell へ動かす。「置く」「消す」を押している間なら、通ったマスにも置く（消す）。
## jumped が true（指でさわって、はなれたマスへ飛んだ）なら、前のマスとの間はつながない。
func touch_move(cell: Vector2i, jumped: bool) -> void:
	_overlay.hover_cell = cell
	_cell_label.text = CELL_TEXT % [cell.x, cell.y]
	if _placing or _erasing:
		if jumped:
			_last_cell = NO_CELL
		_apply_to(cell)
	update_blocked()


## タッチ: 「置く」（erase なら「消す」）のボタンを押した・離した。押したら、わくのマスに置き（消し）、
## 離すまでを1回分にする（マウスの、押してから離すまでと同じ。「戻す」1回で、まとめて元にもどる）。
func touch_hold(pressed: bool, erase: bool) -> void:
	_placing = pressed and not erase
	_erasing = pressed and erase
	_overlay.erasing = _erasing or _maker.eraser_selected
	if pressed:
		_stroke_before = StageEditHistory.copy(_maker.data)
		_last_cell = NO_CELL
		_apply_to(_overlay.hover_cell)
	update_blocked()


## マウスが乗っているマスに、いまの操作（置く・消す）ができないなら、Overlay に「禁止」の印を出させる。
## 理由は、クリックしたときに下の行に出すものと同じ（StageEditProblem）。
func update_blocked() -> void:
	var cell: Vector2i = _overlay.hover_cell
	var reason: String = StageEditProblem.NONE
	if cell == NO_CELL:
		reason = StageEditProblem.NONE
	elif _erasing or _maker.eraser_selected:
		reason = StageEditProblem.for_erase(cell)
	elif _maker.selected_enemy != StageEdit.NO_ENEMY:
		reason = StageEditProblem.for_enemy(_maker.data, cell, _maker.max_enemies)
	else:
		reason = StageEditProblem.for_place(_maker.data, _maker.selected_part, cell)
	_overlay.blocked = not reason.is_empty()


## cell に、いまの操作（置く・消す）をする。押したまま速く動かしてもマスが飛ばないよう、
## 前のマスから cell までの間のマスにも、同じ操作をする。
func _apply_to(cell: Vector2i) -> void:
	if cell == NO_CELL or cell == _last_cell:
		return
	# 押したマスか（ドラッグで動いた先ではないか）。「できない」の音は、押したマスでだけ鳴らす。
	var first_cell: bool = _last_cell == NO_CELL
	var from: Vector2i = cell if _last_cell == NO_CELL else _last_cell
	var steps: int = maxi(absi(cell.x - from.x), absi(cell.y - from.y))
	var changed: bool = false
	# 置けなかった・消せなかった理由（ドラッグで何マスも通ったときは、最後の理由）。
	var problem: String = StageEditProblem.NONE
	for step: int in range(1 if steps > 0 else 0, steps + 1):
		var weight: float = float(step) / float(maxi(steps, 1))
		var between: Vector2i = Vector2i(Vector2(from).lerp(Vector2(cell), weight).round())
		var done: bool = false
		var reason: String = StageEditProblem.NONE
		if _erasing:
			reason = StageEditProblem.for_erase(between)
			done = StageEdit.erase(_maker.data, between)
		elif _maker.selected_enemy != StageEdit.NO_ENEMY:
			reason = StageEditProblem.for_enemy(_maker.data, between, _maker.max_enemies)
			done = StageEdit.place_enemy(_maker.data, _maker.selected_enemy, between, _maker.max_enemies)
		else:
			reason = StageEditProblem.for_place(_maker.data, _maker.selected_part, between)
			done = StageEdit.place(_maker.data, _maker.selected_part, between)
		changed = changed or done
		if not done and not reason.is_empty():
			problem = reason
	_last_cell = cell
	if changed:
		UiSound.play(UiSound.Kind.ERASE if _erasing else UiSound.Kind.PLACE)
		# この操作で初めて変わったときだけ、操作の前のステージを記録する（ドラッグ全体を1回分にするため）。
		_maker.commit_edit(_stroke_before)
		_stroke_before = null
	if not problem.is_empty():
		# ドラッグの途中で置けないマス（1P のスタート位置など）を通っても、理由の文だけを出す
		# （ゆっくりドラッグすると、置いた音の間に「ゴゴッ」がまじって、失敗したように聞こえていた）。
		_hint.show_problem(problem, first_cell)
	elif changed:
		_hint.clear_problem()


## 画面の上の位置（px）を、ステージのマスに直す。ステージの外なら NO_CELL。
func _screen_to_cell(screen_position: Vector2) -> Vector2i:
	var cell: Vector2i = Vector2i((_view.to_local(screen_position) / float(Constants.TILE_SIZE)).floor())
	return cell if StageEdit.is_inside(cell) else NO_CELL
