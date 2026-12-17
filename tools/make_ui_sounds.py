"""メニューとステージメイクの効果音（UI の音）を作るスクリプト。

使い方（TankGame のフォルダで）:
    python3 tools/make_ui_sounds.py
別の場所に作って聞きくらべるとき:
    python3 tools/make_ui_sounds.py 出力先のフォルダ

assets/sfx/ に、次の5つを作る（44.1kHz・16bit・モノラル。ほかの効果音と同じ形式）。
- ui_move.wav    コッ      選ぶ場所が動いた
- ui_decide.wav  ココン↑  決めた・進む（ソ→ド）
- ui_back.wav    コトン↓  もどる・やめる・一時停止（ド→ソ）
- ui_deny.wav    ゴゴッ    押せない・置けない（同じ低い音を2回。ドアをノックしても開かない感じ）
- ui_place.wav   コトッ    積み木を机に置いた（ステージメイクで置く。低く鳴らして「消す」にも使う）
音は全部ここで計算して作る（録音した音や外部の音は使わない）。何度動かしても、同じファイルができる。

音作りの決まり:
- 「小さな積み木をたたいた音」にする。低い音・中くらいの音・高い音の3つを足し、高い音ほど早く消す
  （木は高い音がすぐ消える。長く残すと、金属やガラスに聞こえる）。頭に、当たった瞬間の短いノイズを少しだけまぜる
- 高さはドミソ（ハ長調）の音だけにする。開始・クリア・ミスのジングルとタイトルの曲がハ長調なので、重なってもにごらない
- 上がる＝進む、下がる＝もどる。開始のジングルの頭（ソ→ド）と同じ動きにして、決めたあとにつながって聞こえるようにする
- 跳弾の音（785〜855Hz）と地雷のピッ（2000Hz）の高さを主役にしない。戦闘中の合図とまちがえないため
- 音どうしの大きさの差は、SOUNDS の先頭の数（ピークの dB）で決める。全体の大きさはゲームの側（再生する dB）で決める
必要なもの: Python 3 だけ（numpy が入らない PC でも作れるように、標準の機能だけで書いてある）。
"""
import array
import math
import random
import struct
import sys
import wave
from pathlib import Path

# ---- 調整する数値（共通） ----
OUTPUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "sfx"
RATE = 44100                    # サンプリング周波数（ほかの効果音と同じ）
SEED = 20261                    # 当たった瞬間のノイズの乱数
ATTACK_MS = 1.0                 # 立ち上がり。短いほど硬い「カッ」、長いほどやわらかい「ポッ」
FADE_MS = 8.0                   # 終わりを 0 まで下げる長さ（「プツッ」と切れないように）
SILENCE_DB = -54.0              # いちばん大きい所からここまで小さくなったら、音を終わりにする

# ---- 積み木の音色（1つの音 = 3つの音の高さ Hz。全部ドミソの中から選ぶ） ----
NOTE_E4 = (329.63, 783.99, 1318.51)     # ミ（ソ・ミをそえる）
NOTE_G4 = (392.00, 1046.50, 1567.98)    # ソ（ド・ソをそえる）
NOTE_C5 = (523.25, 1318.51, 2093.00)    # ド（ミ・ドをそえる）
PARTIAL_DB = (0.0, -5.0, -10.0)         # 3つの音の大きさ
PARTIAL_DECAY = 1.0                     # 高い音ほど早く消す強さ（0 = 同じ長さ、1 = 高さに反比例）

# ---- 当たった瞬間のノイズ ----
KNOCK_LOW_HZ = 700.0            # ノイズを残す範囲の下（低い所を残すと、弾の音や地雷の音に近づく）
KNOCK_HIGH_HZ = 5500.0          # ノイズを残す範囲の上（上げると硬く、下げると丸くなる）
KNOCK_MS = 2.5                  # ノイズが 1/e になるまでの時間

# ---- 音ごとの設計 ----
# たたく音の並び: (始まり ms, 音の高さ, 大きさ dB, 1/e になるまでの時間 ms, ノイズの大きさ dB)
# 机のひびき: (高さ Hz, 大きさ dB, 1/e になるまでの時間 ms)。いらない音は None
Hit = tuple[float, tuple[float, float, float], float, float, float]
Thump = tuple[float, float, float] | None
SOUNDS: dict[str, tuple[float, list[Hit], Thump]] = {
    # 名前: (できあがりのピーク dB, [たたく音], 机のひびき)
    "ui_move": (-12.0, [(0.0, NOTE_G4, 0.0, 12.0, -3.0)], None),
    "ui_decide": (-6.0, [(0.0, NOTE_G4, -4.0, 14.0, -2.0), (62.0, NOTE_C5, 0.0, 28.0, -2.0)], None),
    "ui_back": (-7.5, [(0.0, NOTE_C5, -3.0, 13.0, -2.0), (62.0, NOTE_G4, 0.0, 26.0, -3.0)], None),
    "ui_deny": (-6.0, [(0.0, NOTE_E4, 0.0, 9.0, -11.0), (78.0, NOTE_E4, -2.0, 10.0, -11.0)], None),
    "ui_place": (-9.0, [(0.0, NOTE_C5, 0.0, 13.0, 0.0), (30.0, NOTE_C5, -13.0, 8.0, -5.0)], (196.0, -9.0, 13.0)),
}


def gain(db: float) -> float:
    return 10.0 ** (db / 20.0)


def knock_noise(rng: random.Random, count: int) -> list[float]:
    """KNOCK_LOW_HZ〜KNOCK_HIGH_HZ だけを残した、大きさが約 1 のノイズ。"""
    low_step = 1.0 - math.exp(-math.tau * KNOCK_LOW_HZ / RATE)
    high_step = 1.0 - math.exp(-math.tau * KNOCK_HIGH_HZ / RATE)
    low = smooth = smoother = 0.0
    result = []
    for _ in range(count):
        white = rng.uniform(-1.0, 1.0)
        # 上を2回けずり（高い音は耳にささりやすい）、ゆっくりした動き（低い音）を引く。
        smooth += (white - smooth) * high_step
        smoother += (smooth - smoother) * high_step
        low += (smoother - low) * low_step
        result.append(smoother - low)
    top = max(abs(value) for value in result) or 1.0
    return [value / top for value in result]


def attack(index: int) -> float:
    """音の頭を、0 からなめらかに立ち上げる（急に始めると「プツッ」と鳴るため）。"""
    length = ATTACK_MS * RATE / 1000.0
    return 1.0 if index >= length else 0.5 - 0.5 * math.cos(math.pi * index / length)


def add_hit(sound: list[float], rng: random.Random, hit: Hit) -> None:
    """積み木を1回たたいた音を、sound に足す。"""
    start_ms, note, level_db, decay_ms, knock_db = hit
    start = round(start_ms * RATE / 1000.0)
    count = len(sound) - start
    noise = knock_noise(rng, count)
    for index in range(count):
        time_ms = index * 1000.0 / RATE
        value = 0.0
        for frequency, partial_db in zip(note, PARTIAL_DB):
            decay = decay_ms * (note[0] / frequency) ** PARTIAL_DECAY
            value += (gain(partial_db) * math.exp(-time_ms / decay)
                      * math.sin(math.tau * frequency * index / RATE))
        value += gain(knock_db) * math.exp(-time_ms / KNOCK_MS) * noise[index]
        sound[start + index] += gain(level_db) * attack(index) * value


def add_thump(sound: list[float], thump: Thump) -> None:
    """机が小さくひびく低い音を足す（「置いた」と感じられるように）。"""
    if thump is None:
        return
    frequency, level_db, decay_ms = thump
    for index in range(len(sound)):
        time_ms = index * 1000.0 / RATE
        sound[index] += (gain(level_db) * attack(index) * math.exp(-time_ms / decay_ms)
                         * math.sin(math.tau * frequency * index / RATE))


def finish(sound: list[float], level_db: float) -> list[int]:
    """聞こえない終わりを切り、なめらかに 0 で終わらせ、ピークを level_db にそろえる。"""
    top = max(abs(value) for value in sound)
    limit = top * gain(SILENCE_DB)
    last = max(index for index, value in enumerate(sound) if abs(value) > limit)
    fade = round(FADE_MS * RATE / 1000.0)
    sound = sound[:last + 1 + fade]
    for index in range(fade):
        sound[len(sound) - fade + index] *= 0.5 + 0.5 * math.cos(math.pi * (index + 1) / fade)
    top = max(abs(value) for value in sound)
    return [round(value / top * gain(level_db) * 32767.0) for value in sound]


def make_sound(name: str) -> list[int]:
    level_db, hits, thump = SOUNDS[name]
    # 音ごとに乱数を作り直す（1つの音を直しても、ほかの音が変わらないように）。
    rng = random.Random(f"{SEED}-{name}")
    sound = [0.0] * (RATE // 2)
    for hit in hits:
        add_hit(sound, rng, hit)
    add_thump(sound, thump)
    return finish(sound, level_db)


def save(samples: list[int], path: Path) -> None:
    data = array.array("h", samples)
    if sys.byteorder == "big":
        data.byteswap()             # WAV は下の桁から書く決まり
    with wave.open(str(path), "wb") as file:
        file.setnchannels(1)
        file.setsampwidth(struct.calcsize("h"))
        file.setframerate(RATE)
        file.writeframes(data.tobytes())


def main() -> None:
    folder = Path(sys.argv[1]) if len(sys.argv) > 1 else OUTPUT_DIR
    folder.mkdir(parents=True, exist_ok=True)
    for name in SOUNDS:
        samples = make_sound(name)
        path = folder / f"{name}.wav"
        save(samples, path)
        peak = max(abs(value) for value in samples) / 32768.0
        print(f"作りました: {path}（{len(samples) * 1000.0 / RATE:.0f}ms、"
              f"ピーク {20.0 * math.log10(peak):.1f}dB、頭 {samples[0]}・終わり {samples[-1]}）")


if __name__ == "__main__":
    main()
