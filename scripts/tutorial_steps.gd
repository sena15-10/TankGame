class_name TutorialSteps
extends RefCounted
## 遊び方の練習（scripts/ui/tutorial.gd）の、段ごとの中身。面の形・やること・説明の文をまとめる。
## 面の形は stages/ のファイルにせず、ここに文字で書く（stages/ は本編とステージメイクのデータなので、
## 練習のために書き足さない。AGENTS.md 7）。記号は地形ファイルと同じで、次の3つを足す:
## G 灰の敵、1〜3 「うごく」で順に行くマス（目印）。
## 例: 「跳ね返り」の面は、灰を上だけが開いた壁の箱に入れ、箱の上を穴（=）の帯にしてある。
## 穴は弾だけ通り、戦車は入れないので、どこに立っても灰はまっすぐには見えず、上の壁で跳ね返した弾でしか届かない。

enum Step { MOVE, SHOOT, RICOCHET, MINE, BATTLE }

const STEP_COUNT: int = 5
## 段の名前。画面の上に「れんしゅう 2/5　ねらって撃つ」のように出す。
const TITLES: Array[String] = ["うごく", "ねらって撃つ", "跳ね返り", "地雷", "実戦"]
## 段ごとの説明。%s には、いまのキー配置の名前が入る（設定画面で変えたキーでも、正しい名前が出るように）。
## パッドのボタンは変えられないので、仕様書 4-1 のとおりに書く。
const GUIDES: Array[String] = [
	"%s（パッド: 左スティック）で動いて、光っているマスへ 1 → 2 → 3 の順に行こう",
	"マウス（パッド: 右スティック）で砲台を向けて、%s（パッド: Rトリガー）で撃とう。灰の戦車を2台たおせばOK（この練習の灰は撃ってこない）",
	"弾は壁で1回だけ跳ね返る。灰は箱の中で、まっすぐには当たらない。箱のそばまで行って上の壁をねらい、跳ね返った弾を箱に落とそう（穴は弾だけ通る）。跳ね返った自分の弾に当たってもやられるので注意",
	"%s（パッド: Aボタン）で地雷を置ける。赤い壁のそばに置いたら、2マス以上はなれよう。10秒たつか、弾を当てると爆発して、赤い壁がこわれる。こわれたら中の灰を撃とう",
	"今度の灰は撃ってくる。1発でも当たるとやられる。壁にかくれながら撃ち返そう。飛んでくる弾は、自分の弾を当てて消すこともできる",
]
## 跳ね返りの段の説明の終わりの注意。設定の「自分と味方の弾」が「当たらない」のときは、本当でなくなるので出さない。
const OWN_BULLET_WARNING: String = "。跳ね返った自分の弾に当たってもやられるので注意"
## タッチで遊ぶときの説明（仕様書 4-1）。"" の段は、キーの名前が出ないので GUIDES と同じ文を使う。
const TOUCH_GUIDES: Array[String] = [
	"左がわのスティックで動いて、光っているマスへ 1 → 2 → 3 の順に行こう",
	"撃ちたい所をさわると砲台がそちらを向き、指を離すと撃つ。灰の戦車を2台たおせばOK（この練習の灰は撃ってこない）",
	"",
	"右がわの「地雷」ボタンで地雷を置ける。赤い壁のそばに置いたら、2マス以上はなれよう。10秒たつか、弾を当てると爆発して、赤い壁がこわれる。こわれたら中の灰を撃とう",
	"",
]
## 灰が撃ってくる段か。ほかの段の灰は、練習の的として撃たせない。
const ENEMY_FIRES: Array[bool] = [false, false, false, false, true]
## 段ごとの面の形（26×18マス）。
const MAPS: Array[Array] = [
	# うごく: 何もない広い面に、目印を3つ。
	[
		"##########################",
		"#........................#",
		"#........................#",
		"#.......1................#",
		"#........................#",
		"#.....................3..#",
		"#........................#",
		"#........................#",
		"#.P..........##..........#",
		"#............##..........#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#................2.......#",
		"#........................#",
		"#........................#",
		"##########################",
	],
	# ねらって撃つ: 右に灰を2台。
	[
		"##########################",
		"#........................#",
		"#........................#",
		"#........................#",
		"#...................G....#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#.P......................#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#...................G....#",
		"#........................#",
		"#........................#",
		"#........................#",
		"##########################",
	],
	# 跳ね返り: 上だけが開いた壁の箱の中に灰。箱の上は穴の帯で、弾だけが通る。
	[
		"##########################",
		"#.......=================#",
		"#.......=================#",
		"#.......=================#",
		"#...............#.....#..#",
		"#...............#.....#..#",
		"#...............#..G..#..#",
		"#...............#######..#",
		"#.P......................#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#........................#",
		"##########################",
	],
	# 地雷: 赤い壁で囲った中に灰。
	[
		"##########################",
		"#........................#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#..................~~~...#",
		"#.P................~G~...#",
		"#..................~~~...#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#........................#",
		"#........................#",
		"##########################",
	],
	# 実戦: まん中の壁にかくれられる面に、撃ってくる灰を1台。
	[
		"##########################",
		"#........................#",
		"#........................#",
		"#........................#",
		"#.....###................#",
		"#.....#..................#",
		"#........................#",
		"#........................#",
		"#.P.........##.......G...#",
		"#...........##...........#",
		"#........................#",
		"#........................#",
		"#..................#.....#",
		"#................###.....#",
		"#........................#",
		"#........................#",
		"#........................#",
		"##########################",
	],
]
const WALL_CHAR: String = "#"
const BREAKABLE_CHAR: String = "~"
const HOLE_CHAR: String = "="
const PLAYER_CHAR: String = "P"
const GRAY_CHAR: String = "G"
const GRAY_TYPE: String = "gray"
## 目印の記号。この順に行く。
const MARKER_CHARS: Array[String] = ["1", "2", "3"]
## 仕様書 4-1 のパッドの名前（KeyBindings で変えられないので、文字のまま出す）。
const MOVE_ACTIONS: Array[StringName] = [&"move_up", &"move_left", &"move_down", &"move_right"]
const KEY_SEPARATOR: String = " "
const ALT_SEPARATOR: String = " か "


## step 段目の面を作る。目印は面の中身ではないので入れない（markers() で別に読む）。
static func make_data(step: int) -> StageData:
	var data: StageData = StageData.new()
	var rows: Array = MAPS[step]
	for y: int in rows.size():
		var row: String = rows[y]
		for x: int in row.length():
			var cell: Vector2i = Vector2i(x, y)
			match row[x]:
				WALL_CHAR:
					data.wall_cells.append(cell)
				BREAKABLE_CHAR:
					data.breakable_cells.append(cell)
				HOLE_CHAR:
					data.hole_cells.append(cell)
				PLAYER_CHAR:
					data.player_cell = cell
				GRAY_CHAR:
					data.enemy_types.append(GRAY_TYPE)
					data.enemy_cells.append(cell)
	data.player_starts.append(data.player_cell)
	return data


## step 段目の目印のマスを、行く順に返す。目印のない段は空。
static func markers(step: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var rows: Array = MAPS[step]
	for marker: String in MARKER_CHARS:
		for y: int in rows.size():
			var x: int = (rows[y] as String).find(marker)
			if x >= 0:
				cells.append(Vector2i(x, y))
	return cells


## step 段目の説明。キーの名前は、いまの割り当てから作る。
static func guide(step: int) -> String:
	if TouchTexts.prefers_touch() and not TOUCH_GUIDES[step].is_empty():
		return TOUCH_GUIDES[step]
	match step:
		Step.MOVE:
			var keys: PackedStringArray = PackedStringArray()
			for action: StringName in MOVE_ACTIONS:
				keys.append(action_text(action, KEY_SEPARATOR))
			return GUIDES[step] % KEY_SEPARATOR.join(keys)
		Step.SHOOT:
			return GUIDES[step] % action_text(&"fire", ALT_SEPARATOR)
		Step.RICOCHET:
			if not Bullet.hits_allies:
				return GUIDES[step].replace(OWN_BULLET_WARNING, "")
		Step.MINE:
			return GUIDES[step] % action_text(&"place_mine", ALT_SEPARATOR)
	return GUIDES[step]


## 操作 action に割り当てたキー・マウスのボタンの名前。2つあれば separator でつなぐ（例: 「右クリック か Space」）。
static func action_text(action: StringName, separator: String) -> String:
	var names: PackedStringArray = PackedStringArray()
	if InputMap.has_action(action):
		for event: InputEvent in InputMap.action_get_events(action):
			var code: String = KeyBindings.event_to_code(event)
			if not code.is_empty():
				names.append(KeyBindings.code_to_text(code))
	return separator.join(names)
