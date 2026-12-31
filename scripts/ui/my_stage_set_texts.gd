class_name MyStageSetTexts
extends RefCounted
## ステージ集を作る画面（MyStageSetEditor）に出す字と、知らせの行の文（仕様書 8-2「ステージ集」）。
## 画面の作りと分けて、文だけを1か所で見直せるようにする。

const START_LIVES_LABEL: String = "最初の残機"
const DELETE_TEXT: String = "消す"
const CAPTION_FORMAT: String = "面の順番（全 %d面）"
const EMPTY_TEXT: String = "「＋ 新しく作る」か「＋ 面を入れる」で、ステージをならべよう"
const MAKE_TEXT: String = "＋ 新しく作る"
const MAKE_HINT: String = "新しく作る＝ステージを作って、このステージ集のいちばん後ろに入れる"
const EDIT_TEXT: String = "編集"
const EDIT_HINT: String = "編集＝この面のステージを直す（ほかのステージ集に入っていれば、そこでも変わる）"
## 面の行の2行目。「クリアで残機 +1 ・ ミスなしなら 3 で始まる」。いちばん後ろの面は、クリアしても残機が増えない。
const DETAIL_FORMAT: String = "クリアで残機 +%d ・ ミスなしなら %d で始まる"
const LAST_DETAIL_FORMAT: String = "さいごの面 ・ ミスなしなら %d で始まる"
## 知らせの行（1回に1つだけ出す）。
const SAVED_NOTICE: String = "変えると、すぐ保存されます"
const TOP_NOTICE: String = "いちばん上です"
const BOTTOM_NOTICE: String = "いちばん下です"
const LIVES_RANGE_NOTICE: String = "最初の残機は %d〜%d です" % [StageSet.MIN_START_LIVES, StageSet.MAX_START_LIVES]
const BONUS_RANGE_NOTICE: String = "クリアで残機は +0〜+%d です" % StageSet.EDIT_MAX_BONUS
const LAST_BONUS_NOTICE: String = "さいごの面は、クリアしても残機はふえません"
const MISSING_NOTICE: String = "このステージのファイルが見つかりません。外してください"
const ADDED_NOTICE_FORMAT: String = "「%s」を、いちばん後ろに入れました"
const REMOVED_NOTICE: String = "外しました。ステージは消えていません"
const FULL_NOTICE: String = "%d面までです" % StageSet.EDIT_MAX_STAGES
const NO_STAGE_NOTICE: String = "作ったステージがまだありません。一覧の「ステージ」で作ってください"
const ALL_ADDED_NOTICE: String = "入れられるステージは、もう全部入っています"
const REACHED_NOTICE_FORMAT: String = "%s。いちばん先は %d面目になりました"
const PLAY_PROBLEM_FORMAT: String = "！%s。外すか、入れ直してください"
const DELETE_TITLE: String = "このステージ集を消しますか？"
const DELETE_NOTE: String = "中のステージは消えません。遊んだ記録は消えます"


## 面 index（0 から）の行の2行目。
static func stage_detail(stage_set: StageSet, index: int) -> String:
	var lives: int = StageSetCheck.lives_before(stage_set, index)
	if index == stage_set.stage_count() - 1:
		return LAST_DETAIL_FORMAT % lives
	return DETAIL_FORMAT % [stage_set.bonuses[index], lives]


## 着いた面が reached に変わったとき（0 なら変わっていない）は、知らせの後ろに足す。
static func with_reached(notice: String, reached: int) -> String:
	return REACHED_NOTICE_FORMAT % [notice, reached] if reached > 0 else notice
