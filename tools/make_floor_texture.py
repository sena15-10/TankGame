"""床の画像（10面ごとに変わる4つの床）を作るスクリプト。

使い方（TankGame のフォルダで）:
    python3 tools/make_floor_texture.py

assets/textures/ に、次の4枚（どれも 512×512）を作る（仕様書 11-4）。
- floor_wood.png   1〜10面: 木の板のフローリング
- floor_tatami.png 11〜20面: 畳
- floor_cloth.png  21〜30面: 布のテーブルクロス（大きな格子）
- floor_desk.png   31〜40面: 色の濃い木の机
- floor_concrete.png 41〜50面: こげ跡のあるコンクリート（演習場）
どの床も、次の決まりで作る。
- 模様の区切り（板の継ぎ目・畳のへり・格子）は、マス（32px）の区切りに重ねる（マスの目安が分かりにくくならないように）
- 上下左右につなぎ目なしで並べられる（ノイズも周期的にしてある）
- 光は左上から当たる（上ふち・左ふちは明るく、下ふち・右ふちは暗く）
- 壁・赤い壁・穴、敵の12色、弾とまぎれない色にする（色は下の「調整する数値」で変える）
必要なもの: Python 3、numpy、Pillow（pip install numpy pillow）
"""
from pathlib import Path

import numpy as np
from PIL import Image

# ---- 調整する数値（どの床にも共通） ----
SIZE = 512                    # 画像の大きさ（px）。32 の倍数にする
TILE = 32                     # 1マスの大きさ（px）
OUTPUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "textures"

# ---- 1〜10面: 木の板のフローリング ----
# この数値と作り方を変えると、今までの床（1〜10面）の見た目も変わる。
WOOD = {
    "seed": 7,                      # 変えると板の並びと模様が変わる
    "plank_tiles_tall": 1,          # 板の高さ（マス）
    "plank_min_tiles": 2,           # 板の長さの最小（マス）
    "plank_max_tiles": 5,           # 板の長さの最大（マス）
    "base_color": (0.80, 0.69, 0.50),   # 板の基本の色（今の床のベージュより少しあたたかい木の色）
    "plank_tone_range": 0.045,      # 板ごとの明るさのばらつき（±）
    "grain_strength": 0.12,         # 木目の濃さ
    "grain_freq": (0.32, 0.55),     # 木目の細かさ（大きいほど線が細かく並ぶ）
    "knot_chance": 0.22,            # 板に節が入る割合
    "knot_darkness": 0.22,          # 節の濃さ
    "fine_noise": 0.06,             # 細かいざらつき
    "blotch": 0.05,                 # 大きな色むら（日焼けのような明るさの差）
    "edge_light": (1.10, 1.04),     # 板の上ふち 1px目・2px目の明るさ（光が当たる角）
    "edge_dark": (0.70, 0.88),      # 板の下ふち 1px目・2px目の暗さ（継ぎ目のみぞ）
    "side_dark": 0.74,              # 板の右はし（継ぎ目）の暗さ
    "side_light": 1.05,             # 板の左はしの明るさ
    "output": "floor_wood.png",
}

# ---- 31〜40面: 色の濃い木の机 ----
# 1〜10面と同じ作り方で、板を幅広く（2マス）・長く・濃い色にする（「机の天板」に見せる）。
DESK = dict(WOOD, **{
    "seed": 31,
    "plank_tiles_tall": 2,
    "plank_min_tiles": 4,
    "plank_max_tiles": 8,
    "base_color": (0.44, 0.26, 0.24),   # 赤みのある濃い茶色（紫檀のような色）。茶の戦車とは色み、黒の戦車・穴とは明るさで分ける
    "plank_tone_range": 0.04,
    "grain_strength": 0.16,
    "grain_freq": (0.22, 0.38),
    "knot_chance": 0.12,
    "knot_darkness": 0.18,
    "fine_noise": 0.05,
    "blotch": 0.06,
    "edge_light": (1.16, 1.06),
    "edge_dark": (0.66, 0.86),
    "output": "floor_desk.png",
})

# ---- 11〜20面: 畳 ----
TATAMI = {
    "seed": 11,
    "mat_short_tiles": 2,           # 畳1枚の短い辺（マス）
    "mat_long_tiles": 4,            # 畳1枚の長い辺（マス）。短い辺の2倍にする（2枚で正方形になり、向きを交互にして敷く）
    "base_color": (0.74, 0.72, 0.50),   # い草の色（黄みの強いうすい緑）。黄緑・黄の戦車よりずっと色が浅い
    "mat_tone_range": 0.035,        # 畳1枚ごとの明るさのばらつき（±）
    "weave_period": 3.0,            # い草の目の間隔（px）
    "weave_strength": 0.07,         # い草の目の濃さ
    "heri_width": 3,                # へり（長い辺の布）の幅（px）。太いと格子が目立ちすぎる
    "heri_color": (0.34, 0.38, 0.30),   # へりの色（くすんだ深い緑）。穴（ほぼ黒）より明るい
    "fine_noise": 0.05,
    "blotch": 0.04,
    "edge_light": 1.08,             # 畳の上ふち・左ふちの明るさ
    "edge_dark": 0.80,              # 畳の下ふち・右ふち（すき間）の暗さ
    "output": "floor_tatami.png",
}

# ---- 21〜30面: 布のテーブルクロス（大きな格子） ----
CLOTH = {
    "seed": 21,
    "check_tiles": 2,               # 格子の1つの帯の幅（マス）。帯と地が交互に並ぶ
    "base_color": (0.86, 0.62, 0.68),   # 地の色（ばら色がかったうすいピンク）。色みを強めにして、灰・白の戦車と分ける
    "band_color": (0.66, 0.38, 0.48),   # 帯の色（くすんだ赤むらさき）。赤い壁・赤の戦車（朱色）とは色みで分ける
    "band_mix": 0.4,               # 帯の重さ（縦と横の帯が重なる所は、2回分重ねて濃くなる）
    "weave_strength": 0.05,         # 布の織り目の濃さ
    "fine_noise": 0.04,
    "blotch": 0.05,
    "output": "floor_cloth.png",
}

# ---- 41〜50面: こげ跡のあるコンクリート（演習場） ----
# 強い敵と何度も戦ってきた場所に見せる。こげ跡は「穴」とまちがえないよう、うすく、ふちがぼやけた不ぞろいな形にする。
# キャタピラの跡の模様は入れない（白の敵は跡だけが見える敵なので、本物の跡と見分けられなくなるため）。
# 白いペンキの線も入れない（白い弾・白の戦車とまぎれるため）。
CONCRETE = {
    "seed": 41,
    "slab_w_tiles": 4,              # コンクリートの板1枚の横幅（マス）
    "slab_h_tiles": 2,              # コンクリートの板1枚の高さ（マス）。段ごとに半分ずらして並べる
    "base_color": (0.52, 0.45, 0.35),   # 砂ぼこりをかぶった、黄みのある灰色。ふつうの灰色にすると灰の戦車とまぎれるので、
                                        # 色みを黄よりにして分ける。黒い壁・穴・黒の戦車とは明るさで分ける
    "big_noise": 0.12,              # 大きな明るさのむら
    "mid_noise": 0.08,              # 中くらいのむら
    "fine_noise": 0.10,             # 細かいざらつき
    "pit_chance": 0.01,             # 小さな気泡のあと（暗い点）の割合
    "pit_darkness": 0.15,
    "joint_dark": 0.62,             # 目地（板の継ぎ目）の暗さ
    "joint_light": 1.08,            # 目地のすぐ下の明るさ（光が当たる角）
    "scorch_count": 6,              # こげ跡の数
    "scorch_radius": (22.0, 40.0),  # こげ跡の大きさ（px）
    "scorch_strength": 0.45,        # こげ跡のいちばん濃い所の暗さ
    "output": "floor_concrete.png",
}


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


def make_planks(p: dict) -> np.ndarray:
    """横長の木の板を並べた床（フローリング・机）。"""
    rng = np.random.default_rng(p["seed"])
    cols = SIZE // TILE
    rows = SIZE // TILE
    tall = p["plank_tiles_tall"]
    height = tall * TILE
    ys, xs = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    warp = periodic_noise(rng, 16)
    fine = periodic_noise(rng, 128)
    blotch = periodic_noise(rng, 4)
    base = np.array(p["base_color"], np.float32)
    image = np.zeros((SIZE, SIZE, 3), np.float32)

    for row in range(0, rows, tall):
        # 行ごとに書き出しの位置をずらし、継ぎ目が縦にそろわないようにする。
        col = int(rng.integers(0, cols))
        end_col = col + cols
        while col < end_col:
            length = int(rng.integers(p["plank_min_tiles"], p["plank_max_tiles"] + 1))
            length = min(length, end_col - col)
            if end_col - (col + length) == 1:
                length += 1  # 最後に1マスだけの板が残らないようにする
            tone = base * (1.0 + rng.uniform(-p["plank_tone_range"], p["plank_tone_range"]))
            tone *= np.array([1.0, 1.0 + rng.uniform(-0.02, 0.02), 1.0 + rng.uniform(-0.05, 0.05)],
                             np.float32)
            phase = rng.uniform(0.0, 100.0)
            freq = rng.uniform(*p["grain_freq"])
            knot = None
            if rng.random() < p["knot_chance"]:
                knot = (rng.uniform(col * TILE + 8, (col + length) * TILE - 8),
                        rng.uniform(row * TILE + 9, row * TILE + height - 9))
            for c in range(col, col + length):
                x0 = (c % cols) * TILE
                sl = (slice(row * TILE, row * TILE + height), slice(x0, x0 + TILE))
                local_y = ys[sl] - row * TILE
                # 板の中での x（右はしをこえて左へ続く板でも、模様が切れないように通し番号で数える）。
                plank_x = xs[sl] - x0 + c * TILE
                grain = np.sin((local_y + warp[sl] * 6.0 + np.sin(plank_x * 0.02 + phase) * 2.5)
                               * freq * 2.2 + phase)
                strength = p["grain_strength"]
                color = tone * (1.0 - strength + strength * (0.5 + 0.5 * grain))[..., None]
                if knot is not None:
                    dist = np.sqrt(((plank_x - knot[0]) / 1.6) ** 2 + (ys[sl] - knot[1]) ** 2)
                    color *= (1.0 - p["knot_darkness"] * np.exp(-dist ** 2 / 6.0))[..., None]
                color[0, :] *= p["edge_light"][0]
                color[1, :] *= p["edge_light"][1]
                color[-1, :] *= p["edge_dark"][0]
                color[-2, :] *= p["edge_dark"][1]
                if c == col:
                    color[:, 0] *= p["side_light"]
                if c == col + length - 1:
                    color[:, -1] *= p["side_dark"]
                image[sl] = color
            col += length

    image *= (1.0 - p["fine_noise"] + p["fine_noise"] * 2.0 * fine)[..., None]
    image *= (1.0 - p["blotch"] + p["blotch"] * 2.0 * blotch)[..., None]
    return image


def make_tatami(p: dict) -> np.ndarray:
    """畳。2枚で正方形になる畳を、正方形ごとに向きを交互にして敷く（へりがマスの区切りに重なる）。"""
    rng = np.random.default_rng(p["seed"])
    short = p["mat_short_tiles"] * TILE
    long = p["mat_long_tiles"] * TILE
    fine = periodic_noise(rng, 128)
    blotch = periodic_noise(rng, 4)
    straw = periodic_noise(rng, 64)
    base = np.array(p["base_color"], np.float32)
    heri = np.array(p["heri_color"], np.float32)
    image = np.zeros((SIZE, SIZE, 3), np.float32)
    for by in range(0, SIZE, long):
        for bx in range(0, SIZE, long):
            horizontal = ((bx + by) // long) % 2 == 0
            for k in range(2):
                if horizontal:
                    x0, y0, w, h = bx, by + k * short, long, short
                else:
                    x0, y0, w, h = bx + k * short, by, short, long
                tone = base * (1.0 + rng.uniform(-p["mat_tone_range"], p["mat_tone_range"]))
                ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
                # い草の目は、畳の長い辺に沿って並ぶ細い線（目は短い辺の向きに走る）。
                along = xs if horizontal else ys
                weave = np.sin(along * (2.0 * np.pi / p["weave_period"]))
                sl = (slice(y0, y0 + h), slice(x0, x0 + w))
                color = tone * (1.0 + p["weave_strength"] * weave
                                + 0.06 * (straw[sl] - 0.5))[..., None]
                # へりは長い辺だけに付ける（本物の畳と同じ）。
                hw = p["heri_width"]
                if horizontal:
                    color[:hw, :] = heri * (1.0 + 0.05 * np.sin(xs[:hw, :] * 0.8))[..., None]
                    color[-hw:, :] = heri * (1.0 + 0.05 * np.sin(xs[-hw:, :] * 0.8))[..., None]
                    color[hw, :] *= p["edge_light"]
                else:
                    color[:, :hw] = heri * (1.0 + 0.05 * np.sin(ys[:, :hw] * 0.8))[..., None]
                    color[:, -hw:] = heri * (1.0 + 0.05 * np.sin(ys[:, -hw:] * 0.8))[..., None]
                    color[:, hw] *= p["edge_light"]
                # 畳どうしのすき間（下ふち・右ふち）は少し暗く、上ふち・左ふちは少し明るく。
                color[0, :] *= p["edge_light"]
                color[:, 0] *= p["edge_light"]
                color[-1, :] *= p["edge_dark"]
                color[:, -1] *= p["edge_dark"]
                image[sl] = color
    image *= (1.0 - p["fine_noise"] + p["fine_noise"] * 2.0 * fine)[..., None]
    image *= (1.0 - p["blotch"] + p["blotch"] * 2.0 * blotch)[..., None]
    return image


def make_cloth(p: dict) -> np.ndarray:
    """布のテーブルクロス。縦と横の帯が重なる、大きな格子（ギンガムチェックのような柄）。"""
    rng = np.random.default_rng(p["seed"])
    fine = periodic_noise(rng, 128)
    blotch = periodic_noise(rng, 4)
    ys, xs = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    band = p["check_tiles"] * TILE
    in_col = ((xs // band) % 2 == 1).astype(np.float32)
    in_row = ((ys // band) % 2 == 1).astype(np.float32)
    base = np.array(p["base_color"], np.float32)
    band_color = np.array(p["band_color"], np.float32)
    mix = np.clip((in_col + in_row) * p["band_mix"], 0.0, 1.0)[..., None]
    image = base * (1.0 - mix) + band_color * mix
    # 織り目: 縦糸と横糸が1pxずつ交互に上下する細かい市松を、弱く入れる。
    weave = ((xs.astype(np.int32) + ys.astype(np.int32)) % 2).astype(np.float32) - 0.5
    image *= (1.0 + p["weave_strength"] * weave)[..., None]
    image *= (1.0 - p["fine_noise"] + p["fine_noise"] * 2.0 * fine)[..., None]
    image *= (1.0 - p["blotch"] + p["blotch"] * 2.0 * blotch)[..., None]
    return image


def make_concrete(p: dict) -> np.ndarray:
    """コンクリートの板を、段ごとに半分ずらして並べた床。目地はマスの区切りに重ねる。"""
    rng = np.random.default_rng(p["seed"])
    big = periodic_noise(rng, 8)
    mid = periodic_noise(rng, 32)
    fine = periodic_noise(rng, 256)
    base = np.array(p["base_color"], np.float32)
    shade = (1.0 - p["big_noise"] + p["big_noise"] * big
             + p["mid_noise"] * mid + p["fine_noise"] * fine)
    image = base * shade[..., None]
    image[rng.random((SIZE, SIZE)) < p["pit_chance"]] *= 1.0 - p["pit_darkness"]
    slab_w = p["slab_w_tiles"] * TILE
    slab_h = p["slab_h_tiles"] * TILE
    for row, y in enumerate(range(0, SIZE, slab_h)):
        image[y] *= p["joint_dark"]
        image[(y + 1) % SIZE] *= p["joint_light"]
        shift = (row % 2) * (slab_w // 2)
        for x in range(shift, SIZE + shift, slab_w):
            image[y:y + slab_h, x % SIZE] *= p["joint_dark"]
    return image * (1.0 - make_scorch(rng, p))[..., None]


def make_scorch(rng: np.random.Generator, p: dict) -> np.ndarray:
    """こげ跡の濃さ（0〜1）。小さな円をいくつか重ねて形をくずし、画像のはしをまたいでもつながるようにする。"""
    ys, xs = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    mask = np.zeros((SIZE, SIZE), np.float32)
    for _ in range(p["scorch_count"]):
        cy, cx = rng.uniform(0, SIZE, 2)
        radius = rng.uniform(*p["scorch_radius"])
        for _ in range(5):
            oy, ox = rng.uniform(-radius * 0.6, radius * 0.6, 2)
            r = radius * rng.uniform(0.4, 0.8)
            # 上下左右がつながるよう、はしをまたいだ近いほうの距離を使う。
            dy = np.abs(ys - cy - oy) % SIZE
            dx = np.abs(xs - cx - ox) % SIZE
            dy = np.minimum(dy, SIZE - dy)
            dx = np.minimum(dx, SIZE - dx)
            mask = np.maximum(mask, np.clip(1.0 - np.sqrt(dy * dy + dx * dx) / r, 0.0, 1.0))
    # 1.5乗して、まん中だけ濃く、ふちはうすくぼかす。
    return mask ** 1.5 * p["scorch_strength"]


def save(image: np.ndarray, name: str) -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    path = OUTPUT_DIR / name
    Image.fromarray((np.clip(image, 0.0, 1.0) * 255).astype(np.uint8)).save(path)
    print(f"作りました: {path}")


def main() -> None:
    save(make_planks(WOOD), WOOD["output"])
    save(make_tatami(TATAMI), TATAMI["output"])
    save(make_cloth(CLOTH), CLOTH["output"])
    save(make_planks(DESK), DESK["output"])
    save(make_concrete(CONCRETE), CONCRETE["output"])


if __name__ == "__main__":
    main()
