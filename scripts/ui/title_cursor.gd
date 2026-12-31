class_name TitleCursor
extends Node2D
## タイトル画面で、いま選んでいるボタンの左に小さな戦車を出す（どのボタンが選ばれているか、ひと目で分かるように）。
## 見張るのは menu の中のボタンだけ。人数や設定の画面が開いて、選択がほかのボタンへ移ったら隠れる。
## 戦車は左右に少しだけ揺れて「動けるおもちゃ」に見せる（画面全体は揺らさない）。

## 見張るボタンの入れもの（タイトルの Menu）。
@export var menu: Control = null
## 戦車の色（自機と同じ青）。
@export var tank_color: Color = Color(0.2, 0.45, 0.85, 1.0)
## ボタンの左端から、戦車の中心までの距離（px）。
@export var gap: float = 18.0
## 左右に揺れる幅（px）と、1秒あたりの揺れの速さ（ラジアン）。
@export var bob_distance: float = 3.0
@export var bob_speed: float = 6.0

const BODY_TEXTURE: Texture2D = preload("res://assets/tanks/tank_body.png")
const TURRET_TEXTURE: Texture2D = preload("res://assets/tanks/tank_turret.png")

var _time: float = 0.0


func _ready() -> void:
	for texture: Texture2D in [BODY_TEXTURE, TURRET_TEXTURE]:
		var sprite: Sprite2D = Sprite2D.new()
		sprite.texture = texture
		sprite.modulate = tank_color
		add_child(sprite)
	hide()
	if menu != null:
		# 横にならべた段の中のボタンも見る。
		for child: Node in menu.find_children("*", "Button", true, false):
			var button: Button = child as Button
			button.mouse_entered.connect(_on_mouse_entered.bind(button))


## マウスを乗せたボタンを、そのまま「選んでいるボタン」にする（乗せたボタンと、キーで選んだボタンが別々に光って、
## Enter でどちらが決まるのか分からなくならないように）。押せないボタンと、タッチのときは、移さない。
func _on_mouse_entered(button: Button) -> void:
	if not button.disabled and button.focus_mode != Control.FOCUS_NONE and not TouchTexts.prefers_touch():
		button.grab_focus()


func _process(delta: float) -> void:
	var focused: Control = get_viewport().gui_get_focus_owner()
	if menu == null or focused == null or not menu.is_visible_in_tree() or not menu.is_ancestor_of(focused):
		hide()
		return
	_time += delta
	var rect: Rect2 = focused.get_global_rect()
	global_position = Vector2(rect.position.x - gap + sin(_time * bob_speed) * bob_distance, rect.get_center().y)
	show()
