"""床の画像（木の板のフローリング）を作るスクリプト。

使い方（TankGame のフォルダで）:
    python3 tools/make_floor_texture.py

assets/textures/floor_wood.png（512×512）を作る。
- 板の高さは 32px（1マス）、長さは 2〜5マスにして、板の継ぎ目がマスの区切りに必ず重なるようにする
- 上下左右につなぎ目なしで並べられる（右はしの板は左はしへ続き、ノイズも周期的にしてある）
- 光は左上から当たる（板の上ふち・左ふちは明るく、下ふち・右ふちは暗く）
- 色・木目の強さなどは、下の「調整する数値」を変えて作り直す
必要なもの: Python 3、numpy、Pillow（pip install numpy pillow）
"""
from pathlib import Path

import numpy as np
from PIL import Image

# ---- 調整する数値 ----
SEED = 7                      # 変えると板の並びと模様が変わる
SIZE = 512                    # 画像の大きさ（px）。32 の倍数にする
TILE = 32                     # 1マスの大きさ（px）
PLANK_MIN_TILES = 2           # 板の長さの最小（マス）
PLANK_MAX_TILES = 5           # 板の長さの最大（マス）
BASE_COLOR = (0.80, 0.69, 0.50)   # 板の基本の色（今の床のベージュより少しあたたかい木の色）
PLANK_TONE_RANGE = 0.045      # 板ごとの明るさのばらつき（±）
GRAIN_STRENGTH = 0.12         # 木目の濃さ
GRAIN_FREQ = (0.32, 0.55)     # 木目の細かさ（大きいほど線が細かく並ぶ）
KNOT_CHANCE = 0.22            # 板に節が入る割合
KNOT_DARKNESS = 0.22          # 節の濃さ
FINE_NOISE = 0.06             # 細かいざらつき
BLOTCH = 0.05                 # 大きな色むら（日焼けのような明るさの差）
EDGE_LIGHT = (1.10, 1.04)     # 板の上ふち 1px目・2px目の明るさ（光が当たる角）
EDGE_DARK = (0.70, 0.88)      # 板の下ふち 1px目・2px目の暗さ（継ぎ目のみぞ）
SIDE_DARK = 0.74              # 板の右はし（継ぎ目）の暗さ
SIDE_LIGHT = 1.05             # 板の左はしの明るさ
OUTPUT = Path(__file__).resolve().parent.parent / "assets" / "textures" / "floor_wood.png"


def periodic_noise(rng: np.random.Generator, cells: int) -> np.ndarray:
    """SIZE×SIZE の、上下左右がつながるなめらかなノイズ（0〜1）を作る。"""
    grid = rng.random((cells, cells)).astype(np.float32)
    # 3×3 に並べてから拡大し、まん中だけを切り出すと、はしがつながる。
    tiled = np.tile(grid, (3, 3))
    step = SIZE // cells
    image = Image.fromarray((tiled * 255).astype(np.uint8)).resize(
        (cells * 3 * step, cells * 3 * step), Image.BICUBIC)
    array = np.asarray(image, np.float32) / 255.0
    return array[cells * step:cells * step * 2, cells * step:cells * step * 2]


def main() -> None:
    rng = np.random.default_rng(SEED)
    cols = SIZE // TILE
    rows = SIZE // TILE
    ys, xs = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    warp = periodic_noise(rng, 16)
    fine = periodic_noise(rng, 128)
    blotch = periodic_noise(rng, 4)
    base = np.array(BASE_COLOR, np.float32)
    image = np.zeros((SIZE, SIZE, 3), np.float32)

    for row in range(rows):
        # 行ごとに書き出しの位置をずらし、継ぎ目が縦にそろわないようにする。
        col = int(rng.integers(0, cols))
        end_col = col + cols
        while col < end_col:
            length = int(rng.integers(PLANK_MIN_TILES, PLANK_MAX_TILES + 1))
            length = min(length, end_col - col)
            if end_col - (col + length) == 1:
                length += 1  # 最後に1マスだけの板が残らないようにする
            tone = base * (1.0 + rng.uniform(-PLANK_TONE_RANGE, PLANK_TONE_RANGE))
            tone *= np.array([1.0, 1.0 + rng.uniform(-0.02, 0.02), 1.0 + rng.uniform(-0.05, 0.05)],
                             np.float32)
            phase = rng.uniform(0.0, 100.0)
            freq = rng.uniform(*GRAIN_FREQ)
            knot = None
            if rng.random() < KNOT_CHANCE:
                knot = (rng.uniform(col * TILE + 8, (col + length) * TILE - 8),
                        rng.uniform(row * TILE + 9, row * TILE + TILE - 9))
            for c in range(col, col + length):
                x0 = (c % cols) * TILE
                sl = (slice(row * TILE, row * TILE + TILE), slice(x0, x0 + TILE))
                local_y = ys[sl] - row * TILE
                # 板の中での x（右はしをこえて左へ続く板でも、模様が切れないように通し番号で数える）。
                plank_x = xs[sl] - x0 + c * TILE
                grain = np.sin((local_y + warp[sl] * 6.0 + np.sin(plank_x * 0.02 + phase) * 2.5)
                               * freq * 2.2 + phase)
                color = tone * (1.0 - GRAIN_STRENGTH + GRAIN_STRENGTH * (0.5 + 0.5 * grain))[..., None]
                if knot is not None:
                    dist = np.sqrt(((plank_x - knot[0]) / 1.6) ** 2 + (ys[sl] - knot[1]) ** 2)
                    color *= (1.0 - KNOT_DARKNESS * np.exp(-dist ** 2 / 6.0))[..., None]
                color[0, :] *= EDGE_LIGHT[0]
                color[1, :] *= EDGE_LIGHT[1]
                color[-1, :] *= EDGE_DARK[0]
                color[-2, :] *= EDGE_DARK[1]
                if c == col:
                    color[:, 0] *= SIDE_LIGHT
                if c == col + length - 1:
                    color[:, -1] *= SIDE_DARK
                image[sl] = color
            col += length

    image *= (1.0 - FINE_NOISE + FINE_NOISE * 2.0 * fine)[..., None]
    image *= (1.0 - BLOTCH + BLOTCH * 2.0 * blotch)[..., None]
    OUTPUT.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray((np.clip(image, 0.0, 1.0) * 255).astype(np.uint8)).save(OUTPUT)
    print(f"作りました: {OUTPUT}")


if __name__ == "__main__":
    main()
