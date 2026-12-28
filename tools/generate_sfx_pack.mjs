#!/usr/bin/env node
// Offline studio-quality layered Foley, vocalization, underwater ambience, stinger, and announcer
// mastering generator for Octo Battle.
// Outputs 44100 Hz 16-bit mono PCM WAV files into assets/sfx/ for Godot QOA compression (compress/mode=2).

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const OUT_DIR = path.resolve(__dirname, "..", "assets", "sfx");
const SR = 44100;
const TAU = Math.PI * 2;
const PEAK_TARGET = Math.pow(10, -0.8 / 20); // -0.8 dBFS

// Deterministic PRNG (mulberry32) so regenerated packs are bit-identical.
function makeRng(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function clamp(v, lo, hi) {
  return v < lo ? lo : v > hi ? hi : v;
}

function lerp(a, b, t) {
  return a + (b - a) * t;
}

function makeBuf(seconds) {
  return new Float32Array(Math.max(128, Math.round(seconds * SR)));
}

function softClip(x, drive = 1.0) {
  return Math.tanh(x * drive) / Math.tanh(drive);
}

function normalize(buf, targetPeak = PEAK_TARGET) {
  // Remove any residual DC offset before peak normalization to prevent QOA start/end clicks.
  let dc = 0;
  for (let i = 0; i < buf.length; i++) dc += buf[i];
  dc /= Math.max(1, buf.length);
  if (Math.abs(dc) > 1e-5) {
    for (let i = 0; i < buf.length; i++) buf[i] -= dc;
  }
  let maxAbs = 1e-6;
  for (let i = 0; i < buf.length; i++) {
    const a = Math.abs(buf[i]);
    if (a > maxAbs) maxAbs = a;
  }
  const g = targetPeak / maxAbs;
  for (let i = 0; i < buf.length; i++) {
    buf[i] = clamp(buf[i] * g, -0.999, 0.999);
  }
  return buf;
}

function applyFade(buf, fadeInSec = 0.003, fadeOutSec = 0.015) {
  const nIn = Math.min(buf.length, Math.round(fadeInSec * SR));
  const nOut = Math.min(buf.length, Math.round(fadeOutSec * SR));
  for (let i = 0; i < nIn; i++) buf[i] *= i / nIn;
  for (let i = 0; i < nOut; i++) buf[buf.length - 1 - i] *= i / nOut;
  return buf;
}

function writeWav(fileName, samples) {
  fs.mkdirSync(OUT_DIR, { recursive: true });
  const pcmLen = samples.length * 2;
  const buf = Buffer.alloc(44 + pcmLen);
  buf.write("RIFF", 0, "ascii");
  buf.writeUInt32LE(36 + pcmLen, 4);
  buf.write("WAVE", 8, "ascii");
  buf.write("fmt ", 12, "ascii");
  buf.writeUInt32LE(16, 16);
  buf.writeUInt16LE(1, 20); // PCM
  buf.writeUInt16LE(1, 22); // mono
  buf.writeUInt32LE(SR, 24);
  buf.writeUInt32LE(SR * 2, 28);
  buf.writeUInt16LE(2, 32);
  buf.writeUInt16LE(16, 34);
  buf.write("data", 36, "ascii");
  buf.writeUInt32LE(pcmLen, 40);
  for (let i = 0; i < samples.length; i++) {
    const s = clamp(Math.round(samples[i] * 32767), -32768, 32767);
    buf.writeInt16LE(s, 44 + i * 2);
  }
  const outPath = path.join(OUT_DIR, fileName);
  fs.writeFileSync(outPath, buf);
  return { fileName, bytes: buf.length, sec: (samples.length / SR).toFixed(2) };
}

// Biquad filter helper supporting lowpass, highpass, bandpass.
class Biquad {
  constructor() {
    this.b0 = 1;
    this.b1 = 0;
    this.b2 = 0;
    this.a1 = 0;
    this.a2 = 0;
    this.x1 = 0;
    this.x2 = 0;
    this.y1 = 0;
    this.y2 = 0;
  }
  set(type, freq, q = 0.707) {
    const f = clamp(freq, 25, SR * 0.45);
    const w0 = (TAU * f) / SR;
    const cs = Math.cos(w0);
    const sn = Math.sin(w0);
    const alpha = sn / (2 * Math.max(0.15, q));
    let b0, b1, b2, a0, a1, a2;
    if (type === "lowpass") {
      b0 = (1 - cs) * 0.5;
      b1 = 1 - cs;
      b2 = (1 - cs) * 0.5;
      a0 = 1 + alpha;
      a1 = -2 * cs;
      a2 = 1 - alpha;
    } else if (type === "highpass") {
      b0 = (1 + cs) * 0.5;
      b1 = -(1 + cs);
      b2 = (1 + cs) * 0.5;
      a0 = 1 + alpha;
      a1 = -2 * cs;
      a2 = 1 - alpha;
    } else {
      b0 = alpha;
      b1 = 0;
      b2 = -alpha;
      a0 = 1 + alpha;
      a1 = -2 * cs;
      a2 = 1 - alpha;
    }
    this.b0 = b0 / a0;
    this.b1 = b1 / a0;
    this.b2 = b2 / a0;
    this.a1 = a1 / a0;
    this.a2 = a2 / a0;
  }
  process(x) {
    const y = this.b0 * x + this.b1 * this.x1 + this.b2 * this.x2 - this.a1 * this.y1 - this.a2 * this.y2;
    this.x2 = this.x1;
    this.x1 = x;
    this.y2 = this.y1;
    this.y1 = y;
    return y;
  }
}

// Short underwater comb/slapback room reflection (44.1 kHz studio clarity).
function addUnderwaterBody(buf, delayMs = 28, feedback = 0.24, mix = 0.22) {
  const d1 = Math.max(8, Math.round((delayMs * 0.001) * SR));
  const d2 = Math.max(12, Math.round((delayMs * 1.73 * 0.001) * SR));
  const out = new Float32Array(buf.length);
  const lp = new Biquad();
  lp.set("lowpass", 3800, 0.7);
  for (let i = 0; i < buf.length; i++) {
    const dry = buf[i];
    const t1 = i >= d1 ? out[i - d1] : 0;
    const t2 = i >= d2 ? out[i - d2] : 0;
    const wet = lp.process(t1 * feedback + t2 * (feedback * 0.55));
    out[i] = dry + wet * mix;
  }
  return out;
}

// Aphex-style studio harmonic exciter: synthesizes natural 6–16 kHz air/clarity harmonics.
function addStudioExciter(buf, drive = 1.65, cutoffHz = 5600, mix = 0.18) {
  const bp = new Biquad();
  bp.set("bandpass", 3400, 0.85);
  const hp = new Biquad();
  hp.set("highpass", cutoffHz, 0.75);
  const out = new Float32Array(buf.length);
  for (let i = 0; i < buf.length; i++) {
    const x = buf[i];
    const band = bp.process(x);
    // Asymmetric soft harmonic saturation generates clean even + odd upper harmonics.
    const sat = Math.tanh(band * drive + 0.18 * band * band * drive) - band * 0.45;
    const air = hp.process(sat);
    out[i] = x + air * mix;
  }
  return out;
}

// Smooth studio broadcast compressor for punchy, consistent announcer & stinger dynamics.
function applyStudioCompressor(buf, threshold = 0.30, ratio = 3.0, attackMs = 4.0, releaseMs = 60.0) {
  const att = Math.exp(-1.0 / Math.max(1, (attackMs * 0.001) * SR));
  const rel = Math.exp(-1.0 / Math.max(1, (releaseMs * 0.001) * SR));
  const out = new Float32Array(buf.length);
  let env = 0.0;
  for (let i = 0; i < buf.length; i++) {
    const a = Math.abs(buf[i]);
    env = a > env ? att * env + (1 - att) * a : rel * env + (1 - rel) * a;
    let gain = 1.0;
    if (env > threshold) {
      const over = env / threshold;
      const targetOver = Math.pow(over, 1.0 / ratio);
      gain = targetOver / over;
    }
    out[i] = softClip(buf[i] * gain * 1.28, 1.25);
  }
  return out;
}

// Windowed-sinc (Lanczos) resampler for clean 22050 -> 44100 Hz announcer upsampling.
function resampleLanczos(samples, inSr, outSr, a = 6) {
  const ratio = outSr / inSr;
  const outLen = Math.max(128, Math.round(samples.length * ratio));
  const out = new Float32Array(outLen);
  const sinc = (x) => (Math.abs(x) < 1e-8 ? 1.0 : Math.sin(Math.PI * x) / (Math.PI * x));
  for (let i = 0; i < outLen; i++) {
    const srcPos = i / ratio;
    const center = Math.floor(srcPos);
    let acc = 0.0;
    let wSum = 0.0;
    for (let k = center - a + 1; k <= center + a; k++) {
      if (k < 0 || k >= samples.length) continue;
      const d = srcPos - k;
      const w = sinc(d) * sinc(d / a);
      acc += samples[k] * w;
      wSum += w;
    }
    out[i] = wSum > 1e-8 ? acc / wSum : 0.0;
  }
  return out;
}

// Reads a 16-bit PCM WAV file into Float32Array + sample rate (handles arbitrary chunks).
function readWavMono(filePath) {
  const b = fs.readFileSync(filePath);
  const sr = b.readUInt32LE(24);
  const channels = b.readUInt16LE(22);
  let off = 12;
  let dataOff = 44;
  let dataLen = b.length - 44;
  while (off + 8 <= b.length) {
    const id = b.toString("ascii", off, off + 4);
    const sz = b.readUInt32LE(off + 4);
    if (id === "data") {
      dataOff = off + 8;
      dataLen = Math.min(sz, b.length - dataOff);
      break;
    }
    off += 8 + sz + (sz % 2);
  }
  const frameCount = Math.floor(dataLen / (2 * channels));
  const out = new Float32Array(frameCount);
  for (let i = 0; i < frameCount; i++) {
    let sum = 0.0;
    for (let c = 0; c < channels; c++) {
      sum += b.readInt16LE(dataOff + (i * channels + c) * 2) / 32768.0;
    }
    out[i] = sum / channels;
  }
  return { sr, samples: out };
}

// Upgrades an existing 22.05 kHz announcer WAV clip to 44.1 kHz with studio exciter & broadcast compression.
function masterAnnouncerWav(fileName) {
  const fullPath = path.join(OUT_DIR, fileName);
  if (!fs.existsSync(fullPath)) {
    return null;
  }
  const { sr: inSr, samples: raw } = readWavMono(fullPath);
  if (inSr === SR) {
    return { fileName, bytes: fs.statSync(fullPath).size, sec: (raw.length / SR).toFixed(2), skipped: true };
  }
  let buf = resampleLanczos(raw, inSr, SR, 6);
  // Remove sub-75Hz DC/rumble & add crisp 3.2 kHz broadcast vocal presence shelf.
  const hp = new Biquad();
  hp.set("highpass", 75, 0.707);
  const bpPres = new Biquad();
  bpPres.set("bandpass", 3200, 1.1);
  for (let i = 0; i < buf.length; i++) {
    const clean = hp.process(buf[i]);
    buf[i] = clean + bpPres.process(clean) * 0.16;
  }
  // Regenerate crisp 5.5–15 kHz speech brilliance & air harmonics.
  buf = addStudioExciter(buf, 1.85, 5200, 0.24);
  // Smooth studio dynamics compression + clean limiting.
  buf = applyStudioCompressor(buf, 0.28, 3.1, 3.5, 58.0);
  buf = normalize(applyFade(buf, 0.002, 0.014), PEAK_TARGET);
  return writeWav(fileName, buf);
}

// Circular equal-power crossfade to produce a seamless ambience loop.
function makeSeamlessLoop(raw, fadeSec = 0.65) {
  const fadeN = Math.min(Math.floor(raw.length / 4), Math.round(fadeSec * SR));
  const outLen = raw.length - fadeN;
  const out = new Float32Array(outLen);
  for (let i = 0; i < outLen; i++) {
    if (i < fadeN) {
      const t = i / fadeN;
      const gA = Math.sin(t * Math.PI * 0.5);
      const gB = Math.cos(t * Math.PI * 0.5);
      out[i] = raw[i] * gA + raw[outLen + i] * gB;
    } else {
      out[i] = raw[i];
    }
  }
  return out;
}

// =========================================================================
// 1. MULTI-VARIANT CORE COMBAT FOLEY (44.1 kHz Studio Transients + Sub-Bass)
// =========================================================================

function genLightHit(seed, fMul, snapFreq) {
  const rng = makeRng(seed);
  const dur = 0.165;
  const buf = makeBuf(dur);
  const bpSnap = new Biquad();
  bpSnap.set("bandpass", snapFreq, 1.75);
  const bpMeat = new Biquad();
  bpMeat.set("bandpass", 520 * fMul, 1.4);
  const bpWhip = new Biquad();
  bpWhip.set("bandpass", 8200 * fMul, 1.35);
  const hpAir = new Biquad();
  hpAir.set("highpass", 6200, 0.8);
  const lpBody = new Biquad();
  lpBody.set("lowpass", 980 * fMul, 0.9);
  let phase = 0;
  let meatPh = 0;
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const p = t / dur;
    const f = lerp(265 * fMul, 68 * fMul, Math.pow(p, 0.36));
    const mf = lerp(145 * fMul, 54 * fMul, Math.pow(p, 0.48));
    phase += (TAU * f) / SR;
    meatPh += (TAU * mf) / SR;
    const thump = (Math.sin(phase) * 0.72 + Math.sin(meatPh) * 0.44) * Math.exp(-t * 25.0);
    const noise = rng() * 2 - 1;
    // Double-stage wet tentacle slap + micro flesh crunch transient
    const slapEnv = Math.exp(-t * 48.0) + (t > 0.011 ? Math.exp(-(t - 0.011) * 72.0) * 0.42 : 0.0);
    const wetSlap = bpSnap.process(noise) * slapEnv * 1.45;
    const meatBody = bpMeat.process(noise) * Math.exp(-t * 32.0) * 0.92;
    const whipSnap = (bpWhip.process(noise) * 0.88 + hpAir.process(noise) * 0.46) * Math.exp(-t * 88.0) * 1.02;
    const waterPop = lpBody.process(noise) * Math.sin(Math.min(1, p * 4.5) * Math.PI) * Math.exp(-t * 17.0) * 0.48;
    const click = (Math.sin(TAU * (1320 * fMul) * t) + Math.sin(TAU * (4600 * fMul) * t) * 0.36) * Math.exp(-t * 130.0) * 0.36;
    buf[i] = softClip(thump + wetSlap + meatBody + whipSnap + waterPop + click, 1.95);
  }
  return normalize(applyFade(addStudioExciter(addUnderwaterBody(buf, 19, 0.20, 0.18), 1.55, 5600, 0.15), 0.001, 0.016));
}

function genHeavyHit(seed, fMul, crackFreq) {
  const rng = makeRng(seed);
  const dur = 0.34;
  const buf = makeBuf(dur);
  const bpCrack = new Biquad();
  bpCrack.set("bandpass", crackFreq, 1.4);
  const bpCrunch = new Biquad();
  bpCrunch.set("bandpass", 640 * fMul, 1.3);
  const bpHighCrack = new Biquad();
  bpHighCrack.set("bandpass", 9200 * fMul, 1.25);
  const hpSpark = new Biquad();
  hpSpark.set("highpass", 6400, 0.85);
  const lpSplash = new Biquad();
  lpSplash.set("lowpass", 2200 * fMul, 0.85);
  let subPh = 0;
  let midPh = 0;
  let punchPh = 0;
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const p = t / dur;
    // Deep 42–92 Hz studio sub-bass heavy punch + chest thump
    const subF = lerp(92 * fMul, 42 * fMul, Math.pow(p, 0.38));
    const punchF = lerp(195 * fMul, 58 * fMul, Math.pow(p, 0.32));
    const midF = lerp(380 * fMul, 88 * fMul, Math.pow(p, 0.44));
    subPh += (TAU * subF) / SR;
    punchPh += (TAU * punchF) / SR;
    midPh += (TAU * midF) / SR;
    const subWeight = Math.sin(subPh) * Math.exp(-t * 8.6) * 1.04;
    const chestPunch = Math.sin(punchPh) * Math.exp(-t * 16.5) * 0.78;
    const midHit = Math.sin(midPh) * Math.exp(-t * 23.0) * 0.50;
    const noise = rng() * 2 - 1;
    // Staggered impact crack + secondary hydro cavitation burst at +14 ms
    const crackEnv = Math.exp(-t * 34.0) + (t > 0.014 ? Math.exp(-(t - 0.014) * 52.0) * 0.54 : 0.0);
    const crack = bpCrack.process(noise) * crackEnv * 1.54;
    const meatCrunch = bpCrunch.process(noise) * Math.exp(-t * 21.0) * 1.08;
    const hiSnap = (bpHighCrack.process(noise) * 0.95 + hpSpark.process(noise) * 0.48) * Math.exp(-t * 68.0) * 1.12;
    const splash = lpSplash.process(noise) * Math.exp(-t * 12.5) * 0.52;
    buf[i] = softClip(subWeight + chestPunch + midHit + crack + meatCrunch + hiSnap + splash, 2.35);
  }
  return normalize(applyFade(addStudioExciter(addUnderwaterBody(buf, 31, 0.28, 0.24), 1.65, 5400, 0.16), 0.001, 0.032));
}

function genBlock(seed, fMul) {
  const rng = makeRng(seed);
  const dur = 0.155;
  const buf = makeBuf(dur);
  const bpShell = new Biquad();
  bpShell.set("bandpass", 740 * fMul, 2.4);
  const bpWood = new Biquad();
  bpWood.set("bandpass", 1680 * fMul, 2.1);
  const bpClick = new Biquad();
  bpClick.set("bandpass", 7800 * fMul, 1.5);
  const hp = new Biquad();
  hp.set("highpass", 150, 0.7);
  let ph = 0;
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const f = lerp(360 * fMul, 132 * fMul, Math.min(1, t * 9.5));
    ph += (TAU * f) / SR;
    const n = rng() * 2 - 1;
    const thud = (Math.sin(ph) + Math.sin(ph * 1.98) * 0.38) * Math.exp(-t * 26.0) * 0.72;
    const shell = bpShell.process(n) * Math.exp(-t * 38.0) * 1.28;
    const knock = bpWood.process(n) * Math.exp(-t * 62.0) * 0.95;
    const hiKnock = bpClick.process(n) * Math.exp(-t * 92.0) * 0.84;
    const ping = (Math.sin(TAU * 980 * fMul * t) * 0.30 + Math.sin(TAU * 3840 * fMul * t) * 0.18) * Math.exp(-t * 64.0);
    buf[i] = softClip(hp.process(thud + shell + knock + hiKnock + ping), 1.75);
  }
  return normalize(applyFade(addStudioExciter(buf, 1.45, 5800, 0.12), 0.001, 0.016));
}

function genWhiff(seed, fStart, fEnd) {
  const rng = makeRng(seed);
  const dur = 0.14;
  const buf = makeBuf(dur);
  const bp = new Biquad();
  const bpAir = new Biquad();
  for (let i = 0; i < buf.length; i++) {
    const p = i / buf.length;
    bp.set("bandpass", lerp(fStart, fEnd, p), 1.8);
    bpAir.set("bandpass", lerp(9600, 3800, p), 1.5);
    const n = rng() * 2 - 1;
    const env = Math.sin(p * Math.PI);
    const airEnv = Math.pow(Math.sin(p * Math.PI), 1.4);
    buf[i] = (bp.process(n) * env * 1.05) + (bpAir.process(n) * airEnv * 0.42);
  }
  return normalize(applyFade(buf, 0.004, 0.015), 0.78);
}

// =========================================================================
// 2. SIGNATURE OCTOPUS & FIGHTING-GAME FOLEY
// =========================================================================

function genGrapple() {
  const rng = makeRng(1001);
  const dur = 0.21;
  const buf = makeBuf(dur);
  const bp = new Biquad();
  let ph = 0;
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    // Double suction-cup pop + low grip rumble
    const pop1 = t < 0.08 ? Math.sin(TAU * lerp(180, 520, t / 0.08) * t) * Math.exp(-t * 36.0) : 0;
    const t2 = t - 0.055;
    const pop2 = t2 >= 0 ? Math.sin(TAU * lerp(240, 660, clamp(t2 / 0.07, 0, 1)) * t2) * Math.exp(-t2 * 30.0) * 0.85 : 0;
    ph += (TAU * lerp(130, 72, t / dur)) / SR;
    const grip = Math.sin(ph) * Math.exp(-t * 14.0) * 0.45;
    bp.set("bandpass", lerp(600, 1400, t / dur), 2.5);
    const wet = bp.process(rng() * 2 - 1) * Math.exp(-t * 24.0) * 0.55;
    buf[i] = softClip(pop1 + pop2 + grip + wet, 1.7);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 22, 0.20, 0.18), 0.001, 0.02));
}

function genSuctionPummel() {
  const rng = makeRng(1002);
  const dur = 0.185;
  const buf = makeBuf(dur);
  const bp = new Biquad();
  bp.set("bandpass", 1250, 2.2);
  let ph = 0;
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const f = lerp(260, 68, Math.pow(t / dur, 0.42));
    ph += (TAU * f) / SR;
    const punch = Math.sin(ph) * Math.exp(-t * 20.0) * 0.85;
    const suction = Math.sin(TAU * lerp(190, 610, Math.min(1, t / 0.065)) * t) * Math.exp(-t * 34.0) * 0.7;
    const slap = bp.process(rng() * 2 - 1) * Math.exp(-t * 44.0) * 1.3;
    buf[i] = softClip(punch + suction + slap, 2.0);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 20, 0.20, 0.18), 0.001, 0.018));
}

function genJetDash() {
  const rng = makeRng(1003);
  const dur = 0.22;
  const buf = makeBuf(dur);
  const bp = new Biquad();
  const lp = new Biquad();
  lp.set("lowpass", 1800, 0.7);
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const p = t / dur;
    bp.set("bandpass", lerp(240, 1180, Math.pow(p, 0.65)), 1.4);
    const n = rng() * 2 - 1;
    const env = Math.pow(Math.sin(p * Math.PI), 0.75);
    const jet = bp.process(n) * env * 1.15 + lp.process(n) * Math.exp(-t * 14.0) * 0.42;
    const bubble = Math.sin(TAU * (380 + p * 420 + Math.sin(t * 95) * 45) * t) * env * 0.18;
    buf[i] = softClip(jet + bubble, 1.5);
  }
  return normalize(applyFade(buf, 0.003, 0.02));
}

function genInkSplat() {
  const rng = makeRng(1004);
  const dur = 0.23;
  const buf = makeBuf(dur);
  const bp = new Biquad();
  let ph = 0;
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const p = t / dur;
    ph += (TAU * lerp(195, 58, Math.pow(p, 0.5))) / SR;
    bp.set("bandpass", lerp(980, 320, p), 2.1);
    const squelch = bp.process(rng() * 2 - 1) * (1 + 0.5 * Math.sin(t * 68)) * Math.exp(-t * 12.0) * 1.1;
    const body = Math.sin(ph) * Math.exp(-t * 16.0) * 0.62;
    buf[i] = softClip(squelch + body, 1.9);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 26, 0.24, 0.22), 0.002, 0.025));
}

function genInkSynergy() {
  const rng = makeRng(1005);
  const dur = 0.31;
  const buf = makeBuf(dur);
  const bp = new Biquad();
  let ph = 0;
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const p = t / dur;
    ph += (TAU * lerp(140, 480, Math.pow(p, 0.65))) / SR;
    bp.set("bandpass", lerp(420, 1800, p), 2.2);
    const surge = bp.process(rng() * 2 - 1) * Math.sin(p * Math.PI) * 0.9;
    const tone = (Math.sin(ph) * 0.5 + Math.sin(ph * 1.5) * 0.35 + Math.sin(ph * 2.0) * 0.2) * Math.exp(-t * 6.5);
    const sub = Math.sin(TAU * lerp(110, 48, p) * t) * Math.exp(-t * 10.0) * 0.65;
    buf[i] = softClip(surge + tone + sub, 1.8);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 34, 0.26, 0.24), 0.002, 0.03));
}

function genBubble() {
  const dur = 0.165;
  const buf = makeBuf(dur);
  const pops = [
    { t0: 0.0, f0: 290, f1: 740, amp: 0.72 },
    { t0: 0.045, f0: 410, f1: 980, amp: 0.55 },
    { t0: 0.085, f0: 520, f1: 1220, amp: 0.40 },
  ];
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    let s = 0;
    for (const pop of pops) {
      const dt = t - pop.t0;
      if (dt >= 0 && dt < 0.075) {
        const p = dt / 0.075;
        const f = lerp(pop.f0, pop.f1, p * p);
        s += Math.sin(TAU * f * dt) * Math.sin(p * Math.PI) * pop.amp;
      }
    }
    buf[i] = softClip(s, 1.3);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 22, 0.20, 0.18), 0.002, 0.02));
}

function genParry() {
  const rng = makeRng(1007);
  const dur = 0.31;
  const buf = makeBuf(dur);
  const hpSpark = new Biquad();
  hpSpark.set("highpass", 7200, 0.9);
  // Crisp 44.1 kHz metallic parry shimmer harmonics (fundamental up through 9.4 kHz + 12.5 kHz)
  const freqs = [784.0, 1174.66, 1567.98, 2349.32, 3135.96, 4698.64, 6271.93, 9397.27, 12543.85];
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    let ring = 0;
    for (let k = 0; k < freqs.length; k++) {
      ring += Math.sin(TAU * freqs[k] * t) * Math.exp(-t * (6.2 + k * 2.1)) * (0.46 / (1 + k * 0.72));
    }
    const steelSpark = hpSpark.process(rng() * 2 - 1) * Math.exp(-t * 62.0) * 0.65;
    const lock = Math.sin(TAU * lerp(360, 82, Math.min(1, t * 14)) * t) * Math.exp(-t * 22.0) * 0.62;
    buf[i] = softClip(ring * 1.45 + steelSpark + lock, 1.75);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 28, 0.28, 0.22), 0.001, 0.04));
}

function genClash() {
  const rng = makeRng(1008);
  const dur = 0.34;
  const buf = makeBuf(dur);
  const bp = new Biquad();
  bp.set("bandpass", 1900, 1.9);
  const bpSpark = new Biquad();
  bpSpark.set("bandpass", 9400, 1.3);
  let subPh = 0;
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    subPh += (TAU * lerp(180, 48, Math.pow(t / dur, 0.4))) / SR;
    const n = rng() * 2 - 1;
    const sub = Math.sin(subPh) * Math.exp(-t * 9.5) * 0.90;
    const clang =
      (Math.sin(TAU * 620 * t) +
        Math.sin(TAU * 945 * t) * 0.8 +
        Math.sin(TAU * 1480 * t) * 0.55 +
        Math.sin(TAU * 3180 * t) * 0.34 +
        Math.sin(TAU * 6420 * t) * 0.22 +
        Math.sin(TAU * 9840 * t) * 0.14) *
      Math.exp(-t * 8.2) *
      0.42;
    const burst = bp.process(n) * Math.exp(-t * 22.0) * 1.3 + bpSpark.process(n) * Math.exp(-t * 44.0) * 0.95;
    buf[i] = softClip(sub + clang + burst, 2.2);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 34, 0.28, 0.25), 0.001, 0.04));
}

function genGuardCrush() {
  const rng = makeRng(1009);
  const dur = 0.37;
  const buf = makeBuf(dur);
  const bp = new Biquad();
  bp.set("bandpass", 1400, 1.3);
  const hpGlass = new Biquad();
  hpGlass.set("highpass", 6200, 0.9);
  const lp = new Biquad();
  lp.set("lowpass", 650, 0.8);
  let ph = 0;
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    ph += (TAU * lerp(110, 44, Math.pow(t / dur, 0.38))) / SR;
    const n = rng() * 2 - 1;
    const burstEnv = Math.exp(-t * 11.0) * (0.7 + 0.5 * Math.max(0, Math.sin(t * 78)));
    const crack = bp.process(n) * burstEnv * 1.35;
    const crystal = hpGlass.process(n) * Math.exp(-t * 24.0) * (0.75 + 0.45 * Math.max(0, Math.sin(t * 130))) * 0.95;
    const drop = Math.sin(ph) * Math.exp(-t * 7.0) * 0.92;
    const rumble = lp.process(n) * Math.exp(-t * 8.5) * 0.55;
    buf[i] = softClip(crack + crystal + drop + rumble, 2.3);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 40, 0.30, 0.25), 0.001, 0.05));
}

function genWallBounce() {
  const rng = makeRng(1010);
  const dur = 0.25;
  const buf = makeBuf(dur);
  const lp = new Biquad();
  lp.set("lowpass", 520, 0.9);
  let ph = 0;
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    ph += (TAU * lerp(138, 38, Math.pow(t / dur, 0.42))) / SR;
    const slam = Math.sin(ph) * Math.exp(-t * 12.0) * 0.92;
    const crumble = lp.process(rng() * 2 - 1) * Math.exp(-t * 10.5) * 0.85;
    buf[i] = softClip(slam + crumble, 2.1);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 36, 0.26, 0.24), 0.001, 0.03));
}

function genWallBreakBoom() {
  const rng = makeRng(1011);
  const dur = 0.68;
  const buf = makeBuf(dur);
  const lpRumble = new Biquad();
  lpRumble.set("lowpass", 360, 0.8);
  const bpShatter = new Biquad();
  bpShatter.set("bandpass", 1250, 1.0);
  const hpDebris = new Biquad();
  hpDebris.set("highpass", 4600, 0.9);
  const debrisTimes = [0.0, 0.032, 0.075, 0.13, 0.195, 0.28];
  let ph = 0;
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const p = t / dur;
    ph += (TAU * lerp(136, 28, Math.pow(p, 0.30))) / SR;
    const n = rng() * 2 - 1;
    let debEnv = 0;
    for (let k = 0; k < debrisTimes.length; k++) {
      const dt = t - debrisTimes[k];
      if (dt >= 0) debEnv += Math.exp(-dt * (26 + k * 5)) * (1.0 - k * 0.12);
    }
    const sub = Math.sin(ph) * Math.exp(-t * 4.2) * 1.05;
    const shatter = bpShatter.process(n) * (Math.exp(-t * 8.0) + debEnv * 0.55) * 1.18;
    const crisp = hpDebris.process(n) * debEnv * 0.82;
    const torrent = lpRumble.process(n) * Math.sin(clamp(p * 1.7, 0, 1) * Math.PI) * 0.90;
    const rocks = (Math.sin(TAU * 420 * t) + Math.sin(TAU * 680 * t) * 0.45) * Math.exp(-t * 15.0) * 0.34;
    buf[i] = softClip(sub + shatter + crisp + torrent + rocks, 2.45);
  }
  return normalize(applyFade(addStudioExciter(addUnderwaterBody(buf, 52, 0.35, 0.32), 1.65, 5200, 0.18), 0.001, 0.085));
}

function genPillarShatter() {
  const rng = makeRng(1012);
  const dur = 0.42;
  const buf = makeBuf(dur);
  const bp = new Biquad();
  bp.set("bandpass", 880, 1.2);
  const lp = new Biquad();
  lp.set("lowpass", 420, 0.9);
  const hits = [0.0, 0.065, 0.135, 0.21];
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const n = rng() * 2 - 1;
    let env = 0;
    for (let k = 0; k < hits.length; k++) {
      const dt = t - hits[k];
      if (dt >= 0) env += Math.exp(-dt * (20 + k * 4)) * (1.0 - k * 0.18);
    }
    const stone = bp.process(n) * env * 0.9 + lp.process(n) * Math.exp(-t * 6.0) * 0.6;
    const thud = Math.sin(TAU * lerp(140, 42, t / dur) * t) * Math.exp(-t * 7.5) * 0.55;
    buf[i] = softClip(stone + thud, 2.0);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 38, 0.28, 0.24), 0.001, 0.05));
}

function genSuperBurst() {
  const rng = makeRng(1013);
  const dur = 0.52;
  const buf = makeBuf(dur);
  const bp = new Biquad();
  let subPh = 0;
  let leadPh = 0;
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const p = t / dur;
    subPh += (TAU * lerp(190, 38, Math.pow(p, 0.45))) / SR;
    leadPh += (TAU * lerp(220, 660, Math.pow(p, 0.72))) / SR;
    bp.set("bandpass", lerp(320, 2200, p), 1.6);
    const subDrop = Math.sin(subPh) * Math.exp(-t * 5.2) * 0.88;
    const sweep = bp.process(rng() * 2 - 1) * Math.sin(p * Math.PI) * 0.75;
    const chord = (Math.sin(leadPh) + Math.sin(leadPh * 1.25) * 0.6 + Math.sin(leadPh * 1.5) * 0.5) * Math.exp(-t * 4.5) * 0.36;
    buf[i] = softClip(subDrop + sweep + chord, 2.1);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 44, 0.32, 0.28), 0.002, 0.06));
}

function genKoFinish() {
  const rng = makeRng(1014);
  const dur = 0.82;
  const buf = makeBuf(dur);
  const lp = new Biquad();
  lp.set("lowpass", 520, 0.75);
  const bp = new Biquad();
  bp.set("bandpass", 1580, 1.25);
  const hpAir = new Biquad();
  hpAir.set("highpass", 6200, 0.85);
  let subPh = 0;
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const p = t / dur;
    subPh += (TAU * lerp(185, 26, Math.pow(p, 0.28))) / SR;
    const n = rng() * 2 - 1;
    const impact = Math.sin(subPh) * Math.exp(-t * 3.5) * 1.12;
    const crack = bp.process(n) * (Math.exp(-t * 18.0) + (t > 0.022 ? Math.exp(-(t - 0.022) * 28.0) * 0.55 : 0.0)) * 1.42;
    const shockAir = hpAir.process(n) * Math.exp(-t * 38.0) * 0.88;
    const boom = lp.process(n) * Math.exp(-t * 4.2) * 0.82;
    const bell = (Math.sin(TAU * 220 * t) + Math.sin(TAU * 330 * t) * 0.55 + Math.sin(TAU * 440 * t) * 0.28) * Math.exp(-t * 4.8) * 0.26;
    buf[i] = softClip(impact + crack + shockAir + boom + bell, 2.5);
  }
  return normalize(applyFade(addStudioExciter(addUnderwaterBody(buf, 62, 0.36, 0.32), 1.7, 5400, 0.18), 0.001, 0.10));
}

function genCounterHit() {
  const rng = makeRng(1015);
  const dur = 0.25;
  const buf = makeBuf(dur);
  const hp = new Biquad();
  hp.set("highpass", 5800, 0.9);
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const ping =
      (Math.sin(TAU * 1046.5 * t) * 0.52 +
        Math.sin(TAU * 1396.9 * t) * 0.44 +
        Math.sin(TAU * 2093.0 * t) * 0.32 +
        Math.sin(TAU * 4186.0 * t) * 0.22 +
        Math.sin(TAU * 8372.0 * t) * 0.14) *
      Math.exp(-t * 11.5);
    const snap = hp.process(rng() * 2 - 1) * Math.exp(-t * 68.0) * 1.15;
    const punch = Math.sin(TAU * lerp(140, 54, Math.min(1, t * 10)) * t) * Math.exp(-t * 20.0) * 0.72;
    buf[i] = softClip(ping + snap + punch, 1.9);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 24, 0.22, 0.18), 0.001, 0.03));
}

function genLand() {
  const rng = makeRng(1016);
  const dur = 0.14;
  const buf = makeBuf(dur);
  const lp = new Biquad();
  lp.set("lowpass", 420, 0.8);
  let ph = 0;
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    ph += (TAU * lerp(112, 42, Math.pow(t / dur, 0.45))) / SR;
    const thud = Math.sin(ph) * Math.exp(-t * 24.0) * 0.78;
    const silt = lp.process(rng() * 2 - 1) * Math.exp(-t * 18.0) * 0.55;
    buf[i] = softClip(thud + silt, 1.6);
  }
  return normalize(applyFade(buf, 0.002, 0.02), 0.82);
}

function genFightGong() {
  const dur = 0.50;
  const buf = makeBuf(dur);
  const partials = [
    { f: 110, a: 0.7, d: 3.4 },
    { f: 164.8, a: 0.5, d: 4.1 },
    { f: 229.0, a: 0.42, d: 5.0 },
    { f: 349.0, a: 0.30, d: 6.2 },
    { f: 521.0, a: 0.22, d: 8.5 },
  ];
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    let s = 0;
    for (const p of partials) {
      s += Math.sin(TAU * p.f * t) * Math.exp(-t * p.d) * p.a;
    }
    const swell = Math.min(1, t / 0.012);
    buf[i] = softClip(s * swell, 1.8);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 48, 0.30, 0.26), 0.002, 0.08));
}

function genRoundBell() {
  const dur = 0.46;
  const buf = makeBuf(dur);
  const partials = [
    { f: 523.25, a: 0.65, d: 4.5 },
    { f: 1046.5, a: 0.45, d: 6.0 },
    { f: 1567.98, a: 0.32, d: 7.5 },
    { f: 2093.0, a: 0.22, d: 10.0 },
  ];
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    let s = 0;
    for (const p of partials) {
      s += Math.sin(TAU * p.f * t) * Math.exp(-t * p.d) * p.a;
    }
    buf[i] = softClip(s * Math.min(1, t / 0.004), 1.5);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 36, 0.26, 0.22), 0.001, 0.08));
}

function genRage() {
  const rng = makeRng(1019);
  const dur = 0.38;
  const buf = makeBuf(dur);
  const bp = new Biquad();
  let ph = 0;
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const p = t / dur;
    ph += (TAU * lerp(88, 280, Math.pow(p, 0.7))) / SR;
    bp.set("bandpass", lerp(240, 1400, p), 1.6);
    const roar = bp.process(rng() * 2 - 1) * Math.sin(p * Math.PI) * 0.95;
    const tone = (Math.sin(ph) + Math.sin(ph * 1.5) * 0.45) * Math.sin(p * Math.PI) * 0.55;
    buf[i] = softClip(roar + tone, 2.2);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 38, 0.28, 0.24), 0.003, 0.04));
}

function genBurst() {
  const rng = makeRng(1020);
  const dur = 0.36;
  const buf = makeBuf(dur);
  const lp = new Biquad();
  lp.set("lowpass", 1200, 0.7);
  let ph = 0;
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const p = t / dur;
    ph += (TAU * lerp(240, 46, Math.pow(p, 0.38))) / SR;
    const shock = Math.sin(ph) * Math.exp(-t * 8.5) * 0.92;
    const splash = lp.process(rng() * 2 - 1) * Math.exp(-t * 9.5) * 0.85;
    const ring = Math.sin(TAU * lerp(580, 1480, p) * t) * Math.exp(-t * 10.0) * 0.35;
    buf[i] = softClip(shock + splash + ring, 2.2);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 34, 0.26, 0.24), 0.001, 0.04));
}

function genTaunt() {
  const dur = 0.19;
  const buf = makeBuf(dur);
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const pop1 = t < 0.07 ? Math.sin(TAU * lerp(280, 680, t / 0.07) * t) * Math.sin((t / 0.07) * Math.PI) * 0.7 : 0;
    const dt = t - 0.08;
    const pop2 = dt >= 0 && dt < 0.08 ? Math.sin(TAU * lerp(360, 880, dt / 0.08) * dt) * Math.sin((dt / 0.08) * Math.PI) * 0.8 : 0;
    buf[i] = softClip(pop1 + pop2, 1.3);
  }
  return normalize(applyFade(buf, 0.002, 0.02), 0.84);
}

// =========================================================================
// 3. SEVEN LAYERED ELEMENTAL IMPACT LAYERS (44.1 kHz Full-Spectrum Detail)
// =========================================================================

function genElemElectric() {
  const rng = makeRng(2001);
  const dur = 0.19;
  const buf = makeBuf(dur);
  const hpMid = new Biquad();
  hpMid.set("highpass", 2200, 1.0);
  const bpCrack = new Biquad();
  bpCrack.set("bandpass", 10800, 1.2);
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const n = rng() * 2 - 1;
    // Crisp 6–16 kHz electric crackle harmonics + high-voltage plasma FM arc
    const fm = Math.sin(TAU * 480 * t + Math.sin(TAU * 145 * t) * 4.8) * Math.exp(-t * 15.0) * 0.48;
    const hiArc = Math.sin(TAU * 4200 * t + Math.sin(TAU * 780 * t) * 3.2) * Math.exp(-t * 22.0) * 0.34;
    const spark = rng() > 0.84 ? (rng() * 2 - 1) * 1.55 : 0;
    const crackle = (spark + hpMid.process(n) * 0.48 + bpCrack.process(n) * 1.15) * Math.exp(-t * 12.5);
    buf[i] = softClip(fm + hiArc + crackle, 2.15);
  }
  return normalize(applyFade(buf, 0.001, 0.02), 0.88);
}

function genElemFire() {
  const rng = makeRng(2002);
  const dur = 0.22;
  const buf = makeBuf(dur);
  const bp = new Biquad();
  const hpSizzle = new Biquad();
  hpSizzle.set("highpass", 6400, 0.9);
  const lp = new Biquad();
  lp.set("lowpass", 650, 0.7);
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const p = t / dur;
    bp.set("bandpass", lerp(950, 320, p), 1.0);
    const n = rng() * 2 - 1;
    const env = Math.sin(Math.min(1, p * 1.15) * Math.PI);
    const sizzle = hpSizzle.process(n) * (rng() > 0.72 ? 1.2 : 0.45) * Math.exp(-t * 11.0) * 0.58;
    const whoosh = bp.process(n) * env * 1.05 + lp.process(n) * Math.exp(-t * 9.0) * 0.68;
    buf[i] = softClip(whoosh + sizzle, 1.9);
  }
  return normalize(applyFade(buf, 0.002, 0.025), 0.88);
}

function genElemWater() {
  const rng = makeRng(2003);
  const dur = 0.21;
  const buf = makeBuf(dur);
  const bp = new Biquad();
  const bpSpray = new Biquad();
  bpSpray.set("bandpass", 8800, 1.3);
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const p = t / dur;
    bp.set("bandpass", lerp(640, 1850, p), 1.8);
    const n = rng() * 2 - 1;
    const splash = bp.process(n) * Math.exp(-t * 12.0) * 1.1;
    const spray = bpSpray.process(n) * Math.exp(-t * 22.0) * 0.82;
    const drop = Math.sin(TAU * lerp(280, 680, p) * t) * Math.exp(-t * 18.0) * 0.42;
    buf[i] = softClip(splash + spray + drop, 1.65);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 22, 0.22, 0.20), 0.002, 0.02));
}

function genElemEarth() {
  const rng = makeRng(2004);
  const dur = 0.25;
  const buf = makeBuf(dur);
  const lp = new Biquad();
  lp.set("lowpass", 440, 1.0);
  const bp = new Biquad();
  bp.set("bandpass", 920, 1.8);
  const bpGrit = new Biquad();
  bpGrit.set("bandpass", 6400, 1.4);
  let subPh = 0;
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const n = rng() * 2 - 1;
    subPh += (TAU * lerp(82, 44, t / dur)) / SR;
    const crunch = lp.process(n) * Math.exp(-t * 10.0) * 1.15 + bp.process(n) * Math.exp(-t * 18.0) * 0.65;
    const grit = bpGrit.process(n) * Math.exp(-t * 32.0) * 0.62;
    const thud = Math.sin(subPh) * Math.exp(-t * 12.0) * 0.85;
    buf[i] = softClip(crunch + grit + thud, 2.05);
  }
  return normalize(applyFade(buf, 0.001, 0.03), 0.88);
}

function genElemAir() {
  const rng = makeRng(2005);
  const dur = 0.19;
  const buf = makeBuf(dur);
  const bp = new Biquad();
  const bpRazor = new Biquad();
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const p = t / dur;
    bp.set("bandpass", lerp(1900, 580, p), 2.6);
    bpRazor.set("bandpass", lerp(11200, 5200, p), 1.8);
    const n = rng() * 2 - 1;
    const slice = bp.process(n) * Math.sin(p * Math.PI) * 1.15 + bpRazor.process(n) * Math.sin(p * Math.PI) * 0.65;
    const whistle = Math.sin(TAU * lerp(1350, 620, p) * t) * Math.sin(p * Math.PI) * 0.18;
    buf[i] = softClip(slice + whistle, 1.55);
  }
  return normalize(applyFade(buf, 0.002, 0.02), 0.82);
}

function genElemInk() {
  const rng = makeRng(2006);
  const dur = 0.21;
  const buf = makeBuf(dur);
  const bp = new Biquad();
  const bpSheen = new Biquad();
  bpSheen.set("bandpass", 7200, 1.6);
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const p = t / dur;
    bp.set("bandpass", lerp(780, 260, p), 2.4);
    const n = rng() * 2 - 1;
    const vis = bp.process(n) * Math.exp(-t * 11.5) * 1.15;
    const sheen = bpSheen.process(n) * Math.exp(-t * 28.0) * 0.55;
    const sub = Math.sin(TAU * lerp(135, 50, p) * t) * Math.exp(-t * 13.0) * 0.60;
    buf[i] = softClip(vis + sheen + sub, 1.9);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 28, 0.24, 0.22), 0.002, 0.025));
}

function genElemVoid() {
  const rng = makeRng(2007);
  const dur = 0.28;
  const buf = makeBuf(dur);
  const bp = new Biquad();
  bp.set("bandpass", 520, 3.0);
  const bpEther = new Biquad();
  bpEther.set("bandpass", 8400, 2.2);
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const p = t / dur;
    const n = rng() * 2 - 1;
    const drone = (Math.sin(TAU * 68 * t) + Math.sin(TAU * 102.5 * t) * 0.65) * Math.sin(p * Math.PI) * 0.68;
    const shimmer = (Math.sin(TAU * lerp(620, 310, p) * t + Math.sin(TAU * 14 * t) * 1.8) * 0.34 + Math.sin(TAU * lerp(5800, 3200, p) * t) * 0.12) * Math.exp(-t * 6.5);
    const haze = bp.process(n) * Math.exp(-t * 9.0) * 0.52 + bpEther.process(n) * Math.exp(-t * 14.0) * 0.42;
    buf[i] = softClip(drone + shimmer + haze, 1.9);
  }
  return normalize(applyFade(addUnderwaterBody(buf, 44, 0.32, 0.28), 0.003, 0.04));
}

// =========================================================================
// 4. STYLIZED AQUATIC FIGHTER VOCALIZATIONS (3 Archetypes x 4 Actions)
// =========================================================================

function genVocal(seed, baseF0, f1Mult, dur, formants, vibratoHz, breathAmt, kind) {
  const rng = makeRng(seed);
  const buf = makeBuf(dur);
  const b1 = new Biquad();
  const b2 = new Biquad();
  const bBreath = new Biquad();
  bBreath.set("bandpass", formants[1] * 1.2, 1.5);
  let ph = 0;
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const p = t / dur;
    let pitchCurve;
    let env;
    if (kind === "attack") {
      pitchCurve = lerp(baseF0 * 1.15, baseF0 * f1Mult, Math.pow(p, 0.55));
      env = Math.min(1, p / 0.08) * Math.pow(1 - p, 1.25);
    } else if (kind === "super") {
      pitchCurve = lerp(baseF0 * 0.92, baseF0 * f1Mult * 1.32, Math.sin(p * Math.PI * 0.85));
      env = Math.min(1, p / 0.07) * Math.pow(1 - Math.max(0, (p - 0.55) / 0.45), 1.15);
    } else if (kind === "hurt") {
      pitchCurve = lerp(baseF0 * 1.22, baseF0 * 0.68, Math.pow(p, 0.5));
      env = Math.min(1, p / 0.06) * Math.pow(1 - p, 1.55);
    } else {
      // victory call
      pitchCurve = lerp(baseF0 * 0.95, baseF0 * f1Mult * 1.25, Math.min(1, p * 1.4));
      env = Math.min(1, p / 0.09) * Math.pow(1 - Math.max(0, (p - 0.58) / 0.42), 1.1);
    }
    const vib = Math.sin(TAU * vibratoHz * t) * baseF0 * 0.025;
    ph += (TAU * (pitchCurve + vib)) / SR;
    // Rich harmonic glottal source + airy 44.1 kHz studio breath sheen
    const src =
      Math.sin(ph) * 0.52 +
      Math.sin(ph * 2) * 0.27 +
      Math.sin(ph * 3) * 0.14 +
      Math.sin(ph * 4) * 0.08 +
      Math.sin(ph * 5) * 0.04 +
      bBreath.process(rng() * 2 - 1) * breathAmt;
    b1.set("bandpass", formants[0] * (0.94 + 0.12 * Math.sin(p * Math.PI)), 3.2);
    b2.set("bandpass", formants[1] * (0.92 + 0.16 * p), 3.6);
    const voiced = b1.process(src) * 1.4 + b2.process(src) * 0.85 + src * 0.18;
    buf[i] = softClip(voiced * env, 1.65);
  }
  return normalize(applyFade(addStudioExciter(addUnderwaterBody(buf, 26, 0.20, 0.18), 1.5, 5800, 0.16), 0.004, 0.03), 0.84);
}

// =========================================================================
// 5. FOUR SEAMLESS UNDERWATER STAGE AMBIENCE LOOPS (~5.5s)
// =========================================================================

function genAmbience(stageId) {
  const rng = makeRng(4000 + stageId * 77);
  const rawSec = 6.15; // minus 0.65s circular crossfade => 5.50s seamless loop
  const buf = makeBuf(rawSec);
  const lpBed = new Biquad();
  const bpCurrent = new Biquad();
  const bpAccent = new Biquad();

  if (stageId === 0) {
    // Coral Reef: warm sunlit current murmur + gentle micro-bubbles
    lpBed.set("lowpass", 340, 0.7);
    bpAccent.set("bandpass", 1450, 4.0);
    for (let i = 0; i < buf.length; i++) {
      const t = i / SR;
      const swell = 0.72 + 0.28 * Math.sin(TAU * (t / 5.5) * 2.0);
      bpCurrent.set("bandpass", 280 + 110 * Math.sin(TAU * (t / 5.5)), 1.4);
      const n = rng() * 2 - 1;
      const bed = lpBed.process(n) * 0.48 + bpCurrent.process(n) * 0.34 * swell;
      const shimmer = Math.sin(TAU * 220 * t) * 0.025 + Math.sin(TAU * 330 * t) * 0.015;
      const bProb = rng() < 0.0005 ? (rng() * 0.4 + 0.2) : 0;
      const bub = bpAccent.process(bProb) * 0.45;
      buf[i] = softClip(bed + shimmer + bub, 1.2);
    }
  } else if (stageId === 1) {
    // Sunken Temple: cavernous stone resonance + soft ancient low hum
    lpBed.set("lowpass", 260, 0.8);
    bpAccent.set("bandpass", 920, 5.5);
    for (let i = 0; i < buf.length; i++) {
      const t = i / SR;
      const n = rng() * 2 - 1;
      const swell = 0.65 + 0.35 * Math.sin(TAU * (t / 5.5));
      bpCurrent.set("bandpass", 190 + 60 * Math.cos(TAU * (t / 5.5) * 2.0), 2.2);
      const bed = lpBed.process(n) * 0.52 + bpCurrent.process(n) * 0.30 * swell;
      const drone = (Math.sin(TAU * 82.4 * t) * 0.06 + Math.sin(TAU * 123.5 * t) * 0.035) * swell;
      const drip = (Math.abs((t % 1.85) - 0.5) < 0.03) ? Math.sin(TAU * lerp(720, 1280, ((t % 1.85) - 0.47) / 0.06) * t) * 0.06 : 0;
      buf[i] = softClip(bed + drone + drip, 1.2);
    }
  } else if (stageId === 2) {
    // Abyssal Trench: deep ocean pressure + distant whale-like harmonic
    lpBed.set("lowpass", 180, 0.9);
    for (let i = 0; i < buf.length; i++) {
      const t = i / SR;
      const p = t / 5.5;
      const n = rng() * 2 - 1;
      const swell = 0.68 + 0.32 * Math.sin(TAU * p);
      bpCurrent.set("bandpass", 130 + 45 * Math.sin(TAU * p), 1.8);
      const bed = lpBed.process(n) * 0.64 + bpCurrent.process(n) * 0.25 * swell;
      const sub = Math.sin(TAU * 55 * t) * 0.09 * swell;
      // Soft distant whale-song glide between 1.6s..3.6s
      let whale = 0;
      const wt = t - 1.5;
      if (wt > 0 && wt < 2.1) {
        const wp = wt / 2.1;
        whale = Math.sin(TAU * lerp(195, 138, wp) * wt) * Math.sin(wp * Math.PI) * 0.07;
      }
      buf[i] = softClip(bed + sub + whale, 1.25);
    }
  } else {
    // Kraken's Throne: ominous sub-rumble + pulsing hydrothermal draft
    lpBed.set("lowpass", 220, 0.95);
    for (let i = 0; i < buf.length; i++) {
      const t = i / SR;
      const p = t / 5.5;
      const n = rng() * 2 - 1;
      const pulse = 0.60 + 0.40 * Math.sin(TAU * p * 2.0);
      bpCurrent.set("bandpass", 160 + 80 * Math.sin(TAU * p), 1.6);
      const bed = lpBed.process(n) * 0.60 + bpCurrent.process(n) * 0.34 * pulse;
      const sub = (Math.sin(TAU * 46.25 * t) * 0.11 + Math.sin(TAU * 69.3 * t) * 0.06) * pulse;
      buf[i] = softClip(bed + sub, 1.35);
    }
  }

  return normalize(makeSeamlessLoop(buf, 0.65), 0.72);
}

// =========================================================================
// 6. THREE MUSICAL STINGERS (44.1 kHz Studio Harmonics & Sub-Weight)
// =========================================================================

function genStingerSuper() {
  const rng = makeRng(5001);
  const dur = 0.64;
  const buf = makeBuf(dur);
  const hpShimmer = new Biquad();
  hpShimmer.set("highpass", 6800, 0.8);
  const chord = [146.83, 220.0, 293.66, 369.99, 440.0, 587.33]; // D major power brass stab
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const att = Math.min(1, t / 0.014);
    const dec = Math.exp(-t * 3.6);
    let s = 0;
    for (let k = 0; k < chord.length; k++) {
      const f = chord[k];
      s += (Math.sin(TAU * f * t) * 0.52 + Math.sin(TAU * f * 2 * t) * 0.25 + Math.sin(TAU * f * 3 * t) * 0.12 + Math.sin(TAU * f * 4 * t) * 0.06) / chord.length;
    }
    const sub = Math.sin(TAU * lerp(84, 44, Math.min(1, t * 3.0)) * t) * Math.exp(-t * 4.8) * 0.78;
    const shimmer = hpShimmer.process(rng() * 2 - 1) * Math.exp(-t * 9.0) * 0.28;
    buf[i] = softClip((s * 1.48 + sub + shimmer) * att * dec, 1.9);
  }
  return normalize(applyFade(addStudioExciter(addUnderwaterBody(buf, 42, 0.28, 0.26), 1.6, 5600, 0.18), 0.002, 0.08));
}

function genStingerWallBreak() {
  const rng = makeRng(5002);
  const dur = 0.60;
  const buf = makeBuf(dur);
  const lp = new Biquad();
  lp.set("lowpass", 650, 0.8);
  const hpAir = new Biquad();
  hpAir.set("highpass", 6400, 0.9);
  const notes = [
    { t0: 0.0, f: 196.0 },
    { t0: 0.09, f: 293.66 },
    { t0: 0.17, f: 392.0 },
  ];
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const n = rng() * 2 - 1;
    let s = 0;
    for (const nt of notes) {
      const dt = t - nt.t0;
      if (dt >= 0) {
        s += (Math.sin(TAU * nt.f * dt) + Math.sin(TAU * nt.f * 2 * dt) * 0.35 + Math.sin(TAU * nt.f * 3 * dt) * 0.16) * Math.exp(-dt * 4.5) * 0.42;
      }
    }
    const boom = lp.process(n) * Math.exp(-t * 8.0) * 0.58 + hpAir.process(n) * Math.exp(-t * 18.0) * 0.38;
    buf[i] = softClip(s + boom, 1.9);
  }
  return normalize(applyFade(addStudioExciter(addUnderwaterBody(buf, 46, 0.30, 0.26), 1.6, 5600, 0.16), 0.001, 0.08));
}

function genStingerKo() {
  const rng = makeRng(5003);
  const dur = 0.86;
  const buf = makeBuf(dur);
  const hpAir = new Biquad();
  hpAir.set("highpass", 6600, 0.85);
  const chord = [73.42, 110.0, 146.83, 220.0]; // Dramatic deep D minor/fifth cadence
  for (let i = 0; i < buf.length; i++) {
    const t = i / SR;
    const att = Math.min(1, t / 0.008);
    const dec = Math.exp(-t * 2.5);
    let s = 0;
    for (const f of chord) {
      s += (Math.sin(TAU * f * t) * 0.58 + Math.sin(TAU * f * 2 * t) * 0.24 + Math.sin(TAU * f * 3 * t) * 0.12) * 0.32;
    }
    const sub = Math.sin(TAU * lerp(86, 40, Math.min(1, t * 2.0)) * t) * Math.exp(-t * 3.2) * 0.84;
    const chime = (Math.sin(TAU * 440 * t) * 0.16 + Math.sin(TAU * 1760 * t) * 0.09) * Math.exp(-t * 4.2);
    const crash = hpAir.process(rng() * 2 - 1) * Math.exp(-t * 14.0) * 0.30;
    buf[i] = softClip((s + sub + chime + crash) * att * dec, 2.0);
  }
  return normalize(applyFade(addStudioExciter(addUnderwaterBody(buf, 60, 0.34, 0.30), 1.65, 5800, 0.16), 0.001, 0.12));
}

// =========================================================================
// BUILD ALL ASSETS
// =========================================================================

const jobs = [
  // Multi-variant core combat
  ["light_hit_1.wav", () => genLightHit(11, 1.00, 1450)],
  ["light_hit_2.wav", () => genLightHit(12, 1.08, 1680)],
  ["light_hit_3.wav", () => genLightHit(13, 0.93, 1280)],
  ["heavy_hit_1.wav", () => genHeavyHit(21, 1.00, 1180)],
  ["heavy_hit_2.wav", () => genHeavyHit(22, 1.07, 1340)],
  ["heavy_hit_3.wav", () => genHeavyHit(23, 0.94, 1020)],
  ["block_1.wav", () => genBlock(31, 1.00)],
  ["block_2.wav", () => genBlock(32, 1.10)],
  ["block_3.wav", () => genBlock(33, 0.92)],
  ["whiff_1.wav", () => genWhiff(41, 640, 210)],
  ["whiff_2.wav", () => genWhiff(42, 760, 260)],

  // Signature octopus & fighting-game foley
  ["grapple.wav", genGrapple],
  ["suction_pummel.wav", genSuctionPummel],
  ["jet_dash.wav", genJetDash],
  ["ink_splat.wav", genInkSplat],
  ["ink_synergy.wav", genInkSynergy],
  ["bubble.wav", genBubble],
  ["parry.wav", genParry],
  ["clash.wav", genClash],
  ["guard_crush.wav", genGuardCrush],
  ["wall_bounce.wav", genWallBounce],
  ["wall_break_boom.wav", genWallBreakBoom],
  ["pillar_shatter.wav", genPillarShatter],
  ["super_burst.wav", genSuperBurst],
  ["ko_finish.wav", genKoFinish],
  ["counter_hit.wav", genCounterHit],
  ["land.wav", genLand],
  ["fight_gong.wav", genFightGong],
  ["round_bell.wav", genRoundBell],
  ["rage.wav", genRage],
  ["burst.wav", genBurst],
  ["taunt.wav", genTaunt],

  // Elemental layers
  ["elem_electric.wav", genElemElectric],
  ["elem_fire.wav", genElemFire],
  ["elem_water.wav", genElemWater],
  ["elem_earth.wav", genElemEarth],
  ["elem_air.wav", genElemAir],
  ["elem_ink.wav", genElemInk],
  ["elem_void.wav", genElemVoid],

  // Fighter vocalizations (heavy / agile / ethereal)
  ["voc_heavy_attack.wav", () => genVocal(301, 108, 0.78, 0.24, [380, 920], 5.5, 0.32, "attack")],
  ["voc_heavy_super.wav", () => genVocal(302, 98, 1.08, 0.44, [420, 980], 6.5, 0.38, "super")],
  ["voc_heavy_hurt.wav", () => genVocal(303, 120, 0.70, 0.22, [340, 860], 4.5, 0.28, "hurt")],
  ["voc_heavy_victory.wav", () => genVocal(304, 106, 1.18, 0.46, [440, 1040], 6.0, 0.22, "victory")],

  ["voc_agile_attack.wav", () => genVocal(311, 210, 0.85, 0.19, [560, 1520], 6.5, 0.28, "attack")],
  ["voc_agile_super.wav", () => genVocal(312, 195, 1.24, 0.38, [640, 1680], 7.5, 0.32, "super")],
  ["voc_agile_hurt.wav", () => genVocal(313, 235, 0.72, 0.18, [520, 1340], 5.0, 0.24, "hurt")],
  ["voc_agile_victory.wav", () => genVocal(314, 215, 1.28, 0.40, [680, 1740], 6.8, 0.18, "victory")],

  ["voc_ethereal_attack.wav", () => genVocal(321, 290, 0.92, 0.22, [680, 1860], 7.5, 0.22, "attack")],
  ["voc_ethereal_super.wav", () => genVocal(322, 260, 1.32, 0.42, [740, 2020], 8.2, 0.26, "super")],
  ["voc_ethereal_hurt.wav", () => genVocal(323, 310, 0.74, 0.20, [620, 1640], 6.2, 0.20, "hurt")],
  ["voc_ethereal_victory.wav", () => genVocal(324, 280, 1.35, 0.44, [760, 2100], 7.8, 0.15, "victory")],

  // Underwater stage ambience loops
  ["amb_stage_0.wav", () => genAmbience(0)],
  ["amb_stage_1.wav", () => genAmbience(1)],
  ["amb_stage_2.wav", () => genAmbience(2)],
  ["amb_stage_3.wav", () => genAmbience(3)],

  // Musical stingers
  ["stinger_super.wav", genStingerSuper],
  ["stinger_wall_break.wav", genStingerWallBreak],
  ["stinger_ko.wav", genStingerKo],
];

const announcerFiles = [
  "ann_round_1.wav",
  "ann_round_2.wav",
  "ann_final_round.wav",
  "ann_fight.wav",
  "ann_ko.wav",
  "ann_wall_break.wav",
  "ann_super.wav",
  "ann_victory.wav",
  "ann_counter.wav",
  "ann_clash.wav",
  "ann_guard_crush.wav",
  "ann_perfect.wav",
  "ann_first_strike.wav",
  "ann_dramatic_finish.wav",
];

let totalBytes = 0;
for (const [name, fn] of jobs) {
  const res = writeWav(name, fn());
  totalBytes += res.bytes;
}

let annMastered = 0;
let annSkipped = 0;
for (const annName of announcerFiles) {
  const res = masterAnnouncerWav(annName);
  if (res) {
    totalBytes += res.bytes;
    if (res.skipped) annSkipped++;
    else annMastered++;
  }
}
console.log(
  `Generated ${jobs.length} Foley/ambience/stinger WAVs + mastered ${annMastered} (${annSkipped} already ${SR} Hz) announcer WAVs in ${OUT_DIR} (${(totalBytes / 1024 / 1024).toFixed(2)} MB raw PCM @ ${SR} Hz before QOA).`
);
