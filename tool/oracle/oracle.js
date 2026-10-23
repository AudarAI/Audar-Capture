#!/usr/bin/env node
'use strict';
/*
 * Differential-test oracle.
 *
 * Runs selected *original* Speakly modules (pure, dependency-free JS from the
 * extracted app.asar) on a fixed set of edge-case + seeded-random inputs, and
 * writes {suite: [{args, out}]} to a JSON fixture. The Dart tests replay the
 * same inputs against the Flutter reimplementation and require equal outputs.
 *
 * Usage (run from anywhere; nothing is loaded from the CWD):
 *   node --permission --allow-fs-read=<distSrc>,<thisDir> --allow-fs-write=<outDir> \
 *        tool/oracle/oracle.js <path-to app.asar/dist/src> <out.json>
 *
 * Only the modules listed in LOAD below are ever required. Electron-coupled
 * dependencies (EnvProvider) are replaced with inert stubs; the signing key used
 * here is a fake test value, never the app's real secret.
 */
const path = require('path');
const fs = require('fs');
const zlib = require('zlib');
const Module = require('module');

const [, , distSrc, outFile] = process.argv;
if (!distSrc || !outFile) {
  console.error('usage: oracle.js <dist/src> <out.json>');
  process.exit(2);
}

const TEST_AK = 'a101';
const TEST_SK = 'TEST-ONLY-NOT-THE-REAL-SECRET-00';

// ---------------------------------------------------------------- stubs
let pinnedRandomBytes = null;
const realCrypto = require('crypto');
const cryptoStub = new Proxy(realCrypto, {
  get(t, k) {
    if (k === 'randomBytes' && pinnedRandomBytes) return () => Buffer.from(pinnedRandomBytes);
    return t[k];
  },
});
// i18n lookups echo the key and params, so outputs stay language-neutral.
const i18nStub = { __esModule: true, default: { t: (key, params) => (params ? `${key}|${JSON.stringify(params)}` : key) } };
const STUBS = {
  '../config/EnvProvider': {
    envProvider: { servicesAK: TEST_AK, servicesSK: TEST_SK, hasServiceCredentials: true },
  },
  '../../services/I18nService': i18nStub,
  '../../../services/I18nService': i18nStub,
};
const origLoad = Module._load;
Module._load = function (request, parent, isMain) {
  if (Object.prototype.hasOwnProperty.call(STUBS, request)) return STUBS[request];
  if (request === 'crypto' && parent && parent.filename.endsWith(path.join('utils', 'pkce.js'))) return cryptoStub;
  return origLoad.apply(this, arguments);
};
const quietLog = console.log;
console.log = () => {};

const LOAD = {
  tlv: 'utils/BinaryTLV.js',
  flowTlv: 'services/flow/flowTlv.js',
  flowProtocol: 'services/flow/flowProtocol.js',
  transcript: 'utils/transcriptText.js',
  gate: 'services/dictationMiddleResultGate.js',
  ctx: 'utils/contextFormatter.js',
  mask: 'utils/maskForLog.js',
  pkce: 'utils/pkce.js',
  launchArgs: 'utils/launchArgs.js',
  feed: 'utils/updateFeedInfo.js',
  notes: 'utils/updateReleaseNotes.js',
  dist: 'utils/distributionResolver.js',
  lang: 'utils/languageVariants.js',
  stack: 'utils/RecordingTipStackLayout.js',
  bounds: 'main/recordingTipBoundsLayout.js',
  pointer: 'main/pointerGeometry.js',
  winSize: 'main/mainWindowSize.js',
  constants: 'config/constants.js',
  err: 'utils/ErrorCode.js',
  oggW: 'utils/OggOpusWriter.js',
  oggR: 'utils/OggOpusReader.js',
  hk: 'services/types/HotkeyBinding.js',
  kb: 'services/Keyboard.js',
  blank: 'main/selectionBlank.js',
  reset: 'services/EditFieldReset.js',
  tlang: 'main/TranslationLanguages.js',
  selTr: 'main/selectionTranslateRequest.js',
  isLogin: 'services/authIsLogin.js',
  corpus: 'services/imStylePastedCorpus.js',
  imSrc: 'services/imStyleSources.js',
  wav: 'renderer/WavEncoder.js',
  apiAuth: 'utils/ApiAuth.js',
  nbs: 'services/nativeBridgeStatus.js',
  sqp: 'services/screenQueryPermission.js',
  dragSlot: 'main/permissionDragHelperPlacement.js',
  clipLogic: 'services/ClipboardManager/ClipboardMonitorLogic.js',
  clipUtils: 'renderer/clipboard-panel/utils.js',
  clipModel: 'renderer/components/clipboardPage/clipboardPageModel.js',
};
const M = {};
for (const [k, rel] of Object.entries(LOAD)) M[k] = require(path.resolve(distSrc, rel));
// The stats word counter lives in a dependency (app.asar/node_modules), not in dist/src.
const WORDS_SUM = path.resolve(distSrc, '../../node_modules/du-node-utils/lib/WordsSum.js');
M.words = require(WORDS_SUM);

// ---------------------------------------------------------------- helpers
function rng(seed) {
  // mulberry32
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}
const R = rng(20261021);
const ri = (lo, hi) => lo + Math.floor(R() * (hi - lo + 1));
const pick = (arr) => arr[ri(0, arr.length - 1)];
const CHARS = [...'abcXYZ019 -_:.#%+/', ' ', '\t', '\n', '\r', ' ', '\u0085', ' ', '﻿', '​', '　', '你', '好', 'é', '😀', '<', '>', '"', "'", '\\'];
const rstr = (max = 12, pool = CHARS) => Array.from({ length: ri(0, max) }, () => pick(pool)).join('');
const rbytes = (max) => Buffer.from(Array.from({ length: ri(0, max) }, () => ri(0, 255)));
const hex = (b) => Buffer.from(b).toString('hex');
const unhex = (h) => Buffer.from(h, 'hex');

/** JSON-safe normalisation of outputs (Buffers → {$hex}, undefined → {$undef}). */
function norm(v) {
  if (v === undefined) return { $undef: true };
  if (v === null) return null;
  if (Buffer.isBuffer(v) || v instanceof Uint8Array) return { $hex: hex(v) };
  if (typeof v === 'bigint') return { $big: v.toString() };
  if (v instanceof Date) return { $date: isNaN(v) ? null : v.getTime() };
  if (typeof v === 'number' && !Number.isFinite(v)) return { $num: String(v) };
  if (Array.isArray(v)) return v.map(norm);
  if (typeof v === 'object') {
    const o = {};
    for (const k of Object.keys(v)) o[k] = norm(v[k]);
    return o;
  }
  return v;
}
function run(fn) {
  try {
    return norm(fn());
  } catch (e) {
    return { $error: String(e && e.message) };
  }
}

const OUT = {};
function suite(name, cases, fn) {
  OUT[name] = cases.map((args) => ({ args: norm(args), out: run(() => fn(...args)) }));
}
const times = (n, f) => Array.from({ length: n }, (_, i) => f(i));

// ================================================================ P: protocol
suite('tlv.build',
  [[1, ''], [2, '7b7d'], [4294967295, 'ff'], [0, '00'], [-1, ''], [4294967296, ''], ...times(20, () => [ri(0, 5), hex(rbytes(40))])],
  (type, h) => M.tlv.buildTLVFrame(type, unhex(h)));

const jsonSamples = [{}, [], 'x', 0, null, { a: 1, b: [1, 2, { c: 'd' }] }, { s: 'é你😀\n\t"\\' }, { big: 'x'.repeat(5000) }, { ctrl: '\u0001\u001f\u007f ' }];
suite('tlv.buildJson',
  [...jsonSamples.map((j) => [JSON.stringify(j), 4096]), ['', 0], ['', 1], ['{"a":1}', 7], ['{"a":1}', 8], ['é', 2], ['é', 3], ...times(15, () => [rstr(30), ri(0, 60)])],
  (json, thr) => {
    const f = M.tlv.buildJsonTLVFrame(json, thr);
    const p = M.tlv.parseTLVFrame(f);
    const body = p.type === 3 ? zlib.gunzipSync(p.payload) : p.payload;
    return { type: p.type, body: body.toString('utf8') };
  });

const tlvParseInputs = [[''], ['01000000'], ['0100000000000000'], ['010000000300000061'], ['01000000030000006162'], ['0200000003000000616263ffff'], ['020000000000000099']];
suite('tlv.parse', [...tlvParseInputs, ...times(25, () => {
  const t = ri(0, 4); const p = rbytes(20); let f = Buffer.concat([M.tlv.buildTLVFrame(t, p), rbytes(4)]);
  f = f.subarray(0, ri(0, f.length)); return [hex(f)];
})], (h) => M.tlv.parseTLVFrame(unhex(h)));

function frameStreamCase(maxLen) {
  const frames = times(ri(1, 4), () => M.tlv.buildTLVFrame(ri(1, 4), rbytes(12)));
  let all = Buffer.concat(frames);
  if (R() < 0.25) all = Buffer.concat([all, M.tlv.buildTLVFrame(1, Buffer.alloc(ri(20, 40)))]);
  const chunks = []; let i = 0;
  while (i < all.length) { const n = ri(0, 9); chunks.push(hex(all.subarray(i, i + n))); i += n; }
  chunks.push(hex(M.tlv.buildTLVFrame(2, Buffer.from('z'))));
  return [maxLen, chunks];
}
suite('tlv.stream',
  [[null, ['0100000002000000aabb']], [2, ['0100000002000000aabb']], [1, ['0100000002000000aabb', '0100000000000000']], [3, ['0100000003000000', 'aabbcc0200000000000000']], [null, []],
    ...times(30, () => frameStreamCase(R() < 0.5 ? null : ri(10, 30)))],
  (maxLen, chunks) => {
    const d = maxLen === null ? new M.tlv.TlvStreamDecoder() : new M.tlv.TlvStreamDecoder(maxLen);
    return chunks.map((c) => {
      let r; try { r = { frames: d.feed(unhex(c)).map((f) => ({ type: f.type, payload: hex(f.payload) })) }; } catch (e) { r = { error: e.message }; }
      r.pending = d.pendingBytes(); return r;
    });
  });

suite('flow.buildSessionValue',
  [['', ''], ['abc', '00ff'], ['你好', '01'], ['x'.repeat(64), ''], ['x'.repeat(65), ''], ['é'.repeat(32), ''], ['é'.repeat(33), ''], ...times(10, () => [rstr(10), hex(rbytes(8))])],
  (sid, h) => M.flowTlv.buildFlowSessionValue(sid, unhex(h)));

suite('flow.parseSessionValue',
  [[''], ['00'], ['0000'], ['000099'], ['0300616263ff'], ['0300616263'], ['030061'], ['4100' + '61'.repeat(65)], ['4000' + '61'.repeat(64) + '01'], ['0200ffff00'],
    ...times(15, () => [hex(rbytes(10))])],
  (h) => M.flowTlv.parseFlowSessionValue(unhex(h)));

suite('flow.buildEnvelope',
  [['', 'ping', { timestamp: 1 }, undefined], ['s1', 'forward', { type: 'commit', data: {} }, undefined], ['s1', 'forward', { big: 'y'.repeat(5000) }, undefined], ['s2', 'x', {}, 0], ['s2', 'x', { a: 'b' }, 1000],
    ...times(10, () => [rstr(6), rstr(6), { v: rstr(20), n: ri(0, 99) }, R() < 0.5 ? undefined : ri(0, 80)])],
  (sid, name, payload, thr) => {
    const f = thr === undefined ? M.flowTlv.buildFlowEnvelopeTlv(sid, name, payload) : M.flowTlv.buildFlowEnvelopeTlv(sid, name, payload, thr);
    const p = M.tlv.parseTLVFrame(f);
    const v = M.flowTlv.parseFlowSessionValue(p.payload);
    const body = p.type === 3 ? zlib.gunzipSync(v.body) : v.body;
    return { type: p.type, sid: v.sessionId, body: body.toString('utf8') };
  });

function flowValue(sid, bodyBuf) { return hex(M.flowTlv.buildFlowSessionValue(sid, bodyBuf)); }
const env = (o) => Buffer.from(JSON.stringify(o));
suite('flow.parseTlvPayload', [
  [1, flowValue('s', Buffer.from([1, 2, 3]))],
  [2, flowValue('s', env({ name: 'forward', payload: { type: 'finish', data: { has_voice: true } } }))],
  [3, flowValue('s', zlib.gzipSync(env({ name: 'forward', payload: { x: 1 } })))],
  [3, flowValue('s', env({ name: 'forward' }))],
  [2, flowValue('', env({ name: 'welcome', payload: { ts: 1, protocol: 'flow_tlv_v2' } }))],
  [2, flowValue('s', env({ name: 'n', payload: null }))],
  [2, flowValue('s', env({ name: 'n', payload: [1, 2] }))],
  [2, flowValue('s', env({ name: 'n', payload: 'str' }))],
  [2, flowValue('s', env({ name: 'n', payload: 0 }))],
  [2, flowValue('s', env({ name: 5, payload: {} }))],
  [2, flowValue('s', env([1, 2]))],
  [2, flowValue('s', env(null))],
  [2, flowValue('s', env('str'))],
  [2, flowValue('s', Buffer.from('{bad json'))],
  [4, flowValue('s', Buffer.from([1]))],
  [9, flowValue('s', Buffer.from([1]))],
  [2, '01'],
  [1, ''],
], (t, h) => M.flowTlv.parseFlowTlvPayload(t, unhex(h)));

suite('flow.streamDecoder', times(15, () => {
  const parts = times(ri(1, 4), () => {
    const k = ri(0, 3);
    if (k === 0) return M.flowTlv.buildFlowAudioTlv(rstr(4, [...'abc']), rbytes(6));
    if (k === 1) return M.flowTlv.buildFlowEnvelopeTlv(rstr(4, [...'abc']), 'forward', { type: 'transcription_delta', data: { text: rstr(8) } });
    if (k === 2) return M.tlv.buildTLVFrame(4, rbytes(5));
    return M.tlv.buildTLVFrame(2, Buffer.from('nope'));
  });
  const all = Buffer.concat(parts); const chunks = []; let i = 0;
  while (i < all.length) { const n = ri(1, 15); chunks.push(hex(all.subarray(i, i + n))); i += n; }
  return [chunks];
}), (chunks) => {
  const d = new M.flowTlv.FlowTlvStreamDecoder();
  return chunks.map((c) => d.feed(unhex(c)));
});

suite('flow.parseMessage', [[{ name: 'a', payload: { b: 1 } }], [{ name: 'a' }], [{ payload: {} }], [null], [[]], ['x'], [{ name: '', payload: [] }], [{ name: 'a', payload: false }]],
  (raw) => M.flowProtocol.parseMessage(raw));

// ================================================================ A: audio
suite('ogg.build', [
  [[], 24000, 1, 120, 312, 0.5],
  [['aa'], 24000, 1, 60, 312, 0.1],
  [['f8ff', '00'.repeat(255), '11'.repeat(256), '22'.repeat(510)], 48000, 2, 20, 3840, 0.999],
  ...times(6, () => [times(ri(1, 5), () => hex(rbytes(300))), pick([16000, 24000, 48000]), ri(1, 2), pick([20, 40, 60, 120, 2.5]), ri(0, 4000), R()]),
], (packets, rate, ch, ms, pre, rnd) => {
  const saved = Math.random; Math.random = () => rnd;
  try { return M.oggW.buildOggOpusFile(packets.map(unhex), rate, ch, ms, pre); } finally { Math.random = saved; }
});

const oggSample = (pk, ms) => { const s = Math.random; Math.random = () => 0.25; try { return M.oggW.buildOggOpusFile(pk.map((x) => Buffer.from(x, 'hex')), 24000, 1, ms, 312); } finally { Math.random = s; } };
const ogg1 = oggSample(['aa', 'bbbb', 'cc'], 60);
suite('ogg.parse', [
  [hex(ogg1)], [hex(ogg1.subarray(0, ogg1.length - 2))], [hex(oggSample([], 60))], [hex(oggSample(['01'], 20))], ['4f676753'], ['00112233'], [''],
  [hex(oggSample(['00'.repeat(600), '01'], 120))],
], (h) => M.oggR.parseOggOpus(unhex(h)));
suite('ogg.magic', [[''], ['4f676753'], ['4f6767'], ['52494646aa'], ['5249'], ['4f67675300']],
  (h) => ({ ogg: M.oggR.isOggFile(unhex(h)), wav: M.oggR.isWavFile(unhex(h)) }));
suite('ogg.crc', [[''], ['00'], ['4f676753'], ...times(8, () => [hex(rbytes(64))])],
  (h) => {
    // computeOggPageCrc zeroes bytes 22..25 first; feed it a 27+ byte buffer
    const b = Buffer.concat([Buffer.alloc(27), unhex(h)]);
    return M.oggW.computeOggPageCrc(b);
  });

const wavCases = [[24000, 1, 16, []], [24000, 1, 16, [[0, 1, -1, 32767, -32768]]], [48000, 2, 16, [[1, 2], [3]]], ...times(4, () => [pick([8000, 16000, 24000]), ri(1, 2), 16, times(ri(0, 3), () => times(ri(0, 6), () => ri(-32768, 32767)))])];
const wavResults = [];

// ================================================================ D/M: pure helpers
const gateParams = [];
for (const mode of ['dictation', 'hands-free', 'hands-free-no-wake', 'custom-instruction', 'screen-query', 'translation', undefined, '']) {
  for (const sq of [true, false, undefined, 1, 0]) for (const se of [true, false, undefined, 'x', 0]) gateParams.push([{ mode, screenQueryActive: sq, settingEnabled: se }]);
}
suite('gate.show', gateParams, (p) => M.gate.shouldShowDictationMiddleResult(p));
suite('gate.wire', gateParams, (p) => M.gate.wantsPartialResultsWireValue(p));

const segs = () => times(ri(0, 5), () => ({
  speaker: pick(['Alice', ' Bob ', 'Hallucination', ' Hallucination ', 'hallucination', '', null, undefined]),
  text: pick(['hello', '  spaced  ', '', '   ', null, 'line\nbreak', rstr(10)]),
  start_ms: pick([0, 499, 500, 1499, 2500, 3599999, 3600000, 360000000, -5, '1200', '12.9', '', null, undefined, NaN, 'abc', 1e3 + 0.7]),
  end_ms: pick([1000, 1999, 61001, '9000', null, undefined, 86400000 * 5]),
}));
const aliasMaps = [undefined, null, {}, { Alice: 'A. Smith', __index__0: ' First ' }, { '': 'Nobody', Bob: '   ' }, { ' Bob ': 'Robert' }];
const tsegs = (segsArr) => segsArr.map((s) => (s && typeof s === 'object' && 'start_ms' in s ? { speaker: s.speaker, text: s.text, start: s.start_ms, end: s.end_ms } : s));
suite('transcript.txt', times(40, () => [segs(), pick(aliasMaps), R() < 0.5, R() < 0.5]).concat([[null, null, true, true], [[], {}, true, true], [[null, { speaker: 'A', text: 'x' }], {}, true, true]]),
  (s, a, ts, sp) => M.transcript.buildTranscriptTxt(s === null ? s : tsegs(s), a, ts, sp));
suite('transcript.srt', times(40, () => [segs(), pick(aliasMaps), R() < 0.5]).concat([[[], {}, true]]),
  (s, a, sp) => M.transcript.buildTranscriptSrt(tsegs(s), a, sp));
suite('transcript.has', [[null], [undefined], [[]], [[null]], [[{ speaker: 'Hallucination', text: 'x' }]], [[{ text: ' ' }]], [[{ text: 'x' }]], ...times(10, () => [segs()])],
  (s) => M.transcript.hasExportableTranscript(s === null || s === undefined ? s : tsegs(s)));
suite('transcript.resolve', [['A', 0, { A: 'x' }], ['A', 1, { __index__1: 'idx', A: 'x' }], [null, 2, { '': 'empty' }], [undefined, 0, undefined], ['  A ', 0, {}], ['A', 0, { A: '  ' }], ['A', 0, { A: null }]],
  (r, i, m) => M.transcript.resolveSegmentSpeaker(r, i, m));

const ctxCases = [
  [{}, undefined], [{}, 'sess-1'], [{ sessionId: 'inner' }, 'outer'],
  [{ appName: 'Notes', appBundleId: 'com.apple.Notes', cursorState: { isEditable: true, hasCursor: false, hasSelection: 'yes', selectedText: '  sel\nected  ', beforeText: 'b'.repeat(60), afterText: '', windowCenterX: 0, windowCenterY: null, debugInfo: 'dbg' } }, 's'],
  [{ cursorState: {}, transcriptionText: '  hello\tworld  ', finalInsertedText: 'x'.repeat(250) }, ''],
  [{ cursorState: { selectedText: 'a\r\nb'.repeat(20) }, transcriptionText: '   ' }, null],
];
suite('context.format', ctxCases.concat(times(15, () => [{
  appName: pick([undefined, '', 'Slack']), cursorState: R() < 0.3 ? undefined : { isEditable: pick([true, false, 1, undefined]), selectedText: rstr(70), beforeText: rstr(5), afterText: pick([undefined, rstr(60)]), windowCenterX: pick([undefined, 0, 12.5]) },
  transcriptionText: pick([undefined, rstr(220)]), finalInsertedText: pick([undefined, '', rstr(30)]),
}, pick([undefined, 'S'])])), (c, s) => M.ctx.formatContextForDisplay(c, s));

suite('mask', [[null], [''], [0], ['short'], ['a'.repeat(30)], ['  lots \n of\t space  '], ['x'.repeat(30), { head: 0 }], ['x'.repeat(30), { head: 4, tail: 3 }], ['abcdef', { head: 3, tail: 3 }], ['abcdefg', { head: 3, tail: 3 }], ['abcdefgh', { head: -2 }], ['a\u0085b c﻿d'], ['abcdefghij', { head: undefined, tail: 2 }],
  ...times(20, () => [rstr(40), R() < 0.5 ? undefined : { head: ri(0, 10), tail: ri(0, 5) }])], (t, o) => M.mask.maskForLog(t, o));

suite('pkce', [...times(6, () => [hex(rbytes(32).length === 32 ? rbytes(32) : Buffer.alloc(32, ri(0, 255)))]), ['00'.repeat(32)], ['ff'.repeat(32)]], (h) => {
  pinnedRandomBytes = unhex(h); try { return M.pkce.createPkcePair(); } finally { pinnedRandomBytes = null; }
});

suite('launchArgs', [
  [['/app'], true], [['/app', '.'], true], [['/app', ''], true], [['/app', '--inspect=9229'], true], [['/app', '--inspector'], true], [['/app', '--foo'], true], [['/app', 'gensparkspeakly://x'], true],
  [['electron', 'main.js'], false], [['electron', 'main.js', '--updated'], false], [['electron', 'main.js', 'x'], false], [[], true], [[], false], [['a', '--no-sandbox', '--user-data-dir=/x', '--updatedX'], true],
], (a, p) => M.launchArgs.hasPromoBlockingLaunchArgs(a, p));

const manifests = [
  null, '', 'version: 1.2.3\nfiles:\n  - url: A.zip\n    sha512: x\n  - url: "B.dmg"\npath: A.zip',
  "version: '1.5.0'\nfiles:\n- url: 'X.exe'\n", '  version: 1.0.0\nurl: a', 'version:\n1.0', 'Version: 1', 'version: 2.0.0-beta.1 # c\r\n  url:   s p a c e.dmg\r\n',
  'x: 1\nversion: "3"\n\n\n   url: q.DMG?sig=1\nurl: r.dmg', 'version: 1 url: z.exe',
];
suite('feed.parse', manifests.map((m) => [m]), (t) => M.feed.parseUpdateFeedManifest(t));
suite('feed.pick', [[[], 'darwin'], [['a.zip', 'b.DMG'], 'darwin'], [['a.zip', 'b.exe'], 'win32'], [['a.zip', 'b.exe'], 'linux'], [['a.dmg?x=1'], 'darwin'], [['a.zip'], 'darwin']],
  (u, p) => M.feed.pickInstallerUrl(u, p));

suite('notes', [
  [null], [undefined], [5], [''], ['   '], ['<b>Hello</b>   world'], ['<unclosed text'], [[{ note: ' a ' }, { note: '  ' }, { x: 1 }, null, { note: 5 }, { note: 'b' }]], [[]],
  ['word '.repeat(60)], ['x'.repeat(250)], [('a'.repeat(101) + ' ').repeat(3)], [('a'.repeat(99) + ' ').repeat(3)], ['a\u0085b'], [{ note: 'obj' }],
  ...times(10, () => [rstr(260, [...'ab <>/ ', '\n'])]),
], (n) => M.notes.normalizeReleaseNotes(n));

suite('dist.normalize', [[null], [5], [''], ['  '], ['sp123456'], [' sp123456 '], ['SP123456'], ['sp12345'], ['sp1234567'], ['sp١٢٣٤٥٦'], ['sp123456\n']], (c) => M.dist.normalizeDistributionId(c));
suite('dist.fromBinary', [[null, undefined], [{}, 'sp000001'], [{ distributionId: 'sp000002' }, 'sp000001'], [{ distributionId: 'bad' }, ' sp000003 '], [undefined, 'bad']], (p, e) => M.dist.resolveFromBinary(p, e));
suite('dist.decideWrite', [['', 'x'], ['sp000001', 'sp000001'], ['sp000001', ''], ['sp000001', ' sp000001']], (b, p) => M.dist.decideWrite(b, p));
suite('dist.effective', [['', 'b'], ['a', 'b'], [null, 'b'], [undefined, '']], (p, b) => M.dist.resolveEffective(p, b));

// languages
const locales = ['', '  ', 'en', 'EN', 'en_gb', 'en-GB', 'en-AU', 'en-ca', 'en-IN', 'ca-ES', 'fr-CA', 'zh', 'zh-Hant-HK', 'zh-Hans-MO', 'zh_TW', 'zh-HK', 'zh-MO', 'zh-SG', 'ZH-hant', 'ja_JP', 'ja', 'pt_br', 'he-IL', 'xx', 'tw', 'zh-tw-x', 'en-gb-oxendict', 'hk', ' zh_CN ', 'de-AT', 'en-AU-x'];
suite('lang.defaultVariant', locales.flatMap((l) => [['en', l], ['zh', l], ['fr', l]]), (b, h) => M.lang.getDefaultVariantForBase(b, h));
suite('lang.defaultMap', locales.map((l) => [l]), (h) => M.lang.buildDefaultOutputLanguageMap(h));
suite('lang.merge', [[{}, 'en-GB'], [null, 'zh-TW'], [{ en: 'en-AU', zh: 'zh-hk' }, 'x'], [{ en: 'fr-FR', zh: 'zh-HK', ja: 'ja-JP' }, ''], [{ en: '' }, 'en-CA'], [undefined, 'en']], (s, h) => M.lang.mergeOutputLanguageMap(s, h));
suite('lang.labelKey', locales.map((l) => [l]), (l) => M.lang.getSystemLocaleVariantLabelKey(l));
suite('lang.normalizeOs', locales.map((l) => [l]).concat([['zh-Hant'], ['zh-mo-x'], ['zh-twn'], ['ZH_hk']]), (l) => M.lang.normalizeOsLocale(l));
suite('lang.spoken', [[]], () => M.lang.SPOKEN_LANGUAGES);
suite('lang.sanitize', [[null], ['en-US'], [['en-US', 'en-US', 'xx', 5, 'zh-CN', 'cy-GB', 'EN-US']], [[]]], (r) => M.lang.sanitizeSpokenLanguages(r));
suite('lang.applyVariants', [[['en-US', 'zh-CN', 'cy-GB', 'xx-YY', 'en-GB'], { en: 'en-GB', zh: 'zh-TW', cy: 'cy-X' }], [['en-US'], {}], [['en'], { en: 'en-AU' }], [[], { en: 'en-AU' }]], (c, m) => M.lang.applyVariantsToSpokenLanguages(c, m));
suite('tlang.uiToTarget', [['en'], ['zh-CN'], ['ZH-tw'], ['nl-NL'], ['he-IL'], [''], ['x'], ['pt-BR'], ['vi'], ['  ja'], ['ja']].concat(times(5, () => [rstr(5, [...'abcdefghijklmnopqrstuvwxyz-'])])), (l) => M.tlang.uiLocaleToTargetLang(l));
suite('tlang.list', [[]], () => ({ list: M.tlang.SUPPORTED_LANGUAGES, def: M.tlang.DEFAULT_TARGET_LANGUAGE }));

// layout
const B = () => ({ x: ri(-500, 2000), y: ri(-500, 1500), width: ri(0, 1200), height: ri(0, 300) });
suite('layout.stack', times(20, () => [B(), R() < 0.5, R() < 0.5]), (b, op, mic) => ({
  capsule: M.stack.getCapsuleTopY(b), anchor: M.stack.getMicTipAnchorTopY(b, op), anchorOff: M.stack.getMicTipAnchorOffsetAboveRecordingTipY(b, op),
  micTop: M.stack.getMicTipTopOffsetAboveRecordingTipY(b, op), mode: M.stack.getModeTipAnchorOffsetAboveRecordingTipY(b, mic, op),
}));
suite('layout.floatBarSlot', times(20, () => [B(), ri(0, 1500), ri(0, 200), ri(0, 200)]).concat([[{ x: 0, y: 0, width: 699, height: 100 }, 700, 100, 106], [{ x: 10, y: 0, width: 1, height: 0 }, 4, 1, 0]]), (wa, w, h, off) => M.bounds.floatBarSlot(wa, w, h, off));
suite('layout.boundsEqual', [[{ x: 1, y: 2, width: 3, height: 4 }, { x: 1, y: 2, width: 3, height: 4 }], [{ x: 1, y: 2, width: 3, height: 4 }, { x: 1, y: 2, width: 3, height: 5 }]], (a, b) => M.bounds.boundsEqual(a, b));
suite('layout.cursorInside', times(30, () => { const b = { x: ri(0, 10), y: ri(0, 10), width: ri(0, 5), height: ri(0, 5) }; return [{ x: ri(-1, 16), y: ri(-1, 16) }, b]; }), (p, b) => M.pointer.cursorInsideBounds(p, b));
suite('layout.winSize', [[null, { width: 1920, height: 1080 }], [{ width: 100, height: 100 }, { width: 1920, height: 1080 }], [{ width: 5000, height: 4000 }, { width: 1440, height: 900 }], [{ width: 0, height: 900 }, { width: 800, height: 600 }], [{ width: 1000.5, height: 700.5 }, { width: 1920, height: 1080 }], [{ width: 1200.4, height: 2000 }, { width: 600, height: 500 }], [{ width: -1, height: 5 }, { width: 2000, height: 2000 }]],
  (s, wa) => M.winSize.resolveMainWindowSize(s, wa));
suite('constants.flowConnTimeout', [[0], [1000], [2666], [2667], [3000], [5000], [10000]], (p) => M.constants.flowConnTimeoutMs(p));

// errors
const errMsgs = ['', '   ', 'Unexpected server response: 403', 'AUTH_FAILED_403', 'Error committing input audio buffer: buffer too small', 'Audio buffer empty', 'authentication expired', 'Invalid authentication token', 'credential invalid credential',
  'authentication something', 'WebSocket connection timed out', 'websocket connection closed', 'websocket connection weird', 'Connection failed', 'failed to connect', 'connection timeout', 'Connection closed', 'Microphone permission denied', 'microphone failed', 'audio too long',
  'invalid audio format', 'Recognition error', 'session not found', 'session expired', 'session closed', 'session is invalid', 'native error', 'filesystem error', 'Permission denied', 'microphone permission denied please', 'network failed', 'something else', 'NO AUDIO DETECTED, PLEASE TRY AGAIN'];
suite('err.map', errMsgs.flatMap((m) => [[m, true], [m, false]]).concat([['x', undefined]]), (m, f) => (f === undefined ? M.err.mapErrorToCode(m) : M.err.mapErrorToCode(m, f)));
suite('err.response', errMsgs.flatMap((m) => [[m, undefined, true], [m, { a: 1 }, false]]).concat([[undefined, undefined, undefined]]), (m, d, f) => M.err.createErrorResponse(m, d, f));
const allCodes = Object.keys(M.err.DEFAULT_ERROR_MESSAGES).map(Number);
suite('err.fromCode', allCodes.map((c) => [c, undefined, undefined]).concat([[12345, undefined, undefined], [7001, 'custom', { extra: true }], [0, '', undefined]]), (c, m, d) => M.err.createErrorFromCode(c, m, d));
suite('err.predicates', [0, 1, 4, 99, 100, 150, 199, 200, 211, 299, 300, 399, 600, 699, 700, 105, 208, 209, 1001, null].map((c) => [c]).concat([[{ errorCode: 205 }], [{ errorCode: 105 }]]), (c) => ({
  auth: M.err.isAuthError(c), conn: M.err.isConnectionError(c), voice: M.err.isVoiceError(c), session: M.err.isSessionError(c), feedback: M.err.isFeedbackError(c), cancelled: M.err.isCancelledError(c),
}));
suite('err.tables', [[]], () => ({ msgs: M.err.DEFAULT_ERROR_MESSAGES, keys: M.err.ERROR_MESSAGE_KEYS }));

// hotkeys
const rcodes = () => times(ri(0, 4), () => pick([0, 1, 1, 55, 56, 63, 9, 0x10002, 162, 1.5, -3, '7', null]));
suite('hk.bindingCodes', times(20, () => [{ keyCodes: rcodes().filter(Number.isInteger), mouseButtons: times(ri(0, 2), () => ri(0, 5)) }]), (b) => M.hk.bindingCodes(b));
suite('hk.codeSetsEqual', [[[1, 1], [1]], [[1, 2], [2, 1]], [[1, 2, 2], [2, 1, 1]], [[1, 2, 2], [2, 1, 3]], [[], []], [[3], [4]]].concat(times(15, () => [times(ri(0, 3), () => ri(0, 3)), times(ri(0, 3), () => ri(0, 3))])), (a, b) => M.hk.codeSetsEqual(a, b));
suite('hk.normalize', [[null], ['x'], [[]], [[null, 5, 'x', { keyCodes: [] }, { keyCodes: [55, 9, 55, 1.5, '3'] }, { keyCodes: [9, 55] }, { mouseButtons: [2] }, { keyCodes: 'bad', mouseButtons: [2, 2, 3] }]]].concat(
  times(15, () => [times(ri(0, 5), () => ({ keyCodes: rcodes(), mouseButtons: times(ri(0, 2), () => pick([2, 3, 4, 2.5])) }))])), (r) => M.hk.normalizeBindings(r));
suite('hk.parse', [[''], [null], ['{bad'], ['[]'], ['{"keyCodes":[1]}'], ['[{"keyCodes":[63]},{"keyCodes":[63]},{"mouseButtons":[3]}]'], ['[{"mouseButtons":[3],"keyCodes":[1,1]}]']], (j) => M.hk.parseBindings(j));
suite('hk.serialize', [[[{ mouseButtons: [3], keyCodes: [2, 1] }]], [[]], [null]], (b) => M.hk.serializeBindings(b));
suite('hk.primaryAndMouse', times(10, () => [M.hk.normalizeBindings(times(ri(0, 4), () => ({ keyCodes: R() < 0.5 ? [] : [ri(0, 9)], mouseButtons: R() < 0.5 ? [] : [ri(2, 4)] })))]), (bs) => ({ primary: M.hk.primaryKeyCodes(bs), mouse: M.hk.allMouseButtons(bs) }));
suite('hk.ids', ['a', 'a#0', 'a#2', 'x#', 'x# 2', 'x#2.5', 'x#-1', 'a#b#3', 'x#1e1', 'x#0x10', 'x#\t3\n', 'x#Infinity', 'voicemode:dictation#1', '#'].map((s) => [s]), (id) => ({ prefix: M.hk.hotkeyIdPrefix(id), index: M.hk.hotkeyIdIndex(id), built: M.hk.bindingHotkeyId(M.hk.hotkeyIdPrefix(id), 3) }));
suite('hk.mouseLabel', [0, 1, 2, 3, 4, 5, 9].map((b) => [b]), (b) => ({ label: M.hk.mouseButtonLabelKey(b), code: M.hk.mouseButtonToCode(b), back: M.hk.codeToMouseButton(M.hk.mouseButtonToCode(b)), isMouse: M.hk.isMouseButtonCode(b), isMouseCode: M.hk.isMouseButtonCode(M.hk.mouseButtonToCode(b)) }));
suite('kb.displayName', times(301, (i) => [i - 2]).flatMap((a) => [[a[0], true], [a[0], false]]), (c, mac) => M.kb.keyDisplayNameFor(c, mac));

suite('blank', [[''], [' '], ['\u0085'], ['​‌‍⁠'], ['﻿'], [' 　 '], ['a'], ['᠎'], [' \t\n x']], (s) => M.blank.isBlankSelection(s));
suite('fieldReset', [['a', 'b', 'ab'], ['a ', ' b', 'a  b'], ['x', 'y', ''], ['x', 'y', '  \n'], ['a', 'b', 'a b'], ['a\u0085', '', 'a'], ['a', 'b', 'abc']], (b, a, c) => M.reset.isFieldResetCapture(b, a, c));

suite('selTr.build', [
  [{ text: 'hi', targetLang: 'en', mode: 'popup', requestId: 'r1' }],
  [{ text: 'hi', targetLang: 'en', fallbackTargetLang: 'en', mode: 'replace', requestId: 'r2' }],
  [{ text: 'hi', targetLang: 'en', fallbackTargetLang: 'zh', mode: 'popup', requestId: 'r3', context: { before: '   ', after: 'x'.repeat(1500), app: 'Slack', url: '' } }],
  [{ text: 'hi', targetLang: 'ja', mode: 'popup', requestId: 'r4', context: { before: 'y'.repeat(1200) + 'END', after: '', app: '', url: 'https://x' } }],
  [{ text: 'hi', targetLang: 'ja', mode: 'popup', requestId: 'r5', context: {} }],
  [{ text: '', targetLang: '', mode: 'popup', requestId: '', context: { before: '😀'.repeat(600) } }],
], (p) => M.selTr.buildSelectionTranslateRequest(p));
suite('selTr.parse', [[null], [{}], [{ status: 0, translation: '  ' }], [{ status: 0, translation: 'ok' }], [{ status: '0', translation: 'ok' }], [{ status: 0, translation: 5 }], [{ status: 0, translation: 'ok', detected: 'en' }]], (b) => M.selTr.parseSelectionTranslateResponse(b));
suite('selTr.error', [[null], [{}], [{ status: 0 }], [{ status: 3, error_key: 'k', detail: 'd' }], [{ status: -1, errorKey: 5 }], [{ status: '3' }], [{ status: 3, message: 'm' }]], (b) => M.selTr.parseSelectionTranslateError(b));

suite('isLogin', [[{ httpOk: false, body: null }], [{ httpOk: true, body: { status: 0, data: { is_login: true } } }], [{ httpOk: true, body: { status: 0, data: { is_login: false } } }], [{ httpOk: true, body: { status: 1, data: { is_login: false } } }], [{ httpOk: true, body: { status: 1, data: {} } }], [{ httpOk: true, body: null }], [{ httpOk: true, body: { status: 0 } }], [{ httpOk: true, body: { status: 0, data: null } }]],
  (i) => M.isLogin.interpretIsLoginResponse(i));
suite('corpus', [[null], [[]], [['a']], [[' ']], [['a', 5]], [Array(500).fill('m')], [Array(501).fill('m')], [['x'.repeat(2000)]], [['x'.repeat(2001)]], [['\u0085']]], (m) => M.corpus.isValidPastedCorpus(m));
suite('imSrc.match', [[{ bundleId: 'com.microsoft.teams2' }], [{ bundleId: 'COM.TINYSPECK.SLACKMACGAP' }], [{ appName: 'Microsoft Teams (work)' }], [{ appName: 'slack.exe' }], [{ appName: 'Slack ' }], [{ bundleId: 'x', appName: 'ms-teams' }], [{}], [{ bundleId: null, appName: null }]], (a) => M.imSrc.matchImStyleSourceByApp(a));

const auth = new M.apiAuth.ApiAuth();
suite('apiAuth.signature', [
  ['GET', '/api/x?a=1', TEST_AK, 'cid', '', 1700000000, TEST_SK, 1], ['post', '/api/v2/report?t=1', TEST_AK, 'cid', '{"a":1}', 1700000001, TEST_SK, 1],
  ['GET', '/p', TEST_AK, '', 'ignored?', 5, TEST_SK, 2], ['PUT', '/é', TEST_AK, '你', '😀', 0, TEST_SK, 1],
], (...a) => auth.generateSignature(...a));
suite('apiAuth.header', [
  ['GET', '/api/x?a=1', 'cid', 'body', 1700000000, 1], ['POST', '/api/v2/report?t=1', 'cid', '{"a":1}', 1700000001, 1], ['POST', '/p', 'cid', '{"a":1}', 1700000002, 2], ['post', '/p', 'c', '', 9, 1],
], (...a) => auth.generateHeader(...a));
suite('apiAuth.headerFromUrl', [
  ['GET', 'wss://www.genspark.ai/api/voice-realtime/ws/flow?t=1&gs-request-id=abc', 'cid', '', 1700000000, 2], ['GET', 'https://h/p', 'cid', '', 3, 2], ['GET', 'not a url', 'cid', '', 3, 2], ['GET', 'https://h/a%20b?q=%E4%BD%A0 x', 'c', '', 4, 2],
], (...a) => auth.generateHeaderFromURL(...a));

// Native-helper permission acks (services/nativeBridgeStatus.js).
const acks = [
  [{ success: false, error: 'Native library not loaded' }], [{ success: false, error: 'native library not loaded' }], [{ success: false, error: 'boom' }], [{ success: false }],
  ...['granted', 'denied', 'restricted', 'not-determined', 'unknown', 'bogus', 'Granted', '', 5, null].map((st) => [{ success: true, data: { status: st } }]),
  [{ success: true }], [{ success: true, data: null }], [{ success: true, data: {} }], [{ success: false, data: { status: 'granted' } }], [{ success: false, error: 'Native library not loaded', data: { status: 'granted' } }],
];
suite('perm.micStatus', acks, (r) => M.nbs.toMicrophonePermissionStatus(r));
suite('perm.bridgeUnavailable', acks, (r) => M.nbs.isNativeBridgeUnavailable(r));
suite('perm.screenCaptureKey', ['granted', 'denied', 'restricted', 'not-determined', 'unknown', 'x', ''].map((st) => [st]), (st) => M.sqp.screenCaptureFailureMessageKey(st));
suite('layout.dragHelperSlot', [
  [{ x: 0, y: 25, width: 1440, height: 875 }, 460, 176, null],
  [{ x: 0, y: 25, width: 1440, height: 875 }, 460, 176, { x: 300, y: 120, width: 715, height: 600 }],
  [{ x: 0, y: 25, width: 1440, height: 875 }, 460, 176, { x: 300, y: 120, width: 0, height: 600 }],
  [{ x: 0, y: 25, width: 1440, height: 875 }, 460, 176, { x: -400, y: -50, width: 715, height: 100 }],
  [{ x: 0, y: 25, width: 1440, height: 875 }, 460, 176, { x: 1300, y: 800, width: 715, height: 600 }],
  [{ x: 1440, y: 0, width: 300, height: 100 }, 460, 176, null],
  [{ x: 10, y: 0, width: 1001, height: 700 }, 460, 176, { x: 11, y: 5, width: 1, height: 1 }],
  ...times(20, () => [{ x: ri(-1500, 1500), y: ri(0, 40), width: ri(200, 2560), height: ri(150, 1440) }, 460, 176,
    R() < 0.2 ? null : { x: ri(-300, 2500), y: ri(-100, 1300), width: ri(-10, 1200), height: ri(-10, 900) }]),
], (wa, w, h, t) => M.dragSlot.dragHelperSlot(wa, w, h, t));

// RecordStatsService._countWords: new XWordsCount({ignorePunctuation: true}).append(text).wordCount
const WORD_POOL = [...'abcXYZ019 -_:.,!?\'"', ' ', '\t', '\n', '\u00a0', '\u0085', '\u3000', '你', '好', '。', '，', 'こ', 'ン', '한', 'é', 'ß', 'Ж', 'ع', 'ש', 'क', 'ก', 'Ω', '😀', '𠀀', '\ud800', '！', '﹐', '﻿'];
suite('text.countWords', [
  ['Hello world'], ['你好世界'], ['こんにちは'], ['안녕하세요'], ['Straße überall'], ['café résumé'], ['مرحبا بالعالم'],
  ['Hello 你好 こんにちは Straße مرحبا'], ['Hello, world!'], ['你好。世界'], [''], ['   '], ['\u0085'], ['...'], ['a-b c_d'],
  ['写了3个test'], ['😀 ok'], ['𠀀𠀁'], ['ok﻿ok'], ['\u00a0x\u00a0y'],
  ...times(80, () => [rstr(24, WORD_POOL)]),
], (t) => { const c = new M.words.XWordsCount({ ignorePunctuation: true }); c.append(t); return c.wordCount; });

// ---------------------------------------------------------------- clipboard manager
const CLIP_TYPES = ['text', 'html', 'image', 'file_path'];
suite('clip.hash', [
  ['text', 'hello'], ['html', '<b>x</b>'], ['file_path', '/a/b\n/c'], ['text', ''], ['text', 'é你😀'],
  ...times(20, () => [pick(CLIP_TYPES), rstr(16)]),
], (type, content) => M.clipLogic.computeContentHash(type, content));
suite('clip.hashBytes', [['image', ''], ['image', '89504e47'], ...times(10, () => ['image', hex(rbytes(30))])],
  (type, h) => M.clipLogic.computeContentHash(type, unhex(h)));
const HTML_POOL = [...'ab <>/=" ', '<b>', '</b>', '<script>x</script>', '<STYLE a=1>p{}</style>', '&amp;', '&lt;', '&nbsp;', '&#39;', '&apos;', '&quot;', '&gt;', '&copy;', '\n', '\t', '你'];
suite('clip.htmlText', [
  ['<p>Hello <b>world</b></p>'], ['<script>alert(1)</script>ok'], ['a &amp; b &lt;c&gt; &nbsp;d &copy;'], [''], ['<style>x{}</style>\n\n  y  '],
  ['<SCRIPT type="x">a</SCRIPT>b'], ['<img src="a.png">'], ...times(40, () => [rstr(14, HTML_POOL)]),
], (h) => M.clipLogic.htmlToDisplayText(h));
const APPS = ['1Password 7', '1password', 'Keychain Access', 'Safari', 'Bitwarden', 'pw', 'KeePassXC', '', null, 'Pass', 'Google Chrome'];
const IGN = ['1Password,Keychain Access,KeePassXC,Bitwarden,Dashlane,LastPass,Enpass', '', ' pw , ab', 'chrome', ',,  ,', 'pass', 'SAFARI'];
suite('clip.ignored', [...APPS.flatMap((a) => IGN.map((i) => [a, i]))], (a, i) => M.clipLogic.isIgnoredApp(a, i));

// The monitor state machine, driven by scripted operations.
const KINDS = ['text', 'html', 'image', 'file_path', 'concealed', 'oversize', 'unreadable'];
function randomRead() {
  const r = { changeCount: ri(0, 6), kind: pick(KINDS) };
  if (R() < 0.7) r.text = pick(['', 'a', 'hello', 'é你']);
  if (R() < 0.4) r.html = pick(['', '<b>x</b>', '<p>a &amp; b</p>']);
  if (R() < 0.3) r.filePaths = pick([[], ['/a'], ['/a', '/b c']]);
  if (R() < 0.4) r.imagePng = pick(['', '89504e47', '00ff']);
  if (R() < 0.3) r.formats = [{ format: 'public.utf8-plain-text', data: '6869' }];
  if (R() < 0.1) r.transientFailure = true;
  return r;
}
function randomOps() {
  return times(ri(3, 14), () => {
    const x = R();
    if (x < 0.3) return ['observe', ri(0, 6)];
    if (x < 0.75) return ['decide', randomRead(), pick(APPS), pick(IGN)];
    if (x < 0.85) return ['mark'];
    if (x < 0.95) return ['watermark', ri(0, 6)];
    return ['clear'];
  });
}
const rd = (o) => Object.assign({ changeCount: 1, kind: 'text' }, o);
suite('clip.monitor', [
  [[['observe', 1], ['decide', rd({ text: 'a' }), 'Safari', '']]],
  [[['observe', 1], ['decide', rd({ text: 'a' }), null, ''], ['observe', 1], ['observe', 2]]],
  [[['observe', 1], ['decide', rd({ text: '' }), null, ''], ['decide', rd({ text: '' }), null, ''], ['decide', rd({ text: '' }), null, ''], ['decide', rd({ text: '' }), null, '']]],
  [[['mark'], ['observe', 3], ['decide', rd({ changeCount: 3, text: 'mine' }), null, '']]],
  [[['mark'], ['watermark', 3], ['observe', 4], ['decide', rd({ changeCount: 4, text: 'user' }), null, '']]],
  [[['mark'], ['observe', 3], ['decide', rd({ changeCount: 3, transientFailure: true }), null, ''], ['decide', rd({ changeCount: 3, text: 'x' }), null, '']]],
  [[['observe', 5], ['decide', rd({ changeCount: 5, kind: 'concealed' }), null, ''], ['observe', 5]]],
  [[['observe', 2], ['decide', rd({ changeCount: 2, kind: 'html', html: '<b>hi</b>' }), '1Password', IGN[0]]]],
  [[['observe', 2], ['decide', rd({ changeCount: 2, kind: 'file_path', filePaths: ['/a', '/b'] }), 'Finder', '']]],
  [[['observe', 2], ['decide', rd({ changeCount: 2, kind: 'image', imagePng: '89504e47' }), 'Preview', '']]],
  [[['mark'], ['clear'], ['observe', 1], ['decide', rd({ text: 'z' }), null, '']]],
  ...times(60, () => [randomOps()]),
], (ops) => {
  const logic = new M.clipLogic.ClipboardMonitorLogic(() => 0);
  return ops.map((op) => {
    switch (op[0]) {
      case 'observe': return logic.observeChangeCount(op[1]);
      case 'mark': logic.markSelfTriggered(); return null;
      case 'watermark': logic.setSelfTriggerWatermark(op[1]); return null;
      case 'clear': logic.clearSelfTrigger(); return null;
      case 'decide': {
        const r = { ...op[1] };
        if (r.imagePng !== undefined) r.imagePng = unhex(r.imagePng);
        if (r.formats) r.formats = r.formats.map((f) => ({ format: f.format, data: unhex(f.data) }));
        const d = logic.decide(r, op[2], op[3]);
        if (d.action === 'skip') return { action: 'skip', reason: d.reason, committed: d.committed };
        return {
          action: 'ingest', sourceApp: d.sourceApp, contentType: d.clip.contentType, textContent: d.clip.textContent,
          imagePng: d.clip.imagePng, contentHash: d.clip.contentHash, reps: d.clip.representations.length,
        };
      }
    }
    return null;
  });
});

const T0 = Date.UTC(2026, 9, 23, 12, 0, 0);
const randomClip = (id) => ({
  id, contentType: pick(CLIP_TYPES), textContent: R() < 0.15 ? null : pick(['', 'x', '{"a":1}', '[1]', '[]', 'https://a.b/c', 'http://x y', ' {} ', '/a/b.txt\n/c d.png\n', 'C:\\x\\y.doc']),
  hasImage: R() < 0.5, isPinned: R() < 0.3, useCount: ri(1, 3),
  createdAt: new Date(T0 - ri(0, 5) * 3600e3).toISOString(), lastUsedAt: new Date(T0 - ri(0, 3) * 3600e3).toISOString(),
});
const clipLists = times(30, () => times(ri(0, 8), (i) => randomClip(i + 1)));
suite('clip.sort', clipLists.map((l) => [l]), (l) => M.clipUtils.sortClips(l).map((c) => c.id));
suite('clip.filter', clipLists.flatMap((l) => [null, 'pinned', ...CLIP_TYPES].map((f) => [l, f])),
  (l, f) => M.clipUtils.filterClips(l, f).map((c) => c.id));
const LOOKS = ['', ' ', '{}', '{ }', '[1]', '[]', ' [x', '{"a":1}', 'https://a.b', 'http://a', 'https://a b', 'ftp://x', 'https://a\nb', ' https://x.y/z?q=1 ', 'https://', null];
suite('clip.isJson', LOOKS.map((t) => [t]), (t) => M.clipUtils.isJson(t));
suite('clip.isUrl', LOOKS.map((t) => [t]), (t) => M.clipUtils.isUrl(t));
suite('clip.filePaths', clipLists.flat().map((c) => [c]), (c) => M.clipModel.clipFilePaths(c));
suite('clip.afterDelete', clipLists.flatMap((l) => [[l, 1], [l, l.length], [l, 99]]),
  (l, id) => M.clipModel.selectionAfterDelete(l, id));
suite('clip.move', clipLists.flatMap((l) => [[l, null, 1], [l, null, -1], [l, 2, 1], [l, 2, -1], [l, 1, -5], [l, 99, 1]]),
  (l, id, d) => M.clipModel.moveSelection(l, id, d));
const AGES = [-5e3, 0, 59e3, 60e3, 3599e3, 3600e3, 86399e3, 86400e3, 29 * 86400e3, 30 * 86400e3, 400 * 86400e3, ...times(10, () => ri(0, 90 * 86400) * 1000)];
suite('clip.relativeTime', AGES.map((a) => [a]), (age) => {
  const real = Date.now;
  Date.now = () => T0;
  try { return M.clipUtils.formatRelativeTime(new Date(T0 - age).toISOString()); } finally { Date.now = real; }
});

// ---------------------------------------------------------------- async suites, then write
(async () => {
  for (const args of wavCases) {
    const [rate, ch, bits, chunks] = args;
    const enc = new M.wav.WavEncoder({ sampleRate: rate, channels: ch, bitsPerSample: bits });
    const blob = enc.encode(chunks.map((c) => Int16Array.from(c)));
    wavResults.push({ args: norm(args), out: { $hex: Buffer.from(await blob.arrayBuffer()).toString('hex') } });
  }
  OUT['wav.encode'] = wavResults;
  console.log = quietLog;
  const meta = { generatedBy: 'tool/oracle/oracle.js', source: 'GensparkSpeakly 1.5.4809 app.asar dist/src', testSk: TEST_SK, testAk: TEST_AK };
  fs.writeFileSync(outFile, JSON.stringify({ meta, suites: OUT }));
  const n = Object.values(OUT).reduce((s, c) => s + c.length, 0);
  console.log(`oracle: ${Object.keys(OUT).length} suites, ${n} cases -> ${outFile}`);
})();
