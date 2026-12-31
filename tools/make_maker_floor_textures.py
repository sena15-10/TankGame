"""ステージメイクだけで使う床の画像（人工芝・砂場・ダンボール・街）を作るスクリプト。

使い方（TankGame のフォルダで）:
    python3 tools/make_maker_floor_textures.py

assets/textures/ に、次の4枚（どれも 512×512）を作る。
- floor_turf.png      人工芝のマット
- floor_sand.png      砂場
- floor_cardboard.png ダンボール
- floor_town.png      街（広い道路の交差点。街角に歩道と建物がある）
本編の床（make_floor_texture.py）と同じ決まりで作る。
- 上下左右につなぎ目なしで並べられる
- マットの継ぎ目・道路などの区切りは、マス（32px）の区切りに重ねる
- 壁・赤い壁・穴、敵の15色、白い弾とまぎれない色にする。とくに次の2つに気をつける
  - 街の建物は、壁とまちがえないよう、影も厚みも付けず、うすい色で「印刷した絵」に見せる
  - 道路の線や紙の印は、白い弾とまぎれないよう、白にしない
必要なもの: Python 3、numpy、Pillow（pip install numpy pillow）
"""
import numpy as np
from PIL import Image, ImageDraw

from make_floor_texture import SIZE, TILE, periodic_noise, save

# 線や丸のふちをなめらかにするため、この倍率で大きくかいてから縮める。
SCALE = 4

# ---- 人工芝のマット ----
TURF = {
    "seed": 51,
    "base_color": (0.22, 0.42, 0.27),   # 暗めの緑。黄緑の戦車とは明るさと色のあざやかさで分ける
    "stripe_tiles": 2,                  # 芝の向きがかわる帯の幅（マス）
    "stripe_tone": 0.05,                # 帯の明るさの差（±）
    "blade_count": 26000,               # 芝の葉（短い線）の数
    "blade_length": (3, 6),             # 葉の長さ（px）
    "blade_tone": 0.20,                 # 葉ごとの明るさの差（±）
    "mat_tiles": 8,                     # マット1枚の大きさ（マス）
    "seam_dark": 0.72,                  # マットの継ぎ目の暗さ
    "blotch": 0.05,
    "output": "floor_turf.png",
}

# ---- 砂場 ----
SAND = {
    "seed": 52,
    "base_color": (0.86, 0.76, 0.57),   # うすいベージュ。白の戦車・白い弾とは、黄みで分ける
    "ripple_period": 16.0,              # 風でできた波もようの間隔（px）
    "ripple_strength": 0.045,
    "ripple_warp": 26.0,                # 波のまがり具合（px）
    "grain": 0.10,                      # 砂つぶのざらつき
    "blotch": 0.05,
    "pebble_count": 70,                 # 小石の数
    "pebble_radius": (1.0, 2.2),        # 小石の大きさ（px）。大きいと弾や地雷に見える
    "pebble_color": (0.66, 0.54, 0.39),
    "output": "floor_sand.png",
}

# ---- ダンボール ----
CARDBOARD = {
    "seed": 53,
    "base_color": (0.76, 0.60, 0.42),   # 明るめの茶。茶の戦車とは明るさで分ける
    "sheet_tiles": 8,                   # 紙1枚の大きさ（マス）
    "sheet_tone": 0.03,                 # 紙ごとの明るさの差（±）
    "flute_period": 4.0,                # 中の波がすけて見える、たての筋の間隔（px）
    "flute_strength": 0.025,
    "fiber": 0.05,                      # 紙のせんいのざらつき
    "blotch": 0.04,
    "crease_dark": 0.88,                # 折り目の暗さ
    "crease_light": 1.07,
    "edge_dark": 0.62,                  # 紙と紙のすき間の暗さ
    "tape_width": 20,                   # ガムテープの幅（px）
    "tape_color": (0.84, 0.72, 0.52),
    "tape_mix": 0.75,
    "print_color": (0.55, 0.38, 0.27),  # 印刷の色（かすれたこげ茶）
    "print_mix": 0.55,
    "output": "floor_cardboard.png",
}

# ---- 街（大通りの交差点） ----
# 戦車が道路の上で戦って見えるよう、床の大部分を広い道路にして、街区（歩道と建物）は小さな島にする。
TOWN = {
    "seed": 54,
    "road_color": (0.43, 0.37, 0.335),  # 茶色がかった灰色。ふつうの灰色や青みの灰色は、灰の戦車・木の壁とまぎれる
    "patch_tone": 0.05,                 # 舗装を直したあと（四角）の明るさの差（±）
    "line_color": (0.74, 0.64, 0.44),   # 車線・横断歩道（うすい黄土色）。白にすると白い弾とまぎれる
    "center_color": (0.74, 0.55, 0.24), # まん中の2本線（こい黄土色）
    "curb_color": (0.60, 0.53, 0.42),   # 歩道のふち石
    "walk_color": (0.78, 0.71, 0.56),   # 歩道
    "walk_line": 0.92,                  # 歩道の敷石の線の暗さ
    "tree_color": (0.36, 0.50, 0.34),
    "roof_colors": (                    # 屋根。どれも、くすませて「印刷した絵」に見せる
        (0.78, 0.58, 0.50), (0.84, 0.74, 0.50), (0.52, 0.68, 0.54), (0.74, 0.52, 0.60)),
    "roof_line": 0.86,                  # 屋根のふちと棟の線の暗さ
    "road_tiles": 10,                   # 大通りの幅（マス）。縦と横に1本ずつ通す。残り（6マス）が街区になる
    "lane_tiles": 2,                    # 車線の幅（マス）。片側2車線で、両はしに1マスずつ路肩が残る
    "fine_noise": 0.06,
    "blotch": 0.05,
    "output": "floor_town.png",
}


class Canvas:
    """SCALE 倍の大きさでかく紙。はしをまたぐ形は、反対側にも同じものをかいて、つながるようにする。"""

    def __init__(self, color: tuple, mode: str = "RGB") -> None:
        self.image = Image.new(mode, (SIZE * SCALE, SIZE * SCALE), self._ink(color))
        self.draw = ImageDraw.Draw(self.image)

    @staticmethod
    def _ink(color):
        if isinstance(color, (int, float)):
            return int(color * 255)
        return tuple(int(round(c * 255)) for c in color)

    def _each(self, box):
        """形の範囲 box（px）を、はしをまたぐ分だけずらした並びで返す。"""
        for dy in (-SIZE, 0, SIZE):
            for dx in (-SIZE, 0, SIZE):
                x0, y0, x1, y1 = box[0] + dx, box[1] + dy, box[2] + dx, box[3] + dy
                if x1 > 0 and y1 > 0 and x0 < SIZE and y0 < SIZE:
                    yield dx, dy

    def rect(self, x, y, w, h, color, radius=0.0) -> None:
        for dx, dy in self._each((x, y, x + w, y + h)):
            box = [(x + dx) * SCALE, (y + dy) * SCALE, (x + w + dx) * SCALE - 1, (y + h + dy) * SCALE - 1]
            self.draw.rounded_rectangle(box, radius * SCALE, fill=self._ink(color))

    def circle(self, x, y, r, color) -> None:
        for dx, dy in self._each((x - r, y - r, x + r, y + r)):
            self.draw.ellipse([(x - r + dx) * SCALE, (y - r + dy) * SCALE,
                               (x + r + dx) * SCALE, (y + r + dy) * SCALE], fill=self._ink(color))

    def polygon(self, points, color) -> None:
        xs = [p[0] for p in points]
        ys = [p[1] for p in points]
        for dx, dy in self._each((min(xs), min(ys), max(xs), max(ys))):
            self.draw.polygon([((x + dx) * SCALE, (y + dy) * SCALE) for x, y in points], fill=self._ink(color))

    def line(self, points, color, width) -> None:
        xs = [p[0] for p in points]
        ys = [p[1] for p in points]
        for dx, dy in self._each((min(xs) - width, min(ys) - width, max(xs) + width, max(ys) + width)):
            self.draw.line([((x + dx) * SCALE, (y + dy) * SCALE) for x, y in points],
                           fill=self._ink(color), width=int(width * SCALE), joint="curve")

    def pixels(self) -> np.ndarray:
        small = self.image.resize((SIZE, SIZE), Image.BOX)
        return np.asarray(small, np.float32) / 255.0


def shade(color, factor):
    return tuple(min(c * factor, 1.0) for c in color)


def add_noise(image: np.ndarray, noise: np.ndarray, strength: float) -> np.ndarray:
    """noise（0〜1）で、明るさを ±strength だけゆらす。"""
    return image * (1.0 - strength + strength * 2.0 * noise)[..., None]


def make_turf(p: dict) -> np.ndarray:
    """短い葉を1本ずつかいた人工芝。2マスごとに芝の向きがかわり、帯の明るさが少しちがって見える。"""
    rng = np.random.default_rng(p["seed"])
    ys, xs = np.mgrid[0:SIZE, 0:SIZE]
    band = (xs // (p["stripe_tiles"] * TILE)) % 2
    tone = 1.0 + np.where(band == 0, p["stripe_tone"], -p["stripe_tone"]).astype(np.float32)
    # 葉は、横に少しずれながら縦にのびる短い線。先のほうほど明るくして、立って見えるようにする。
    for _ in range(p["blade_count"]):
        x, y = int(rng.integers(0, SIZE)), int(rng.integers(0, SIZE))
        length = int(rng.integers(*p["blade_length"], endpoint=True))
        lean = rng.uniform(-0.4, 0.4) + (0.25 if band[y, x] == 0 else -0.25)
        base = rng.uniform(-p["blade_tone"], p["blade_tone"])
        side = tone[y, x]
        for step in range(length):
            at = ((y - step) % SIZE, int(x + lean * step) % SIZE)
            tone[at] = 0.35 * tone[at] + 0.65 * side * (1.0 + base * (0.5 + step / length))
    image = np.array(p["base_color"], np.float32) * tone[..., None]
    mat = p["mat_tiles"] * TILE
    image[::mat] *= p["seam_dark"]
    image[:, ::mat] *= p["seam_dark"]
    return add_noise(image, periodic_noise(rng, 4), p["blotch"])


def make_sand(p: dict) -> np.ndarray:
    """風の波もようと小石のある砂場。"""
    rng = np.random.default_rng(p["seed"])
    ys, _ = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    warp = periodic_noise(rng, 4) * p["ripple_warp"] * 2.0 + periodic_noise(rng, 16) * 5.0
    wave = np.sin((ys + warp) * (2.0 * np.pi / p["ripple_period"]))
    # 波がどこも同じ強さだと、しま模様に見えるので、場所によって弱める。
    ripple = wave * (0.35 + 0.9 * periodic_noise(rng, 8))
    canvas = Canvas(p["base_color"])
    for _ in range(p["pebble_count"]):
        x, y = rng.uniform(0, SIZE, 2)
        r = rng.uniform(*p["pebble_radius"])
        canvas.circle(x + 0.6, y + 0.8, r, shade(p["base_color"], 0.84))
        canvas.circle(x, y, r, shade(p["pebble_color"], rng.uniform(0.95, 1.2)))
    image = canvas.pixels() * (1.0 + p["ripple_strength"] * ripple)[..., None]
    image = add_noise(image, rng.random((SIZE, SIZE)).astype(np.float32), p["grain"] * 0.5)
    image = add_noise(image, periodic_noise(rng, 128), p["grain"] * 0.5)
    return add_noise(image, periodic_noise(rng, 4), p["blotch"])


def make_cardboard(p: dict) -> np.ndarray:
    """箱を開いて敷いたダンボール。折り目・ガムテープ・かすれた印刷がある。"""
    rng = np.random.default_rng(p["seed"])
    ys, xs = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    base = np.array(p["base_color"], np.float32)
    sheet = p["sheet_tiles"] * TILE
    image = np.ones((SIZE, SIZE, 3), np.float32) * base
    ink = Canvas(0.0, "L")
    tape = Canvas(0.0, "L")
    marks = [draw_up_arrows, draw_box_mark, draw_barcode, draw_up_arrows]
    for index, (sy, sx) in enumerate([(0, 0), (0, sheet), (sheet, 0), (sheet, sheet)]):
        part = (slice(sy, sy + sheet), slice(sx, sx + sheet))
        image[part] *= 1.0 + rng.uniform(-p["sheet_tone"], p["sheet_tone"])
        # 紙ごとに向きをかえる（折り目が全部同じ向きだと、しま模様に見えるため）。
        upright = index in (0, 3)
        along = xs[part] if upright else ys[part]
        image[part] *= (1.0 + p["flute_strength"] * np.sin(along * 2.0 * np.pi / p["flute_period"]))[..., None]
        fold = sheet // 4
        for at in (fold, sheet - fold):
            if upright:
                image[sy + at - 1:sy + at + 1, sx:sx + sheet] *= p["crease_dark"]
                image[sy + at + 1, sx:sx + sheet] *= p["crease_light"]
            else:
                image[sy:sy + sheet, sx + at - 1:sx + at + 1] *= p["crease_dark"]
                image[sy:sy + sheet, sx + at + 1] *= p["crease_light"]
        marks[index](ink, sx + sheet / 2, sy + sheet / 2)
    image[::sheet] *= p["edge_dark"]
    image[:, ::sheet] *= p["edge_dark"]
    # ガムテープは、紙と紙の継ぎ目の上に貼る。
    half = p["tape_width"] / 2
    tape.rect(TILE, sheet - half, sheet - TILE * 2, half * 2, 1.0)
    tape.rect(sheet - half, sheet + TILE, half * 2, sheet - TILE * 2, 1.0)
    # 印刷は、紙のざらつきでところどころかすれる。
    worn = np.clip(0.45 + periodic_noise(rng, 64) * 0.9, 0.0, 1.0)
    ink_mix = (ink.pixels() * p["print_mix"] * worn)[..., None]
    image = image * (1.0 - ink_mix) + np.array(p["print_color"], np.float32) * ink_mix
    tape_mix = (tape.pixels() * p["tape_mix"])[..., None]
    image = image * (1.0 - tape_mix) + np.array(p["tape_color"], np.float32) * tape_mix
    image = add_noise(image, periodic_noise(rng, 128), p["fiber"])
    return add_noise(image, periodic_noise(rng, 4), p["blotch"])


def draw_up_arrows(ink: Canvas, x: float, y: float) -> None:
    """「こちらが上」の、2本の矢印と下の線。"""
    for side in (-18, 18):
        cx = x + side
        ink.polygon([(cx, y - 26), (cx + 13, y - 8), (cx - 13, y - 8)], 1.0)
        ink.rect(cx - 5, y - 9, 10, 26, 1.0)
    ink.rect(x - 34, y + 22, 68, 5, 1.0)


def draw_box_mark(ink: Canvas, x: float, y: float) -> None:
    """荷物の箱の絵を、四角いわくで囲んだ印。"""
    ink.rect(x - 32, y - 28, 64, 56, 1.0, 5)
    ink.rect(x - 28, y - 24, 56, 48, 0.0, 3)
    ink.line([(x - 17, y - 8), (x, y - 16), (x + 17, y - 8), (x + 17, y + 10), (x, y + 18),
              (x - 17, y + 10), (x - 17, y - 8), (x, y), (x + 17, y - 8)], 1.0, 3)
    ink.line([(x, y), (x, y + 18)], 1.0, 3)


def draw_barcode(ink: Canvas, x: float, y: float) -> None:
    """太さのちがう線を並べた、荷札のしま。数字や文字は入れない（読める情報に見せないため）。"""
    at = x - 34
    for index, width in enumerate((3, 1.5, 4, 2, 1.5, 5, 2, 3, 1.5, 4, 2, 5, 1.5, 3)):
        ink.rect(at, y - 16, width, 32, 1.0)
        at += width + (2.5 if index % 3 else 3.5)


def make_town(p: dict) -> np.ndarray:
    """上から見た大通りの交差点。車線・横断歩道・街区の区切りは、マスの区切りに合わせる。"""
    rng = np.random.default_rng(p["seed"])
    canvas = Canvas(p["road_color"])
    road = p["road_tiles"] * TILE
    draw_patches(canvas, rng, p)
    # 横の道と縦の道は、縦と横を入れかえただけの同じ形にする。
    for vertical in (False, True):
        draw_road_lines(canvas, p, road, vertical)
    draw_block(canvas, rng, p, road, SIZE - road)
    image = canvas.pixels()
    image = add_noise(image, rng.random((SIZE, SIZE)).astype(np.float32), p["fine_noise"] * 0.5)
    image = add_noise(image, periodic_noise(rng, 128), p["fine_noise"] * 0.5)
    return add_noise(image, periodic_noise(rng, 4), p["blotch"])


def draw_patches(canvas: Canvas, rng, p: dict) -> None:
    """舗装を直したあと。広い道路が1色の平らな面に見えないように、明るさの少しちがう四角を置く。"""
    for x, y, w, h in ((1, 6, 3, 2), (6, 1, 2, 3), (4, 4, 2, 1), (12, 7, 3, 1), (2, 12, 1, 3), (7, 11, 1, 2)):
        tone = 1.0 + rng.choice((-1.0, 1.0)) * p["patch_tone"]
        canvas.rect(x * TILE + 4, y * TILE + 4, w * TILE - 8, h * TILE - 8, shade(p["road_color"], tone), 2)


def draw_road_lines(canvas: Canvas, p: dict, road: float, vertical: bool) -> None:
    """1本の大通りの線。交差点（はしから road まで）の中は、まん中の目印だけにする。"""
    def rect(along, across, length, thick, color):
        if vertical:
            canvas.rect(across, along, thick, length, color)
        else:
            canvas.rect(along, across, length, thick, color)

    line, middle, lane = p["line_color"], road / 2, p["lane_tiles"] * TILE
    # 横断歩道は、街区の両はしの1マス。
    for start in (road, SIZE - TILE):
        for k in range(int(road // 16)):
            rect(start + 5, k * 16 + 4, TILE - 10, 8, line)
    # 横断歩道の間（4マス）に、停止線・まん中の2本線・車線の破線・路肩の線を引く。
    first, length = road + TILE, SIZE - road - TILE * 2
    for side in (-3, 2):
        rect(first, middle + side - 0.75, length, 2, p["center_color"])
    for side in (-1, 1):
        for k in range(int(length // TILE)):
            rect(first + k * TILE + 8, middle + side * lane - 1, 16, 2, line)
        rect(first, middle + side * lane * 2 - 1, length, 2, line)
    rect(first + 4, middle + 4, 4, lane * 2 - 4, line)
    rect(first + length - 8, middle - lane * 2, 4, lane * 2 - 4, line)
    # 交差点のまん中の、ひし形の目印（縦と横で同じ形なので、1回だけかく）。
    if not vertical:
        points = [(middle, middle - 26), (middle + 14, middle), (middle, middle + 26), (middle - 14, middle)]
        canvas.line(points + points[:2], line, 2)
    # 交差点を通りぬける車線の、とぎれた案内の線。
    for side in (-1, 1):
        for k in range(int(road // TILE)):
            if abs(k * TILE + 16 - middle) > lane:
                rect(k * TILE + 11, middle + side * lane - 0.75, 10, 1.5, line)


def draw_block(canvas: Canvas, rng, p: dict, start: float, size: float) -> None:
    """交差点の角の街区。外まわりの1マスが歩道で、中の4×4マスに建物を4つならべ、歩道に木を植える。"""
    canvas.rect(start, start, size, size, p["curb_color"], 12)
    canvas.rect(start + 3, start + 3, size - 6, size - 6, p["walk_color"], 10)
    for at in np.arange(start + 16, start + size - 8, 16):
        canvas.rect(at, start + 4, 1, size - 8, shade(p["walk_color"], p["walk_line"]))
        canvas.rect(start + 4, at, size - 8, 1, shade(p["walk_color"], p["walk_line"]))
    inner = start + TILE - 4
    # 建物の大きさ（左上・右上・左下・右下）。全部同じ大きさだと、タイルの並びに見えてしまう。
    for (x, y, w, h), color, pointed in zip(
            ((0, 0, 76, 60), (80, 0, 56, 84), (0, 64, 76, 72), (80, 88, 56, 48)),
            p["roof_colors"], (False, True, True, False)):
        draw_roof(canvas, p, inner + x, inner + y, w, h, color, pointed)
    for k in (0.5, 2.5, 4.5):
        draw_tree(canvas, rng, p, start + 14, start + k * TILE + 16)
        draw_tree(canvas, rng, p, start + size - 14, start + k * TILE + 16)


def draw_roof(canvas: Canvas, p: dict, x, y, w, h, color, pointed: bool) -> None:
    """上から見た屋根。pointed なら三角屋根（棟の線）、ちがえば平らな屋上（四角いわく）。"""
    line = shade(color, p["roof_line"])
    canvas.rect(x, y, w, h, line, 3)
    canvas.rect(x + 1.5, y + 1.5, w - 3, h - 3, color, 2)
    if not pointed:
        canvas.rect(x + 6, y + 6, w - 12, h - 12, line, 2)
        canvas.rect(x + 7.5, y + 7.5, w - 15, h - 15, shade(color, 1.05), 1)
        canvas.rect(x + 12, y + 12, 9, 7, line, 1)
        return
    # 四方に下がる屋根。長いほうの辺に沿って棟を通し、四すみからななめの線をのばす。
    inset = min(w, h) / 2
    ends = ((x + inset, y + h / 2), (x + w - inset, y + h / 2)) if w >= h else \
        ((x + w / 2, y + inset), (x + w / 2, y + h - inset))
    canvas.line(list(ends), line, 2)
    corners = ((x, y), (x, y + h)), ((x + w, y), (x + w, y + h))
    if w < h:
        corners = ((x, y), (x + w, y)), ((x, y + h), (x + w, y + h))
    for end, pair in zip(ends, corners):
        for corner in pair:
            canvas.line([end, corner], line, 1.5)


def draw_tree(canvas: Canvas, rng, p: dict, x, y) -> None:
    """上から見た木。3つの丸を重ねた、もこもこした形（丸1つだと、地雷や穴に見えるため）。"""
    turn = rng.uniform(0, 2 * np.pi)
    for index in range(3):
        angle = turn + index * 2 * np.pi / 3
        canvas.circle(x + np.cos(angle) * 3.5, y + np.sin(angle) * 3.5, 5, p["tree_color"])
    canvas.circle(x - 1.5, y - 1.5, 3.5, shade(p["tree_color"], 1.15))


def main() -> None:
    save(make_turf(TURF), TURF["output"])
    save(make_sand(SAND), SAND["output"])
    save(make_cardboard(CARDBOARD), CARDBOARD["output"])
    save(make_town(TOWN), TOWN["output"])


if __name__ == "__main__":
    main()
