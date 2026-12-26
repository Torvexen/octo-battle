import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const OUT_DIR = path.resolve(__dirname, "..", "assets", "music");
const SR = 44100;
const TAU = Math.PI * 2;

// Deterministic PRNG for noise, snare wires, shaker, and hats
function makeRng(seed = 1337) {
  let s = seed >>> 0;
  return () => {
    s = (s * 1664525 + 1013904223) >>> 0;
    return s / 4294967296;
  };
}

function midiToFreq(m) {
  return 440.0 * Math.pow(2.0, (m - 69) / 12.0);
}

// Note helper: "C4", "F#3", "Bb4", "Eb5"
const NOTE_SEMI = {
  C: 0, "C#": 1, Db: 1, D: 2, "D#": 3, Eb: 3, E: 4, F: 5, "F#": 6, Gb: 6,
  G: 7, "G#": 8, Ab: 8, A: 9, "A#": 10, Bb: 10, B: 11,
};
function n2f(name) {
  if (typeof name === "number") return name;
  if (!name || name === "-" || name === ".") return 0;
  const match = /^([A-G][#b]?)(-?\d)$/.exec(name);
  if (!match) throw new Error(`Invalid note: ${name}`);
  const semi = NOTE_SEMI[match[1]];
  const oct = parseInt(match[2], 10);
  return midiToFreq((oct + 1) * 12 + semi);
}

// Band-limited additive saw / square (prevents harsh aliasing at 24kHz)
function bandSaw(phase, freq, maxH = 12) {
  let sum = 0;
  const nyq = SR * 0.45;
  const lim = Math.min(maxH, Math.max(1, Math.floor(nyq / Math.max(freq, 20))));
  for (let k = 1; k <= lim; k++) {
    const sign = k % 2 === 1 ? 1 : -1;
    sum += (sign * Math.sin(phase * k)) / k;
  }
  return sum * 0.62;
}

function bandSquare(phase, freq, maxH = 11) {
  let sum = 0;
  const nyq = SR * 0.45;
  const lim = Math.min(maxH, Math.max(1, Math.floor(nyq / Math.max(freq, 20))));
  for (let k = 1; k <= lim; k += 2) {
    sum += Math.sin(phase * k) / k;
  }
  return sum * 0.78;
}

class StudioBus {
  constructor(bpm, loopBars, tailBars = 2, seed = 42) {
    this.bpm = bpm;
    this.beatDur = 60.0 / bpm;
    this.barDur = this.beatDur * 4.0;
    this.stepDur = this.beatDur * 0.25; // 16th note
    this.loopBars = loopBars;
    this.tailBars = tailBars;
    this.loopSamples = Math.round(loopBars * this.barDur * SR);
    this.totalSamples = this.loopSamples + Math.round(tailBars * this.barDur * SR);
    this.rng = makeRng(seed);

    this.dryL = new Float32Array(this.totalSamples);
    this.dryR = new Float32Array(this.totalSamples);
    this.revL = new Float32Array(this.totalSamples);
    this.revR = new Float32Array(this.totalSamples);
    this.dlyL = new Float32Array(this.totalSamples);
    this.dlyR = new Float32Array(this.totalSamples);
  }

  barToSample(barFloat) {
    return Math.round(barFloat * this.barDur * SR);
  }

  stepToSample(stepFloat) {
    return Math.round(stepFloat * this.stepDur * SR);
  }

  addSample(idx, val, pan = 0, revSend = 0.2, dlySend = 0.0) {
    if (idx < 0 || idx >= this.totalSamples) return;
    const p = Math.max(-1, Math.min(1, pan));
    const gL = Math.cos((p + 1) * Math.PI * 0.25);
    const gR = Math.sin((p + 1) * Math.PI * 0.25);
    const l = val * gL;
    const r = val * gR;
    this.dryL[idx] += l;
    this.dryR[idx] += r;
    if (revSend > 0) {
      this.revL[idx] += l * revSend;
      this.revR[idx] += r * revSend;
    }
    if (dlySend > 0) {
      this.dlyL[idx] += l * dlySend;
      this.dlyR[idx] += r * dlySend;
    }
  }

  // ---- Instruments ----

  // 1. Warm Analog Stereo Pad / Supersaw with resonant filter sweep
  playPadChord(startStep, durSteps, notes, {
    gain = 0.16, attack = 0.18, release = 0.35,
    cutoff0 = 900, cutoff1 = 2200, res = 0.25,
    detune = 0.0045, rev = 0.45, panCenter = 0.0, choir = false,
  } = {}) {
    const freqs = notes.map(n2f).filter((f) => f > 0);
    if (!freqs.length) return;
    const s0 = this.stepToSample(startStep);
    const nSamp = Math.max(64, this.stepToSample(durSteps));
    const atkS = Math.max(1, Math.round(attack * SR));
    const relS = Math.max(1, Math.round(release * SR));

    const ph1 = new Float64Array(freqs.length);
    const ph2 = new Float64Array(freqs.length);
    const ph3 = new Float64Array(freqs.length);
    let lpL = 0, bpL = 0, lpR = 0, bpR = 0;

    for (let i = 0; i < nSamp; i++) {
      const idx = s0 + i;
      if (idx >= this.totalSamples) break;
      const t = i / nSamp;
      let env = 1.0;
      if (i < atkS) env = i / atkS;
      else if (i > nSamp - relS) env = Math.max(0, (nSamp - i) / relS);
      env = Math.pow(env, 1.15);

      const cut = cutoff0 + (cutoff1 - cutoff0) * Math.sin(t * Math.PI);
      const fCoef = Math.min(0.65, (2.0 * Math.sin((Math.PI * cut) / SR)));
      const q = 1.0 - res;

      let rawL = 0, rawR = 0;
      for (let v = 0; v < freqs.length; v++) {
        const f = freqs[v];
        ph1[v] += (TAU * f) / SR;
        ph2[v] += (TAU * f * (1 + detune)) / SR;
        ph3[v] += (TAU * f * (1 - detune)) / SR;
        if (choir) {
          const vib = Math.sin((i / SR) * 5.2 * TAU + v) * 0.015;
          const v1 = Math.sin(ph1[v] + vib) * 0.55 + Math.sin(ph1[v] * 2 + vib) * 0.25 + Math.sin(ph1[v] * 3) * 0.14;
          const v2 = Math.sin(ph2[v] + vib) * 0.55 + Math.sin(ph2[v] * 2) * 0.25;
          const v3 = Math.sin(ph3[v] - vib) * 0.55 + Math.sin(ph3[v] * 2) * 0.25;
          rawL += v1 * 0.4 + v2 * 0.6;
          rawR += v1 * 0.4 + v3 * 0.6;
        } else {
          const s1 = bandSaw(ph1[v], f, 8);
          const s2 = bandSaw(ph2[v], f, 8);
          const s3 = bandSaw(ph3[v], f, 8);
          rawL += s1 * 0.45 + s2 * 0.55;
          rawR += s1 * 0.45 + s3 * 0.55;
        }
      }
      const norm = (gain / Math.sqrt(freqs.length)) * env;
      // State-variable LP
      const hpL = rawL * norm - lpL - q * bpL;
      bpL += fCoef * hpL;
      lpL += fCoef * bpL;

      const hpR = rawR * norm - lpR - q * bpR;
      bpR += fCoef * hpR;
      lpR += fCoef * bpR;

      const pL = panCenter - 0.35;
      const pR = panCenter + 0.35;
      this.addSample(idx, lpL, pL, rev, 0.0);
      this.addSample(idx, lpR, pR, rev, 0.0);
    }
  }

  // 2. FM Bell / Rhodes / Steel-Pan / Marimba / Harp / Organ
  playFM(startStep, durSteps, note, {
    gain = 0.20, modRatio = 2.0, modIndex = 2.2, modDecay = 4.5,
    decay = 2.4, bright = 0.4, pan = 0.0, rev = 0.28, dly = 0.0,
    attack = 0.005, vibAmt = 0.0, organ = false,
  } = {}) {
    const f = n2f(note);
    if (f <= 0) return;
    const s0 = this.stepToSample(startStep);
    const nSamp = Math.max(32, this.stepToSample(durSteps) + Math.round(0.08 * SR));
    const atkS = Math.max(1, Math.round(attack * SR));
    const relS = Math.max(16, Math.round(0.05 * SR));
    let phC = 0, phM = 0;

    for (let i = 0; i < nSamp; i++) {
      const idx = s0 + i;
      if (idx >= this.totalSamples) break;
      const tSec = i / SR;
      let env = i < atkS ? i / atkS : Math.exp(-tSec * decay);
      if (organ) {
        env = i < atkS ? i / atkS : 0.85;
      }
      if (i > nSamp - relS) env *= Math.max(0, (nSamp - i) / relS);

      const vib = vibAmt > 0 ? Math.sin(tSec * 5.6 * TAU) * vibAmt * Math.min(1, tSec * 2.5) : 0;
      phC += (TAU * f * (1 + vib)) / SR;
      phM += (TAU * f * modRatio) / SR;

      let out;
      if (organ) {
        out = (Math.sin(phC) * 0.55 + Math.sin(phC * 2) * 0.30 + Math.sin(phC * 3) * 0.22 + Math.sin(phC * 4) * 0.14);
      } else {
        const mEnv = modIndex * Math.exp(-tSec * modDecay);
        const c1 = Math.sin(phC + mEnv * Math.sin(phM));
        const c2 = Math.sin(phC * 2.0) * bright * Math.exp(-tSec * (modDecay * 1.4));
        out = c1 * 0.82 + c2 * 0.32;
      }
      this.addSample(idx, out * env * gain, pan, rev, dly);
    }
  }

  // 3. Karplus-Strong Plucked String (Bass, Koto, Surf Guitar, Slap Bass)
  playPluck(startStep, durSteps, note, {
    gain = 0.28, damp = 0.42, bright = 0.85, slap = false,
    pan = 0.0, rev = 0.14, dly = 0.0, subBoost = 0.35,
  } = {}) {
    const f = n2f(note);
    if (f <= 20) return;
    const s0 = this.stepToSample(startStep);
    const nSamp = Math.max(64, this.stepToSample(durSteps) + Math.round(0.06 * SR));
    const delayLen = Math.max(4, Math.round(SR / f));
    const ring = new Float32Array(delayLen);
    for (let k = 0; k < delayLen; k++) {
      const noise = (this.rng() * 2 - 1) * bright;
      const body = Math.sin((k / delayLen) * TAU) * (slap ? 0.55 : 0.35);
      ring[k] = noise * 0.72 + body;
    }
    let ptr = 0;
    let prev = 0;
    let subPh = 0;
    const relS = Math.round(0.04 * SR);

    for (let i = 0; i < nSamp; i++) {
      const idx = s0 + i;
      if (idx >= this.totalSamples) break;
      const cur = ring[ptr];
      const nextPtr = (ptr + 1) % delayLen;
      const lp = (cur * (1 - damp) + ring[nextPtr] * damp) * (slap ? 0.996 : 0.994);
      // subtle DC leak & slap harmonic twang
      ring[ptr] = lp * 0.998 + (lp - prev) * (slap ? 0.03 : 0.0);
      prev = cur;
      ptr = nextPtr;

      subPh += (TAU * f) / SR;
      const sub = Math.sin(subPh) * subBoost * Math.exp((-i / SR) * 2.8);
      let env = i > nSamp - relS ? Math.max(0, (nSamp - i) / relS) : 1.0;
      const click = i < 40 ? (1 - i / 40) * (slap ? 0.45 : 0.15) * (this.rng() * 2 - 1) : 0;
      this.addSample(idx, (cur * 0.78 + sub + click) * gain * env, pan, rev, dly);
    }
  }

  // 4. Double-Tracked Stereo Metal Power Chord Guitar
  playPowerChord(startStep, durSteps, rootNote, {
    gain = 0.24, drive = 3.8, palmMute = false, rev = 0.18, dly = 0.0,
  } = {}) {
    const f0 = n2f(rootNote);
    if (f0 <= 20) return;
    const f5 = f0 * 1.4983;
    const f8 = f0 * 2.0;
    const s0 = this.stepToSample(startStep);
    const nSamp = Math.max(32, this.stepToSample(durSteps));
    const decayRate = palmMute ? 11.0 : 1.8;
    let ph0L = 0, ph5L = 0, ph8L = 0;
    let ph0R = 0, ph5R = 0, ph8R = 0;
    let cabL = 0, cabR = 0;
    const relS = Math.round(0.03 * SR);

    for (let i = 0; i < nSamp; i++) {
      const idx = s0 + i;
      if (idx >= this.totalSamples) break;
      const tSec = i / SR;
      let env = Math.min(1, tSec * 120) * Math.exp(-tSec * decayRate);
      if (i > nSamp - relS) env *= Math.max(0, (nSamp - i) / relS);

      ph0L += (TAU * f0 * 0.9982) / SR;
      ph5L += (TAU * f5 * 0.9985) / SR;
      ph8L += (TAU * f8 * 0.9990) / SR;

      ph0R += (TAU * f0 * 1.0018) / SR;
      ph5R += (TAU * f5 * 1.0015) / SR;
      ph8R += (TAU * f8 * 1.0010) / SR;

      const rawL = bandSaw(ph0L, f0, 10) * 0.65 + bandSaw(ph5L, f5, 8) * 0.50 + bandSaw(ph8L, f8, 6) * 0.30;
      const rawR = bandSaw(ph0R, f0, 10) * 0.65 + bandSaw(ph5R, f5, 8) * 0.50 + bandSaw(ph8R, f8, 6) * 0.30;

      // Asymmetric tube overdrive + cabinet lowpass ~3.4kHz
      const odL = Math.tanh(rawL * drive + 0.12) - 0.11;
      const odR = Math.tanh(rawR * drive + 0.12) - 0.11;
      cabL = cabL * 0.48 + odL * 0.52;
      cabR = cabR * 0.48 + odR * 0.52;

      this.addSample(idx, cabL * env * gain, -0.78, rev, dly);
      this.addSample(idx, cabR * env * gain, 0.78, rev, dly);
    }
  }

  // 5. Breathy Shakuhachi / Mystic Temple Flute (or Heroic Lead Brass when brass=true)
  playWind(startStep, durSteps, note, {
    gain = 0.24, pan = 0.0, rev = 0.38, dly = 0.18, brass = false, prevNote = null,
  } = {}) {
    const f1 = n2f(note);
    if (f1 <= 20) return;
    const f0 = prevNote ? n2f(prevNote) || f1 : f1;
    const s0 = this.stepToSample(startStep);
    const nSamp = Math.max(48, this.stepToSample(durSteps) + Math.round(0.04 * SR));
    const atkS = Math.round((brass ? 0.055 : 0.065) * SR);
    const relS = Math.round(0.07 * SR);
    let ph = 0, breathLp = 0;

    for (let i = 0; i < nSamp; i++) {
      const idx = s0 + i;
      if (idx >= this.totalSamples) break;
      const tSec = i / SR;
      const glideT = Math.min(1, tSec / 0.05);
      const curF = f0 + (f1 - f0) * glideT;
      const vib = Math.sin(tSec * 5.4 * TAU) * (brass ? 0.006 : 0.011) * Math.min(1, tSec * 3.0);
      ph += (TAU * curF * (1 + vib)) / SR;

      let env = i < atkS ? i / atkS : 1.0 - Math.min(0.28, tSec * 0.18);
      if (i > nSamp - relS) env *= Math.max(0, (nSamp - i) / relS);

      let tone;
      if (brass) {
        const brightEnv = 0.45 + 0.55 * Math.min(1, tSec * 14.0);
        tone = (bandSaw(ph, curF, 10) * 0.72 + Math.sin(ph) * 0.35) * brightEnv;
      } else {
        const breath = (this.rng() * 2 - 1);
        breathLp = breathLp * 0.72 + breath * 0.28;
        const chi = breathLp * (0.24 * Math.exp(-tSec * 9.0) + 0.07);
        tone = Math.sin(ph) * 0.72 + Math.sin(ph * 2) * 0.20 + Math.sin(ph * 3) * 0.08 + chi;
      }
      this.addSample(idx, tone * env * gain, pan, rev, dly);
    }
  }

  // 6. Resonant Lead Synth / Acid 303 / Guitar Shred Lead
  playSynthLead(startStep, durSteps, note, {
    gain = 0.22, pan = 0.0, rev = 0.24, dly = 0.22,
    cutoff0 = 3600, cutoff1 = 900, res = 0.38, squareMix = 0.35,
    drive = 1.4, slideFrom = null, vib = 0.012, legatoRelease = 0.05,
  } = {}) {
    const f1 = n2f(note);
    if (f1 <= 20) return;
    const f0 = slideFrom ? (n2f(slideFrom) || f1) : f1;
    const s0 = this.stepToSample(startStep);
    const nSamp = Math.max(32, this.stepToSample(durSteps) + Math.round(0.03 * SR));
    const atkS = Math.max(1, Math.round(0.008 * SR));
    const relS = Math.max(16, Math.round(legatoRelease * SR));
    let ph = 0, lp = 0, bp = 0;

    for (let i = 0; i < nSamp; i++) {
      const idx = s0 + i;
      if (idx >= this.totalSamples) break;
      const tSec = i / SR;
      const fGlide = f0 + (f1 - f0) * Math.min(1, tSec / 0.045);
      const v = Math.sin(tSec * 5.8 * TAU) * vib * Math.min(1, tSec * 3.5);
      const f = fGlide * (1 + v);
      ph += (TAU * f) / SR;

      let env = i < atkS ? i / atkS : Math.exp(-tSec * 1.4);
      if (i > nSamp - relS) env *= Math.max(0, (nSamp - i) / relS);

      const raw = bandSaw(ph, f, 12) * (1 - squareMix) + bandSquare(ph, f, 9) * squareMix;
      const cut = cutoff1 + (cutoff0 - cutoff1) * Math.exp(-tSec * 7.5);
      const fc = Math.min(0.75, 2 * Math.sin((Math.PI * cut) / SR));
      const hp = raw - lp - (1 - res) * bp;
      bp += fc * hp;
      lp += fc * bp;

      const out = drive > 1.01 ? Math.tanh(lp * drive) / Math.tanh(drive) : lp;
      this.addSample(idx, out * env * gain, pan, rev, dly);
    }
  }

  // 7. Synth Bass / Reese Bass / Sub Bass
  playBass(startStep, durSteps, note, {
    gain = 0.30, reese = false, drive = 1.3, cutoff = 1100, decay = 2.6,
  } = {}) {
    const f = n2f(note);
    if (f <= 18) return;
    const s0 = this.stepToSample(startStep);
    const nSamp = Math.max(32, this.stepToSample(durSteps));
    const relS = Math.round(0.025 * SR);
    let ph1 = 0, ph2 = 0, lp = 0;

    for (let i = 0; i < nSamp; i++) {
      const idx = s0 + i;
      if (idx >= this.totalSamples) break;
      const tSec = i / SR;
      let env = Math.min(1, tSec * 160) * (reese ? 1.0 : Math.exp(-tSec * decay) * 0.65 + 0.35);
      if (i > nSamp - relS) env *= Math.max(0, (nSamp - i) / relS);

      ph1 += (TAU * f) / SR;
      ph2 += (TAU * f * (reese ? 1.0075 : 1.0)) / SR;

      let raw;
      if (reese) {
        const cutMod = cutoff * (0.55 + 0.45 * Math.sin(tSec * 2.8 * TAU));
        const alpha = Math.min(0.65, (TAU * cutMod) / SR);
        const sawSum = (bandSaw(ph1, f, 10) + bandSaw(ph2, f, 10)) * 0.5;
        lp = lp + alpha * (sawSum - lp);
        raw = Math.tanh((lp + Math.sin(ph1) * 0.42) * drive);
      } else {
        const sub = Math.sin(ph1) * 0.68;
        const punch = bandSaw(ph1, f, 6) * Math.exp(-tSec * 8.0) * 0.48;
        const alpha = Math.min(0.65, (TAU * cutoff) / SR);
        lp = lp + alpha * (punch - lp);
        raw = Math.tanh((sub + lp) * drive);
      }
      this.addSample(idx, raw * env * gain, 0, 0.04, 0.0);
    }
  }

  // 8. Studio Drum Kit (Kick, Snare, Hat, OpenHat, Crash, Taiko, Tom, Woodblock, Rim)
  playDrum(step, kind, { gain = 1.0, pan = 0.0, pitch = 1.0 } = {}) {
    const s0 = this.stepToSample(step);
    if (kind === "kick") {
      const n = Math.round(0.28 * SR);
      let ph = 0;
      for (let i = 0; i < n; i++) {
        const idx = s0 + i;
        if (idx >= this.totalSamples) break;
        const t = i / SR;
        const f = (46 + 135 * Math.exp(-t * 36)) * pitch;
        ph += (TAU * f) / SR;
        const body = Math.sin(ph) * Math.exp(-t * 8.5);
        const click = (i < 45 ? (1 - i / 45) * 0.35 : 0) * Math.sin((i / SR) * 2200 * TAU);
        this.addSample(idx, Math.tanh((body + click) * 1.25) * 0.42 * gain, 0, 0.05, 0);
      }
    } else if (kind === "snare" || kind === "ghost_snare") {
      const gScale = kind === "ghost_snare" ? 0.34 : 1.0;
      const n = Math.round(0.22 * SR);
      let ph = 0, hpPrev = 0, nPrev = 0;
      for (let i = 0; i < n; i++) {
        const idx = s0 + i;
        if (idx >= this.totalSamples) break;
        const t = i / SR;
        const f = (135 + 115 * Math.exp(-t * 42)) * pitch;
        ph += (TAU * f) / SR;
        const tone = Math.sin(ph) * Math.exp(-t * 19.0) * 0.55;
        const nz = this.rng() * 2 - 1;
        const hp = 0.82 * (hpPrev + nz - nPrev);
        hpPrev = hp;
        nPrev = nz;
        const wire = hp * Math.exp(-t * 14.0) * 0.72;
        this.addSample(idx, (tone + wire) * 0.36 * gain * gScale, pan, 0.24 * gScale, 0);
      }
    } else if (kind === "hat" || kind === "open_hat" || kind === "ride") {
      const dur = kind === "hat" ? 0.065 : (kind === "ride" ? 0.36 : 0.24);
      const decay = kind === "hat" ? 48.0 : (kind === "ride" ? 9.5 : 13.0);
      const n = Math.round(dur * SR);
      const freqs = kind === "ride"
        ? [380, 620, 910, 1430, 2110, 3290]
        : [1950, 2680, 3420, 4190, 5210, 6840];
      let hp = 0, prev = 0;
      for (let i = 0; i < n; i++) {
        const idx = s0 + i;
        if (idx >= this.totalSamples) break;
        const t = i / SR;
        let metal = (this.rng() * 2 - 1) * 0.55;
        for (let m = 0; m < freqs.length; m++) {
          metal += (Math.sin(t * freqs[m] * TAU) >= 0 ? 1 : -1) * 0.14;
        }
        const h = 0.85 * (hp + metal - prev);
        hp = h;
        prev = metal;
        const env = Math.exp(-t * decay);
        const lv = (kind === "hat" ? 0.12 : 0.15) * gain;
        this.addSample(idx, h * env * lv, pan, kind === "hat" ? 0.12 : 0.32, 0);
      }
    } else if (kind === "crash") {
      const n = Math.round(1.35 * SR);
      let hp = 0, prev = 0;
      for (let i = 0; i < n; i++) {
        const idx = s0 + i;
        if (idx >= this.totalSamples) break;
        const t = i / SR;
        const nz = (this.rng() * 2 - 1) + Math.sin(t * 1720 * TAU) * 0.22 + Math.sin(t * 2890 * TAU) * 0.18;
        const h = 0.88 * (hp + nz - prev);
        hp = h;
        prev = nz;
        const env = Math.min(1, t * 90) * Math.exp(-t * 2.6);
        this.addSample(idx, h * env * 0.19 * gain, pan, 0.45, 0);
      }
    } else if (kind === "taiko") {
      const n = Math.round(0.65 * SR);
      let ph = 0;
      for (let i = 0; i < n; i++) {
        const idx = s0 + i;
        if (idx >= this.totalSamples) break;
        const t = i / SR;
        const f = (48 + 92 * Math.exp(-t * 22)) * pitch;
        ph += (TAU * f) / SR;
        const skin = (Math.sin(ph) * 0.8 + Math.sin(ph * 1.58) * 0.25) * Math.exp(-t * 4.5);
        const strike = (this.rng() * 2 - 1) * Math.exp(-t * 36) * 0.35;
        this.addSample(idx, Math.tanh((skin + strike) * 1.3) * 0.44 * gain, pan, 0.36, 0);
      }
    } else if (kind === "tom") {
      const n = Math.round(0.32 * SR);
      let ph = 0;
      for (let i = 0; i < n; i++) {
        const idx = s0 + i;
        if (idx >= this.totalSamples) break;
        const t = i / SR;
        const f = (92 + 125 * Math.exp(-t * 24)) * pitch;
        ph += (TAU * f) / SR;
        const v = Math.sin(ph) * Math.exp(-t * 8.5) + (this.rng() * 2 - 1) * Math.exp(-t * 40) * 0.22;
        this.addSample(idx, v * 0.32 * gain, pan, 0.25, 0);
      }
    } else if (kind === "wood" || kind === "rim") {
      const n = Math.round(0.08 * SR);
      const baseF = kind === "wood" ? 960 * pitch : 460 * pitch;
      for (let i = 0; i < n; i++) {
        const idx = s0 + i;
        if (idx >= this.totalSamples) break;
        const t = i / SR;
        const v = (Math.sin(t * baseF * TAU) * 0.7 + Math.sin(t * baseF * 2.4 * TAU) * 0.3) * Math.exp(-t * 38);
        this.addSample(idx, v * 0.22 * gain, pan, 0.26, 0);
      }
    } else if (kind === "shaker") {
      const n = Math.round(0.065 * SR);
      let hp = 0, prev = 0;
      for (let i = 0; i < n; i++) {
        const idx = s0 + i;
        if (idx >= this.totalSamples) break;
        const t = i / SR;
        const nz = this.rng() * 2 - 1;
        const h = 0.80 * (hp + nz - prev);
        hp = h;
        prev = nz;
        const env = Math.sin(Math.min(1, t / 0.065) * Math.PI) * Math.exp(-t * 24.0);
        this.addSample(idx, h * env * 0.14 * gain, pan, 0.12, 0);
      }
    } else if (kind === "clap") {
      const n = Math.round(0.18 * SR);
      let hp = 0, prev = 0;
      for (let i = 0; i < n; i++) {
        const idx = s0 + i;
        if (idx >= this.totalSamples) break;
        const t = i / SR;
        const nz = this.rng() * 2 - 1;
        const h = 0.76 * (hp + nz - prev);
        hp = h;
        prev = nz;
        const bursts = (t < 0.012 ? 0.9 : 0) + (t >= 0.012 && t < 0.025 ? 0.85 : 0) + (t >= 0.025 ? Math.exp(-(t - 0.025) * 20.0) : 0);
        this.addSample(idx, h * bursts * 0.24 * gain, pan, 0.28, 0);
      }
    }
  }

  // ---- Studio Master FX (Ping-Pong Delay + 4-Comb/2-Allpass Stereo Reverb + Exact Loop Wrap) ----
  masterToStereoPCM(targetRms = 0.20) {
    const N = this.totalSamples;
    const L = new Float32Array(N);
    const R = new Float32Array(N);

    // 1. Tempo-synced Stereo Ping-Pong Delay (dotted 8th note)
    const dlySamples = Math.max(128, Math.round(this.beatDur * 0.75 * SR));
    const fb = 0.34;
    for (let i = 0; i < N; i++) {
      const tapL = i >= dlySamples ? L[i - dlySamples] : 0;
      const tapR = i >= dlySamples ? R[i - dlySamples] : 0;
      L[i] = this.dlyL[i] + tapR * fb;
      R[i] = this.dlyR[i] + tapL * fb;
    }

    // 2. Algorithmic Stereo Schroeder Reverb on rev + subtle delay spill (scaled by SR / 24000)
    const rScale = SR / 24000;
    const combLensL = [733, 907, 1087, 1277].map((n) => Math.round(n * rScale));
    const combLensR = [761, 941, 1117, 1303].map((n) => Math.round(n * rScale));
    const combGain = 0.72;
    const damp = 0.34;

    const combBufL = combLensL.map((len) => new Float32Array(len));
    const combBufR = combLensR.map((len) => new Float32Array(len));
    const combLpL = new Float32Array(4);
    const combLpR = new Float32Array(4);
    const combIdxL = new Int32Array(4);
    const combIdxR = new Int32Array(4);

    const apLen1 = Math.round(167 * rScale), apLen2 = Math.round(57 * rScale);
    const apBufL1 = new Float32Array(apLen1), apBufR1 = new Float32Array(apLen1 + 7);
    const apBufL2 = new Float32Array(apLen2), apBufR2 = new Float32Array(apLen2 + 5);
    let apIL1 = 0, apIR1 = 0, apIL2 = 0, apIR2 = 0;

    for (let i = 0; i < N; i++) {
      const inL = this.revL[i] + L[i] * 0.20;
      const inR = this.revR[i] + R[i] * 0.20;
      let accL = 0, accR = 0;
      for (let c = 0; c < 4; c++) {
        const yL = combBufL[c][combIdxL[c]];
        combLpL[c] = yL * (1 - damp) + combLpL[c] * damp;
        combBufL[c][combIdxL[c]] = inL + combLpL[c] * combGain;
        combIdxL[c] = (combIdxL[c] + 1) % combLensL[c];
        accL += yL;

        const yR = combBufR[c][combIdxR[c]];
        combLpR[c] = yR * (1 - damp) + combLpR[c] * damp;
        combBufR[c][combIdxR[c]] = inR + combLpR[c] * combGain;
        combIdxR[c] = (combIdxR[c] + 1) % combLensR[c];
        accR += yR;
      }

      // Allpass diffusion
      let vL = accL * 0.25;
      const buf1L = apBufL1[apIL1];
      apBufL1[apIL1] = vL + buf1L * 0.5;
      vL = buf1L - vL * 0.5;
      apIL1 = (apIL1 + 1) % apBufL1.length;

      const buf2L = apBufL2[apIL2];
      apBufL2[apIL2] = vL + buf2L * 0.5;
      vL = buf2L - vL * 0.5;
      apIL2 = (apIL2 + 1) % apBufL2.length;

      let vR = accR * 0.25;
      const buf1R = apBufR1[apIR1];
      apBufR1[apIR1] = vR + buf1R * 0.5;
      vR = buf1R - vR * 0.5;
      apIR1 = (apIR1 + 1) % apBufR1.length;

      const buf2R = apBufR2[apIR2];
      apBufR2[apIR2] = vR + buf2R * 0.5;
      vR = buf2R - vR * 0.5;
      apIR2 = (apIR2 + 1) % apBufR2.length;

      // Sum dry + delay + wet reverb
      L[i] = this.dryL[i] + L[i] * 0.55 + vL * 0.42;
      R[i] = this.dryR[i] + R[i] * 0.55 + vR * 0.42;
    }

    // 3. Exact seamless loop wrap-around: fold [loopSamples .. totalSamples) onto [0 .. tailSamples)
    const loopN = this.loopSamples;
    const outL = new Float32Array(loopN);
    const outR = new Float32Array(loopN);
    for (let i = 0; i < loopN; i++) {
      outL[i] = L[i];
      outR[i] = R[i];
    }
    for (let i = loopN; i < N; i++) {
      const k = (i - loopN) % loopN;
      // Smooth tail fade on the second half of tailBars so wrap never ends abruptly
      const tailFrac = (i - loopN) / Math.max(1, N - loopN);
      const tailWin = tailFrac > 0.75 ? Math.max(0, (1.0 - tailFrac) / 0.25) : 1.0;
      outL[k] += L[i] * tailWin;
      outR[k] += R[i] * tailWin;
    }

    // 4. Gentle 20Hz DC-blocker + RMS leveling + soft limiter
    let hpL = 0, hpR = 0, prevInL = 0, prevInR = 0;
    let sumSq = 0;
    for (let i = 0; i < loopN; i++) {
      hpL = 0.9945 * (hpL + outL[i] - prevInL);
      prevInL = outL[i];
      outL[i] = hpL;

      hpR = 0.9945 * (hpR + outR[i] - prevInR);
      prevInR = outR[i];
      outR[i] = hpR;

      sumSq += (hpL * hpL + hpR * hpR) * 0.5;
    }
    const rms = Math.sqrt(sumSq / loopN);
    const scale = rms > 0.001 ? Math.min(2.2, targetRms / rms) : 1.0;

    for (let i = 0; i < loopN; i++) {
      outL[i] = Math.tanh(outL[i] * scale * 0.96) * 0.94;
      outR[i] = Math.tanh(outR[i] * scale * 0.96) * 0.94;
    }

    // 5. Micro 2ms cross-splice smoothing at loop seam to guarantee zero click
    const fadeN = Math.min(48, Math.floor(loopN * 0.01));
    for (let i = 0; i < fadeN; i++) {
      const a = i / fadeN;
      outL[i] *= a;
      outR[i] *= a;
      outL[loopN - 1 - i] *= a;
      outR[loopN - 1 - i] *= a;
    }

    return { left: outL, right: outR, loopSamples: loopN };
  }
}

function writeStereoWav(filePath, pcm) {
  const { left, right, loopSamples } = pcm;
  const dataBytes = loopSamples * 4; // 2 channels * 2 bytes
  const buf = Buffer.allocUnsafe(44 + dataBytes);

  buf.write("RIFF", 0);
  buf.writeUInt32LE(36 + dataBytes, 4);
  buf.write("WAVE", 8);
  buf.write("fmt ", 12);
  buf.writeUInt32LE(16, 16); // PCM chunk size
  buf.writeUInt16LE(1, 20);  // AudioFormat = PCM
  buf.writeUInt16LE(2, 22);  // NumChannels = 2 (Stereo)
  buf.writeUInt32LE(SR, 24); // SampleRate
  buf.writeUInt32LE(SR * 4, 28); // ByteRate
  buf.writeUInt16LE(4, 32);  // BlockAlign
  buf.writeUInt16LE(16, 34); // BitsPerSample
  buf.write("data", 36);
  buf.writeUInt32LE(dataBytes, 40);

  let off = 44;
  for (let i = 0; i < loopSamples; i++) {
    const sL = Math.max(-32767, Math.min(32767, Math.round(left[i] * 32767)));
    const sR = Math.max(-32767, Math.min(32767, Math.round(right[i] * 32767)));
    buf.writeInt16LE(sL, off);
    buf.writeInt16LE(sR, off + 2);
    off += 4;
  }
  fs.writeFileSync(filePath, buf);
}

// Helper to schedule melody array [stepOffset, durSteps, noteName] within a bar
function schedulePhrase(bus, barStart, phrase, fn, extra = {}) {
  let prev = null;
  for (const [st, dur, note] of phrase) {
    if (note && note !== "-") {
      fn(barStart * 16 + st, dur, note, prev, extra);
      prev = note;
    } else {
      prev = null;
    }
  }
}

// ============================================================================
// TRACK 1: MAIN MENU ("Abyssal Horizon") - 104 BPM, 16 bars (~36.9s), Am -> F -> G -> Em
// ============================================================================
function buildMenuTitle() {
  const bus = new StudioBus(104, 16, 2, 101);
  const chords = [
    ["A2", "E3", "C4", "E4", "G4"], // Am7
    ["A2", "E3", "C4", "E4", "G4"],
    ["F2", "C3", "A3", "C4", "E4"], // Fmaj7
    ["G2", "D3", "B3", "D4", "E4"], // G6
    ["E2", "B2", "G3", "B3", "D4"], // Em7
    ["F2", "C3", "A3", "C4", "E4"], // Fmaj7
    ["D2", "A2", "F3", "C4", "E4"], // Dm9
    ["E2", "B2", "G#3", "D4", "E4"], // E7
  ];

  // 16 bars: 2 bars per progression slot in bars 0..7? Better: 1 bar per chord for 8 bars, repeated with variation in bars 8..15!
  const prog = [
    ["A2", ["A3", "C4", "E4", "G4"]],   // Am7
    ["A2", ["A3", "C4", "E4", "B4"]],   // Am9
    ["F2", ["A3", "C4", "E4", "G4"]],   // Fmaj9
    ["G2", ["B3", "D4", "E4", "G4"]],   // G6
    ["E2", ["G3", "B3", "D4", "F#4"]],  // Em9
    ["F2", ["A3", "C4", "E4", "A4"]],   // Fmaj7
    ["D2", ["F3", "A3", "C4", "E4"]],   // Dm9
    ["E2", ["G#3", "B3", "D4", "E4"]],  // E7
  ];

  const melA = [
    [0, 3, "E5"], [3, 3, "G5"], [6, 4, "A5"], [10, 6, "G5"],
    [0, 3, "E5"], [3, 3, "D5"], [6, 4, "C5"], [10, 6, "B4"],
    [0, 3, "C5"], [3, 3, "E5"], [6, 4, "G5"], [10, 6, "F5"],
    [0, 3, "E5"], [3, 3, "D5"], [6, 10, "B4"],
  ];
  const melB = [
    [0, 3, "G5"], [3, 3, "A5"], [6, 4, "B5"], [10, 6, "G5"],
    [0, 3, "A5"], [3, 3, "G5"], [6, 4, "E5"], [10, 6, "C5"],
    [0, 3, "D5"], [3, 3, "E5"], [6, 4, "F5"], [10, 6, "A5"],
    [0, 4, "G#5"], [4, 4, "E5"], [8, 8, "B4"],
  ];

  for (let b = 0; b < 16; b++) {
    const [bassN, padNotes] = prog[b % 8];
    const isB = b >= 8;
    // Pad swell every 2 bars or every bar smoothly
    bus.playPadChord(b * 16, 16, padNotes, {
      gain: isB ? 0.16 : 0.14, attack: 0.22, release: 0.35,
      cutoff0: 650, cutoff1: isB ? 2100 : 1650, res: 0.24, rev: 0.55,
    });

    // Glassy Rhodes chords on 1 and dotted-beat-3
    for (const s of [0, 6, 12]) {
      for (let v = 0; v < padNotes.length; v++) {
        bus.playFM(b * 16 + s, 5, padNotes[v], {
          gain: 0.055, modRatio: 1.0, modIndex: 1.4, modDecay: 4.5, decay: 2.2,
          pan: -0.35 + v * 0.22, rev: 0.36, dly: 0.15,
        });
      }
    }

    // Aquatic kalimba/harp stereo ping-pong arp in bars 4..15
    if (b >= 4) {
      for (let k = 0; k < 8; k++) {
        const arpNote = padNotes[(k + b) % padNotes.length];
        const f = n2f(arpNote) * (k % 2 === 1 ? 2.0 : 1.0);
        bus.playFM(b * 16 + k * 2, 2.5, f, {
          gain: isB ? 0.075 : 0.055, modRatio: 3.0, modIndex: 1.6, modDecay: 7.0,
          decay: 4.2, pan: (k % 2 === 0 ? -0.58 : 0.58), rev: 0.38, dly: 0.34,
        });
      }
    }

    // Warm tide sub-bass
    bus.playBass(b * 16, 10, bassN, { gain: 0.24, cutoff: 520, decay: 2.0 });
    bus.playBass(b * 16 + 10, 6, n2f(bassN) * 1.4983, { gain: 0.18, cutoff: 480, decay: 2.4 });

    // Soft lo-fi underwater drums (gentle on bars 0..3, groove enters bars 4..15)
    bus.playDrum(b * 16, "kick", { gain: 0.62 });
    if (b >= 4) {
      bus.playDrum(b * 16 + 10, "kick", { gain: 0.50 });
      bus.playDrum(b * 16 + 4, "rim", { gain: 0.65, pan: -0.2 });
      bus.playDrum(b * 16 + 12, "snare", { gain: 0.55, pan: 0.15 });
      for (let h = 0; h < 16; h += 2) {
        bus.playDrum(b * 16 + h, "hat", { gain: h % 4 === 2 ? 0.65 : 0.40, pan: 0.35 });
      }
    }
    if (b % 4 === 0 && b > 0) bus.playDrum(b * 16, "crash", { gain: 0.42, pan: -0.4 });
  }

  // Singing ocean bell-flute melody
  for (let i = 0; i < 4; i++) {
    schedulePhrase(bus, i, melA.slice(i * 4, i * 4 + 4), (st, dur, note, prev) => {
      bus.playWind(st, dur, note, { gain: 0.16, pan: 0.08, rev: 0.46, dly: 0.28, prevNote: prev });
    });
    schedulePhrase(bus, 4 + i, melB.slice(i * 4, i * 4 + 4), (st, dur, note, prev) => {
      bus.playWind(st, dur, note, { gain: 0.17, pan: -0.08, rev: 0.48, dly: 0.30, prevNote: prev });
    });
    schedulePhrase(bus, 8 + i, melA.slice(i * 4, i * 4 + 4), (st, dur, note, prev) => {
      bus.playSynthLead(st, dur, note, { gain: 0.14, pan: 0.12, rev: 0.38, dly: 0.30, cutoff0: 2600, cutoff1: 900, squareMix: 0.15, slideFrom: prev });
    });
    schedulePhrase(bus, 12 + i, melB.slice(i * 4, i * 4 + 4), (st, dur, note, prev) => {
      bus.playSynthLead(st, dur, note, { gain: 0.15, pan: -0.10, rev: 0.42, dly: 0.32, cutoff0: 2900, cutoff1: 950, squareMix: 0.20, slideFrom: prev });
      bus.playWind(st, dur, note, { gain: 0.11, pan: 0.12, rev: 0.45, prevNote: prev });
    });
  }

  return bus.masterToStereoPCM(0.18);
}

// ============================================================================
// TRACK 2: CHARACTER SELECT ("Choose Your Cephalopod!") - 124 BPM, 16 bars, Em Dorian Funk-Break
// ============================================================================
function buildMenuSelect() {
  const bus = new StudioBus(124, 16, 2, 202);
  const prog = [
    ["E2", ["E3", "G3", "B3", "D4"]],
    ["A2", ["G3", "A3", "C#4", "E4"]],
    ["C2", ["E3", "G3", "B3", "D4"]],
    ["B1", ["F#3", "A3", "D4", "F#4"]],
  ];
  const melBars = [
    [[0, 2, "E5"], [3, 2, "G5"], [6, 2, "A5"], [8, 3, "B5"], [12, 2, "A5"], [14, 2, "G5"]],
    [[0, 3, "E5"], [4, 2, "D5"], [6, 2, "E5"], [10, 3, "G5"], [14, 2, "F#5"]],
    [[0, 2, "E5"], [3, 2, "G5"], [6, 2, "B5"], [8, 4, "D6"], [12, 2, "B5"], [14, 2, "A5"]],
    [[0, 3, "G5"], [4, 2, "F#5"], [6, 2, "D5"], [8, 4, "E5"], [13, 3, "B4"]],
  ];
  const melAlt = [
    [[0, 2, "B5"], [2, 2, "A5"], [4, 2, "G5"], [6, 2, "E5"], [8, 3, "F#5"], [12, 4, "G5"]],
    [[0, 2, "A5"], [3, 2, "B5"], [6, 2, "C#6"], [8, 4, "A5"], [12, 2, "G5"], [14, 2, "F#5"]],
    [[0, 2, "E6"], [3, 2, "D6"], [6, 2, "B5"], [8, 3, "A5"], [12, 4, "G5"]],
    [[0, 3, "F#5"], [4, 2, "D5"], [6, 2, "E5"], [8, 4, "G5"], [12, 4, "F#5"]],
  ];

  for (let b = 0; b < 16; b++) {
    const [bassRoot, chNotes] = prog[b % 4];
    const bf = n2f(bassRoot);
    const secB = b >= 8;

    // Syncopated funk slap bass
    const bassSteps = [[0, 3, bf, false], [3, 2, bf * 2, true], [6, 2, bf * 1.498, false], [8, 3, bf, false], [11, 2, bf * 1.78, true], [14, 2, bf * 2, true]];
    for (const [st, dur, f, sl] of bassSteps) {
      bus.playPluck(b * 16 + st, dur, f, { gain: 0.29, slap: sl, bright: sl ? 0.95 : 0.72, damp: 0.40, subBoost: 0.42 });
    }

    // Jazzy electric-piano stabs
    for (const st of [2, 6, 10, 14]) {
      for (let v = 0; v < chNotes.length; v++) {
        bus.playFM(b * 16 + st, 2.2, chNotes[v], {
          gain: 0.065, modRatio: 2.0, modIndex: 2.2, modDecay: 7.0, decay: 6.0,
          pan: -0.45 + v * 0.30, rev: 0.24, dly: 0.14,
        });
      }
    }

    // Pad lift in Section B
    if (secB) {
      bus.playPadChord(b * 16, 16, chNotes, { gain: 0.11, attack: 0.10, cutoff0: 950, cutoff1: 2200, rev: 0.34 });
    }

    // Crisp breakbeat drums + bar 4/8/12/16 fills
    const isFill = (b % 4 === 3);
    bus.playDrum(b * 16 + 0, "kick");
    bus.playDrum(b * 16 + 7, "kick", { gain: 0.8 });
    bus.playDrum(b * 16 + 10, "kick");
    bus.playDrum(b * 16 + 4, "snare");
    bus.playDrum(b * 16 + 12, "snare");
    bus.playDrum(b * 16 + 9, "ghost_snare");
    for (let h = 0; h < 16; h += 2) {
      bus.playDrum(b * 16 + h, h === 14 ? "open_hat" : "hat", { gain: h % 4 === 2 ? 0.85 : 0.55, pan: 0.32 });
    }
    if (isFill) {
      bus.playDrum(b * 16 + 13, "tom", { pitch: 1.25, pan: -0.3 });
      bus.playDrum(b * 16 + 14, "tom", { pitch: 1.0, pan: 0.0 });
      bus.playDrum(b * 16 + 15, "tom", { pitch: 0.78, pan: 0.35 });
    }
    if (b % 8 === 0) bus.playDrum(b * 16, "crash", { gain: 0.55, pan: -0.45 });

    // Arcade brass + lead hook
    const phrase = secB ? melAlt[b % 4] : melBars[b % 4];
    schedulePhrase(bus, b, phrase, (st, dur, note, prev) => {
      bus.playSynthLead(st, dur, note, {
        gain: 0.18, pan: 0.08, rev: 0.22, dly: 0.24, cutoff0: 3400, cutoff1: 1100, squareMix: 0.30, slideFrom: prev,
      });
      if (secB && dur >= 3) {
        bus.playWind(st, dur, note, { gain: 0.13, brass: true, pan: -0.18, rev: 0.26, prevNote: prev });
      }
    });
  }
  return bus.masterToStereoPCM(0.21);
}

// ============================================================================
// TRACK 3: STAGE 0 CORAL REEF BASE ("Sunlit Reef Jam") - 124 BPM, 24 bars, C Major / Am Funk-Surf
// TRACK 4: STAGE 0 CORAL REEF CLIMAX ("Reef Riptide") - 142 BPM, 24 bars, D Minor Surf-Punk
// ============================================================================
function buildStage0(intense = false) {
  if (!intense) {
    const bus = new StudioBus(124, 24, 2, 303);
    const progA = [
      ["C2", ["C4", "E4", "G4", "B4"]],
      ["G1", ["B3", "D4", "G4", "B4"]],
      ["A1", ["C4", "E4", "A4", "C5"]],
      ["F1", ["A3", "C4", "F4", "A4"]],
    ];
    const progB = [
      ["D2", ["D4", "F4", "A4", "C5"]],
      ["G1", ["D4", "F4", "G4", "B4"]],
      ["E2", ["E4", "G4", "B4", "D5"]],
      ["A1", ["E4", "G4", "A4", "C#5"]],
    ];
    const progC = [
      ["F1", ["A3", "C4", "E4", "G4"]],
      ["G1", ["B3", "D4", "F4", "A4"]],
      ["E1", ["G3", "B3", "D4", "G4"]],
      ["A1", ["C4", "E4", "G4", "B4"]],
    ];
    const leadA = [
      [[0, 2, "C5"], [2, 2, "E5"], [4, 2, "G5"], [7, 2, "A5"], [9, 3, "G5"], [12, 2, "E5"], [14, 2, "G5"]],
      [[0, 2, "D5"], [2, 2, "E5"], [4, 2, "G5"], [6, 3, "E5"], [10, 3, "D5"], [13, 3, "B4"]],
      [[0, 2, "A4"], [2, 2, "C5"], [4, 2, "E5"], [7, 2, "F5"], [9, 3, "E5"], [12, 2, "C5"], [14, 2, "A4"]],
      [[0, 2, "F4"], [2, 2, "A4"], [4, 2, "C5"], [6, 2, "E5"], [8, 3, "D5"], [11, 2, "C5"], [13, 3, "B4"]],
    ];
    const leadB = [
      [[0, 2, "D5"], [2, 2, "F5"], [4, 3, "A5"], [8, 2, "G5"], [10, 2, "F5"], [12, 4, "E5"]],
      [[0, 2, "G5"], [2, 2, "A5"], [4, 3, "B5"], [8, 2, "A5"], [10, 2, "G5"], [12, 4, "F5"]],
      [[0, 2, "E5"], [2, 2, "G5"], [4, 3, "B5"], [8, 2, "D6"], [10, 2, "B5"], [12, 4, "A5"]],
      [[0, 2, "C#6"], [3, 2, "B5"], [6, 2, "A5"], [8, 3, "G5"], [12, 4, "E5"]],
    ];
    const leadC = [
      [[0, 3, "A5"], [3, 3, "G5"], [6, 2, "E5"], [8, 4, "C5"], [12, 2, "D5"], [14, 2, "E5"]],
      [[0, 2, "F5"], [2, 2, "G5"], [4, 3, "A5"], [8, 2, "B5"], [10, 3, "D6"], [13, 3, "B5"]],
      [[0, 2, "B5"], [3, 2, "A5"], [6, 2, "G5"], [8, 4, "E5"], [12, 4, "G5"]],
      [[0, 2, "A5"], [2, 2, "B5"], [4, 2, "C6"], [6, 2, "D6"], [8, 4, "E6"], [12, 4, "C6"]],
    ];
    for (let b = 0; b < 24; b++) {
      const sec = Math.floor(b / 8);
      const [bN, chNotes] = (sec === 0 ? progA : sec === 1 ? progB : progC)[b % 4];
      const bf = n2f(bN);
      const isFill = (b % 4 === 3);

      for (const [st, dur, mult, slap] of [[0, 3, 1, false], [3, 2, 2, true], [6, 2, 1.498, false], [8, 3, 1, false], [12, 2, 1.498, true], [14, 2, 2, true]]) {
        bus.playPluck(b * 16 + st, dur, bf * mult, { gain: 0.28, slap, bright: slap ? 0.95 : 0.72, damp: 0.38, subBoost: 0.42 });
      }
      for (const st of [2, 6, 10, 14]) {
        for (let v = 0; v < chNotes.length; v++) {
          bus.playPluck(b * 16 + st + v * 0.12, 2.0, chNotes[v], {
            gain: 0.08, bright: 0.90, damp: 0.35, pan: -0.46 + v * 0.30, rev: 0.20, subBoost: 0.0,
          });
        }
      }
      bus.playPadChord(b * 16, 16, chNotes, { gain: sec === 2 ? 0.13 : 0.10, attack: 0.12, cutoff0: 900, cutoff1: sec === 2 ? 2300 : 1850, rev: 0.34 });
      if (sec >= 1) {
        bus.playWind(b * 16, 6, chNotes[2], { gain: 0.09, brass: true, pan: -0.34, rev: 0.26 });
      }
      bus.playDrum(b * 16 + 0, "kick");
      bus.playDrum(b * 16 + 7, "kick", { gain: 0.85 });
      bus.playDrum(b * 16 + 8, "kick");
      bus.playDrum(b * 16 + 4, "snare");
      bus.playDrum(b * 16 + 12, "snare");
      bus.playDrum(b * 16 + 12, "clap", { gain: 0.45, pan: -0.15 });
      for (let h = 0; h < 16; h += 2) {
        bus.playDrum(b * 16 + h, h === 14 ? "open_hat" : "hat", { gain: h % 4 === 2 ? 0.85 : 0.58, pan: 0.32 });
      }
      if (isFill) {
        bus.playDrum(b * 16 + 13, "snare", { gain: 0.8 });
        bus.playDrum(b * 16 + 14, "tom", { pitch: 1.2, pan: -0.25 });
        bus.playDrum(b * 16 + 15, "tom", { pitch: 0.85, pan: 0.25 });
      }
      if (b % 4 === 0) bus.playDrum(b * 16, "crash", { gain: 0.50, pan: -0.4 });
      const phr = (sec === 0 ? leadA : sec === 1 ? leadB : leadC)[b % 4];
      schedulePhrase(bus, b, phr, (st, dur, note, prev) => {
        bus.playFM(st, dur, note, {
          gain: 0.19, modRatio: 2.0, modIndex: 3.0, modDecay: 6.5, decay: 3.4, bright: 0.55, pan: 0.10, rev: 0.26, dly: 0.16,
        });
        if (sec === 2 && dur >= 2) {
          bus.playSynthLead(st, dur, note, { gain: 0.10, pan: -0.22, rev: 0.24, cutoff0: 3200, cutoff1: 1100, squareMix: 0.28, slideFrom: prev });
        }
      });
    }
    return bus.masterToStereoPCM(0.21);
  }

  // CLIMAX ("Reef Riptide") - Standalone 142 BPM, 24 bars, D Minor Surf-Punk / Skate-Rock
  const bus = new StudioBus(142, 24, 2, 313);
  const progA = [
    ["D2", ["D4", "F4", "A4", "C5"]],
    ["Bb1", ["Bb3", "D4", "F4", "A4"]],
    ["C2", ["C4", "E4", "G4", "B4"]],
    ["A1", ["A3", "C#4", "E4", "G4"]],
  ];
  const progB = [
    ["G1", ["G3", "Bb3", "D4", "F4"]],
    ["A1", ["A3", "C4", "E4", "G4"]],
    ["Bb1", ["Bb3", "D4", "F4", "A4"]],
    ["C2", ["C4", "E4", "G4", "C5"]],
  ];
  const riffA = [
    [[0, 2, "D5"], [2, 1, "F5"], [3, 1, "G5"], [4, 2, "A5"], [6, 2, "G5"], [8, 2, "F5"], [10, 2, "E5"], [12, 2, "D5"], [14, 2, "A4"]],
    [[0, 2, "Bb4"], [2, 2, "D5"], [4, 2, "F5"], [6, 2, "A5"], [8, 3, "G5"], [11, 2, "F5"], [13, 3, "D5"]],
    [[0, 2, "C5"], [2, 1, "E5"], [3, 1, "G5"], [4, 2, "Bb5"], [6, 2, "A5"], [8, 2, "G5"], [10, 2, "F5"], [12, 4, "E5"]],
    [[0, 2, "A5"], [2, 2, "G5"], [4, 2, "F5"], [6, 2, "E5"], [8, 2, "C#5"], [10, 2, "E5"], [12, 4, "A5"]],
  ];
  const riffB = [
    [[0, 2, "G5"], [2, 2, "Bb5"], [4, 2, "D6"], [6, 2, "C6"], [8, 2, "Bb5"], [10, 2, "A5"], [12, 4, "G5"]],
    [[0, 2, "A5"], [2, 2, "C6"], [4, 2, "E6"], [6, 2, "D6"], [8, 2, "C6"], [10, 2, "Bb5"], [12, 4, "A5"]],
    [[0, 1.5, "Bb5"], [1.5, 1.5, "C6"], [3, 1.5, "D6"], [4.5, 1.5, "F6"], [6, 2, "E6"], [8, 2, "D6"], [10, 2, "C6"], [12, 4, "Bb5"]],
    [[0, 2, "C6"], [2, 2, "E6"], [4, 4, "G6"], [8, 2, "F6"], [10, 2, "E6"], [12, 4, "C6"]],
  ];
  for (let b = 0; b < 24; b++) {
    const sec = Math.floor(b / 8);
    const [bN, chNotes] = (sec === 1 ? progB : progA)[b % 4];
    const bf = n2f(bN);
    const isFill = (b % 4 === 3);

    // Racing punk octave bass
    for (let st = 0; st < 16; st += 2) {
      bus.playBass(b * 16 + st, 1.8, bf * (st % 4 === 2 ? 2.0 : 1.0), { gain: 0.29, drive: 1.8, cutoff: 1200, decay: 3.4 });
    }
    // Roaring stereo distorted surf-punk power chords
    for (const cs of [0, 2, 4, 6, 8, 10, 12, 14]) {
      const openC = (cs === 0 || cs === 8 || cs === 12);
      bus.playPowerChord(b * 16 + cs, openC ? 3.2 : 1.5, bN, { gain: openC ? 0.21 : 0.16, palmMute: !openC, drive: 3.8 });
    }
    if (sec >= 1) {
      bus.playPadChord(b * 16, 16, chNotes, { gain: 0.12, attack: 0.08, cutoff0: 1100, cutoff1: 2600, rev: 0.30 });
    }
    // Punchy brass hits on downbeats & syncopations
    if (b % 2 === 0 || sec === 2) {
      for (const st of [0, 6]) {
        bus.playWind(b * 16 + st, 2.5, chNotes[2], { gain: 0.14, brass: true, pan: st === 0 ? -0.35 : 0.35, rev: 0.24 });
      }
    }
    // Driving double-time skate-punk drums
    for (const k of [0, 3, 6, 8, 11, 14]) bus.playDrum(b * 16 + k, "kick", { gain: k % 8 === 0 ? 1.0 : 0.86 });
    bus.playDrum(b * 16 + 4, "snare", { gain: 1.0 });
    bus.playDrum(b * 16 + 12, "snare", { gain: 1.0 });
    for (let h = 0; h < 16; h += 2) {
      bus.playDrum(b * 16 + h, sec === 2 ? "ride" : (h % 4 === 2 ? "open_hat" : "hat"), { gain: 0.80, pan: 0.30 });
    }
    if (isFill) {
      for (let t = 12; t < 16; t++) bus.playDrum(b * 16 + t, t < 14 ? "snare" : "tom", { pitch: 1.2 - (t - 12) * 0.12, pan: -0.3 + (t - 12) * 0.2 });
    }
    if (b % 4 === 0) bus.playDrum(b * 16, "crash", { gain: 0.62, pan: -0.45 });

    const phr = (sec === 1 ? riffB : riffA)[b % 4];
    schedulePhrase(bus, b, phr, (st, dur, note, prev) => {
      bus.playSynthLead(st, dur, note, { gain: 0.19, pan: 0.10, rev: 0.24, dly: 0.20, cutoff0: 4200, cutoff1: 1200, drive: 2.2, squareMix: 0.36, slideFrom: prev });
      if (sec === 2) {
        bus.playSynthLead(st, dur, n2f(note) * 1.1892, { gain: 0.12, pan: -0.28, rev: 0.26, dly: 0.22, cutoff0: 3800, cutoff1: 1100, drive: 2.0, squareMix: 0.28 });
      }
    });
  }
  return bus.masterToStereoPCM(0.21);
}

// ============================================================================
// TRACK 5: STAGE 1 SUNKEN TEMPLE BASE ("Sanctum of the Eight") - 114 BPM, 24 bars, D Dorian
// TRACK 6: STAGE 1 SUNKEN TEMPLE CLIMAX ("Wrath of the Sanctum") - 138 BPM, 24 bars, E Phrygian Dominant
// ============================================================================
function buildStage1(intense = false) {
  if (!intense) {
    const bus = new StudioBus(114, 24, 2, 404);
    const progA = [
      ["D2", ["D3", "A3", "E4", "F4"]],
      ["C2", ["C3", "G3", "D4", "E4"]],
      ["Bb1", ["Bb2", "F3", "C4", "D4"]],
      ["A1", ["A2", "E3", "C4", "G4"]],
    ];
    const progB = [
      ["F1", ["F3", "A3", "C4", "E4"]],
      ["G1", ["G3", "B3", "D4", "F4"]],
      ["D2", ["D3", "F3", "A3", "E4"]],
      ["A1", ["A2", "C#3", "E3", "G3"]],
    ];
    const fluteA = [
      [[0, 4, "D5"], [4, 2, "E5"], [6, 2, "F5"], [8, 4, "A5"], [12, 2, "G5"], [14, 2, "F5"]],
      [[0, 4, "E5"], [4, 2, "D5"], [6, 2, "C5"], [8, 4, "G5"], [12, 4, "E5"]],
      [[0, 3, "F5"], [3, 3, "G5"], [6, 2, "A5"], [8, 4, "B5"], [12, 2, "A5"], [14, 2, "G5"]],
      [[0, 4, "A5"], [4, 2, "G5"], [6, 2, "F5"], [8, 8, "E5"]],
    ];
    const fluteB = [
      [[0, 3, "A5"], [3, 3, "B5"], [6, 2, "C6"], [8, 4, "D6"], [12, 2, "C6"], [14, 2, "A5"]],
      [[0, 4, "G5"], [4, 2, "A5"], [6, 2, "B5"], [8, 4, "G5"], [12, 4, "E5"]],
      [[0, 3, "F5"], [3, 3, "G5"], [6, 2, "A5"], [8, 3, "C6"], [11, 3, "B5"], [14, 2, "A5"]],
      [[0, 4, "A5"], [4, 4, "E5"], [8, 8, "D5"]],
    ];
    const fluteC = [
      [[0, 2, "C6"], [2, 2, "D6"], [4, 4, "E6"], [8, 4, "D6"], [12, 4, "A5"]],
      [[0, 3, "B5"], [3, 3, "G5"], [6, 2, "A5"], [8, 4, "B5"], [12, 4, "G5"]],
      [[0, 4, "A5"], [4, 2, "F5"], [6, 2, "G5"], [8, 4, "A5"], [12, 4, "E5"]],
      [[0, 3, "C#6"], [3, 3, "A5"], [6, 2, "E5"], [8, 8, "A5"]],
    ];
    for (let b = 0; b < 24; b++) {
      const sec = Math.floor(b / 8);
      const [bN, chNotes] = (sec === 2 ? progB : progA)[b % 4];
      const isFill = (b % 4 === 3);

      bus.playPadChord(b * 16, 16, chNotes, {
        gain: 0.16, choir: true, attack: 0.20, cutoff0: 700, cutoff1: sec === 2 ? 2250 : 1800, rev: 0.50,
      });
      bus.playBass(b * 16, 12, bN, { gain: 0.26, cutoff: 500, decay: 1.8 });
      for (let k = 0; k < 8; k++) {
        const kn = chNotes[k % chNotes.length];
        bus.playPluck(b * 16 + k * 2, 3.0, n2f(kn) * (k >= 4 ? 2.0 : 1.0), {
          gain: 0.11, bright: 0.88, damp: 0.34, pan: (k % 2 === 0 ? -0.45 : 0.45), rev: 0.32, dly: 0.22, subBoost: 0.0,
        });
      }
      bus.playDrum(b * 16 + 0, "taiko", { gain: 1.0, pan: -0.15 });
      bus.playDrum(b * 16 + 6, "taiko", { gain: 0.72, pan: 0.20, pitch: 1.15 });
      bus.playDrum(b * 16 + 8, "taiko", { gain: 0.90, pan: 0.15 });
      bus.playDrum(b * 16 + 11, "taiko", { gain: 0.75, pan: -0.20, pitch: 1.10 });
      for (const w of [2, 4, 10, 12, 14]) {
        bus.playDrum(b * 16 + w, "wood", { gain: w === 4 || w === 12 ? 0.9 : 0.6, pan: w % 4 === 0 ? 0.38 : -0.38, pitch: w % 4 === 0 ? 1.1 : 0.92 });
      }
      if (isFill) {
        bus.playDrum(b * 16 + 13, "tom", { pitch: 1.15, pan: -0.3 });
        bus.playDrum(b * 16 + 14, "tom", { pitch: 0.95, pan: 0.0 });
        bus.playDrum(b * 16 + 15, "tom", { pitch: 0.80, pan: 0.3 });
      }
      if (b % 4 === 0) bus.playDrum(b * 16, "crash", { gain: 0.55, pan: -0.35 });
      const phr = (sec === 0 ? fluteA : sec === 1 ? fluteB : fluteC)[b % 4];
      schedulePhrase(bus, b, phr, (st, dur, note, prev) => {
        bus.playWind(st, dur, note, { gain: 0.22, pan: 0.06, rev: 0.42, dly: 0.22, prevNote: prev });
        if (sec === 2 && dur >= 3) {
          bus.playWind(st, dur, n2f(note) * 0.5, { gain: 0.12, brass: true, pan: -0.28, rev: 0.34 });
        }
      });
    }
    return bus.masterToStereoPCM(0.21);
  }

  // CLIMAX ("Wrath of the Sanctum") - Standalone 138 BPM, 24 bars, E Phrygian Dominant War-Taiko & Shamisen Metal
  const bus = new StudioBus(138, 24, 2, 414);
  const progA = [
    ["E1", ["E3", "G#3", "B3", "D4"]],
    ["F1", ["F3", "A3", "C4", "E4"]],
    ["G1", ["G3", "B3", "D4", "F4"]],
    ["F1", ["F3", "A3", "C4", "E4"]],
  ];
  const progB = [
    ["A1", ["A3", "C4", "E4", "G4"]],
    ["G1", ["G3", "B3", "D4", "F4"]],
    ["F1", ["F3", "A3", "C4", "E4"]],
    ["E1", ["E3", "G#3", "B3", "E4"]],
  ];
  const warA = [
    [[0, 2, "E5"], [2, 2, "F5"], [4, 2, "G#5"], [6, 2, "A5"], [8, 3, "B5"], [11, 2, "A5"], [13, 3, "G#5"]],
    [[0, 2, "A5"], [2, 2, "G#5"], [4, 2, "F5"], [6, 2, "E5"], [8, 4, "F5"], [12, 4, "C5"]],
    [[0, 2, "B5"], [2, 2, "A5"], [4, 2, "G5"], [6, 2, "F5"], [8, 2, "G5"], [10, 2, "A5"], [12, 4, "B5"]],
    [[0, 2, "C6"], [2, 2, "B5"], [4, 2, "A5"], [6, 2, "G#5"], [8, 4, "F5"], [12, 4, "E5"]],
  ];
  const warB = [
    [[0, 2, "E6"], [2, 2, "C6"], [4, 2, "A5"], [6, 2, "B5"], [8, 4, "C6"], [12, 2, "B5"], [14, 2, "A5"]],
    [[0, 2, "D6"], [2, 2, "B5"], [4, 2, "G5"], [6, 2, "A5"], [8, 4, "B5"], [12, 4, "G5"]],
    [[0, 2, "C6"], [2, 2, "A5"], [4, 2, "F5"], [6, 2, "G5"], [8, 4, "A5"], [12, 4, "F5"]],
    [[0, 2, "B5"], [2, 2, "G#5"], [4, 2, "E5"], [6, 2, "G#5"], [8, 4, "B5"], [12, 4, "E6"]],
  ];
  for (let b = 0; b < 24; b++) {
    const sec = Math.floor(b / 8);
    const [bN, chNotes] = (sec === 1 ? progB : progA)[b % 4];
    const bf = n2f(bN);
    const isFill = (b % 4 === 3);

    bus.playPadChord(b * 16, 16, chNotes, { gain: 0.16, choir: true, attack: 0.08, cutoff0: 950, cutoff1: 2400, rev: 0.42 });
    bus.playBass(b * 16, 16, bN, { gain: 0.30, drive: 1.8, cutoff: 1050 });
    // Heavy temple metal power chords + rapid shamisen/koto 16th ostinato
    for (const cs of [0, 3, 6, 8, 12, 14]) {
      bus.playPowerChord(b * 16 + cs, cs % 8 === 0 ? 3.5 : 1.5, bN, { gain: 0.19, palmMute: cs % 8 !== 0, drive: 3.6 });
    }
    for (let k = 0; k < 16; k += 2) {
      const kn = chNotes[(k / 2 + b) % chNotes.length];
      bus.playPluck(b * 16 + k, 1.5, n2f(kn) * (k % 4 === 0 ? 2.0 : 1.0), {
        gain: 0.14, bright: 0.96, damp: 0.30, pan: k % 4 === 0 ? -0.52 : 0.52, rev: 0.25, subBoost: 0.0,
      });
    }
    // Relentless war-taiko + double-time kick/snare
    for (const k of [0, 2, 6, 8, 10, 14]) bus.playDrum(b * 16 + k, "taiko", { gain: k % 8 === 0 ? 1.0 : 0.78, pitch: k % 4 === 0 ? 1.0 : 1.18, pan: k % 4 === 0 ? -0.2 : 0.2 });
    bus.playDrum(b * 16 + 4, "snare", { gain: 0.95 });
    bus.playDrum(b * 16 + 12, "snare", { gain: 0.95 });
    for (let h = 0; h < 16; h += 2) bus.playDrum(b * 16 + h, "wood", { gain: 0.68, pan: h % 4 === 0 ? 0.4 : -0.4, pitch: 1.15 });
    if (isFill) {
      for (let t = 12; t < 16; t++) bus.playDrum(b * 16 + t, "taiko", { gain: 0.9, pitch: 1.3 - (t - 12) * 0.1 });
    }
    if (b % 4 === 0) bus.playDrum(b * 16, "crash", { gain: 0.62, pan: 0.42 });
    // War horns & soaring battle lead
    bus.playWind(b * 16, 8, bN, { gain: 0.16, brass: true, pan: -0.32, rev: 0.34 });
    const phr = (sec === 1 ? warB : warA)[b % 4];
    schedulePhrase(bus, b, phr, (st, dur, note, prev) => {
      bus.playWind(st, dur, note, { gain: 0.20, brass: sec >= 1, pan: 0.10, rev: 0.36, dly: 0.20, prevNote: prev });
      if (sec === 2 && dur >= 2) {
        bus.playSynthLead(st, dur, n2f(note) * 0.749, { gain: 0.13, pan: -0.26, rev: 0.26, cutoff0: 3600, cutoff1: 1100, drive: 2.0, squareMix: 0.32 });
      }
    });
  }
  return bus.masterToStereoPCM(0.21);
}

// ============================================================================
// TRACK 7: STAGE 2 ABYSSAL TRENCH BASE ("Bioluminescent Pulse") - 132 BPM, 24 bars, B Minor Electro-Break
// TRACK 8: STAGE 2 ABYSSAL TRENCH CLIMAX ("Hadopelagic Overdrive") - 168 BPM, 24 bars, C# Minor Neuro DnB
// ============================================================================
function buildStage2(intense = false) {
  if (!intense) {
    const bus = new StudioBus(132, 24, 2, 505);
    const prog = [
      ["B1", ["B3", "D4", "F#4", "A4"]],
      ["G1", ["G3", "B3", "D4", "F#4"]],
      ["A1", ["A3", "C#4", "E4", "G4"]],
      ["F#1", ["F#3", "A3", "C#4", "E4"]],
      ["E1", ["E3", "G3", "B3", "D4"]],
      ["F#1", ["F#3", "A3", "C#4", "E4"]],
      ["G1", ["G3", "B3", "D4", "F#4"]],
      ["F#1", ["F#3", "A#3", "C#4", "E4"]],
    ];
    const melA = [
      [[0, 3, "B5"], [3, 3, "D6"], [6, 4, "F#6"], [10, 6, "E6"]],
      [[0, 3, "D6"], [3, 3, "B5"], [6, 4, "A5"], [10, 6, "G5"]],
      [[0, 3, "A5"], [3, 3, "B5"], [6, 4, "C#6"], [10, 6, "E6"]],
      [[0, 4, "F#6"], [4, 4, "E6"], [8, 4, "C#6"], [12, 4, "A#5"]],
    ];
    const melB = [
      [[0, 2, "F#5"], [2, 2, "A5"], [4, 2, "B5"], [6, 2, "D6"], [8, 3, "C#6"], [12, 4, "B5"]],
      [[0, 2, "G5"], [2, 2, "B5"], [4, 2, "D6"], [6, 2, "F#6"], [8, 3, "E6"], [12, 4, "D6"]],
      [[0, 2, "E5"], [2, 2, "G5"], [4, 2, "B5"], [6, 2, "E6"], [8, 3, "D6"], [12, 4, "C#6"]],
      [[0, 3, "F#6"], [3, 3, "E6"], [6, 2, "D6"], [8, 4, "C#6"], [12, 4, "A#5"]],
    ];
    for (let b = 0; b < 24; b++) {
      const sec = Math.floor(b / 8);
      const [bN, chNotes] = prog[b % 8];
      const isFill = (b % 4 === 3);

      bus.playPadChord(b * 16, 16, chNotes, { gain: 0.14, attack: 0.14, cutoff0: 560, cutoff1: sec === 2 ? 2300 : 1550, rev: 0.45 });
      bus.playBass(b * 16, 16, bN, { gain: 0.28, reese: true, drive: 1.5, cutoff: 840 });
      for (let k = 0; k < 8; k++) {
        const arpN = chNotes[(k + b) % chNotes.length];
        bus.playFM(b * 16 + k * 2, 2.2, n2f(arpN) * (k % 3 === 0 ? 2 : 1), {
          gain: 0.088, modRatio: 3.0, modIndex: 1.8, modDecay: 8.0, decay: 4.5,
          pan: (k % 2 === 0 ? -0.52 : 0.52), rev: 0.34, dly: 0.30,
        });
      }
      bus.playDrum(b * 16 + 0, "kick");
      bus.playDrum(b * 16 + 6, "kick", { gain: 0.80 });
      bus.playDrum(b * 16 + 10, "kick");
      bus.playDrum(b * 16 + 4, "snare");
      bus.playDrum(b * 16 + 12, "snare");
      bus.playDrum(b * 16 + 9, "ghost_snare", { pan: 0.20 });
      for (let h = 0; h < 16; h += 2) {
        bus.playDrum(b * 16 + h, h === 14 ? "open_hat" : "hat", { gain: h % 4 === 2 ? 0.84 : 0.52, pan: 0.28 });
      }
      if (isFill) {
        for (let t = 12; t < 16; t++) bus.playDrum(b * 16 + t, "snare", { gain: 0.72 + (t - 12) * 0.07 });
      }
      if (b % 8 === 0) bus.playDrum(b * 16, "crash", { gain: 0.58, pan: -0.4 });
      if (sec >= 1) {
        schedulePhrase(bus, b, (sec === 2 ? melB : melA)[b % 4], (st, dur, note, prev) => {
          bus.playSynthLead(st, dur, note, {
            gain: 0.16, pan: 0.10, rev: 0.34, dly: 0.28, cutoff0: 3100, cutoff1: 920, squareMix: 0.26, slideFrom: prev,
          });
        });
      }
    }
    return bus.masterToStereoPCM(0.21);
  }

  // CLIMAX ("Hadopelagic Overdrive") - Standalone 168 BPM, 24 bars, C# Minor Neuro Drum & Bass
  const bus = new StudioBus(168, 24, 2, 515);
  const prog = [
    ["C#2", ["C#4", "E4", "G#4", "B4"]],
    ["A1", ["A3", "C#4", "E4", "G#4"]],
    ["B1", ["B3", "D#4", "F#4", "A4"]],
    ["G#1", ["G#3", "C4", "D#4", "F#4"]],
    ["F#1", ["F#3", "A3", "C#4", "E4"]],
    ["A1", ["A3", "C#4", "E4", "G#4"]],
    ["B1", ["B3", "D#4", "F#4", "B4"]],
    ["G#1", ["G#3", "C4", "D#4", "G#4"]],
  ];
  const acidA = [
    [[0, 2, "C#5"], [2, 2, "C#6"], [4, 2, "E5"], [6, 2, "G#5"], [8, 2, "B5"], [10, 2, "G#5"], [12, 2, "E5"], [14, 2, "C#5"]],
    [[0, 2, "A4"], [2, 2, "C#5"], [4, 2, "E5"], [6, 2, "A5"], [8, 2, "G#5"], [10, 2, "E5"], [12, 2, "C#5"], [14, 2, "B4"]],
    [[0, 2, "B4"], [2, 2, "D#5"], [4, 2, "F#5"], [6, 2, "B5"], [8, 2, "A5"], [10, 2, "F#5"], [12, 2, "D#5"], [14, 2, "B4"]],
    [[0, 2, "G#4"], [2, 2, "C5"], [4, 2, "D#5"], [6, 2, "G#5"], [8, 2, "F#5"], [10, 2, "D#5"], [12, 2, "C5"], [14, 2, "G#4"]],
  ];
  const leadC = [
    [[0, 4, "G#6"], [4, 2, "F#6"], [6, 2, "E6"], [8, 4, "C#6"], [12, 4, "E6"]],
    [[0, 4, "A6"], [4, 2, "G#6"], [6, 2, "E6"], [8, 4, "C#6"], [12, 4, "B5"]],
    [[0, 3, "B6"], [3, 3, "A6"], [6, 2, "G#6"], [8, 4, "F#6"], [12, 4, "D#6"]],
    [[0, 4, "G#6"], [4, 4, "F#6"], [8, 4, "E6"], [12, 4, "C#6"]],
  ];
  for (let b = 0; b < 24; b++) {
    const sec = Math.floor(b / 8);
    const [bN, chNotes] = prog[b % 8];
    const isFill = (b % 4 === 3);

    bus.playPadChord(b * 16, 16, chNotes, { gain: 0.16, attack: 0.08, cutoff0: 1000, cutoff1: 2800, rev: 0.36 });
    // Aggressive neuro Reese bass with mid-bar drop
    bus.playBass(b * 16, 10, bN, { gain: 0.30, reese: true, drive: 2.2, cutoff: 1200 });
    bus.playBass(b * 16 + 10, 6, n2f(bN) * 1.498, { gain: 0.28, reese: true, drive: 2.4, cutoff: 1500 });
    // Furious 168 BPM Amen breakbeat + rides + snare rush fills
    bus.playDrum(b * 16 + 0, "kick");
    bus.playDrum(b * 16 + 10, "kick");
    bus.playDrum(b * 16 + 4, "snare", { gain: 1.0 });
    bus.playDrum(b * 16 + 12, "snare", { gain: 1.0 });
    bus.playDrum(b * 16 + 7, "ghost_snare", { pan: -0.22 });
    bus.playDrum(b * 16 + 9, "ghost_snare", { pan: 0.22 });
    bus.playDrum(b * 16 + 15, "ghost_snare", { pan: -0.15 });
    for (let h = 0; h < 16; h += 2) {
      bus.playDrum(b * 16 + h, sec >= 1 ? "ride" : "hat", { gain: h % 4 === 0 ? 0.85 : 0.62, pan: h % 4 === 0 ? -0.32 : 0.32 });
    }
    if (isFill) {
      for (let k = 8; k < 16; k++) bus.playDrum(b * 16 + k, "snare", { gain: 0.52 + (k - 8) * 0.06, pan: k % 2 ? -0.28 : 0.28 });
    }
    if (b % 4 === 0) bus.playDrum(b * 16, "crash", { gain: 0.60, pan: 0.44 });
    // Blazing acid riff + soaring climax lead in Section C
    schedulePhrase(bus, b, acidA[b % 4], (st, dur, note, prev) => {
      bus.playSynthLead(st, dur, note, {
        gain: 0.16, pan: -0.18, rev: 0.22, dly: 0.24, cutoff0: 4500, cutoff1: 720, res: 0.60, drive: 2.1, squareMix: 0.48, slideFrom: prev,
      });
    });
    if (sec === 2) {
      schedulePhrase(bus, b, leadC[b % 4], (st, dur, note, prev) => {
        bus.playSynthLead(st, dur, note, { gain: 0.15, pan: 0.24, rev: 0.30, dly: 0.26, cutoff0: 4200, cutoff1: 1200, drive: 1.8, squareMix: 0.30, slideFrom: prev });
      });
    }
  }
  return bus.masterToStereoPCM(0.21);
}

// ============================================================================
// TRACK 9: BOSS BASE ("Wrath of the Leviathan") - 140 BPM, 24 bars, A Harmonic Minor Metal
// TRACK 10: BOSS CLIMAX ("Abyssos Unleashed") - 164 BPM, 24 bars, B Harmonic Minor Symphonic Speed Metal
// ============================================================================
function buildBoss(intense = false) {
  if (!intense) {
    const bus = new StudioBus(140, 24, 2, 606);
    const prog = [
      ["A1", ["A3", "C4", "E4", "A4"]],
      ["F1", ["F3", "A3", "C4", "F4"]],
      ["D2", ["D4", "F4", "A4", "D5"]],
      ["E1", ["E3", "G#3", "B3", "E4"]],
      ["A1", ["A3", "C4", "E4", "A4"]],
      ["G1", ["G3", "B3", "D4", "G4"]],
      ["F1", ["F3", "A3", "C4", "E4"]],
      ["E1", ["E3", "G#3", "D4", "E4"]],
    ];
    const riffA = [
      [[0, 2, "A4"], [2, 2, "B4"], [4, 2, "C5"], [6, 2, "E5"], [8, 2, "G#5"], [10, 2, "E5"], [12, 2, "C5"], [14, 2, "B4"]],
      [[0, 2, "F4"], [2, 2, "A4"], [4, 2, "C5"], [6, 2, "F5"], [8, 2, "E5"], [10, 2, "C5"], [12, 2, "A4"], [14, 2, "G#4"]],
      [[0, 2, "D5"], [2, 2, "E5"], [4, 2, "F5"], [6, 2, "A5"], [8, 2, "G#5"], [10, 2, "F5"], [12, 2, "E5"], [14, 2, "D5"]],
      [[0, 3, "E5"], [3, 3, "G#5"], [6, 2, "B5"], [8, 4, "E6"], [12, 2, "D6"], [14, 2, "B5"]],
    ];
    const soloB = [
      [[0, 1.5, "A5"], [1.5, 1.5, "C6"], [3, 1.5, "E6"], [4.5, 1.5, "A5"], [6, 2, "G#5"], [8, 2, "A5"], [10, 2, "B5"], [12, 2, "C6"], [14, 2, "E6"]],
      [[0, 2, "F6"], [2, 2, "E6"], [4, 2, "D6"], [6, 2, "C6"], [8, 2, "B5"], [10, 2, "C6"], [12, 2, "D6"], [14, 2, "B5"]],
      [[0, 2, "A5"], [2, 2, "G#5"], [4, 2, "A5"], [6, 2, "C6"], [8, 2, "D6"], [10, 2, "E6"], [12, 2, "F6"], [14, 2, "D6"]],
      [[0, 3, "E6"], [3, 3, "G#6"], [6, 2, "E6"], [8, 4, "B5"], [12, 4, "G#5"]],
    ];
    for (let b = 0; b < 24; b++) {
      const sec = Math.floor(b / 8);
      const [bN, chNotes] = prog[b % 8];
      const isFill = (b % 4 === 3);

      bus.playPadChord(b * 16, 16, chNotes, { gain: 0.14, choir: true, attack: 0.08, cutoff0: 950, cutoff1: 2150, rev: 0.42 });
      bus.playBass(b * 16, 16, bN, { gain: 0.30, drive: 1.8, cutoff: 1100 });
      for (const chStep of [0, 2, 3, 4, 6, 8, 10, 12, 14]) {
        const openChord = (chStep === 0 || chStep === 8);
        bus.playPowerChord(b * 16 + chStep, openChord ? 3.5 : 1.5, bN, { gain: openChord ? 0.22 : 0.18, palmMute: !openChord, drive: 4.0 });
      }
      for (const kStep of [0, 2, 6, 8, 10]) bus.playDrum(b * 16 + kStep, "kick");
      bus.playDrum(b * 16 + 4, "snare");
      bus.playDrum(b * 16 + 12, "snare");
      for (let h = 0; h < 16; h += 2) bus.playDrum(b * 16 + h, "hat", { gain: 0.80, pan: 0.28 });
      if (isFill) {
        bus.playDrum(b * 16 + 13, "tom", { pitch: 1.25, pan: -0.35 });
        bus.playDrum(b * 16 + 14, "tom", { pitch: 0.95, pan: 0.0 });
        bus.playDrum(b * 16 + 15, "tom", { pitch: 0.72, pan: 0.35 });
      }
      if (b % 4 === 0) bus.playDrum(b * 16, "crash", { gain: 0.64, pan: -0.45 });
      schedulePhrase(bus, b, (sec === 2 ? soloB : riffA)[b % 4], (st, dur, note, prev) => {
        bus.playSynthLead(st, dur, note, { gain: 0.18, pan: 0.10, rev: 0.26, dly: 0.22, cutoff0: 3800, cutoff1: 1200, drive: 2.4, squareMix: 0.35, slideFrom: prev });
      });
    }
    return bus.masterToStereoPCM(0.21);
  }

  // CLIMAX ("Abyssos Unleashed") - Standalone 164 BPM, 24 bars, B Harmonic Minor Symphonic Speed Metal
  const bus = new StudioBus(164, 24, 2, 616);
  const prog = [
    ["B1", ["B3", "D4", "F#4", "B4"]],
    ["G1", ["G3", "B3", "D4", "G4"]],
    ["E1", ["E3", "G3", "B3", "E4"]],
    ["F#1", ["F#3", "A#3", "C#4", "F#4"]],
    ["B1", ["B3", "D4", "F#4", "B4"]],
    ["A1", ["A3", "C#4", "E4", "A4"]],
    ["G1", ["G3", "B3", "D4", "F#4"]],
    ["F#1", ["F#3", "A#3", "C#4", "E4"]],
  ];
  const shredA = [
    [[0, 2, "B5"], [2, 2, "C#6"], [4, 2, "D6"], [6, 2, "F#6"], [8, 2, "A#6"], [10, 2, "F#6"], [12, 2, "D6"], [14, 2, "C#6"]],
    [[0, 2, "G5"], [2, 2, "B5"], [4, 2, "D6"], [6, 2, "G6"], [8, 2, "F#6"], [10, 2, "D6"], [12, 2, "B5"], [14, 2, "A#5"]],
    [[0, 2, "E5"], [2, 2, "G5"], [4, 2, "B5"], [6, 2, "E6"], [8, 2, "D6"], [10, 2, "C#6"], [12, 2, "B5"], [14, 2, "G5"]],
    [[0, 2, "F#5"], [2, 2, "A#5"], [4, 2, "C#6"], [6, 2, "F#6"], [8, 4, "E6"], [12, 4, "C#6"]],
  ];
  const fanfareB = [
    [[0, 4, "F#6"], [4, 2, "D6"], [6, 2, "B5"], [8, 4, "C#6"], [12, 4, "F#6"]],
    [[0, 4, "G6"], [4, 2, "D6"], [6, 2, "B5"], [8, 4, "D6"], [12, 4, "G6"]],
    [[0, 4, "E6"], [4, 2, "B5"], [6, 2, "G5"], [8, 4, "B5"], [12, 4, "E6"]],
    [[0, 4, "F#6"], [4, 4, "A#6"], [8, 4, "F#6"], [12, 4, "C#6"]],
  ];
  for (let b = 0; b < 24; b++) {
    const sec = Math.floor(b / 8);
    const [bN, chNotes] = prog[b % 8];
    const isFill = (b % 4 === 3);

    bus.playPadChord(b * 16, 16, chNotes, { gain: 0.16, choir: true, attack: 0.06, cutoff0: 1100, cutoff1: 2700, rev: 0.42 });
    bus.playBass(b * 16, 16, bN, { gain: 0.30, drive: 2.0, cutoff: 1200 });
    // Harpsichord/FM gothic arpeggios
    for (let k = 0; k < 8; k++) {
      bus.playFM(b * 16 + k * 2, 1.8, n2f(chNotes[k % chNotes.length]) * 2.0, {
        gain: 0.09, modRatio: 2.0, modIndex: 2.8, modDecay: 8.5, decay: 5.5, pan: k % 2 ? 0.55 : -0.55, rev: 0.28,
      });
    }
    // Blistering speed-metal power chords
    for (let cs = 0; cs < 16; cs += 2) {
      const openC = (cs === 0 || cs === 8);
      bus.playPowerChord(b * 16 + cs, openC ? 3.2 : 1.5, bN, { gain: openC ? 0.22 : 0.17, palmMute: !openC, drive: 4.2 });
    }
    // Relentless double-bass thrash drums
    for (let d = 0; d < 16; d += 2) bus.playDrum(b * 16 + d, "kick", { gain: d % 4 === 0 ? 0.96 : 0.80 });
    bus.playDrum(b * 16 + 4, "snare", { gain: 1.0 });
    bus.playDrum(b * 16 + 12, "snare", { gain: 1.0 });
    for (let h = 0; h < 16; h += 2) bus.playDrum(b * 16 + h, "ride", { gain: 0.72, pan: 0.36 });
    if (isFill) {
      for (let s = 12; s < 16; s++) bus.playDrum(b * 16 + s, "snare", { gain: 0.88, pan: s % 2 ? -0.3 : 0.3 });
    }
    if (b % 2 === 0) bus.playDrum(b * 16, "crash", { gain: 0.60, pan: b % 4 === 0 ? -0.45 : 0.45 });
    // Twin-guitar harmonized lead + epic brass fanfare
    const phr = (sec === 1 ? fanfareB : shredA)[b % 4];
    schedulePhrase(bus, b, phr, (st, dur, note, prev) => {
      bus.playSynthLead(st, dur, note, { gain: 0.17, pan: 0.28, rev: 0.26, dly: 0.22, cutoff0: 4400, cutoff1: 1300, drive: 2.5, squareMix: 0.36, slideFrom: prev });
      bus.playSynthLead(st, dur, n2f(note) * 1.1892, { gain: 0.13, pan: -0.32, rev: 0.26, dly: 0.24, cutoff0: 4000, cutoff1: 1200, drive: 2.4, squareMix: 0.34 });
      if (sec === 1) {
        bus.playWind(st, dur, n2f(note) * 0.5, { gain: 0.15, brass: true, pan: 0.0, rev: 0.32 });
      }
    });
  }
  return bus.masterToStereoPCM(0.21);
}

// ============================================================================
// TRACK 11: BONUS CHEST ("Sunken Treasure Dash!") - 144 BPM, 16 bars, F Major Ska Carnival
// ============================================================================
function buildBonus() {
  const bus = new StudioBus(144, 16, 2, 707);
  const prog = [
    ["F2", ["F4", "A4", "C5", "D5"]],
    ["C2", ["E4", "G4", "C5", "E5"]],
    ["D2", ["F4", "A4", "D5", "F5"]],
    ["Bb1", ["D4", "F4", "Bb4", "D5"]],
  ];
  const mel = [
    [[0, 2, "F5"], [2, 2, "A5"], [4, 2, "C6"], [7, 2, "D6"], [9, 3, "C6"], [12, 2, "A5"], [14, 2, "F5"]],
    [[0, 2, "G5"], [2, 2, "E5"], [4, 2, "C5"], [6, 2, "E5"], [8, 3, "G5"], [12, 4, "E5"]],
    [[0, 2, "D5"], [2, 2, "F5"], [4, 2, "A5"], [6, 2, "D6"], [8, 3, "C6"], [11, 2, "Bb5"], [13, 3, "A5"]],
    [[0, 2, "Bb5"], [2, 2, "A5"], [4, 2, "G5"], [6, 2, "F5"], [8, 3, "G5"], [12, 4, "A5"]],
  ];
  for (let b = 0; b < 16; b++) {
    const [bN, chNotes] = prog[b % 4];
    const bf = n2f(bN);
    const walk = [1.0, 1.2599, 1.4983, 1.7818];
    for (let q = 0; q < 4; q++) {
      bus.playPluck(b * 16 + q * 4, 3.8, bf * walk[q], { gain: 0.27, damp: 0.44, bright: 0.65, subBoost: 0.42 });
    }
    // Upbeat organ skanks
    for (const sk of [2, 6, 10, 14]) {
      for (let v = 0; v < chNotes.length; v++) {
        bus.playFM(b * 16 + sk, 1.6, chNotes[v], {
          gain: 0.065, organ: true, pan: -0.40 + v * 0.26, rev: 0.18,
        });
      }
    }
    // Bouncy Ska Drums
    for (let q = 0; q < 4; q++) bus.playDrum(b * 16 + q * 4, "kick");
    bus.playDrum(b * 16 + 4, "snare");
    bus.playDrum(b * 16 + 12, "snare");
    for (let h = 2; h < 16; h += 4) bus.playDrum(b * 16 + h, "open_hat", { gain: 0.72, pan: 0.30 });
    if (b % 4 === 3) {
      bus.playDrum(b * 16 + 13, "tom", { pitch: 1.2 });
      bus.playDrum(b * 16 + 14, "tom", { pitch: 0.95 });
      bus.playDrum(b * 16 + 15, "snare");
    }
    if (b % 8 === 0) bus.playDrum(b * 16, "crash", { gain: 0.55, pan: -0.4 });

    schedulePhrase(bus, b, mel[b % 4], (st, dur, note, prev) => {
      bus.playWind(st, dur, note, { gain: 0.18, brass: true, pan: 0.12, rev: 0.24, dly: 0.14, prevNote: prev });
      bus.playFM(st, dur, note, { gain: 0.11, modRatio: 4.0, modIndex: 1.5, modDecay: 9.0, decay: 5.0, pan: -0.22, rev: 0.22 });
    });
  }
  return bus.masterToStereoPCM(0.20);
}

// ============================================================================
// TRACK 12: MATCH VICTORY ("Crown of the Deep") - 116 BPM, 12 bars, C Lydian Heroic Fanfare
// ============================================================================
function buildVictory() {
  const bus = new StudioBus(116, 12, 2, 808);
  const prog = [
    ["C2", ["C4", "E4", "G4", "B4"]],
    ["D2", ["D4", "F#4", "A4", "C5"]],
    ["G1", ["B3", "D4", "G4", "B4"]],
    ["C2", ["C4", "E4", "G4", "D5"]],
  ];
  const mel = [
    [[0, 3, "G5"], [3, 1.5, "G5"], [4.5, 1.5, "G5"], [6, 4, "C6"], [10, 3, "B5"], [13, 3, "A5"]],
    [[0, 4, "F#5"], [4, 2, "G5"], [6, 4, "A5"], [10, 6, "D6"]],
    [[0, 3, "B5"], [3, 3, "A5"], [6, 4, "G5"], [10, 3, "E5"], [13, 3, "F#5"]],
    [[0, 6, "G5"], [6, 4, "A5"], [10, 6, "C6"]],
  ];
  for (let b = 0; b < 12; b++) {
    const [bN, chNotes] = prog[b % 4];
    bus.playPadChord(b * 16, 16, chNotes, {
      gain: 0.16, choir: true, attack: 0.14, cutoff0: 950, cutoff1: 2400, rev: 0.45,
    });
    bus.playBass(b * 16, 12, bN, { gain: 0.26, cutoff: 650, decay: 1.6 });

    for (let k = 0; k < 8; k++) {
      bus.playFM(b * 16 + k * 2, 2.5, n2f(chNotes[k % chNotes.length]) * 2, {
        gain: 0.07, modRatio: 3.0, modIndex: 1.4, modDecay: 7.0, decay: 4.0, pan: (k % 2 ? 0.5 : -0.5), rev: 0.36, dly: 0.24,
      });
    }

    bus.playDrum(b * 16 + 0, "kick");
    bus.playDrum(b * 16 + 6, "kick", { gain: 0.78 });
    bus.playDrum(b * 16 + 10, "kick", { gain: 0.85 });
    bus.playDrum(b * 16 + 4, "snare");
    bus.playDrum(b * 16 + 12, "snare");
    for (let h = 0; h < 16; h += 2) bus.playDrum(b * 16 + h, "ride", { gain: h % 4 === 0 ? 0.65 : 0.45, pan: 0.35 });
    if (b % 4 === 0) bus.playDrum(b * 16, "crash", { gain: 0.60, pan: -0.42 });

    schedulePhrase(bus, b, mel[b % 4], (st, dur, note, prev) => {
      bus.playWind(st, dur, note, { gain: 0.20, brass: true, pan: -0.10, rev: 0.35, dly: 0.18, prevNote: prev });
      bus.playWind(st, dur, note, { gain: 0.12, brass: false, pan: 0.18, rev: 0.42, prevNote: prev });
    });
  }
  return bus.masterToStereoPCM(0.20);
}

// ============================================================================
// TRACK 13: ARCADE MAP ("Descent to the Abyss") - 102 BPM, 16 bars, D Dorian
// ============================================================================
function buildArcadeMap() {
  const bus = new StudioBus(102, 16, 2, 901);
  const prog = [
    ["D2", ["D4", "F4", "A4", "C5"]],
    ["G1", ["D4", "G4", "B4", "D5"]],
    ["Bb1", ["D4", "F4", "Bb4", "D5"]],
    ["A1", ["C#4", "E4", "A4", "C5"]],
  ];
  const mel = [
    [[0, 4, "A4"], [4, 2, "C5"], [6, 4, "D5"], [10, 3, "F5"], [13, 3, "E5"]],
    [[0, 6, "D5"], [6, 2, "B4"], [8, 4, "G4"], [12, 4, "A4"]],
    [[0, 4, "Bb4"], [4, 2, "D5"], [6, 4, "F5"], [10, 6, "E5"]],
    [[0, 6, "C#5"], [6, 4, "A4"], [10, 6, "E5"]],
  ];
  for (let b = 0; b < 16; b++) {
    const [bN, chNotes] = prog[b % 4];
    bus.playPadChord(b * 16, 16, chNotes, {
      gain: 0.14, attack: 0.20, cutoff0: 620, cutoff1: 1550, rev: 0.55,
    });
    bus.playBass(b * 16, 14, bN, { gain: 0.24, cutoff: 480, decay: 1.8 });

    // Mystical sonar bell arpeggio & deep marimba pulse
    for (let k = 0; k < 4; k++) {
      const n = chNotes[(k + b) % chNotes.length];
      bus.playFM(b * 16 + k * 4, 3.6, n2f(n), {
        gain: 0.11, modRatio: 2.0, modIndex: 1.6, modDecay: 6.5, decay: 4.5,
        pan: (k % 2 === 0 ? -0.45 : 0.45), rev: 0.48, dly: 0.35,
      });
    }
    if (b % 2 === 1) {
      bus.playFM(b * 16 + 14, 2.0, n2f(chNotes[3]) * 2.0, {
        gain: 0.06, modRatio: 3.5, modIndex: 1.2, modDecay: 8.0, decay: 5.0, pan: 0.6, rev: 0.5, dly: 0.4,
      });
    }

    // Gentle deep-sea tribal percussion
    bus.playDrum(b * 16 + 0, "kick", { gain: 0.72 });
    bus.playDrum(b * 16 + 10, "kick", { gain: 0.55 });
    bus.playDrum(b * 16 + 6, "tom", { pitch: 0.82, gain: 0.50, pan: -0.25 });
    bus.playDrum(b * 16 + 14, "tom", { pitch: 1.05, gain: 0.45, pan: 0.25 });
    for (let h = 2; h < 16; h += 4) {
      bus.playDrum(b * 16 + h, "shaker", { gain: 0.40, pan: 0.35 });
    }

    if (b >= 4) {
      schedulePhrase(bus, b, mel[b % 4], (st, dur, note, prev) => {
        bus.playWind(st, dur, note, {
          gain: 0.14, brass: false, pan: -0.08, rev: 0.50, dly: 0.28, prevNote: prev,
        });
      });
    }
  }
  return bus.masterToStereoPCM(0.20);
}

// ============================================================================
// TRACK 14: ARCADE RIVAL BASE ("Abyssal Rivalry") - 136 BPM, 24 bars, F# Phrygian
// TRACK 15: ARCADE RIVAL CLIMAX ("Rival Overdrive") - 156 BPM, 24 bars, G# Minor Showdown
// ============================================================================
function buildArcadeRival(intense = false) {
  if (!intense) {
    const bus = new StudioBus(136, 24, 2, 902);
    const prog = [
      ["F#1", ["F#3", "A3", "C#4", "E4"]],
      ["G1", ["G3", "B3", "D4", "F#4"]],
      ["E1", ["E3", "G3", "B3", "D4"]],
      ["C#2", ["C#4", "F4", "G#4", "B4"]],
    ];
    const riffA = [
      [[0, 2, "F#5"], [2, 2, "G5"], [4, 2, "A5"], [6, 2, "C#6"], [8, 2, "B5"], [10, 2, "A5"], [12, 2, "G5"], [14, 2, "F#5"]],
      [[0, 3, "G5"], [3, 3, "B5"], [6, 2, "D6"], [8, 4, "C#6"], [12, 2, "B5"], [14, 2, "G5"]],
      [[0, 2, "E5"], [2, 2, "G5"], [4, 2, "B5"], [6, 2, "E6"], [8, 2, "D6"], [10, 2, "C#6"], [12, 2, "B5"], [14, 2, "A5"]],
      [[0, 3, "C#6"], [3, 3, "F6"], [6, 4, "G#6"], [10, 3, "F#6"], [13, 3, "E6"]],
    ];
    const riffB = [
      [[0, 2, "A5"], [2, 2, "B5"], [4, 2, "C#6"], [6, 2, "E6"], [8, 2, "D6"], [10, 2, "C#6"], [12, 2, "B5"], [14, 2, "A5"]],
      [[0, 2, "B5"], [2, 2, "D6"], [4, 2, "G6"], [6, 2, "F#6"], [8, 4, "E6"], [12, 4, "D6"]],
      [[0, 2, "G5"], [2, 2, "B5"], [4, 2, "E6"], [6, 2, "D6"], [8, 2, "C#6"], [10, 2, "B5"], [12, 2, "A5"], [14, 2, "G5"]],
      [[0, 2, "F6"], [2, 2, "G#6"], [4, 2, "C#6"], [6, 2, "F6"], [8, 4, "E6"], [12, 4, "C#6"]],
    ];
    for (let b = 0; b < 24; b++) {
      const sec = Math.floor(b / 8);
      const [bN, chNotes] = prog[b % 4];
      const isFill = (b % 4 === 3);
      bus.playPadChord(b * 16, 16, chNotes, { gain: 0.13, attack: 0.10, cutoff0: 780, cutoff1: 1950, rev: 0.36 });
      for (let st = 0; st < 16; st += 2) {
        bus.playBass(b * 16 + st, 1.8, n2f(bN) * (st % 4 === 2 ? 2.0 : 1.0), { gain: 0.28, drive: 1.7, cutoff: 1050, decay: 3.5 });
      }
      bus.playDrum(b * 16 + 0, "kick");
      bus.playDrum(b * 16 + 6, "kick", { gain: 0.85 });
      bus.playDrum(b * 16 + 10, "kick");
      bus.playDrum(b * 16 + 4, "snare");
      bus.playDrum(b * 16 + 12, "snare");
      bus.playDrum(b * 16 + 7, "ghost_snare", { pan: -0.22 });
      for (let h = 0; h < 16; h += 2) bus.playDrum(b * 16 + h, "hat", { gain: h % 4 === 2 ? 0.84 : 0.56, pan: 0.3 });
      if (isFill) {
        for (let t = 12; t < 16; t++) bus.playDrum(b * 16 + t, "snare", { gain: 0.72 + (t - 12) * 0.06 });
      }
      if (b % 4 === 0) bus.playDrum(b * 16, "crash", { gain: 0.58, pan: -0.4 });
      schedulePhrase(bus, b, (sec === 1 ? riffB : riffA)[b % 4], (st, dur, note, prev) => {
        bus.playSynthLead(st, dur, note, { gain: 0.17, pan: 0.12, rev: 0.25, dly: 0.22, cutoff0: 3600, cutoff1: 1100, drive: 2.0, squareMix: 0.32, slideFrom: prev });
      });
    }
    return bus.masterToStereoPCM(0.21);
  }

  // CLIMAX ("Rival Overdrive") - Standalone 156 BPM, 24 bars, G# Minor Anime Rival Showdown
  const bus = new StudioBus(156, 24, 2, 912);
  const prog = [
    ["G#1", ["G#3", "B3", "D#4", "F#4"]],
    ["E1", ["E3", "G#3", "B3", "E4"]],
    ["F#1", ["F#3", "A#3", "C#4", "F#4"]],
    ["D#1", ["D#3", "G3", "A#3", "D#4"]],
  ];
  const heroA = [
    [[0, 2, "G#5"], [2, 2, "B5"], [4, 2, "D#6"], [6, 2, "F#6"], [8, 2, "E6"], [10, 2, "D#6"], [12, 4, "B5"]],
    [[0, 2, "E5"], [2, 2, "G#5"], [4, 2, "B5"], [6, 2, "E6"], [8, 4, "D#6"], [12, 4, "B5"]],
    [[0, 2, "F#5"], [2, 2, "A#5"], [4, 2, "C#6"], [6, 2, "F#6"], [8, 2, "E6"], [10, 2, "C#6"], [12, 4, "A#5"]],
    [[0, 2, "D#6"], [2, 2, "G6"], [4, 2, "A#6"], [6, 2, "G6"], [8, 4, "F#6"], [12, 4, "D#6"]],
  ];
  const heroB = [
    [[0, 4, "D#6"], [4, 2, "E6"], [6, 2, "F#6"], [8, 4, "G#6"], [12, 4, "D#6"]],
    [[0, 4, "E6"], [4, 2, "D#6"], [6, 2, "B5"], [8, 4, "G#5"], [12, 4, "B5"]],
    [[0, 4, "C#6"], [4, 2, "D#6"], [6, 2, "E6"], [8, 4, "F#6"], [12, 4, "C#6"]],
    [[0, 2, "D#6"], [2, 2, "F#6"], [4, 4, "G#6"], [8, 4, "F#6"], [12, 4, "D#6"]],
  ];
  for (let b = 0; b < 24; b++) {
    const sec = Math.floor(b / 8);
    const [bN, chNotes] = prog[b % 4];
    const isFill = (b % 4 === 3);

    bus.playPadChord(b * 16, 16, chNotes, { gain: 0.15, attack: 0.08, cutoff0: 1000, cutoff1: 2500, rev: 0.34 });
    for (let st = 0; st < 16; st += 2) {
      bus.playBass(b * 16 + st, 1.8, n2f(bN) * (st % 4 === 2 ? 2.0 : 1.0), { gain: 0.29, drive: 1.9, cutoff: 1180, decay: 3.4 });
    }
    for (const cs of [0, 2, 4, 6, 8, 10, 12, 14]) {
      const openC = (cs === 0 || cs === 8);
      bus.playPowerChord(b * 16 + cs, openC ? 3.2 : 1.5, bN, { gain: openC ? 0.21 : 0.16, palmMute: !openC, drive: 3.9 });
    }
    for (const k of [0, 2, 6, 8, 10, 14]) bus.playDrum(b * 16 + k, "kick", { gain: k % 8 === 0 ? 1.0 : 0.85 });
    bus.playDrum(b * 16 + 4, "snare", { gain: 1.0 });
    bus.playDrum(b * 16 + 12, "snare", { gain: 1.0 });
    for (let h = 0; h < 16; h += 2) bus.playDrum(b * 16 + h, h % 4 === 2 ? "open_hat" : "ride", { gain: 0.68, pan: 0.34 });
    if (isFill) {
      for (let t = 12; t < 16; t++) bus.playDrum(b * 16 + t, "snare", { gain: 0.86, pan: t % 2 ? -0.3 : 0.3 });
    }
    if (b % 4 === 0) bus.playDrum(b * 16, "crash", { gain: 0.60, pan: -0.42 });
    const phr = (sec === 1 ? heroB : heroA)[b % 4];
    schedulePhrase(bus, b, phr, (st, dur, note, prev) => {
      bus.playSynthLead(st, dur, note, { gain: 0.17, pan: 0.22, rev: 0.26, dly: 0.22, cutoff0: 4200, cutoff1: 1200, drive: 2.2, squareMix: 0.34, slideFrom: prev });
      bus.playWind(st, dur, n2f(note) * 0.5, { gain: 0.14, brass: true, pan: -0.26, rev: 0.28 });
    });
  }
  return bus.masterToStereoPCM(0.21);
}

// ============================================================================
// TRACK 16: ARCADE EPILOGUE ("Legend of the Eight Arms") - 108 BPM, 16 bars, G Lydian
// ============================================================================
function buildArcadeEnding() {
  const bus = new StudioBus(108, 16, 2, 903);
  const prog = [
    ["G1", ["G3", "B3", "D4", "F#4"]],
    ["A1", ["A3", "C#4", "E4", "G#4"]],
    ["E1", ["G3", "B3", "E4", "G4"]],
    ["D2", ["F#3", "A3", "D4", "A4"]],
  ];
  const mel = [
    [[0, 4, "D5"], [4, 2, "E5"], [6, 4, "G5"], [10, 6, "F#5"]],
    [[0, 4, "E5"], [4, 2, "F#5"], [6, 4, "A5"], [10, 6, "B5"]],
    [[0, 3, "G5"], [3, 3, "A5"], [6, 4, "B5"], [10, 6, "D6"]],
    [[0, 6, "A5"], [6, 4, "F#5"], [10, 6, "G5"]],
  ];
  for (let b = 0; b < 16; b++) {
    const [bN, chNotes] = prog[b % 4];
    bus.playPadChord(b * 16, 16, chNotes, {
      gain: 0.16, choir: true, attack: 0.18, cutoff0: 900, cutoff1: 2300, rev: 0.50,
    });
    bus.playBass(b * 16, 14, bN, { gain: 0.24, cutoff: 580, decay: 1.8 });

    for (let k = 0; k < 8; k++) {
      bus.playFM(b * 16 + k * 2, 2.8, n2f(chNotes[k % chNotes.length]) * 2.0, {
        gain: 0.065, modRatio: 2.0, modIndex: 1.3, modDecay: 7.5, decay: 5.0, pan: (k % 2 ? 0.52 : -0.52), rev: 0.42, dly: 0.26,
      });
    }

    bus.playDrum(b * 16 + 0, "kick", { gain: 0.80 });
    bus.playDrum(b * 16 + 10, "kick", { gain: 0.72 });
    bus.playDrum(b * 16 + 4, "snare", { gain: 0.68 });
    bus.playDrum(b * 16 + 12, "snare", { gain: 0.68 });
    for (let h = 0; h < 16; h += 2) bus.playDrum(b * 16 + h, "ride", { gain: h % 4 === 0 ? 0.55 : 0.36, pan: 0.32 });
    if (b % 4 === 0) bus.playDrum(b * 16, "crash", { gain: 0.52, pan: -0.38 });

    schedulePhrase(bus, b, mel[b % 4], (st, dur, note, prev) => {
      bus.playWind(st, dur, note, { gain: 0.18, brass: true, pan: -0.10, rev: 0.38, dly: 0.20, prevNote: prev });
      bus.playWind(st, dur, note, { gain: 0.11, brass: false, pan: 0.20, rev: 0.45, prevNote: prev });
    });
  }
  return bus.masterToStereoPCM(0.20);
}

// ============================================================================
// BUILD & EXPORT ALL 16 TRACKS
// ============================================================================
fs.mkdirSync(OUT_DIR, { recursive: true });

const tracks = [
  ["menu_title.wav", buildMenuTitle],
  ["menu_select.wav", buildMenuSelect],
  ["stage_0_base.wav", () => buildStage0(false)],
  ["stage_0_intense.wav", () => buildStage0(true)],
  ["stage_1_base.wav", () => buildStage1(false)],
  ["stage_1_intense.wav", () => buildStage1(true)],
  ["stage_2_base.wav", () => buildStage2(false)],
  ["stage_2_intense.wav", () => buildStage2(true)],
  ["boss_base.wav", () => buildBoss(false)],
  ["boss_intense.wav", () => buildBoss(true)],
  ["victory.wav", buildVictory],
  ["arcade_map.wav", buildArcadeMap],
  ["arcade_rival_base.wav", () => buildArcadeRival(false)],
  ["arcade_rival_intense.wav", () => buildArcadeRival(true)],
  ["arcade_ending.wav", buildArcadeEnding],
];

for (const [name, fn] of tracks) {
  const outPath = path.join(OUT_DIR, name);
  const pcm = fn();
  writeStereoWav(outPath, pcm);
  const durSec = (pcm.loopSamples / SR).toFixed(2);
  const sizeKb = (fs.statSync(outPath).size / 1024).toFixed(1);
  console.log(`Generated ${name.padEnd(26)} | ${durSec}s | ${pcm.loopSamples} samples | ${sizeKb} KB`);
}
console.log("DONE: All 16 stereo tracks generated!");
