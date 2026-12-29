// Renders every sound of src/audio.js for the iOS app: ios/Glimmerdeep/Resources/sounds.flac, one clip after another,
// and sounds.json, which says where each clip lies. The app only plays the clips, so it sounds the same as the web game.
//
// Run it after changing src/audio.js: `node tools/ios-sounds.mjs` (it needs ffmpeg and Playwright's Chromium).
// `--check` only compares the file with the fingerprint of the audio.js it was made from (CI runs that).

import { createHash } from 'node:crypto';
import { execFileSync } from 'node:child_process';
import { createRequire } from 'node:module';
import { mkdirSync, readFileSync, writeFileSync, rmSync, mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { SOUND_NAMES } from '../src/audio.js';

const root = join(dirname(fileURLToPath(import.meta.url)), '..');
const out = join(root, 'ios/Glimmerdeep/Resources');
const source = readFileSync(join(root, 'src/audio.js'), 'utf8');
const RATE = 32000;    // nothing in the game reaches 16 kHz
const TAKES = 3;       // foley is never quite the same twice
const STEPS = 11;      // of the Glowbud scale walk
const VARIED = [
  'moth', 'whelkMove', 'whelkHide', 'whelkEmerge', 'stumpStep', 'stumpBump', 'newtStep', 'newtTurn', 'newtWake', 'emberWarm',
  'emberCool', 'emberStep', 'gloamDrift', 'beetleCrawl', 'beetleGlint', 'creep',
];

// The clips of a sound: Wren's feet take turns, the bud notes climb, foley has a few takes.
function clipsOf(name) {
  if (name === 'step') return [0, 1, 2, 3].map((i) => ({ alt: i % 2 === 1, seed: 11 + i }));
  if (['budOn', 'budOff', 'solve'].includes(name)) return Array.from({ length: STEPS }, (_, idx) => ({ idx, seed: 1 }));
  return Array.from({ length: VARIED.includes(name) ? TAKES : 1 }, (_, i) => ({ seed: 11 + i }));
}

const madeFrom = createHash('sha256').update(source).update(readFileSync(fileURLToPath(import.meta.url))).digest('hex').slice(0, 16);

if (process.argv.includes('--check')) {
  let have = null;
  try { have = JSON.parse(readFileSync(join(out, 'sounds.json'), 'utf8')).madeFrom; } catch (e) { /* missing */ }
  if (have !== madeFrom) {
    console.error('The iOS sounds are out of date. Run: node tools/ios-sounds.mjs');
    process.exit(1);
  }
  console.log('The iOS sounds are up to date with src/audio.js.');
  process.exit(0);
}

const { chromium } = createRequire(import.meta.url)('playwright');
const browser = await chromium.launch();
const page = await browser.newPage();
await page.route('http://glimmer.test/**', (route) => route.fulfill(
  route.request().url().endsWith('.js') ? { contentType: 'text/javascript', body: source } : { contentType: 'text/html', body: '<!doctype html>' }));
await page.goto('http://glimmer.test/');

async function render(name, params) {
  const bytes = await page.evaluate(async ([name, params, rate]) => {
    const audio = await import('/audio.js');
    const lead = 0.1;   // the compressor opens in the first moments
    const ctx = new OfflineAudioContext(1, rate * 5, rate);
    const engine = audio.createAudioEngine(ctx, { manual: true, seed: 1 });
    audio.buildSound(ctx, engine.inputs.sfx, name, lead, { chapter: 1, ...params });
    const all = (await ctx.startRendering()).getChannelData(0).slice(Math.round(lead * rate));
    let end = all.length;
    while (end > 1 && Math.abs(all[end - 1]) < 0.0004) end--;
    end = Math.min(all.length, end + 160);
    const fade = Math.min(160, end);
    const pcm = new Int16Array(end);
    for (let i = 0; i < end; i++) pcm[i] = Math.round(all[i] * Math.min(1, (end - i) / fade) * 32767);
    let text = '';
    const raw = new Uint8Array(pcm.buffer);
    for (let i = 0; i < raw.length; i += 8192) text += String.fromCharCode(...raw.subarray(i, i + 8192));
    return btoa(text);
  }, [name, params, RATE]);
  return Buffer.from(bytes, 'base64');
}

const parts = [];
const clips = {};
let at = 0;
const gap = Buffer.alloc(2 * 64);
for (const name of SOUND_NAMES) {
  clips[name] = [];
  for (const params of clipsOf(name)) {
    const pcm = await render(name, params);
    let peak = 0;
    for (let i = 0; i < pcm.length; i += 2) peak = Math.max(peak, Math.abs(pcm.readInt16LE(i)) / 32767);
    if (peak < 0.02 || peak > 0.95) throw new Error(`${name}: peak ${peak}`);
    clips[name].push([at, pcm.length / 2]);
    parts.push(pcm, gap);
    at += pcm.length / 2 + 64;
  }
}
await browser.close();

const scratch = mkdtempSync(join(tmpdir(), 'glimmer-'));
mkdirSync(out, { recursive: true });
writeFileSync(join(scratch, 'all.pcm'), Buffer.concat(parts));
execFileSync('ffmpeg', ['-y', '-loglevel', 'error', '-f', 's16le', '-ar', String(RATE), '-ac', '1', '-i', join(scratch, 'all.pcm'),
  '-c:a', 'flac', '-compression_level', '12', '-bitexact', '-map_metadata', '-1', join(out, 'sounds.flac')]);
rmSync(scratch, { recursive: true });
writeFileSync(join(out, 'sounds.json'), `${JSON.stringify({ madeFrom, rate: RATE, clips })}\n`);
console.log(`${Object.values(clips).flat().length} clips, ${(at / RATE).toFixed(1)} s`);
