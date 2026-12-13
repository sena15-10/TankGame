"""壁の表面に貼る画像を作るスクリプト。

使い方（TankGame のフォルダで）:
    python3 tools/make_wall_textures.py

次の4枚（どれも 256×256、上下左右につなぎ目なしで並べられる）を assets/textures/ に作る（仕様書 11-4）。
- wall_wood.png    … 木の壁（#）。色をぬった木の積み木。1マスが積み木1個で、ふちに丸みのある明るい面と暗い面があり、
                     ぬりの下に木目が見え、ところどころ角のぬりがはげて木の色が出ている
- wall_brick.png   … 赤い壁（~）。赤いレンガ。1マスに2段（高さ16px）、段ごとに半分ずらして積む。
                     目地を深くし、ひびや欠けを入れて「もろくて壊せる」ように見せる
- wall_frame_h.png … 外周の壁の上と下の列。太い木の枠（濃い紺にぬった板）。木目は横向き
- wall_frame_v.png … 外周の壁の左と右の列。wall_frame_h.png を90度回したもの（木目は縦向き）
- wall_dark.png    … 41〜50面の壁（#）と外周の枠。つやのある黒。マスの区切りの線も、1マスごとの枠も入れない
                     （つながった壁を1つのかたまりに見せ、まわりに WallDarkStyle が光る縁を描くため）。
                     外周の枠は、同じ画像を WallPainter がさらに暗くして貼る
壁の形・高さ・影は今までどおり WallPainter が図形で描き、この画像は「上の面」と「横の面」の表面にだけ使う。
1マスの模様は、マスの区切り（32px ごと）にそろえて作る（WallPainter がマスの位置で切り出すため）。
光は左上から当たる（上・左のふちを明るく、下・右のふちを暗くする）。
必要なもの: Python 3、numpy、Pillow（pip install numpy pillow）
"""
from pathlib import Path

import numpy as np
from PIL import Image

# ---- 調整する数値 ----
SEED = 11
SIZE = 256
TILE = 32
OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "textures"

# 木の壁（積み木）
WOOD_COLOR = (0.36, 0.43, 0.52)     # WallPainter.WOOD_TOP_COLOR と同じ色（ぬりの色）
WOOD_TONE_RANGE = 0.04              # 積み木1個ずつの明るさのばらつき（±）
WOOD_GRAIN = 0.16                   # ぬりの下に見える木目の濃さ
WOOD_FINE_NOISE = 0.05              # ぬりのむら
WOOD_BEVEL = (1.30, 1.14)           # 上ふち・左ふちの 1px目・2px目の明るさ（丸みに光が当たる）
WOOD_BEVEL_DARK = (0.66, 0.84)      # 下ふち・右ふちの 1px目・2px目の暗さ
WOOD_CHIP_COLOR = (0.78, 0.66, 0.50)    # ぬりがはげて出た木の色
WOOD_CHIP_CHANCE = 0.35             # 積み木の角にはげがある割合
# 赤い壁（レンガ）
BRICK_COLOR = (0.78, 0.25, 0.20)    # WallPainter.BRICK_TOP_COLOR と同じ色
BRICK_TONE_RANGE = 0.10             # レンガ1個ずつの明るさのばらつき（±）
BRICK_W = 16                        # レンガ1個の横幅（px）
BRICK_H = 16                        # レンガ1段の高さ（px）
MORTAR_COLOR = (0.36, 0.13, 0.11)   # 目地（レンガのすき間）の色。深く見えるよう、レンガよりずっと暗くする
MORTAR = 2                          # 目地の太さ（px）
BRICK_FINE_NOISE = 0.12             # レンガ表面のざらつき
CRACK_CHANCE = 0.30                 # ひびが入っているレンガの割合
CRACK_DARKNESS = 0.55               # ひびの暗さ
CHIP_CHANCE = 0.25                  # 角が欠けているレンガの割合
# 外周の壁（木の枠）
FRAME_COLOR = (0.22, 0.27, 0.36)    # WallPainter.FRAME_TOP_COLOR と同じ色。中の木の壁より濃い紺
FRAME_GRAIN = 0.20                  # 木目の濃さ（枠は太い1枚板なので、積み木よりはっきり見せる）
FRAME_PLANK_TILES = 4               # 枠の板1枚の長さ（マス）。板の継ぎ目はマスの区切りに重ねる
FRAME_FINE_NOISE = 0.05
# 41〜50面の壁（つやのある黒）
DARK_SEED = 45                      # ほかの画像と別の種にして、ここを変えても今の4枚の模様が変わらないようにする
DARK_COLOR = (0.13, 0.14, 0.18)     # WallDarkStyle.TOP_COLOR と同じ色。少し青みのある黒
DARK_GLOSS = 0.25                   # ななめの映りこみ（つや）の強さ
DARK_GLOSS_WAVES = 2                # 画像1枚の中の映りこみの帯の数（画像の大きさで割り切れる周期にして、つなぎ目を出さない）
DARK_FINE_NOISE = 0.06


def periodic_noise(rng: np.random.Generator, cells: int) -> np.ndarray:
    """SIZE×SIZE の、上下左右がつながるなめらかなノイズ（0〜1）。"""
    grid = rng.random((cells, cells)).astype(np.float32)
    tiled = np.tile(grid, (3, 3))
    step = SIZE // cells
    image = Image.fromarray((tiled * 255).astype(np.uint8)).resize(
        (cells * 3 * step, cells * 3 * step), Image.BICUBIC)
    array = np.asarray(image, np.float32) / 255.0
    return array[cells * step:cells * step * 2, cells * step:cells * step * 2]


def save(array: np.ndarray, name: str) -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    path = OUT_DIR / name
    Image.fromarray((np.clip(array, 0.0, 1.0) * 255).astype(np.uint8)).save(path)
    print(f"作りました: {path}")


def bevel(block: np.ndarray, light: tuple, dark: tuple) -> None:
    """1個のブロックのふちに、丸みのある明るい面（上・左）と暗い面（下・右）を付ける。"""
    block[0, :] *= light[0]
    block[1, 1:] *= light[1]
    block[:, 0] *= light[0]
    block[1:, 1] *= light[1]
    block[-1, :] *= dark[0]
    block[-2, 1:-1] *= dark[1]
    block[:, -1] *= dark[0]
    block[1:-1, -2] *= dark[1]
    # 角を少し暗くして、四角い角を丸く見せる。
    for y, x in ((0, 0), (0, -1), (-1, 0), (-1, -1)):
        block[y, x] *= 0.7


def make_wood(rng: np.random.Generator) -> np.ndarray:
    fine = periodic_noise(rng, 64)
    image = np.zeros((SIZE, SIZE, 3), np.float32)
    base = np.array(WOOD_COLOR, np.float32)
    chip = np.array(WOOD_CHIP_COLOR, np.float32)
    ys, xs = np.mgrid[0:TILE, 0:TILE].astype(np.float32)
    for by in range(0, SIZE, TILE):
        for bx in range(0, SIZE, TILE):
            tone = base * (1.0 + rng.uniform(-WOOD_TONE_RANGE, WOOD_TONE_RANGE))
            # 積み木ごとに木目の向き（横・縦）と波を変え、1個ずつ別の木から切り出したように見せる。
            along = ys if rng.random() < 0.5 else xs
            phase = rng.uniform(0.0, 100.0)
            grain = np.sin(along * rng.uniform(0.7, 1.1) + np.sin((xs + ys) * 0.15 + phase) * 1.8 + phase)
            block = tone * (1.0 - WOOD_GRAIN + WOOD_GRAIN * (0.5 + 0.5 * grain))[..., None]
            bevel(block, WOOD_BEVEL, WOOD_BEVEL_DARK)
            if rng.random() < WOOD_CHIP_CHANCE:
                # 角のぬりが三角にはげて、下の木の色が出ている（よく遊んだおもちゃに見せる）。
                size = int(rng.integers(3, 6))
                corner_x = xs if rng.random() < 0.5 else (TILE - 1) - xs
                corner_y = ys if rng.random() < 0.5 else (TILE - 1) - ys
                block[(corner_x + corner_y) < size] = chip
            image[by:by + TILE, bx:bx + TILE] = block
    image *= (1.0 - WOOD_FINE_NOISE + WOOD_FINE_NOISE * 2.0 * fine)[..., None]
    return image


def make_brick(rng: np.random.Generator) -> np.ndarray:
    fine = periodic_noise(rng, 128)
    image = np.zeros((SIZE, SIZE, 3), np.float32)
    base = np.array(BRICK_COLOR, np.float32)
    mortar = np.array(MORTAR_COLOR, np.float32)
    for row in range(SIZE // BRICK_H):
        shift = (BRICK_W // 2) if row % 2 else 0
        for i in range(SIZE // BRICK_W):
            tone = base * (1.0 + rng.uniform(-BRICK_TONE_RANGE, BRICK_TONE_RANGE))
            brick = np.tile(tone, (BRICK_H, BRICK_W, 1))
            brick[:MORTAR, :] = mortar               # 上の目地
            brick[:, :MORTAR] = mortar               # 左の目地
            brick[MORTAR, MORTAR:] *= 1.18           # 上ふち（光が当たる）
            brick[MORTAR:, MORTAR] *= 1.10           # 左ふち
            brick[-1, MORTAR:] *= 0.72               # 下ふち（影。目地に向かって落ちこむ）
            brick[MORTAR:, -1] *= 0.80               # 右ふち
            if rng.random() < CHIP_CHANCE:
                # 角が欠けて、目地の色がのぞいている。
                cy = MORTAR if rng.random() < 0.5 else BRICK_H - 3
                cx = MORTAR if rng.random() < 0.5 else BRICK_W - 3
                brick[cy:cy + 2, cx:cx + 2] = mortar * 1.1
            if rng.random() < CRACK_CHANCE:
                # ひび: レンガの上か下のふちから、ななめに走る細い線。
                y = float(MORTAR + 1) if rng.random() < 0.5 else float(BRICK_H - 2)
                x = float(rng.integers(MORTAR + 3, BRICK_W - 3))
                step_y = 1.0 if y < BRICK_H / 2 else -1.0
                for _ in range(int(rng.integers(5, 9))):
                    iy, ix = int(y), int(x)
                    if MORTAR <= iy < BRICK_H and MORTAR <= ix < BRICK_W:
                        brick[iy, ix] *= CRACK_DARKNESS
                    y += step_y
                    x += float(rng.choice([-1, 0, 1]))
            y0 = row * BRICK_H
            for dx in range(BRICK_W):
                x = (i * BRICK_W + shift + dx) % SIZE
                image[y0:y0 + BRICK_H, x] = brick[:, dx]
    image *= (1.0 - BRICK_FINE_NOISE + BRICK_FINE_NOISE * 2.0 * fine)[..., None]
    return image


def make_frame(rng: np.random.Generator) -> np.ndarray:
    """外周の枠（横向き）。太い1枚板を、板の長さごとに継いで並べる。"""
    warp = periodic_noise(rng, 8)
    fine = periodic_noise(rng, 64)
    ys, xs = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    # 横向きの木目。x の周期を画像の幅に合わせて、左右がつながるようにする。
    grain = np.sin(ys * 0.55 + warp * 7.0 + np.sin(xs * 2.0 * np.pi / SIZE * 2.0) * 3.0)
    shade = 1.0 - FRAME_GRAIN + FRAME_GRAIN * (0.5 + 0.5 * grain)
    shade *= 1.0 - FRAME_FINE_NOISE + FRAME_FINE_NOISE * 2.0 * fine
    image = np.array(FRAME_COLOR, np.float32) * shade[..., None]
    plank = FRAME_PLANK_TILES * TILE
    for x in range(0, SIZE, plank):
        image[:, x] *= 1.18          # 板の左はし（光が当たる）
        image[:, (x - 1) % SIZE] *= 0.62     # 前の板の右はし（継ぎ目のみぞ）
    return image


def make_dark(rng: np.random.Generator) -> np.ndarray:
    """41〜50面の壁。つなぎ目のない、つやのある黒。"""
    warp = periodic_noise(rng, 4)
    fine = periodic_noise(rng, 64)
    ys, xs = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    # 左上からの光が、ななめにゆるく映りこんで見える帯。4乗して、帯を細く・まわりを暗くする。
    gloss = 0.5 + 0.5 * np.sin((xs - ys) * 2.0 * np.pi / SIZE * DARK_GLOSS_WAVES + warp * 3.0)
    shade = (1.0 - DARK_GLOSS * 0.6 + DARK_GLOSS * gloss ** 4
             + DARK_FINE_NOISE * (fine - 0.5))
    return np.array(DARK_COLOR, np.float32) * shade[..., None]


def main() -> None:
    rng = np.random.default_rng(SEED)
    save(make_wood(rng), "wall_wood.png")
    save(make_brick(rng), "wall_brick.png")
    frame = make_frame(rng)
    save(frame, "wall_frame_h.png")
    save(np.transpose(frame, (1, 0, 2)), "wall_frame_v.png")
    save(make_dark(np.random.default_rng(DARK_SEED)), "wall_dark.png")


if __name__ == "__main__":
    main()
