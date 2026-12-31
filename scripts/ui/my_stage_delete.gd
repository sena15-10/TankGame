class_name MyStageDelete
extends RefCounted
## 作ったステージの一覧の「消す」で出す窓の字と、消す流れ（仕様書 8-2）。
## 消すと元にもどせないので、はじめは「やめる」を選んでおく。ステージ集に入っているときは、その名前を出して、
## ステージ集からも外れることを先に知らせる。

const TITLE_FORMAT: String = "「%s」を消しますか？"
const DELETE_TEXT: String = "消す"
const NOTE: String = "消すと、元にもどせません"
const SET_NOTE_FORMAT: String = "ステージ集「%s」からも外れます。\n消すと、元にもどせません"
const SETS_NOTE_FORMAT: String = "ステージ集「%s」など %d つからも外れます。\n消すと、元にもどせません"
const FAILED_TITLE: String = "消せませんでした"


## entry のステージを消すかを聞く。消したら done を呼ぶ。消せなかったら、わけを出す。
static func ask(choice: MyChoiceDialog, entry: CustomStageStore.Entry, set_folder: String, record_path: String,
		done: Callable) -> void:
	var stage_name: String = entry.stage_name if entry.error.is_empty() else entry.file_name
	choice.ask(TITLE_FORMAT % stage_name, note(CustomStageDelete.sets_using(set_folder, entry.file_name)),
			[DELETE_TEXT] as Array[String], 1, func(_index: int) -> void:
		var problem: String = CustomStageDelete.delete(entry.path, set_folder, record_path)
		if problem.is_empty():
			done.call()
		else:
			choice.ask(FAILED_TITLE, problem, [] as Array[String], 0, Callable()))


## 窓の説明の行。set_names は、そのステージが入っているステージ集の名前。
static func note(set_names: Array[String]) -> String:
	if set_names.is_empty():
		return NOTE
	if set_names.size() == 1:
		return SET_NOTE_FORMAT % set_names[0]
	return SETS_NOTE_FORMAT % [set_names[0], set_names.size()]
