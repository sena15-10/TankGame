class_name RicochetLead
extends RefCounted
## 跳ね返りで撃つときに、自機が動く先へ当たる向きを覚えておく。ピンク（EnemyRicochet）と金（EnemyTrickster）の
## 共通部分（2台は元になるクラスがちがい、同じ親にまとめられないので、敵が1台につき1つ持つ部品にした）。
## 向きの計算は LeadAim。求め直すのは、当たる線を探したときと、撃つ直前に狙いを直したとき。

## 先読みした向き（ラジアン）。先読みしないときは NAN。
var angle: float = NAN


## 先読みした向きがあるか。
func is_found() -> bool:
	return not is_nan(angle)


## いま跳ね返りで当たる角度 aim_angle から、自機が動く先へ当たる向きを求め直す（has_aim は当たる線があるか）。
## 自機が止まっているときと、予測した場所まで届く線がないときは NAN にする（ふつうに自機を狙う）。
func update(tank: Tank, target: Tank, tracer: RicochetTracer, muzzle_distance: float, has_aim: bool,
		aim_angle: float) -> void:
	angle = NAN
	if has_aim and tank.stats.aim_lead_ratio > 0.0 and not target.velocity.is_zero_approx():
		angle = LeadAim.find_ricochet_angle(tank, target, tracer, muzzle_distance, aim_angle)
