"""エクストラステージの床と赤い壁の画像を作るスクリプト。

使い方（TankGame のフォルダで）:
    python3 tools/make_extra_textures.py

assets/textures/ に、次の2枚を作る（仕様書 11-4）。
- floor_road.png      こわれた道路（512×512）。割れ目、砂利の見えるくぼみ、かすれた黄土色の線
- wall_barricade.png  道路工事の赤いバリケード（256×256）。赤い壁（~）に使う。ななめの帯と、ひび
ほかの床・壁（make_floor_texture.py・make_wall_textures.py）と同じ決まりで作る。
- 上下左右につなぎ目なしで並べられる
- 道路の線・ブロックの区切りは、マス（32px）の区切りに重ねる
- 光は左上から当たる
- 壁・穴・敵・弾とまぎれない色にする。とくに次の3つに気をつける
  - くぼみは、穴（黒い丸）とまちがえないよう、いびつな形にして明るい砂利を見せる
  - 道路の線は、白い弾・白の戦車とまぎれないよう、白ではなく、かすれた黄土色にする
  - 赤い壁は「地雷で壊せる」と分かるよう、赤を主役にして、ひびを入れる
必要なもの: Python 3 だけ（numpy と Pillow が入らない PC でも作れるように、標準の機能だけで書いてある）。
乱数の順番を変えると模様が変わるので、処理の順番を入れかえるときは注意する。
"""
import math
import random
import struct
import zlib
from pathlib import Path

Color = tuple[float, float, float]

# ---- 調整する数値（共通） ----
OUTPUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "textures"
TILE = 32                               # 1マスの大きさ（px）

# ---- こわれた道路 ----
ROAD_SIZE = 512
ROAD_SEED = 91                          # 変えると割れ目とくぼみの場所が変わる
ASPHALT_COLOR: Color = (0.375, 0.405, 0.485)    # 青みの灰色。ふつうの灰色にすると灰の戦車とまぎれる
SLAB_CELLS = 5                          # 大きな割れ目で分かれるかたまりの数（縦・横）
SLAB_TONE_RANGE = 0.045                 # かたまりごとの明るさのばらつき（±）
FINE_CRACK_CELLS = 26                   # 細かい割れ目の細かさ
FINE_CRACK_LIMIT = 0.64                 # 細かい割れ目が出る広さ（小さいほど広い）
CRACK_DARK = 0.64                       # 大きな割れ目の暗さ。暗くしすぎると黒の戦車とまぎれる
FINE_CRACK_DARK = 0.80                  # 細かい割れ目の暗さ
LINE_COLOR: Color = (0.66, 0.56, 0.33)  # 道路の線（黄土色）
LINE_MIX = 0.72                         # 線の濃さ
LINE_WEAR = 0.40                        # 線のかすれ具合（大きいほど消える）
DASH_PERIOD = TILE * 4                  # 破線の間隔と長さ（px）
DASH_LENGTH = 80
POTHOLE_LIMIT = 0.715                   # くぼみの広さ（小さいほど広い）
GRAVEL_COLOR: Color = (0.50, 0.44, 0.37)        # くぼみの中の砂利

# ---- 赤いバリケード ----
BARRICADE_SIZE = 256
BARRICADE_SEED = 92
BLOCK_W = 32                            # ブロック1個の横幅と高さ（px）。段ごとに半分ずらす
BLOCK_H = 16
BLOCK_TONE_RANGE = 0.06
RED_COLOR: Color = (0.80, 0.20, 0.15)   # ExtraRoadStyle.BARRICADE_TOP_COLOR と同じ色
STRIPE_COLOR: Color = (0.94, 0.62, 0.48)        # ななめの帯（うすい赤だいだい）
STRIPE_WORN_COLOR: Color = (0.86, 0.36, 0.27)   # すり切れた帯
GAP_COLOR: Color = (0.27, 0.08, 0.07)   # ブロックのすき間
BLOCK_CRACK_CHANCE = 0.6                # ブロックにひびが入る割合
BLOCK_CRACK_DARK = 0.45


def mix(a: Color, b: Color, t: float) -> Color:
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t)


def shade(color: Color, factor: float) -> Color:
    return (color[0] * factor, color[1] * factor, color[2] * factor)


def periodic_noise(rng: random.Random, size: int, cells: int) -> list[float]:
    """size×size の、上下左右がつながるなめらかなノイズ（0〜1）を作る。"""
    grid = [[rng.random() for _ in range(cells)] for _ in range(cells)]
    steps = []
    for position in range(size):
        scaled = position * cells / size
        index = int(scaled)
        t = scaled - index
        steps.append((index, (index + 1) % cells, t * t * (3 - 2 * t)))
    result = []
    for top, bottom, ty in steps:
        for left, right, tx in steps:
            upper = grid[top][left] + (grid[top][right] - grid[top][left]) * tx
            lower = grid[bottom][left] + (grid[bottom][right] - grid[bottom][left]) * tx
            result.append(upper + (lower - upper) * ty)
    return result


def broken_cells(rng: random.Random, size: int, cells: int, jitter: float, warp_x: list[float],
                 warp_y: list[float], warp_px: float) -> tuple[list[float], list[int]]:
    """不ぞろいなかたまりに割る。点ごとの [いちばん近い割れ目までの距離（px）] と [かたまりの番号] を返す。"""
    step = size / cells
    points = [[((i + 0.5 + rng.uniform(-jitter, jitter)) * step,
                (j + 0.5 + rng.uniform(-jitter, jitter)) * step) for i in range(cells)] for j in range(cells)]
    distances = []
    numbers = []
    for y in range(size):
        for x in range(size):
            # まっすぐな割れ目にならないよう、調べる場所をノイズで少しゆらす。
            px = x + (warp_x[y * size + x] - 0.5) * warp_px
            py = y + (warp_y[y * size + x] - 0.5) * warp_px
            col = math.floor(px / step)
            row = math.floor(py / step)
            near = []
            for j in range(row - 1, row + 2):
                for i in range(col - 1, col + 2):
                    # 画像のはしをまたいでもつながるよう、反対側の点を画像の外に置いたものとして測る。
                    point = points[j % cells][i % cells]
                    cx = point[0] + (i - i % cells) * step
                    cy = point[1] + (j - j % cells) * step
                    near.append(((cx - px) ** 2 + (cy - py) ** 2, (j % cells) * cells + i % cells, cx, cy))
            near.sort()
            first, second = near[0], near[1]
            gap = math.hypot(first[2] - second[2], first[3] - second[3]) or 1
            distances.append((second[0] - first[0]) / (2 * gap))
            numbers.append(first[1])
    return distances, numbers


def make_road() -> list[Color]:
    rng = random.Random(ROAD_SEED)
    size = ROAD_SIZE
    warp_x = periodic_noise(rng, size, 24)
    warp_y = periodic_noise(rng, size, 24)
    edge, slab = broken_cells(rng, size, SLAB_CELLS, 0.40, warp_x, warp_y, 20)
    fine_edge, _ = broken_cells(rng, size, FINE_CRACK_CELLS, 0.42, warp_x, warp_y, 8)
    big = periodic_noise(rng, size, 7)
    mid = periodic_noise(rng, size, 36)
    fine = periodic_noise(rng, size, 256)
    crack_area = periodic_noise(rng, size, 7)
    hole_big = periodic_noise(rng, size, 9)
    hole_small = periodic_noise(rng, size, 30)
    wear_big = periodic_noise(rng, size, 40)
    wear_small = periodic_noise(rng, size, 150)
    tones = [rng.uniform(-SLAB_TONE_RANGE, SLAB_TONE_RANGE) for _ in range(SLAB_CELLS ** 2)]
    depth = [hole_big[i] * 0.78 + hole_small[i] * 0.22 for i in range(size * size)]
    image = []
    for y in range(size):
        for x in range(size):
            i = y * size + x
            grain = rng.random()
            tone = (0.92 + 0.09 * big[i] + 0.07 * mid[i] + 0.12 * (fine[i] - 0.5) + tones[slab[i]])
            # アスファルトの粒（明るい粒と暗い粒）。
            tone *= 1.13 if grain < 0.035 else 0.88 if grain < 0.075 else 1
            color = ASPHALT_COLOR
            # 画像の上のはしに破線、まん中に実線を1本ずつ。どちらもところどころかすれて消える。
            from_top = min(y, size - y)
            on_line = (from_top <= 3 and x % DASH_PERIOD < DASH_LENGTH) or abs(y - size // 2) <= 2
            if on_line and wear_big[i] * 0.65 + wear_small[i] * 0.35 > LINE_WEAR:
                color = mix(color, LINE_COLOR, LINE_MIX)
            color = shade(color, tone)
            if depth[i] > POTHOLE_LIMIT:
                stone = 0.16 if grain > 0.86 else -0.16 if grain < 0.14 else 0
                color = shade(GRAVEL_COLOR, 0.80 + 0.30 * fine[i] + stone)
                # へこんで見えるよう、左上のふちは影、右下のふちは光が当たった色にする。
                upper = depth[((y - 3) % size) * size + (x - 3) % size]
                lower = depth[((y + 3) % size) * size + (x + 3) % size]
                if upper <= POTHOLE_LIMIT:
                    color = shade(color, 0.62)
                elif lower <= POTHOLE_LIMIT:
                    color = shade(color, 1.12)
            elif depth[i] > POTHOLE_LIMIT - 0.012:
                color = shade(color, 1.16)      # はがれたアスファルトのふち
            elif edge[i] < 1.2:
                color = shade(color, CRACK_DARK)
            elif edge[i] < 2.3:
                color = shade(color, 1.10)
            elif fine_edge[i] < 0.75 and (crack_area[i] > FINE_CRACK_LIMIT or depth[i] > POTHOLE_LIMIT - 0.045):
                color = shade(color, FINE_CRACK_DARK)
            image.append(color)
    return image


def draw_crack(rng: random.Random, image: list[Color], size: int, x: float, y: float, length: int) -> None:
    """(x, y) から、向きを少しずつ変えながら length px のひびを入れる。"""
    angle = rng.uniform(0, math.tau)
    for _ in range(length):
        i = (int(y) % size) * size + int(x) % size
        image[i] = shade(image[i], BLOCK_CRACK_DARK)
        angle += rng.uniform(-0.5, 0.5)
        x += math.cos(angle)
        y += math.sin(angle)


def make_barricade() -> list[Color]:
    rng = random.Random(BARRICADE_SEED)
    size = BARRICADE_SIZE
    fine = periodic_noise(rng, size, 128)
    wear = periodic_noise(rng, size, 40)
    rows = size // BLOCK_H
    cols = size // BLOCK_W
    tones = [[rng.uniform(-BLOCK_TONE_RANGE, BLOCK_TONE_RANGE) for _ in range(cols)] for _ in range(rows)]
    image = []
    for y in range(size):
        for x in range(size):
            i = y * size + x
            row = y // BLOCK_H
            shifted = (x + (BLOCK_W // 2 if row % 2 else 0)) % size
            u = shifted % BLOCK_W
            v = y % BLOCK_H
            color = RED_COLOR
            if 3 <= v <= 12 and (u + v) % 16 < 5:
                color = STRIPE_COLOR if wear[i] > 0.36 else STRIPE_WORN_COLOR
            color = shade(color, 1 + 0.10 * (fine[i] - 0.5) + tones[row][shifted // BLOCK_W])
            if u == 0 or v == 0:
                color = GAP_COLOR
            elif u == 1 or v == 1:
                color = shade(color, 1.16)      # 左ふち・上ふち（光が当たる）
            elif u == BLOCK_W - 1 or v >= BLOCK_H - 2:
                color = shade(color, 0.68)      # 右ふち・下ふち（影）
            image.append(color)
    # ひびはとなりの段にはみ出すことがあるので、全部のブロックを描いてから入れる。
    for row in range(rows):
        for col in range(cols):
            if rng.random() < BLOCK_CRACK_CHANCE:
                x = col * BLOCK_W + rng.randrange(5, 27) + (BLOCK_W // 2 if row % 2 else 0)
                draw_crack(rng, image, size, x, row * BLOCK_H + rng.randrange(3, 13), rng.randrange(6, 13))
    return image


def save(image: list[Color], size: int, name: str) -> None:
    """RGB の PNG にして書く。"""
    def chunk(kind: bytes, data: bytes) -> bytes:
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))

    rows = bytearray()
    for y in range(size):
        rows.append(0)
        for color in image[y * size:(y + 1) * size]:
            rows.extend(max(0, min(255, int(value * 255))) for value in color)
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    path = OUTPUT_DIR / name
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(bytes(rows), 9)) + chunk(b"IEND", b""))
    print(f"作りました: {path}")


def main() -> None:
    save(make_road(), ROAD_SIZE, "floor_road.png")
    save(make_barricade(), BARRICADE_SIZE, "wall_barricade.png")


if __name__ == "__main__":
    main()
