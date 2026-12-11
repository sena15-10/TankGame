"""壁の上の面に貼る画像を作るスクリプト。

使い方（TankGame のフォルダで）:
    python3 tools/make_wall_textures.py

次の2枚（どちらも 256×256、上下左右につなぎ目なしで並べられる）を assets/textures/ に作る。
- wall_wood.png  … 木の壁（#）。青みがかった灰色にぬった木の積み木。ぬりの下に木目がうっすら見える
- wall_brick.png … 赤い壁（~）。赤いレンガ。1マスに2段（高さ16px）、段ごとに半分ずらして積む
壁の形・高さ・影は今までどおり WallPainter が図形で描き、この画像は「上の面の表面」にだけ使う。
光は左上から当たる（レンガは1個ずつ、上・左のふちを明るく、下・右のふちを暗くする）。
必要なもの: Python 3、numpy、Pillow（pip install numpy pillow）
"""
from pathlib import Path

import numpy as np
from PIL import Image

# ---- 調整する数値 ----
SEED = 11
SIZE = 256
WOOD_COLOR = (0.36, 0.43, 0.52)     # WallPainter.WOOD_TOP_COLOR と同じ色
WOOD_GRAIN = 0.12                   # ぬりの下に見える木目の濃さ
WOOD_FINE_NOISE = 0.05              # ぬりのむら
BRICK_COLOR = (0.78, 0.25, 0.20)    # WallPainter.BRICK_TOP_COLOR と同じ色
BRICK_TONE_RANGE = 0.08             # レンガ1個ずつの明るさのばらつき（±）
BRICK_W = 16                        # レンガ1個の横幅（px）
BRICK_H = 16                        # レンガ1段の高さ（px）
MORTAR_COLOR = (0.55, 0.20, 0.17)   # 目地（レンガのすき間）の色
MORTAR = 1                          # 目地の太さ（px）
BRICK_FINE_NOISE = 0.10             # レンガ表面のざらつき
OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "textures"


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


def make_wood(rng: np.random.Generator) -> np.ndarray:
    ys, xs = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    warp = periodic_noise(rng, 8)
    fine = periodic_noise(rng, 64)
    # 横向きの木目。x の周期を画像の幅に合わせて、左右がつながるようにする。
    grain = np.sin(ys * 0.9 + warp * 9.0 + np.sin(xs * 2.0 * np.pi / SIZE * 2.0) * 3.0)
    shade = 1.0 - WOOD_GRAIN + WOOD_GRAIN * (0.5 + 0.5 * grain)
    shade *= 1.0 - WOOD_FINE_NOISE + WOOD_FINE_NOISE * 2.0 * fine
    return np.array(WOOD_COLOR, np.float32) * shade[..., None]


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
            brick[MORTAR, MORTAR:] *= 1.12           # 上ふち（光が当たる）
            brick[MORTAR:, MORTAR] *= 1.08           # 左ふち
            brick[-1, MORTAR:] *= 0.80               # 下ふち（影）
            brick[MORTAR:, -1] *= 0.86               # 右ふち
            y0 = row * BRICK_H
            for dx in range(BRICK_W):
                x = (i * BRICK_W + shift + dx) % SIZE
                image[y0:y0 + BRICK_H, x] = brick[:, dx]
    image *= (1.0 - BRICK_FINE_NOISE + BRICK_FINE_NOISE * 2.0 * fine)[..., None]
    return image


def main() -> None:
    rng = np.random.default_rng(SEED)
    save(make_wood(rng), "wall_wood.png")
    save(make_brick(rng), "wall_brick.png")


if __name__ == "__main__":
    main()
