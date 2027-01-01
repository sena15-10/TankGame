class_name VisualStyle
extends RefCounted
## 見た目の描き方を「画像」と「図形」で切りかえるためのスイッチ。
## 画像（assets/textures/）を使うと本格的な見た目になり、図形だけの描き方も残しておく
## （画像を作り直している途中や、見比べたいときに戻せるように）。
## 今は確認用シーンのキーで切りかえる。設定画面から選べるようにするのは、あとの作業。

## true なら画像を使う。画像が読めないときは、どの描き方も図形にもどる。
static var use_images: bool = true
## false なら、壁の長い影・部屋のすみの暗さ・明かりと、戦車の下の影を描かない（設定の「影」）。
static var shadows: bool = true
## 弾・地雷・爆発のまわりの光（設定の「光の演出」）。保存する数なので、並びは変えず、増やすときは後ろに足す。
enum Light { NORMAL, STRONG, OFF }
static var light: Light = Light.NORMAL
