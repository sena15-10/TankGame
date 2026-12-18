class_name RandomEnemies
extends RefCounted
## スペシャルモードの「ランダムな敵」。面の地形と、敵の位置・台数はそのままで、敵の色だけをくじで決める。
## 例: 4面の「茶2台・灰3台」が「紫・灰・黄緑・茶・赤」に変わる。
## ・くじに入る色は、いま乗れる色と同じ（RideTank.ridable_types）。まだ出会っていない色を、先に見てしまわないように
## ・どの色も同じ確率で出る
## ・くじは「ゲームごとの数（run_seed）」と「面の番号」から決める。同じゲームの同じ面なら、何回引いても同じ色に
##   なるので、ミスのあとのやり直しで敵の色が変わらない（倒した敵を外す仕組みは、開始マスで見分けるのでそのまま効く）

## ゲームを始めるたびに引く、そのゲームだけの数。
static func make_run_seed() -> int:
	return randi()


## data の敵の色を、pool の色からくじで決め直す。変えた台数を返す。pool が空なら何もしない。
static func apply(data: StageData, pool: Array[String], run_seed: int) -> int:
	if pool.is_empty():
		return 0
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash([run_seed, data.stage_number])
	for index: int in data.enemy_types.size():
		data.enemy_types[index] = pool[rng.randi_range(0, pool.size() - 1)]
	return data.enemy_types.size()


## セーブ（save_path）と通しの記録（record_path）から、くじに入る色を作る。
static func make_pool(save_path: String, record_path: String) -> Array[String]:
	return RideTank.ridable_types(StageMakerUnlocks.from_save(save_path, record_path))
