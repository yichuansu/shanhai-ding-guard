#!/usr/bin/env python3
"""程序合成高品质中国传统古乐器音效（44.1kHz + 物理建模拨弦 + 古寺短混响），输出到 assets/sfx/*.wav。

    uv run --with numpy python tools/synth_sfx.py

音色设计（贴合「古籍刻本 × 青铜重器」气质）：
  - hit     : 清脆竹木短击（克制不刺耳，高频密集命中时清爽有节奏）
  - crit    : 青铜金石脆鸣 + 短玉磬泛音
  - kill    : 沉稳水墨散落气音 + 低竹梆收尾
  - deploy  : 厚重兽皮战鼓闷击 + 青石落座声
  - upgrade : 古琴/编磬五声宫商角上行（带堂韵微混响）
  - capture : 商周双音编钟（轻微双频拍频颤音 + 悠长清韵）
  - leak    : 沉雄大铜锣震荡（非线性金属滚涌感）
  - wave    : 战鼓三叠点兵（轻-轻-重）
  - skill   : 玉磬长鸣 + 金石震波
  - victory : 五声雅乐古筝/编钟上行凯旋和弦
  - defeat  : 深沉古钟低鸣渐远
"""
import pathlib
import wave

import numpy as np

RATE = 44100
OUT = pathlib.Path(__file__).resolve().parent.parent / "assets" / "sfx"
rng = np.random.default_rng(42)


def t(seconds):
    return np.arange(int(RATE * seconds), dtype=np.float64) / RATE


def env(x, attack=0.002, decay=0.1):
    a = np.clip(x / max(attack, 1e-5), 0.0, 1.0)
    return a * np.exp(-x / max(decay, 1e-5))


def lowpass(sig, cutoff_hz):
    """一阶 IIR 低通滤波，去除生硬数字尖刺。"""
    rc = 1.0 / (2.0 * np.pi * cutoff_hz)
    dt = 1.0 / RATE
    alpha = dt / (rc + dt)
    out = np.empty_like(sig)
    acc = 0.0
    for i, v in enumerate(sig):
        acc += alpha * (v - acc)
        out[i] = acc
    return out


def reverb(sig, wet=0.22):
    """轻盈的古殿堂多抽头短混响（Schroeder 梳状抽头），让金石古乐拥有真实空间余韵。"""
    delays_ms = [17, 29, 43, 67, 97, 131]
    gains = [0.45, 0.36, 0.28, 0.22, 0.16, 0.11]
    pad = int(RATE * 0.22)
    dry = np.pad(sig, (0, pad))
    wet_sig = np.zeros_like(dry)
    for d_ms, g in zip(delays_ms, gains):
        d = int(RATE * d_ms / 1000.0)
        wet_sig[d:d + len(sig)] += sig * g
    wet_sig = lowpass(wet_sig, 4200.0)
    return dry * (1.0 - wet) + wet_sig * wet


def bronze_bell(freq, seconds, partials, decay, beat_hz=1.8):
    """青铜编钟/玉磬：非谐泛音叠加 + 古代青铜合瓦形编钟特有的微弱拍频双模震颤。"""
    x = t(seconds)
    sig = np.zeros_like(x)
    for ratio, amp, d in partials:
        f0 = freq * ratio
        f1 = f0 + beat_hz * (0.5 + 0.5 * ratio)
        sig += amp * (0.65 * np.sin(2 * np.pi * f0 * x) + 0.35 * np.sin(2 * np.pi * f1 * x)) * np.exp(-x / (decay * d))
    # 敲击瞬态（木槌击铜的极短软冲击）
    strike = lowpass(rng.standard_normal(len(x)), 2600.0) * env(x, 0.0008, 0.006) * 0.22
    return (sig + strike) * np.clip(x / 0.002, 0.0, 1.0)


def pluck(freq, seconds, brightness=0.996):
    """Karplus-Strong 物理建模古琴/古筝拨弦音色。"""
    n_samples = int(RATE * seconds)
    period = max(2, int(round(RATE / freq)))
    buf = lowpass(rng.standard_normal(period), 3600.0)
    buf -= np.mean(buf)
    out = np.zeros(n_samples, dtype=np.float64)
    for i in range(n_samples):
        idx = i % period
        nxt = (idx + 1) % period
        val = 0.5 * (buf[idx] + buf[nxt]) * brightness
        buf[idx] = val
        out[i] = val
    x = t(seconds)
    return out * np.clip(x / 0.004, 0.0, 1.0) * np.exp(-x / (seconds * 0.55))


def drum_hit(seconds, f_start=155.0, f_end=52.0, pitch_decay=12.0, body_decay=0.11):
    """古战鼓：鼓皮张力瞬态下滑 + 腔体低频共鸣 + 鼓槌轻击。"""
    x = t(seconds)
    f = (f_start - f_end) * np.exp(-x * pitch_decay) + f_end
    body = np.sin(2 * np.pi * np.cumsum(f) / RATE) * env(x, 0.002, body_decay)
    over = 0.28 * np.sin(2 * np.pi * np.cumsum(f * 1.59) / RATE) * env(x, 0.0015, body_decay * 0.45)
    skin = lowpass(rng.standard_normal(len(x)), 950.0) * env(x, 0.001, 0.016) * 0.35
    return body + over + skin


def save(name, sig, gain=0.82):
    # 柔性和弦软限幅，避免削波爆音
    peak = np.max(np.abs(sig)) + 1e-9
    sig = np.tanh((sig / peak) * 1.15) / np.tanh(1.15) * gain
    data = (np.clip(sig, -1.0, 1.0) * 32767).astype(np.int16)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(data.tobytes())


def main():
    OUT.mkdir(parents=True, exist_ok=True)

    # 1. hit：克制清爽的竹木轻击
    x = t(0.065)
    hit = (
        lowpass(rng.standard_normal(len(x)), 2200.0) * env(x, 0.0008, 0.011) * 0.65
        + 0.45 * np.sin(2 * np.pi * 820.0 * x) * env(x, 0.0008, 0.012)
        + 0.25 * np.sin(2 * np.pi * 1340.0 * x) * env(x, 0.0008, 0.008)
    )
    save("hit", hit, 0.52)

    # 2. crit：金石脆响 + 高玉磬泛音
    crit = bronze_bell(1568.0, 0.24, [(1.0, 1.0, 1.0), (2.32, 0.55, 0.55), (3.85, 0.3, 0.35)], 0.065, beat_hz=4.0)
    save("crit", reverb(crit, 0.16), 0.72)

    # 3. kill：轻墨散逸气音 + 低竹梆
    x = t(0.18)
    f = 340.0 * np.exp(-x * 13.0) + 75.0
    kill = (
        np.sin(2 * np.pi * np.cumsum(f) / RATE) * env(x, 0.002, 0.055)
        + lowpass(rng.standard_normal(len(x)), 1400.0) * env(x, 0.004, 0.04) * 0.42
    )
    save("kill", reverb(kill, 0.14), 0.62)

    # 4. deploy：石台沉稳落座 + 低鼓
    dep = drum_hit(0.28, 165.0, 56.0, 14.0, 0.1) + 0.18 * bronze_bell(293.66, 0.28, [(1, 1, 0.6), (2.4, 0.3, 0.3)], 0.08)
    save("deploy", reverb(dep, 0.18), 0.78)

    # 5. upgrade：五声宫商角古筝拨弦 + 清磬
    notes = [523.25, 587.33, 659.25]  # C5 D5 E5
    parts = [pluck(n, 0.48, 0.9965) + 0.35 * bronze_bell(n, 0.48, [(1, 1, 1), (2.0, 0.25, 0.5)], 0.16) for n in notes]
    gap = int(RATE * 0.075)
    sig = np.zeros(gap * 2 + len(parts[0]))
    for i, p in enumerate(parts):
        sig[i * gap:i * gap + len(p)] += p
    save("upgrade", reverb(sig, 0.25), 0.72)

    # 6. capture：商周青铜编钟（收服异兽的仪式高潮）
    cap_main = bronze_bell(392.0, 1.65, [(1.0, 1.0, 1.0), (2.0, 0.35, 0.75), (2.76, 0.48, 0.65), (5.4, 0.2, 0.35)], 0.55, beat_hz=2.2)
    cap_hi = bronze_bell(587.33, 1.25, [(1.0, 0.6, 0.9), (2.0, 0.25, 0.5)], 0.4, beat_hz=2.6)
    cap = cap_main.copy()
    off = int(RATE * 0.11)
    cap[off:off + len(cap_hi)] += cap_hi * 0.65
    save("capture", reverb(cap, 0.30), 0.86)

    # 7. leak：沉雄警世大锣
    x = t(1.35)
    gong = bronze_bell(112.0, 1.35, [(1.0, 1.0, 1.0), (1.46, 0.65, 0.82), (2.08, 0.52, 0.65), (2.63, 0.32, 0.5), (3.34, 0.22, 0.35)], 0.48, beat_hz=3.5)
    shimmer = lowpass(rng.standard_normal(len(x)), 1200.0) * env(x, 0.015, 0.26) * 0.28
    save("leak", reverb(gong + shimmer, 0.26), 0.88)

    # 8. wave：点兵战鼓三叠（轻-轻-重）
    d1 = drum_hit(0.24, 130.0, 52.0, 10.0, 0.09)
    d2 = drum_hit(0.38, 120.0, 44.0, 8.0, 0.16)
    sig = np.zeros(int(RATE * 0.72))
    sig[:len(d1)] += d1 * 0.68
    o1 = int(RATE * 0.15)
    sig[o1:o1 + len(d1)] += d1 * 0.80
    o2 = int(RATE * 0.32)
    sig[o2:o2 + len(d2)] += d2 * 1.05
    save("wave", reverb(sig, 0.22), 0.84)

    # 9. skill：守鼎人玉磬清震
    sk = bronze_bell(784.0, 0.95, [(1.0, 1.0, 1.0), (2.32, 0.45, 0.55), (3.95, 0.25, 0.35)], 0.28, beat_hz=2.8)
    sk += 0.4 * drum_hit(0.95, 140.0, 55.0, 10.0, 0.12)
    save("skill", reverb(sk, 0.28), 0.82)

    # 10. victory：五声雅乐凯旋（G4-A4-C5-D5-G5 古筝+编钟齐鸣）
    notes = [392.0, 440.0, 523.25, 587.33, 783.99]
    parts = [pluck(n, 0.85, 0.997) * 0.75 + bronze_bell(n, 0.85, [(1, 0.7, 1), (2.0, 0.22, 0.5)], 0.32) for n in notes]
    gap = int(RATE * 0.115)
    sig = np.zeros(gap * 4 + len(parts[0]))
    for i, p in enumerate(parts):
        sig[i * gap:i * gap + len(p)] += p
    save("victory", reverb(sig, 0.32), 0.82)

    # 11. defeat：沉暮古钟低鸣
    df = bronze_bell(73.42, 1.9, [(1.0, 1.0, 1.0), (1.5, 0.45, 0.7), (2.28, 0.28, 0.5), (3.1, 0.15, 0.35)], 0.68, beat_hz=1.4)
    save("defeat", reverb(df, 0.32), 0.84)

    print("44.1kHz 古乐器音效已生成到", OUT)


if __name__ == "__main__":
    main()
