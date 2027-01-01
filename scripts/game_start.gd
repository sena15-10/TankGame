class_name GameStart
extends RefCounted
## タイトル画面からゲームの画面（scenes/main.tscn）へ、「何面から始めるか」と「どう始めたか」と「難易度」を渡す。
## シーンを切り替えると、タイトルのノードは消えてしまうので、消えない static 変数に置いておく。
## ふだんの「はじめから」は 1面。エディタから動かしたときだけ出る「面をえらぶ（テスト用）」で変わる。
## 「つづきから」のときは、何面から始めるかをゲームの画面がセーブから読む（stage_number は使わない）。
## タイトルの「ロード」で難易度を選んだとき（continues_chosen_level）は、difficulty の難易度のつづきから始める。
## Wi-Fi の「つづきから」は、いちばん先の面と、そのときの難易度をセーブから読む（difficulty は使わない）。

## どう始めたか。リザルトの「やり直す」も、同じ始め方でやり直す。
enum Mode {
	TRIAL,  ## タイトルを通らずに動かした（確認用シーンや、F6 で main.tscn だけを動かしたとき）。
	NEW_GAME,  ## タイトルの「はじめから」。
	CONTINUE,  ## タイトルの「つづきから」。セーブしてある、いちばん先の面から始める。
	STAGE_SELECT,  ## タイトルの「面をえらぶ（テスト用）」。
	SPECIAL,  ## タイトルの「スペシャル」。敵の色の戦車に乗って本編の面を戦う。セーブも記録もしない。
	MY_STAGE,  ## 作ったステージの一覧（MyStages）の「遊ぶ」。作ったステージを1つだけ遊ぶ。セーブも記録もしない。
	STAGE_SET,  ## ステージ集の画面の「遊ぶ」。作ったステージを順番に続けて遊ぶ。本編のセーブも記録もしない。
	POWER_UP,  ## 「はじめから」の「強化あり」。パーツを集めながら本編の面を戦う。本編のセーブも記録もしない。
}

const FIRST_STAGE: int = 1
## 遊べる人数（仕様書 8-1: 同じ画面で2〜4人）。今は協力プレイの土台として、確認用シーンから人数を入れて使う。
const MIN_PLAYERS: int = 1
const MAX_PLAYERS: int = 4

## 新しくゲームを始めるときの面。リザルトの「やり直す」も、この面からやり直す。
static var stage_number: int = FIRST_STAGE
static var mode: Mode = Mode.TRIAL
## 難易度をえらぶ画面で選んだ難易度。タイトルを通らずに動かしたときは、ふつう。
## 次に難易度をえらぶ画面を開くときも、この難易度を選んだ状態で開く。
static var difficulty: Difficulty.Level = Difficulty.DEFAULT_LEVEL
## 「つづきから」を、「ロード」で選んだ難易度（difficulty）のつづきから始めるか。false なら、いちばん先の面のセーブ。
static var continues_chosen_level: bool = false
## 「強化あり」を、「ロード」で選んだ難易度（difficulty）のつづきから始めるか。false なら、はじめから。
static var continues_power_ups: bool = false
## どのコースを遊ぶか（本編か、エクストラステージか）。タイトルを通らずに動かしたときは本編。
## エクストラは「はじめから」と同じく 1 面目（EX-1）から始め、つづきからのセーブはしない（CourseStages）。
static var course: RunRecord.Course = RunRecord.Course.MAIN
## 遊ぶ人数。2人以上なら協力プレイ（全員撃破されたらミス、残機は全員で共有）。タイトルを通らずに動かしたときは 1人。
static var player_count: int = MIN_PLAYERS
## スペシャルモードで 1P が乗る色（"yellow" など。RideTank）。スペシャルモードのときだけ使う。
static var ride_type: String = ""
## スペシャルモードで、敵の色をくじで決めるか（「ランダムな敵」）。false なら、面のデータどおりの敵。
static var random_enemies: bool = false
## スペシャルモードで決めた、自分の戦車の性能の段（RideTuning）。空なら、ride_type の色の性能のまま。
static var ride_levels: Array[int] = []
## スペシャルモードの「敵の強さ」（FoeTuning.Mode の番号と、「自分で決める」の段）。はじめは「そのまま」。
static var foe_mode: int = 0
static var foe_levels: Array[int] = []
## 遊ぶ（遊んでいた・編集していた）、作ったステージのファイル。遊ぶ画面（MyStageGame）が読み、一覧（MyStages）に
## もどったときは、このステージを選んでおく。
static var my_stage_path: String = ""
## 編集画面（StageMaker）が、はじめに開くファイル（一覧の「編集」が入れる）。空なら、新しいステージから始める。
static var edit_stage_path: String = ""
## 次にタイトルを開いたときに、作ったステージの一覧も開くか（遊び終わったとき・編集画面からもどるとき）。
static var opens_my_stages: bool = false
## 遊ぶ（遊んでいた）ステージ集のファイル。遊ぶ画面（StageSetGame）が読む。始める面は stage_number。
static var stage_set_path: String = ""
## 次にタイトルを開いたときに、ステージ集の画面も開くか（ステージ集を遊び終わったとき）。
static var opens_stage_sets: bool = false


## この始め方で遊んだとき、どこまで進んだかをセーブするか。本編の「はじめから」と「つづきから」だけセーブする
## （確認用シーンや面えらび（テスト用）で確かめるたびに、本物の記録が進んでしまわないように）。
## エクストラは「つづきから」が無いのでセーブしない（本編のセーブを、エクストラの面の番号で書きかえないように）。
static func saves_progress() -> bool:
	return course == RunRecord.Course.MAIN and (mode == Mode.NEW_GAME or mode == Mode.CONTINUE)


## 今のゲームで 1P が乗る色。スペシャルモードでなければ空（ふつうの自機）。
## 始め方も見るのは、スペシャルのあとに「はじめから」で遊んだとき、前に選んだ色が残らないようにするため。
static func active_ride_type() -> String:
	return ride_type if mode == Mode.SPECIAL else ""


## 今のゲームで、敵の色をくじで決めるか（スペシャルモードの「ランダムな敵」）。
static func uses_random_enemies() -> bool:
	return random_enemies and mode == Mode.SPECIAL
