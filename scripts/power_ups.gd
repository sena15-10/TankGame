class_name PowerUps
extends RefCounted
## 「強化あり」（仕様書 4-8）のパーツの表と、いま持っているパーツ。
## おまけ（10・20・30・40面のクリアで、くじで1つもらう小さなパーツ）は、選ぶパーツとは別の表 EXTRAS に分ける。
## 表には、名前・めずらしさ・型・いちばん上の Lv・カードに出す説明（Lv ごと）を書く。効き目の数もここにまとめる。
## どのパーツが候補に出るかは PowerUpDraw、カードの見た目は PowerUpSelect が決める。

enum Rarity { NORMAL, RARE, SUPER_RARE, EXTRA }
## パーツの型。候補は「集めている型」と「まだ持っていない型」から出す（PowerUpDraw）。レアと超レアは NONE。
enum Group { NONE, BOUNCE, BULLET, MINE, MOVE }

## パーツ1種類ぶんの説明。
class Part:
	extends RefCounted
	var label: String = ""
	var rarity: Rarity = Rarity.NORMAL
	var group: Group = Group.NONE
	## Lv ごとの説明（1つ目が Lv1）。数はいちばん上の Lv と同じ。
	var texts: Array[String] = []

	func _init(new_label: String, new_rarity: Rarity, new_group: Group, new_texts: Array[String]) -> void:
		label = new_label
		rarity = new_rarity
		group = new_group
		texts = new_texts

	func max_level() -> int:
		return texts.size()

const BOUNCE_BULLET: StringName = &"bounce_bullet"
const FAST_BULLET: StringName = &"fast_bullet"
const MORE_MINES: StringName = &"more_mines"
const FAST_TANK: StringName = &"fast_tank"
const TRACE_SIGHT: StringName = &"aim_line"
const BIG_BLAST: StringName = &"big_blast"
const FIRST_STRIKE: StringName = &"first_move"
const SNIPE_SCAN: StringName = &"enemy_aim"
const FULL_MAGAZINE: StringName = &"more_bullets"
const RETURN_GUARD: StringName = &"own_bullet_guard"
const HEAVY_BULLET: StringName = &"big_bullet"
const IRON_BULLET: StringName = &"hard_bullet"
const BLAST_ARMOR: StringName = &"own_mine_guard"
const AEGIS_BARRIER: StringName = &"barrier"
const MINE_JAMMER: StringName = &"enemy_mine_guard"
const PIERCE_CANNON: StringName = &"pierce"
const QUICK_MINE: StringName = &"quick_mine"
const LONG_MINE: StringName = &"long_mine"
const SLIM_BODY: StringName = &"small_body"
const MINE_SCOPE: StringName = &"mine_glasses"
const GHOST_EYE: StringName = &"find_white"
const REVENGE_TIME: StringName = &"recover"
const LUCKY_CLOVER: StringName = &"good_luck"

## Lv ごとの数（0番目はパーツなし。自機のデータ data/player_stats.tres の値に、足す・掛ける）。
const EXTRA_BOUNCES: Array[int] = [0, 1, 2]
const BULLET_SPEED_RATES: Array[float] = [1.0, 1.2, 1.4]
const EXTRA_MINES: Array[int] = [0, 1, 2]
const MOVE_SPEED_RATES: Array[float] = [1.0, 1.15, 1.3]
## 地雷の爆風の半径（1.5 マス → 1.8 → 2.1）。
const BLAST_RATES: Array[float] = [1.0, 1.2, 1.4]
## ファーストストライクで、じゅんびタイムに足す秒数。
const FIRST_STRIKE_SECONDS: float = 1.0
const EXTRA_BULLETS: int = 2
const HEAVY_BULLET_RADIUS: float = 7.0
## アイアンバレットが、敵の弾とぶつかっても消えない回数（1発につき）。
const IRON_PASSES: int = 1
## イージスバリアで防げる回数（取ったときと、5の倍数の面をクリアしたときに、ここまでもどる）。
const BARRIER_COUNT: int = 1
## おまけの数。
const QUICK_MINE_ARM_SECONDS: float = 1.2
const LONG_MINE_FUSE_SECONDS: float = 15.0
const SLIM_BODY_RATE: float = 0.9
const REVENGE_SECONDS: float = 1.0
## ゴーストアイがあるときの、白の性能の上書き（消えるまでの秒数と、撃ったときに見える秒数）。
const GHOST_EYE_STATS: Dictionary = {&"ghost_hide_delay": 5.0, &"ghost_reveal_seconds": 1.0}

## いま効き目まで作ってあるパーツ。候補には、ここにあるものだけが出る（選んでも何も起きないカードを出さないため）。
## アイコンの絵は、パーツの名前と同じファイル（assets/power_ups/名前.png）。
static var PARTS: Dictionary[StringName, Part] = {
	BOUNCE_BULLET: Part.new("リフレクトショット", Rarity.NORMAL, Group.BOUNCE,
			["弾が2回まで跳ね返る", "弾が3回まで跳ね返る"]),
	FAST_BULLET: Part.new("ソニックバレット", Rarity.NORMAL, Group.BULLET,
			["弾が1.2倍の速さになる", "弾が1.4倍の速さになる"]),
	MORE_MINES: Part.new("マインストック", Rarity.NORMAL, Group.MINE,
			["地雷を3個まで置ける", "地雷を4個まで置ける"]),
	FAST_TANK: Part.new("ターボエンジン", Rarity.NORMAL, Group.MOVE,
			["戦車の速さが1.15倍", "戦車の速さが1.3倍"]),
	TRACE_SIGHT: Part.new("トレースサイト", Rarity.NORMAL, Group.BOUNCE,
			["エイム線が、跳ね返りの先まで見える"]),
	BIG_BLAST: Part.new("メガブラスト", Rarity.NORMAL, Group.MINE,
			["自分の地雷の爆風が1.2倍に広がる", "自分の地雷の爆風が1.4倍に広がる"]),
	FIRST_STRIKE: Part.new("ファーストストライク", Rarity.NORMAL, Group.MOVE,
			["面の始まりで、敵が撃たない時間が1秒長い"]),
	SNIPE_SCAN: Part.new("スナイプスキャン", Rarity.NORMAL, Group.MOVE,
			["敵の射線が、6秒ごとに見える", "敵の射線が、4秒ごとに跳ね返りの先まで見える"]),
	FULL_MAGAZINE: Part.new("フルマガジン", Rarity.RARE, Group.NONE,
			["同時に撃てる弾が、5発から7発になる"]),
	RETURN_GUARD: Part.new("リターンガード", Rarity.RARE, Group.NONE,
			["自分の弾が、自分を通りぬける"]),
	HEAVY_BULLET: Part.new("ヘビーバレット", Rarity.RARE, Group.NONE,
			["弾が1.4倍の大きさになる"]),
	IRON_BULLET: Part.new("アイアンバレット", Rarity.RARE, Group.NONE,
			["敵の弾とぶつかっても、1回は消えない"]),
	BLAST_ARMOR: Part.new("ブラストアーマー", Rarity.RARE, Group.NONE,
			["自分の地雷の爆風でやられない"]),
	AEGIS_BARRIER: Part.new("イージスバリア", Rarity.SUPER_RARE, Group.NONE,
			["弾を1回防ぐ。5の倍数の面をクリアすると、もどる"]),
	MINE_JAMMER: Part.new("マインジャマー", Rarity.SUPER_RARE, Group.NONE,
			["敵の地雷が反応せず、爆風でもやられない"]),
	PIERCE_CANNON: Part.new("ピアスキャノン", Rarity.SUPER_RARE, Group.NONE,
			["弾が、敵と敵の弾をつらぬいて進む"]),
}

## おまけの表。
static var EXTRAS: Dictionary[StringName, Part] = {
	QUICK_MINE: Part.new("クイックマイン", Rarity.EXTRA, Group.NONE, ["自分の地雷が、置いて1.2秒後から反応する"]),
	LONG_MINE: Part.new("ロングマイン", Rarity.EXTRA, Group.NONE, ["自分の地雷が、15秒たつまで残る"]),
	SLIM_BODY: Part.new("スリムボディ", Rarity.EXTRA, Group.NONE, ["戦車の当たり判定が、1割小さくなる"]),
	MINE_SCOPE: Part.new("マインスコープ", Rarity.EXTRA, Group.NONE, ["敵の地雷の爆風の広さが、赤い点の円で見える"]),
	GHOST_EYE: Part.new("ゴーストアイ", Rarity.EXTRA, Group.NONE, ["白が消えるまで5秒、撃つと1秒見える"]),
	REVENGE_TIME: Part.new("リベンジタイム", Rarity.EXTRA, Group.NONE, ["ミスのやり直しで、敵が撃たない時間が1秒長い"]),
	LUCKY_CLOVER: Part.new("ラッキークローバー", Rarity.EXTRA, Group.NONE, ["レアと超レアが出やすくなる"]),
}

## 持っているパーツ → Lv（1 から）。持っていないパーツは入れない。
var levels: Dictionary[StringName, int] = {}
## イージスバリアの残り。0 なら、もう使ったか、持っていない。
var barrier_left: int = 0
## もらったおまけ（もらった順）。
var extras: Array[StringName] = []


func level_of(id: StringName) -> int:
	return levels.get(id, 0)


func has(id: StringName) -> bool:
	return level_of(id) > 0


func has_extra(id: StringName) -> bool:
	return extras.has(id)


## まだ取れるか（いちばん上の Lv まで取っていないか）。
func can_add(id: StringName) -> bool:
	return PARTS.has(id) and level_of(id) < PARTS[id].max_level()


## いま、候補に出してよいか。取っても意味のないときは出さない。
func is_offered(id: StringName) -> bool:
	if not can_add(id):
		return false
	# ピアスキャノンは敵の弾を何発でもつらぬくので、1回だけのアイアンバレットは意味がない。
	if id == IRON_BULLET and has(PIERCE_CANNON):
		return false
	# 設定で自分の弾が当たらないなら、もう自分を通りぬけている。
	return id != RETURN_GUARD or Bullet.hits_allies


## パーツを1つ取る。もう持っていれば Lv が1上がる。
func add(id: StringName) -> void:
	if can_add(id):
		levels[id] = level_of(id) + 1
	if id == AEGIS_BARRIER:
		restore_barrier()


## イージスバリアを持っていれば、使った分をもどす。
func restore_barrier() -> void:
	if has(AEGIS_BARRIER):
		barrier_left = BARRIER_COUNT


## 型 group のパーツを、1つでも持っているか。
func has_group(group: Group) -> bool:
	for id: StringName in levels:
		if PARTS[id].group == group:
			return true
	return false


## カードに出す名前（Lv が2つ以上あるパーツは、取ったあとの Lv を付ける。例: 「ソニックバレット Lv2」）。
func next_label(id: StringName) -> String:
	return _label_at(id, level_of(id) + 1)


## いま持っているパーツの名前（例: 「ソニックバレット Lv1」）。
func owned_label(id: StringName) -> String:
	return _label_at(id, level_of(id))


func _label_at(id: StringName, level: int) -> String:
	var part: Part = PARTS[id]
	return part.label if part.max_level() == 1 else "%s Lv%d" % [part.label, level]


## カードに出す説明（取ったあとの Lv のもの）。
func next_text(id: StringName) -> String:
	return PARTS[id].texts[mini(level_of(id), PARTS[id].max_level() - 1)]


## base（自機の性能）に、持っているパーツを足した性能。base はほかの面や「強化なし」でも使うので、写しを変える。
func make_stats(base: TankStats) -> TankStats:
	var stats: TankStats = base.duplicate() as TankStats
	stats.max_bounces += EXTRA_BOUNCES[level_of(BOUNCE_BULLET)]
	stats.bullet_speed *= BULLET_SPEED_RATES[level_of(FAST_BULLET)]
	stats.max_mines += EXTRA_MINES[level_of(MORE_MINES)]
	stats.max_bullets += EXTRA_BULLETS if has(FULL_MAGAZINE) else 0
	stats.move_speed *= MOVE_SPEED_RATES[level_of(FAST_TANK)]
	return stats
