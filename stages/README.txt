地形ファイル（terrains/*.txt）：26×18マス。# 木の壁、~ 赤い壁（地雷で壊れる）、= 穴（弾だけ通る）、. 床、P 自機（1P）のスタート位置
ステージファイル（stage_XX.json）：terrain＝使う地形、player_starts＝1P〜4Pの開始位置（x, y）。1番目（1P）は地形ファイルの P より優先する、enemies.normal＝ふつうの敵の種類と位置
敵の種類：gray 灰、brown 茶、blue 青、yellow 黄、lime 黄緑、orange 橙、purple 紫、red 赤、white 白、black 黒、cyan 水色、graybrown 灰＋茶
T1_plus は T1+、T2_b は T2'、T4_b は T4'、T5_b は T5'、T8_b は T8' のことです。
T8・T8'・T9（21〜23面）、T10（25面）、T5'（29面）、T11（30面）は作者が描いた地形です。自機の位置は、T8・T8' が (2,10)（左の真ん中が壁のため）、T9 と T5' が (2,4)、T11 が (4,1) です。
