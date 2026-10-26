#!/usr/bin/env node
'use strict';
/*
 * Differential oracle for scroll-capture stitching.
 *
 * Feeds the ORIGINAL StitchEngine (app.asar dist/src/services/ClipboardManager/
 * scrollStitch) synthetic scroll sessions and records every frame's status
 * plus a hash of the finished image. The frames are generated from integer
 * hashes only, so test/differential/scroll_stitch_oracle_test.dart rebuilds
 * them bit for bit and requires the Dart port to give the same results.
 *
 * Usage:
 *   node --permission --allow-fs-read=<distSrc>,<thisDir> --allow-fs-write=<outDir> \
 *        tool/oracle/scroll_stitch_oracle.js <path-to app.asar/dist/src> <out.json>
 */
const path = require('path');
const fs = require('fs');

const [, , distSrc, outFile] = process.argv;
if (!distSrc || !outFile) {
  console.error('usage: scroll_stitch_oracle.js <dist/src> <out.json>');
  process.exit(2);
}
const { StitchEngine } = require(path.resolve(distSrc, 'services/ClipboardManager/scrollStitch/stitchEngine.js'));

// ------------------------------------------------------------ frames
// Keep in step with the generator in scroll_stitch_oracle_test.dart.

function mix(a, b, c) {
  let h = Math.imul(a, 0x9e3779b1) ^ Math.imul(b, 0x85ebca77) ^ Math.imul(c, 0xc2b2ae3d);
  h ^= h >>> 15;
  h = Math.imul(h, 0x2c1b3c6d);
  h ^= h >>> 12;
  return h >>> 0;
}

/** Page pixel (r, g, b) at column x, page row y: lines of "words", rules, and
 *  coloured blocks, on a light background. */
function pagePixel(seed, x, y) {
  const line = Math.floor(y / 22);
  const inLine = y % 22;
  if (line % 13 === 7) {
    // A picture: smooth colour that changes per row.
    return [(y * 3 + x) & 255, (y * 7) & 255, (x * 5 + line) & 255];
  }
  if (line % 10 === 4 && inLine === 18) return [200, 200, 205];
  if (inLine >= 16) return [250, 250, 250];
  const word = Math.floor(x / 36);
  const lineLen = 3 + (mix(seed, line, 1) % 6);
  if (word >= lineLen || x % 36 >= 30 || mix(seed, line, word + 100) % 7 === 0) return [250, 250, 250];
  // Glyphs: thin vertical strokes, sparse like real text.
  const glyph = Math.floor((x % 36) / 6);
  const g = mix(seed, line * 8 + glyph, word);
  const col = x % 6;
  const stroke = col === g % 5 || (inLine === 3 + (g % 9) && col < 4);
  return stroke && inLine >= 2 ? [28, 28, 32] : [250, 250, 250];
}

function frameAt(spec, offset) {
  const { width: w, height: h, sidebar, header, footer, floating, seed } = spec;
  const data = new Uint8Array(w * h * 4);
  for (let y = 0; y < h; y++) {
    for (let x = 0; x < w; x++) {
      let px;
      if (floating && x >= floating.x && x < floating.x + floating.w && y >= floating.y && y < floating.y + floating.h) {
        px = [40, 90, 220];
      } else if (x < sidebar) {
        px = [(30 + (y % 50)) & 255, 60, (90 + ((x * 3) % 40)) & 255];
      } else if (y < header) {
        px = [235, 235, (x * 2 + y) & 255];
      } else if (y >= h - footer) {
        px = [(x + y * 3) & 255, 240, 240];
      } else {
        px = pagePixel(seed, x - sidebar, offset + y);
      }
      const i = (y * w + x) * 4;
      data[i] = px[0];
      data[i + 1] = px[1];
      data[i + 2] = px[2];
      data[i + 3] = 255;
    }
  }
  return { width: w, height: h, data };
}

function fnv(bytes) {
  let h = 0x811c9dc5;
  for (let i = 0; i < bytes.length; i++) h = Math.imul(h ^ bytes[i], 0x01000193);
  return h >>> 0;
}

const range = (from, to, step) => {
  const out = [];
  for (let v = from; step > 0 ? v <= to : v >= to; v += step) out.push(v);
  return out;
};
const hold = (v, n) => Array(n).fill(v);

const base = { width: 200, height: 240, sidebar: 0, header: 0, footer: 0, floating: null };
const SCENARIOS = [
  { name: 'plain down', spec: { ...base, seed: 11 }, offsets: [0, 0, 0, ...range(30, 900, 47), ...hold(900, 3)] },
  {
    name: 'sidebar, sticky header and footer',
    spec: { ...base, seed: 12, sidebar: 36, header: 24, footer: 18 },
    offsets: [0, 0, ...range(20, 1100, 53), ...hold(1100, 2)],
  },
  {
    name: 'down, back up, down again',
    spec: { ...base, seed: 13 },
    offsets: [0, ...range(40, 700, 60), ...range(650, 200, -70), ...range(260, 1000, 61)],
  },
  { name: 'starts at the bottom, scrolls up', spec: { ...base, seed: 14 }, offsets: [1200, ...range(1150, 300, -45)] },
  {
    name: 'fling past recognition, then settle',
    spec: { ...base, seed: 15 },
    offsets: [0, 50, 110, 170, 900, ...hold(900, 10), 960, 1010, ...hold(1010, 2)],
  },
  {
    name: 'floating button over the content',
    spec: { ...base, seed: 16, floating: { x: 150, y: 110, w: 30, h: 30 } },
    offsets: [0, ...range(35, 800, 41)],
  },
  { name: 'idle auto-stop', spec: { ...base, seed: 17 }, offsets: [0, 60, 120, ...hold(120, 27)] },
];

const results = SCENARIOS.map(({ name, spec, offsets }) => {
  const engine = new StitchEngine();
  const statuses = offsets.map((o) => engine.submitFrame(frameAt(spec, o)));
  const canvas = engine.canvas;
  const image = canvas === null ? new Uint8Array(0) : canvas.toBuffer();
  return { name, spec, offsets, statuses, height: engine.height, imageHash: fnv(image) };
});

fs.writeFileSync(outFile, JSON.stringify({ meta: { generated: 'scroll_stitch_oracle.js' }, scenarios: results }));
console.error(`wrote ${results.length} scenarios to ${outFile}`);
