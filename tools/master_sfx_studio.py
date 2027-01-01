#!/usr/bin/env python3
"""
Deterministic studio DSP mastering and new Foley generator for Octo Battle.
Uses only Python stdlib + FFmpeg (no numpy/scipy required).

Generates:
  - assets/sfx/sub_impact.wav   (0.24s punchy sub-bass impact drop sweetener)
  - assets/sfx/amb_stage_4.wav  (5.40s seamless Sunken Galleon ambience loop)
  - assets/sfx/ui_move.wav      (aquatic crystal UI tick)
  - assets/sfx/ui_confirm.wav   (aquatic marimba confirmation chord)
  - assets/sfx/trophy.wav       (celebratory shimmering trophy fanfare)

Also runs an idempotent FFmpeg studio mastering pass over core combat impact WAVs
(always regenerated fresh from tools/generate_sfx_pack.mjs first when --no-regen is omitted).
"""
import argparse
import math
import os
import random
import shutil
import struct
import subprocess
import tempfile
import wave
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "assets" / "sfx"
SR = 44100
TAU = math.pi * 2.0
FFMPEG_EXE = shutil.which("ffmpeg") or r"C:\Users\Ilann\AppData\Local\Programs\Stremio\ffmpeg.exe"
NODE_EXE = shutil.which("node") or r"C:\Program Files\nodejs\node.exe"

CORE_IMPACT_CLIPS = [
    "light_hit_1.wav",
    "light_hit_2.wav",
    "light_hit_3.wav",
    "heavy_hit_1.wav",
    "heavy_hit_2.wav",
    "heavy_hit_3.wav",
    "block_1.wav",
    "block_2.wav",
    "block_3.wav",
    "parry.wav",
    "guard_crush.wav",
    "counter_hit.wav",
    "clash.wav",
    "wall_break_boom.wav",
    "ko_finish.wav",
    "super_burst.wav",
    "burst.wav",
    "whiff_1.wav",
    "whiff_2.wav",
]


def write_mono_wav(path: Path, samples: list[float], target_db: float = -0.8) -> float:
    n = len(samples)
    if n == 0:
        raise RuntimeError(f"Empty sample buffer for {path.name}")
    dc = sum(samples) / float(n)
    vals = [x - dc for x in samples]
    peak = max(abs(x) for x in vals)
    if peak < 1e-6:
        raise RuntimeError(f"Silent buffer for {path.name}")
    target = 10.0 ** (target_db / 20.0)
    gain = target / peak
    ints = [max(-32768, min(32767, int(round(max(-0.999, min(0.999, x * gain)) * 32767.0)))) for x in vals]
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(struct.pack(f"<{n}h", *ints))
    return n / float(SR)


def apply_fade(samples: list[float], fade_in_s: float = 0.002, fade_out_s: float = 0.012) -> list[float]:
    n = len(samples)
    n_in = min(n, int(fade_in_s * SR))
    n_out = min(n, int(fade_out_s * SR))
    for i in range(n_in):
        samples[i] *= i / float(max(1, n_in))
    for i in range(n_out):
        samples[n - 1 - i] *= i / float(max(1, n_out))
    return samples


def ffmpeg_filter(in_wav: Path, out_wav: Path, af: str) -> None:
    cmd = [
        FFMPEG_EXE, "-y", "-loglevel", "error",
        "-i", str(in_wav),
        "-af", af,
        "-ac", "1", "-ar", str(SR),
        "-c:a", "pcm_s16le",
        str(out_wav),
    ]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        raise RuntimeError(f"FFmpeg failed on {in_wav.name}: {res.stderr}")


def gen_sub_impact(tmp_dir: Path) -> None:
    rng = random.Random(4011)
    dur = 0.24
    n = int(dur * SR)
    raw: list[float] = []
    phase = 0.0
    for i in range(n):
        t = i / float(SR)
        tn = t / dur
        # Tight exponential sub sweep: 118 Hz -> 41 Hz
        freq = 41.0 + 77.0 * math.exp(-t * 24.0)
        phase += TAU * freq / float(SR)
        sub = math.sin(phase) * math.exp(-t * 11.5)
        harm = math.sin(phase * 2.0) * 0.20 * math.exp(-t * 18.0)
        # Crisp 1.8 kHz transient click for mobile speaker audibility
        click_env = math.exp(-t * 95.0)
        click = (math.sin(TAU * 1820.0 * t) * 0.45 + (rng.random() * 2.0 - 1.0) * 0.55) * 0.34 * click_env
        x = math.tanh((sub + harm + click) * 1.45) * (1.0 - tn * 0.12)
        raw.append(x)
    apply_fade(raw, 0.001, 0.018)
    raw_path = tmp_dir / "sub_impact_raw.wav"
    out_path = OUT_DIR / "sub_impact.wav"
    write_mono_wav(raw_path, raw, -1.2)
    ffmpeg_filter(
        raw_path, out_path,
        "highpass=f=32,lowpass=f=5200,alimiter=limit=0.92:attack=1.5:release=35",
    )
    print(f"  OK sub_impact.wav          {dur:.2f}s  ({out_path.stat().st_size // 1024} KB)")


def gen_amb_stage_4(tmp_dir: Path) -> None:
    rng = random.Random(4044)
    loop_dur = 5.40
    fade_dur = 0.65
    total_n = int((loop_dur + fade_dur) * SR)
    loop_n = int(loop_dur * SR)
    fade_n = int(fade_dur * SR)

    buf: list[float] = [0.0] * total_n
    lp_state = 0.0
    lp2_state = 0.0
    for i in range(total_n):
        t = i / float(SR)
        # Dark abyssal underwater rumble bed
        w = rng.random() * 2.0 - 1.0
        lp_state += 0.025 * (w - lp_state)
        lp2_state += 0.006 * (lp_state - lp2_state)
        swell = 0.68 + 0.32 * math.sin(TAU * (1.0 / loop_dur) * t)
        bed = (lp2_state * 3.8 + math.sin(TAU * 46.0 * t) * 0.08 + math.sin(TAU * 69.0 * t) * 0.04) * swell

        # Haunted wooden shipwreck hull creaks (two periodic swells)
        creak = 0.0
        for c_t0, c_dur, c_f0, c_f1 in ((1.10, 0.85, 118.0, 82.0), (3.65, 0.72, 146.0, 102.0)):
            dt = t - c_t0
            if 0.0 <= dt <= c_dur:
                u = dt / c_dur
                env = math.sin(math.pi * u) ** 2.0
                cf = c_f0 + (c_f1 - c_f0) * u
                grit = 0.6 + 0.4 * math.sin(TAU * 19.0 * dt)
                creak += math.sin(TAU * cf * dt + 1.8 * math.sin(TAU * 2.3 * dt)) * env * grit * 0.22

        # Distant ghostly ship bell overtone
        bell = 0.0
        b_dt = t - 2.35
        if 0.0 <= b_dt <= 2.8:
            b_env = math.exp(-b_dt * 1.45) * min(1.0, b_dt * 18.0)
            bell = (
                math.sin(TAU * 293.66 * b_dt) * 0.14
                + math.sin(TAU * 440.0 * b_dt) * 0.07
                + math.sin(TAU * 622.25 * b_dt) * 0.04
            ) * b_env

        buf[i] = bed + creak + bell

    # Seamless crossfade overlap at loop seam
    out: list[float] = buf[:loop_n]
    for i in range(fade_n):
        u = i / float(fade_n)
        g_in = math.sin(u * math.pi * 0.5)
        g_out = math.cos(u * math.pi * 0.5)
        out[i] = buf[i] * g_in + buf[loop_n + i] * g_out

    raw_path = tmp_dir / "amb_stage_4_raw.wav"
    out_path = OUT_DIR / "amb_stage_4.wav"
    write_mono_wav(raw_path, out, -3.0)
    ffmpeg_filter(
        raw_path, out_path,
        "highpass=f=36,lowpass=f=3600,acompressor=threshold=-20dB:ratio=2.2:attack=15:release=140,alimiter=limit=0.90",
    )
    print(f"  OK amb_stage_4.wav         {loop_dur:.2f}s  ({out_path.stat().st_size // 1024} KB)")


def _synth_crystal_note(freq: float, dur: float, amp: float) -> list[float]:
    n = int(dur * SR)
    out: list[float] = []
    for i in range(n):
        t = i / float(SR)
        env = min(1.0, t / 0.004) * math.exp(-t * (6.2 / max(0.08, dur)))
        body = math.sin(TAU * freq * t)
        overtone = math.sin(TAU * freq * 2.0 * t) * 0.30 * math.exp(-t * 14.0)
        shimmer = math.sin(TAU * freq * 3.01 * t) * 0.14 * math.exp(-t * 22.0)
        out.append((body + overtone + shimmer) * env * amp)
    return out


def gen_ui_sfx(tmp_dir: Path) -> None:
    # ui_move.wav: crisp aquatic water-drop tick
    move_dur = 0.075
    move_n = int(move_dur * SR)
    move_s: list[float] = []
    ph = 0.0
    for i in range(move_n):
        t = i / float(SR)
        u = t / move_dur
        f = 580.0 + 340.0 * (u ** 0.7)
        ph += TAU * f / float(SR)
        env = min(1.0, t / 0.003) * ((1.0 - u) ** 1.8)
        move_s.append((math.sin(ph) + 0.25 * math.sin(ph * 2.0)) * env * 0.55)
    apply_fade(move_s, 0.001, 0.008)
    raw_m = tmp_dir / "ui_move_raw.wav"
    out_m = OUT_DIR / "ui_move.wav"
    write_mono_wav(raw_m, move_s, -3.5)
    ffmpeg_filter(raw_m, out_m, "highpass=f=220,aecho=0.88:0.8:22:0.12,alimiter=limit=0.92")
    print(f"  OK ui_move.wav             {move_dur:.2f}s  ({out_m.stat().st_size // 1024} KB)")

    # ui_confirm.wav: warm aquatic crystal triad arpeggio
    conf_dur = 0.24
    conf_s: list[float] = [0.0] * int(conf_dur * SR)
    for start_s, freq, amp in ((0.00, 523.25, 0.45), (0.032, 659.25, 0.42), (0.064, 783.99, 0.40)):
        note = _synth_crystal_note(freq, conf_dur - start_s, amp)
        off = int(start_s * SR)
        for j, v in enumerate(note):
            if off + j < len(conf_s):
                conf_s[off + j] += v
    apply_fade(conf_s, 0.002, 0.025)
    raw_c = tmp_dir / "ui_confirm_raw.wav"
    out_c = OUT_DIR / "ui_confirm.wav"
    write_mono_wav(raw_c, conf_s, -2.5)
    ffmpeg_filter(raw_c, out_c, "highpass=f=180,aecho=0.88:0.82:34:0.16,alimiter=limit=0.92")
    print(f"  OK ui_confirm.wav          {conf_dur:.2f}s  ({out_c.stat().st_size // 1024} KB)")

    # trophy.wav: shimmering ascending pentatonic fanfare
    tr_dur = 0.56
    tr_s: list[float] = [0.0] * int(tr_dur * SR)
    for start_s, freq, amp in (
        (0.00, 523.25, 0.36),
        (0.065, 659.25, 0.38),
        (0.130, 783.99, 0.40),
        (0.195, 1046.50, 0.45),
        (0.260, 1318.51, 0.42),
    ):
        note = _synth_crystal_note(freq, tr_dur - start_s, amp)
        off = int(start_s * SR)
        for j, v in enumerate(note):
            if off + j < len(tr_s):
                tr_s[off + j] += v
    apply_fade(tr_s, 0.002, 0.05)
    raw_t = tmp_dir / "trophy_raw.wav"
    out_t = OUT_DIR / "trophy.wav"
    write_mono_wav(raw_t, tr_s, -1.8)
    ffmpeg_filter(raw_t, out_t, "highpass=f=180,aecho=0.86:0.80:42|88:0.18|0.09,alimiter=limit=0.93")
    print(f"  OK trophy.wav              {tr_dur:.2f}s  ({out_t.stat().st_size // 1024} KB)")


def master_core_impacts(tmp_dir: Path) -> None:
    af = (
        "highpass=f=36,"
        "equalizer=f=110:t=q:w=1.0:g=2.5,"
        "equalizer=f=3200:t=q:w=1.2:g=2.8,"
        "acompressor=threshold=-14dB:ratio=3.2:attack=2.5:release=65:makeup=2.2,"
        "alimiter=limit=0.933:attack=1.5:release=35"
    )
    count = 0
    for name in CORE_IMPACT_CLIPS:
        target = OUT_DIR / name
        if not target.exists():
            print(f"  SKIP {name} (missing)")
            continue
        proc = tmp_dir / f"m_{name}"
        ffmpeg_filter(target, proc, af)
        shutil.copy2(proc, target)
        count += 1
    print(f"Mastered {count} core combat impact WAV clips with FFmpeg punch chain.")


def main() -> None:
    parser = argparse.ArgumentParser(description="Master combat Foley and generate new studio SFX assets.")
    parser.add_argument("--no-regen", action="store_true", help="Skip regenerating baseline WAVs from generate_sfx_pack.mjs")
    args = parser.parse_args()

    if not os.path.exists(FFMPEG_EXE):
        raise FileNotFoundError(f"FFmpeg not found: {FFMPEG_EXE}")

    if not args.no_regen:
        gen_script = ROOT / "tools" / "generate_sfx_pack.mjs"
        print("Regenerating deterministic baseline Foley pack from generate_sfx_pack.mjs...")
        res = subprocess.run([NODE_EXE, str(gen_script)], cwd=str(ROOT), capture_output=True, text=True)
        if res.returncode != 0:
            raise RuntimeError(f"generate_sfx_pack.mjs failed: {res.stderr}\n{res.stdout}")

    with tempfile.TemporaryDirectory(prefix="octo_sfx_master_") as td:
        tmp_dir = Path(td)
        print("Mastering core combat impact WAVs...")
        master_core_impacts(tmp_dir)
        print("Generating new studio WAV assets...")
        gen_sub_impact(tmp_dir)
        gen_amb_stage_4(tmp_dir)
        gen_ui_sfx(tmp_dir)
    print("Studio SFX mastering complete.")


if __name__ == "__main__":
    main()
