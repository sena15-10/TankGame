"""強化パーツのカードのアイコンを作るスクリプト。

使い方（TankGame のフォルダで）:
    python3 tools/make_power_up_icons.py
別の場所に作って見くらべるとき:
    python3 tools/make_power_up_icons.py 出力先のフォルダ

assets/power_ups/ に、26枚（どれも 128×128・背景は透明）を作る。
- 全部ここで図形をかいて作る（AI や外部の画像は使わない）
- 青は自分、赤は敵。地雷は、ゲームの中と同じ黄色い丸に赤いランプ
- カードの枠（ふつう・レアの金・超レアの虹）は、アイコンには入れない（ゲームの画面がかく）
必要なもの: Python 3、Pillow（pip install pillow）
"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

SIZE = 128              # できあがりの大きさ（px）
CANVAS = 512            # この大きさでかいてから縮める（ふちをなめらかにするため）
OUTPUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "power_ups"

INK = (22, 26, 38, 255)
WHITE = (250, 250, 245, 255)
PLAYER = (62, 126, 226, 255)
PLAYER_DARK = (36, 82, 164, 255)
ENEMY = (222, 62, 52, 255)
YELLOW = (244, 206, 52, 255)
ORANGE = (255, 134, 36, 255)
WOOD = (176, 118, 64, 255)
WOOD_LIGHT = (212, 154, 94, 255)
CYAN = (110, 220, 255, 255)
GREEN = (90, 208, 110, 255)
LINE = 14               # ふちの太さ


class Pen:
    """512×512 の紙に、ふち付きの図形をかく。"""

    def __init__(self) -> None:
        self.image = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
        self.draw = ImageDraw.Draw(self.image)

    def polygon(self, points, fill, line=LINE) -> None:
        points = [tuple(p) for p in points]
        if line:
            loop = points + points[:2]
            self.draw.line(loop, fill=INK, width=line * 2, joint="curve")
            for x, y in points:
                self.draw.ellipse((x - line, y - line, x + line, y + line), fill=INK)
        self.draw.polygon(points, fill=fill)

    def circle(self, x, y, r, fill, line=LINE) -> None:
        if line:
            self.draw.ellipse((x - r - line, y - r - line, x + r + line, y + r + line), fill=INK)
        self.draw.ellipse((x - r, y - r, x + r, y + r), fill=fill)

    def line(self, points, fill, width, line=LINE) -> None:
        for color, w in ((INK, width + line * 2), (fill, width)) if line else ((fill, width),):
            self.draw.line(points, fill=color, width=w, joint="curve")
            for x, y in points:
                self.draw.ellipse((x - w / 2, y - w / 2, x + w / 2, y + w / 2), fill=color)

    def paste_layer(self, layer) -> None:
        self.image.alpha_composite(layer)
        self.draw = ImageDraw.Draw(self.image)


def place(points, x, y, angle=0.0, scale=1.0):
    """原点のまわりの点を、angle 度まわして、(x, y) へうつす。"""
    c, s = math.cos(math.radians(angle)), math.sin(math.radians(angle))
    return [(x + (px * c - py * s) * scale, y + (px * s + py * c) * scale) for px, py in points]


def box(w, h):
    return [(-w / 2, -h / 2), (w / 2, -h / 2), (w / 2, h / 2), (-w / 2, h / 2)]


def tank(pen, x, y, scale=1.0, angle=0.0, color=PLAYER, dark=PLAYER_DARK) -> None:
    line = max(8, round(LINE * min(scale, 1.0)))
    for side in (-1, 1):
        ox, oy = place([(0, side * 68)], 0, 0, angle, scale)[0]
        pen.polygon(place(box(190, 40), x + ox, y + oy, angle, scale), (62, 68, 84, 255), line)
    pen.polygon(place(box(172, 112), x, y, angle, scale), color, line)
    pen.polygon(place([(20, -15), (142, -15), (142, 15), (20, 15)], x, y, angle, scale), dark, line)
    pen.circle(x, y, 40 * scale, dark, line)
    pen.circle(x - 8 * scale, y - 10 * scale, 14 * scale, (150, 195, 255, 255), 0)


def bullet(pen, x, y, angle=0.0, scale=1.0, color=WHITE) -> None:
    nose = [(30 + 48 * math.cos(math.radians(a)), 34 * math.sin(math.radians(a))) for a in range(-90, 91, 10)]
    pen.polygon(place([(-66, -34), *nose, (-66, 34)], x, y, angle, scale), color)
    pen.polygon(place([(-66, -34), (-40, -34), (-40, 34), (-66, 34)], x, y, angle, scale), ORANGE, 0)


def mine(pen, x, y, r=70, ring=None) -> None:
    if ring:
        pen.circle(x, y, r + 22, ring)
    pen.circle(x, y, r, YELLOW)
    pen.circle(x, y, r * 0.36, (240, 44, 40, 255), 9)
    pen.circle(x - r * 0.1, y - r * 0.12, r * 0.11, (255, 190, 180, 255), 0)


def plus(pen, x, y, r=48) -> None:
    pen.line([(x - r, y), (x + r, y)], GREEN, 32)
    pen.line([(x, y - r), (x, y + r)], GREEN, 32)
    pen.line([(x - r, y), (x + r, y)], GREEN, 32, 0)


def wall(pen, x0, y0, x1, y1) -> None:
    pen.polygon([(x0, y0), (x1, y0), (x1, y1), (x0, y1)], WOOD)
    pen.draw.rectangle((x0, y0, x1, y0 + 16), fill=WOOD_LIGHT)
    step = 116
    for x in range(int(x0) + step, int(x1) - 20, step):
        pen.draw.line((x, y0, x, y1), fill=(110, 70, 36, 255), width=8)


def star(x, y, outer, inner, count, turn=0.0):
    points = []
    for i in range(count * 2):
        r = outer if i % 2 == 0 else inner
        a = math.radians(turn + 180.0 / count * i)
        points.append((x + r * math.cos(a), y + r * math.sin(a)))
    return points


def shield(pen, x, y, scale, fill, light) -> None:
    half = [(0, -190), (70, -158), (160, -150), (158, -20), (128, 70), (72, 142), (0, 194)]
    shape = half + [(-px, py) for px, py in reversed(half[1:-1])]
    pen.polygon(place(shape, x, y, 0, scale), WHITE, 16)
    pen.polygon(place(shape, x, y, 0, scale * 0.88), fill, 0)
    pen.polygon(place([p for p in shape if p[0] <= 0], x, y, 0, scale * 0.88), light, 0)


def bounce_bullet(pen) -> None:
    wall(pen, 36, 40, 476, 110)
    path = [(66, 440), (240, 134), (372, 366)]
    pen.line(path, CYAN, 26)
    bullet(pen, 396, 408, 60, 1.15)


def aim_line(pen) -> None:
    wall(pen, 36, 40, 476, 110)
    for (x0, y0), (x1, y1), count in (((150, 330), (262, 146), 4), ((262, 146), (380, 336), 4)):
        for i in range(count):
            # 折れる所の点は1つだけにする（行きの最後の点を、壁に当たる所に置く）。
            t = (i + 1) / count if y1 < y0 else (i + 1) / (count + 0.6)
            pen.circle(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, 15, WHITE, 10)
    tank(pen, 116, 400, 0.88, -58)
    for r, color in ((70, ENEMY), (44, WHITE), (20, ENEMY)):
        pen.circle(396, 396, r, color, LINE if r == 70 else 0)


def more_bullets(pen) -> None:
    for x in (110, 236, 362):
        bullet(pen, x, 232, -90, 1.75)
    plus(pen, 404, 404, 56)


def fast_bullet(pen) -> None:
    for y, x0 in ((150, 120), (362, 120), (92, 230), (420, 230)):
        pen.line([(x0, y), (x0 + 130, y)], CYAN, 18, 10)
    pen.polygon([(250, 176), (120, 204), (170, 232), (30, 256), (170, 280), (120, 308), (250, 336)], ORANGE)
    pen.polygon([(250, 206), (170, 232), (110, 256), (170, 280), (250, 306)], YELLOW, 0)
    bullet(pen, 338, 256, 0, 1.75)


def more_mines(pen) -> None:
    mine(pen, 158, 176, 92)
    mine(pen, 354, 176, 92)
    mine(pen, 206, 364, 92)
    plus(pen, 404, 404, 56)


def big_blast(pen) -> None:
    pen.polygon(star(256, 256, 232, 148, 12, 7), ENEMY)
    pen.polygon(star(256, 256, 186, 120, 12, 7), ORANGE, 0)
    pen.polygon(star(256, 256, 142, 96, 12, 7), YELLOW, 0)
    mine(pen, 256, 256, 58)


def fast_tank(pen) -> None:
    for y, x0, x1 in ((150, 34, 130), (220, 14, 110), (292, 14, 110), (362, 34, 130)):
        pen.line([(x0, y), (x1, y)], WHITE, 16, 10)
    tank(pen, 250, 256, 1.3, 0)
    for x in (386, 446):
        pen.line([(x - 26, 86), (x + 14, 126), (x - 26, 166)], GREEN, 24, 12)


def first_move(pen) -> None:
    pen.polygon([(224, 34), (288, 34), (288, 96), (224, 96)], (150, 160, 182, 255))
    pen.polygon(place(box(66, 40), 414, 122, 45), (150, 160, 182, 255))
    pen.circle(256, 288, 176, (150, 160, 182, 255))
    pen.circle(256, 288, 142, WHITE, 0)
    pen.draw.pieslice((256 - 142, 288 - 142, 256 + 142, 288 + 142), -90, 60, fill=GREEN)
    for a in range(0, 360, 30):
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        pen.draw.line((256 + 118 * c, 288 + 118 * s, 256 + 136 * c, 288 + 136 * s), fill=INK, width=10)
    pen.line([(256, 288), (256, 180)], INK, 18, 0)
    pen.line([(256, 288), (326, 328)], ENEMY, 18, 0)
    pen.circle(256, 288, 18, INK, 0)


def barrier(pen) -> None:
    tank(pen, 232, 280, 1.02, 0)
    layer = Image.new("RGBA", (CANVAS, CANVAS), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    d.ellipse((38, 86, 426, 474), fill=(110, 220, 255, 84), outline=INK, width=34)
    d.ellipse((46, 94, 418, 466), outline=CYAN, width=20)
    d.arc((84, 132, 380, 428), 185, 250, fill=(255, 255, 255, 230), width=20)
    pen.paste_layer(layer)
    pen.polygon(star(374, 142, 82, 40, 8, 10), YELLOW, 12)
    bullet(pen, 432, 78, 135, 0.92)


def own_mine_guard(pen) -> None:
    shield(pen, 256, 256, 1.2, (44, 104, 204, 255), (92, 156, 246, 255))
    mine(pen, 256, 244, 84, WHITE)


def enemy_mine_guard(pen) -> None:
    shield(pen, 256, 256, 1.2, (116, 58, 190, 255), (164, 108, 236, 255))
    mine(pen, 256, 244, 84, ENEMY)
    pen.line([(150, 350), (362, 138)], WHITE, 18, 10)


def heart(pen, x, y, scale) -> None:
    """残機を表すハート。中に自機をかいて、「戦車の命」と分かるようにする。"""
    def shape(k):
        points = []
        for i in range(120):
            t = math.radians(i * 3)
            hx = 16 * math.sin(t) ** 3
            hy = -(13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))
            points.append((x + hx * 13.4 * scale * k, y + hy * 13.4 * scale * k))
        return points
    pen.polygon(shape(1.0), WHITE)
    pen.polygon(shape(0.9), (236, 72, 92, 255), 0)
    tank(pen, x - 14 * scale, y - 26 * scale, 0.92 * scale)


def life(pen) -> None:
    heart(pen, 256, 246, 1.08)


def plus_number(pen, number: int) -> None:
    """「+1」「+2」を、フォントを使わずに線でかく。"""
    digits = {
        1: [(400, 372), (430, 348), (430, 458)],
        2: [(394, 372), (412, 350), (444, 346), (466, 368), (462, 396), (394, 458), (470, 458)],
    }
    for color, width in ((INK, 62), (GREEN, 32)):
        pen.line([(268, 412), (348, 412)], color, width, 0)
        pen.line([(308, 372), (308, 452)], color, width, 0)
        pen.line(digits[number], color, width, 0)


def life_plus_1(pen) -> None:
    heart(pen, 226, 226, 0.96)
    plus_number(pen, 1)


def life_plus_2(pen) -> None:
    heart(pen, 226, 226, 0.96)
    plus_number(pen, 2)


def hard_bullet(pen) -> None:
    pen.polygon(star(330, 256, 150, 78, 10, 9), YELLOW)
    bullet(pen, 190, 256, 0, 2.0, (188, 202, 226, 255))
    pen.line([(150, 226), (236, 226)], WHITE, 14, 0)
    bullet(pen, 446, 256, 180, 0.8, (255, 170, 160, 255))


def big_bullet(pen) -> None:
    bullet(pen, 128, 330, -90, 1.15)
    pen.line([(206, 300), (250, 300)], GREEN, 22, 10)
    pen.polygon([(246, 262), (294, 300), (246, 338)], GREEN, 10)
    bullet(pen, 390, 270, -90, 2.4)


def quick_mine(pen) -> None:
    mine(pen, 200, 290, 132)
    pen.polygon([(392, 40), (290, 236), (366, 236), (322, 400), (470, 188), (392, 188), (444, 40)], CYAN)


def long_mine(pen) -> None:
    mine(pen, 186, 300, 126)
    pen.polygon([(318, 60), (476, 60), (476, 92), (412, 178), (476, 264), (476, 296), (318, 296), (318, 264), (382, 178), (318, 92)], WHITE)
    pen.polygon([(352, 106), (442, 106), (397, 166)], ORANGE, 0)
    pen.polygon([(397, 206), (446, 270), (348, 270)], ORANGE, 0)
    for y in (60, 296):
        pen.line([(312, y), (482, y)], WOOD, 22, 10)


def small_body(pen) -> None:
    tank(pen, 244, 256, 0.92)
    for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        tip = (256 + sx * 146, 256 + sy * 128)
        pen.line([(256 + sx * 214, 256 + sy * 196), tip], GREEN, 24, 12)
        pen.line([(tip[0] + sx * 52, tip[1]), tip, (tip[0], tip[1] + sy * 52)], GREEN, 24, 12)
        pen.line([(256 + sx * 214, 256 + sy * 196), tip], GREEN, 24, 0)


def mine_glasses(pen) -> None:
    for i in range(18):
        x, y = 256 + 214 * math.cos(math.radians(i * 20)), 256 + 214 * math.sin(math.radians(i * 20))
        pen.circle(x, y, 13, ENEMY, 8)
    pen.line([(326, 326), (420, 420)], WOOD, 44)
    pen.circle(236, 236, 128, WHITE)
    pen.circle(236, 236, 104, (52, 78, 122, 255), 0)
    mine(pen, 236, 236, 62)


def find_white(pen) -> None:
    layer = Pen()
    tank(layer, 246, 330, 1.15, 0, (240, 242, 248, 255), (190, 198, 214, 255))
    alpha = layer.image.getchannel("A").point(lambda a: a * 7 // 10)
    layer.image.putalpha(alpha)
    pen.paste_layer(layer.image)
    upper = [(256 + 170 * math.cos(math.radians(a)), 176 + 116 * math.sin(math.radians(a))) for a in range(200, 341, 10)]
    lower = [(256 + 170 * math.cos(math.radians(a)), 98 + 116 * math.sin(math.radians(a))) for a in range(20, 161, 10)]
    pen.polygon(upper + lower, WHITE)
    pen.circle(256, 137, 46, PLAYER, 0)
    pen.circle(256, 137, 22, INK, 0)


def recover(pen) -> None:
    tank(pen, 244, 262, 0.92)
    box_ = (56, 62, 456, 462)
    for color, width, grow in ((INK, 60, 14), (GREEN, 32, 0)):
        pen.draw.arc(tuple(v + (-grow if i < 2 else grow) for i, v in enumerate(box_)), -40, 250, fill=color, width=width)
    pen.polygon([(352, 150), (470, 156), (424, 48)], GREEN)


def good_luck(pen) -> None:
    pen.line([(262, 270), (300, 370), (290, 464)], (52, 150, 76, 255), 26)
    for turn in range(4):
        angle = 45 + turn * 90
        leaf = [(0, 0), (60, -84), (120, -92), (156, -50), (140, 0), (156, 50), (120, 92), (60, 84)]
        pen.polygon(place(leaf, 256, 220, angle, 1.0), GREEN)
        pen.line(place([(30, 0), (104, 0)], 256, 220, angle), (150, 236, 160, 255), 12, 0)
    pen.polygon(star(420, 392, 78, 34, 5, -90), YELLOW, 12)


def own_bullet_guard(pen) -> None:
    """自分の弾が、壁で跳ね返って自分にもどってきても平気。"""
    wall(pen, 404, 40, 476, 472)
    pen.line([(216, 120), (384, 200), (300, 268)], CYAN, 24)
    bullet(pen, 292, 274, 141, 0.95)
    tank(pen, 146, 372, 0.92, 0)
    shield(pen, 160, 372, 0.44, (44, 104, 204, 255), (92, 156, 246, 255))


def enemy_aim(pen) -> None:
    """赤い敵の砲台からのびる点線と、それを見る目。"""
    tank(pen, 120, 372, 0.88, -32, ENEMY, (160, 36, 32, 255))
    for i in range(6):
        pen.circle(262 + i * 40, 283 - i * 25, 15, (255, 120, 104, 255), 10)
    upper = [(190 + 140 * math.cos(math.radians(a)), 160 + 98 * math.sin(math.radians(a))) for a in range(200, 341, 10)]
    lower = [(190 + 140 * math.cos(math.radians(a)), 93 + 98 * math.sin(math.radians(a))) for a in range(20, 161, 10)]
    pen.polygon(upper + lower, WHITE)
    pen.circle(190, 126, 40, ENEMY, 0)
    pen.circle(190, 126, 19, INK, 0)


def pierce(pen) -> None:
    """弾が敵をつらぬいて、そのまま飛び続ける。"""
    tank(pen, 186, 256, 1.12, -90, ENEMY, (160, 36, 32, 255))
    pen.line([(24, 270), (350, 270)], CYAN, 40)
    pen.line([(24, 270), (350, 270)], WHITE, 14, 0)
    pen.polygon(star(290, 270, 104, 48, 9, 12), YELLOW)
    bullet(pen, 390, 270, 0, 1.5)


ICONS = {
    "bounce_bullet": bounce_bullet,         # リフレクトショット
    "aim_line": aim_line,                   # トレースサイト
    "more_bullets": more_bullets,           # フルマガジン（レア）
    "fast_bullet": fast_bullet,             # ソニックバレット
    "more_mines": more_mines,               # マインストック
    "big_blast": big_blast,                 # メガブラスト
    "fast_tank": fast_tank,                 # ターボエンジン
    "first_move": first_move,               # ファーストストライク
    "own_bullet_guard": own_bullet_guard,   # リターンガード（レア）
    "enemy_aim": enemy_aim,                 # スナイプスキャン
    "barrier": barrier,                     # イージスバリア（超レア）
    "own_mine_guard": own_mine_guard,       # ブラストアーマー（レア）
    "pierce": pierce,                       # ピアスキャノン（超レア）
    "enemy_mine_guard": enemy_mine_guard,   # マインジャマー（超レア）
    "life": life,                           # 残機（画面の「残機」の横に出す）
    "life_plus_1": life_plus_1,             # 残機+1
    "life_plus_2": life_plus_2,             # 残機+2
    "hard_bullet": hard_bullet,             # アイアンバレット（レア）
    "big_bullet": big_bullet,               # ヘビーバレット（レア）
    "quick_mine": quick_mine,               # クイックマイン（ここから下は、おまけの小さなパーツ）
    "long_mine": long_mine,                 # ロングマイン
    "small_body": small_body,               # スリムボディ
    "mine_glasses": mine_glasses,           # マインスコープ
    "find_white": find_white,               # ゴーストアイ
    "recover": recover,                     # リベンジタイム
    "good_luck": good_luck,                 # ラッキークローバー
}


def make(name: str) -> Image.Image:
    pen = Pen()
    ICONS[name](pen)
    return pen.image


def main() -> None:
    output = Path(sys.argv[1]) if len(sys.argv) > 1 else OUTPUT_DIR
    output.mkdir(parents=True, exist_ok=True)
    for name in ICONS:
        make(name).resize((SIZE, SIZE), Image.LANCZOS).save(output / f"{name}.png", optimize=True)
        print(output / f"{name}.png")


if __name__ == "__main__":
    main()
