#!/usr/bin/env python3
"""
Generates all 14 arcade announcer WAV clips (assets/sfx/ann_*.wav) using
Microsoft Neural TTS (edge-tts) followed by FFmpeg studio broadcast mastering:
  - Trim leading/trailing silence
  - High-pass 75 Hz rumble filter
  - Warm chest boost (135 Hz +3.5 dB), broadcast presence (3.1 kHz +4.0 dB), air (7.6 kHz +2.2 dB)
  - Punchy broadcast compression + subtle aquatic stadium slapback
  - Clean DC removal, micro fade-in/out, and -0.8 dBFS peak normalization
  - Output: 44100 Hz, 16-bit signed mono PCM WAV for Godot QOA compression
"""
import asyncio
import math
import os
import shutil
import struct
import subprocess
import tempfile
import wave
from pathlib import Path

import edge_tts

FFMPEG_EXE = shutil.which("ffmpeg") or r"C:\Users\Ilann\AppData\Local\Programs\Stremio\ffmpeg.exe"
OUT_DIR = Path(__file__).resolve().parent.parent / "assets" / "sfx"
SAMPLE_RATE = 44100
PEAK_TARGET = 10 ** (-0.8 / 20.0)  # -0.8 dBFS

# Authoritative dramatic arcade announcer voice
VOICE = "en-US-ChristopherNeural"

# (filename, spoken_text, rate, pitch, intensity_echo)
CLIPS = [
    ("ann_round_1.wav", "Round One!", "+6%", "-6Hz", "0.85:0.78:38|76:0.15|0.07"),
    ("ann_round_2.wav", "Round Two!", "+6%", "-6Hz", "0.85:0.78:38|76:0.15|0.07"),
    ("ann_final_round.wav", "Final Round!", "+4%", "-8Hz", "0.84:0.76:42|88:0.19|0.09"),
    ("ann_fight.wav", "Fight!", "+12%", "-4Hz", "0.84:0.76:40|84:0.20|0.10"),
    ("ann_ko.wav", "K. O.!", "+4%", "-8Hz", "0.82:0.75:46|96:0.22|0.11"),
    ("ann_wall_break.wav", "Wall Break!", "+10%", "-6Hz", "0.83:0.76:44|90:0.20|0.10"),
    ("ann_super.wav", "Eight-Arm Super!", "+8%", "-7Hz", "0.82:0.75:46|94:0.21|0.10"),
    ("ann_victory.wav", "Victory!", "+2%", "-6Hz", "0.83:0.76:46|92:0.20|0.10"),
    ("ann_counter.wav", "Counter!", "+14%", "-3Hz", "0.86:0.80:30|62:0.12|0.05"),
    ("ann_clash.wav", "Clash!", "+14%", "-4Hz", "0.86:0.80:32|64:0.13|0.06"),
    ("ann_guard_crush.wav", "Guard Crush!", "+10%", "-6Hz", "0.84:0.78:38|78:0.16|0.08"),
    ("ann_perfect.wav", "Perfect!", "+6%", "-5Hz", "0.83:0.76:44|88:0.18|0.09"),
    ("ann_first_strike.wav", "First Strike!", "+12%", "-4Hz", "0.86:0.80:32|64:0.13|0.06"),
    ("ann_dramatic_finish.wav", "Dramatic Finish!", "+4%", "-8Hz", "0.82:0.74:48|98:0.22|0.11"),
    ("ann_punish.wav", "Punish Counter!", "+10%", "-6Hz", "0.84:0.78:36|74:0.16|0.08"),
    ("ann_parry.wav", "Perfect Parry!", "+12%", "-4Hz", "0.85:0.79:32|66:0.14|0.06"),
]


def normalize_and_finalize_wav(in_wav: Path, out_wav: Path) -> float:
    with wave.open(str(in_wav), "rb") as wf:
        n_frames = wf.getnframes()
        raw = wf.readframes(n_frames)
    samples = list(struct.unpack(f"<{n_frames}h", raw))
    if not samples:
        raise RuntimeError(f"Empty WAV generated for {out_wav.name}")

    # Convert to float, remove DC offset
    floats = [s / 32768.0 for s in samples]
    dc = sum(floats) / len(floats)
    floats = [x - dc for x in floats]

    # Trim any residual near-silence at start/end while keeping natural reverb tail
    thresh = 0.008
    start = 0
    while start < len(floats) - 1 and abs(floats[start]) < thresh:
        start += 1
    start = max(0, start - int(0.006 * SAMPLE_RATE))

    end = len(floats)
    while end > start + int(0.18 * SAMPLE_RATE) and abs(floats[end - 1]) < 0.004:
        end -= 1
    end = min(len(floats), end + int(0.025 * SAMPLE_RATE))
    floats = floats[start:end]

    # Soft micro fade-in/out
    fade_in = min(len(floats), int(0.003 * SAMPLE_RATE))
    fade_out = min(len(floats), int(0.018 * SAMPLE_RATE))
    for i in range(fade_in):
        floats[i] *= i / max(1, fade_in)
    for i in range(fade_out):
        floats[len(floats) - 1 - i] *= i / max(1, fade_out)

    # Peak normalize to -0.8 dBFS with gentle soft-clip safety
    peak = max(abs(x) for x in floats)
    if peak < 1e-5:
        raise RuntimeError(f"Silent WAV generated for {out_wav.name}")
    gain = PEAK_TARGET / peak
    out_ints = []
    for x in floats:
        v = x * gain
        v = max(-0.999, min(0.999, v))
        out_ints.append(max(-32768, min(32767, int(round(v * 32767.0)))))

    out_wav.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(out_wav), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(struct.pack(f"<{len(out_ints)}h", *out_ints))

    return len(out_ints) / float(SAMPLE_RATE)


async def generate_one(tmp_dir: Path, filename: str, text: str, rate: str, pitch: str, echo: str) -> None:
    mp3_path = tmp_dir / f"{filename}.mp3"
    proc_wav = tmp_dir / f"{filename}.proc.wav"
    out_wav = OUT_DIR / filename

    comm = edge_tts.Communicate(text=text, voice=VOICE, rate=rate, pitch=pitch)
    await comm.save(str(mp3_path))

    # FFmpeg studio broadcast mastering chain
    af = (
        "silenceremove=start_periods=1:start_threshold=-40dB:start_silence=0.01,"
        "highpass=f=75,"
        "equalizer=f=135:t=q:w=1.1:g=3.5,"
        "equalizer=f=3100:t=q:w=1.2:g=4.0,"
        "equalizer=f=7600:t=q:w=1.4:g=2.2,"
        "acompressor=threshold=-16dB:ratio=3.4:attack=4:release=70:makeup=3.0,"
        f"aecho={echo},"
        "alimiter=limit=0.95:attack=2:release=40"
    )
    cmd = [
        FFMPEG_EXE,
        "-y",
        "-loglevel",
        "error",
        "-i",
        str(mp3_path),
        "-af",
        af,
        "-ac",
        "1",
        "-ar",
        str(SAMPLE_RATE),
        "-c:a",
        "pcm_s16le",
        str(proc_wav),
    ]
    res = subprocess.run(cmd, capture_output=True, text=True)
    if res.returncode != 0:
        raise RuntimeError(f"FFmpeg failed on {filename}: {res.stderr}")

    dur = normalize_and_finalize_wav(proc_wav, out_wav)
    print(f"  OK {filename:<24} {dur:.2f}s  ({out_wav.stat().st_size // 1024} KB)")


async def main() -> None:
    if not os.path.exists(FFMPEG_EXE):
        raise FileNotFoundError(f"FFmpeg not found at {FFMPEG_EXE}")
    print(f"Generating {len(CLIPS)} neural announcer clips using {VOICE} + FFmpeg studio mastering...")
    with tempfile.TemporaryDirectory(prefix="octo_ann_") as td:
        tmp_dir = Path(td)
        for filename, text, rate, pitch, echo in CLIPS:
            await generate_one(tmp_dir, filename, text, rate, pitch, echo)
    print(f"All {len(CLIPS)} neural announcer clips generated successfully.")


if __name__ == "__main__":
    asyncio.run(main())
