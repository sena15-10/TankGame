class_name GameStart
extends RefCounted
## タイトル画面からゲームの画面（scenes/main.tscn）へ、「何面から始めるか」を渡す。
## シーンを切り替えると、タイトルのノードは消えてしまうので、消えない static 変数に置いておく。
## ふだんの「はじめから」は 1面。エディタから動かしたときだけ出る「面をえらぶ（テスト用）」で変わる。

const FIRST_STAGE: int = 1

## 新しくゲームを始めるときの面。リザルトの「やり直す」も、この面からやり直す。
static var stage_number: int = FIRST_STAGE
