#!/usr/bin/env node
// Generates 8 painterly, border-feathered RGBA PNG textures into assets/vfx/
// to replace all legacy low-segment draw_arc, straight draw_line, and flat polygon VFX.

import fs from "node:fs";
import path from "node:path";
import zlib from "node:zlib";
import { fileURLToPath } from "node:url";

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const OUT_DIR = path.resolve(__dirname, "..", "assets", "vfx");

function makeRng(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function clamp(v, lo = 0, hi = 1) {
  return v < lo ? lo : v > hi ? hi : v;
}

function smoothstep(e0, e1, x) {
  const t = clamp((x - e0) / (e1 - e0), 0, 1);
  return t * t * (3 - 2 * t);
}

function lerp(a, b, t) {
  return a + (b - a) * t;
}

function hash2(ix, iy, seed = 17) {
  let h = (ix * 374761393 + iy * 668265263 + seed * 1442695041) | 0;
  h = (h ^ (h >>> 13)) * 1274126177;
  return ((h ^ (h >>> 16)) >>> 0) / 4294967296;
}

function vnoise(x, y, seed = 17) {
  const ix = Math.floor(x);
  const iy = Math.floor(y);
  const fx = x - ix;
  const fy = y - iy;
  const u = fx * fx * (3 - 2 * fx);
  const v = fy * fy * (3 - 2 * fy);
  const a = hash2(ix, iy, seed);
  const b = hash2(ix + 1, iy, seed);
  const c = hash2(ix, iy + 1, seed);
  const d = hash2(ix + 1, iy + 1, seed);
  return lerp(lerp(a, b, u), lerp(c, d, u), v);
}

function fbm(x, y, octaves = 4, seed = 17) {
  let val = 0;
  let amp = 0.5;
  let freq = 1.0;
  let norm = 0;
  for (let i = 0; i < octaves; i++) {
    val += amp * vnoise(x * freq, y * freq, seed + i * 31);
    norm += amp;
    freq *= 2.04;
    amp *= 0.5;
  }
  return val / norm;
}

// CRC32 + minimal PNG encoder (no external dependencies)
const CRC_TABLE = new Uint32Array(256);
for (let n = 0; n < 256; n++) {
  let c = n;
  for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
  CRC_TABLE[n] = c >>> 0;
}

function crc32(buf) {
  let c = 0xffffffff;
  for (let i = 0; i < buf.length; i++) c = CRC_TABLE[(c ^ buf[i]) & 0xff] ^ (c >>> 8);
  return (c ^ 0xffffffff) >>> 0;
}

function pngChunk(type, data) {
  const typeBuf = Buffer.from(type, "ascii");
  const lenBuf = Buffer.alloc(4);
  lenBuf.writeUInt32BE(data.length, 0);
  const crcBuf = Buffer.alloc(4);
  const crcData = Buffer.concat([typeBuf, data]);
  crcBuf.writeUInt32BE(crc32(crcData), 0);
  return Buffer.concat([lenBuf, typeBuf, data, crcBuf]);
}

function writePng(fileName, w, h, rgba) {
  fs.mkdirSync(OUT_DIR, { recursive: true });
  const raw = Buffer.alloc((w * 4 + 1) * h);
  for (let y = 0; y < h; y++) {
    const rowOff = y * (w * 4 + 1);
    raw[rowOff] = 0; // filter type 0
    for (let x = 0; x < w * 4; x++) {
      raw[rowOff + 1 + x] = rgba[y * w * 4 + x];
    }
  }
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8; // bit depth
  ihdr[9] = 6; // RGBA
  ihdr[10] = 0;
  ihdr[11] = 0;
  ihdr[12] = 0;
  const sig = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
  const idat = zlib.deflateSync(raw, { level: 9 });
  const out = Buffer.concat([sig, pngChunk("IHDR", ihdr), pngChunk("IDAT", idat), pngChunk("IEND", Buffer.alloc(0))]);
  const outPath = path.join(OUT_DIR, fileName);
  fs.writeFileSync(outPath, out);
  return { fileName, w, h, bytes: out.length };
}

function setPx(rgba, w, x, y, r, g, b, a) {
  const i = (y * w + x) * 4;
  rgba[i] = clamp(Math.round(r * 255), 0, 255);
  rgba[i + 1] = clamp(Math.round(g * 255), 0, 255);
  rgba[i + 2] = clamp(Math.round(b * 255), 0, 255);
  rgba[i + 3] = clamp(Math.round(a * 255), 0, 255);
}

function distToSegment(px, py, x1, y1, x2, y2) {
  const dx = x2 - x1;
  const dy = y2 - y1;
  const len2 = dx * dx + dy * dy;
  if (len2 <= 1e-6) return Math.hypot(px - x1, py - y1);
  const t = clamp(((px - x1) * dx + (py - y1) * dy) / len2, 0, 1);
  return Math.hypot(px - (x1 + t * dx), py - (y1 + t * dy));
}

// 1. vfx_shock_ring.png (256x256): silky-smooth feathered shockwave ring
function genShockRing() {
  const w = 256, h = 256;
  const rgba = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const dx = (x - (w - 1) * 0.5) / ((w - 1) * 0.5);
      const dy = (y - (h - 1) * 0.5) / ((h - 1) * 0.5);
      const r = Math.hypot(dx, dy);
      if (r > 0.99) continue;
      const ang = Math.atan2(dy, dx);
      const grain = 0.86 + 0.14 * fbm(Math.cos(ang) * 3.0 + 5, Math.sin(ang) * 3.0 + 5, 3, 41);
      const ringDist = Math.abs(r - 0.78);
      const core = Math.exp(-Math.pow(ringDist / 0.036, 2.0));
      const innerHalo = Math.exp(-Math.pow(Math.max(0, 0.78 - r) / 0.11, 2.0)) * 0.42;
      const outerHalo = Math.exp(-Math.pow(ringDist / 0.125, 2.0)) * 0.55;
      const edgeFade = smoothstep(0.98, 0.88, r);
      const a = clamp((core * 0.95 + outerHalo + innerHalo) * grain * edgeFade, 0, 1);
      const lum = clamp(0.84 + core * 0.16, 0, 1);
      setPx(rgba, w, x, y, lum, lum, lum, a);
    }
  }
  return writePng("vfx_shock_ring.png", w, h, rgba);
}

// 2. vfx_lightning_bolt.png (256x96): organic forked plasma arc with bloom
function genLightningBolt() {
  const w = 256, h = 96;
  const rgba = new Uint8Array(w * h * 4);
  const rng = makeRng(2025);
  const segs = [];

  function subdivide(x0, y0, x1, y1, disp, depth, thick) {
    if (depth === 0) {
      segs.push({ x0, y0, x1, y1, thick });
      return;
    }
    const mx = (x0 + x1) * 0.5;
    const my = clamp((y0 + y1) * 0.5 + (rng() * 2 - 1) * disp, 10, h - 10);
    subdivide(x0, y0, mx, my, disp * 0.54, depth - 1, thick);
    subdivide(mx, my, x1, y1, disp * 0.54, depth - 1, thick);
  }

  subdivide(14, h * 0.5, w - 14, h * 0.5, 22, 4, 2.2);
  // 4 organic branching forks
  const forks = [
    [68, h * 0.52, 118, 16],
    [108, h * 0.48, 164, h - 14],
    [152, h * 0.50, 206, 18],
    [176, h * 0.52, 224, h - 18],
  ];
  for (const [fx0, fy0, fx1, fy1] of forks) {
    subdivide(fx0, fy0, fx1, fy1, 10, 3, 1.25);
  }

  for (let y = 0; y < h; y++) {
    const ey = smoothstep(0, 10, y) * smoothstep(h - 1, h - 11, y);
    for (let x = 0; x < w; x++) {
      const ex = smoothstep(0, 14, x) * smoothstep(w - 1, w - 15, x);
      const border = ex * ey;
      if (border <= 0.001) continue;
      let core = 0;
      let glow = 0;
      for (const s of segs) {
        const d = distToSegment(x, y, s.x0, s.y0, s.x1, s.y1);
        core = Math.max(core, Math.exp(-Math.pow(d / s.thick, 2.0)));
        glow = Math.max(glow, Math.exp(-Math.pow(d / (s.thick * 5.2), 1.6)) * 0.62);
      }
      const a = clamp((core + glow) * border, 0, 1);
      if (a > 0.003) {
        const lum = clamp(0.82 + core * 0.18, 0, 1);
        setPx(rgba, w, x, y, lum, lum, lum, a);
      }
    }
  }
  return writePng("vfx_lightning_bolt.png", w, h, rgba);
}

// 3. vfx_water_plume.png (192x320): rising hydro-jet with feathered misty crown (zero flat top edge!)
function genWaterPlume() {
  const w = 192, h = 320;
  const rgba = new Uint8Array(w * h * 4);
  const rng = makeRng(3030);
  const bubbles = [];
  for (let i = 0; i < 36; i++) {
    bubbles.push({
      x: 0.5 + (rng() - 0.5) * 0.52,
      y: 0.12 + rng() * 0.78,
      r: 0.018 + rng() * 0.036,
    });
  }

  for (let y = 0; y < h; y++) {
    const v = 1.0 - y / (h - 1); // 0 = bottom base, 1 = top spray crown
    const topFade = smoothstep(1.0, 0.56, v);
    const botFade = smoothstep(0.0, 0.06, v);
    const crownSpread = lerp(0.18, 0.44, Math.pow(v, 0.72));
    for (let x = 0; x < w; x++) {
      const u = x / (w - 1);
      const sway = Math.sin(v * 7.5) * 0.035;
      const dist = Math.abs(u - 0.5 - sway);
      const n1 = fbm(u * 6.5, v * 9.0, 4, 71);
      const n2 = fbm(u * 13.0 + n1 * 0.8, v * 16.0, 3, 97);
      const jetWidth = crownSpread * (0.76 + 0.44 * n1);
      const sideFade = smoothstep(jetWidth, jetWidth * 0.18, dist);
      const core = smoothstep(jetWidth * 0.46, 0.02, dist) * (0.72 + 0.28 * n2);
      const streaks = Math.pow(clamp(n2, 0, 1), 1.6) * sideFade;

      let bub = 0;
      for (const b of bubbles) {
        const bd = Math.hypot(u - b.x, (v - b.y) * 1.45);
        if (bd < b.r) {
          const rim = smoothstep(b.r * 0.55, b.r * 0.88, bd) * smoothstep(b.r, b.r * 0.85, bd);
          bub = Math.max(bub, rim * 0.95);
        }
      }

      const mist = sideFade * (0.48 + 0.52 * n1) * topFade * botFade;
      const a = clamp((mist * 0.82 + core * 0.45 + bub * 0.55) * topFade * botFade, 0, 0.98);
      if (a > 0.004) {
        const whiteAmt = clamp(core * 0.75 + streaks * 0.35 + bub * 0.85 + smoothstep(0.60, 0.92, v) * 0.4, 0, 1);
        const r = lerp(0.55, 1.0, whiteAmt);
        const g = lerp(0.88, 1.0, whiteAmt);
        const b = 1.0;
        setPx(rgba, w, x, y, r, g, b, a);
      }
    }
  }
  return writePng("vfx_water_plume.png", w, h, rgba);
}

// 4. vfx_mist_puff.png (160x160): soft volumetric FBM cloud / ink / steam puff
function genMistPuff() {
  const w = 160, h = 160;
  const rgba = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const dx = (x - (w - 1) * 0.5) / ((w - 1) * 0.5);
      const dy = (y - (h - 1) * 0.5) / ((h - 1) * 0.5);
      const r = Math.hypot(dx, dy);
      if (r >= 0.99) continue;
      const n = fbm(dx * 2.3 + 4.0, dy * 2.3 + 4.0, 4, 123);
      const billow = smoothstep(0.95, 0.25, r + (n - 0.5) * 0.46);
      const a = clamp(Math.pow(billow, 1.45) * 0.92, 0, 1);
      const lum = clamp(0.80 + n * 0.20 + (1.0 - r) * 0.08, 0, 1);
      setPx(rgba, w, x, y, lum, lum, lum, a);
    }
  }
  return writePng("vfx_mist_puff.png", w, h, rgba);
}

// 5. vfx_ink_puddle.png (320x112): organic scalloped liquid ink pool with wet sheen
function genInkPuddle() {
  const w = 320, h = 112;
  const rgba = new Uint8Array(w * h * 4);
  const drops = [
    [-0.86, -0.18, 0.075],
    [0.88, 0.16, 0.085],
    [-0.64, 0.62, 0.068],
    [0.62, -0.60, 0.070],
    [0.93, -0.26, 0.048],
    [-0.92, 0.28, 0.045],
  ];
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const dx = (x - (w - 1) * 0.5) / ((w - 1) * 0.5);
      const dy = (y - (h - 1) * 0.5) / ((h - 1) * 0.5);
      const ang = Math.atan2(dy, dx);
      const r = Math.hypot(dx, dy);
      const n = fbm(Math.cos(ang) * 2.2 + 3.0, Math.sin(ang) * 2.2 + 3.0, 3, 211);
      const lobe = 0.72 + 0.09 * Math.sin(ang * 5.0 + 0.5) + 0.06 * Math.cos(ang * 9.0) + (n - 0.5) * 0.14;
      let a = smoothstep(lobe + 0.05, lobe - 0.04, r);
      for (const [ox, oy, orad] of drops) {
        const dd = Math.hypot(dx - ox, (dy - oy) * 0.85);
        a = Math.max(a, smoothstep(orad + 0.025, orad - 0.02, dd));
      }
      if (a <= 0.004) continue;
      // Soft glossy highlight near top-left + subtle bright outer rim
      const sheen = Math.exp(-Math.pow(Math.hypot(dx + 0.24, dy + 0.30) / 0.34, 2.0)) * 0.32;
      const rim = smoothstep(lobe - 0.16, lobe - 0.03, r) * smoothstep(lobe + 0.02, lobe - 0.03, r) * 0.26;
      const lum = clamp(0.68 + sheen + rim, 0, 1);
      setPx(rgba, w, x, y, lum, lum, lum, a);
    }
  }
  return writePng("vfx_ink_puddle.png", w, h, rgba);
}

// 6. vfx_floor_crack.png (256x80): organic branching seafloor rock fissure decal
function genFloorCrack() {
  const w = 256, h = 80;
  const rgba = new Uint8Array(w * h * 4);
  const rng = makeRng(6060);
  const segs = [];

  function branch(x0, y0, ang, len, thick, depth) {
    if (depth <= 0 || len < 6) return;
    const x1 = clamp(x0 + Math.cos(ang) * len, 6, w - 7);
    const y1 = clamp(y0 + Math.sin(ang) * len, 6, h - 7);
    segs.push({ x0, y0, x1, y1, thick });
    branch(x1, y1, ang + (rng() - 0.5) * 0.65, len * 0.72, thick * 0.74, depth - 1);
    if (rng() < 0.75) {
      branch(x1, y1, ang + (rng() < 0.5 ? -1 : 1) * (0.45 + rng() * 0.55), len * 0.55, thick * 0.58, depth - 1);
    }
  }

  const cx = w * 0.5, cy = h * 0.48;
  branch(cx, cy, 0.06, 38, 3.8, 3);
  branch(cx, cy, Math.PI - 0.08, 40, 3.8, 3);
  branch(cx, cy, -0.58, 28, 2.6, 2);
  branch(cx, cy, Math.PI + 0.55, 28, 2.6, 2);
  branch(cx, cy, 0.62, 24, 2.4, 2);
  branch(cx, cy, Math.PI - 0.52, 24, 2.4, 2);

  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      let dMin = 999;
      let tAt = 1.0;
      for (const s of segs) {
        const d = distToSegment(x, y, s.x0, s.y0, s.x1, s.y1);
        if (d < dMin) {
          dMin = d;
          tAt = s.thick;
        }
      }
      const n = fbm(x * 0.14, y * 0.14, 2, 77);
      const fissure = smoothstep(tAt * 1.15, tAt * 0.25, dMin + (n - 0.5) * 1.2);
      const ao = smoothstep(tAt * 3.8, tAt * 0.4, dMin) * 0.42;
      const a = clamp(Math.max(fissure * 0.92, ao), 0, 1);
      if (a > 0.005) {
        const rimHi = smoothstep(tAt * 2.1, tAt * 1.1, dMin) * (1.0 - fissure) * 0.28;
        const lum = clamp(0.06 + rimHi, 0, 0.45);
        setPx(rgba, w, x, y, lum * 0.85, lum * 0.95, lum * 1.15, a);
      }
    }
  }
  return writePng("vfx_floor_crack.png", w, h, rgba);
}

// 7. vfx_spark_star.png (192x192): optical feathered anime impact flare
function genSparkStar() {
  const w = 192, h = 192;
  const rgba = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const dx = (x - (w - 1) * 0.5) / ((w - 1) * 0.5);
      const dy = (y - (h - 1) * 0.5) / ((h - 1) * 0.5);
      const r = Math.hypot(dx, dy);
      if (r >= 0.99) continue;
      const core = Math.exp(-Math.pow(r / 0.16, 1.8));
      const bloom = Math.exp(-Math.pow(r / 0.42, 1.6)) * 0.48;
      // 4 primary long cross rays
      const rayH = Math.exp(-Math.abs(dy) / (0.028 * (1.0 - r * 0.55 + 0.08))) * smoothstep(0.96, 0.05, Math.abs(dx));
      const rayV = Math.exp(-Math.abs(dx) / (0.028 * (1.0 - r * 0.55 + 0.08))) * smoothstep(0.96, 0.05, Math.abs(dy));
      // 4 secondary diagonal rays
      const u1 = (dx + dy) * 0.7071;
      const v1 = (dx - dy) * 0.7071;
      const rayD1 = Math.exp(-Math.abs(v1) / 0.020) * smoothstep(0.68, 0.04, Math.abs(u1)) * 0.72;
      const rayD2 = Math.exp(-Math.abs(u1) / 0.020) * smoothstep(0.68, 0.04, Math.abs(v1)) * 0.72;
      const a = clamp((core + bloom + Math.max(rayH, rayV) * 0.85 + Math.max(rayD1, rayD2)) * smoothstep(0.99, 0.82, r), 0, 1);
      const lum = clamp(0.86 + core * 0.14, 0, 1);
      setPx(rgba, w, x, y, lum, lum, lum, a);
    }
  }
  return writePng("vfx_spark_star.png", w, h, rgba);
}

// 8. vfx_vortex_ring.png (256x96): perspective-tilted swirling energy/wind ribbon
function genVortexRing() {
  const w = 256, h = 96;
  const rgba = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      const dx = (x - (w - 1) * 0.5) / ((w - 1) * 0.5);
      const dy = (y - (h - 1) * 0.5) / ((h - 1) * 0.5);
      const r = Math.hypot(dx, dy);
      if (r >= 0.99) continue;
      const ang = Math.atan2(dy, dx); // -PI..PI
      const grain = 0.78 + 0.22 * fbm(dx * 3.5 + 3, dy * 3.5 + 3, 3, 307);
      // Tapered dual swirl bands around ellipse perimeter
      const band1 = Math.exp(-Math.pow((r - 0.78) / 0.10, 2.0));
      const band2 = Math.exp(-Math.pow((r - 0.58) / 0.075, 2.0)) * 0.65;
      const taper = 0.45 + 0.55 * (0.5 + 0.5 * Math.sin(ang * 2.0 + 0.6));
      const edgeFade = smoothstep(0.98, 0.84, r);
      const a = clamp((band1 + band2) * taper * grain * edgeFade, 0, 1);
      const lum = clamp(0.84 + band1 * 0.16, 0, 1);
      setPx(rgba, w, x, y, lum, lum, lum, a);
    }
  }
  return writePng("vfx_vortex_ring.png", w, h, rgba);
}

const results = [
  genShockRing(),
  genLightningBolt(),
  genWaterPlume(),
  genMistPuff(),
  genInkPuddle(),
  genFloorCrack(),
  genSparkStar(),
  genVortexRing(),
];

let total = 0;
for (const r of results) {
  total += r.bytes;
  console.log(`Generated ${r.fileName.padEnd(24)} | ${r.w}x${r.h} | ${(r.bytes / 1024).toFixed(1)} KB`);
}
console.log(`DONE: ${results.length} VFX textures (${(total / 1024).toFixed(1)} KB raw PNG).`);
