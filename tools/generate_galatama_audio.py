#!/usr/bin/env python3
"""
Deterministic procedural audio synthesizer for Galatama Indonesia Online.
Generates 14 authentic 16-bit PCM WAV sound effects & seamless loops into client/assets/audio/.
"""

import math
import os
import random
import struct
import wave

SAMPLE_RATE = 22050  # Crisp mobile-optimized 22.05 kHz mono PCM (compact VRAM & APK footprint)


def clamp(v: float, lo: float = -1.0, hi: float = 1.0) -> float:
    return lo if v < lo else (hi if v > hi else v)


def write_wav(path: str, samples: list[float]) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    peak = max((abs(s) for s in samples), default=1.0)
    norm = 0.90 / peak if peak > 0.90 else 1.0
    pcm = bytearray()
    for s in samples:
        val = int(clamp(s * norm) * 32767.0)
        pcm.extend(struct.pack("<h", val))
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(bytes(pcm))


def lowpass(samples: list[float], alpha: float) -> list[float]:
    out = [0.0] * len(samples)
    prev = 0.0
    for i, s in enumerate(samples):
        prev = prev + alpha * (s - prev)
        out[i] = prev
    return out


def bandpass(samples: list[float], lp_alpha: float, hp_alpha: float) -> list[float]:
    lp = lowpass(samples, lp_alpha)
    hp_sub = lowpass(lp, hp_alpha)
    return [a - b for a, b in zip(lp, hp_sub)]


def gen_ambience_empang_loop() -> list[float]:
    rng = random.Random(4201)
    dur = 6.0
    n = int(SAMPLE_RATE * dur)
    raw_water = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    water = bandpass(raw_water, 0.09, 0.015)
    churn_raw = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    churn = bandpass(churn_raw, 0.22, 0.06)

    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        # Seamless periodic modulation (integer cycles over 6.0s!)
        lap_env = 0.35 + 0.25 * math.sin(2.0 * math.pi * (t / 3.0)) + 0.15 * math.sin(2.0 * math.pi * (t / 2.0) + 0.8)
        # Distant Kincir Air paddlewheel pulse (4 beats per second = 24 cycles in 6s)
        paddle_env = 0.18 + 0.14 * max(0.0, math.sin(2.0 * math.pi * 4.0 * t))
        # Subtle tropical cricket trill (2 pulses over 6s)
        chirp_gate = max(0.0, math.sin(2.0 * math.pi * (t / 3.0) - 0.6)) ** 6
        trill = math.sin(2.0 * math.pi * 3950.0 * t) * (0.5 + 0.5 * math.sin(2.0 * math.pi * 28.0 * t)) * chirp_gate * 0.045
        out[i] = water[i] * lap_env * 0.36 + churn[i] * paddle_env * 0.18 + trill

    # Crossfade 0.15s ends for zero-click loop
    xf = int(0.15 * SAMPLE_RATE)
    for k in range(xf):
        u = k / xf
        out[k] = out[k] * u + out[n - xf + k] * (1.0 - u)
    return out[: n - xf]


def gen_cast_whoosh() -> list[float]:
    rng = random.Random(4202)
    dur = 0.48
    n = int(SAMPLE_RATE * dur)
    noise = [rng.uniform(-1.0, 1.0) for _ in range(n)]
    filt = bandpass(noise, 0.38, 0.07)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SAMPLE_RATE
        # Fast carbon rod whip peak around 0.11s + spool line peel tail
        whip_env = math.exp(-((t - 0.11) ** 2) / (2.0 * 0.055 ** 2))
        spool_env = math.exp(-max(0.0, t - 0.12) * 6.5) * (1.0 if t > 0.08 else t / 0.08)
        freq = 320.0 + 620.0 * whip_env
        phase += 2.0 * math.pi * freq / SAMPLE_RATE
        spool_zing = math.sin(2.0 * math.pi * (1650.0 - 500.0 * t) * t) * spool_env * 0.12
        out[i] = filt[i] * (whip_env * 0.85 + spool_env * 0.25) + math.sin(phase) * whip_env * 0.22 + spool_zing
    return out


def gen_bobber_splash() -> list[float]:
    rng = random.Random(4203)
    dur = 0.56
    n = int(SAMPLE_RATE * dur)
    noise = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 0.34, 0.05)
    out = [0.0] * n
    # Resonant rising pitch water cavity bubbles (authentic water plop physics!)
    bubbles = [(0.00, 380.0, 760.0, 0.09, 0.55), (0.05, 520.0, 1080.0, 0.07, 0.38), (0.12, 690.0, 1320.0, 0.06, 0.22)]
    for i in range(n):
        t = i / SAMPLE_RATE
        spray_env = math.exp(-t * 9.5) * (1.0 - math.exp(-t * 90.0))
        val = noise[i] * spray_env * 0.65
        for b_start, f0, f1, b_dur, amp in bubbles:
            if b_start <= t <= b_start + b_dur:
                bt = (t - b_start) / b_dur
                f = f0 + (f1 - f0) * (bt ** 1.4)
                b_env = math.sin(math.pi * bt) * math.exp(-bt * 1.8)
                val += math.sin(2.0 * math.pi * f * (t - b_start)) * b_env * amp
        out[i] = val
    return out


def gen_bobber_nibble() -> list[float]:
    dur = 0.30
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        if t < 0.14:
            u = t / 0.14
            f = 420.0 + 360.0 * (u ** 1.5)
            env = math.sin(math.pi * u) * 0.45
            out[i] = math.sin(2.0 * math.pi * f * t) * env
        elif 0.16 <= t < 0.26:
            u = (t - 0.16) / 0.10
            f = 540.0 + 310.0 * u
            env = math.sin(math.pi * u) * 0.26
            out[i] = math.sin(2.0 * math.pi * f * (t - 0.16)) * env
    return out


def gen_bite_alarm_strike() -> list[float]:
    rng = random.Random(4205)
    dur = 0.46
    n = int(SAMPLE_RATE * dur)
    noise = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 0.30, 0.06)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        # Deep bobber-submerge gulp + crisp twin rod-bell alert ("kring-kring!")
        gulp = math.sin(2.0 * math.pi * (520.0 - 260.0 * min(1.0, t / 0.14)) * t) * math.exp(-t * 15.0) * 0.55
        splash = noise[i] * math.exp(-t * 12.0) * 0.40
        bell1 = (math.sin(2.0 * math.pi * 1880.0 * t) + 0.45 * math.sin(2.0 * math.pi * 2810.0 * t)) * math.exp(-t * 20.0) * 0.36
        bell2 = 0.0
        if t >= 0.11:
            t2 = t - 0.11
            bell2 = (math.sin(2.0 * math.pi * 2120.0 * t2) + 0.4 * math.sin(2.0 * math.pi * 3180.0 * t2)) * math.exp(-t2 * 18.0) * 0.40
        out[i] = gulp + splash + bell1 + bell2
    return out


def gen_hook_set_whip() -> list[float]:
    rng = random.Random(4206)
    dur = 0.38
    n = int(SAMPLE_RATE * dur)
    noise = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 0.42, 0.09)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        whip = math.exp(-((t - 0.06) ** 2) / (2.0 * 0.032 ** 2))
        # Taut line twang resonance when hook connects
        twang = 0.0
        if t >= 0.07:
            tt = t - 0.07
            f_tw = 290.0 + 140.0 * math.exp(-tt * 14.0)
            twang = math.sin(2.0 * math.pi * f_tw * tt) * math.exp(-tt * 11.0) * 0.48
        out[i] = noise[i] * whip * 0.80 + twang
    return out


def gen_reel_drag_clicker_loop() -> list[float]:
    """Iconic Galatama metallic spinning-reel drag clicker ('kreeek-tik-tik-tik!'). Seamless 1.0s loop (24 organic clicks)."""
    rng = random.Random(4207)
    dur = 1.0
    n = int(SAMPLE_RATE * dur)
    clicks_per_sec = 24
    samples_per_click = n // clicks_per_sec
    out = [0.0] * n
    for c in range(clicks_per_sec):
        jitter = rng.randint(-12, 12)
        start = (c * samples_per_click + jitter) % n
        accent = (1.0 if (c % 4 == 0) else 0.84) * rng.uniform(0.92, 1.06)
        detune = rng.uniform(0.985, 1.015)
        for k in range(min(samples_per_click, int(0.030 * SAMPLE_RATE))):
            kt = k / SAMPLE_RATE
            env = math.exp(-kt * 150.0) * accent
            transient = rng.uniform(-1.0, 1.0) * math.exp(-kt * 680.0) * 0.28
            click = (
                0.50 * math.sin(2.0 * math.pi * 2580.0 * detune * kt)
                + 0.34 * math.sin(2.0 * math.pi * 4090.0 * detune * kt)
                + 0.24 * math.sin(2.0 * math.pi * 1340.0 * detune * kt)
                + 0.12 * math.sin(2.0 * math.pi * 6120.0 * detune * kt) * math.exp(-kt * 260.0)
                + transient
            )
            idx = (start + k) % n
            out[idx] += click * env * 0.70
    return out


def gen_reel_crank_loop() -> list[float]:
    """Smooth mechanical spinning reel gear & line-roller retrieve loop (1.0s, 10 teeth pulses)."""
    rng = random.Random(4208)
    dur = 1.0
    n = int(SAMPLE_RATE * dur)
    noise = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 0.18, 0.04)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        gear_mod = 0.45 + 0.35 * math.sin(2.0 * math.pi * 10.0 * t)
        soft_tick = max(0.0, math.sin(2.0 * math.pi * 10.0 * t)) ** 8
        tick_tone = math.sin(2.0 * math.pi * 920.0 * t) * soft_tick * 0.18
        whir = math.sin(2.0 * math.pi * 185.0 * t) * 0.08
        out[i] = noise[i] * gear_mod * 0.28 + tick_tone + whir
    return out


def gen_fish_thrash_splash() -> list[float]:
    rng = random.Random(4209)
    dur = 0.68
    n = int(SAMPLE_RATE * dur)
    noise = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 0.26, 0.03)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        # Two heavy catfish tail-slaps churning pond surface
        slap1 = math.exp(-((t - 0.08) ** 2) / (2.0 * 0.055 ** 2))
        slap2 = math.exp(-((t - 0.31) ** 2) / (2.0 * 0.075 ** 2)) * 0.85
        thump = math.sin(2.0 * math.pi * 115.0 * t) * (slap1 + slap2) * 0.35
        bubble = math.sin(2.0 * math.pi * (460.0 + 220.0 * math.sin(t * 28.0)) * t) * (slap1 + slap2) * 0.20
        out[i] = noise[i] * (slap1 + slap2) * 0.80 + thump + bubble
    return out


def gen_net_scoop_land() -> list[float]:
    rng = random.Random(4210)
    dur = 0.72
    n = int(SAMPLE_RATE * dur)
    noise = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 0.22, 0.025)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        sweep = math.sin(math.pi * min(1.0, t / 0.42)) * (1.0 if t < 0.42 else math.exp(-(t - 0.42) * 10.0))
        thud = 0.0
        if t >= 0.28:
            tt = t - 0.28
            thud = math.sin(2.0 * math.pi * (145.0 * math.exp(-tt * 8.0) + 55.0) * tt) * math.exp(-tt * 9.0) * 0.55
        out[i] = noise[i] * sweep * 0.58 + thud
    return out


def gen_weigh_valid_fanfare() -> list[float]:
    """Warm Nusantara bronze/gamelan-inspired major pentatonic chime triad (C5 -> E5 -> G5 -> C6)."""
    dur = 1.15
    n = int(SAMPLE_RATE * dur)
    notes = [(0.00, 523.25, 0.45), (0.13, 659.25, 0.48), (0.26, 783.99, 0.52), (0.40, 1046.50, 0.72)]
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        val = 0.0
        for n_start, freq, amp in notes:
            if t >= n_start:
                nt = t - n_start
                env = (1.0 - math.exp(-nt * 180.0)) * math.exp(-nt * 4.2)
                # Bronze metallophone harmonics (1x + 2.0x + 2.76x bell overtone)
                tone = (
                    0.68 * math.sin(2.0 * math.pi * freq * nt)
                    + 0.22 * math.sin(2.0 * math.pi * (freq * 2.0) * nt) * math.exp(-nt * 7.0)
                    + 0.12 * math.sin(2.0 * math.pi * (freq * 2.76) * nt) * math.exp(-nt * 11.0)
                )
                val += tone * env * amp
        out[i] = val * 0.65
    return out


def gen_weigh_foul_buzzer() -> list[float]:
    """Low muted referee rejection two-tone ('tet-toot') for foul-hook or pond rule violation."""
    dur = 0.62
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        val = 0.0
        if 0.0 <= t < 0.20:
            env = math.sin(math.pi * (t / 0.20)) ** 0.4
            f = 246.94
            val = (0.65 * math.sin(2.0 * math.pi * f * t) + 0.30 * math.sin(2.0 * math.pi * f * 2.0 * t)) * env * 0.50
        elif 0.24 <= t < 0.58:
            tt = t - 0.24
            env = (1.0 - math.exp(-tt * 90.0)) * math.exp(-tt * 5.5)
            f = 185.00
            val = (0.65 * math.sin(2.0 * math.pi * f * tt) + 0.32 * math.sin(2.0 * math.pi * f * 2.0 * tt)) * env * 0.55
        out[i] = val
    return out


def gen_bait_knead_mix() -> list[float]:
    rng = random.Random(4213)
    dur = 0.58
    n = int(SAMPLE_RATE * dur)
    noise = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 0.20, 0.04)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        sq1 = math.exp(-((t - 0.12) ** 2) / (2.0 * 0.055 ** 2))
        sq2 = math.exp(-((t - 0.38) ** 2) / (2.0 * 0.060 ** 2))
        squelch = math.sin(2.0 * math.pi * (280.0 + 160.0 * sq1 + 140.0 * sq2) * t) * (sq1 + sq2) * 0.24
        out[i] = noise[i] * (sq1 + sq2) * 0.65 + squelch
    return out


def gen_ui_tap() -> list[float]:
    dur = 0.075
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        env = math.exp(-t * 85.0)
        out[i] = (0.7 * math.sin(2.0 * math.pi * 1180.0 * t) + 0.3 * math.sin(2.0 * math.pi * 2360.0 * t)) * env * 0.45
    return out


def gen_toa_panitia_chime() -> list[float]:
    """Authentic Indonesian Empang TOA Megaphone PA Horn 3-note announcement chime + mic click."""
    rng = random.Random(4215)
    dur = 1.28
    n = int(SAMPLE_RATE * dur)
    notes = [(0.04, 392.00, 0.55), (0.26, 493.88, 0.58), (0.48, 587.33, 0.72)]
    raw = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        # Initial PA microphone switch click
        val = (rng.uniform(-0.35, 0.35) * math.exp(-t * 140.0)) if t < 0.03 else 0.0
        for ns, freq, amp in notes:
            if t >= ns:
                nt = t - ns
                env = (1.0 - math.exp(-nt * 130.0)) * math.exp(-nt * 4.4)
                horn_wave = (
                    0.50 * math.sin(2.0 * math.pi * freq * nt)
                    + 0.34 * math.sin(2.0 * math.pi * (freq * 2.0) * nt)
                    + 0.18 * math.sin(2.0 * math.pi * (freq * 3.0) * nt)
                )
                # Mild megaphone horn saturation
                val += math.tanh(horn_wave * 1.45) * env * amp
        raw[i] = val
    # Bandpass through TOA horn frequency response + 115ms slapback echo across pond!
    horn = bandpass(raw, 0.42, 0.045)
    delay_s = int(0.115 * SAMPLE_RATE)
    out = [0.0] * n
    for i in range(n):
        echo = horn[i - delay_s] * 0.32 if i >= delay_s else 0.0
        out[i] = (horn[i] + echo) * 0.78
    return out


def gen_glosor_bell() -> list[float]:
    """Crisp metallic twin clip-bell ('klonceng joran glosor: kring-kring-kring!') for bottom-rig strikes."""
    dur = 0.54
    n = int(SAMPLE_RATE * dur)
    hits = [0.00, 0.085, 0.175, 0.280]
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        val = 0.0
        for hi, hs in enumerate(hits):
            if t >= hs:
                ht = t - hs
                env = math.exp(-ht * 24.0) * (1.0 - 0.14 * hi)
                # Twin brass/steel rod bell inharmonic partials
                val += (
                    0.52 * math.sin(2.0 * math.pi * 2480.0 * ht)
                    + 0.36 * math.sin(2.0 * math.pi * 3790.0 * ht)
                    + 0.22 * math.sin(2.0 * math.pi * 5120.0 * ht)
                ) * env
        out[i] = val * 0.62
    return out


def gen_ambience_night_empang_loop() -> list[float]:
    """Seamless 6.0s Night Galatama ambience: tropical jangkrik chorus, distant empang frogs & aerator water."""
    rng = random.Random(4217)
    dur = 6.0
    n = int(SAMPLE_RATE * dur)
    water = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 0.08, 0.015)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        lap = 0.28 + 0.18 * math.sin(2.0 * math.pi * (t / 3.0))
        # Dual nocturnal cricket chorus (4.2 kHz & 4.75 kHz rhythmic pulses)
        g1 = max(0.0, math.sin(2.0 * math.pi * 2.0 * t)) ** 4
        g2 = max(0.0, math.sin(2.0 * math.pi * 1.5 * t + 1.1)) ** 5
        cricket1 = math.sin(2.0 * math.pi * 4220.0 * t) * (0.5 + 0.5 * math.sin(2.0 * math.pi * 34.0 * t)) * g1 * 0.085
        cricket2 = math.sin(2.0 * math.pi * 4760.0 * t) * (0.5 + 0.5 * math.sin(2.0 * math.pi * 29.0 * t)) * g2 * 0.065
        # Distant pond frog croak ("kung-kung") around t=1.4s and t=4.4s
        frog = 0.0
        for fs in (1.40, 1.62, 4.40):
            if fs <= t <= fs + 0.16:
                ft = (t - fs) / 0.16
                f_env = math.sin(math.pi * ft)
                f_mod = 0.55 + 0.45 * math.sin(2.0 * math.pi * 48.0 * (t - fs))
                frog += (0.65 * math.sin(2.0 * math.pi * 215.0 * (t - fs)) + 0.35 * math.sin(2.0 * math.pi * 430.0 * (t - fs))) * f_env * f_mod * 0.12
        out[i] = water[i] * lap * 0.28 + cricket1 + cricket2 + frog
    xf = int(0.15 * SAMPLE_RATE)
    for k in range(xf):
        u = k / xf
        out[k] = out[k] * u + out[n - xf + k] * (1.0 - u)
    return out[: n - xf]


def gen_lapak_draw_drum() -> list[float]:
    """Bamboo lottery tube rattle + referee whistle ding for Kocok Undian Lapak."""
    dur = 0.66
    n = int(SAMPLE_RATE * dur)
    rattles = [0.02, 0.09, 0.16, 0.23, 0.31]
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        val = 0.0
        for ri, rs in enumerate(rattles):
            if t >= rs:
                rt = t - rs
                env = math.exp(-rt * 48.0)
                f = 620.0 + ri * 55.0
                val += (0.65 * math.sin(2.0 * math.pi * f * rt) + 0.35 * math.sin(2.0 * math.pi * (f * 1.58) * rt)) * env * 0.45
        if t >= 0.38:
            wt = t - 0.38
            w_env = (1.0 - math.exp(-wt * 120.0)) * math.exp(-wt * 8.5)
            val += (0.7 * math.sin(2.0 * math.pi * 1318.5 * wt) + 0.3 * math.sin(2.0 * math.pi * 2637.0 * wt)) * w_env * 0.55
        out[i] = val
    return out


def gen_line_tension_whine_loop() -> list[float]:
    """Taut monofilament/PE braid line humming & cutting pond water under heavy fish tension (1.2s loop)."""
    rng = random.Random(4219)
    dur = 1.2
    n = int(SAMPLE_RATE * dur)
    hiss = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 0.52, 0.16)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        # Singing taut fishing line harmonics (640 Hz + 1280 Hz + 1920 Hz + subtle water-cut flutter)
        flutter = 0.78 + 0.22 * math.sin(2.0 * math.pi * (t * 5.0 / 1.2))
        sing = (
            0.50 * math.sin(2.0 * math.pi * 640.0 * t)
            + 0.30 * math.sin(2.0 * math.pi * 1280.0 * t)
            + 0.16 * math.sin(2.0 * math.pi * 1920.0 * t)
        ) * flutter
        out[i] = sing * 0.42 + hiss[i] * 0.28 * flutter
    xf = int(0.08 * SAMPLE_RATE)
    for k in range(xf):
        u = k / xf
        out[k] = out[k] * u + out[n - xf + k] * (1.0 - u)
    return out[: n - xf]


def gen_ambience_rain_empang_loop() -> list[float]:
    """Seamless 6.0s Indonesian tropical rain pattering on corrugated shelter roof & pond surface."""
    rng = random.Random(4220)
    dur = 6.0
    n = int(SAMPLE_RATE * dur)
    rain_bed = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 0.44, 0.08)
    roof_tin = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 0.65, 0.24)
    out = [0.0] * n
    # Sprinkle discrete water droplet plinks across the 6s bed
    drops = [(rng.uniform(0.05, 5.85), rng.uniform(750.0, 1650.0), rng.uniform(0.05, 0.13)) for _ in range(42)]
    for i in range(n):
        t = i / SAMPLE_RATE
        swell = 0.78 + 0.22 * math.sin(2.0 * math.pi * (t / 6.0))
        out[i] = rain_bed[i] * 0.36 * swell + roof_tin[i] * 0.14 * swell
    for d_start, d_freq, d_amp in drops:
        s0 = int(d_start * SAMPLE_RATE)
        d_len = int(0.028 * SAMPLE_RATE)
        for k in range(d_len):
            idx = s0 + k
            if idx < n:
                kt = k / SAMPLE_RATE
                out[idx] += math.sin(2.0 * math.pi * (d_freq + kt * 1800.0) * kt) * math.exp(-kt * 130.0) * d_amp
    xf = int(0.18 * SAMPLE_RATE)
    for k in range(xf):
        u = k / xf
        out[k] = out[k] * u + out[n - xf + k] * (1.0 - u)
    return out[: n - xf]


def gen_rod_pump_flex() -> list[float]:
    """Taut carbon rod blank upward pump swoosh & subtle fiber flex creak when lifting a heavy Babon."""
    rng = random.Random(4221)
    dur = 0.44
    n = int(SAMPLE_RATE * dur)
    air = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 0.28, 0.05)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        sw_env = math.sin(math.pi * min(1.0, t / 0.36)) ** 1.4
        creak = math.sin(2.0 * math.pi * (165.0 + 75.0 * t) * t) * math.exp(-t * 6.5) * 0.32
        line_cut = math.sin(2.0 * math.pi * (780.0 + 260.0 * sw_env) * t) * sw_env * 0.14
        out[i] = air[i] * sw_env * 0.58 + creak + line_cut
    return out


def gen_rod_snap_crack() -> list[float]:
    """Sharp fiberglass/carbon fishing rod blank snap ('KRAK!') followed by whipping line recoil."""
    dur = 0.62
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    rng = random.Random(7701)
    for i in range(n):
        t = i / SAMPLE_RATE
        # Initial dry carbon/wood splinter crack (0..0.09s)
        crack1 = math.exp(-t * 48.0) * (rng.uniform(-1.0, 1.0) * 0.95 + math.sin(2.0 * math.pi * 620.0 * t) * 0.55)
        # Secondary splinter fracture transient at 0.045s
        crack2 = 0.0
        if t >= 0.042:
            dt2 = t - 0.042
            crack2 = math.exp(-dt2 * 56.0) * (rng.uniform(-1.0, 1.0) * 0.85 + math.sin(2.0 * math.pi * 980.0 * dt2) * 0.45)
        # Low hollow blank thud + line whip zing (0.06..0.55s)
        thud = math.exp(-t * 14.0) * math.sin(2.0 * math.pi * (175.0 - 90.0 * t) * t) * 0.48
        whip = 0.0
        if t >= 0.07:
            dt3 = t - 0.07
            whip = math.exp(-dt3 * 9.5) * math.sin(2.0 * math.pi * (1450.0 - 950.0 * dt3) * dt3) * 0.28
        out[i] = max(-0.98, min(0.98, (crack1 + crack2 + thud + whip) * 0.92))
    return out


def gen_lobby_bgm_nusantara() -> list[float]:
    """Warm, calm acoustic Nusantara pentatonic lobby loop (kecapi pluck + soft bamboo suling + gentle gong pad, 12.0s seamless)."""
    dur = 12.0
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    # Pentatonic C-D-E-G-A (Slendro-inspired warm Nusantara scale)
    kecapi_notes = [
        (0.0, 261.63, 0.28), (0.5, 329.63, 0.24), (1.0, 392.00, 0.26), (1.5, 440.00, 0.24),
        (2.0, 523.25, 0.28), (2.5, 440.00, 0.22), (3.0, 392.00, 0.26), (3.5, 329.63, 0.22),
        (4.0, 293.66, 0.28), (4.5, 392.00, 0.24), (5.0, 440.00, 0.26), (5.5, 523.25, 0.24),
        (6.0, 587.33, 0.28), (6.5, 523.25, 0.22), (7.0, 440.00, 0.25), (7.5, 392.00, 0.22),
        (8.0, 329.63, 0.28), (8.5, 392.00, 0.24), (9.0, 523.25, 0.26), (9.5, 440.00, 0.23),
        (10.0, 392.00, 0.26), (10.5, 329.63, 0.24), (11.0, 293.66, 0.25), (11.5, 261.63, 0.24),
    ]
    suling_phrases = [
        (0.4, 1.8, 523.25), (2.2, 1.5, 587.33), (4.2, 1.9, 659.25),
        (6.4, 1.6, 587.33), (8.3, 1.8, 523.25), (10.2, 1.4, 392.00),
    ]
    bass_hits = [(0.0, 130.81), (3.0, 146.83), (6.0, 164.81), (9.0, 130.81)]

    for start_t, freq, amp in kecapi_notes:
        s0 = int(start_t * SAMPLE_RATE)
        slen = int(1.65 * SAMPLE_RATE)
        for k in range(slen):
            idx = (s0 + k) % n
            kt = k / SAMPLE_RATE
            env = (1.0 - math.exp(-kt * 140.0)) * math.exp(-kt * 3.1)
            tone = (
                0.72 * math.sin(2.0 * math.pi * freq * kt)
                + 0.22 * math.sin(2.0 * math.pi * freq * 2.0 * kt) * math.exp(-kt * 5.0)
                + 0.08 * math.sin(2.0 * math.pi * freq * 3.0 * kt) * math.exp(-kt * 9.0)
            )
            out[idx] += tone * env * amp * 0.48

    for start_t, sdur, freq in suling_phrases:
        s0 = int(start_t * SAMPLE_RATE)
        slen = int(sdur * SAMPLE_RATE)
        for k in range(slen):
            idx = (s0 + k) % n
            u = k / max(1, slen - 1)
            kt = k / SAMPLE_RATE
            env = (math.sin(math.pi * u) ** 1.35)
            vib = 1.0 + 0.008 * math.sin(2.0 * math.pi * 5.2 * kt)
            tone = 0.80 * math.sin(2.0 * math.pi * freq * vib * kt) + 0.16 * math.sin(2.0 * math.pi * freq * 2.0 * vib * kt)
            out[idx] += tone * env * 0.14

    for start_t, freq in bass_hits:
        s0 = int(start_t * SAMPLE_RATE)
        slen = int(2.8 * SAMPLE_RATE)
        for k in range(slen):
            idx = (s0 + k) % n
            kt = k / SAMPLE_RATE
            env = (1.0 - math.exp(-kt * 25.0)) * math.exp(-kt * 1.15)
            out[idx] += (0.75 * math.sin(2.0 * math.pi * freq * kt) + 0.20 * math.sin(2.0 * math.pi * freq * 2.0 * kt)) * env * 0.22

    # Gentle crossfade 0.20s for zero-click loop
    xf = int(0.20 * SAMPLE_RATE)
    for k in range(xf):
        u = k / xf
        out[k] = out[k] * u + out[n - xf + k] * (1.0 - u)
    return out[: n - xf]


def gen_chum_splash() -> list[float]:
    """Heavy pellet chum ball ('Boman') plop-splash with deep cavity thump & scatter droplets."""
    rng = random.Random(4225)
    dur = 0.68
    n = int(SAMPLE_RATE * dur)
    noise = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 0.30, 0.04)
    out = [0.0] * n
    bubbles = [(0.02, 240.0, 560.0, 0.14, 0.68), (0.09, 380.0, 820.0, 0.11, 0.42), (0.19, 520.0, 990.0, 0.09, 0.26)]
    for i in range(n):
        t = i / SAMPLE_RATE
        thump = math.sin(2.0 * math.pi * (140.0 * math.exp(-t * 10.0) + 62.0) * t) * math.exp(-t * 12.0) * 0.62
        spray = noise[i] * math.exp(-t * 7.2) * (1.0 - math.exp(-t * 85.0)) * 0.72
        val = thump + spray
        for b_start, f0, f1, b_dur, amp in bubbles:
            if b_start <= t <= b_start + b_dur:
                bt = (t - b_start) / b_dur
                f = f0 + (f1 - f0) * (bt ** 1.3)
                val += math.sin(2.0 * math.pi * f * (t - b_start)) * math.sin(math.pi * bt) * amp
        out[i] = val
    return out


def gen_camera_shutter() -> list[float]:
    """Crisp DSLR mechanical camera shutter ('cek-rek!') for Trophy Babon Photo Snapshot."""
    rng = random.Random(4226)
    dur = 0.24
    n = int(SAMPLE_RATE * dur)
    noise = bandpass([rng.uniform(-1.0, 1.0) for _ in range(n)], 0.55, 0.14)
    out = [0.0] * n
    for i in range(n):
        t = i / SAMPLE_RATE
        c1 = math.exp(-((t - 0.022) ** 2) / (2.0 * 0.008 ** 2))
        c2 = math.exp(-((t - 0.095) ** 2) / (2.0 * 0.011 ** 2)) * 0.85
        click_tone = (
            math.sin(2.0 * math.pi * 2450.0 * t) * c1 * 0.45
            + math.sin(2.0 * math.pi * 1720.0 * t) * c2 * 0.40
        )
        out[i] = noise[i] * (c1 * 0.90 + c2 * 0.75) + click_tone
    return out


def gen_fight_bgm_babon() -> list[float]:
    """Dynamic 128 BPM intense Babon Fight BGM loop (driving Nusantara kendang + tense bass pulse + slendro accents)."""
    dur = 7.5  # Exactly 16 beats (4 bars) at 128 BPM for a seamless rhythmic loop
    n = int(SAMPLE_RATE * dur)
    out = [0.0] * n
    beat_sec = 60.0 / 128.0
    # Tense D-minor / Pelog-inspired ostinato frequencies
    bass_seq = [73.42, 73.42, 87.31, 82.41, 73.42, 73.42, 98.00, 87.31]
    lead_seq = [293.66, 329.63, 349.23, 440.00, 349.23, 329.63, 293.66, 261.63]
    for i in range(n):
        t = i / SAMPLE_RATE
        beat_pos = t / beat_sec
        step16 = int(beat_pos * 4.0)
        frac16 = (beat_pos * 4.0) - step16
        t16 = frac16 * (beat_sec * 0.25)

        # 1. Driving Kendang / Taiko low thump on beats 1, 2.5, 3, 4
        beat_in_bar = int(beat_pos * 2.0) % 8
        t8 = ((beat_pos * 2.0) - int(beat_pos * 2.0)) * (beat_sec * 0.5)
        kick = 0.0
        if beat_in_bar in (0, 3, 4, 6):
            f_k = 135.0 * math.exp(-t8 * 24.0) + 52.0
            kick = math.sin(2.0 * math.pi * f_k * t8) * math.exp(-t8 * 14.0) * 0.34

        # 2. Crisp Kendang slap / bamboo rim on syncopated 16ths
        slap = 0.0
        if (step16 % 16) in (2, 6, 10, 12, 14):
            slap = (math.sin(2.0 * math.pi * 410.0 * t16) + 0.5 * math.sin(2.0 * math.pi * 890.0 * t16)) * math.exp(-t16 * 32.0) * 0.16

        # 3. Pulsing sub-bass ostinato
        b_freq = bass_seq[(step16 // 4) % len(bass_seq)]
        b_env = math.exp(-t16 * 8.5)
        bass = (math.sin(2.0 * math.pi * b_freq * t) + 0.35 * math.sin(2.0 * math.pi * b_freq * 2.0 * t)) * b_env * 0.22

        # 4. Metallic Nusantara bonang/saron rhythmic stab on 8th accents
        l_freq = lead_seq[(step16 // 2) % len(lead_seq)]
        lead = 0.0
        if step16 % 2 == 0:
            lead = (math.sin(2.0 * math.pi * l_freq * t) + 0.28 * math.sin(2.0 * math.pi * l_freq * 2.756 * t)) * math.exp(-t16 * 15.0) * 0.14

        # Seamless micro crossfade at loop edges
        edge = 1.0
        if i < 400:
            edge = i / 400.0
        elif i > n - 400:
            edge = (n - i) / 400.0
        out[i] = max(-0.88, min(0.88, (kick + slap + bass + lead) * edge))
    return out


def main() -> None:
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_dir = os.path.join(root, "client", "assets", "audio")
    assets = {
        "ambience_empang_loop.wav": gen_ambience_empang_loop(),
        "ambience_night_empang_loop.wav": gen_ambience_night_empang_loop(),
        "ambience_rain_empang_loop.wav": gen_ambience_rain_empang_loop(),
        "lobby_bgm_nusantara.wav": gen_lobby_bgm_nusantara(),
        "fight_bgm_babon.wav": gen_fight_bgm_babon(),
        "cast_whoosh.wav": gen_cast_whoosh(),
        "bobber_splash.wav": gen_bobber_splash(),
        "chum_splash.wav": gen_chum_splash(),
        "bobber_nibble.wav": gen_bobber_nibble(),
        "bite_alarm_strike.wav": gen_bite_alarm_strike(),
        "glosor_bell.wav": gen_glosor_bell(),
        "hook_set_whip.wav": gen_hook_set_whip(),
        "rod_pump_flex.wav": gen_rod_pump_flex(),
        "rod_snap_crack.wav": gen_rod_snap_crack(),
        "reel_drag_clicker_loop.wav": gen_reel_drag_clicker_loop(),
        "reel_crank_loop.wav": gen_reel_crank_loop(),
        "line_tension_whine_loop.wav": gen_line_tension_whine_loop(),
        "fish_thrash_splash.wav": gen_fish_thrash_splash(),
        "net_scoop_land.wav": gen_net_scoop_land(),
        "weigh_valid_fanfare.wav": gen_weigh_valid_fanfare(),
        "weigh_foul_buzzer.wav": gen_weigh_foul_buzzer(),
        "toa_panitia_chime.wav": gen_toa_panitia_chime(),
        "lapak_draw_drum.wav": gen_lapak_draw_drum(),
        "bait_knead_mix.wav": gen_bait_knead_mix(),
        "camera_shutter.wav": gen_camera_shutter(),
        "ui_tap.wav": gen_ui_tap(),
    }
    for filename, samples in assets.items():
        full_path = os.path.join(out_dir, filename)
        write_wav(full_path, samples)
        sz_kb = os.path.getsize(full_path) / 1024.0
        print(f"Generated {filename:30s} ({sz_kb:6.1f} KB, {len(samples)} samples)")


if __name__ == "__main__":
    main()
