<#
.SYNOPSIS
  ゴールド（assets/bgm/bgm_gold_trickster.wav）とピンク（assets/bgm/bgm_pink_ricochet.wav）を
  「聴いた瞬間にボス戦・圧倒的な強敵だと分かる、重く威圧的なBGM」として再生成するスクリプト。

.DESCRIPTION
  - 元のベースBGM: assets/bgm/stage_bgm.wav (44,100Hz / 16bit / mono / 2,016,000 samples / 126 BPM / 24 bars)
    本体ファイルは書き換えず、読み込み後に -4.5 dB 減衰 + 2,200Hz ローパスで一歩後ろに下げて同期共存させる。
  - 重低音ドローン: 55Hz〜82.4Hz (A1〜E2) のサイン波 + デチューン鋸波2本 + LP(180〜280Hz) + 遅いLFO + tanh歪み。
  - ゴールド: 重低音ドローン + 低音チェロ/コントラバス持続音 + 高速トレモロ弦 + 半音下降ロングトーン + 大太鼓/ティンパニ + 低い鐘。
  - ピンク  : 強歪みダーク・リースベース + 警告サイレン風にうねる歪みシンセブラス/ダークリード + 60Hz重いキック + 金属ヘビーヒット。
#>

$ErrorActionPreference = "Stop"

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$rootDir   = Resolve-Path (Join-Path $scriptDir "..")

$basePath    = Join-Path $rootDir "assets\bgm\stage_bgm.wav"
$goldOutPath = Join-Path $rootDir "assets\bgm\bgm_gold_trickster.wav"
$pinkOutPath = Join-Path $rootDir "assets\bgm\bgm_pink_ricochet.wav"

$csharpCode = @"
using System;
using System.IO;

public class BossDespairBgmSynthesizer
{
    public const int SR = 44100;
    public const int TOTAL_SAMPLES = 2016000; // 24 bars * 84000 samples (126 BPM, 4/4)
    public const int BAR_SAMPLES   = 84000;
    public const int BEAT_SAMPLES  = 21000;
    public const int STEP16_SAMPLES = 5250;

    // 元BGMの減衰量とローパス（軽快さを一歩後ろへ下げる）
    public const double BASE_GAIN_DB = -4.5;
    public const double BASE_LP_HZ   = 2200.0;

    static double MidiToFreq(double midi)
    {
        return 440.0 * Math.Pow(2.0, (midi - 69.0) / 12.0);
    }

    static double DbToLin(double db)
    {
        return Math.Pow(10.0, db / 20.0);
    }

    static void AddWrap(double[] buf, int startSample, double[] note, double gain)
    {
        int n = buf.Length;
        int len = note.Length;
        for (int i = 0; i < len; i++)
        {
            int idx = (startSample + i) % n;
            if (idx < 0) idx += n;
            buf[idx] += note[i] * gain;
        }
    }

    class SvfFilter
    {
        double ic1eq = 0.0, ic2eq = 0.0;
        public void Reset() { ic1eq = 0.0; ic2eq = 0.0; }

        public double ProcessLP(double v0, double cutoffHz, double q)
        {
            double fc = Math.Max(25.0, Math.Min(cutoffHz, SR * 0.42));
            double g = Math.Tan(Math.PI * fc / SR);
            double k = 1.0 / Math.Max(0.5, q);
            double a1 = 1.0 / (1.0 + g * (g + k));
            double a2 = g * a1;
            double a3 = g * a2;
            double v3 = v0 - ic2eq;
            double v1 = a1 * ic1eq + a2 * v3;
            double v2 = ic2eq + a2 * ic1eq + a3 * v3;
            ic1eq = 2.0 * v1 - ic1eq;
            ic2eq = 2.0 * v2 - ic2eq;
            return v2;
        }

        public double ProcessBP(double v0, double cutoffHz, double q)
        {
            double fc = Math.Max(25.0, Math.Min(cutoffHz, SR * 0.42));
            double g = Math.Tan(Math.PI * fc / SR);
            double k = 1.0 / Math.Max(0.5, q);
            double a1 = 1.0 / (1.0 + g * (g + k));
            double a2 = g * a1;
            double a3 = g * a2;
            double v3 = v0 - ic2eq;
            double v1 = a1 * ic1eq + a2 * v3;
            double v2 = ic2eq + a2 * ic1eq + a3 * v3;
            ic1eq = 2.0 * v1 - ic1eq;
            ic2eq = 2.0 * v2 - ic2eq;
            return v1;
        }
    }

    static void HighPassInPlace(double[] buf, double cutoffHz)
    {
        double rc = 1.0 / (2.0 * Math.PI * cutoffHz);
        double dt = 1.0 / SR;
        double alpha = rc / (rc + dt);
        double prevIn = buf[buf.Length - 1];
        double prevOut = 0.0;
        for (int pass = 0; pass < 2; pass++)
        {
            for (int i = 0; i < buf.Length; i++)
            {
                double cur = buf[i];
                double y = alpha * (prevOut + cur - prevIn);
                prevIn = cur;
                prevOut = y;
                if (pass == 1) buf[i] = y;
            }
        }
    }

    static double[] MakeMuffledBase(double[] baseWav, double gainDb, double lpHz)
    {
        int n = baseWav.Length;
        double[] outBuf = new double[n];
        double g = DbToLin(gainDb);
        var lp = new SvfFilter();
        for (int pass = 0; pass < 2; pass++)
        {
            for (int i = 0; i < n; i++)
            {
                double y = lp.ProcessLP(baseWav[i], lpHz, 0.707);
                if (pass == 1) outBuf[i] = y * g;
            }
        }
        return outBuf;
    }

    static double[] ApplyBossHallReverb(double[] dry, double wetMix, double lpCutoffHz)
    {
        int n = dry.Length;
        double[] wet = new double[n];
        int[] delays = new int[] { 1427, 2503, 3911, 5717, 7901, 10453, 13417 };
        double[] gains = new double[] { 0.35, 0.29, 0.24, 0.19, 0.15, 0.11, 0.08 };

        for (int t = 0; t < delays.Length; t++)
        {
            int d = delays[t];
            double g = gains[t] * ((t % 2 == 0) ? 1.0 : -1.0);
            for (int i = 0; i < n; i++)
            {
                int idx = (i + d) % n;
                wet[idx] += dry[i] * g;
            }
        }

        var lp = new SvfFilter();
        for (int pass = 0; pass < 2; pass++)
        {
            for (int i = 0; i < n; i++)
            {
                double y = lp.ProcessLP(wet[i], lpCutoffHz, 0.7);
                if (pass == 1) wet[i] = y;
            }
        }

        double[] outBuf = new double[n];
        for (int i = 0; i < n; i++) outBuf[i] = dry[i] + wet[i] * wetMix;
        return outBuf;
    }

    // -------------------------------------------------------------------------
    // 24小節分の重低音ドローン周波数マップ（すべて 55Hz〜82.4Hz = A1〜E2 の範囲に収め、元曲の和音と同期）
    // A1=55.00(33), B1=61.74(35), C2=65.41(36), D2=73.42(38), E2=82.41(40)
    // -------------------------------------------------------------------------
    static readonly int[,] DRONE_MIDI = new int[,] {
        {36, 36}, {36, 36}, {33, 35}, {36, 35}, // A1: C2 | C2 | A1(F)->B1(G) | C2->B1(G)
        {36, 36}, {36, 36}, {33, 35}, {36, 35}, // A2
        {33, 33}, {36, 36}, {38, 38}, {35, 35}, // B : A1(F) | C2 | D2(D7) | B1(G7)
        {36, 36}, {33, 33}, {33, 38}, {35, 35}, // C : C2 | A1(Am) | A1(F)->D2(Dm) | B1(G)
        {36, 36}, {35, 35}, {33, 36}, {38, 35}, // D : C2 | B1(G) | A1(F)->C2 | D2(Dm)->B1(G)
        {36, 36}, {36, 36}, {33, 35}, {36, 35}  // A3
    };

    // 24小節ぶっ通しで途切れず鳴り続ける「ブーーーン」重低音ドローン（Reese / Sub-Bass Drone）
    static double[] GenerateContinuousSubDrone(double detuneFrac, double lpBaseHz, double lpSweepHz, double lfoHz, double drive, double q)
    {
        double[] buf = new double[TOTAL_SAMPLES];
        double phSin = 0.0, phSaw1 = 0.13, phSaw2 = 0.57;
        double curFreq = MidiToFreq(DRONE_MIDI[0, 0]);
        var lp = new SvfFilter();

        // 2周実行してループ境界のフィルタ・位相・ポルタメントを完全に連続にする
        for (int pass = 0; pass < 2; pass++)
        {
            for (int i = 0; i < TOTAL_SAMPLES; i++)
            {
                int bar = i / BAR_SAMPLES;
                int half = (i % BAR_SAMPLES) < (2 * BEAT_SAMPLES) ? 0 : 1;
                double targetFreq = MidiToFreq(DRONE_MIDI[bar, half]);

                // 小節をまたぐときにブツッと切れず、重くうねるように滑らかにピッチ移行（約80ms）
                curFreq += (targetFreq - curFreq) * 0.00035;

                double t = (double)i / SR;
                double lfo = 0.5 + 0.5 * Math.Sin(2.0 * Math.PI * lfoHz * t);

                phSin  += curFreq / SR;
                phSaw1 += (curFreq * (1.0 - detuneFrac)) / SR;
                phSaw2 += (curFreq * (1.0 + detuneFrac)) / SR;
                if (phSin >= 1.0) phSin -= 1.0;
                if (phSaw1 >= 1.0) phSaw1 -= 1.0;
                if (phSaw2 >= 1.0) phSaw2 -= 1.0;

                double sine = Math.Sin(2.0 * Math.PI * phSin);
                double saw1 = 2.0 * phSaw1 - 1.0;
                double saw2 = 2.0 * phSaw2 - 1.0;

                // サイン波（基音）＋デチューン鋸波2本 → LPフィルタ → tanhソフトクリップ
                double raw = sine * 0.65 + (saw1 + saw2) * 0.45;
                double cut = lpBaseHz + lpSweepHz * lfo;
                double filtered = lp.ProcessLP(raw, cut, q);

                // LFOによるわずかな音量うねり＋tanh歪みで「ブゥゥゥーン…」の太い圧力
                double ampMod = 0.86 + 0.14 * lfo;
                double y = Math.Tanh(filtered * drive) * ampMod;

                if (pass == 1) buf[i] = y;
            }
        }
        // ループ境界の位相段差を完全に消す34msクロスフェード（末尾の続きを先頭へ滑らかに繋ぐ）
        int xfade = 1500;
        for (int i = 0; i < xfade; i++)
        {
            double targetFreq = MidiToFreq(DRONE_MIDI[0, 0]);
            curFreq += (targetFreq - curFreq) * 0.00035;
            double t = (double)(TOTAL_SAMPLES + i) / SR;
            double lfo = 0.5 + 0.5 * Math.Sin(2.0 * Math.PI * lfoHz * t);
            phSin  += curFreq / SR;
            phSaw1 += (curFreq * (1.0 - detuneFrac)) / SR;
            phSaw2 += (curFreq * (1.0 + detuneFrac)) / SR;
            if (phSin >= 1.0) phSin -= 1.0;
            if (phSaw1 >= 1.0) phSaw1 -= 1.0;
            if (phSaw2 >= 1.0) phSaw2 -= 1.0;
            double raw = Math.Sin(2.0 * Math.PI * phSin) * 0.65 + ((2.0 * phSaw1 - 1.0) + (2.0 * phSaw2 - 1.0)) * 0.45;
            double filtered = lp.ProcessLP(raw, lpBaseHz + lpSweepHz * lfo, q);
            double tailY = Math.Tanh(filtered * drive) * (0.86 + 0.14 * lfo);
            double w = (double)i / xfade;
            buf[i] = tailY * (1.0 - w) + buf[i] * w;
        }
        return buf;
    }

    // =========================================================================
    // 1. GOLD (bgm_gold_trickster.wav): 壮大で冷徹なボス・弦楽＋重低音
    // =========================================================================

    // 低音チェロ／コントラバス風の太い持続音（65Hz〜150Hz帯）
    static double[] SynthLowCelloDrone(double midi, int durSamples, double velocity, Random rng)
    {
        int rel = (int)(SR * 0.25);
        int total = durSamples + rel;
        double[] outBuf = new double[total];

        double f0 = MidiToFreq(midi);
        double[] det = new double[] { 0.9975, 1.0000, 1.0025 };
        double[] ph  = new double[] { rng.NextDouble(), rng.NextDouble(), rng.NextDouble() };
        var lp = new SvfFilter();
        int att = (int)(SR * 0.12);

        for (int i = 0; i < total; i++)
        {
            double t = (double)i / SR;
            double env = (i < att) ? (0.5 - 0.5 * Math.Cos(Math.PI * i / Math.Max(1, att)))
                       : (i < durSamples ? 1.0 : Math.Exp(-3.5 * (i - durSamples) / Math.Max(1, rel)));

            double vib = 1.0 + 0.0028 * Math.Sin(2.0 * Math.PI * 4.8 * t);
            double sig = 0.0;
            for (int v = 0; v < 3; v++)
            {
                ph[v] += (f0 * det[v] * vib) / SR;
                if (ph[v] >= 1.0) ph[v] -= 1.0;
                sig += 0.78 * (2.0 * ph[v] - 1.0) + 0.22 * (1.0 - 4.0 * Math.Abs(ph[v] - 0.5));
            }
            sig /= 3.0;
            double y = lp.ProcessLP(sig, 360.0, 0.9);
            outBuf[i] = y * env * velocity;
        }
        return outBuf;
    }

    // ホラー／ボス戦用・バイオリンの高速トレモロ持続音（32分音符相当でジリジリ小刻みに震え続ける）
    static double[] SynthTremoloString(double midi, int durSamples, double velocity, Random rng)
    {
        int rel = (int)(SR * 0.22);
        int total = durSamples + rel;
        double[] outBuf = new double[total];

        double f0 = MidiToFreq(midi);
        double[] det = new double[] { 0.9962, 1.0000, 1.0038 };
        double[] ph  = new double[] { rng.NextDouble(), rng.NextDouble(), rng.NextDouble() };

        var body1 = new SvfFilter();
        var body2 = new SvfFilter();
        var lp    = new SvfFilter();
        var bowBp = new SvfFilter();

        int att = (int)(SR * 0.14);
        // 126 BPM の 32分音符 = 16.8 Hz の高速弓往復トレモロ
        double tremHz = 16.8;

        for (int i = 0; i < total; i++)
        {
            double t = (double)i / SR;
            double env;
            if (i < att) env = 0.5 - 0.5 * Math.Cos(Math.PI * i / Math.Max(1, att));
            else if (i < durSamples)
            {
                double u = (double)(i - att) / Math.Max(1, durSamples - att);
                env = 0.85 + 0.15 * Math.Sin(Math.PI * u);
            }
            else env = 0.85 * Math.Exp(-3.8 * (i - durSamples) / Math.Max(1, rel));

            // 弓の高速往復による振幅＋音色のジリジリ揺れ
            double tremWave = 0.5 + 0.5 * Math.Sin(2.0 * Math.PI * tremHz * t);
            double tremAmp = 0.58 + 0.42 * tremWave;

            double sig = 0.0;
            for (int v = 0; v < 3; v++)
            {
                ph[v] += (f0 * det[v]) / SR;
                if (ph[v] >= 1.0) ph[v] -= 1.0;
                sig += 2.0 * ph[v] - 1.0;
            }
            sig /= 3.0;

            // トレモロの弓返しごとの松脂擦弦ノイズ
            double bow = bowBp.ProcessBP(rng.NextDouble() * 2.0 - 1.0, 2600.0, 2.2) * (0.14 + 0.16 * tremWave);
            double cut = 1800.0 + 1400.0 * tremWave;
            double y = lp.ProcessLP(sig, cut, 0.9)
                     + body1.ProcessBP(sig, 460.0, 2.0) * 0.32
                     + body2.ProcessBP(sig, 1150.0, 2.2) * 0.24
                     + bow;

            outBuf[i] = y * tremAmp * env * velocity;
        }
        return outBuf;
    }

    // 半音でじわじわ下がる不気味なバイオリン・ロングトーン
    static double[] SynthDescendingEerieLongTone(double midiStart, double midiEnd, int durSamples, double velocity, Random rng)
    {
        int rel = (int)(SR * 0.30);
        int total = durSamples + rel;
        double[] outBuf = new double[total];

        double[] det = new double[] { 0.9970, 1.0000, 1.0030 };
        double[] ph  = new double[] { rng.NextDouble(), rng.NextDouble(), rng.NextDouble() };
        var lp = new SvfFilter();
        var body = new SvfFilter();
        int att = (int)(SR * 0.22);

        for (int i = 0; i < total; i++)
        {
            double t = (double)i / SR;
            double env;
            if (i < att) env = 0.5 - 0.5 * Math.Cos(Math.PI * i / Math.Max(1, att));
            else if (i < durSamples)
            {
                double u = (double)(i - att) / Math.Max(1, durSamples - att);
                env = 0.78 + 0.22 * Math.Sin(Math.PI * u);
            }
            else env = 0.78 * Math.Exp(-3.5 * (i - durSamples) / Math.Max(1, rel));

            // 後半にかけて半音じわじわ下がるグリッサンド＋不穏な遅いビブラート
            double frac = Math.Min(1.0, (double)i / Math.Max(1, durSamples));
            double glide = frac * frac; // 後半に向かってじわじわ沈む
            double midi = midiStart + (midiEnd - midiStart) * glide;
            double f0 = MidiToFreq(midi);
            double vib = 1.0 + 0.0045 * Math.Sin(2.0 * Math.PI * 5.2 * t) * Math.Min(1.0, t / 0.25);

            double sig = 0.0;
            for (int v = 0; v < 3; v++)
            {
                ph[v] += (f0 * det[v] * vib) / SR;
                if (ph[v] >= 1.0) ph[v] -= 1.0;
                sig += 0.78 * (2.0 * ph[v] - 1.0) + 0.22 * (1.0 - 4.0 * Math.Abs(ph[v] - 0.5));
            }
            sig /= 3.0;
            double y = lp.ProcessLP(sig, 2400.0, 0.85) + body.ProcessBP(sig, 520.0, 2.0) * 0.30;
            outBuf[i] = y * env * velocity;
        }
        return outBuf;
    }

    // 重く深い大太鼓／ティンパニの一撃（45〜75Hz ピーク）
    static double[] SynthGrandBassDrumAndTimpani(double midi, double velocity, Random rng)
    {
        int len = (int)(SR * 1.45);
        double[] outBuf = new double[len];
        double f0 = MidiToFreq(midi); // 例: C2=65.4Hz, G1=49Hz
        double phSub = 0.0, ph2 = 0.0;
        var lp = new SvfFilter();

        for (int i = 0; i < len; i++)
        {
            double t = (double)i / SR;
            double fSub = 44.0 + 48.0 * Math.Exp(-t / 0.055);
            double fTimp = f0 * (1.0 + 0.12 * Math.Exp(-t / 0.035));
            phSub += fSub / SR;
            ph2   += fTimp / SR;
            if (phSub >= 1.0) phSub -= 1.0;
            if (ph2 >= 1.0) ph2 -= 1.0;

            double att = Math.Min(1.0, t / 0.006);
            double envSub  = att * Math.Exp(-t / 0.38);
            double envTimp = att * Math.Exp(-t / 0.30);

            double sub = Math.Sin(2.0 * Math.PI * phSub) * envSub * 0.85;
            double timp = Math.Sin(2.0 * Math.PI * ph2) * envTimp * 0.55;
            double thump = lp.ProcessLP((rng.NextDouble() * 2.0 - 1.0) * Math.Exp(-t / 0.035), 160.0, 0.9) * 0.65;

            outBuf[i] = Math.Tanh((sub + timp + thump) * 1.35) * velocity;
        }
        return outBuf;
    }

    // 低く重厚に響く鐘（ロー・ベル／チャイム: 130〜260Hz中心）
    static double[] SynthLowOminousBell(double midi, double velocity)
    {
        int len = (int)(SR * 2.6);
        double[] outBuf = new double[len];
        double f0 = MidiToFreq(midi); // 例: C3=130.8Hz, G2=98Hz
        // 教会の重い吊り鐘の非整数倍音列（短3度 1.189 を含む暗い鐘）
        double[] ratios = new double[] { 0.5, 1.0, 1.189, 1.5, 2.0, 2.756, 3.82 };
        double[] amps   = new double[] { 0.35, 0.52, 0.34, 0.24, 0.28, 0.16, 0.08 };
        double[] decays = new double[] { 0.85, 1.10, 1.45, 2.10, 2.60, 3.80, 5.20 };

        for (int i = 0; i < len; i++)
        {
            double t = (double)i / SR;
            double att = Math.Min(1.0, t / 0.004);
            double bell = 0.0;
            for (int k = 0; k < ratios.Length; k++)
                bell += amps[k] * Math.Sin(2.0 * Math.PI * f0 * ratios[k] * t) * Math.Exp(-decays[k] * t);
            outBuf[i] = Math.Tanh(bell * 1.15) * att * velocity;
        }
        return outBuf;
    }

    static double[] GenerateGoldBoss(double[] muffledBase)
    {
        double[] lowBuf  = new double[TOTAL_SAMPLES];
        double[] midBuf  = new double[TOTAL_SAMPLES];
        double[] hitBuf  = new double[TOTAL_SAMPLES];
        var rng = new Random(20261223);

        // 1. 重低音層：55〜82Hz の「ブーーーン」ドローン ＋ 低音チェロ／コントラバス持続音（65〜150Hz）
        double[] drone = GenerateContinuousSubDrone(0.006, 185.0, 65.0, 0.70, 1.85, 1.2);
        for (int i = 0; i < TOTAL_SAMPLES; i++) lowBuf[i] += drone[i] * 0.85;

        for (int bar = 0; bar < 24; bar++)
        {
            int start = bar * BAR_SAMPLES;
            int r1 = DRONE_MIDI[bar, 0];
            int r2 = DRONE_MIDI[bar, 1];
            double vel = (bar >= 12 && bar <= 15) ? 0.75 : 0.96;
            // チェロ／コントラバス（1オクターブ上 = 110〜165Hz でドローンと分厚く重なる）
            if (r1 == r2)
                AddWrap(lowBuf, start, SynthLowCelloDrone(r1 + 12, BAR_SAMPLES, vel, rng), 0.55);
            else
            {
                AddWrap(lowBuf, start, SynthLowCelloDrone(r1 + 12, 2 * BEAT_SAMPLES, vel, rng), 0.55);
                AddWrap(lowBuf, start + 2 * BEAT_SAMPLES, SynthLowCelloDrone(r2 + 12, 2 * BEAT_SAMPLES, vel, rng), 0.55);
            }
        }

        // 2. 打撃層：2小節または4小節の頭に、重く深い大太鼓／ティンパニの一撃＋低く響く鐘
        for (int bar = 0; bar < 24; bar += 2)
        {
            int start = bar * BAR_SAMPLES;
            bool isMajor = (bar % 4 == 0);
            int root = DRONE_MIDI[bar, 0];

            // 大太鼓＋ティンパニ
            AddWrap(hitBuf, start, SynthGrandBassDrumAndTimpani(root, isMajor ? 1.05 : 0.78, rng), 0.82);

            // 4小節頭（およびクライマックスの2小節頭）に低く荘厳な鐘（C3=130.8Hz / A2=110Hz / B2=123.5Hz）
            if (isMajor || bar >= 16)
            {
                AddWrap(midBuf, start, SynthLowOminousBell(root + 12, isMajor ? 0.85 : 0.58), 0.65);
            }
        }

        // 3. バイオリン層：ホラー／ボス戦風の高速トレモロ持続音（短2度・増4度の不協和重音）＋半音下降ロングトーン
        //    ※跳ねる細かい刻みや明るいアルペジオは一切入れない！
        for (int bar = 0; bar < 24; bar += 2)
        {
            int start = bar * BAR_SAMPLES;
            int dur2Bar = BAR_SAMPLES * 2;
            bool isQuiet = (bar >= 12 && bar <= 15);
            double vTrem = isQuiet ? 0.62 : (bar >= 16 ? 1.02 : 0.88);

            // トレモロの基準音（元の曲の進行に合わせてルート＋増4度／短2度でジリジリ震える）
            double baseNote = (bar == 8 || bar == 14) ? 65.0 : ((bar == 10 || bar == 18) ? 62.0 : 60.0); // F4 / D4 / C4
            double tritone  = baseNote + 6.0; // 増4度（トライトーン）
            double minor2nd = baseNote + 1.0; // 短2度（半音上）

            // 低め・中域の不穏トレモロ（2小節ぶっ通し）
            AddWrap(midBuf, start, SynthTremoloString(baseNote + 12, dur2Bar, vTrem * 0.78, rng), 0.44);
            AddWrap(midBuf, start, SynthTremoloString(tritone + 12,  dur2Bar, vTrem * 0.62, rng), 0.36);
            if (bar >= 4 && !isQuiet)
            {
                // 半音上の短2度トレモロを重ねて背筋が凍る不協和緊張を作る
                AddWrap(midBuf, start, SynthTremoloString(minor2nd + 12, dur2Bar, vTrem * 0.45, rng), 0.28);
            }
        }

        // 半音でじわじわ下がる不気味なバイオリン・ロングトーン（4小節ごとに悲痛に這い下がる）
        double[,] descLines = new double[,] {
            // { startBar, durBars, midiStart, midiEnd, vel }
            { 0,  2, 79, 78, 0.88 }, // G5 -> F#5 (増4度へ沈む)
            { 2,  2, 78, 77, 0.90 }, // F#5 -> F5
            { 4,  2, 84, 83, 0.94 }, // C6 -> B5
            { 6,  2, 80, 79, 0.94 }, // Ab5 -> G5
            { 8,  2, 81, 80, 0.96 }, // A5 -> Ab5
            { 10, 2, 78, 77, 0.98 }, // F#5 -> F5
            { 12, 2, 76, 75, 0.72 }, // E5 -> Eb5 (静かな間奏で不気味に沈む)
            { 14, 2, 75, 74, 0.78 }, // Eb5 -> D5
            { 16, 2, 85, 84, 1.02 }, // Db6 -> C6 (クライマックス短2度圧迫)
            { 18, 2, 84, 83, 1.04 }, // C6 -> B5
            { 20, 2, 80, 79, 0.96 }, // Ab5 -> G5
            { 22, 2, 78, 77, 0.98 }  // F#5 -> F5
        };
        for (int k = 0; k < descLines.GetLength(0); k++)
        {
            int sBar = (int)descLines[k, 0];
            int dBar = (int)descLines[k, 1];
            AddWrap(midBuf, sBar * BAR_SAMPLES, SynthDescendingEerieLongTone(descLines[k, 2], descLines[k, 3], dBar * BAR_SAMPLES, descLines[k, 4], rng), 0.56);
        }

        HighPassInPlace(lowBuf, 28.0);
        HighPassInPlace(hitBuf, 28.0);
        HighPassInPlace(midBuf, 140.0);
        midBuf = ApplyBossHallReverb(midBuf, 0.36, 2200.0);

        // ボス戦ミックス：重低音ドローン(-17.8dB) + バイオリン＆鐘(-18.8dB) + 大太鼓(-20.5dB) + 後ろへ下げた元BGM
        NormalizeBusRms(lowBuf, -17.8);
        NormalizeBusRms(midBuf, -18.8);
        NormalizeBusRms(hitBuf, -20.5);

        double[] mix = new double[TOTAL_SAMPLES];
        for (int i = 0; i < TOTAL_SAMPLES; i++)
            mix[i] = muffledBase[i] + lowBuf[i] + midBuf[i] + hitBuf[i];

        return FinalizeMaster(mix, -14.8, -1.0);
    }

    // =========================================================================
    // 2. PINK (bgm_pink_ricochet.wav): 危険で圧倒的なボス・重低音シンセ
    // =========================================================================

    // 警告サイレンのように不穏にピッチ＆フィルターがうねる太く歪んだシンセブラス／ダークリード
    static double[] SynthBossDarkSynthBrass(double midiStart, double midiEnd, int durSamples, double velocity, bool sirenMod, Random rng)
    {
        int rel = (int)(SR * 0.25);
        int total = durSamples + rel;
        double[] outBuf = new double[total];

        double ph1 = rng.NextDouble(), ph2 = rng.NextDouble(), ph3 = rng.NextDouble();
        var lp = new SvfFilter();
        int att = (int)(SR * 0.14);

        for (int i = 0; i < total; i++)
        {
            double t = (double)i / SR;
            double env;
            if (i < att) env = 0.5 - 0.5 * Math.Cos(Math.PI * i / Math.Max(1, att));
            else if (i < durSamples)
            {
                double u = (double)(i - att) / Math.Max(1, durSamples - att);
                env = 0.88 + 0.12 * Math.Sin(Math.PI * u);
            }
            else env = 0.88 * Math.Exp(-3.8 * (i - durSamples) / Math.Max(1, rel));

            double frac = Math.Min(1.0, (double)i / Math.Max(1, durSamples));
            double midi = midiStart + (midiEnd - midiStart) * frac;
            double f0 = MidiToFreq(midi);

            // 警告サイレン風の不穏なピッチうねり（遅く重い揺れ）
            double pLfo = sirenMod
                ? (1.0 + 0.018 * Math.Sin(2.0 * Math.PI * 1.4 * t))
                : (1.0 + 0.005 * Math.Sin(2.0 * Math.PI * 3.8 * t));

            ph1 += (f0 * pLfo * 0.991) / SR;
            ph2 += (f0 * pLfo * 1.009) / SR;
            ph3 += (f0 * 0.5 * pLfo) / SR; // 1オクターブ下の太い矩形サブ
            if (ph1 >= 1.0) ph1 -= 1.0;
            if (ph2 >= 1.0) ph2 -= 1.0;
            if (ph3 >= 1.0) ph3 -= 1.0;

            double saw = 0.5 * ((2.0 * ph1 - 1.0) + (2.0 * ph2 - 1.0));
            double sqrSub = (ph3 < 0.35) ? 1.0 : -1.0;
            double raw = saw * 0.65 + sqrSub * 0.45;

            // フィルターが危険に開閉する（420Hz〜1650Hz）
            double fLfo = 0.5 + 0.5 * Math.Sin(2.0 * Math.PI * (sirenMod ? 1.2 : 0.85) * t - Math.PI * 0.5);
            double cut = 420.0 + 1230.0 * (0.40 * frac + 0.60 * fLfo);
            double y = lp.ProcessLP(raw, cut, 2.4);

            // 太い歪み
            outBuf[i] = Math.Tanh(y * 2.1) * 0.78 * env * velocity;
        }
        return outBuf;
    }

    // 60Hz付近にピークを持つ重く沈み込む低音キック
    static double[] SynthHeavyHalfTimeKick(double velocity, Random rng)
    {
        int len = (int)(SR * 0.55);
        double[] outBuf = new double[len];
        double ph = 0.0;
        var lp = new SvfFilter();

        for (int i = 0; i < len; i++)
        {
            double t = (double)i / SR;
            // 135Hz -> 56Hz へ急落し、60Hz付近にズシンとピークを作る
            double f = 55.0 + 80.0 * Math.Exp(-t / 0.028);
            ph += f / SR;
            if (ph >= 1.0) ph -= 1.0;

            double att = Math.Min(1.0, t / 0.003);
            double env = att * Math.Exp(-t / 0.16);
            double sub = Math.Tanh(Math.Sin(2.0 * Math.PI * ph) * 1.65);
            double click = lp.ProcessLP((rng.NextDouble() * 2.0 - 1.0) * Math.Exp(-t / 0.012), 450.0, 1.0) * 0.45;
            outBuf[i] = (sub * 0.88 + click) * env * velocity;
        }
        return outBuf;
    }

    // 金属的な重いインダストリアル・ヒット音（ハーフタイムの3拍目・4小節頭にドンッ！と落とす）
    static double[] SynthHeavyMetallicHit(double baseHz, double velocity, Random rng)
    {
        int len = (int)(SR * 1.10);
        double[] outBuf = new double[len];
        // 不協和な金属共振モード
        double[] ratios = new double[] { 1.0, 1.414, 2.13, 2.89, 3.71, 5.12 };
        double[] amps   = new double[] { 0.40, 0.35, 0.28, 0.22, 0.16, 0.10 };
        double[] decays = new double[] { 2.8, 3.4, 4.5, 6.0, 8.0, 11.0 };
        var bp = new SvfFilter();

        for (int i = 0; i < len; i++)
        {
            double t = (double)i / SR;
            double att = Math.Min(1.0, t / 0.002);
            double metal = 0.0;
            for (int k = 0; k < ratios.Length; k++)
                metal += amps[k] * Math.Sin(2.0 * Math.PI * baseHz * ratios[k] * t) * Math.Exp(-decays[k] * t);

            double clang = bp.ProcessBP((rng.NextDouble() * 2.0 - 1.0) * Math.Exp(-t / 0.09), 950.0, 1.8) * 0.65;
            outBuf[i] = Math.Tanh((metal + clang) * 1.5) * 0.78 * att * velocity;
        }
        return outBuf;
    }

    static double[] GeneratePinkBoss(double[] muffledBase)
    {
        double[] lowBuf  = new double[TOTAL_SAMPLES];
        double[] midBuf  = new double[TOTAL_SAMPLES];
        double[] hitBuf  = new double[TOTAL_SAMPLES];
        var rng = new Random(20261224);

        // 1. 重低音層：歪みとデチューンを強めた「ブーーーン／ギュイーン」ダーク・リースベース（55〜82Hz）
        double[] reese = GenerateContinuousSubDrone(0.0095, 195.0, 95.0, 1.10, 2.60, 1.7);
        for (int i = 0; i < TOTAL_SAMPLES; i++) lowBuf[i] += reese[i] * 0.95;

        // 2. 打撃層：重く沈み込む60Hz低音キック＋金属的な重いヒット音をハーフタイム気味に重ねる
        for (int bar = 0; bar < 24; bar++)
        {
            int start = bar * BAR_SAMPLES;
            bool isQuiet = (bar >= 12 && bar <= 15);
            double vKick = isQuiet ? 0.72 : (bar >= 16 ? 1.08 : 0.96);

            // 1拍目：重い60Hzキック
            AddWrap(hitBuf, start, SynthHeavyHalfTimeKick(vKick, rng), 0.88);

            // 3拍目（ハーフタイムの重い金属ヒット＋サブキック、間奏は2小節に1回）
            if (!isQuiet || (bar % 2 == 1))
            {
                AddWrap(hitBuf, start + 2 * BEAT_SAMPLES, SynthHeavyMetallicHit(185.0, (bar % 4 == 3 ? 1.05 : 0.80) * vKick, rng), 0.72);
            }
            // 4小節ごとの頭にも巨大な金属インパクトを重ねる
            if (bar % 4 == 0)
            {
                AddWrap(hitBuf, start, SynthHeavyMetallicHit(130.8, 0.95, rng), 0.68);
            }
        }

        // 3. シンセ層：軽快なピコピコ音を廃止し、警告サイレン風の不穏うねり歪みシンセブラス／ダークリード
        //    （低〜中音域 C3〜G4、短2度・増4度の重いロングトーン）
        double[,] synthEvents = new double[,] {
            // { startBar, startBeat, durBeats, midiStart, midiEnd, siren(1/0), vel }
            { 0,  0, 8, 48, 49, 0, 0.95 }, // C3 -> Db3 (短2度へじわじわ迫る重ブラス)
            { 2,  0, 4, 54, 54, 1, 0.96 }, // F#3 (増4度・警告サイレンうねり)
            { 3,  0, 4, 55, 54, 0, 0.94 }, // G3 -> F#3

            { 4,  0, 6, 48, 48, 0, 0.98 }, // C3 重圧ロングトーン
            { 5,  2, 6, 54, 55, 1, 1.00 }, // F#3 -> G3 サイレンうねり
            { 7,  0, 4, 59, 58, 1, 0.96 }, // B3 -> Bb3

            { 8,  0, 8, 53, 54, 0, 1.00 }, // F3 -> F#3
            { 10, 0, 8, 60, 59, 1, 1.02 }, // C4 -> B3 (不穏なサイレン下降)

            { 12, 0, 8, 48, 48, 1, 0.76 }, // 間奏：低く唸る警告音
            { 14, 0, 8, 54, 55, 1, 0.86 }, // F#3 -> G3 じわじわ迫る

            { 16, 0, 6, 60, 61, 1, 1.05 }, // クライマックス：C4 -> Db4 短2度サイレン
            { 17, 2, 6, 59, 58, 1, 1.04 }, // B3 -> Bb3
            { 19, 0, 4, 55, 54, 0, 1.06 }, // G3 -> F#3

            { 20, 0, 8, 48, 49, 0, 1.00 }, // C3 -> Db3
            { 22, 0, 8, 54, 55, 1, 1.04 }  // F#3 -> G3
        };

        for (int k = 0; k < synthEvents.GetLength(0); k++)
        {
            int start = (int)synthEvents[k, 0] * BAR_SAMPLES + (int)synthEvents[k, 1] * BEAT_SAMPLES;
            int dur   = (int)synthEvents[k, 2] * BEAT_SAMPLES;
            double m1 = synthEvents[k, 3];
            double m2 = synthEvents[k, 4];
            bool siren = synthEvents[k, 5] > 0.5;
            double vel = synthEvents[k, 6];

            AddWrap(midBuf, start, SynthBossDarkSynthBrass(m1, m2, dur, vel, siren, rng), 0.75);
            // 増4度またはオクターブ上の不穏な重ね（クライマックス・後半をさらに分厚く）
            if (k >= 4)
                AddWrap(midBuf, start, SynthBossDarkSynthBrass(m1 + 12, m2 + 12, dur, vel * 0.45, siren, rng), 0.42);
        }

        HighPassInPlace(lowBuf, 28.0);
        HighPassInPlace(hitBuf, 28.0);
        HighPassInPlace(midBuf, 145.0);
        midBuf = ApplyBossHallReverb(midBuf, 0.28, 1800.0);

        // ボス戦ミックス：強歪みリース重低音(-17.4dB) + 歪みシンセブラス(-18.8dB) + 重い打撃(-19.5dB) + 後ろへ下げた元BGM
        NormalizeBusRms(lowBuf, -17.4);
        NormalizeBusRms(midBuf, -18.8);
        NormalizeBusRms(hitBuf, -19.5);

        double[] mix = new double[TOTAL_SAMPLES];
        for (int i = 0; i < TOTAL_SAMPLES; i++)
            mix[i] = muffledBase[i] + lowBuf[i] + midBuf[i] + hitBuf[i];

        return FinalizeMaster(mix, -14.6, -1.0);
    }

    // =========================================================================
    // WAV I/O & マスタリング（-1.0 dBFS リミット） & 検証
    // =========================================================================
    static double[] ReadWav(string path)
    {
        using (var br = new BinaryReader(File.OpenRead(path)))
        {
            br.ReadBytes(12);
            byte[] data = null;
            while (br.BaseStream.Position < br.BaseStream.Length)
            {
                string id = new string(br.ReadChars(4));
                int size = br.ReadInt32();
                if (id == "data") { data = br.ReadBytes(size); break; }
                else br.ReadBytes(size);
            }
            int n = data.Length / 2;
            double[] res = new double[n];
            for (int i = 0; i < n; i++)
                res[i] = BitConverter.ToInt16(data, i * 2) / 32768.0;
            return res;
        }
    }

    static double CalcRms(double[] x)
    {
        double s = 0.0;
        for (int i = 0; i < x.Length; i++) s += x[i] * x[i];
        return Math.Sqrt(s / x.Length);
    }

    static double CalcPeak(double[] x)
    {
        double p = 0.0;
        for (int i = 0; i < x.Length; i++) { double a = Math.Abs(x[i]); if (a > p) p = a; }
        return p;
    }

    static void NormalizeBusRms(double[] buf, double targetRmsDb)
    {
        double rms = CalcRms(buf);
        double scale = DbToLin(targetRmsDb) / (rms + 1e-12);
        for (int i = 0; i < buf.Length; i++) buf[i] *= scale;
    }

    static double[] FinalizeMaster(double[] buf, double targetRmsDb, double maxPeakDb)
    {
        NormalizeBusRms(buf, targetRmsDb);
        double maxPeakLin = DbToLin(maxPeakDb);
        double thresh = maxPeakLin * 0.72;
        double range = maxPeakLin - thresh;
        for (int i = 0; i < buf.Length; i++)
        {
            double x = buf[i];
            double ax = Math.Abs(x);
            if (ax > thresh)
            {
                double shaped = thresh + range * Math.Tanh((ax - thresh) / range);
                buf[i] = (x >= 0.0) ? shaped : -shaped;
            }
        }
        double pk = CalcPeak(buf);
        if (pk > maxPeakLin)
        {
            double s = maxPeakLin / pk;
            for (int i = 0; i < buf.Length; i++) buf[i] *= s;
        }
        return buf;
    }

    static void WriteWav(string path, double[] samples)
    {
        string dir = Path.GetDirectoryName(path);
        if (!Directory.Exists(dir)) Directory.CreateDirectory(dir);
        int n = samples.Length;
        using (var bw = new BinaryWriter(File.Create(path)))
        {
            bw.Write(new char[] { 'R', 'I', 'F', 'F' });
            bw.Write(36 + n * 2);
            bw.Write(new char[] { 'W', 'A', 'V', 'E' });
            bw.Write(new char[] { 'f', 'm', 't', ' ' });
            bw.Write(16);
            bw.Write((short)1);
            bw.Write((short)1);
            bw.Write(SR);
            bw.Write(SR * 2);
            bw.Write((short)2);
            bw.Write((short)16);
            bw.Write(new char[] { 'd', 'a', 't', 'a' });
            bw.Write(n * 2);

            byte[] raw = new byte[n * 2];
            for (int i = 0; i < n; i++)
            {
                double v = Math.Max(-1.0, Math.Min(1.0, samples[i]));
                int iv = (int)Math.Round(v * 32767.0);
                if (iv > 32767) iv = 32767;
                if (iv < -32768) iv = -32768;
                short s = (short)iv;
                raw[i * 2] = (byte)(s & 0xFF);
                raw[i * 2 + 1] = (byte)((s >> 8) & 0xFF);
            }
            bw.Write(raw);
        }
    }

    static void PrintReport(string label, double[] buf, double[] baseWav)
    {
        double rms = 20 * Math.Log10(CalcRms(buf) + 1e-12);
        double pk  = 20 * Math.Log10(CalcPeak(buf) + 1e-12);

        double dot = 0, bSq = 0, mSq = 0;
        for (int i = 0; i < buf.Length; i++) { dot += buf[i] * baseWav[i]; bSq += baseWav[i] * baseWav[i]; mSq += buf[i] * buf[i]; }
        double corr = dot / (Math.Sqrt(bSq * mSq) + 1e-12);

        var lp = new SvfFilter();
        double lowSq = 0.0, hiSq = 0.0;
        for (int i = 0; i < buf.Length; i++)
        {
            double l = lp.ProcessLP(buf[i], 180.0, 0.707);
            double h = buf[i] - l;
            lowSq += l * l;
            hiSq  += h * h;
        }
        double lowDb = 20 * Math.Log10(Math.Sqrt(lowSq / buf.Length) + 1e-12);
        double hiDb  = 20 * Math.Log10(Math.Sqrt(hiSq / buf.Length) + 1e-12);

        double seam = Math.Abs(buf[buf.Length - 1] - buf[0]);
        int clips = 0;
        for (int i = 0; i < buf.Length; i++) if (Math.Abs(buf[i]) >= 0.999) clips++;

        Console.WriteLine("=== {0} ===", label);
        Console.WriteLine("  RMS={0:F2} dB, Peak={1:F2} dB, Sub/Low(<180Hz)={2:F2} dB, MidHi(>=180Hz)={3:F2} dB", rms, pk, lowDb, hiDb);
        Console.WriteLine("  BaseCorr={0:F3}, Clips={1}, SeamDiff={2:F5}", corr, clips, seam);
    }

    public static void BuildAll(string basePath, string goldOutPath, string pinkOutPath)
    {
        double[] baseWav = ReadWav(basePath);
        if (baseWav.Length != TOTAL_SAMPLES)
            throw new Exception("Unexpected base WAV length: " + baseWav.Length);

        // 元BGMを -4.5 dB 減衰 + 2,200Hz ローパスで一歩後ろへ下げる
        double[] muffledBase = MakeMuffledBase(baseWav, BASE_GAIN_DB, BASE_LP_HZ);

        double[] gold = GenerateGoldBoss(muffledBase);
        WriteWav(goldOutPath, gold);
        PrintReport("GOLD BOSS (bgm_gold_trickster.wav)", gold, baseWav);

        double[] pink = GeneratePinkBoss(muffledBase);
        WriteWav(pinkOutPath, pink);
        PrintReport("PINK BOSS (bgm_pink_ricochet.wav)", pink, baseWav);
    }
}
"@

Add-Type -TypeDefinition $csharpCode
[BossDespairBgmSynthesizer]::BuildAll($basePath, $goldOutPath, $pinkOutPath)
Write-Host "Done."
