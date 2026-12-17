class_name NewEnemies
extends RefCounted
## その面で初めて出てくる敵の色を調べる（開始表示の「NEW!」に使う。仕様書 4-3）。
## 初めて出てくる面は、ステージファイルを、いまの難易度で 1 面から順に読んで決める
## （表を手で書くと、面の敵を入れかえたときにずれるため）。
## 例: 青は、ふつうでは 5 面、むずかしいでは 4 面で初めて出る。つづきからでも、面をえらんで始めても、同じ面で付く。
## エクストラは本編を全部クリアしてから遊ぶので、本編に出た色は知っている敵とみなす（付くのは EX-10 のダークレッドだけ）。
## StageMakerUnlocks にも似た表があるが、あちらは「ふつう」だけなので使わない（むずかしいの青がずれるため）。

## 1 面では付けない。まだ何も見ていない面なので「新しい」と比べる相手がおらず、操作を覚える面で見る物を増やしたくないため。
const FIRST_MARKED_STAGE: int = GameStart.FIRST_STAGE + 1

## コースと難易度ごとの「色 → 初めて出てくる面」。面を始めるたびにファイルを読み直さないよう、一度作ったら覚えておく。
static var _first_stages: Dictionary[String, Dictionary] = {}


## data の敵のうち、course の stage_number 面で初めて出てくる色（data に出てくる順）。
static func find(course: RunRecord.Course, stage_number: int, level: Difficulty.Level,
		data: StageData) -> Array[String]:
	var found: Array[String] = []
	var is_extra: bool = course == RunRecord.Course.EXTRA
	if not is_extra and stage_number < FIRST_MARKED_STAGE:
		return found
	var firsts: Dictionary[String, int] = first_stages(course, level)
	for type: String in StageIntro.count_enemies(data):
		if is_extra and first_stages(RunRecord.Course.MAIN, level).has(type):
			continue
		if firsts.get(type, 0) == stage_number:
			found.append(type)
	return found


## course を level で遊んだときの、色ごとの初めて出てくる面（"blue": 5 など）。
static func first_stages(course: RunRecord.Course, level: Difficulty.Level) -> Dictionary[String, int]:
	var key: String = "%d-%d" % [course, level]
	if not _first_stages.has(key):
		var firsts: Dictionary[String, int] = {}
		for stage: int in range(GameStart.FIRST_STAGE, CourseStages.count_stages(course) + 1):
			var data: StageData = StageLoader.load_stage(CourseStages.stage_path(course, stage), level)
			if data == null:
				continue
			for type: String in data.enemy_types:
				if not firsts.has(type):
					firsts[type] = stage
		_first_stages[key] = firsts
	return _first_stages[key]
