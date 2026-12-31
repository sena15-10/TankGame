class_name TankStats
extends Resource
## 戦車1種類ぶんの性能。data/ に .tres として置く。

## 移動速度（px/秒）。
@export var move_speed: float = 0.0
## 移動音（走っている間の音）の大きさ（dB）。0 に近いほど大きい。
## 動く敵が何台いても、移動音が発射音などをかき消さないように、最初の値（敵の値）は小さめにする。
## 自機は data/player_stats.tres で、これより大きくしてある。
@export var move_sound_volume_db: float = -10.0
## 砲台の回転速度（度/秒）。自機は常にカーソルを向くので使わない。
@export var turret_turn_speed_deg: float = 0.0
## 画面に同時に出せる自分の弾の数。
@export var max_bullets: int = 1
## 同時に置いておける地雷の数。0 なら地雷を使わない。
@export var max_mines: int = 0
## 射撃の間隔（秒）。
@export var fire_interval: float = 1.0
## 弾の速さ（px/秒）。通常弾は 4.8 マス/秒 × 32 = 約154、高速弾は 11.0 マス/秒 × 32 = 352。
## 自機の弾だけは少し速い 5.3 マス/秒 × 32 = 169.6（data/player_stats.tres）。
@export var bullet_speed: float = 154.0
## 車体と砲台の色。白っぽい画像に modulate で掛ける。
@export var body_color: Color = Color.WHITE
## 車体の画像。空のときは共通の画像（assets/tanks/tank_body.png）を使う。
@export var body_texture: Texture2D
## 砲台の画像。空のときは共通の画像（assets/tanks/tank_turret.png）を使う。
@export var turret_texture: Texture2D
## 壁の反射を計算して自機を狙うか。
@export var use_ricochet_aim: bool = false
## 巡回中に気まぐれに横へ曲がる間隔のめやす（秒）。0 なら曲がらず、まっすぐ往復する。
@export var patrol_turn_interval: float = 0.0
## 狙っている間（自機が見えているときもふくめて）も止まらずに動き続け、動きながら撃つか（茶・青・黄）。
## false なら、狙える角度があるときは止まって撃つ。
@export var patrol_while_ricochet_aim: bool = false
## 自機に当たる線がない間も、砲台をいつも自機のいる方向へ向けるか（青）。
## false なら、巡回・待機の間は砲台を動かさない。
@export var track_target_while_patrol: bool = false
## 当たる線がない間に砲台を動かして見張る速さ（度/秒）。0 なら見張らない（砲台を動かさない）。
@export var watch_turn_speed_deg: float = 0.0
## 見張りで、進む向きの左右に砲台を振る角度（度。茶は 60）。0 なら、でたらめな角度へ回す（灰）。
@export var watch_sweep_deg: float = 0.0
## でたらめな角度へ回す見張りで、着いてから止まる時間（秒）の範囲（灰は 0.5〜1.5）。
@export var watch_pause_min: float = 0.5
@export var watch_pause_max: float = 1.5
## 巡回しながら地雷を置く間隔のめやす（秒）。黄だけ 0 より大きくする。0 なら自分では置かない。
@export var mine_interval: float = 0.0
## 自機へ近づくとき、この距離（マス）まで近づいたら、それ以上は近づかない（茶は 4）。
## 0 なら自機へは近づかず、その場のまわりを巡回するだけ。
@export var approach_distance_tiles: float = 0.0
## 反射を読む回数（弾が壁で反射できる回数にも使う）。
@export var max_bounces: int = 1
## 狙いのずれ（度）。ランダムに ±この角度だけずれる。
@export var aim_error_deg: float = 0.0
## ねらい撃ち率（0〜1。0.3 なら 30%）。自機に当たる線が見つかっていて撃てるとき、0.25 秒ごとの
## 判定でこの確率のくじに当たったら、狙って撃つ。外れたら次の判定まで撃たない。
## 仕様書7章の表の「ふつう」の値を入れる（難易度の倍率は、難易度を作るときに掛ける）。
@export_range(0.0, 1.0) var aim_fire_rate: float = 1.0
## 回避率（0〜1。0.2 なら 20%）。飛んでくる自機の弾がこのままだと当たるとき、弾1発につき1回だけ
## この確率のくじを引き、当たったら弾の進む向きと直角の方向へよける。動かない敵は 0 のままにする。
## 敵の弾（自分の弾もふくむ）には使わない（enemy_bullet_dodge_rate を使う）。
@export_range(0.0, 1.0) var dodge_rate: float = 0.0
## 自機の弾をよけるときの速さの倍率（move_speed に掛ける）。1 なら、ふだんの移動と同じ速さでよける。
## 小さくすると、よけ始めても間に合わず、近くから撃たれた弾には当たるようになる
## （橙は 1/3。移動が自機の 0.9 倍なので、よける速さは自機の 0.3 倍）。
@export_range(0.0, 1.0) var dodge_speed_scale: float = 1.0
## 敵の撃った弾（自分の弾もふくむ）をよける率（0〜1）。くじの引き方は dodge_rate と同じ。
## 敵の弾で敵がやられないように、ふつうは 1（必ずよけようとする）にする。赤のように自機の弾を
## よけない色も、敵の弾はよける。動かない敵（move_speed が 0）は、この値でもよけられない。
## 同士討ちが起きる色（灰・茶・青・黄。avoid_ally_fire が false の色）は 0 にする。0 の色も、動くなら、
## 黄緑から上の色（avoid_ally_fire が true）が撃った弾の通り道へは、自分から入らない（BulletPathAvoid）。
@export_range(0.0, 1.0) var enemy_bullet_dodge_rate: float = 1.0
## 敵の弾をよけるときの速さの倍率（move_speed に掛ける）。dodge_speed_scale とは別にする
## （橙は自機の弾をゆっくりよけるが、敵の弾までゆっくりだと、よけきれずにやられてしまうため）。
@export_range(0.0, 1.0) var enemy_bullet_dodge_speed_scale: float = 1.0
## 味方を撃たないようにする色か。強い色（黄緑から上）ほど同士討ちをしないようにするため、
## 灰・茶・青・黄だけ false にする（仕様どおり、味方ごしでも撃つ）。
## true なら、撃つ直前に、弾の通り道（跳ね返りのあとや、自機の後ろもふくむ）のそばに、
## よけきれない味方がいれば撃たずに待つ（EnemyAim.try_fire）。跳ね返る弾を使う色は、当たる線を探すときにも、
## 味方のそばを通らない線を先に選ぶ（FireLineChoice。仕様書 6-2「ねらい撃ち率と回避率」）。
@export var avoid_ally_fire: bool = true
## 地雷をよけるか。false の色（ピンク。弱点）は、道を探すときに地雷のまわりを通らないマスにせず、
## 地雷に当たって止まる弾には回避のくじを引かない（その弾は自分をねらっていないため）。仕様書 6-2。
@export var avoid_mines: bool = true
## 次の動きを決めるくじで「後退」が出る確率（0〜1。茶は 0.25 = 前進75%・後退25%）。
## 後退が出たら、味方のいるところへ（いなければ自機から離れる向きへ）下がる。0 なら下がらない。
@export_range(0.0, 1.0) var retreat_chance: float = 0.0
## 次の動きを決めるくじで「前進」が出る確率（0〜1。ピンクは 0.2）。前進が出たら、次のくじまで、
## near_limit_tiles マスまで自機へ詰めて前に出る。後退と前進のどちらでもなければ、そのまま動く。
@export_range(0.0, 1.0) var advance_chance: float = 0.0
## 距離を保つ敵（ピンク）が、自機にこれより近くへ寄られたら離れる距離（マス）。前進のくじのときは、
## ここまで詰める（ピンクは 4）。
@export var near_limit_tiles: float = 4.0
## 次の動きを決めるくじを引く間隔（秒）の範囲（茶は 2〜4 秒ごと）。
@export var move_decision_min: float = 2.0
@export var move_decision_max: float = 4.0
## 道をたどるとき、斜めにも進むか（茶）。true なら、道の先のマスまでまっすぐ行けるときは、
## マスの中心を1つずつ通らずに、そこへ斜めに向かう。false なら上下左右だけに進む。
@export var move_diagonally: bool = false
## リズム撃ち（赤）の1周で撃つ弾の数。1拍（fire_interval 秒）ごとに1発ずつ撃つ。0 ならリズム撃ちをしない。
@export var rhythm_shots: int = 0
## リズム撃ちで、撃ち終わってから休む拍の数（赤は 4拍撃って 1拍休む）。
@export var rhythm_rest_beats: int = 1
## リズム撃ちの敵が、1周を始めるときに「この1周は止まって撃つ」になる確率（0〜1。赤は 0.2）。
## 外れたら、動きながら撃つ。
@export_range(0.0, 1.0) var rhythm_stop_chance: float = 0.0
## リズム撃ちの敵が、1周を始めるときに「この1周は、跳ね返る線を先に選ぶ」になる確率（0〜1）。ふだんは 0 で、
## 「強化あり」の赤だけが上がる（EnemyBoosts。仕様書 4-8）。
@export_range(0.0, 1.0) var rhythm_bounce_chance: float = 0.0
## 扇形撃ち（橙）で、1回に同時に撃つ弾の数（奇数。橙は 3）。1 なら、ふつうに1発ずつ撃つ。
## 真ん中の1発は砲台の向きへ、残りは左右へ同じ数ずつ、fan_angle_deg 度ずつ開いて飛ぶ。
@export var fan_shots: int = 1
## 扇形撃ちで、となりの弾との角度（度。橙は 15）。
@export var fan_angle_deg: float = 15.0
## 先読み射撃（黒）の強さ（0〜1）。自機がいまの向き・速さのまま動いたときに弾が届く場所へ向かって、
## いまの場所からどれだけ進んだ所を狙うか。1 なら届く場所そのもの、0.7 なら7割進んだ所、0 なら先読みしない。
@export_range(0.0, 1.0) var aim_lead_ratio: float = 0.0
## 透明化（白）。プレイが始まってからこの秒数がたつと、姿が消える。0 なら消えない。
@export var ghost_hide_delay: float = 0.0
## 透明化する敵が、弾を撃ったあとに姿が見えている秒数（白は 0.5）。
@export var ghost_reveal_seconds: float = 0.5
## キャタピラの跡を、ほかの戦車より濃い色で残すか（白。姿が見えない間の手がかりにする）。
@export var dark_tracks: bool = false
